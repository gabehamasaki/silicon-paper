extends HeadlessTestCase
## Saves continue exactly where they stopped, and broken files never harm the running game.

const DIRECTORY: String = "user://test_saves"
const SLOT: String = "slot_1"
const OLD_SAVE: String = "res://tests/support/save_version_1.save"
const POINTLESS_SAVE: String = "res://tests/support/save_version_3.save"
const MINUTES_PER_DAY: int = 1440

var _place: Dictionary = {"location_id": "district_street", "building_id": "", "floor_index": -1, "position": Vector3(1.5, 0.0, -2.0)}


func before_each() -> void:
	SimulationClock.stop()
	SaveManager.directory = DIRECTORY
	for slot: Dictionary in SaveManager.get_slots():
		if slot["can_delete"] and not (slot["header"] as Dictionary).is_empty():
			SaveManager.delete_slot(str(slot["slot_id"]))
	GameSession.end_current()


func test_every_saved_field_exists() -> bool:
	var session: GameSession = GameSession.start_new("Test Founder", "garage_hacker", {}, 1)
	var engines: Dictionary = session._get_saved_engines()
	for engine_id: String in engines:
		var engine: Object = engines[engine_id]
		for field: String in SaveCodec._get_saved_fields(engine):
			check(field in engine, "%s has %s" % [engine_id, field])
	return true


func test_loaded_game_continues_identically() -> bool:
	_load_prepared()
	check(SaveManager.save_game(SLOT, _place), "Saving works: %s" % SaveManager.last_error)
	var saved: String = _snapshot()
	SimulationClock.advance_minutes(75 * MINUTES_PER_DAY + 77)
	var expected: String = _snapshot()
	check(expected != saved, "The simulation went on")
	var place: Dictionary = SaveManager.apply(SaveManager.read_slot(SLOT))
	check_equal(place, _place, "The founder stands where they stood")
	check(_snapshot() == saved, "The loaded game equals the saved one")
	SimulationClock.advance_minutes(75 * MINUTES_PER_DAY + 77)
	check(_snapshot() == expected, "Both games have the same future")
	return true


func test_founder_life_is_saved() -> bool:
	var session: GameSession = GameSession.start_new("Solo", "garage_hacker", {}, 3)
	session.founder.installed_hardware["computer"] = "pc_brickpad_refurbished"
	session.accept_contract(session.freelance.offers[0].contract_id)
	check(session.start_work("home_desk", 240), "Work starts")
	SimulationClock.advance_minutes(60)
	var progress: float = session.freelance.active_contract.progress_hours
	check(SaveManager.save_game(SLOT, _place), "Saving during work")
	SaveManager.apply(SaveManager.read_slot(SLOT))
	var loaded: GameSession = GameSession.current
	check(loaded != session, "A new session")
	# The save format keeps 15 significant digits of a float.
	check(is_equal_approx(loaded.freelance.active_contract.progress_hours, progress), "The contract keeps its progress")
	check_equal(loaded.activity.elapsed_minutes, 60, "The founder still works")
	SimulationClock.advance_minutes(60)
	check(loaded.freelance.active_contract.progress_hours > progress, "And goes on")
	check_equal(session.freelance.active_contract.progress_hours, progress, "The old session is disconnected")
	return true


func test_broken_files_are_refused() -> bool:
	var session: GameSession = GameSession.start_new("Survivor", "garage_hacker", {}, 1)
	check(SaveManager.read_slot(SLOT).is_empty(), "An empty slot")
	SaveManager.save_game(SLOT, _place)
	var path: String = SaveManager.get_slot_path(SLOT)
	var content: String = FileAccess.get_file_as_string(path)
	for broken: String in [
		"", "nonsense", content.substr(0, content.length() >> 1), content.get_slice("\n", 0),
		content.get_slice("\n", 0) + "\n{}", content.replace('"save_version":5', '"save_version":999'),
		content.replace('"save_version":5', '"save_version":0'),
	]:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(broken)
		file.close()
		check(SaveManager.read_slot(SLOT).is_empty(), "Refused: %s" % broken.left(30))
		check(not SaveManager.last_error.is_empty(), "With a reason")
	check_equal(GameSession.current, session, "The running game stays")
	return true


func test_older_saves_are_migrated() -> bool:
	# This file was written before departments existed, and stays that way to prove the migration.
	var old_save: String = FileAccess.get_file_as_string(OLD_SAVE)
	check(old_save.get_slice("\n", 0).contains('"save_version":1,'), "The file is an old one")
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var file: FileAccess = FileAccess.open(SaveManager.get_slot_path(SLOT), FileAccess.WRITE)
	file.store_string(old_save)
	file.close()
	SaveManager.apply(SaveManager.read_slot(SLOT))
	check(not GameState.holding.companies.is_empty(), "It opens")
	for company: CompanyData in GameState.holding.companies:
		check(not company.is_departmental and company.departments.is_empty(), "%s starts without departments" % company.company_name)
	check(SaveManager.save_game(SLOT, _place), "It can be saved again")
	check(FileAccess.get_file_as_string(SaveManager.get_slot_path(SLOT)).contains('"save_version":5,'), "In the current format")
	SaveMigrations.migrate({}, 1)
	SaveMigrations.migrate({"state": {"holding": {"companies": "nonsense"}}}, 1)
	return true


func test_saves_without_points_go_on() -> bool:
	# Written before projects had points, with products in every stage.
	var old_save: String = FileAccess.get_file_as_string(POINTLESS_SAVE)
	check(old_save.get_slice("\n", 0).contains('"save_version":3,'), "The file is an old one")
	DirAccess.make_dir_recursive_absolute(DIRECTORY)
	var file: FileAccess = FileAccess.open(SaveManager.get_slot_path(SLOT), FileAccess.WRITE)
	file.store_string(old_save)
	file.close()
	var content: Dictionary = SaveManager.read_slot(SLOT)
	check(not content.is_empty(), "It opens: %s" % SaveManager.last_error)
	SaveManager.apply(content)
	var operations: CompanyOperations = GameSession.current.operations
	var running: int = 0
	for company: CompanyData in GameState.holding.companies:
		var project: ProjectData = operations.get_active_project(company)
		if project == null or project.done_hours <= 0.0:
			continue
		running += 1
		var quality: float = operations.projects.points.get_work_quality(project)
		check(quality > 5.0 and quality < 100.0, "%s keeps its quality of %.1f" % [project.project_name, quality])
		check(operations.get_estimated_score(project, company) > 5.0, "And its score")
		var before: float = operations.projects.points.get_built_points(project)
		var polish: float = float(project.points.get("polish", 0.0))
		var updated: int = project.update_points.size()
		SimulationClock.advance_minutes(3 * MINUTES_PER_DAY)
		check(
			operations.projects.points.get_built_points(project) > before or project.update_points.size() > updated
			or float(project.points.get("polish", 0.0)) > polish or project.is_launched,
			"And the team goes on with it"
		)
	check(running > 0, "There are projects to continue")
	return true


func test_an_update_survives_saving() -> bool:
	var session: GameSession = GameSession.start_new("Solo", "garage_hacker", {}, 3)
	session.founder.personal_cash = 100000.0
	session.operations.found_company("Solo", "games", 50000.0)
	session.operations.start_project(session.operations.projects.create_draft("games"))
	session.operations.rush_project(20.0)
	var project: ProjectData = session.operations.get_active_project()
	check(session.operations.launch_project(project.project_id), "Launched")
	check(session.operations.start_update(project.project_id), "An update starts")
	check(SaveManager.save_game(SLOT, _place), "Saved")
	SaveManager.apply(SaveManager.read_slot(SLOT))
	var operations: CompanyOperations = GameSession.current.operations
	check_equal(operations.company.launched_products[0], operations.get_active_project(), "It is still one product")
	operations.rush_project(20.0)
	check_equal(operations.company.launched_products[0].stage, ProjectData.Stage.LIVE, "Which can finish its update")
	return true


func test_every_prepared_save_opens() -> bool:
	for entry: Dictionary in DataLoader.get_entries("save_config", "prepared"):
		var content: Dictionary = SaveManager.read_slot(str(entry["slot_id"]))
		check(not content.is_empty(), "%s opens: %s" % [entry["slot_id"], SaveManager.last_error])
		SaveManager.apply(content)
		check(not GameState.holding.companies.is_empty(), "%s has companies" % entry["slot_id"])
	return true


func test_prepared_save_is_complete_and_read_only() -> bool:
	_load_prepared()
	check(not SaveManager.save_game("prepared_group", _place), "It cannot be overwritten")
	check(not SaveManager.delete_slot("prepared_group"), "Or deleted")
	var holding: HoldingData = GameState.holding
	var operations: CompanyOperations = GameSession.current.operations
	check(holding.has_hq() and holding.companies.size() == 5, "A group with five companies")
	var autopilots: int = 0
	var waiting_products: int = 0
	for company: CompanyData in holding.companies:
		autopilots += 1 if company.autopilot_enabled else 0
		var project: ProjectData = operations.get_active_project(company)
		# CEOs launch their own products.
		if not company.autopilot_enabled and project != null and project.stage == ProjectData.Stage.POLISH:
			waiting_products += 1
		check(not company.employees.is_empty() and company.cash > 0.0, "%s runs" % company.company_name)
		check(not company.launched_products.is_empty(), "%s has sold something" % company.company_name)
	check_equal(autopilots, 2, "Two companies run themselves")
	# The founder wakes up in the games studio, so the waiting product belongs to another company.
	check_equal(waiting_products, 1, "A product waits for its launch")
	check(GameState.real_estate.get_building("bldg_creative_studios").is_wholly_owned(), "An own building")
	return true


func test_the_playtest_saves_show_living_offices() -> bool:
	for slot_id: String in ["prepared_group", "prepared_big_tech"]:
		SaveManager.apply(SaveManager.read_slot(slot_id))
		var offices: OfficeOperations = GameSession.current.operations.offices
		var area_types: Dictionary = {}
		var unfinished: Array[String] = []
		for company: CompanyData in GameState.holding.companies:
			for office: FloorOffice in offices.get_company_offices(company):
				for report: AreaReport in office.reports:
					area_types[report.area.type_id] = true
					check(report.is_complete(), "%s: %s is complete" % [slot_id, offices.get_area_label(office.slot, report.area)])
				check(office.plan.get_sealed_rooms().is_empty(), "%s: every room has a door" % slot_id)
				if office.people > 0 and not office.has_complete_rest_area():
					unfinished.append(office.building.building_id)
					check(offices.has_grace(office.slot), "%s: there is time to build a break area" % slot_id)
		check_equal(area_types.size(), offices.areas.get_types().size(), "%s shows every kind of area" % slot_id)
		unfinished.sort()
		check_equal(unfinished, ["bldg_silicon_tower", "bldg_starter_loft"] as Array[String], "%s leaves two offices to the player" % slot_id)
	return true


func test_menu_saves_and_loads_through_the_game_scene() -> bool:
	var root: GameRoot = _open_game()
	check(root._main_menu.visible, "The game starts in the main menu")
	var content: Dictionary = SaveManager.read_slot("prepared_group")
	root.load_game(content)
	check(root._scene_manager.get_location() is OfficeFloor, "The founder wakes up in the office")
	check(root._player.global_position.is_equal_approx(content["place"]["position"]), "At the saved spot")
	check(not root._main_menu.visible and root._hud.visible, "The main menu is gone")
	for tab: String in CompanyOs.TABS:
		root._company_os.open()
		root._company_os._select_tab(tab)
		root._company_os._rebuild()
	root._company_os.close()
	root._pause_menu.open()
	root._on_save_requested(SLOT)
	root._pause_menu.close()
	check(not SaveManager.read_slot(SLOT).is_empty(), "The menu wrote the slot")
	GameSession.current.stop_activity()
	SimulationClock.advance_minutes(31 * MINUTES_PER_DAY)
	root._process(0.0)
	check(not SaveManager.read_slot(SaveManager.get_autosave_id()).is_empty(), "A new month writes the autosave")
	SimulationClock.stop()
	root.free()
	return true


func _open_game() -> GameRoot:
	var root: GameRoot = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(root)
	return root


func _load_prepared() -> void:
	var content: Dictionary = SaveManager.read_slot("prepared_group")
	check(not content.is_empty(), "The prepared save opens: %s" % SaveManager.last_error)
	SaveManager.apply(content)


func _snapshot() -> String:
	return JSON.stringify(JSON.from_native(GameSession.current.capture_state()), "", true, true)
