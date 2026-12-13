extends HeadlessTestCase
## Phase 2 flow through the real game scene: lobby, elevator, build mode, staff at desks, launch day
## and the awards ceremony.

const LOFT: String = "bldg_starter_loft"

var _root: GameRoot
var _ops: CompanyOperations


func before_each() -> void:
	SimulationClock.stop()


func test_every_building_can_be_entered_and_left() -> bool:
	for entrance: Dictionary in DataLoader.get_entries("locations", "building_entrances"):
		var building_id: String = entrance["building_id"]
		check(GameState.real_estate.get_building(building_id) != null, "Building %s exists" % building_id)
		var street: WorldLocation = _instantiate(str(entrance["location_id"]))
		check(street.has_node("SpawnPoints/from_%s" % building_id), "Street has an exit for %s" % building_id)
		var has_door: bool = false
		for interactable: InteractableComponent in street.get_node("Interactables").get_children():
			has_door = has_door or (
				interactable.interaction_type == InteractableComponent.TYPE_BUILDING
				and interactable.payload_id == building_id
			)
		check(has_door, "Street has a door to %s" % building_id)
		street.free()
	return true


func test_office_flow_through_the_game_scene() -> bool:
	_start_game()
	_ops.found_company("Studio", "games", 100000.0)
	_root.enter_location(SceneManager.LOBBY_LOCATION, "from_street", LOFT)
	check(_root._scene_manager.get_location() is BuildingLobby, "The lobby opens")
	_root._building_panel.open_building(LOFT, SceneManager.LOBBY_FLOOR)
	check(_root._building_panel.visible, "The elevator panel opens")
	_root._building_panel.close()
	_ops.rent_floor(LOFT, 1)
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 1)
	var office: OfficeFloor = _root._scene_manager.get_location() as OfficeFloor
	check(office != null, "The floor opens")
	_root._set_build_mode(true)
	check(_root.is_building() and office.build_grid.is_active, "Build mode starts on an own floor")
	office.build_grid.select_item("desk_basic")
	check(office.build_grid.place_at(Vector2i(0, 4)), "First desk")
	check(office.build_grid.place_at(Vector2i(4, 4)), "Second desk")
	check_equal(office.build_grid.get_node("Furniture").get_child_count(), 2, "Both desks are shown")
	_root._set_build_mode(false)
	check_equal(office.get_node("Staff").get_child_count(), 2, "Both desks are free to use")
	check(_ops.hire(_ops.staff.candidates[0].employee_id), "Somebody joins")
	GameState.world_clock.hour = 10
	office.refresh_staff()
	var actors: int = 0
	for child: Node in office.get_node("Staff").get_children():
		actors += 1 if child is BaseActor3D else 0
	check_equal(actors, 1, "The employee sits at a desk during office hours")
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 0)
	_root._set_build_mode(true)
	check(not _root.is_building(), "Floors of others cannot be furnished")
	_end_game()
	return true


func test_every_company_page_and_launch_day() -> bool:
	_start_game()
	for tab: String in CompanyOs.TABS:
		_root._company_os.open()
		_root._company_os._select_tab(tab)
		_root._company_os._rebuild()
	_ops.found_company("Studio", "games", 100000.0)
	_root._on_new_project_requested()
	check(_root._new_project_panel.visible, "The planning form opens")
	check(_ops.start_project(_root._new_project_panel._draft), "The default plan is valid")
	_root._new_project_panel.close()
	_ops.get_active_project().stage = ProjectData.Stage.POLISH
	for tab: String in CompanyOs.TABS:
		_root._company_os._select_tab(tab)
		_root._company_os._rebuild()
	check(_ops.launch_project(_ops.get_active_project().project_id), "Launch works")
	check(_root._review_panel.visible, "Reviews are shown")
	_root._review_panel.close()
	_root._company_os._select_tab(CompanyOs.TAB_PROJECTS)
	_root._company_os._rebuild()
	_end_game()
	return true


func test_group_through_the_game_scene() -> bool:
	_start_game()
	GameSession.current.founder.personal_cash = 50000000.0
	DebugCommands.new().unlock_all_perks()
	_ops.found_company("Studio", "games", 100000.0)
	var studio: CompanyData = _ops.company
	_ops.found_company("Lab", "ai", 100000.0)
	var lab: CompanyData = _ops.company
	check(_ops.group.charter_holding("Paper Group"), "The group is founded")
	check(_ops.group.buy_building(LOFT), "A whole building")
	check(_ops.group.assign_floor(LOFT, 0, studio), "One floor for the studio")
	check(_ops.group.sublease_floor(LOFT, 1), "One floor for a tenant")
	check(_ops.group.open_hq("bldg_silicon_tower", 0), "A leased headquarters")
	_ops.manage_company(lab.company_id)
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 0)
	check_equal(_ops.company, studio, "The laptop follows the founder into the office")
	for place: Array in [[LOFT, 0], [LOFT, 1], ["bldg_silicon_tower", 0], ["bldg_silicon_tower", 1]]:
		_root._building_panel.open_building(place[0], place[1])
		check(_root._building_panel.visible, "The elevator panel shows %s" % place[0])
		_root._building_panel.close()
	for company: CompanyData in [studio, lab] as Array[CompanyData]:
		_ops.manage_company(company.company_id)
		for tab: String in CompanyOs.TABS:
			_root._company_os.open()
			_root._company_os._select_tab(tab)
			_root._company_os._rebuild()
		_root._company_os.close()
		_root._on_new_project_requested()
		check(_root._new_project_panel.visible, "%s can plan a product" % company.company_name)
		_root._new_project_panel.close()
		_root._company_os.close()
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", "bldg_silicon_tower", 0)
	var office: OfficeFloor = _root._scene_manager.get_location() as OfficeFloor
	check((office.get_node("TenantSign") as Label3D).text.begins_with("Paper Group"), "The headquarters has a sign")
	GameState.holding.cash = 200000.0
	_root._set_build_mode(true)
	check(_root.is_building(), "The headquarters can be furnished")
	office.build_grid.select_item("rnd_lab")
	check(office.build_grid.place_at(Vector2i(2, 8)), "The lab fits")
	_root._set_build_mode(false)
	_root.enter_location("district_street", "from_%s" % LOFT)
	var facade_sign: BuildingSign = _root._scene_manager.get_location().find_child("ByteIncubator", true, false).get_node("Sign") as BuildingSign
	check_equal(facade_sign.text, "Paper Group", "The street shows the naming rights")
	_end_game()
	return true


func test_awards_evening() -> bool:
	_start_game()
	var hall: String = "interior_awards_hall"
	check(not SceneManager.is_open(hall, 20), "The hall is closed on normal days")
	GameState.world_clock.month = _ops.awards.get_month()
	GameState.world_clock.day = _ops.awards.get_day()
	GameState.world_clock.hour = 20
	_ops.awards.announce_nominees(GameState.world_clock.year, GameState.holding.companies, GameState.rivals)
	check(SceneManager.is_open(hall, 20), "The hall opens for the event")
	_root.enter_location(hall, "from_street")
	for npc_id: String in ["npc_victor_valvix", "npc_roxy_stone", "npc_uma_hard"]:
		check(_root._scene_manager.get_location().get_npc_actor(npc_id) != null, "%s attends" % npc_id)
	_root._awards_panel.open_ceremony()
	var press_count: int = 0
	while _root._awards_panel.visible and press_count < 20:
		_root._awards_panel._on_next_pressed()
		press_count += 1
	check_equal(press_count, _ops.awards.get_categories().size() * 2, "One envelope per category")
	check(not _ops.awards.has_pending_ceremony(), "The winners are final")
	_end_game()
	return true


func test_a_quiet_year_passes_without_a_company() -> bool:
	var session: GameSession = GameSession.start_new("Test Founder", "garage_hacker", {}, 3)
	SimulationClock.advance_minutes(13 * 30 * 1440)
	check(GameState.rivals.launched_rival_products.size() > 0, "Rivals release products")
	check(not session.operations.awards.winners.is_empty(), "The awards happen without the founder")
	return true


func _start_game() -> void:
	_root = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(_root)
	_root.start_game("Test Founder", "garage_hacker", {})
	GameSession.current.founder.personal_cash = 200000.0
	_ops = GameSession.current.operations


func _end_game() -> void:
	SimulationClock.stop()
	_root.free()


func _instantiate(location_id: String) -> WorldLocation:
	return (load(str(SceneManager.find_location(location_id)["scene"])) as PackedScene).instantiate() as WorldLocation
