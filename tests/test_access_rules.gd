extends HeadlessTestCase
## Going places: the phone only reads, decisions need the right desk, work at home needs a
## computer, and executives answer the phone.

const LOFT: String = "bldg_starter_loft"
const TOWER: String = "bldg_silicon_tower"
const COMPUTER: String = "pc_brickpad_refurbished"
const COMPANY_PAGES: Array[String] = ["Company", "Projects", "Staff", "Offices", "Research"]

var _session: GameSession
var _ops: CompanyOperations
var _access: AccessRules
var _root: GameRoot


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 5)
	_ops = _session.operations
	_access = AccessRules.new(_session)
	_session.founder.personal_cash = 50000000.0


func test_catalog_is_consistent() -> bool:
	var page_ids: Array[String] = []
	for page: Dictionary in DataLoader.get_entries("access_rules", "pages"):
		page_ids.append(str(page["page_id"]))
	check_equal(page_ids.size(), CompanyOs.TABS.size(), "Every page of the window has a rule")
	for tab: String in CompanyOs.TABS:
		check(page_ids.has(tab), "Page %s has a rule" % tab)
	var reachable: Dictionary = {}
	for station_id: String in AccessRules.get_station_ids():
		check(_access.enter(station_id), "Station %s opens" % station_id)
		check(not _access.get_title().is_empty() and not _access.get_intro().is_empty(), "%s is described" % station_id)
		for page_id: String in _access.get_pages():
			check(page_ids.has(page_id), "%s shows the known page %s" % [station_id, page_id])
			if station_id != AccessRules.get_default_station_id():
				reachable[page_id] = true
	_access.enter(AccessRules.get_default_station_id())
	for page_id: String in page_ids:
		check(reachable.has(page_id) or _access.can_act(page_id, null), "%s can be used somewhere" % page_id)
		check(_access.get_pages().has(page_id), "The phone shows %s" % page_id)
	for entry: Dictionary in DataLoader.get_entries("access_rules", "remote_access"):
		check(not DataLoader.find_entry("executives", "roles", "role_id", str(entry["role_id"])).is_empty(), "Role exists")
	for workspace: Dictionary in DataLoader.get_entries("locations", "workspaces"):
		if workspace.has("station_id"):
			check(AccessRules.get_station_ids().has(str(workspace["station_id"])), "Workspace station exists")
	check(not _access.enter("nowhere"), "Unknown stations are refused")
	return true


func test_work_at_home_needs_a_computer() -> bool:
	_session.founder.personal_cash = 5000.0
	check(not AccessRules.has_computer(_session.founder), "A new founder owns no computer")
	_session.accept_contract(_session.freelance.offers[0].contract_id)
	check(not _session.get_workspace_blocker("home_desk").is_empty(), "The home desk says why")
	check(not _session.start_work("home_desk", 60), "No work at home without a computer")
	check(not _session.start_routine(1), "No routine at home either")
	check(not _session.buy_hardware("cpu_intellix_kora_u9"), "Parts need a computer")
	check(_session.start_work("cafe_desk", 60), "The rented computer of the cafe works")
	_session.stop_activity()
	check(_session.buy_hardware(COMPUTER), "A computer is bought")
	check(AccessRules.has_computer(_session.founder), "And owned")
	check(_session.buy_hardware("cpu_intellix_kora_u9"), "Now parts can be bought")
	check(_session.start_work("home_desk", 60), "Work at home starts")
	_session.stop_activity()
	check(_session.start_routine(1), "And so does the routine")
	for shop: Dictionary in DataLoader.get_entries("shops", "shops"):
		for item_id: String in shop["hardware_ids"]:
			var item: Dictionary = DataLoader.find_entry("parody_registry", "hardware_items", "item_id", item_id)
			check(not item.is_empty(), "%s is in the catalog" % item_id)
	return true


func test_phone_reads_and_desks_decide() -> bool:
	check_equal(_access.get_station_id(), "phone", "Rules start on the phone")
	for page_id: String in ["Skills", "Perks", "Releases"]:
		check(_access.can_act(page_id, null), "%s works on the phone" % page_id)
	for page_id: String in ["Contracts", "Company", "Finance", "Market", "Group", "Executives"]:
		check(not _access.can_act(page_id, null), "%s only reads on the phone" % page_id)
		check(not _access.get_hint(page_id, null).is_empty(), "%s says where to go" % page_id)
	_access.enter("computer")
	check(_access.can_act("Contracts", null) and _access.can_act("Company", null), "A computer founds companies")
	check(not _access.get_pages().has("Finance"), "A computer is no bank")
	_ops.found_company("Studio", "games", 100000.0)
	var studio: CompanyData = _ops.company
	check(not AccessRules.has_office(studio), "A new company has no office")
	for page_id: String in COMPANY_PAGES:
		check(_access.can_act(page_id, studio), "%s of a company without office is done at a computer" % page_id)
	check(_ops.rent_floor(LOFT, 0), "An office is rented")
	check(AccessRules.has_office(studio), "Now it has one")
	for page_id: String in COMPANY_PAGES:
		check(not _access.can_act(page_id, studio), "%s moved to the office" % page_id)
		check(_access.get_hint(page_id, studio).contains("Studio"), "The hint names the company")
	check_equal(AccessRules.get_floor_station_id(_ops.get_floor_tenant(LOFT, 0)), "office", "Its floor has an office terminal")
	check_equal(AccessRules.get_floor_station_id(_ops.get_floor_tenant(LOFT, 1)), "", "An empty floor has none")
	_access.enter("office", studio.company_id)
	for page_id: String in COMPANY_PAGES:
		check(_access.can_act(page_id, studio), "%s works at the office terminal" % page_id)
	var other: CompanyData = CompanyData.new()
	other.company_id = "someone_else"
	check(not _access.can_act("Projects", other), "The terminal serves its own company only")
	_access.enter("bank")
	check(_access.can_act("Finance", studio) and _access.can_act("Group", studio), "The bank handles shares and charters")
	check(not _access.can_act("Projects", studio), "And nothing else")
	return true


func test_executives_answer_the_phone() -> bool:
	for node: Dictionary in _session.research.get_player_nodes():
		_unlock(str(node["id"]))
	_ops.found_company("Studio", "games", 500000.0)
	var studio: CompanyData = _ops.company
	_ops.rent_floor(LOFT, 0)
	_ops.found_company("Lab", "ai", 500000.0)
	var lab: CompanyData = _ops.company
	var group: GroupOperations = _ops.group
	check(group.charter_holding("Paper Group"), "Charter")
	group.invest(5000000.0)
	check(group.open_hq(TOWER, 0), "Headquarters")
	check_equal(AccessRules.get_floor_station_id(_ops.get_floor_tenant(TOWER, 0)), "headquarters", "It has a boardroom")
	_access.enter("headquarters", GameState.HOLDING_ENTITY_ID)
	for page_id: String in ["Group", "Executives", "Market", "Research"]:
		check(_access.can_act(page_id, studio), "%s works in the boardroom" % page_id)
	check_equal(_access.get_tab_scope(), AccessRules.TAB_SCOPE_HOLDING, "The boardroom shows the group half of a page")
	_access.enter("phone")
	check(not _access.can_act("Projects", studio), "Without a CEO the phone only reads")
	check(group.hire_executive(_find_executive(ExecutiveEngine.ROLE_CEO).employee_id, studio), "A CEO signs")
	for page_id: String in COMPANY_PAGES:
		check(_access.can_act(page_id, studio), "The CEO takes calls about %s" % page_id)
	check(not _access.can_act("Projects", lab), "But only for the company they run")
	check(not _access.can_act("Finance", studio), "A CEO is no CFO")
	check(group.hire_executive(_find_executive(ExecutiveEngine.ROLE_CFO).employee_id), "A CFO signs")
	check(_access.can_act("Finance", studio) and _access.can_act("Group", studio), "The CFO takes calls about money")
	check(not _access.can_act("Market", studio), "Takeovers still need the boardroom")
	check(group.hire_executive(_find_executive(ExecutiveEngine.ROLE_LEGAL).employee_id), "A lawyer signs")
	check(_access.can_act("Market", studio), "The lawyer takes calls about takeovers")
	check(not _access.can_act("Executives", studio), "Executives are always met in person")
	return true


func test_stations_through_the_game_scene() -> bool:
	_root = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(_root)
	_root.start_game("Test Founder", "garage_hacker", {})
	_session = GameSession.current
	_ops = _session.operations
	_session.founder.personal_cash = 50000000.0
	var company_os: CompanyOs = _root._company_os
	_root._toggle_company_os()
	check(company_os.visible, "The key takes out the phone")
	check_equal(company_os.get_access().get_station_id(), "phone", "It is the phone")
	company_os._select_tab(CompanyOs.TAB_CONTRACTS)
	check_equal(_count_enabled(company_os, "Accept"), 0, "Contracts cannot be accepted on the phone")
	company_os.close()
	_root._activity_menu.open_work("home_desk")
	check_equal(_count_enabled(_root._activity_menu, "Use the computer"), 0, "No computer at home yet")
	_root._activity_menu.close()
	DebugCommands.new().give_computer()
	_root._activity_menu.open_work("home_desk")
	check_equal(_count_enabled(_root._activity_menu, "Use the computer"), 1, "The bought computer can be used")
	_root._on_station_requested("computer")
	check(company_os.visible and not _root._activity_menu.visible, "The computer replaces the desk menu")
	company_os._select_tab(CompanyOs.TAB_CONTRACTS)
	check(_count_enabled(company_os, "Accept") > 0, "Contracts are accepted at a computer")
	company_os._select_tab(CompanyOs.TAB_FINANCE)
	check(company_os._current_tab != CompanyOs.TAB_FINANCE, "A computer has no page of the bank")
	check(company_os.get_access().get_pages().has(company_os._current_tab), "It falls back to one of its own")
	company_os.close()
	_ops.found_company("Studio", "games", 500000.0)
	var studio: CompanyData = _ops.company
	check(_ops.rent_floor(LOFT, 0), "An office")
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 0)
	var terminal: InteractableComponent = _find_station(_root._scene_manager.get_location())
	check(terminal != null and terminal.payload_id == "office", "The office has a terminal")
	terminal.interact()
	check(company_os.visible, "The terminal opens")
	check_equal(company_os.get_access().get_entity_id(), studio.company_id, "For the company of the floor")
	check_equal(_ops.company, studio, "Which becomes the managed one")
	for page_id: String in company_os.get_access().get_pages():
		company_os._select_tab(page_id)
		check(company_os.get_access().get_hint(page_id, _ops.company).is_empty(), "%s can be used here" % page_id)
	company_os.close()
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", LOFT, 1)
	check(_find_station(_root._scene_manager.get_location()) == null, "A floor without tenant has no usable terminal")
	_root.enter_location("interior_bank", "from_street")
	var bank: WorldLocation = _root._scene_manager.get_location()
	check(bank is BankInterior, "Ledger Tower can be entered")
	var desk: InteractableComponent = _find_station(bank)
	check(desk != null and desk.payload_id == "bank", "It has a desk")
	desk.interact()
	check(company_os.visible, "The desk opens")
	for page_id: String in company_os.get_access().get_pages():
		company_os._select_tab(page_id)
	check_equal(company_os._current_tab, CompanyOs.TAB_GROUP, "Every page of the bank builds")
	company_os.close()
	for station_id: String in AccessRules.get_station_ids():
		_root._on_station_requested(station_id)
		check(company_os.visible, "Station %s opens from the debug menu" % station_id)
		for page_id: String in company_os.get_access().get_pages():
			company_os._select_tab(page_id)
		company_os.close()
	var street: WorldLocation = (
		load(str(SceneManager.find_location("district_street")["scene"])) as PackedScene
	).instantiate() as WorldLocation
	check(street.get_node_or_null("SpawnPoints/from_bank") != null, "The street has a way back from the bank")
	check(street.get_node_or_null("Interactables/BankDoor") != null, "And a door to it")
	street.free()
	SimulationClock.stop()
	_root.free()
	return true


func _find_station(location: WorldLocation) -> InteractableComponent:
	for node: Node in location.get_tree().get_nodes_in_group(InteractableComponent.GROUP):
		var interactable: InteractableComponent = node as InteractableComponent
		if location.is_ancestor_of(node) and interactable.interaction_type == InteractableComponent.TYPE_STATION:
			return interactable
	return null


## Counts the buttons below a node that can be pressed and whose text starts with the given words.
func _count_enabled(node: Node, text: String) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		var button: Button = child as Button
		if button != null and not button.disabled and button.text.begins_with(text):
			count += 1
		count += _count_enabled(child, text)
	return count


func _find_executive(role_id: String) -> EmployeeData:
	for _attempt: int in 200:
		for candidate: EmployeeData in _ops.group.executives.candidates:
			if candidate.role_id == role_id:
				return candidate
		_ops.refresh_applicants()
	return null


func _unlock(perk_id: String) -> void:
	if _session.founder.unlocked_player_perks.has(perk_id):
		return
	for node: Dictionary in _session.research.get_player_nodes():
		if node["id"] == perk_id:
			for prerequisite: String in node["prereq"]:
				_unlock(prerequisite)
			_session.founder.perk_points += int(node["cost"])
			_session.unlock_perk(perk_id)
