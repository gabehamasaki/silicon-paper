extends HeadlessTestCase
## Walls, doors and painted areas: what can be built, what it costs, who still gets where and what
## a saved game remembers of it.

const LOFT: String = "bldg_starter_loft"
const DESK: String = "desk_basic"
const WALL: String = "wall_drywall"
const DOOR: String = "door_wood"
const PLACE: Dictionary = {"location_id": "district_street", "building_id": "", "floor_index": -1, "position": Vector3.ZERO}

var _ops: CompanyOperations
var _offices: OfficeOperations
var _company: CompanyData


func before_each() -> void:
	SimulationClock.stop()
	GameSession.start_new("Test Founder", "garage_hacker", {}, 11)
	GameSession.current.founder.personal_cash = 1000000.0
	_ops = GameSession.current.operations
	_offices = _ops.offices
	_ops.found_company("Studio", "games", 100000.0)
	_ops.rent_floor(LOFT, 0)
	_company = _ops.company


func test_walls_cost_money_and_stand_between_cells() -> bool:
	var edges: Array[Vector3i] = _ops.layout.get_outline(Vector2i(0, 5), Vector2i(4, 5))
	check_equal(edges.size(), 4, "A straight line has one piece per cell")
	var cash: float = _company.cash
	check_equal(_offices.build_walls(LOFT, 0, WALL, edges), 4, "Four pieces are built")
	check_equal(_company.cash, cash - 4.0 * 60.0, "And paid")
	check_equal(_offices.build_walls(LOFT, 0, WALL, edges), 0, "Nobody pays twice for the same wall")
	check(not _ops.can_place_item(LOFT, 0, DESK, Vector2i(0, 4), 0), "Furniture does not go through walls")
	check(_ops.place_item(LOFT, 0, DESK, Vector2i(0, 5), 0), "But fits next to them")
	check_equal(_offices.build_walls(LOFT, 0, WALL, [Vector3i(1, 6, 1)]), 0, "Walls do not go through furniture")
	check_equal(_offices.build_walls(LOFT, 0, WALL, [Vector3i(0, 4, 1), Vector3i(3, 0, 0)]), 0, "Outer walls belong to the building")
	cash = _company.cash
	check_equal(_offices.build_walls(LOFT, 0, DOOR, [edges[0]]), 1, "A door replaces a wall")
	check_equal(_company.cash, cash - 220.0 + 30.0, "The old piece is sold")
	check_equal(_offices.build_walls(LOFT, 0, WALL, edges), 0, "Walls never replace doors by accident")
	cash = _company.cash
	check_equal(_offices.remove_walls(LOFT, 0, edges), 4, "Everything is removed again")
	check_equal(_company.cash, cash + 110.0 + 3.0 * 30.0, "For half the price")
	_company.cash = 10.0
	check_equal(_offices.build_walls(LOFT, 0, WALL, edges), 0, "Poor companies build nothing")
	return true


func test_the_elevator_always_stays_open() -> bool:
	var grid: Vector2i = GameState.real_estate.get_building(LOFT).grid_size_per_floor
	var corner: Vector2i = _ops.layout.get_elevator_area(grid).position
	check_equal(_offices.build_walls(LOFT, 0, WALL, [Vector3i(corner.x + 1, 1, 1)]), 0, "No wall in front of the doors")
	var around: Array[Vector3i] = _ops.layout.get_outline(Vector2i(corner.x, 0), Vector2i(grid.x, 3))
	check(not str(_offices.get_wall_offer(LOFT, 0, WALL, around)["blocker"]).is_empty(), "The elevator cannot be walled in")
	around.erase(Vector3i(corner.x, 0, 1))
	check(_offices.build_walls(LOFT, 0, WALL, around) > 0, "With a way out it can")
	check_equal(_offices.build_walls(LOFT, 0, WALL, [Vector3i(corner.x, 0, 1)]), 0, "And the last gap stays open")
	check_equal(_offices.build_walls(LOFT, 0, DOOR, [Vector3i(corner.x, 0, 1)]), 1, "Unless a door goes there")
	return true


func test_paths_respect_walls_and_doors() -> bool:
	var plan: FloorPlan = _offices.get_office(LOFT, 0).plan
	var from: Vector2i = Vector2i(1, 4)
	var to: Vector2i = Vector2i(1, 6)
	check_equal(plan.get_distance(from, to), 2, "Two steps without walls")
	_offices.build_walls(LOFT, 0, WALL, _ops.layout.get_outline(Vector2i(0, 5), Vector2i(10, 5)))
	plan = _offices.get_office(LOFT, 0).plan
	check_equal(plan.get_distance(from, to), -1, "No way through a closed wall")
	check(not plan.is_reachable(to) and plan.is_reachable(from), "One half is cut off")
	check_equal(plan.get_sealed_rooms().size(), 1, "Which is reported once")
	_offices.build_walls(LOFT, 0, DOOR, [Vector3i(8, 5, 0)])
	plan = _offices.get_office(LOFT, 0).plan
	var path: PackedVector2Array = plan.get_path(from, to)
	check_equal(path.size() - 1, 16, "Everybody walks to the door and back")
	check(path.has(Vector2(8, 4)) and path.has(Vector2(8, 5)), "And through it")
	for index: int in range(1, path.size()):
		var edge: Vector3i = FloorPlan.get_edge_between(Vector2i(path[index - 1]), Vector2i(path[index]))
		check(edge.y != 5 or edge.z != FloorPlan.AXIS_BACK or edge.x == 8, "No step crosses a wall")
	check(plan.get_room(from) != plan.get_room(to), "A door still separates rooms")
	_ops.place_item(LOFT, 0, DESK, Vector2i(3, 3), 0)
	path = _offices.get_office(LOFT, 0).plan.get_path(Vector2i(2, 4), Vector2i(6, 4))
	check(not path.has(Vector2(3, 4)), "People walk around furniture")
	return true


func test_a_room_without_access_warns() -> bool:
	_ops.place_item(LOFT, 0, DESK, Vector2i(0, 7), 0)
	_offices.paint_area(LOFT, 0, "development", _get_cells(Rect2i(0, 6, 4, 4)))
	_ops.hire(_ops.staff.candidates[0].employee_id)
	var office: FloorOffice = _offices.get_office(LOFT, 0)
	check_equal(office.posts[0].area, office.slot.areas[0], "The desk belongs to the area")
	check(office.reports[0].has_access and not office.reports[0].is_enclosed, "An open corner is easy to reach")
	_offices.build_walls(LOFT, 0, WALL, _ops.layout.get_outline(Vector2i(0, 6), Vector2i(4, 10)))
	office = _offices.get_office(LOFT, 0)
	check_equal(office.reports[0].status, AreaReport.NO_ACCESS, "A room without a door is useless")
	check(not office.posts[0].is_reachable and office.posts[0].is_taken(), "Whoever sits there cannot work")
	_ops.start_project(_create_draft())
	_advance_to(9)
	SimulationClock.advance_minutes(3 * 60)
	check_equal(_ops.get_active_project().done_hours, 0.0, "So nothing gets done")
	check_equal(
		_offices.describe_activity(office.posts[0], office.posts[0].employee.routine, true),
		_offices.routine.get_activity_text("blocked"), "And everybody can see why"
	)
	_offices.build_walls(LOFT, 0, DOOR, [Vector3i(4, 7, 1)])
	office = _offices.get_office(LOFT, 0)
	check(office.reports[0].has_access and office.reports[0].is_enclosed, "A door opens it and keeps it quiet")
	SimulationClock.advance_minutes(2 * 60)
	check(_ops.get_active_project().done_hours > 0.0, "Work starts")
	return true


func test_areas_join_overlap_and_shrink() -> bool:
	check(_offices.paint_area(LOFT, 0, "development", [Vector2i(0, 5)]) == null, "One cell is no area")
	var area: AreaData = _offices.paint_area(LOFT, 0, "development", _get_cells(Rect2i(0, 5, 3, 3)))
	check_equal(area.cells.size(), 9, "Nine cells")
	check_equal(_offices.paint_area(LOFT, 0, "development", _get_cells(Rect2i(3, 5, 2, 3))), area, "Neighbours grow together")
	check_equal(area.cells.size(), 15, "Into one area")
	_offices.paint_area(LOFT, 0, "rest", _get_cells(Rect2i(0, 5, 2, 3)))
	check_equal(area.cells.size(), 9, "Painting over takes cells away")
	var slot: FloorSlot = GameState.real_estate.get_floor(LOFT, 0)
	check_equal(slot.areas.size(), 2, "Both areas exist")
	check(_offices.erase_area(LOFT, 0, _get_cells(Rect2i(0, 0, 10, 10))), "Areas can be erased")
	check(slot.areas.is_empty(), "Completely")
	var elevator: AreaData = _offices.paint_area(LOFT, 0, "rest", _get_cells(Rect2i(0, 0, 10, 10)))
	check_equal(elevator.cells.size(), 100 - 9, "The elevator belongs to nobody")
	return true


func test_furniture_moves_for_free() -> bool:
	_ops.place_item(LOFT, 0, DESK, Vector2i(0, 5), 0)
	_ops.place_item(LOFT, 0, DESK, Vector2i(4, 5), 0)
	var cash: float = _company.cash
	check(not _ops.move_item(LOFT, 0, Vector2i(0, 5), Vector2i(3, 5), 0), "Not onto another desk")
	check(_ops.move_item(LOFT, 0, Vector2i(1, 6), Vector2i(1, 5), 1), "One step to the side")
	check_equal(_company.cash, cash, "Moving costs nothing")
	check_equal(_ops.layout.find_item_at(GameState.real_estate.get_floor(LOFT, 0), Vector2i(1, 5)), 0, "The desk keeps its place in the list")
	return true


func test_a_saved_floor_comes_back() -> bool:
	_offices.build_walls(LOFT, 0, WALL, _ops.layout.get_outline(Vector2i(0, 6), Vector2i(4, 10)))
	_offices.build_walls(LOFT, 0, DOOR, [Vector3i(4, 7, 1)])
	_ops.place_item(LOFT, 0, DESK, Vector2i(0, 7), 0)
	_offices.paint_area(LOFT, 0, "development", _get_cells(Rect2i(0, 6, 4, 4)))
	_ops.hire(_ops.staff.candidates[0].employee_id)
	_company.employees[0].area_id = GameState.real_estate.get_floor(LOFT, 0).areas[0].area_id
	_ops.start_project(_create_draft())
	_advance_to(14)
	check(SaveManager.save_game("slot_1", PLACE), "Saving works: %s" % SaveManager.last_error)
	var before: FloorSlot = GameState.real_estate.get_floor(LOFT, 0)
	SimulationClock.advance_minutes(9 * 1440 + 95)
	var future: String = JSON.stringify(JSON.from_native(GameSession.current.capture_state()))
	SaveManager.apply(SaveManager.read_slot("slot_1"))
	var after: FloorSlot = GameState.real_estate.get_floor(LOFT, 0)
	check(after != before, "A new floor was loaded")
	check_equal(after.walls, before.walls, "With its walls and doors")
	check_equal(after.areas[0].cells, before.areas[0].cells, "Its area")
	var employee: EmployeeData = GameState.holding.companies[0].employees[0]
	check(employee.routine.needs.size() == 3 and employee.area_id == after.areas[0].area_id, "And its people")
	SimulationClock.advance_minutes(9 * 1440 + 95)
	check_equal(JSON.stringify(JSON.from_native(GameSession.current.capture_state())).hash(), future.hash(), "Both games have the same future")
	return true


func test_old_offices_get_time_to_adapt() -> bool:
	_ops.place_item(LOFT, 0, DESK, Vector2i(0, 5), 0)
	_ops.hire(_ops.staff.candidates[0].employee_id)
	SimulationClock.advance_minutes(3 * 1440)
	var state: Dictionary = GameSession.current.capture_state()
	var slot: Dictionary = state["buildings"][LOFT]["floors"][0]
	for field: String in ["walls", "areas", "rest_grace_until_day", "crowd", "next_area_number"]:
		slot.erase(field)
	for company: Dictionary in state["holding"]["companies"]:
		for employee: Dictionary in company[SaveCodec.FIELDS_KEY]["employees"]:
			employee[SaveCodec.FIELDS_KEY].erase("routine")
	SaveMigrations.migrate({"state": state}, 2)
	GameSession.restore_state(state)
	var restored: FloorSlot = GameState.real_estate.get_floor(LOFT, 0)
	var days: int = int(DataLoader.get_section("staff_needs", "grace_days")["old_save"])
	check_equal(restored.rest_grace_until_day, GameSession.current.get_day_number() + days, "Old offices get extra time")
	check_equal(restored.grid_items.size(), 1, "And keep their furniture")
	check_equal(GameState.real_estate.get_floor(LOFT, 1).rest_grace_until_day, 0, "Empty floors start fresh")
	SimulationClock.advance_minutes(2 * 1440)
	check_equal(GameState.holding.companies[0].employees[0].routine.strain, 0.0, "Nobody suffers meanwhile")
	return true


func _get_cells(area: Rect2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			cells.append(Vector2i(x, y))
	return cells


func _create_draft() -> Dictionary:
	var draft: Dictionary = _ops.projects.create_draft(_company.vertical_id)
	draft["name"] = "Wall Simulator"
	return draft


func _advance_to(hour: int) -> void:
	while GameState.world_clock.hour != hour:
		SimulationClock.advance_minutes(60 - GameState.world_clock.minute)
