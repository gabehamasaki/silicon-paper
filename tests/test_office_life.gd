extends HeadlessTestCase
## What painted areas do to the work, how people spend their day, and what happens to a team that
## never gets a break.

const LOFT: String = "bldg_starter_loft"
const TOWER: String = "bldg_apex_monolith"
const DESK: String = "desk_basic"
const ENGINEER: String = "software_engineer"
const DESIGNER: String = "product_designer"
const PRODUCER: String = "producer"
const MINUTES_PER_DAY: int = 1440

var _ops: CompanyOperations
var _offices: OfficeOperations
var _company: CompanyData


func before_each() -> void:
	SimulationClock.stop()
	_start(LOFT)


func test_fitting_people_fill_areas() -> bool:
	_place_desks(4)
	_offices.paint_area(LOFT, 0, "development", _get_cells(Rect2i(0, 0, 2, 4)))
	_ops.place_item(LOFT, 0, "drawing_board", Vector2i(4, 2), 0)
	_offices.paint_area(LOFT, 0, "creative", _get_cells(Rect2i(2, 0, 4, 4)))
	_hire(DESIGNER)
	_hire(ENGINEER)
	var office: FloorOffice = _offices.get_office(LOFT, 0)
	check_equal(_get_area_type(_company.employees[0]), "creative", "The designer sits in the studio")
	check_equal(_get_area_type(_company.employees[1]), "development", "The engineer does not")
	check_equal(office.reports[0].fitting_people, 1, "Both areas know it")
	check(office.reports[0].speed_bonus > 0.0, "And are faster for it")
	_company.employees[1].area_id = office.slot.areas[1].area_id
	office = _offices.get_office(LOFT, 0)
	check_equal(_get_area_type(_company.employees[1]), "creative", "The player decides")
	check(_offices.find_post(_company, _company.employees[1]).is_pinned, "And it is remembered")
	check_equal(office.reports[0].status, AreaReport.EMPTY, "The other area shows that it is empty")
	return true


func test_status_tells_what_is_wrong() -> bool:
	_place_desks(2)
	_offices.paint_area(LOFT, 0, "testing", _get_cells(Rect2i(0, 0, 4, 3)))
	_hire(ENGINEER)
	var report: AreaReport = _offices.get_office(LOFT, 0).reports[0]
	check_equal(report.status, AreaReport.INCOMPLETE, "Testing needs more than a desk")
	check_equal(report.missing, ["a test bench"] as Array[String], "And says what")
	_ops.place_item(LOFT, 0, "test_bench", Vector2i(0, 2), 0)
	report = _offices.get_office(LOFT, 0).reports[0]
	check_equal(report.status, AreaReport.OK, "Now it runs")
	_offices.erase_area(LOFT, 0, _get_cells(Rect2i(2, 0, 2, 3)))
	_offices.erase_area(LOFT, 0, [Vector2i(0, 2), Vector2i(1, 0)])
	report = _offices.get_office(LOFT, 0).reports[0]
	check_equal(report.status, AreaReport.CROWDED, "Four cells are too few for one person")
	return true


func test_areas_change_the_result() -> bool:
	_add_rest_area()
	var plain: float = _measure_work("")
	var focused: float = _measure_work("development")
	check(focused > plain * 1.05, "An area for developers is faster (%.1f against %.1f hours)" % [focused, plain])
	return true


func test_testers_hunt_bugs() -> bool:
	_setup_job("testing", "test_bench", ENGINEER)
	var project: ProjectData = _start_project()
	project.set_bug_points(30.0)
	_advance_to(9)
	SimulationClock.advance_minutes(180)
	check(project.bug_points < 30.0, "Bugs disappear")
	check_equal(project.done_hours, 0.0, "But nobody builds meanwhile")
	return true


func test_marketing_makes_noise() -> bool:
	_setup_job("marketing", "campaign_board", PRODUCER)
	_advance_to(9)
	SimulationClock.advance_minutes(180)
	check(_company.market_reach > 0.0, "Without a product they talk about the company")
	var reach: float = _company.market_reach
	var project: ProjectData = _start_project()
	var hype: float = project.hype
	SimulationClock.advance_minutes(120)
	check(project.hype > hype, "With one they talk about the product")
	check_equal(_company.market_reach, reach, "Not about both")
	return true


func test_research_areas_research() -> bool:
	_setup_job("research", "research_bench", "data_scientist")
	_company.employees[0].area_id = GameState.real_estate.get_floor(LOFT, 0).areas[0].area_id
	var points: float = _company.research_points
	_advance_to(9)
	SimulationClock.advance_minutes(180)
	check(_company.research_points > points, "Whoever sits in the lab researches")
	return true


func test_server_rooms_compute_more() -> bool:
	_ops.place_item(LOFT, 0, "server_rack", Vector2i(0, 6), 0)
	var plain: float = _ops.get_server_capacity()
	_offices.paint_area(LOFT, 0, "servers", _get_cells(Rect2i(0, 6, 3, 4)))
	var open: float = _ops.get_server_capacity()
	check(open > plain, "A server room gets more out of a rack")
	_offices.build_walls(LOFT, 0, "wall_drywall", _ops.layout.get_outline(Vector2i(0, 6), Vector2i(3, 10)))
	_offices.build_walls(LOFT, 0, "door_wood", [Vector3i(3, 7, 1)])
	check(_ops.get_server_capacity() > open, "A closed one even more")
	return true


func test_people_take_breaks_and_return() -> bool:
	_place_desks(2)
	_hire(ENGINEER)
	_hire(DESIGNER)
	check(_offices.build_break_area(LOFT, 0), "The smallest office has room for a break area")
	check(_offices.get_office(LOFT, 0).has_complete_rest_area(), "With everything in it")
	_advance_to(9)
	var states: Dictionary = {}
	var sequence: Array[String] = []
	var routine: RoutineData = _company.employees[0].routine
	var lowest: float = 100.0
	var rested: float = 0.0
	for _step: int in 48:
		SimulationClock.advance_minutes(10)
		states[routine.state] = true
		if sequence.is_empty() or sequence.back() != routine.state:
			sequence.append(routine.state)
		lowest = minf(lowest, routine.get_average_need())
		if routine.state == RoutineData.RETURNING:
			rested = maxf(rested, routine.get_average_need())
	check(states.has(RoutineData.GOING) or states.has(RoutineData.RESTING), "People leave their desk: %s" % str(sequence))
	check(sequence.find(RoutineData.WORKING, sequence.find(RoutineData.RESTING)) > 0, "Rest and come back: %s" % str(sequence))
	check_equal(routine.strain, 0.0, "Nobody is worn out")
	_advance_to(18)
	check_equal(routine.state, RoutineData.AWAY, "In the evening everybody goes home")
	return true


func test_no_break_area_hurts_more_every_week() -> bool:
	_place_desks(2)
	_hire(ENGINEER)
	SimulationClock.advance_minutes(4 * MINUTES_PER_DAY)
	var routine: RoutineData = _company.employees[0].routine
	check_equal(routine.strain, 0.0, "The first days are free")
	SimulationClock.advance_minutes(5 * MINUTES_PER_DAY)
	var early: float = routine.strain
	check(early > 0.0, "Then people wear out")
	var post: StaffPost = _offices.find_post(_company, _company.employees[0])
	SimulationClock.advance_minutes(5 * MINUTES_PER_DAY)
	check(_company.employees.is_empty() or routine.strain > early, "More every day")
	_advance_to(16)
	check(_offices.get_condition_mult(post) < 1.0, "And work slower")
	check(not _offices.describe_wish(routine).is_empty(), "And tell what they miss")
	var tired: float = routine.strain
	check(_offices.build_break_area(LOFT, 0), "The player reacts")
	SimulationClock.advance_minutes(5 * MINUTES_PER_DAY)
	check(routine.strain < tired, "And people recover")
	return true


func test_strain_costs_morale() -> bool:
	_place_desks(1)
	_hire(ENGINEER)
	var tired: EmployeeData = _company.employees[0]
	var fresh: EmployeeData = _ops.staff.create_person()
	fresh.skills = tired.skills.duplicate()
	fresh.role_id = tired.role_id
	fresh.morale = 70.0
	tired.morale = 70.0
	tired.routine.strain = 60.0
	_company.employees.append(fresh)
	_ops.staff.tick_day(_company, 70.0, _offices.routine.get_morale_loss(1.0))
	check(tired.morale < fresh.morale, "Worn out people are unhappier")
	return true


func test_departments_rest_too() -> bool:
	_start(TOWER)
	_ops.fill_floor(TOWER, 0, DESK)
	_ops.departments.reorganize(_company)
	check(_ops.hire_batch(ENGINEER, 25), "A department joins")
	SimulationClock.advance_minutes(12 * MINUTES_PER_DAY)
	var crowd: RoutineData = GameState.real_estate.get_floor(TOWER, 0).crowd
	var strain: float = crowd.strain
	check(strain > 0.0, "A crowd without breaks wears out as well")
	for x: int in 9:
		for y: int in 4:
			_ops.remove_item(TOWER, 0, Vector2i(x, y))
	check(_offices.build_break_area(TOWER, 0), "With some desks gone there is room")
	_advance_to(11)
	SimulationClock.advance_minutes(240)
	check(crowd.on_break > 0.0, "A part of them is always away")
	check(crowd.on_break < _company.get_headcount() * 0.5, "But never all of them")
	SimulationClock.advance_minutes(6 * MINUTES_PER_DAY)
	check(crowd.strain < strain, "And they recover")
	return true


func test_autopilot_ceos_build_break_areas() -> bool:
	_start(TOWER)
	_place_desks(4)
	for _number: int in 4:
		_hire(ENGINEER)
	_offices.ensure_break_areas(_company)
	var office: FloorOffice = _offices.get_office(TOWER, 0)
	check(office.has_complete_rest_area(), "A CEO does not need to be told")
	var count: int = office.slot.grid_items.size()
	_offices.ensure_break_areas(_company)
	check_equal(office.slot.grid_items.size(), count, "Once is enough")
	return true


func test_what_people_do_is_said_in_words() -> bool:
	_place_desks(1)
	_hire(ENGINEER)
	var post: StaffPost = _offices.find_post(_company, _company.employees[0])
	var routine: RoutineData = _company.employees[0].routine
	var seen: Dictionary = {}
	for state: String in [
		RoutineData.AWAY, RoutineData.WORKING, RoutineData.GOING, RoutineData.RESTING, RoutineData.RETURNING,
	]:
		routine.state = state
		routine.need_id = "food"
		seen[_offices.describe_activity(post, routine, true)] = true
	check_equal(seen.size(), 5, "Every state reads differently: %s" % str(seen.keys()))
	return true


func _start(building_id: String) -> void:
	GameSession.start_new("Test Founder", "garage_hacker", {}, 11)
	GameSession.current.founder.personal_cash = 10000000.0
	_ops = GameSession.current.operations
	_offices = _ops.offices
	_ops.found_company("Studio", "games", 9000000.0)
	_ops.rent_floor(building_id, 0)
	_company = _ops.company


func _place_desks(count: int) -> void:
	for index: int in count:
		var cell: Vector2i = Vector2i((index % 3) * 2, floori(index / 3.0) * 4)
		check(_ops.place_item(_company.assigned_floors[0].building_id, 0, DESK, cell, 0), "Desk %d fits" % index)


func _add_rest_area() -> void:
	check(_offices.build_break_area(LOFT, 0), "The break area fits")


func _hire(role_id: String) -> void:
	var employee: EmployeeData = _ops.staff.create_person()
	employee.role_id = role_id
	for skill_id: String in ["engineering", "architecture", "ai_data", "product_ux", "leadership", "negotiation"]:
		employee.skills[skill_id] = 40.0
	employee.monthly_salary = 3000.0
	employee.morale = 70.0
	_ops.staff.hire(_company, employee, GameSession.current.get_day_number())


func _setup_job(type_id: String, item_id: String, role_id: String) -> void:
	_place_desks(1)
	_ops.place_item(LOFT, 0, item_id, Vector2i(2, 0), 0)
	_offices.paint_area(LOFT, 0, type_id, _get_cells(Rect2i(0, 0, 4, 3)))
	_hire(role_id)


## Hours of work one engineer gets done in a day, in an area of the given type or in none.
func _measure_work(type_id: String) -> float:
	_start(LOFT)
	_place_desks(1)
	_hire(ENGINEER)
	if not type_id.is_empty():
		_offices.paint_area(LOFT, 0, type_id, _get_cells(Rect2i(0, 0, 4, 3)))
	var project: ProjectData = _start_project()
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	return project.done_hours


func _start_project() -> ProjectData:
	var draft: Dictionary = _ops.projects.create_draft(_company.vertical_id)
	draft["name"] = "Office Simulator"
	check(_ops.start_project(draft), "The project starts: %s" % _ops.get_draft_blocker(draft))
	return _ops.get_active_project()


func _get_area_type(employee: EmployeeData) -> String:
	var post: StaffPost = _offices.find_post(_company, employee)
	return post.area.type_id if post != null and post.area != null else ""


func _get_cells(area: Rect2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			cells.append(Vector2i(x, y))
	return cells


func _advance_to(hour: int) -> void:
	while GameState.world_clock.hour != hour:
		SimulationClock.advance_minutes(60 - GameState.world_clock.minute)
