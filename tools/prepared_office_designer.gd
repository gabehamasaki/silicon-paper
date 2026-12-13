class_name PreparedOfficeDesigner
extends RefCounted
## Furnishes the offices of the playtest saves through the normal building rules. A design has
## "rooms" (walls around a rectangle with doors on some of its edges), "items" and "areas".

const DOOR_WOOD: String = "door_wood"
const DOOR_GLASS: String = "door_glass"
const BACK: int = FloorPlan.AXIS_BACK
const LEFT: int = FloorPlan.AXIS_LEFT

## Every kind of office work in its own place.
const GAMES_STUDIO: Dictionary = {
	"rooms": [
		{"rect": Rect2i(0, 0, 7, 6), "wall": "wall_glass", "door": DOOR_GLASS, "doors": [Vector3i(7, 2, LEFT)]},
		{"rect": Rect2i(0, 7, 7, 7), "wall": "wall_drywall", "door": DOOR_WOOD, "doors": [Vector3i(7, 9, LEFT)]},
	],
	"dividers": [Vector3i(8, 10, BACK), Vector3i(9, 10, BACK), Vector3i(10, 10, BACK), Vector3i(13, 10, BACK), Vector3i(14, 10, BACK)],
	"items": [
		["desk_pro", 0, 0], ["desk_pro", 3, 0], ["desk_pro", 0, 3], ["desk_pro", 3, 3], ["whiteboard", 5, 0],
		["art_desk", 0, 7], ["art_desk", 3, 7], ["sound_desk", 0, 10], ["art_desk", 3, 10], ["design_board", 5, 7], ["drawing_board", 6, 13],
		["test_desk", 9, 11], ["test_bench", 8, 13], ["support_desk", 13, 11], ["campaign_board", 14, 13],
		["lounge_sofa", 9, 4], ["coffee_station", 11, 4], ["arcade_cabinet", 14, 4], ["snack_machine", 15, 4],
		["lunch_table", 9, 6], ["foosball_table", 12, 7], ["duck_statue", 9, 0], ["plant_fern", 10, 0],
	],
	"areas": [
		["development", Rect2i(0, 0, 7, 6)], ["creative", Rect2i(0, 7, 7, 7)], ["testing", Rect2i(8, 10, 4, 4)],
		["marketing", Rect2i(12, 10, 4, 4)], ["rest", Rect2i(8, 4, 8, 5)],
	],
}
## Mostly an open office. Only research wants to be left alone.
const SAAS_STUDIO: Dictionary = {
	"rooms": [{"rect": Rect2i(8, 9, 8, 5), "wall": "wall_glass", "door": DOOR_GLASS, "doors": [Vector3i(10, 9, BACK)]}],
	"dividers": [Vector3i(0, 7, BACK), Vector3i(1, 7, BACK), Vector3i(2, 7, BACK), Vector3i(3, 7, BACK)],
	"items": [
		["desk_basic", 0, 0], ["desk_basic", 3, 0], ["desk_basic", 0, 3], ["desk_basic", 3, 3],
		["art_desk", 0, 8], ["art_desk", 3, 8], ["drawing_board", 5, 12],
		["desk_pro", 9, 11], ["desk_pro", 12, 11], ["research_bench", 13, 9], ["bookshelf", 14, 13],
		["lounge_sofa", 8, 4], ["coffee_station", 10, 4], ["foosball_table", 12, 4], ["beanbag", 8, 6], ["dart_board", 13, 6],
		["big_cactus", 8, 0], ["office_printer", 9, 0],
	],
	"areas": [
		["development", Rect2i(0, 0, 6, 6)], ["creative", Rect2i(0, 7, 6, 7)], ["research", Rect2i(8, 9, 8, 5)],
		["rest", Rect2i(8, 4, 6, 3)],
	],
}
## A closed server room keeps the noise inside.
const DATACENTER_OFFICE: Dictionary = {
	"rooms": [
		{"rect": Rect2i(0, 12, 10, 8), "wall": "wall_brick", "door": DOOR_WOOD, "doors": [Vector3i(10, 15, LEFT)]},
		{"rect": Rect2i(0, 0, 10, 8), "wall": "wall_glass", "door": DOOR_GLASS, "doors": [Vector3i(10, 3, LEFT)]},
	],
	"dividers": [Vector3i(12, 12, BACK), Vector3i(13, 12, BACK), Vector3i(14, 12, BACK)],
	"items": [
		["server_rack_large", 1, 13], ["server_rack_large", 3, 13], ["cooling_unit", 5, 13], ["desk_basic", 6, 16],
		["desk_basic", 0, 0], ["desk_basic", 3, 0], ["desk_basic", 6, 0], ["desk_basic", 0, 4], ["whiteboard", 4, 5],
		["test_desk", 13, 13], ["test_bench", 13, 16],
		["lounge_sofa", 12, 4], ["kitchen_counter", 14, 4], ["foosball_table", 16, 4], ["aquarium", 13, 7], ["neon_sign", 16, 7],
	],
	"areas": [
		["servers", Rect2i(0, 12, 10, 8)], ["development", Rect2i(0, 0, 10, 8)], ["testing", Rect2i(12, 12, 6, 6)],
		["rest", Rect2i(12, 4, 6, 4)],
	],
}
const HEADQUARTERS: Dictionary = {
	"rooms": [{"rect": Rect2i(0, 9, 7, 5), "wall": "wall_glass", "door": DOOR_GLASS, "doors": [Vector3i(7, 11, LEFT)]}],
	"dividers": [],
	"items": [
		["manager_desk", 0, 0], ["manager_desk", 3, 0], ["manager_desk", 6, 0], ["meeting_table", 2, 11], ["archive_cabinet", 6, 9],
		["rnd_lab", 0, 5], ["rnd_lab", 4, 5], ["nap_pod", 9, 9], ["kitchen_counter", 11, 9], ["arcade_cabinet", 14, 9],
		["aquarium", 10, 0], ["floor_lamp", 9, 0],
	],
	"areas": [["rest", Rect2i(9, 9, 7, 4)]],
}
## A full floor of a big company: thirty developers behind glass and everybody else around them.
const SKYSCRAPER_OFFICE: Dictionary = {
	"rooms": [
		{"rect": Rect2i(0, 7, 14, 17), "wall": "wall_glass", "door": DOOR_GLASS, "doors": [Vector3i(14, 9, LEFT), Vector3i(14, 18, LEFT)]},
		{"rect": Rect2i(16, 4, 8, 8), "wall": "wall_drywall", "door": DOOR_WOOD, "doors": [Vector3i(16, 6, LEFT)]},
	],
	"dividers": [
		Vector3i(16, 13, BACK), Vector3i(17, 13, BACK), Vector3i(19, 13, BACK), Vector3i(20, 13, BACK),
		Vector3i(16, 19, BACK), Vector3i(17, 19, BACK), Vector3i(19, 19, BACK), Vector3i(20, 19, BACK),
	],
	"rows": {"item": "desk_basic", "rect": Rect2i(0, 7, 14, 17), "step": 3},
	"items": [
		["art_desk", 16, 4], ["art_desk", 19, 4], ["art_desk", 22, 4], ["art_desk", 16, 8], ["sound_desk", 19, 8], ["art_desk", 22, 8],
		["design_board", 17, 11], ["drawing_board", 21, 11],
		["test_desk", 16, 14], ["test_desk", 19, 14], ["test_desk", 22, 14], ["test_bench", 17, 17],
		["support_desk", 16, 20], ["support_desk", 19, 20], ["support_desk", 22, 20], ["projector_screen", 17, 23],
		["lounge_sofa", 0, 0], ["lounge_sofa", 2, 0], ["lounge_sofa", 4, 0], ["coffee_station", 7, 0], ["kitchen_counter", 9, 0],
		["lunch_table", 0, 3], ["ping_pong_table", 4, 3], ["foosball_table", 8, 3], ["nap_pod", 11, 3],
		["aquarium", 14, 0], ["duck_statue", 17, 0],
	],
	"areas": [
		["development", Rect2i(0, 7, 14, 17)], ["creative", Rect2i(16, 4, 8, 8)], ["testing", Rect2i(16, 13, 8, 5)],
		["marketing", Rect2i(16, 19, 8, 5)], ["rest", Rect2i(0, 0, 13, 6)],
	],
}

## Every step that the rules refused.
var problems: Array[String] = []

var _operations: CompanyOperations


func _init(operations: CompanyOperations) -> void:
	_operations = operations


func furnish(building_id: String, floor_index: int, design: Dictionary) -> void:
	var label: String = "%s %d" % [building_id, floor_index]
	for room: Dictionary in design["rooms"]:
		_expect(_build(building_id, floor_index, room["wall"], _get_outline(room["rect"])), "%s: walls" % label)
		var doors: Array[Vector3i] = []
		doors.assign(room["doors"])
		_expect(_build(building_id, floor_index, room["door"], doors), "%s: doors" % label)
	var dividers: Array[Vector3i] = []
	dividers.assign(design["dividers"])
	_expect(dividers.is_empty() or _build(building_id, floor_index, "wall_divider", dividers), "%s: dividers" % label)
	if design.has("rows"):
		var rows: Dictionary = design["rows"]
		var rect: Rect2i = rows["rect"]
		for y: int in range(rect.position.y, rect.end.y, int(rows["step"])):
			for x: int in range(rect.position.x, rect.end.x, int(rows["step"])):
				_place(building_id, floor_index, rows["item"], Vector2i(x, y))
	for entry: Array in design["items"]:
		_place(building_id, floor_index, entry[0], Vector2i(int(entry[1]), int(entry[2])))
	for entry: Array in design["areas"]:
		var area: AreaData = _operations.offices.paint_area(building_id, floor_index, entry[0], _get_cells(entry[1]))
		_expect(area != null, "%s: area %s" % [label, entry[0]])


## Sells the break area of a floor and starts its adaptation time again, as if the team just moved in.
func remove_break_area(building_id: String, floor_index: int) -> void:
	var building: BuildingData = GameState.real_estate.get_building(building_id)
	var slot: FloorSlot = building.get_floor(floor_index)
	for area: AreaData in slot.areas.duplicate():
		if area.type_id != AreaEngine.TYPE_REST:
			continue
		var cells: Array[Vector2i] = []
		for index: int in area.cells:
			@warning_ignore("integer_division")
			var cell: Vector2i = Vector2i(index % building.grid_size_per_floor.x, index / building.grid_size_per_floor.x)
			cells.append(cell)
			if _operations.layout.find_item_at(slot, cell) >= 0:
				_expect(_operations.remove_item(building_id, floor_index, cell), "%s: sell the break area" % building_id)
		_operations.offices.erase_area(building_id, floor_index, cells)
	slot.rest_grace_until_day = GameSession.current.get_day_number() + _operations.offices.routine.get_grace_days("old_save")


func _place(building_id: String, floor_index: int, item_id: String, cell: Vector2i) -> void:
	_expect(_operations.place_item(building_id, floor_index, item_id, cell, 0), "%s %d: %s at %s" % [building_id, floor_index, item_id, cell])


func _build(building_id: String, floor_index: int, item_id: String, edges: Array[Vector3i]) -> bool:
	return _operations.offices.build_walls(building_id, floor_index, item_id, edges) > 0


func _get_outline(rect: Rect2i) -> Array[Vector3i]:
	var edges: Array[Vector3i] = []
	for x: int in range(rect.position.x, rect.end.x):
		edges.append(Vector3i(x, rect.position.y, BACK))
		edges.append(Vector3i(x, rect.end.y, BACK))
	for y: int in range(rect.position.y, rect.end.y):
		edges.append(Vector3i(rect.position.x, y, LEFT))
		edges.append(Vector3i(rect.end.x, y, LEFT))
	return edges


func _get_cells(rect: Rect2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			cells.append(Vector2i(x, y))
	return cells


func _expect(is_ok: bool, step: String) -> void:
	if not is_ok:
		problems.append(step)
