extends HeadlessTestCase
## Orbs on the screen stand for points of the simulation, no more and no less, and a full floor does
## not bury the game under them.

const LOFT: String = "bldg_starter_loft"
const TOWER: String = "bldg_apex_monolith"
const DESK: String = "desk_basic"
const FRAME: float = 1.0 / 60.0

var _root: GameRoot
var _ops: CompanyOperations


func before_each() -> void:
	SimulationClock.stop()
	GameSession.end_current()


func test_nothing_is_lost_on_the_way() -> bool:
	var feed: OrbFeed = OrbFeed.new({"default": 1.0, "marketing": 0.25})
	var received: Dictionary = {"design": 0.0, "bug": 0.0, "marketing": 0.0}
	var released: Dictionary = {"design": 0.0, "bug": 0.0, "marketing": 0.0}
	for hour: int in 12:
		feed.forget_sources()
		for person: String in ["ada", "ben", "cat"]:
			for type_id: String in received:
				var points: float = {"design": 4.37, "bug": 0.31, "marketing": 0.2}[type_id]
				feed.receive(type_id, points, person)
				received[type_id] += points
		feed.start_hour()
		for _minute: int in 60:
			feed.pass_time(1.0 / 60.0)
			# In some hours there is hardly time to show anything.
			for _orb: int in 1 if hour % 3 == 0 and _minute % 20 == 0 else (0 if hour % 3 == 0 else 3):
				var orb: Dictionary = feed.take(func(person: Variant) -> bool: return person != "cat")
				if orb.is_empty():
					break
				check(int(orb["value"]) >= 1, "Every orb is worth something")
				check(orb["source"] != "cat", "Whoever is away shows nothing")
				released[orb["type_id"]] += int(orb["value"]) * feed.get_unit(str(orb["type_id"]))
	for type_id: String in received:
		check(float(released[type_id]) > 0.0, "%s was shown" % type_id)
		check(
			absf(float(released[type_id]) + feed.get_waiting(type_id) - float(received[type_id])) < 0.001,
			"%s: shown and waiting add up to everything" % type_id
		)
	return true


func test_orbs_on_a_floor_are_the_points_of_its_people() -> bool:
	_open_office(4)
	var project: ProjectData = _ops.get_active_project()
	_advance_to(9)
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 0)
	var points_before: float = _ops.projects.points.get_built_points(project)
	var bugs_before: float = project.bug_points
	var log: Dictionary = _play(5 * 60, 0.5)
	var points: PointEngine = _ops.projects.points
	var shown: float = 0.0
	for type_id: String in log:
		check(points.get_type(type_id).has("label"), "%s is a known type" % type_id)
		shown += float(log[type_id]) if type_id != points.get_bug_id() else 0.0
	var waiting: float = 0.0
	for type_id: String in project.points:
		waiting += _root._orbs._staff_feed.get_waiting(type_id)
	var earned: float = points.get_built_points(project) - points_before
	check(shown > 10.0, "Orbs rose all the time (%d points)" % int(shown))
	check(absf(shown + waiting - earned) < 0.01, "They are exactly the points earned: %.2f and %.2f of %.2f" % [shown, waiting, earned])
	var bugs: float = float(log.get(points.get_bug_id(), 0.0)) + _root._orbs._staff_feed.get_waiting(points.get_bug_id())
	check(absf(bugs - (project.bug_points - bugs_before)) < 0.01, "The same goes for bugs")
	_end_game()
	return true


func test_nobody_shows_points_while_away_from_the_desk() -> bool:
	_open_office(2)
	_advance_to(11)
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 0)
	var crew: OfficeCrew = _root._get_office().get_crew()
	check(not crew.get_walkers().is_empty(), "There are people")
	# One result of two people is less than an orb, so they wait for a few.
	for _result: int in 6:
		_root._orbs._on_work_settled(true)
	for walker: StaffWalker in crew.get_walkers():
		walker.goal = Vector2i(1, 1)
		check(not _root._orbs._can_show(walker.post), "Not on a break")
	_root._orbs._staff_feed.pass_time(1.0)
	_root._orbs.advance(1.0)
	check_equal(_root._orb_layer.get_count(), 0, "So no orb rises")
	for walker: StaffWalker in crew.get_walkers():
		walker.goal = RoutineData.NO_SPOT
		walker.finish()
	_root._orbs._staff_feed.pass_time(1.0)
	_root._orbs.advance(1.0)
	check_equal(_root._orb_layer.get_count(), 1, "Back at the desk one does")
	_end_game()
	return true


func test_skipped_time_leaves_no_backlog() -> bool:
	_open_office(4)
	_advance_to(9)
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 0)
	var project: ProjectData = _ops.get_active_project()
	SimulationClock.advance_minutes(3 * 1440 + 180)
	var waiting: float = 0.0
	for type_id: String in project.points:
		waiting += _root._orbs.get_waiting(_ops.company.company_id, type_id)
	var earned: float = _ops.projects.points.get_built_points(project)
	check(waiting > 0.0 and waiting < earned * 0.15, "%.1f of %.1f points still wait" % [waiting, earned])
	_end_game()
	return true


func test_a_loaded_game_shows_orbs_right_away() -> bool:
	for slot_id: String in ["prepared_group", "prepared_big_tech"]:
		_root = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
		tree.root.add_child(_root)
		_root.load_game(SaveManager.read_slot(slot_id))
		_root.set_process(false)
		_root._orbs.set_process(false)
		_root._orb_layer.set_process(false)
		_ops = GameSession.current.operations
		# Ten game minutes are five seconds at normal speed, long before the next hour is settled.
		var log: Dictionary = _play(10, 2.0)
		check(not log.is_empty(), "%s: people show their work within seconds" % slot_id)
		_end_game()
	return true


func test_people_outside_of_the_picture_show_at_the_edge() -> bool:
	_start_game("games")
	var layer: OrbLayer = _root._orb_layer
	layer.size = Vector2(1600.0, 900.0)
	var picture: Rect2 = Rect2(Vector2.ZERO, layer.size)
	for spot: Vector2 in [Vector2(-2700.0, 90.0), Vector2(90000.0, 90000.0), Vector2(300.0, -500.0)]:
		layer.project = func(_place: Vector3) -> Vector2: return spot
		layer.clear()
		layer.add_orb("design", 1, "nobody", Vector3.ZERO)
		for _step: int in 5:
			layer.advance(0.13)
			check(picture.has_point(layer._get_position(layer._orbs[0])), "From %s the orb stays in sight" % spot)
	_end_game()
	return true


## A drawing does not hold its picture. Without somebody who does, it turns into a white square.
func test_pictures_of_orbs_stay_in_memory() -> bool:
	for type: Dictionary in OrbArt.get_types():
		var picture_id: String = OrbArt.PICTURE % type["type_id"]
		var rid: RID = OrbArt.get_picture(picture_id).get_rid()
		await tree.process_frame
		check(ResourceLoader.has_cached(GameArt.ART_PATH % [GameArt.ORBS, picture_id]), "%s stays loaded" % picture_id)
		check_equal(OrbArt.get_picture(picture_id).get_rid(), rid, "%s is the same picture as before" % picture_id)
	return true


func test_work_of_the_own_company_shows_within_the_hour() -> bool:
	_open_office(4)
	_advance_to(10)
	var project: ProjectData = _ops.get_active_project()
	var step: int = _ops.get_settle_minutes(_ops.company)
	for _step: int in 5:
		var before: float = project.progress_pct
		SimulationClock.advance_minutes(step)
		check(project.progress_pct > before, "It grows every %d minutes" % step)
	_ops.company.autopilot_enabled = true
	check_equal(_ops.get_settle_minutes(_ops.company), 60, "A CEO reports once an hour")
	_end_game()
	return true


func test_the_hud_follows_while_the_clock_stands_still() -> bool:
	_open_office(1)
	_root._hud.refresh()
	var project: ProjectData = _ops.get_active_project()
	project.set_bug_points(77.0)
	_root._hud._process(ExplorationHud.REFRESH_SECONDS)
	var row: HudProjectRow = (_root._hud._company_list._cards[_ops.company.company_id] as HudCompanyCard)._rows[project.project_id]
	check_equal(row._detail.text, "77 bugs", "Nobody has to wait for the next minute")
	_end_game()
	return true


func test_a_full_floor_respects_the_limit() -> bool:
	_start_game("games")
	_ops.rent_floor(TOWER, 0)
	_ops.fill_floor(TOWER, 0, DESK)
	_ops.departments.reorganize(_ops.company)
	var seats: int = _ops.get_workstation_count()
	check(_ops.hire_batch("software_engineer", seats), "The floor is full: %d people" % seats)
	for department: DepartmentData in _ops.company.departments:
		for skill_id: String in department.skills:
			department.skills[skill_id] = 95.0
	check(_ops.start_project(_ops.projects.create_draft("games")), "With a project")
	_ops.get_active_project().effort_hours = 1000000.0
	_advance_to(10)
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", TOWER, 0)
	var config: Dictionary = DataLoader.get_section("project_points", "orbs")
	for speed: float in [0.5, 2.0, 30.0]:
		var stats: Dictionary = {}
		var before: float = _ops.projects.points.get_built_points(_ops.get_active_project())
		_play(120, speed, stats)
		check(_ops.projects.points.get_built_points(_ops.get_active_project()) > before, "Everybody works")
		check(int(stats["orbs"]) > 0, "Speed %.1f shows orbs" % speed)
		check(int(stats["most"]) <= int(config["max_visible"]), "Speed %.1f: never more than %d at once, it was %d" % [
			speed, int(config["max_visible"]), int(stats["most"])
		])
		check(
			float(stats["orbs"]) <= float(config["max_per_second"]) * float(stats["seconds"]) + 1.0,
			"Speed %.1f: %d orbs in %.1f seconds" % [speed, int(stats["orbs"]), float(stats["seconds"])]
		)
	_end_game()
	return true


func test_the_founder_shows_points_at_home_and_in_the_cafe() -> bool:
	_start_game("saas")
	check(_ops.start_project(_ops.projects.create_draft("saas")), "A project")
	GameSession.current.founder.installed_hardware["computer"] = "pc_brickpad_refurbished"
	for place: Array in [["interior_apartment", "home_desk"], ["interior_byte_and_brew", "cafe_desk"]]:
		_root.enter_location(str(place[0]), _get_first_spawn(str(place[0])))
		GameSession.current.founder.set_vitals(100.0, 100.0, 0.0)
		var workspace: String = str(place[1])
		check(GameSession.current.start_work(workspace, 240, ActivityData.TARGET_PROJECT), "Work at %s" % workspace)
		var before: float = _ops.projects.points.get_built_points(_ops.get_active_project())
		var log: Dictionary = _play(240, 1.0)
		var shown: float = 0.0
		for type_id: String in log:
			shown += float(log[type_id]) if type_id != "bug" else 0.0
		var earned: float = _ops.projects.points.get_built_points(_ops.get_active_project()) - before
		check(shown > 0.0 and shown <= earned + 0.01, "%s: %d of %.1f points were shown" % [workspace, int(shown), earned])
		check(earned - shown < 5.0 + 1.0, "Only fractions still wait")
		GameSession.current.stop_activity()
	_end_game()
	return true


func test_watching_changes_nothing() -> bool:
	var results: Array[String] = []
	for is_watching: bool in [false, true]:
		_open_office(4)
		_advance_to(9)
		if is_watching:
			_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 0)
			_play(9 * 60, 5.0)
		else:
			# Walking in lifts the mood, whether anybody watches the orbs or not.
			_ops.walk_floor(_ops.company)
			SimulationClock.advance_minutes(9 * 60)
		var project: ProjectData = _ops.get_active_project()
		results.append(JSON.stringify([project.points, project.done_hours, project.bug_points], "", true, true))
		_end_game()
	check_equal(results[1], results[0], "The product does not care who looks")
	return true


func test_the_hud_counts_points_when_they_arrive() -> bool:
	_open_office(4)
	_advance_to(10)
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 0)
	SimulationClock.advance_minutes(60)
	var project: ProjectData = _ops.get_active_project()
	var company_id: String = _ops.company.company_id
	_root._hud.refresh()
	await tree.process_frame
	var row: HudProjectRow = (_root._hud._company_list._cards[company_id] as HudCompanyCard)._rows[project.project_id]
	check_equal(row._chip_labels.size(), 5, "One number per type")
	var shown: int = 0
	var earned: float = 0.0
	for type_id: String in row._chip_labels:
		shown += int((row._chip_labels[type_id] as Label).text)
		earned += float(project.points[type_id])
	check(shown < earned - 2.0, "Points in the air do not count yet (%d of %.1f)" % [shown, earned])
	check(row._stage.text.begins_with("Concept"), "It names the stage: %s" % row._stage.text)
	var chip: Control = row.get_orb_chip("design")
	check(_root._hud.get_orb_target(company_id, "design").distance_to(chip.get_global_rect().get_center()) < 1.0, "Orbs fly to their number")
	check(_root._hud.get_viewport_rect().has_point(_root._hud.get_orb_target("nobody", "design")), "Others stay on the screen")
	_end_game()
	return true


func test_the_row_stays_as_wide_as_the_list() -> bool:
	_start_game("games")
	_ops.start_project(_ops.projects.create_draft("games"))
	var project: ProjectData = _ops.get_active_project()
	for stage: ProjectData.Stage in [ProjectData.Stage.DEVELOPMENT, ProjectData.Stage.POLISH]:
		project.stage = stage
		for type_id: String in ["design", "art", "engineering", "story", "sound", "polish"]:
			project.points[type_id] = 98765.0
		project.hours_per_day = 0.7
		project.bug_points = 1234.0
		project.bugs = 1234
		_root._hud.refresh()
		await tree.process_frame
		var card: HudCompanyCard = _root._hud._company_list._cards[_ops.company.company_id]
		check(card.get_combined_minimum_size().x <= HudTracker.WIDTH, "It needs %d pixels" % int(card.get_combined_minimum_size().x))
	_end_game()
	return true


func test_every_type_has_a_picture_or_a_simple_shape() -> bool:
	var missing: Array[String] = []
	for type: Dictionary in OrbArt.get_types():
		if not GameArt.has(GameArt.ORBS, OrbArt.PICTURE % type["type_id"]):
			missing.append(str(type["type_id"]))
		check(Color.html_is_valid(str(type["color"])), "%s has a color for the simple shape" % type["type_id"])
	check_empty(missing, "Types without a picture")
	for strip: String in [OrbArt.ARRIVE_STRIP, OrbArt.FIXED_STRIP]:
		check(GameArt.has(GameArt.ORBS, strip), "The effect %s exists" % strip)
	return true


func test_the_projects_page_shows_points_and_takes_decisions() -> bool:
	_start_game("cloud")
	_ops.start_project(_ops.projects.create_draft("cloud"))
	var tab: ProjectsTab = ProjectsTab.new()
	tab.refresh = func() -> void: pass
	var column: BoxContainer = VBoxContainer.new()
	tab.build(column)
	check_equal(column.find_children("*", "OrbIcon", true, false).size(), 4, "Four types of a cloud")
	var buttons: Array[Button] = _find_buttons(column, "Choose")
	check_equal(buttons.size(), 3, "Three ways to work")
	buttons[1].pressed.emit()
	check_equal(str(_ops.get_active_project().stage_choices.get("concept", "")), "bold_idea", "The button decides")
	UiFactory.clear(column)
	tab.build(column)
	check_equal(_find_buttons(column, "Choose").size(), 0, "Only once")
	column.free()
	var commands: DebugCommands = DebugCommands.new()
	commands.finish_stage()
	check_equal(str(_ops.projects.points.get_phase(_ops.get_active_project())["phase_id"]), "production", "F1 jumps to the next stage")
	commands.finish_stage()
	commands.finish_stage()
	check_equal(_ops.get_active_project().stage, ProjectData.Stage.POLISH, "Up to the end")
	_end_game()
	return true


## Runs the game for some minutes, 60 frames per second, and returns the units that rose by type.
## speed is game minutes per real second.
func _play(minutes: int, minutes_per_second: float, stats: Dictionary = {}) -> Dictionary:
	var log: Dictionary = {}
	stats["orbs"] = 0
	stats["most"] = 0
	stats["seconds"] = 0.0
	var seen: Array[Dictionary] = []
	var due: float = 0.0
	var passed: int = 0
	# Slow clocks only need enough frames to show everything.
	var step: float = maxf(FRAME, 0.1 / minutes_per_second)
	var office: OfficeFloor = _root._get_office()
	while passed < minutes:
		due += step * minutes_per_second
		while due >= 1.0 and passed < minutes:
			due -= 1.0
			passed += 1
			SimulationClock.advance_minutes(1)
		if office != null:
			office.refresh_staff()
			office.get_crew().advance(step, 3.0)
		_root._orbs.advance(step)
		for orb: Dictionary in _root._orb_layer._orbs:
			if float(orb["age"]) == 0.0:
				seen.append(orb)
		_root._orb_layer.advance(step)
		stats["most"] = maxi(int(stats["most"]), _root._orb_layer.get_count())
		stats["seconds"] += step
	for orb: Dictionary in seen:
		log[orb["type_id"]] = float(log.get(orb["type_id"], 0.0)) + int(orb["value"]) * _root._orbs._staff_feed.get_unit(str(orb["type_id"]))
	stats["orbs"] = seen.size()
	return log


func _open_office(people: int) -> void:
	_start_game("games")
	_ops.rent_floor(LOFT, 0)
	for index: int in people:
		check(_ops.place_item(LOFT, 0, DESK, Vector2i((index % 3) * 2, floori(index / 3.0) * 4), 0), "Desk %d fits" % index)
		var employee: EmployeeData = _ops.staff.create_person()
		employee.role_id = ["software_engineer", "product_designer"][index % 2]
		for skill_id: String in ["engineering", "architecture", "ai_data", "product_ux", "leadership", "negotiation"]:
			employee.skills[skill_id] = 45.0
		employee.monthly_salary = 3000.0
		_ops.staff.hire(_ops.company, employee, GameSession.current.get_day_number())
	check(_ops.offices.build_break_area(LOFT, 0), "The break area fits")
	var draft: Dictionary = _ops.projects.create_draft("games")
	check(_ops.start_project(draft), "A project starts")
	_ops.get_active_project().effort_hours = 5000.0


func _start_game(vertical_id: String) -> void:
	_root = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(_root)
	_root._show_world(GameSession.start_new("Test Founder", "garage_hacker", {}, 17))
	_root.enter_location("interior_apartment", _get_first_spawn("interior_apartment"))
	# The test decides when time passes.
	_root.set_process(false)
	_root._orbs.set_process(false)
	_root._orb_layer.set_process(false)
	GameSession.current.founder.personal_cash = 10000000.0
	_ops = GameSession.current.operations
	_ops.found_company("Studio", vertical_id, 9000000.0)


func _end_game() -> void:
	SimulationClock.stop()
	_root.free()


func _get_first_spawn(location_id: String) -> String:
	var scene: Node = (load(str(SceneManager.find_location(location_id)["scene"])) as PackedScene).instantiate()
	var spawn: String = scene.get_node(WorldLocation.SPAWN_POINTS_NODE).get_child(0).name
	scene.free()
	return spawn


func _find_buttons(root_node: Node, text: String) -> Array[Button]:
	var found: Array[Button] = []
	for button: Button in root_node.find_children("*", "Button", true, false):
		if button.text == text:
			found.append(button)
	return found


func _advance_to(hour: int) -> void:
	var clock: WorldClockState = GameState.world_clock
	SimulationClock.advance_minutes(posmod(hour * 60 - clock.hour * 60 - clock.minute, 1440))
