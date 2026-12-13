class_name OfficeLayout
extends RefCounted
## Furniture placement rules on the cell grid of a floor. Placed items are dictionaries
## { "item_id", "x", "y", "rotation" } stored in FloorSlot.grid_items. The cell is the corner with
## the smallest coordinates, and rotation counts quarter turns.
## Walls and doors are { "item_id", "x", "y", "axis" } in FloorSlot.walls, see FloorPlan.

const ROTATION_COUNT: int = 4
const KIND_WALL: String = "wall"
const KIND_DOOR: String = "door"
const NO_CELL: Vector2i = Vector2i(-1, -1)

var _items: Dictionary = {}
var _structures: Dictionary = {}
var _max_comfort: float = 0.0
var _max_productivity: float = 0.0
var _elevator_clear_cells: int = 0


func _init(furniture_catalog: Dictionary, elevator_clear_cells: int) -> void:
	for item: Dictionary in furniture_catalog["items"]:
		_items[item["item_id"]] = item
	for structure: Dictionary in furniture_catalog["structures"]:
		_structures[structure["item_id"]] = structure
	_max_comfort = float(furniture_catalog["max_office_comfort"])
	_max_productivity = float(furniture_catalog["max_productivity_bonus"])
	_elevator_clear_cells = elevator_clear_cells


## Returns an empty dictionary when the item does not exist.
func get_item(item_id: String) -> Dictionary:
	return _items.get(item_id, {})


func get_items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	items.assign(_items.values())
	return items


## A wall or a door. Returns an empty dictionary for everything else.
func get_structure(item_id: String) -> Dictionary:
	return _structures.get(item_id, {})


func is_door(item_id: String) -> bool:
	return str(get_structure(item_id).get("kind", "")) == KIND_DOOR


func get_structures() -> Array[Dictionary]:
	var structures: Array[Dictionary] = []
	structures.assign(_structures.values())
	return structures


func get_footprint(item_id: String, rotation: int) -> Vector2i:
	var footprint: Array = get_item(item_id)["footprint"]
	var size: Vector2i = Vector2i(int(footprint[0]), int(footprint[1]))
	return Vector2i(size.y, size.x) if posmod(rotation, 2) == 1 else size


func get_area(placed_item: Dictionary) -> Rect2i:
	return Rect2i(
		Vector2i(int(placed_item["x"]), int(placed_item["y"])),
		get_footprint(str(placed_item["item_id"]), int(placed_item["rotation"]))
	)


## Cells in front of the elevator, at the back right corner, that must stay walkable.
func get_elevator_area(grid_size: Vector2i) -> Rect2i:
	return Rect2i(grid_size.x - _elevator_clear_cells, 0, _elevator_clear_cells, _elevator_clear_cells)


## The cell in front of the wall terminal next to the elevator.
func get_terminal_cell(grid_size: Vector2i) -> Vector2i:
	return Vector2i(get_elevator_area(grid_size).position.x - 1, 0)


func can_place(
	slot: FloorSlot, building: BuildingData, item_id: String, cell: Vector2i, rotation: int
) -> bool:
	if get_item(item_id).is_empty():
		return false
	var area: Rect2i = Rect2i(cell, get_footprint(item_id, rotation))
	if not Rect2i(Vector2i.ZERO, building.grid_size_per_floor).encloses(area):
		return false
	if area.intersects(get_elevator_area(building.grid_size_per_floor)):
		return false
	for placed_item: Dictionary in slot.grid_items:
		if area.intersects(get_area(placed_item)):
			return false
	for wall: Dictionary in slot.walls:
		if is_edge_inside(FloorPlan.get_edge(wall), area):
			return false
	var workstations: int = count_workstations(slot) + int(get_item(item_id)["workstations"])
	return int(get_item(item_id)["workstations"]) == 0 or workstations <= building.max_workstations_per_floor


func place(slot: FloorSlot, item_id: String, cell: Vector2i, rotation: int) -> void:
	slot.grid_items.append(
		{"item_id": item_id, "x": cell.x, "y": cell.y, "rotation": posmod(rotation, ROTATION_COUNT)}
	)
	slot.touch()


func remove_at(slot: FloorSlot, index: int) -> void:
	slot.grid_items.remove_at(index)
	slot.touch()


## Returns the index in grid_items of whatever covers the cell, or -1.
func find_item_at(slot: FloorSlot, cell: Vector2i) -> int:
	for index: int in range(slot.grid_items.size()):
		if get_area(slot.grid_items[index]).has_point(cell):
			return index
	return -1


func count_workstations(slot: FloorSlot) -> int:
	var count: int = 0
	for placed_item: Dictionary in slot.grid_items:
		count += int(get_item(str(placed_item["item_id"]))["workstations"])
	return count


func count_item(slot: FloorSlot, item_id: String) -> int:
	var count: int = 0
	for placed_item: Dictionary in slot.grid_items:
		if placed_item["item_id"] == item_id:
			count += 1
	return count


## Morale points the furniture of one floor is worth, without the part nobody notices.
func get_comfort(slot: FloorSlot, unnoticed: float = 0.0) -> float:
	return clampf(sum_floor(slot, "comfort") - unnoticed, -_max_comfort, _max_comfort)


## Extra work speed of one floor, where 0.1 means 10% faster.
func get_productivity(slot: FloorSlot) -> float:
	return clampf(sum_floor(slot, "productivity"), -_max_productivity, _max_productivity)


## Total of one numeric property over all furniture of a floor. Items without it count as zero.
func sum_floor(slot: FloorSlot, key: String) -> float:
	var total: float = 0.0
	for placed_item: Dictionary in slot.grid_items:
		total += float(get_item(str(placed_item["item_id"])).get(key, 0.0))
	return total


func is_rack(item_id: String) -> bool:
	return get_item(item_id).has("compute")


## Racks need electricity, and some buildings limit how many fit on a floor.
func has_power_for(slot: FloorSlot, building: BuildingData, item_id: String, power_capacity: float) -> bool:
	if not is_rack(item_id):
		return true
	if building.max_server_racks_per_floor > 0:
		var racks: int = 0
		for placed_item: Dictionary in slot.grid_items:
			racks += 1 if is_rack(str(placed_item["item_id"])) else 0
		if racks >= building.max_server_racks_per_floor:
			return false
	return sum_floor(slot, "power_kw") + float(get_item(item_id)["power_kw"]) <= power_capacity


## First cell the item fits on, scanning from the back, or (-1, -1).
func find_free_cell(slot: FloorSlot, building: BuildingData, item_id: String) -> Vector2i:
	for y: int in range(building.grid_size_per_floor.y):
		for x: int in range(building.grid_size_per_floor.x):
			if can_place(slot, building, item_id, Vector2i(x, y), 0):
				return Vector2i(x, y)
	return NO_CELL


# --- Walls and doors ---------------------------------------------------------------------------


## True when the edge runs through the area instead of along its border.
func is_edge_inside(edge: Vector3i, area: Rect2i) -> bool:
	if edge.z == FloorPlan.AXIS_BACK:
		return edge.x >= area.position.x and edge.x < area.end.x and edge.y > area.position.y and edge.y < area.end.y
	return edge.y >= area.position.y and edge.y < area.end.y and edge.x > area.position.x and edge.x < area.end.x


## The outer walls belong to the building, so only edges between two cells can be used.
func is_inner_edge(edge: Vector3i, grid_size: Vector2i) -> bool:
	if edge.z == FloorPlan.AXIS_BACK:
		return edge.x >= 0 and edge.x < grid_size.x and edge.y > 0 and edge.y < grid_size.y
	return edge.y >= 0 and edge.y < grid_size.y and edge.x > 0 and edge.x < grid_size.x


## Returns the index in walls of whatever stands on the edge, or -1.
func find_wall_at(slot: FloorSlot, edge: Vector3i) -> int:
	for index: int in slot.walls.size():
		if FloorPlan.get_edge(slot.walls[index]) == edge:
			return index
	return -1


## Walls stand between furniture, never in it, and never in front of the elevator.
func can_place_wall(slot: FloorSlot, grid_size: Vector2i, edge: Vector3i) -> bool:
	if not is_inner_edge(edge, grid_size) or is_edge_inside(edge, get_elevator_area(grid_size)):
		return false
	for placed_item: Dictionary in slot.grid_items:
		if is_edge_inside(edge, get_area(placed_item)):
			return false
	return true


## Puts a wall or a door on the edge, instead of whatever stood there.
func set_wall(slot: FloorSlot, item_id: String, edge: Vector3i) -> void:
	var index: int = find_wall_at(slot, edge)
	var wall: Dictionary = {"item_id": item_id, "x": edge.x, "y": edge.y, "axis": edge.z}
	if index < 0:
		slot.walls.append(wall)
	else:
		slot.walls[index] = wall
	slot.touch()


func remove_wall(slot: FloorSlot, edge: Vector3i) -> void:
	var index: int = find_wall_at(slot, edge)
	if index >= 0:
		slot.walls.remove_at(index)
		slot.touch()


## The edges from one corner of the grid to another. Corners that share no line span a room.
func get_outline(from: Vector2i, to: Vector2i) -> Array[Vector3i]:
	var edges: Array[Vector3i] = []
	var start: Vector2i = Vector2i(mini(from.x, to.x), mini(from.y, to.y))
	var end: Vector2i = Vector2i(maxi(from.x, to.x), maxi(from.y, to.y))
	for x: int in range(start.x, end.x):
		edges.append(Vector3i(x, start.y, FloorPlan.AXIS_BACK))
		if end.y != start.y:
			edges.append(Vector3i(x, end.y, FloorPlan.AXIS_BACK))
	for y: int in range(start.y, end.y):
		edges.append(Vector3i(start.x, y, FloorPlan.AXIS_LEFT))
		if end.x != start.x:
			edges.append(Vector3i(end.x, y, FloorPlan.AXIS_LEFT))
	return edges
