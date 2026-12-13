extends HeadlessTestCase
## Phase 0 scope: the HoldingData -> CompanyData and BuildingData -> FloorSlot data shapes.
## Renting, buying and furnishing floors is covered by test_company_operations.gd.


func before_each() -> void:
	GameState.start_new_game("Test Founder", "garage_hacker")


func test_new_game_is_built_from_catalogs() -> bool:
	var background: Dictionary = DataLoader.find_entry("backgrounds", "backgrounds", "background_id", "garage_hacker")
	check_equal(GameState.founder.personal_cash, float(background["starting_cash"]), "Founder starting cash")
	check_equal(
		GameState.founder.get_skill("engineering"), int(background["starting_skills"]["engineering"]), "Founder skill"
	)
	check(not GameState.holding.is_chartered(), "A new game has no chartered holding")
	check(GameState.holding.companies.is_empty(), "A new game has no companies")
	check_equal(GameState.rivals.rivals.size(), DataLoader.get_entries("rivals", "rivals").size(), "Rival count")
	return true


func test_buildings_have_independent_floors() -> bool:
	for entry: Dictionary in DataLoader.get_entries("real_estate", "buildings"):
		var building: BuildingData = GameState.real_estate.get_building(str(entry["building_id"]))
		check(building != null, "Building %s is missing" % entry["building_id"])
		check_equal(building.floors.size(), int(entry["total_floors"]), "Floor count of %s" % building.building_id)
		check_equal(building.buy_floor_price, float(entry["buy_floor_price"]), "Floor price of %s" % building.building_id)
	var tower: BuildingData = GameState.real_estate.get_building("bldg_silicon_tower")
	tower.get_floor(4).ownership = FloorSlot.Ownership.OWNED
	tower.get_floor(4).grid_items.append({"item_id": "desk"})
	check_equal(tower.get_floor(3).ownership, FloorSlot.Ownership.VACANT, "Sibling floor ownership is untouched")
	check(tower.get_floor(3).grid_items.is_empty(), "Sibling floor furniture is untouched")
	check(not tower.is_wholly_owned(), "One owned floor does not make the building owned")
	for slot: FloorSlot in tower.floors:
		slot.ownership = FloorSlot.Ownership.OWNED
	check(tower.is_wholly_owned(), "Owning every floor makes the building owned")
	check(tower.get_floor(tower.floors.size()) == null, "Out-of-range floor returns null")
	return true


func test_companies_are_isolated() -> bool:
	var studio: CompanyData = CompanyData.create("studio", "NovaGame Studios", "games", 1000.0)
	var lab: CompanyData = CompanyData.create("lab", "Zenith AI Lab", "ai", 500.0)
	check(GameState.register_company(studio) and GameState.register_company(lab), "Two companies can coexist")
	studio.assigned_floors.append(FloorAssignment.create("bldg_silicon_tower", 3))
	studio.unlocked_company_techs.append("game_25d_pipeline")
	check(lab.assigned_floors.is_empty() and lab.unlocked_company_techs.is_empty(), "Company state is not shared")
	check(GameState.apply_cash_delta("lab", -2000.0, "failed_experiment"), "Cash delta applies")
	check_equal(lab.cash, -1500.0, "Indebted company cash")
	check_equal(studio.cash, 1000.0, "Sibling company cash is protected")
	check_equal(GameState.holding.cash, 0.0, "Holding cash is protected")
	check_equal(GameState.holding.remove_company("lab"), lab, "The failed company can be removed")
	check_equal(GameState.holding.companies, [studio] as Array[CompanyData], "The other company survives")
	return true


func test_duplicate_company_ids_are_rejected() -> bool:
	var holding: HoldingData = HoldingData.new()
	check(holding.add_company(CompanyData.create("studio", "First", "games", 0.0)), "First company is accepted")
	check(not holding.add_company(CompanyData.create("studio", "Second", "games", 0.0)), "Duplicate id is rejected")
	check(not holding.add_company(CompanyData.create("", "Nameless", "games", 0.0)), "Empty id is rejected")
	check_equal(holding.companies.size(), 1, "Company count")
	return true


func test_cash_changes_are_broadcast() -> bool:
	var events: Array[Array] = []
	var on_cash_changed: Callable = func(entity_id: String, new_cash: float, delta: float, reason: String) -> void:
		events.append([entity_id, new_cash, delta, reason])
	EventBus.cash_changed.connect(on_cash_changed)
	GameState.apply_cash_delta(GameState.HOLDING_ENTITY_ID, 250.0, "capital_injection")
	EventBus.cash_changed.disconnect(on_cash_changed)
	check_equal(events, [["holding", 250.0, 250.0, "capital_injection"]] as Array[Array], "cash_changed payload")
	return true
