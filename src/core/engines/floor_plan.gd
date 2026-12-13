class_name FloorPlan
extends RefCounted
## What the layout of one floor means for people: which rooms exist, what can be reached from the
## elevator and how to walk there. Walls and doors stand on the edges between cells.
## An edge is Vector3i(x, y, axis): axis 0 is the back side of the cell, axis 1 its left side.
## Only walls can lock somebody in. People squeeze past furniture, but avoid it.

const AXIS_BACK: int = 0
const AXIS_LEFT: int = 1
const NO_ROOM: int = -1
const NO_ITEM: int = -1
## How much longer a step over furniture feels, so paths go around it whenever they can.
const FURNITURE_WEIGHT: float = 12.0
## Differences too small to change which way is the shortest, only which of several equal ones is taken.
const TIE_BREAKER: float = 0.001
const TIE_STEP: int = 7919
const TIE_RANGE: int = 997
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT]

var size: Vector2i = Vector2i.ZERO

var _elevator_area: Rect2i
var _walls: Dictionary = {}
var _doors: Dictionary = {}
var _open_dividers: Dictionary = {}
var _items: PackedInt32Array = []
var _rooms: PackedInt32Array = []
var _room_count: int = 0
## Counted on the first question, because a plan never changes.
var _closed_room_count: int = NO_ROOM
var _reachable: PackedByteArray = []
var _clear: PackedByteArray = []
var _paths: AStar2D
var _path_cache: Dictionary = {}
## Measures ways for the simulation. The path finder breaks ties by what it was asked before, so this
## one has no ties, and nobody who merely looks at an office can change how long a break takes.
var _ruler: AStar2D
var _distance_cache: Dictionary = {}


func _init(slot: FloorSlot, grid_size: Vector2i, layout: OfficeLayout) -> void:
	size = grid_size
	_elevator_area = layout.get_elevator_area(grid_size)
	for wall: Dictionary in slot.walls:
		var edge: Vector3i = get_edge(wall)
		var structure: Dictionary = layout.get_structure(str(wall["item_id"]))
		if layout.is_door(str(wall["item_id"])):
			_doors[edge] = true
		else:
			_walls[edge] = true
			if not bool(structure["encloses"]):
				_open_dividers[edge] = true
	_items.resize(size.x * size.y)
	_items.fill(NO_ITEM)
	for index: int in slot.grid_items.size():
		var area: Rect2i = layout.get_area(slot.grid_items[index]).intersection(Rect2i(Vector2i.ZERO, size))
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				_items[y * size.x + x] = index
	_reachable = _flood(get_start_cell(), false, false)
	_clear = _flood(get_start_cell(), true, false)
	_find_rooms()


static func get_edge(wall: Dictionary) -> Vector3i:
	return Vector3i(int(wall["x"]), int(wall["y"]), int(wall["axis"]))


## The edge between two neighbouring cells.
static func get_edge_between(first: Vector2i, second: Vector2i) -> Vector3i:
	var far: Vector2i = Vector2i(maxi(first.x, second.x), maxi(first.y, second.y))
	return Vector3i(far.x, far.y, AXIS_BACK if first.x == second.x else AXIS_LEFT)


## The two cells an edge separates.
static func get_edge_cells(edge: Vector3i) -> Array[Vector2i]:
	var cell: Vector2i = Vector2i(edge.x, edge.y)
	return [cell + (Vector2i.UP if edge.z == AXIS_BACK else Vector2i.LEFT), cell]


## Where everybody arrives: right in front of the elevator.
func get_start_cell() -> Vector2i:
	return _elevator_area.position + Vector2i(_elevator_area.size.x >> 1, 1)


func get_index(cell: Vector2i) -> int:
	return cell.y * size.x + cell.x


func get_cell(index: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(index % size.x, index / size.x)


func has_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


func has_door(edge: Vector3i) -> bool:
	return _doors.has(edge)


## True when a door leads to the cell or no wall is in the way.
func is_reachable(cell: Vector2i) -> bool:
	return has_cell(cell) and _reachable[get_index(cell)] == 1


## True when people get there without climbing over furniture.
func is_clear(cell: Vector2i) -> bool:
	return has_cell(cell) and _clear[get_index(cell)] == 1


func is_furnished(cell: Vector2i) -> bool:
	return has_cell(cell) and _items[get_index(cell)] != NO_ITEM


func get_room(cell: Vector2i) -> int:
	return _rooms[get_index(cell)] if has_cell(cell) else NO_ROOM


## The room the elevator opens into. Everything else is closed off by walls and doors.
func get_main_room() -> int:
	return get_room(get_start_cell())


func get_room_cells(room: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for index: int in _rooms.size():
		if _rooms[index] == room:
			cells.append(get_cell(index))
	return cells


## One cell of every room that no door leads to.
func get_sealed_rooms() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var found: Dictionary = {}
	for index: int in _rooms.size():
		if _reachable[index] == 0 and not found.has(_rooms[index]):
			found[_rooms[index]] = true
			cells.append(get_cell(index))
	return cells


## Rooms besides the main one that a door leads to.
func count_closed_rooms() -> int:
	if _closed_room_count != NO_ROOM:
		return _closed_room_count
	var found: Dictionary = {}
	for index: int in _rooms.size():
		if _reachable[index] == 1:
			found[_rooms[index]] = true
	found.erase(get_main_room())
	_closed_room_count = found.size()
	return _closed_room_count


## True when somebody can stand next to the furniture, or at least squeeze there.
func can_use(area: Rect2i) -> bool:
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			if is_reachable(Vector2i(x, y)):
				return true
	return false


## True when the way to the furniture is blocked by other furniture.
func is_crammed(area: Rect2i) -> bool:
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			var cell: Vector2i = Vector2i(x, y)
			if is_clear(cell):
				return false
			for direction: Vector2i in DIRECTIONS:
				if is_clear(cell + direction) and not _walls.has(get_edge_between(cell, cell + direction)):
					return false
	return true


## Cells from one place to another, both included. Empty when walls are in the way.
func get_path(from: Vector2i, to: Vector2i) -> PackedVector2Array:
	if not has_cell(from) or not has_cell(to):
		return PackedVector2Array()
	var key: int = get_index(from) * _items.size() + get_index(to)
	if not _path_cache.has(key):
		if _paths == null:
			_paths = _create_finder(0.0)
		_path_cache[key] = _paths.get_point_path(get_index(from), get_index(to))
	return _path_cache[key]


## Steps from one place to another, or -1 when there is no way.
func get_distance(from: Vector2i, to: Vector2i) -> int:
	if not has_cell(from) or not has_cell(to):
		return -1
	var key: int = get_index(from) * _items.size() + get_index(to)
	if not _distance_cache.has(key):
		if _ruler == null:
			_ruler = _create_finder(TIE_BREAKER)
		_distance_cache[key] = _ruler.get_id_path(get_index(from), get_index(to)).size() - 1
	return _distance_cache[key]


## With a tie breaker every cell costs a tiny bit more or less than the others.
func _create_finder(tie_breaker: float) -> AStar2D:
	var finder: AStar2D = AStar2D.new()
	finder.reserve_space(_items.size())
	for index: int in _items.size():
		var weight: float = 1.0 if _items[index] == NO_ITEM else FURNITURE_WEIGHT
		weight += tie_breaker * float(posmod(index * TIE_STEP, TIE_RANGE)) / TIE_RANGE
		finder.add_point(index, Vector2(get_cell(index)), weight)
	for index: int in _items.size():
		var cell: Vector2i = get_cell(index)
		for direction: Vector2i in [Vector2i.DOWN, Vector2i.RIGHT] as Array[Vector2i]:
			var next: Vector2i = cell + direction
			if has_cell(next) and not _walls.has(get_edge_between(cell, next)):
				finder.connect_points(index, get_index(next))
	return finder


func _find_rooms() -> void:
	_rooms.resize(_items.size())
	_rooms.fill(NO_ROOM)
	for index: int in _items.size():
		if _rooms[index] != NO_ROOM:
			continue
		var found: PackedByteArray = _flood(get_cell(index), false, true)
		for cell_index: int in found.size():
			if found[cell_index] == 1:
				_rooms[cell_index] = _room_count
		_room_count += 1


## Marks every cell that can be reached. Rooms end at doors, but not at low dividers.
func _flood(start: Vector2i, stops_at_furniture: bool, finds_rooms: bool) -> PackedByteArray:
	var found: PackedByteArray = []
	found.resize(_items.size())
	found[get_index(start)] = 1
	var waiting: Array[Vector2i] = [start]
	while not waiting.is_empty():
		var cell: Vector2i = waiting.pop_back()
		for direction: Vector2i in DIRECTIONS:
			var next: Vector2i = cell + direction
			if not has_cell(next) or found[get_index(next)] == 1:
				continue
			if stops_at_furniture and _items[get_index(next)] != NO_ITEM:
				continue
			var edge: Vector3i = get_edge_between(cell, next)
			if finds_rooms:
				if _doors.has(edge) or (_walls.has(edge) and not _open_dividers.has(edge)):
					continue
			elif _walls.has(edge):
				continue
			found[get_index(next)] = 1
			waiting.append(next)
	return found
