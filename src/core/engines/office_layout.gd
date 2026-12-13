class_name OfficeLayout
extends RefCounted
## Furniture placement rules on the cell grid of a floor. Placed items are dictionaries
## { "item_id", "x", "y", "rotation" } stored in FloorSlot.grid_items. The cell is the corner with
## the smallest coordinates, and rotation counts quarter turns.

const ROTATION_COUNT: int = 4

var _items: Dictionary = {}
var _max_comfort: float = 0.0
var _max_productivity: float = 0.0
var _elevator_clear_cells: int = 0


func _init(furniture_catalog: Dictionary, elevator_clear_cells: int) -> void:
	for item: Dictionary in furniture_catalog["items"]:
		_items[item["item_id"]] = item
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
	var workstations: int = count_workstations(slot) + int(get_item(item_id)["workstations"])
	return int(get_item(item_id)["workstations"]) == 0 or workstations <= building.max_workstations_per_floor


func place(slot: FloorSlot, item_id: String, cell: Vector2i, rotation: int) -> void:
	slot.grid_items.append(
		{"item_id": item_id, "x": cell.x, "y": cell.y, "rotation": posmod(rotation, ROTATION_COUNT)}
	)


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


## Morale points the furniture of one floor is worth.
func get_comfort(slot: FloorSlot) -> float:
	return clampf(sum_floor(slot, "comfort"), -_max_comfort, _max_comfort)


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
	return Vector2i(-1, -1)
