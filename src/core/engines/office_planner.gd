class_name OfficePlanner
extends RefCounted
## Finds room for a ready-made break area. Used by CEOs on autopilot and by the shortcut of the
## build mode.

var _modules: Array[Dictionary] = []
var _layout: OfficeLayout
var _areas: AreaEngine


func _init(modules: Array, layout: OfficeLayout, areas: AreaEngine) -> void:
	_modules.assign(modules)
	_layout = layout
	_areas = areas


## The people a set of furniture can look after.
func get_capacity(module: Dictionary) -> float:
	var places: Dictionary = {}
	for entry: Dictionary in module["items"]:
		var item: Dictionary = _layout.get_item(str(entry["item_id"]))
		for need_id: String in item["needs"]:
			places[need_id] = int(places.get(need_id, 0)) + int(item["spots"])
	return float(places.values().min()) * _areas.get_people_per_rest_spot()


func get_price(module: Dictionary) -> float:
	var total: float = 0.0
	for entry: Dictionary in module["items"]:
		total += float(_layout.get_item(str(entry["item_id"]))["price"])
	return total


## The set that fits the number of people best and still fits the floor and the budget. Returns
## { "module", "cell" }, or an empty dictionary.
func find_break_area(office: FloorOffice, people: int, budget: float) -> Dictionary:
	var fallback: Dictionary = {}
	for module: Dictionary in _modules:
		if get_price(module) > budget:
			continue
		var cell: Vector2i = _find_cell(office, module)
		if cell == OfficeLayout.NO_CELL:
			continue
		fallback = {"module": module, "cell": cell}
		if get_capacity(module) >= people:
			break
	return fallback


## The cells the area should cover.
func get_cells(module: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y: int in int(module["size"][1]):
		for x: int in int(module["size"][0]):
			cells.append(cell + Vector2i(x, y))
	return cells


## Close to the elevator, along the edge of the room if possible, and without locking up a desk.
func _find_cell(office: FloorOffice, module: Dictionary) -> Vector2i:
	var size: Vector2i = Vector2i(int(module["size"][0]), int(module["size"][1]))
	var grid: Vector2i = office.plan.size
	var candidates: Array[Vector3i] = []
	for y: int in range(grid.y - size.y + 1):
		for x: int in range(grid.x - size.x + 1):
			var score: int = absi(grid.x - x) + y
			if x > 0 and y > 0 and x + size.x < grid.x and y + size.y < grid.y:
				score += grid.x
			candidates.append(Vector3i(score, x, y))
	candidates.sort()
	for candidate: Vector3i in candidates:
		var cell: Vector2i = Vector2i(candidate.y, candidate.z)
		if _is_free(office, module, Rect2i(cell, size)) and _keeps_desks_open(office, module, cell):
			return cell
	return OfficeLayout.NO_CELL


func _is_free(office: FloorOffice, module: Dictionary, area: Rect2i) -> bool:
	if area.intersects(_layout.get_elevator_area(office.plan.size)):
		return false
	if area.has_point(_layout.get_terminal_cell(office.plan.size)):
		return false
	var room: int = office.plan.get_room(area.position)
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			var cell: Vector2i = Vector2i(x, y)
			if office.plan.is_furnished(cell) or not office.plan.is_clear(cell) or office.plan.get_room(cell) != room:
				return false
	for area_data: AreaData in office.slot.areas:
		if _areas.get_type(area_data.type_id)["job"] == AreaEngine.JOB_REST:
			continue
		for index: int in area_data.cells:
			if area.has_point(office.plan.get_cell(index)):
				return false
	for entry: Dictionary in module["items"]:
		var cell: Vector2i = area.position + Vector2i(int(entry["x"]), int(entry["y"]))
		if not _layout.can_place(office.slot, office.building, str(entry["item_id"]), cell, 0):
			return false
	return true


func _keeps_desks_open(office: FloorOffice, module: Dictionary, cell: Vector2i) -> bool:
	var probe: FloorSlot = FloorSlot.new()
	probe.grid_items = office.slot.grid_items.duplicate()
	probe.walls = office.slot.walls
	for entry: Dictionary in module["items"]:
		_layout.place(probe, str(entry["item_id"]), cell + Vector2i(int(entry["x"]), int(entry["y"])), 0)
	var plan: FloorPlan = FloorPlan.new(probe, office.plan.size, _layout)
	var crammed: int = 0
	for placed_item: Dictionary in probe.grid_items:
		var is_desk: bool = int(_layout.get_item(str(placed_item["item_id"]))["workstations"]) > 0
		crammed += 1 if is_desk and plan.is_crammed(_layout.get_area(placed_item)) else 0
	return crammed <= office.crammed_count
