extends HeadlessTestCase
## Products grow out of points that people earn: who earns them, what they are worth, the bugs that
## come along and the decisions on the way.

const LOFT: String = "bldg_starter_loft"
const TOWER: String = "bldg_apex_monolith"
const DESK: String = "desk_basic"
const ENGINEER: String = "software_engineer"
const DESIGNER: String = "product_designer"
const MINUTES_PER_DAY: int = 1440
const SKILLS: Array[String] = ["engineering", "architecture", "ai_data", "product_ux", "leadership", "negotiation"]

var _session: GameSession
var _ops: CompanyOperations
var _points: PointEngine
var _company: CompanyData


func before_each() -> void:
	SimulationClock.stop()
	_start("games")


func test_every_priority_has_a_type_and_every_phase_a_neutral_start() -> bool:
	for vertical_id: String in ["games", "saas", "cloud", "data", "ai"]:
		var seen: Dictionary = {}
		for slider_id: String in _ops.projects.get_slider_ids(vertical_id):
			var type_id: String = _points.get_part_type(slider_id)
			check(not _points.get_type(type_id).is_empty(), "%s becomes a known type" % slider_id)
			check(not seen.has(type_id), "%s of %s has a type of its own" % [slider_id, vertical_id])
			seen[type_id] = true
	var last_end: float = 0.0
	for phase: Dictionary in _points.get_phases():
		check(float(phase["until_share"]) > last_end, "%s comes after the one before" % phase["label"])
		last_end = phase["until_share"]
		for key: String in ["speed", "points", "bugs"]:
			check_equal(float(phase["options"][0].get(key, 1.0)), 1.0, "Deciding nothing in %s changes no %s" % [phase["label"], key])
		for policy_id: String in _ops.group.autopilot.get_policies():
			var choice: String = _ops.group.autopilot.get_policies()[policy_id]["stage_choices"][phase["phase_id"]]
			var known: bool = phase["options"].any(func(option: Dictionary) -> bool: return option["option_id"] == choice)
			check(known, "%s knows what to do in %s" % [policy_id, phase["label"]])
	check_equal(last_end, 1.0, "The last phase ends with the development")
	return true


func test_a_founder_alone_makes_and_launches_the_first_product() -> bool:
	for vertical_id: String in ["games", "saas", "cloud", "data", "ai"]:
		_start(vertical_id)
		_session.founder.installed_hardware["computer"] = "pc_brickpad_refurbished"
		var project: ProjectData = _start_project()
		check(_company.assigned_floors.is_empty() and _company.get_headcount() == 0, "No office and nobody else")
		for _hour: int in 24 * 90:
			if project.stage == ProjectData.Stage.POLISH:
				break
			if _session.activity == null:
				check(_session.start_routine(30), "The founder lives and works")
			SimulationClock.advance_minutes(60)
		check_equal(project.stage, ProjectData.Stage.POLISH, "%s: it gets finished" % vertical_id)
		for slider_id: String in project.slider_values:
			check(float(project.points.get(_points.get_part_type(slider_id), 0.0)) > 0.0, "%s has points for %s" % [vertical_id, slider_id])
		check(project.bugs > 0, "Nobody works without bugs")
		check(_ops.founder_output.size() > project.slider_values.size(), "Everything came from the founder")
		_session.stop_activity()
		check(_ops.launch_project(project.project_id), "And launched")
	return true


func test_whoever_rests_earns_nothing() -> bool:
	_open_office([ENGINEER, DESIGNER])
	var project: ProjectData = _start_project()
	SimulationClock.advance_minutes(_minutes_until(10))
	var before: float = _points.get_built_points(project)
	for employee: EmployeeData in _company.employees:
		employee.routine.state = RoutineData.RESTING
		employee.routine.worked_minutes = 0.0
		# Nobody asks them again before the hour is over.
		employee.routine.booked_minutes = 120.0
	SimulationClock.advance_minutes(60)
	check_equal(_points.get_built_points(project), before, "An hour on the sofa builds nothing")
	for post: StaffPost in _ops.offices.get_office(LOFT, 0).named_posts:
		check(post.output.is_empty(), "And nobody has anything to show")
	for employee: EmployeeData in _company.employees:
		employee.routine.state = RoutineData.WORKING
		employee.routine.booked_minutes = 0.0
	SimulationClock.advance_minutes(60)
	check(_points.get_built_points(project) > before, "Back at the desk it goes on")
	var employee: EmployeeData = _company.employees[0]
	var post: StaffPost = _ops.offices.find_post(_company, employee)
	var hours: Dictionary = {}
	for _hour: int in 6:
		var rested: int = 0
		for _step: int in 6:
			SimulationClock.advance_minutes(10)
			rested += 1 if employee.routine.is_on_break() else 0
		var earned: float = 0.0
		for type_id: String in post.output:
			earned += float(post.output[type_id])
		hours[rested] = maxf(float(hours.get(rested, 0.0)), earned)
	var longest: int = hours.keys().max()
	check(longest > 0 and float(hours[longest]) < float(hours[0]), "An hour with a break earns less: %s" % hours)
	return true


func test_what_people_show_is_what_the_product_gets() -> bool:
	_open_office([ENGINEER, DESIGNER, ENGINEER])
	var project: ProjectData = _start_project()
	SimulationClock.advance_minutes(_minutes_until(9))
	var step: int = _ops.get_settle_minutes(_company)
	for _step: int in 30:
		var before: Dictionary = project.points.duplicate()
		var bugs_before: float = project.bug_points
		SimulationClock.advance_minutes(step)
		var shown: Dictionary = {}
		for post: StaffPost in _ops.offices.get_office(LOFT, 0).named_posts:
			for type_id: String in post.output:
				shown[type_id] = float(shown.get(type_id, 0.0)) + float(post.output[type_id])
		for type_id: String in project.points:
			var gained: float = float(project.points[type_id]) - float(before.get(type_id, 0.0))
			check(is_equal_approx(gained, float(shown.get(type_id, 0.0))), "Every point of %s has an owner" % type_id)
		check(is_equal_approx(project.bug_points - bugs_before, float(shown.get("bug", 0.0))), "So has every bug")
	return true


func test_people_earn_what_they_are_good_at() -> bool:
	var coder: Dictionary = _create_skills(10.0)
	coder["engineering"] = 60.0
	var designer: Dictionary = _create_skills(10.0)
	designer["product_ux"] = 60.0
	var by_coder: Dictionary = _build(coder).points
	var by_designer: Dictionary = _build(designer).points
	check(float(by_coder["engineering"]) > float(by_designer["engineering"]) * 1.2, "Engineers earn more engineering points")
	check(float(by_designer["art"]) > float(by_coder["art"]) * 1.2, "Designers earn more art points")
	return true


func test_different_points_change_the_quality() -> bool:
	var project: ProjectData = _build(_create_skills(40.0))
	project.set_bug_points(0.0)
	var ideal: Dictionary = _ops.projects.get_sub_type(project.sub_type)["ideal"]
	var total: float = _points.get_built_points(project)
	var ideal_total: float = 0.0
	for value: float in ideal.values():
		ideal_total += value
	for slider_id: String in ideal:
		project.points[_points.get_part_type(slider_id)] = total * float(ideal[slider_id]) / ideal_total
	var right_mix: float = _ops.get_estimated_score(project)
	for type_id: String in project.points:
		project.points[type_id] = 0.0
	project.points["sound"] = total
	check(_ops.get_estimated_score(project) < right_mix - 5.0, "As many points of the wrong kind are worth less")
	for type_id: String in project.points:
		project.points[type_id] = float(project.points[type_id]) * 0.5
	check(_ops.get_estimated_score(project) < right_mix - 10.0, "And fewer points even less")
	var strong: float = _ops.get_estimated_score(_build(_create_skills(40.0)))
	var weak: float = _ops.get_estimated_score(_build(_create_skills(20.0)))
	check(strong > weak + 5.0, "Better people make a better product")
	return true


func test_bugs_appear_while_people_build() -> bool:
	var project: ProjectData = _start_project()
	var last: float = 0.0
	for _step: int in 5:
		_ops.projects.work(project, _create_skills(30.0), 10.0, 1.0, 1.0)
		check(project.bug_points > last, "More work, more bugs")
		last = project.bug_points
	check(project.stage == ProjectData.Stage.DEVELOPMENT, "Long before it is finished")
	check(_build(_create_skills(20.0)).bug_points > _build(_create_skills(60.0)).bug_points, "Beginners make more of them")
	return true


func test_stages_shift_the_work_and_decisions_matter() -> bool:
	var project: ProjectData = _start_project()
	check_equal(str(_points.get_phase(project)["phase_id"]), "concept", "It starts with an idea")
	_ops.projects.work(project, _create_skills(40.0), 20.0, 1.0, 1.0)
	var early: float = float(project.points["design"]) / float(project.points["sound"])
	while str(_points.get_phase(project)["phase_id"]) != "finishing":
		_ops.projects.work(project, _create_skills(40.0), 5.0, 1.0, 1.0)
	var before: Dictionary = project.points.duplicate()
	_ops.projects.work(project, _create_skills(40.0), 20.0, 1.0, 1.0)
	var late: float = (float(project.points["design"]) - float(before["design"])) / (float(project.points["sound"]) - float(before["sound"]))
	check(early > late * 2.0, "First the design, in the end the sound")
	var plain: ProjectData = _build(_create_skills(40.0))
	var bold: ProjectData = _build(_create_skills(40.0), {"concept": "bold_idea", "production": "review", "finishing": "one_more"})
	var rushed: ProjectData = _build(_create_skills(40.0), {"concept": "borrow", "production": "crunch", "finishing": "cut"})
	check(_points.get_built_points(bold) > _points.get_built_points(plain), "Ambition earns more points")
	check(_points.get_built_points(rushed) < _points.get_built_points(plain), "Haste earns fewer")
	check(rushed.bug_points > plain.bug_points, "And leaves more bugs")
	return true


func test_decisions_are_optional_and_final() -> bool:
	var project: ProjectData = _start_project()
	check(_points.has_open_choice(project), "There is something to decide")
	check(not _ops.choose_stage_option("crunch"), "But nothing of a later stage")
	check(_ops.choose_stage_option("bold_idea"), "One choice")
	check(not _ops.choose_stage_option("borrow"), "Cannot be taken back")
	check_equal(str(_points.get_option(project, 0)["option_id"]), "bold_idea", "It stays")
	var undecided: ProjectData = _build(_create_skills(40.0))
	var neutral: ProjectData = _build(_create_skills(40.0), {"concept": "follow_plan", "production": "steady", "finishing": "as_planned"})
	check_equal(undecided.points, neutral.points, "Deciding nothing is the first option")
	check_equal(undecided.stage, ProjectData.Stage.POLISH, "And stops nothing")
	return true


func test_a_lot_of_work_at_once_counts_like_small_steps() -> bool:
	var choices: Dictionary = {"concept": "borrow", "production": "review", "finishing": "one_more"}
	var slow: ProjectData = _build(_create_skills(40.0), choices, 0.5)
	var fast: ProjectData = _build(_create_skills(40.0), choices, 100000.0)
	check(is_equal_approx(slow.bug_points, fast.bug_points), "The same bugs")
	for type_id: String in slow.points:
		check(absf(float(slow.points[type_id]) - float(fast.points[type_id])) < 0.01, "The same %s" % type_id)
	return true


func test_time_speed_does_not_change_the_result() -> bool:
	var results: Array[String] = []
	for step: int in [1, 7, 60, 4320]:
		_start("games")
		_open_office([ENGINEER, DESIGNER, ENGINEER])
		_start_project()
		@warning_ignore("integer_division")
		for _index: int in 4320 / step:
			SimulationClock.advance_minutes(step)
		SimulationClock.advance_minutes(4320 % step)
		results.append(JSON.stringify(GameSession.current.capture_state(), "", true, true))
	for index: int in range(1, results.size()):
		check(results[index] == results[0], "Step size %d gives the same world" % index)
	return true


func test_departments_earn_points_for_the_whole_crew() -> bool:
	_start("ai")
	_ops.rent_floor(TOWER, 0)
	_ops.fill_floor(TOWER, 0, DESK)
	_ops.departments.reorganize(_company)
	check(_ops.hire_batch(ENGINEER, 25), "A department joins")
	var project: ProjectData = _start_project()
	SimulationClock.advance_minutes(_minutes_until(9) + _ops.get_settle_minutes(_company))
	var shown: float = 0.0
	var office: FloorOffice = _ops.offices.get_office(TOWER, 0)
	for crew: Dictionary in office.member_groups:
		var post: StaffPost = crew["post"]
		check_equal(office.get_crew_posts(post).size(), int(crew["people"]), "Everybody of the crew is found")
		for type_id: String in post.output:
			shown += float(post.output[type_id]) if type_id != "bug" else 0.0
	check(shown > 0.0 and is_equal_approx(shown, _points.get_built_points(project)), "The crews did all of it")
	return true


func test_ceos_decide_by_their_policy() -> bool:
	_start("games")
	_open_office([ENGINEER, DESIGNER])
	var project: ProjectData = _start_project()
	_company.autopilot_policy = "QUALITY_FIRST"
	_company.autopilot_enabled = true
	_ops.group.autopilot.run_day(_company, _ops.staff.create_person())
	check_equal(str(project.stage_choices.get("concept", "")), "bold_idea", "Quality first chases the bold idea")
	return true


func test_updates_earn_points_too() -> bool:
	var gains: Array[float] = []
	for level: float in [10.0, 60.0]:
		var project: ProjectData = _build(_create_skills(40.0))
		check(_ops.launch_project(project.project_id), "Launched")
		project.current_score = 50.0
		check(_ops.start_update(project.project_id), "The team goes back to it")
		while not _ops.projects.is_update_finished(project):
			_ops.projects.work(project, _create_skills(level), 5.0, 1.0, 1.0)
		check(not project.update_points.is_empty(), "An update is made of points as well")
		_ops.projects.finish_update(_company, project)
		gains.append(project.current_score - 50.0)
	check(gains[1] > gains[0], "Better points, better update")
	return true


func test_the_player_knows_how_much_is_left() -> bool:
	_open_office([ENGINEER, DESIGNER])
	var project: ProjectData = _start_project()
	check_equal(_points.get_days_left(project), -1, "On the first day nobody knows")
	SimulationClock.advance_minutes(MINUTES_PER_DAY * 4)
	var expected: int = _points.get_days_left(project)
	check(expected > 0, "Then there is an estimate")
	var days: int = 0
	while project.stage == ProjectData.Stage.DEVELOPMENT and days < 400:
		SimulationClock.advance_minutes(MINUTES_PER_DAY)
		days += 1
	check(absf(days - expected) <= maxf(expected * 0.2, 3.0), "Which is about right (%d days, it took %d)" % [expected, days])
	return true


## Starts over with a new company.
func _start(vertical_id: String) -> void:
	GameSession.end_current()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 11)
	_session.founder.personal_cash = 10000000.0
	_ops = _session.operations
	_points = _ops.projects.points
	_ops.found_company("Studio", vertical_id, 9000000.0)
	_company = _ops.company


func _open_office(role_ids: Array[String]) -> void:
	_ops.rent_floor(LOFT, 0)
	for index: int in role_ids.size():
		check(_ops.place_item(LOFT, 0, DESK, Vector2i((index % 3) * 2, floori(index / 3.0) * 4), 0), "Desk %d fits" % index)
		var employee: EmployeeData = _ops.staff.create_person()
		employee.role_id = role_ids[index]
		employee.skills = _create_skills(20.0)
		employee.skills[_ops.staff.get_role(role_ids[index])["primary_skill"]] = 50.0
		employee.monthly_salary = 3000.0
		employee.morale = 70.0
		_ops.staff.hire(_company, employee, _session.get_day_number())
	check(_ops.offices.build_break_area(LOFT, 0), "The break area fits")


func _start_project() -> ProjectData:
	check(_ops.start_project(_ops.projects.create_draft(_company.vertical_id)), "A project starts")
	return _ops.get_active_project()


## A finished product made by one person with these skills.
func _build(skills: Dictionary, choices: Dictionary = {}, hours_at_once: float = 3.0) -> ProjectData:
	_company.active_projects.clear()
	var project: ProjectData = _start_project()
	project.stage_choices = choices
	while project.stage == ProjectData.Stage.DEVELOPMENT:
		_ops.projects.work(project, skills, hours_at_once, 1.0, 1.0)
	project.polish_hours = 0.0
	return project


func _create_skills(level: float) -> Dictionary:
	var skills: Dictionary = {}
	for skill_id: String in SKILLS:
		skills[skill_id] = level
	return skills


func _minutes_until(hour: int) -> int:
	var clock: WorldClockState = GameState.world_clock
	return posmod(hour * 60 - clock.hour * 60 - clock.minute, MINUTES_PER_DAY)
