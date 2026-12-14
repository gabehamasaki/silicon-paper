class_name GroupOperations
extends RefCounted
## Runs everything above a single company: the holding and its headquarters, whole buildings and
## subtenants, executives, autopilot, and research with its patents.

var executives: ExecutiveEngine
var autopilot: AutopilotEngine

var _session: GameSession
var _operations: CompanyOperations
var _rules: Dictionary
var _days_per_month: int = 0


func _init(session: GameSession, operations: CompanyOperations, random_seed: int) -> void:
	_session = session
	_operations = operations
	_rules = DataLoader.get_catalog("group_rules")
	_days_per_month = int(DataLoader.get_section("simulation_config", "clock")["days_per_month"])
	executives = ExecutiveEngine.new(DataLoader.get_catalog("executives"), operations.staff, random_seed + 6)
	autopilot = AutopilotEngine.new(DataLoader.get_section("executives", "autopilot"), operations, self, random_seed + 7)


# --- Holding -----------------------------------------------------------------------------------


func get_charter_fee() -> float:
	return float(_rules["holding"]["charter_fee"])


## Returns why the group cannot be founded, or an empty string when it can.
func get_charter_blocker() -> String:
	if GameState.holding.is_chartered():
		return "The group already exists."
	if not _session.effects.has_feature("unlock_holding_group"):
		return "Unlock the perk Holding Group Charter first."
	if GameState.holding.companies.is_empty():
		return "A group needs at least one company."
	if not _session.can_afford(get_charter_fee()):
		return "The charter costs %d of your own money." % int(get_charter_fee())
	return ""


func charter_holding(group_name: String) -> bool:
	var trimmed_name: String = group_name.strip_edges()
	if trimmed_name.is_empty() or not get_charter_blocker().is_empty():
		return false
	_session.change_cash(-get_charter_fee(), "group_charter")
	GameState.holding.group_name = trimmed_name
	GameState.holding.ticker = _create_ticker(trimmed_name)
	executives.refresh_candidates(_session.effects)
	EventBus.holding_founded.emit(trimmed_name)
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "Group founded", trimmed_name)
	_session.record_stat("holdings_chartered", 1.0)
	return true


## Moves the founder's own money into the holding.
func invest(amount: float) -> bool:
	if not GameState.holding.is_chartered() or amount <= 0.0 or not _session.can_afford(amount):
		return false
	_session.change_cash(-amount, "investment")
	_operations.move_cash(GameState.HOLDING_ENTITY_ID, amount, "founder_investment")
	return true


## Pays the founder from the holding. Taxed like every dividend.
func withdraw(amount: float) -> bool:
	if amount <= 0.0 or GameState.holding.cash < amount:
		return false
	var own_part: float = amount * _operations.market.get_owner_share(GameState.HOLDING_ENTITY_ID)
	_operations.move_cash(GameState.HOLDING_ENTITY_ID, -amount, "founder_dividend")
	_session.change_cash(own_part * (1.0 - _operations.get_dividend_tax_pct() / 100.0), "dividend")
	_operations.market.on_dividend_paid(GameState.HOLDING_ENTITY_ID, amount)
	return true


## Pulls untaxed money from a company up into the holding. Other shareholders of the company
## take their part of the dividend.
func collect_dividend(target: CompanyData, amount: float) -> bool:
	if not GameState.holding.is_chartered() or amount <= 0.0 or target.cash < amount:
		return false
	var own_part: float = amount * _operations.market.get_owner_share(target.company_id)
	_operations.move_cash(target.company_id, -amount, "group_dividend")
	_operations.move_cash(GameState.HOLDING_ENTITY_ID, own_part, "group_dividend")
	_operations.market.on_dividend_paid(target.company_id, amount)
	return true


## Pushes money of the holding down into a company.
func inject_capital(target: CompanyData, amount: float) -> bool:
	if amount <= 0.0 or GameState.holding.cash < amount:
		return false
	_operations.move_cash(GameState.HOLDING_ENTITY_ID, -amount, "group_investment")
	_operations.move_cash(target.company_id, amount, "group_investment")
	return true


## Rent, directors and research due in a full month.
func get_monthly_costs() -> float:
	var total: float = get_rnd_spending()
	for cost: float in get_monthly_bills().values():
		total += cost
	return total


## What the group earns from its patents and floors every month, by cash reason.
func get_monthly_income(entity_id: String) -> Dictionary:
	var target: CompanyData = GameState.holding.get_company(entity_id)
	return {
		"patent_royalties": get_monthly_royalties(target) if target != null else 0.0,
		"sublease_income": _operations.real_estate.get_total_sublease_income(entity_id),
	}


## What the holding itself pays when a month ends, by cash reason. Research is paid every day.
func get_monthly_bills() -> Dictionary:
	var salaries: float = 0.0
	for director: EmployeeData in get_directors():
		salaries += director.monthly_salary
	return {"rent": _operations.real_estate.get_total_rent(GameState.HOLDING_ENTITY_ID), "salaries": salaries}


## Percentage points the Group CFO and the headquarters take off the dividend tax.
func get_tax_relief_pct() -> float:
	var relief: float = _operations.get_bonus(
		"tax_pct", EffectSet.new().combined_with(_session.research.get_holding_effects(GameState.holding))
	)
	var cfo: EmployeeData = GameState.holding.get_director(ExecutiveEngine.ROLE_CFO)
	if cfo != null:
		relief += cfo.get_skill(ExecutiveEngine.SKILL) * executives.get_director_effect(ExecutiveEngine.ROLE_CFO, "tax_pct_per_skill")
	return relief


func _create_ticker(group_name: String) -> String:
	var letters: String = ""
	for character: String in group_name.to_upper():
		if character >= "A" and character <= "Z":
			letters += character
	return letters.left(4)


# --- Headquarters and buildings ----------------------------------------------------------------


## Whoever buys whole buildings: the holding, or the managed company while there is no holding.
func get_buyer_id() -> String:
	if GameState.holding.is_chartered():
		return GameState.HOLDING_ENTITY_ID
	return _operations.company.company_id if _operations.company != null else ""


## What the founder has to add so that the buyer can pay.
func get_missing_cash(price: float) -> float:
	return maxf(price - _operations.get_entity_cash(get_buyer_id()), 0.0)


func can_cover(price: float) -> bool:
	return not get_buyer_id().is_empty() and _session.can_afford(get_missing_cash(price))


func _pay(price: float, reason: String) -> void:
	var missing: float = get_missing_cash(price)
	if missing > 0.0:
		_session.change_cash(-missing, "investment")
		_operations.move_cash(get_buyer_id(), missing, "founder_investment")
	_operations.move_cash(get_buyer_id(), -price, reason)


func get_building_price(building_id: String) -> float:
	return _operations.real_estate.get_building_price(building_id, _session.effects)


## Buys every floor the group does not own yet and puts the buyer's name on the facade.
func buy_building(building_id: String) -> bool:
	var price: float = get_building_price(building_id)
	if not can_cover(price) or not _operations.real_estate.buy_building(get_buyer_id(), building_id):
		return false
	_pay(price, "building_purchase")
	rename_building(building_id, _operations.get_entity_name(get_buyer_id()))
	for slot: FloorSlot in GameState.real_estate.get_building(building_id).floors:
		EventBus.real_estate_changed.emit(building_id, slot.floor_index, CompanyOperations.OWNERSHIP_BUILDING)
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "Building purchased", "Your name is on the facade.")
	_session.record_stat("buildings_bought", 1.0)
	return true


func rename_building(building_id: String, label: String) -> bool:
	var building: BuildingData = GameState.real_estate.get_building(building_id)
	if not building.is_wholly_owned() or label.strip_edges().is_empty():
		return false
	building.naming_rights_label = label.strip_edges().left(int(_rules["property"]["naming_max_length"]))
	return true


func upgrade_power(building_id: String) -> bool:
	var price: float = _operations.real_estate.get_power_upgrade_price(building_id)
	if not can_cover(price) or not _operations.real_estate.upgrade_power(building_id):
		return false
	_pay(price, "power_upgrade")
	return true


func can_sublease() -> bool:
	return _session.effects.has_feature("unlock_subleasing")


func sublease_floor(building_id: String, floor_index: int) -> bool:
	if not can_sublease() or not _operations.real_estate.sublease_floor(building_id, floor_index):
		return false
	EventBus.real_estate_changed.emit(building_id, floor_index, CompanyOperations.OWNERSHIP_SUBLEASED)
	return true


func end_sublease(building_id: String, floor_index: int) -> bool:
	if not _operations.real_estate.end_sublease(building_id, floor_index):
		return false
	EventBus.real_estate_changed.emit(building_id, floor_index, CompanyOperations.OWNERSHIP_IDLE)
	return true


## Lets the managed company use an idle floor of the group without paying rent.
func assign_floor(building_id: String, floor_index: int, target: CompanyData) -> bool:
	if target == null or not _operations.real_estate.assign_floor(target, building_id, floor_index):
		return false
	EventBus.real_estate_changed.emit(building_id, floor_index, CompanyOperations.OWNERSHIP_OWNED)
	return true


## Returns why the headquarters cannot open on the floor, or an empty string when it can.
func get_hq_blocker(building_id: String, floor_index: int) -> String:
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	if not GameState.holding.is_chartered():
		return "Found a group first."
	if GameState.holding.has_hq():
		return "The group already has a headquarters."
	if not GameState.real_estate.get_building(building_id).allows_holding_hq:
		return "This building is not fit for a headquarters."
	if slot.ownership == FloorSlot.Ownership.VACANT:
		return "" if can_cover(_operations.real_estate.get_monthly_rent(building_id)) else "The group cannot afford the rent."
	return "" if slot.ownership == FloorSlot.Ownership.OWNED and slot.is_idle() else "Somebody works here."


func open_hq(building_id: String, floor_index: int) -> bool:
	if not get_hq_blocker(building_id, floor_index).is_empty():
		return false
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	var needs_lease: bool = slot.ownership == FloorSlot.Ownership.VACANT
	_operations.real_estate.open_hq(GameState.holding, GameState.HOLDING_ENTITY_ID, building_id, floor_index)
	if needs_lease:
		_pay(_operations.real_estate.get_monthly_rent(building_id), "rent")
	var mode: String = CompanyOperations.OWNERSHIP_RENTED if needs_lease else CompanyOperations.OWNERSHIP_OWNED
	EventBus.real_estate_changed.emit(building_id, floor_index, mode)
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "Headquarters opened", "Directors and CEOs now answer your calls.")
	return true


## Added to the reputation applicants see, for a headquarters at a famous address.
func get_prestige() -> float:
	var building: BuildingData = GameState.real_estate.get_building(GameState.holding.hq_building_id)
	return building.hq_prestige_bonus if building != null else 0.0


# --- Executives --------------------------------------------------------------------------------


func get_ceo(target: CompanyData) -> EmployeeData:
	return GameState.holding.get_executive(target.assigned_ceo_id)


func get_ceo_salary(target: CompanyData) -> float:
	var ceo: EmployeeData = get_ceo(target)
	return ceo.monthly_salary if ceo != null else 0.0


## Directors of the group, without the CEOs of its companies. Always a new list.
func get_directors() -> Array[EmployeeData]:
	var directors: Array[EmployeeData] = []
	for role_id: String in GameState.holding.c_suite_directors:
		directors.append(GameState.holding.get_director(role_id))
	return directors


## Returns why the executive cannot be hired, or an empty string. Companies pay their own CEO.
func get_executive_blocker(candidate: EmployeeData, target: CompanyData) -> String:
	if not GameState.holding.has_hq():
		return "Open a group headquarters first."
	var fee: float = executives.get_signing_fee(candidate)
	if candidate.role_id == ExecutiveEngine.ROLE_CEO:
		if target == null or get_ceo(target) != null:
			return "The company already has a CEO."
		return "" if target.cash >= fee else "%s cannot afford the signing fee." % target.company_name
	if GameState.holding.get_director(candidate.role_id) != null:
		return "The seat is taken."
	return "" if GameState.holding.cash >= fee else "The group cannot afford the signing fee."


## The target is only needed for CEOs.
func hire_executive(employee_id: String, target: CompanyData = null) -> bool:
	var candidate: EmployeeData = executives.get_candidate(employee_id)
	if candidate == null or not get_executive_blocker(candidate, target).is_empty():
		return false
	var fee: float = executives.get_signing_fee(candidate)
	executives.candidates.erase(candidate)
	candidate.hired_day = _session.get_day_number()
	GameState.holding.executives.append(candidate)
	if candidate.role_id == ExecutiveEngine.ROLE_CEO:
		target.assigned_ceo_id = candidate.employee_id
		_operations.move_cash(target.company_id, -fee, "recruiting")
	else:
		GameState.holding.c_suite_directors[candidate.role_id] = candidate.employee_id
		_operations.move_cash(GameState.HOLDING_ENTITY_ID, -fee, "recruiting")
	_session.post_alert(
		GameSession.SEVERITY_SUCCESS, "Executive hired",
		"%s, %s" % [candidate.employee_name, executives.get_role(candidate.role_id)["label"]]
	)
	return true


func dismiss_director(role_id: String) -> bool:
	var director: EmployeeData = GameState.holding.get_director(role_id)
	if director == null:
		return false
	_operations.move_cash(GameState.HOLDING_ENTITY_ID, -_get_salary_due_now(director), "salaries")
	GameState.holding.c_suite_directors.erase(role_id)
	GameState.holding.executives.erase(director)
	return true


## The company runs itself no longer once its CEO is gone.
func dismiss_ceo(target: CompanyData) -> bool:
	var ceo: EmployeeData = get_ceo(target)
	if ceo == null:
		return false
	set_autopilot(target, false)
	_operations.move_cash(target.company_id, -_get_salary_due_now(ceo), "salaries")
	target.assigned_ceo_id = ""
	GameState.holding.executives.erase(ceo)
	return true


func set_autopilot(target: CompanyData, is_enabled: bool) -> bool:
	if target.autopilot_enabled == is_enabled or (is_enabled and get_ceo(target) == null):
		return false
	target.autopilot_enabled = is_enabled
	if target.autopilot_policy.is_empty():
		target.autopilot_policy = autopilot.get_default_policy_id()
	EventBus.autopilot_toggled.emit(target.company_id, is_enabled, target.autopilot_policy)
	if is_enabled:
		_session.record_stat("autopilots_enabled", 1.0)
	return true


func set_policy(target: CompanyData, policy_id: String) -> void:
	target.autopilot_policy = policy_id
	EventBus.autopilot_toggled.emit(target.company_id, target.autopilot_enabled, policy_id)


func _get_salary_due_now(employee: EmployeeData) -> float:
	return _operations.get_salary_due(employee, GameState.world_clock.day - 1)


# --- Research ----------------------------------------------------------------------------------


## Full months since the start of the game.
func get_month_index() -> int:
	@warning_ignore("integer_division")
	return (_session.get_day_number() - 1) / _days_per_month


func unlock_company_tech(tech_id: String, mode: String, target: CompanyData = _operations.company) -> bool:
	if target == null:
		return false
	var cost: float = 0.0
	if mode == ResearchEngine.LICENSE_RIVAL:
		cost = _session.research.get_rival_license_cost(target, tech_id)
	if target.cash < cost:
		return false
	if not _session.research.unlock_company_tech(target, tech_id, mode, get_month_index(), GameState.rivals):
		return false
	if cost > 0.0:
		_operations.move_cash(target.company_id, -cost, "patent_license")
	EventBus.research_unlocked.emit(ResearchEngine.LAYER_COMPANY, target.company_id, tech_id, mode)
	_session.post_alert(
		GameSession.SEVERITY_SUCCESS, "Technology unlocked",
		"%s, %s" % [target.company_name, _session.research.get_company_node(target.vertical_id, tech_id)["name"]]
	)
	_session.record_stat("company_techs", 1.0)
	if mode == ResearchEngine.LICENSE_PATENT:
		_session.record_stat("patents_filed", 1.0)
	elif mode == ResearchEngine.LICENSE_OPEN_SOURCE:
		_operations.change_reputation(float(_rules["research"]["open_source_reputation"]), target)
	return true


func get_monthly_royalties(target: CompanyData) -> float:
	var royalties: float = _session.research.get_monthly_royalties(target, get_month_index())
	var lawyer: EmployeeData = GameState.holding.get_director(ExecutiveEngine.ROLE_LEGAL)
	if lawyer != null:
		royalties *= 1.0 + lawyer.get_skill(ExecutiveEngine.SKILL) / 100.0 * executives.get_director_effect(
			ExecutiveEngine.ROLE_LEGAL, "royalty_pct_per_skill"
		)
	return royalties


func unlock_hq_tech(tech_id: String) -> bool:
	if not GameState.holding.has_hq() or not _session.research.unlock_holding_tech(GameState.holding, tech_id):
		return false
	EventBus.research_unlocked.emit(ResearchEngine.LAYER_HOLDING, GameState.HOLDING_ENTITY_ID, tech_id, "")
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "Headquarters project finished", "Every company of the group benefits.")
	return true


func get_lab_count() -> int:
	var slot: FloorSlot = GameState.real_estate.get_floor(
		GameState.holding.hq_building_id, GameState.holding.hq_floor_index
	)
	return _operations.layout.count_item(slot, str(_rules["holding"]["rnd_lab_item_id"])) if slot != null else 0


func set_rnd_budget(amount: float) -> void:
	GameState.holding.rnd_budget = maxf(amount, 0.0)


## Monthly research money the labs can actually use.
func get_rnd_spending() -> float:
	return minf(GameState.holding.rnd_budget, get_lab_count() * float(_rules["holding"]["rnd_budget_per_lab"]))


func get_monthly_rnd_points() -> float:
	return (
		get_rnd_spending() * float(_rules["holding"]["rnd_points_per_dollar"]) * _operations.offices.get_director_mult()
	)


# --- Clock -------------------------------------------------------------------------------------


func tick_day() -> void:
	if not GameState.holding.is_chartered():
		return
	if (_session.get_day_number() - 1) % executives.get_refresh_interval_days() == 0:
		executives.refresh_candidates(_session.effects)
	_fund_research()
	_rescue_companies()
	for target: CompanyData in GameState.holding.companies:
		if target.autopilot_enabled:
			autopilot.run_day(target, get_ceo(target))
		if GameState.holding.get_director(ExecutiveEngine.ROLE_HR) != null:
			_fill_desks(target)
		if GameState.holding.get_director(ExecutiveEngine.ROLE_INFRASTRUCTURE) != null:
			_expand_servers(target)


## Runs after the companies have paid their bills and before their books are closed.
func tick_month() -> void:
	for filed: Dictionary in _session.research.file_rival_patents(
		get_month_index(), GameState.rivals, GameState.holding.companies
	):
		if _has_company_in(str(filed["vertical"])):
			_session.post_alert(
				GameSession.SEVERITY_WARNING, "Rival patent", "%s now owns %s." % [filed["rival_name"], filed["tech_name"]]
			)
	for target: CompanyData in GameState.holding.companies:
		var royalties: float = get_monthly_royalties(target)
		if royalties > 0.0:
			_operations.move_cash(target.company_id, royalties, "patent_royalties")
		_collect_sublease(target.company_id)
		if target.autopilot_enabled:
			autopilot.pay_dividend(target)
	if not GameState.holding.is_chartered():
		return
	_collect_sublease(GameState.HOLDING_ENTITY_ID)
	var salaries: float = 0.0
	for director: EmployeeData in get_directors():
		salaries += _operations.get_salary_due(director, _days_per_month)
	var rent: float = _operations.real_estate.get_total_rent(GameState.HOLDING_ENTITY_ID)
	if rent > 0.0:
		_operations.move_cash(GameState.HOLDING_ENTITY_ID, -rent, "rent")
	if salaries > 0.0:
		_operations.move_cash(GameState.HOLDING_ENTITY_ID, -salaries, "salaries")
	if GameState.holding.cash < 0.0:
		_session.post_alert(GameSession.SEVERITY_WARNING, "The holding is in debt", "Collect dividends or invest. Research is paused.")
		_session.interrupt_routine()
	GameState.holding.last_month_ledger = GameState.holding.month_ledger
	GameState.holding.month_ledger = {}


func _collect_sublease(owner_id: String) -> void:
	var income: float = _operations.real_estate.get_total_sublease_income(owner_id)
	if income > 0.0:
		_operations.move_cash(owner_id, income, "sublease_income")


func _fund_research() -> void:
	var cost: float = get_rnd_spending() / _days_per_month
	if cost > 0.0 and GameState.holding.cash >= cost:
		_operations.move_cash(GameState.HOLDING_ENTITY_ID, -cost, "research")
		GameState.holding.research_points += (
			cost * float(_rules["holding"]["rnd_points_per_dollar"]) * _operations.offices.get_director_mult()
		)


## The Group CFO covers the debt of companies as long as the holding keeps its reserve.
func _rescue_companies() -> void:
	if GameState.holding.get_director(ExecutiveEngine.ROLE_CFO) == null:
		return
	var reserve: float = executives.get_director_effect(ExecutiveEngine.ROLE_CFO, "rescue_reserve")
	for target: CompanyData in GameState.holding.companies:
		if target.cash < 0.0 and GameState.holding.cash + target.cash >= reserve:
			var amount: float = -target.cash
			inject_capital(target, amount)
			_session.post_alert(
				GameSession.SEVERITY_INFO, "CFO covers a debt", "%s received $%d." % [target.company_name, ceili(amount)]
			)


## The VP of HR hires one person per day for every free desk a company can pay for.
func _fill_desks(target: CompanyData) -> void:
	var months: float = executives.get_director_effect(ExecutiveEngine.ROLE_HR, "cash_months_required")
	autopilot.hire_best(target, _operations.get_monthly_costs(target) * months)


## The VP of Infrastructure buys one rack per day while the servers are overloaded.
func _expand_servers(target: CompanyData) -> void:
	var effects: EffectSet = _operations.get_effects(target)
	if not _operations.infrastructure.needs_expansion(
		target, _operations.get_mult("hosting_mult", effects), _operations.get_mult("compute_mult", effects)
	):
		return
	var reserve: float = autopilot.get_reserve(target)
	for item_id: String in _operations.infrastructure.get_rack_item_ids():
		if target.cash - _operations.get_item_price(item_id, target.company_id) < reserve:
			continue
		for assignment: FloorAssignment in target.assigned_floors:
			var cell: Vector2i = _operations.layout.find_free_cell(
				GameState.real_estate.get_floor(assignment.building_id, assignment.floor_index),
				GameState.real_estate.get_building(assignment.building_id), item_id
			)
			if cell.x >= 0 and _operations.place_item(assignment.building_id, assignment.floor_index, item_id, cell, 0):
				EventBus.real_estate_changed.emit(
					assignment.building_id, assignment.floor_index, CompanyOperations.OWNERSHIP_OWNED
				)
				return


func _has_company_in(vertical_id: String) -> bool:
	for target: CompanyData in GameState.holding.companies:
		if target.vertical_id == vertical_id:
			return true
	return false
