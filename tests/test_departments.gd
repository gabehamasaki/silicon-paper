extends HeadlessTestCase
## Companies that outgrow a floor run on departments without losing people, money or speed.

const SKYSCRAPER: String = "bldg_apex_monolith"
const DESK: String = "desk_basic"
const ENGINEER: String = "software_engineer"
const MINUTES_PER_DAY: int = 1440

var _operations: CompanyOperations
var _company: CompanyData
var _limit: int = 0


func before_each() -> void:
	SimulationClock.stop()
	GameSession.start_new("Test Founder", "garage_hacker", {}, 7)
	_operations = GameSession.current.operations
	_limit = _operations.departments.get_floor_limit()
	_company = _operations.adopt_company("Crowded Inc", "saas", 50000000.0, 40.0)
	_operations.rent_floor(SKYSCRAPER, 0, _company)
	_operations.fill_floor(SKYSCRAPER, 0, DESK)


func test_a_crowded_floor_becomes_departments() -> bool:
	check(_operations.get_workstation_count(_company) > _limit, "The floor seats more than the limit")
	_hire_by_name(_limit)
	check(not _company.is_departmental and not _operations.can_reorganize(_company), "The limit still fits by name")
	_hire_by_name(1)
	check(_company.is_departmental, "One more person and the company runs on departments")
	check_equal(_company.get_headcount(), _limit + 1, "Nobody got lost")
	check_equal(_company.employees.size(), _count_roles(), "Every role keeps one head")
	return true


func test_merging_keeps_money_and_skills() -> bool:
	_hire_by_name(20)
	var payroll: float = _operations.staff.get_total_salaries(_company)
	var skill_before: float = _get_skill_sum()
	_operations.departments.reorganize(_company)
	check(is_equal_approx(_operations.staff.get_total_salaries(_company), payroll), "The payroll stays the same")
	check(is_equal_approx(_get_skill_sum(), skill_before), "So does the knowledge of everybody together")
	for department: DepartmentData in _company.departments:
		var head: EmployeeData = _get_head(department.role_id)
		var skill_id: String = _operations.staff.get_role(department.role_id)["primary_skill"]
		check(float(head.skills[skill_id]) >= float(department.skills[skill_id]), "The best %s leads" % department.role_id)
	return true


func test_groups_join_and_leave() -> bool:
	check(not _operations.hire_batch(ENGINEER, 5, _company), "Small companies hire people, not batches")
	_operations.departments.reorganize(_company)
	var offer: Dictionary = _operations.get_batch_offer(ENGINEER, 10, _company)
	var cash: float = _company.cash
	check(_operations.hire_batch(ENGINEER, 10, _company), "Ten engineers join")
	check(is_equal_approx(_company.cash, cash - float(offer["fee"])), "For the fee on the button")
	check_equal(_company.get_headcount(), 10, "All of them count")
	var free_seats: int = _operations.get_workstation_count(_company) - 10
	check(not _operations.hire_batch(ENGINEER, free_seats + 1, _company), "Nobody works standing")
	check(not _operations.lay_off(ENGINEER, 11, _company), "Nobody can fire more people than there are")
	check(_operations.lay_off(ENGINEER, 4, _company), "Four leave")
	check_equal(_company.get_department(ENGINEER).headcount, 6, "Six stay")
	check(is_equal_approx(_company.get_department(ENGINEER).monthly_payroll, 6.0 * float(offer["monthly_salary"])), "And are paid")
	check(_operations.lay_off(ENGINEER, 6, _company), "The rest leaves")
	check(not _company.is_departmental and _company.departments.is_empty(), "An empty company starts over by name")
	_company.cash = 0.0
	_operations.departments.reorganize(_company)
	check(not _operations.hire_batch(ENGINEER, 1, _company), "The agency wants to be paid")
	return true


func test_first_month_is_paid_in_part() -> bool:
	var department: DepartmentData = DepartmentData.new()
	department.headcount = 2
	department.monthly_payroll = 6000.0
	department.recent_joins = {100: 3000.0}
	var engine: DepartmentEngine = _operations.departments
	check_equal(engine.get_salary_due(department, 30, 130), 6000.0, "A full month for both")
	check_equal(engine.get_salary_due(department, 30, 110), 4000.0, "Ten days for the new one")
	return true


func test_departments_work_like_the_people_in_them() -> bool:
	_hire_by_name(30)
	_start_project()
	var by_name: float = _work_one_day()
	before_each()
	_hire_by_name(30)
	_operations.departments.reorganize(_company)
	_start_project()
	var by_department: float = _work_one_day()
	check(by_name > 0.0, "The team makes progress")
	check(absf(by_department - by_name) < by_name * 0.1, "Departments are as fast (%.1f and %.1f hours)" % [by_department, by_name])
	return true


func test_unhappy_departments_shrink() -> bool:
	_operations.departments.reorganize(_company)
	_operations.hire_batch(ENGINEER, 25, _company)
	for _day: int in 120:
		_operations.departments.tick_day(_company, 0.0, GameSession.current.get_day_number())
	check(_company.get_headcount() < 25, "People leave an awful office")
	check(_company.get_headcount() >= 0, "But never more than there are")
	return true


func test_departments_survive_saving() -> bool:
	_operations.departments.reorganize(_company)
	_operations.hire_batch(ENGINEER, 10, _company)
	_operations.hire_batch("product_designer", 5, _company)
	var place: Dictionary = {"location_id": "district_street", "building_id": "", "floor_index": -1, "position": Vector3.ZERO}
	check(SaveManager.save_game("slot_1", place), "Saving works: %s" % SaveManager.last_error)
	var company_id: String = _company.company_id
	SimulationClock.advance_minutes(40 * MINUTES_PER_DAY)
	var expected: String = _describe(GameState.holding.get_company(company_id))
	SaveManager.apply(SaveManager.read_slot("slot_1"))
	var loaded: CompanyData = GameState.holding.get_company(company_id)
	check(loaded != _company and loaded.is_departmental, "The loaded company has departments")
	check_equal(loaded.get_headcount(), 15, "With everybody in them")
	for department: DepartmentData in loaded.departments:
		for joined_day: Variant in department.recent_joins:
			check(joined_day is int, "Days stay numbers")
	SimulationClock.advance_minutes(40 * MINUTES_PER_DAY)
	check_equal(_describe(loaded), expected, "Both games have the same future")
	return true


func test_crowds_need_few_actors() -> bool:
	_operations.departments.reorganize(_company)
	_operations.hire_batch(ENGINEER, 25, _company)
	_operations.hire_batch("producer", 20, _company)
	while not _operations.is_office_hour(GameState.world_clock.hour):
		SimulationClock.advance_minutes(60)
	var office: OfficeFloor = (load("res://src/world/locations/office_floor.tscn") as PackedScene).instantiate() as OfficeFloor
	office.assign_floor(SKYSCRAPER, 0)
	tree.root.add_child(office)
	await tree.process_frame
	var actors: int = 0
	var doubles: int = 0
	for child: Node in office._staff_root.get_children():
		actors += 1 if child is BaseActor3D else 0
		doubles += 1 if child is Sprite3D else 0
	check_equal(actors, int(DataLoader.get_catalog("department_rules")["unique_actors_per_floor"]), "A few people are unique")
	check_equal(actors + doubles, 45, "And every seat is taken")
	office.free()
	return true


func test_the_staff_page_runs_departments() -> bool:
	var column: VBoxContainer = VBoxContainer.new()
	tree.root.add_child(column)
	_operations.manage_company(_company.company_id)
	_operations.departments.reorganize(_company)
	var tab: StaffTab = StaffTab.new()
	tab.build(column)
	var hire_buttons: int = 0
	for button: Node in column.find_children("*", "Button", true, false):
		hire_buttons += 1 if (button as Button).text.begins_with("Hire 10") and not (button as Button).disabled else 0
	check_equal(hire_buttons, _operations.staff.get_roles().size(), "Every role can hire ten people")
	column.free()
	return true


func _hire_by_name(count: int) -> void:
	var goal: int = _company.get_headcount() + count
	for _round: int in 200:
		for candidate: EmployeeData in _operations.staff.candidates.duplicate():
			if _company.get_headcount() < goal:
				_operations.hire(candidate.employee_id, _company)
		if _company.get_headcount() >= goal:
			return
		_operations.refresh_applicants()
	check(false, "Enough applicants")


func _start_project() -> void:
	var draft: Dictionary = _operations.projects.create_draft(_company.vertical_id)
	draft["name"] = "Crowd Control"
	check(_operations.start_project(draft, _company), "The project starts: %s" % _operations.get_draft_blocker(draft, _company))


func _work_one_day() -> float:
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	var project: ProjectData = _operations.get_active_project(_company)
	return project.done_hours


func _get_skill_sum() -> float:
	var total: float = 0.0
	for employee: EmployeeData in _company.employees:
		for level: float in employee.skills.values():
			total += level
	for department: DepartmentData in _company.departments:
		for level: float in department.skills.values():
			total += level * department.headcount
	return total


func _get_head(role_id: String) -> EmployeeData:
	for employee: EmployeeData in _company.employees:
		if employee.role_id == role_id:
			return employee
	return null


func _count_roles() -> int:
	var roles: Dictionary = {}
	for employee: EmployeeData in _company.employees:
		roles[employee.role_id] = true
	return roles.size()


func _describe(target: CompanyData) -> String:
	var parts: PackedStringArray = ["%.0f" % target.cash]
	for department: DepartmentData in target.departments:
		parts.append("%s %d %.3f %.1f" % [department.role_id, department.headcount, department.morale, department.monthly_payroll])
	return ", ".join(parts)
