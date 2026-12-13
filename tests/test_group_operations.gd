extends HeadlessTestCase
## Phase 3 core: several companies, the holding, whole buildings, executives, autopilot, research
## rights, own servers and synergies.

const LOFT: String = "bldg_starter_loft"
const STUDIOS: String = "bldg_creative_studios"
const FIRST_GAME_TECH: String = "game_25d_pipeline"
const PATENT_TECH: String = "game_custom_engine"

var _session: GameSession
var _ops: CompanyOperations
var _group: GroupOperations


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 1)
	_ops = _session.operations
	_group = _ops.group
	_session.founder.personal_cash = 10000000.0


func test_perks_decide_how_many_companies_exist() -> bool:
	_ops.found_company("First", "games", 1000.0)
	check(not _ops.can_found_company(), "One company without perks")
	_unlock("perk_serial_entrepreneur")
	check_equal(_ops.get_max_companies(), 3, "Serial entrepreneurs run three")
	for vertical_id: String in ["cloud", "ai"]:
		check(_ops.found_company("Another", vertical_id, 1000.0), "Company in %s" % vertical_id)
	check(not _ops.found_company("Fourth", "data", 1000.0), "No fourth company")
	_unlock("perk_holding_charter")
	check_equal(_ops.get_max_companies(), 12, "A group runs twelve")
	return true


func test_companies_work_and_fail_alone() -> bool:
	_start_group(["games", "saas"])
	var studio: CompanyData = GameState.holding.companies[0]
	var lab: CompanyData = GameState.holding.companies[1]
	check(_ops.rent_floor(LOFT, 0, studio) and _ops.rent_floor(LOFT, 1, lab), "Each company has a floor")
	check(not _ops.rent_floor(LOFT, 1, studio), "A floor has one tenant")
	for target: CompanyData in [studio, lab] as Array[CompanyData]:
		_staff_up(target, 1)
		check(_ops.start_project(_ops.projects.create_draft(target.vertical_id), target), "%s starts" % target.company_name)
	SimulationClock.advance_minutes(3 * 1440)
	check(_ops.get_active_project(studio).done_hours > 0.0, "The studio works")
	check(_ops.get_active_project(lab).done_hours > 0.0, "The lab works at the same time")
	_ops.manage_company(studio.company_id)
	check_equal(_ops.company, studio, "The founder picks a company")
	lab.cash = -50000000.0
	var studio_cash: float = studio.cash
	var holding_cash: float = GameState.holding.cash
	SimulationClock.advance_minutes(31 * 1440)
	check_equal(GameState.holding.companies, [studio] as Array[CompanyData], "Only the lab is liquidated")
	check_equal(GameState.holding.cash, holding_cash, "The holding is not liable")
	check(studio.cash > studio_cash - 100000.0, "The studio is not liable")
	check_equal(GameState.real_estate.get_floor(LOFT, 1).ownership, FloorSlot.Ownership.VACANT, "Its floor is free again")
	return true


func test_charter_and_cash_flow() -> bool:
	_ops.found_company("Studio", "games", 200000.0)
	check(not _group.charter_holding("Group"), "The charter needs the perk")
	_unlock("perk_holding_charter")
	var founded: Array[String] = []
	var on_founded: Callable = func(holding_name: String) -> void: founded.append(holding_name)
	EventBus.holding_founded.connect(on_founded)
	var cash: float = _session.founder.personal_cash
	check(_group.charter_holding("  Paper Group  "), "The group is founded")
	EventBus.holding_founded.disconnect(on_founded)
	check_equal(founded, ["Paper Group"] as Array[String], "The signal carries the name")
	check_equal(_session.founder.personal_cash, cash - _group.get_charter_fee(), "The founder pays the charter")
	check(_group.collect_dividend(_ops.company, 50000.0), "Dividend to the holding")
	check_equal(GameState.holding.cash, 50000.0, "It arrives untaxed")
	check_equal(_ops.company.cash, 150000.0, "The company paid it")
	check(not _group.inject_capital(_ops.company, 60000.0), "The holding cannot give what it lacks")
	check(_group.inject_capital(_ops.company, 20000.0), "Capital goes down")
	check_equal(_ops.company.cash, 170000.0, "The company received it")
	return true


func test_building_sublease_and_headquarters() -> bool:
	_start_group(["games"])
	var studio: CompanyData = _ops.company
	_ops.rent_floor(STUDIOS, 0)
	var price: float = _group.get_building_price(STUDIOS)
	var listed: float = GameState.real_estate.get_building(STUDIOS).buy_whole_building_price
	check_equal(price, roundf(listed * 0.88), "The perk lowers the price")
	_group.invest(5000000.0)
	var cash: float = GameState.holding.cash
	check(_group.buy_building(STUDIOS), "The holding buys the building")
	check_equal(GameState.holding.cash, cash - price, "The holding pays")
	var building: BuildingData = GameState.real_estate.get_building(STUDIOS)
	check(building.is_wholly_owned(), "Every floor belongs to the group")
	check_equal(building.get_sign_text(), "Paper Group", "The facade carries the group's name")
	check(_group.rename_building(STUDIOS, "Paper Palace"), "Naming rights")
	check_equal(building.get_sign_text(), "Paper Palace", "The facade changes")
	check_equal(_ops.real_estate.get_total_rent(studio.company_id), 0.0, "The studio lives rent free")
	check(not _group.sublease_floor(STUDIOS, 0), "An occupied floor cannot be subleased")
	check(_group.sublease_floor(STUDIOS, 1) and _group.sublease_floor(STUDIOS, 2), "Idle floors can")
	check(not _group.open_hq(STUDIOS, 1), "Subtenants keep their floor")
	check(_group.open_hq(STUDIOS, 3), "The headquarters opens on an idle floor")
	check(not _ops.place_item(STUDIOS, 0, "rnd_lab", Vector2i(0, 6), 0), "Labs belong to the headquarters")
	check(_ops.place_item(STUDIOS, 3, "rnd_lab", Vector2i(0, 6), 0), "The lab is placed")
	_group.set_rnd_budget(50000.0)
	cash = GameState.holding.cash
	SimulationClock.advance_minutes(30 * 1440)
	var income: float = 2.0 * building.sublease_monthly_yield_per_floor
	check(is_equal_approx(GameState.holding.cash, cash + income - 50000.0), "Rent comes in, research goes out")
	check(is_equal_approx(GameState.holding.research_points, 5000.0), "The lab delivers")
	check(_group.unlock_hq_tech("hq_shared_sso"), "The first headquarters project")
	check_equal(_ops.get_bonus("demand_pct", _ops.get_effects(studio)), 18.0, "Every company benefits")
	var capacity: float = _ops.real_estate.get_power_capacity(STUDIOS)
	check(_group.upgrade_power(STUDIOS), "More power")
	check(_ops.real_estate.get_power_capacity(STUDIOS) > capacity, "Floors may draw more")
	check(_ops.release_floor(STUDIOS, 3), "The headquarters can be sold")
	check(not GameState.holding.has_hq() and not building.is_wholly_owned(), "And is gone")
	check_equal(building.get_sign_text(), building.building_name, "So are the naming rights")
	return true


func test_patents_open_source_and_rivals() -> bool:
	_start_group(["games", "cloud"])
	var studio: CompanyData = GameState.holding.companies[0]
	var host: CompanyData = GameState.holding.companies[1]
	check(not _group.unlock_company_tech(FIRST_GAME_TECH, ResearchEngine.LICENSE_PRIVATE, studio), "No points, no technology")
	studio.research_points = 10000.0
	host.research_points = 1000000.0
	check(not _group.unlock_company_tech(PATENT_TECH, ResearchEngine.LICENSE_PATENT, studio), "Prerequisites count")
	check(not _group.unlock_company_tech(FIRST_GAME_TECH, ResearchEngine.LICENSE_PATENT, studio), "Basics cannot be patented")
	check(_group.unlock_company_tech(FIRST_GAME_TECH, ResearchEngine.LICENSE_PRIVATE, studio), "First technology")
	check(_group.unlock_company_tech(PATENT_TECH, ResearchEngine.LICENSE_PATENT, studio), "Patent")
	check(host.unlocked_company_techs.is_empty(), "Technology stays in its company")
	check(_ops.get_mult("speed_mult", _ops.get_effects(studio)) > 1.3, "Technology speeds up work")
	check(_group.get_monthly_royalties(studio) > 0.0, "Rivals pay royalties")
	var cash: float = studio.cash
	SimulationClock.advance_minutes(30 * 1440)
	check_equal(studio.cash, cash + _group.get_monthly_royalties(studio), "Royalties arrive every month")
	var reputation: float = host.reputation
	var fee: float = _ops.get_hiring_fee(_ops.staff.candidates[0], host)
	for node: Dictionary in _session.research.get_company_nodes("cloud"):
		var modes: Array[String] = _session.research.get_license_modes(host, str(node["id"]), GameState.rivals)
		if not _group.unlock_company_tech(str(node["id"]), modes[-1], host):
			break
	check(_session.research.has_open_source(host), "Something was published")
	check(host.reputation > reputation, "Open source earns reputation")
	check(_ops.get_hiring_fee(_ops.staff.candidates[0], host) < fee, "And makes hiring cheaper")
	GameState.rivals.patents["game_rollback_netcode"] = "macrohard"
	studio.research_points = 10000.0
	studio.cash = 1000000.0
	check(not _group.unlock_company_tech("game_rollback_netcode", ResearchEngine.LICENSE_PATENT, studio), "The rival was first")
	check(_group.unlock_company_tech("game_rollback_netcode", ResearchEngine.LICENSE_RIVAL, studio), "A license is for sale")
	check(studio.cash < 1000000.0, "And costs money")
	var filed: Array[Dictionary] = _session.research.file_rival_patents(1000, GameState.rivals, GameState.holding.companies)
	check(not filed.is_empty(), "Rivals file for the rest in the end")
	check(not GameState.rivals.patents.has(PATENT_TECH), "But not for what the group patented")
	return true


func test_synergies_need_a_group_and_live_products() -> bool:
	_start_group(["cloud", "data", "ai", "saas"])
	var lab: CompanyData = GameState.holding.companies[2]
	check_equal(_ops.get_mult("training_mult", _ops.get_effects(lab)), 1.0, "Nothing is live yet")
	for index: int in 4:
		_launch(GameState.holding.companies[index])
	var effects: EffectSet = _ops.get_effects(lab)
	check_equal(_ops.get_mult("training_mult", effects), 0.5, "Cloud and data halve the training cost")
	check_equal(_ops.get_bonus("quality_points", effects), 18.0, "And raise the quality")
	check_equal(_ops.get_mult("hosting_mult", effects), 0.4, "Internal cloud hosting")
	check_equal(_ops.get_mult("speed_mult", _ops.get_effects(GameState.holding.companies[3])), 1.25, "AI copilot for the others")
	GameState.holding.companies[3].launched_products[0].subscribers = 10000.0
	check_equal(_ops.get_bonus("revenue_pct", _ops.get_effects(GameState.holding.companies[1])), 30.0, "Two million users feed the data company")
	GameState.holding.group_name = ""
	check_equal(_ops.get_mult("training_mult", _ops.get_effects(lab)), 1.0, "Without a group everybody is alone")
	return true


func test_servers_replace_hosting() -> bool:
	_start_group(["cloud"])
	var host: CompanyData = _ops.company
	_ops.rent_floor("bldg_grid_datacenter", 0)
	_launch(host)
	host.launched_products[0].subscribers = 200.0
	var bill: float = _ops.get_hosting_bill(host)
	check(bill > 0.0 and is_equal_approx(_ops.get_server_load_pct(host), 100.0), "Everything is rented")
	check(_ops.place_item("bldg_grid_datacenter", 0, "server_rack_large", Vector2i(0, 5), 0), "A cabinet is placed")
	check(_ops.get_hosting_bill(host) < bill, "Own servers lower the bill")
	check(_ops.infrastructure.get_power_bill(host) > 0.0, "But use electricity")
	_ops.rent_floor(LOFT, 0)
	var placed: int = 0
	for x: int in 6:
		placed += 1 if _ops.place_item(LOFT, 0, "server_rack_large", Vector2i(x, 5), 0) else 0
	check_equal(placed, 2, "The loft has power for two cabinets")
	return true


func test_executives_and_autopilot() -> bool:
	_start_group(["games"])
	var studio: CompanyData = _ops.company
	_ops.rent_floor(LOFT, 0)
	_staff_up(studio, 3)
	var ceo: EmployeeData = _find_executive(ExecutiveEngine.ROLE_CEO)
	check(not _group.hire_executive(ceo.employee_id, studio), "Nobody works for a group without a headquarters")
	check(not _group.set_autopilot(studio, true), "Autopilot needs a CEO")
	_group.invest(2000000.0)
	check(_group.open_hq(STUDIOS, 0), "Headquarters")
	check(_group.hire_executive(ceo.employee_id, studio), "A CEO signs")
	check(not _ops.release_floor(STUDIOS, 0), "The headquarters is needed now")
	check(_group.set_autopilot(studio, true), "Autopilot is on")
	for policy_id: String in _group.autopilot.get_policies():
		_group.set_policy(studio, policy_id)
		check_equal(studio.autopilot_policy, policy_id, "Policy %s" % policy_id)
	_group.set_policy(studio, "ANNUAL_RELEASE")
	SimulationClock.advance_minutes(60 * 1440)
	check(not studio.launched_products.is_empty(), "The CEO ships products without the founder")
	check(studio.launched_products[0].project_name != "Untitled Game Project", "And names them")
	check(_group.dismiss_ceo(studio) and not studio.autopilot_enabled, "Without a CEO autopilot ends")
	return true


func test_directors() -> bool:
	_start_group(["saas"])
	var lab: CompanyData = _ops.company
	_group.invest(5000000.0)
	_group.open_hq(STUDIOS, 0)
	_ops.rent_floor(STUDIOS, 1)
	lab.cash = 3000000.0
	for x: int in 3:
		_ops.place_item(STUDIOS, 1, "desk_basic", Vector2i(x * 2, 6), 0)
	var tax: float = _ops.get_dividend_tax_pct()
	_launch(lab)
	var royalty_before: float = _royalties(lab)
	for role_id: String in [
		ExecutiveEngine.ROLE_CFO, ExecutiveEngine.ROLE_HR, ExecutiveEngine.ROLE_INFRASTRUCTURE, ExecutiveEngine.ROLE_LEGAL
	]:
		check(_group.hire_executive(_find_executive(role_id).employee_id), "%s signs" % role_id)
	check_equal(_group.get_directors().size(), 4, "Four directors")
	check(_ops.get_dividend_tax_pct() < tax, "The CFO lowers taxes")
	check(_royalties(lab) > royalty_before, "The lawyer raises royalties")
	SimulationClock.advance_minutes(4 * 1440)
	check_equal(lab.employees.size(), 3, "HR fills every desk")
	check(_ops.get_server_capacity(lab) > 0.0, "Infrastructure buys racks")
	lab.cash = -1000.0
	SimulationClock.advance_minutes(1440)
	check(lab.cash >= 0.0, "The CFO covers the debt")
	return true


func test_floor_walk_once_a_day() -> bool:
	_start_group(["games"])
	_ops.rent_floor(LOFT, 0)
	_staff_up(_ops.company, 1)
	GameState.world_clock.hour = 11
	var morale: float = _ops.company.employees[0].morale
	check(_ops.walk_floor(_ops.company), "The first visit counts")
	check(_ops.company.employees[0].morale > morale, "It lifts the mood")
	check(not _ops.walk_floor(_ops.company), "The second does not")
	return true


func test_every_vertical_has_complete_rules() -> bool:
	var tech_effects: Dictionary = DataLoader.get_section("group_rules", "tech_effects")
	for vertical_id: String in DataLoader.get_section("company_rules", "founding")["vertical_ids"]:
		var rules: Dictionary = _ops.projects.get_vertical_rules(vertical_id)
		var nodes: Array[Dictionary] = _session.research.get_company_nodes(vertical_id)
		check(not nodes.is_empty(), "%s has a tree" % vertical_id)
		for node: Dictionary in nodes:
			check(tech_effects.has(node["id"]), "Technology %s does something" % node["id"])
		for sub_type_id: String in rules["sub_type_ids"]:
			var sub_type: Dictionary = _ops.projects.get_sub_type(sub_type_id)
			var tech_id: String = str(sub_type.get("requires_tech", ""))
			check(tech_id.is_empty() or not _session.research.get_company_node(vertical_id, tech_id).is_empty(), "%s can be unlocked" % sub_type_id)
			for slider_id: String in _ops.projects.get_slider_ids(vertical_id):
				check(sub_type["ideal"].has(slider_id), "%s rates %s" % [sub_type_id, slider_id])
	return true


func _unlock(perk_id: String) -> void:
	for node: Dictionary in _session.research.get_player_nodes():
		if node["id"] == perk_id:
			for prerequisite: String in node["prereq"]:
				_unlock(prerequisite)
			_session.founder.perk_points += int(node["cost"])
			_session.unlock_perk(perk_id)


func _start_group(verticals: Array[String]) -> void:
	for node: Dictionary in _session.research.get_player_nodes():
		_unlock(str(node["id"]))
	for vertical_id: String in verticals:
		check(_ops.found_company("Company %s" % vertical_id, vertical_id, 500000.0), "Found %s" % vertical_id)
	check(_group.charter_holding("Paper Group"), "Charter")


func _staff_up(target: CompanyData, count: int) -> void:
	var floor_used: FloorAssignment = target.assigned_floors[0]
	for index: int in count:
		_ops.place_item(floor_used.building_id, floor_used.floor_index, "desk_basic", Vector2i(index * 2, 6), 0)
		for candidate: EmployeeData in _ops.staff.candidates:
			if candidate.role_id != "researcher":
				check(_ops.hire(candidate.employee_id, target), "Somebody joins")
				break


func _launch(target: CompanyData) -> void:
	var project: ProjectData = _ops.projects.start_project(target, _ops.projects.create_draft(target.vertical_id))
	project.stage = ProjectData.Stage.POLISH
	project.done_hours = project.effort_hours
	project.weighted_quality = project.effort_hours * 40.0
	check(_ops.launch_project(project.project_id, target), "%s launches" % target.company_name)
	project.subscribers = 400.0


func _find_executive(role_id: String) -> EmployeeData:
	for _attempt: int in 200:
		for candidate: EmployeeData in _group.executives.candidates:
			if candidate.role_id == role_id:
				return candidate
		_ops.refresh_applicants()
	return null


func _royalties(target: CompanyData) -> float:
	target.tech_licenses["saas_multi_tenant"] = {"mode": ResearchEngine.LICENSE_PATENT, "month": 0}
	return _group.get_monthly_royalties(target)
