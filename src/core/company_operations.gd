class_name CompanyOperations
extends RefCounted
## Runs every company of the founder: offices, staff, products, the release calendar and the awards.
## Connects the engines to the clock and moves the money. Methods act on the company the founder
## manages right now, unless another one is given.

## Staff got credit for the time it worked. What each person brought is in StaffPost.output. On the
## full hour that is everybody, in between only some companies, see get_settle_minutes.
signal work_settled(is_full_hour: bool)

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_next_company_number", "_managed_company_id"]

const OWNERSHIP_VACANT: String = "vacant"
const OWNERSHIP_RENTED: String = "rent_floor"
const OWNERSHIP_OWNED: String = "buy_floor"
const OWNERSHIP_BUILDING: String = "buy_whole_building"
const OWNERSHIP_SUBLEASED: String = "sublease_floor"
## Property of the group without anybody on it.
const OWNERSHIP_IDLE: String = "idle_floor"

var real_estate: RealEstateEngine
var layout: OfficeLayout
var staff: StaffEngine
var departments: DepartmentEngine
var projects: ProjectEngine
var press: PressEngine
var calendar: ReleaseCalendarEngine
var awards: AwardsEngine
var infrastructure: InfrastructureEngine
var synergies: SynergyEngine
var offices: OfficeOperations
var group: GroupOperations
var market: MarketOperations

## Everything the founder earned with their own hands since the game was opened, by type of point.
var founder_output: Dictionary = {}

## The company the founder looks after right now, or null while there is none.
var company: CompanyData:
	get:
		var managed: CompanyData = GameState.holding.get_company(_managed_company_id)
		if managed == null and not GameState.holding.companies.is_empty():
			managed = GameState.holding.companies[0]
		return managed

var _session: GameSession
var _rules: Dictionary
var _group_rules: Dictionary
var _days_per_month: int = 0
var _hours_per_day: int = 0
var _nominees_day: int = 0
var _next_company_number: int = 1
var _managed_company_id: String = ""


func _init(session: GameSession, random_seed: int) -> void:
	_session = session
	_rules = DataLoader.get_catalog("company_rules")
	_group_rules = DataLoader.get_catalog("group_rules")
	var clock_config: Dictionary = DataLoader.get_section("simulation_config", "clock")
	var rival_catalog: Dictionary = DataLoader.get_catalog("rival_products")
	_days_per_month = int(clock_config["days_per_month"])
	_hours_per_day = int(clock_config["hours_per_day"])
	real_estate = RealEstateEngine.new(
		GameState.real_estate, DataLoader.get_entries("real_estate", "districts"), _rules["real_estate"],
		_group_rules["property"], random_seed + 5
	)
	layout = OfficeLayout.new(
		DataLoader.get_catalog("furniture"), int(_rules["real_estate"]["elevator_clear_cells"])
	)
	staff = StaffEngine.new(
		DataLoader.get_catalog("staff"), DataLoader.get_section("character_parts", "slots"), random_seed + 1
	)
	departments = DepartmentEngine.new(DataLoader.get_catalog("department_rules"), staff, _days_per_month)
	projects = ProjectEngine.new(
		DataLoader.get_catalog("project_rules"), DataLoader.get_entries("verticals", "verticals"),
		DataLoader.get_entries("parody_registry", "platforms"),
		DataLoader.get_entries("parody_registry", "third_party_engines"), DataLoader.get_catalog("project_points")
	)
	press = PressEngine.new(
		DataLoader.get_entries("parody_registry", "press_outlets"), DataLoader.get_catalog("press_reviews"), random_seed + 2
	)
	calendar = ReleaseCalendarEngine.new(GameState.rivals, rival_catalog, clock_config, random_seed + 3)
	awards = AwardsEngine.new(DataLoader.get_catalog("awards_config"), rival_catalog, random_seed + 4)
	infrastructure = InfrastructureEngine.new(
		_group_rules["infrastructure"], layout, real_estate, projects, GameState.real_estate
	)
	synergies = SynergyEngine.new(
		DataLoader.get_entries("verticals", "cross_company_synergies"), _group_rules["synergies"]
	)
	group = GroupOperations.new(session, self, random_seed)
	offices = OfficeOperations.new(session, self)
	infrastructure.get_floor_compute = offices.get_compute
	market = MarketOperations.new(session, self, random_seed)
	_nominees_day = awards.get_day() - int(rival_catalog["rules"]["nominees_announced_days_before"])
	calendar.schedule_first_launches(GameState.world_clock.month, GameState.world_clock.year)
	calendar.collect_announcements(GameState.world_clock.month, GameState.world_clock.year)
	EventBus.minute_passed.connect(offices.tick_minute)
	offices.routine_stepped.connect(_on_routine_stepped)
	EventBus.hour_passed.connect(_on_hour_passed)
	EventBus.day_passed.connect(_on_day_passed)
	EventBus.month_passed.connect(_on_month_passed)


func disconnect_clock() -> void:
	EventBus.minute_passed.disconnect(offices.tick_minute)
	offices.routine_stepped.disconnect(_on_routine_stepped)
	EventBus.hour_passed.disconnect(_on_hour_passed)
	EventBus.day_passed.disconnect(_on_day_passed)
	EventBus.month_passed.disconnect(_on_month_passed)


# --- Company -----------------------------------------------------------------------------------


## Chooses the company that the laptop and the founder's own work belong to.
func manage_company(company_id: String) -> void:
	if GameState.holding.get_company(company_id) != null:
		_managed_company_id = company_id


func get_registration_fee() -> float:
	return float(_rules["founding"]["registration_fee"])


func get_max_companies() -> int:
	return int(_session.effects.get_max("max_owned_companies", float(_rules["founding"]["max_companies"])))


func can_found_company() -> bool:
	return GameState.holding.companies.size() < get_max_companies()


## Registers the company and moves the starting capital from the founder's own pocket.
func found_company(company_name: String, vertical_id: String, capital: float) -> bool:
	var trimmed_name: String = company_name.strip_edges()
	if not can_found_company() or trimmed_name.is_empty() or capital < 0.0:
		return false
	if not _rules["founding"]["vertical_ids"].has(vertical_id):
		return false
	if not _session.can_afford(get_registration_fee() + capital):
		return false
	var founded: CompanyData = CompanyData.create("company_%d" % _next_company_number, trimmed_name, vertical_id, 0.0)
	_next_company_number += 1
	founded.reputation = float(_rules["founding"]["starting_reputation"])
	founded.cap_table[str(_rules["founding"]["founder_holder_id"])] = 100.0
	if not GameState.register_company(founded):
		return false
	_managed_company_id = founded.company_id
	_session.change_cash(-get_registration_fee(), "company_registration")
	invest(capital)
	_refresh_candidates()
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "Company founded", trimmed_name)
	_session.record_stat("companies_founded", 1.0)
	return true


## Adds a company that was bought instead of founded. Returns null when the group is full.
func adopt_company(company_name: String, vertical_id: String, cash: float, reputation: float) -> CompanyData:
	if not can_found_company() or not _rules["founding"]["vertical_ids"].has(vertical_id):
		return null
	var adopted: CompanyData = CompanyData.create("company_%d" % _next_company_number, company_name, vertical_id, 0.0)
	_next_company_number += 1
	adopted.cap_table[str(_rules["founding"]["founder_holder_id"])] = 100.0
	if not GameState.register_company(adopted):
		return null
	change_reputation(reputation, adopted)
	if cash > 0.0:
		move_cash(adopted.company_id, cash, "acquisition")
	return adopted


## What the founder has to add from their own pocket so that the company can pay the price.
func get_missing_cash(price: float, target: CompanyData = company) -> float:
	return maxf(price - target.cash, 0.0) if target != null else 0.0


## True when the company can pay, if necessary with an investment by the founder.
func can_cover(price: float, target: CompanyData = company) -> bool:
	return target != null and _session.can_afford(get_missing_cash(price, target))


## Moves personal money into the company.
func invest(amount: float, target: CompanyData = company) -> bool:
	if target == null or amount <= 0.0 or not _session.can_afford(amount):
		return false
	_session.change_cash(-amount, "investment")
	move_cash(target.company_id, amount, "founder_investment")
	return true


## Pays a dividend, which is taxed. Other shareholders take their part of it.
func withdraw(amount: float, target: CompanyData = company) -> bool:
	if target == null or amount <= 0.0 or target.cash < amount:
		return false
	var own_part: float = amount * market.get_owner_share(target.company_id)
	move_cash(target.company_id, -amount, "founder_dividend")
	_session.change_cash(own_part * (1.0 - get_dividend_tax_pct() / 100.0), "dividend")
	market.on_dividend_paid(target.company_id, amount)
	return true


func get_dividend_tax_pct() -> float:
	return maxf(float(_rules["money"]["dividend_tax_pct"]) - group.get_tax_relief_pct(), 0.0)


func can_company_afford(amount: float, target: CompanyData = company) -> bool:
	return target != null and target.cash >= amount


## Rent, salaries, engine licenses and electricity due at the end of a full month.
func get_monthly_costs(target: CompanyData = company) -> float:
	var total: float = 0.0
	if target != null:
		for cost: float in get_monthly_bills(target).values():
			total += cost
	return total


## The same by cash reason.
func get_monthly_bills(target: CompanyData) -> Dictionary:
	return {
		"rent": real_estate.get_total_rent(target.company_id),
		"salaries": staff.get_total_salaries(target) + group.get_ceo_salary(target),
		"engine_licenses": projects.get_monthly_license_cost(target),
		"electricity": infrastructure.get_power_bill(target),
	}


## Everything that changes how well a company works: perks, technology, headquarters, synergies.
func get_effects(target: CompanyData = company, base: EffectSet = _session.effects) -> EffectSet:
	var sources: Array[Dictionary] = _session.research.get_company_effects(target)
	sources.append_array(_session.research.get_holding_effects(GameState.holding))
	sources.append_array(synergies.get_effects(target, GameState.holding))
	return base.combined_with(sources)


## Combined value of all multiplier effects listed under this key in data/group_rules.json.
func get_mult(key: String, effects: EffectSet) -> float:
	return effects.get_multiplier_of(_group_rules["effect_ids"][key])


func get_bonus(key: String, effects: EffectSet) -> float:
	return effects.get_bonus_of(_group_rules["effect_ids"][key])


func change_reputation(amount: float, target: CompanyData = company) -> void:
	if target != null:
		target.reputation = clampf(target.reputation + amount, 0.0, float(_rules["money"]["reputation_max"]))


## The company that made a product, or null.
func find_project_owner(project_id: String) -> CompanyData:
	for candidate: CompanyData in GameState.holding.companies:
		if candidate.get_project(project_id) != null:
			return candidate
	return null


# --- Offices -----------------------------------------------------------------------------------


## The first month is paid when signing.
func rent_floor(building_id: String, floor_index: int, target: CompanyData = company) -> bool:
	var rent: float = real_estate.get_monthly_rent(building_id)
	if not can_cover(rent, target) or not real_estate.rent_floor(target, building_id, floor_index):
		return false
	invest(get_missing_cash(rent, target), target)
	move_cash(target.company_id, -rent, "rent")
	EventBus.real_estate_changed.emit(building_id, floor_index, OWNERSHIP_RENTED)
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "Lease signed", "Press B on the floor to furnish it.")
	return true


func buy_floor(building_id: String, floor_index: int, target: CompanyData = company) -> bool:
	var price: float = real_estate.get_buy_price(building_id, _session.effects)
	if not can_cover(price, target) or not real_estate.buy_floor(target, building_id, floor_index):
		return false
	invest(get_missing_cash(price, target), target)
	move_cash(target.company_id, -price, "floor_purchase")
	EventBus.real_estate_changed.emit(building_id, floor_index, OWNERSHIP_OWNED)
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "Floor purchased", "No more rent on this one.")
	return true


## Ends a lease or sells the floor, including the furniture on it.
func release_floor(building_id: String, floor_index: int) -> bool:
	if not get_release_blocker(building_id, floor_index).is_empty():
		return false
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	var owner_id: String = slot.owner_id
	if slot.occupant_company_id != FloorSlot.NO_OCCUPANT:
		_empty_floor(building_id, floor_index)
	if owner_id != FloorSlot.NO_OCCUPANT:
		real_estate.sell_floor(building_id, floor_index)
		move_cash(owner_id, real_estate.get_resale_value(building_id), "floor_sale")
	EventBus.real_estate_changed.emit(building_id, floor_index, OWNERSHIP_VACANT)
	return true


## Moves everybody out of a floor the group owns, so that it can be subleased or reassigned.
func move_out(building_id: String, floor_index: int) -> bool:
	if not get_release_blocker(building_id, floor_index).is_empty():
		return false
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	if slot.ownership != FloorSlot.Ownership.OWNED or slot.is_idle():
		return false
	_empty_floor(building_id, floor_index)
	EventBus.real_estate_changed.emit(building_id, floor_index, OWNERSHIP_IDLE)
	return true


## Returns why the floor cannot be given up, or an empty string when it can.
func get_release_blocker(building_id: String, floor_index: int) -> String:
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	if slot == null or slot.ownership == FloorSlot.Ownership.VACANT:
		return "This floor is not yours."
	if slot.is_subleased():
		return "End the sublease first."
	if slot.occupant_company_id == GameState.HOLDING_ENTITY_ID and not GameState.holding.executives.is_empty():
		return "The executives need a headquarters. Let them go first."
	var occupant: CompanyData = GameState.holding.get_company(slot.occupant_company_id)
	if occupant != null and get_workstation_count(occupant) - layout.count_workstations(slot) < occupant.get_headcount():
		return "Your staff would have nowhere to sit."
	return ""


func get_workstation_count(target: CompanyData = company) -> int:
	var count: int = 0
	for slot: FloorSlot in get_company_slots(target):
		count += layout.count_workstations(slot)
	return count


func get_company_slots(target: CompanyData = company) -> Array[FloorSlot]:
	var slots: Array[FloorSlot] = []
	if target != null:
		for assignment: FloorAssignment in target.assigned_floors:
			slots.append(GameState.real_estate.get_floor(assignment.building_id, assignment.floor_index))
	return slots


## Lifts the mood of everybody in the company once a day. Autopilot cannot do this.
func walk_floor(target: CompanyData) -> bool:
	if target.get_headcount() == 0 or target.last_floor_walk_day == _session.get_day_number():
		return false
	if not is_office_hour(GameState.world_clock.hour):
		return false
	var bonus: float = float(_group_rules["floor_walk_morale"])
	target.last_floor_walk_day = _session.get_day_number()
	staff.lift_morale(target, bonus)
	_session.post_alert(
		GameSession.SEVERITY_SUCCESS, "Floor walk", "%s is happy to see you. Morale +%d." % [target.company_name, int(bonus)]
	)
	return true


func _empty_floor(building_id: String, floor_index: int) -> void:
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	var furniture_value: float = 0.0
	for placed_item: Dictionary in slot.grid_items:
		furniture_value += get_furniture_resale(str(placed_item["item_id"]))
	for wall: Dictionary in slot.walls:
		furniture_value += offices.get_wall_resale(str(wall["item_id"]))
	var occupant_id: String = slot.occupant_company_id
	real_estate.vacate_floor(GameState.holding, building_id, floor_index)
	if furniture_value > 0.0:
		move_cash(occupant_id, furniture_value, "furniture_sale")


# --- Furniture ---------------------------------------------------------------------------------


## The company or the holding that works on a floor pays for its furniture. Empty when nobody does.
func get_floor_tenant(building_id: String, floor_index: int) -> String:
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	return slot.occupant_company_id if slot != null else FloorSlot.NO_OCCUPANT


func get_entity_cash(entity_id: String) -> float:
	if entity_id == GameState.HOLDING_ENTITY_ID:
		return GameState.holding.cash
	var target: CompanyData = GameState.holding.get_company(entity_id)
	return target.cash if target != null else 0.0


## Name of a company or of the group.
func get_entity_name(entity_id: String) -> String:
	if entity_id == GameState.HOLDING_ENTITY_ID:
		return GameState.holding.group_name
	var target: CompanyData = GameState.holding.get_company(entity_id)
	return target.company_name if target != null else ""


func get_item_price(item_id: String, entity_id: String) -> float:
	var price: float = float(layout.get_item(item_id)["price"])
	var target: CompanyData = GameState.holding.get_company(entity_id)
	if target == null or not layout.is_rack(item_id):
		return price
	return roundf(price * get_mult("hardware_mult", get_effects(target)))


## Trophies can be placed once for every time they were won.
func get_available_trophies(item_id: String, target: CompanyData = company) -> int:
	if target == null:
		return 0
	var placed: int = 0
	for slot: FloorSlot in get_company_slots(target):
		placed += layout.count_item(slot, item_id)
	return target.trophies.count(item_id) - placed


func get_furniture_resale(item_id: String) -> float:
	return get_resale_value(float(layout.get_item(item_id)["price"]))


func get_resale_value(price: float) -> float:
	return roundf(price * float(_rules["real_estate"]["furniture_resale_pct"]) / 100.0)


func can_place_item(
	building_id: String, floor_index: int, item_id: String, cell: Vector2i, rotation: int
) -> bool:
	var tenant_id: String = get_floor_tenant(building_id, floor_index)
	var item: Dictionary = layout.get_item(item_id)
	if tenant_id == FloorSlot.NO_OCCUPANT or item.is_empty():
		return false
	if bool(item.get("requires_hq", false)) and tenant_id != GameState.HOLDING_ENTITY_ID:
		return false
	if get_entity_cash(tenant_id) < get_item_price(item_id, tenant_id):
		return false
	if bool(item.get("is_trophy", false)):
		if get_available_trophies(item_id, GameState.holding.get_company(tenant_id)) <= 0:
			return false
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	var building: BuildingData = GameState.real_estate.get_building(building_id)
	if not layout.has_power_for(slot, building, item_id, real_estate.get_power_capacity(building_id)):
		return false
	return layout.can_place(slot, building, item_id, cell, rotation)


func place_item(building_id: String, floor_index: int, item_id: String, cell: Vector2i, rotation: int) -> bool:
	if not can_place_item(building_id, floor_index, item_id, cell, rotation):
		return false
	var tenant_id: String = get_floor_tenant(building_id, floor_index)
	var price: float = get_item_price(item_id, tenant_id)
	layout.place(GameState.real_estate.get_floor(building_id, floor_index), item_id, cell, rotation)
	if price > 0.0:
		move_cash(tenant_id, -price, "furniture")
	return true


## Places the item in rows with aisles until the floor, the power or the money runs out. Returns how
## many were placed.
func fill_floor(building_id: String, floor_index: int, item_id: String) -> int:
	var grid_size: Vector2i = GameState.real_estate.get_building(building_id).grid_size_per_floor
	var aisle: int = int(DataLoader.get_catalog("department_rules")["fill_aisle_cells"])
	var step: Vector2i = layout.get_footprint(item_id, 0) + Vector2i(aisle, aisle)
	var placed: int = 0
	# The first rows stay free, so nobody walls in the elevator and the terminal.
	for y: int in range(int(_rules["real_estate"]["elevator_clear_cells"]), grid_size.y, step.y):
		for x: int in range(0, grid_size.x, step.x):
			placed += 1 if place_item(building_id, floor_index, item_id, Vector2i(x, y), 0) else 0
	return placed


## Sells whatever covers the cell. Occupied workstations cannot be sold.
func remove_item(building_id: String, floor_index: int, cell: Vector2i) -> bool:
	var tenant_id: String = get_floor_tenant(building_id, floor_index)
	if tenant_id == FloorSlot.NO_OCCUPANT:
		return false
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	var index: int = layout.find_item_at(slot, cell)
	if index < 0:
		return false
	var item_id: String = slot.grid_items[index]["item_id"]
	var lost_seats: int = int(layout.get_item(item_id)["workstations"])
	var tenant: CompanyData = GameState.holding.get_company(tenant_id)
	if tenant != null and lost_seats > 0 and get_workstation_count(tenant) - lost_seats < tenant.get_headcount():
		return false
	layout.remove_at(slot, index)
	if get_furniture_resale(item_id) > 0.0:
		move_cash(tenant_id, get_furniture_resale(item_id), "furniture_sale")
	return true


func can_move_item(building_id: String, floor_index: int, from: Vector2i, to: Vector2i, rotation: int) -> bool:
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	var index: int = layout.find_item_at(slot, from)
	if index < 0 or slot.occupant_company_id == FloorSlot.NO_OCCUPANT:
		return false
	# The item must not be in its own way.
	var placed_item: Dictionary = slot.grid_items.pop_at(index)
	var can_move: bool = layout.can_place(
		slot, GameState.real_estate.get_building(building_id), str(placed_item["item_id"]), to, rotation
	)
	slot.grid_items.insert(index, placed_item)
	return can_move


## Puts furniture somewhere else for free. It keeps its place in the list, so whoever sits there moves along.
func move_item(building_id: String, floor_index: int, from: Vector2i, to: Vector2i, rotation: int) -> bool:
	if not can_move_item(building_id, floor_index, from, to, rotation):
		return false
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	var index: int = layout.find_item_at(slot, from)
	slot.grid_items[index] = {
		"item_id": slot.grid_items[index]["item_id"], "x": to.x, "y": to.y,
		"rotation": posmod(rotation, OfficeLayout.ROTATION_COUNT)
	}
	slot.touch()
	return true


# --- Servers -----------------------------------------------------------------------------------


func get_server_load_pct(target: CompanyData = company) -> float:
	var effects: EffectSet = get_effects(target)
	return infrastructure.get_load_pct(target, get_mult("hosting_mult", effects), get_mult("compute_mult", effects))


func get_server_capacity(target: CompanyData = company) -> float:
	return infrastructure.get_capacity(target, get_mult("compute_mult", get_effects(target)))


## What renting the missing servers costs per month.
func get_hosting_bill(target: CompanyData = company) -> float:
	var effects: EffectSet = get_effects(target)
	return infrastructure.get_hosting_bill(target, get_mult("hosting_mult", effects), get_mult("compute_mult", effects))


# --- Staff -------------------------------------------------------------------------------------


## Returns why nobody can be hired, or an empty string when somebody can.
func get_hiring_blocker(target: CompanyData = company) -> String:
	if target == null:
		return "Found a company first."
	if target.get_headcount() >= get_workstation_count(target):
		return "Every workstation is taken. Rent a floor and press B to add desks."
	return ""


func get_hiring_fee(candidate: EmployeeData, target: CompanyData = company) -> float:
	var fee: float = staff.get_hiring_fee(candidate)
	if target != null and _session.research.has_open_source(target):
		fee = roundf(fee * float(_group_rules["research"]["open_source_hiring_fee_mult"]))
	return fee


func hire(employee_id: String, target: CompanyData = company) -> bool:
	var candidate: EmployeeData = staff.get_candidate(employee_id)
	if candidate == null or not get_hiring_blocker(target).is_empty():
		return false
	var fee: float = get_hiring_fee(candidate, target)
	if not can_company_afford(fee, target):
		return false
	move_cash(target.company_id, -fee, "recruiting")
	welcome(candidate, target)
	return true


## The first day of somebody who already agreed to everything.
func welcome(candidate: EmployeeData, target: CompanyData) -> void:
	staff.hire(target, candidate, _session.get_day_number())
	_session.post_alert(
		GameSession.SEVERITY_SUCCESS, "Welcome aboard", "%s joins %s." % [candidate.employee_name, target.company_name]
	)
	_session.record_stat("people_hired", 1.0)
	if target.is_departmental:
		departments.reorganize(target)
	else:
		_reorganize_if_crowded(target)


## Lets somebody go and pays what they earned this month.
func dismiss(employee_id: String, target: CompanyData = company) -> bool:
	var employee: EmployeeData = target.get_employee(employee_id) if target != null else null
	if employee == null:
		return false
	move_cash(target.company_id, -get_salary_due(employee, GameState.world_clock.day - 1), "salaries")
	staff.dismiss(target, employee)
	_session.people.update_jobs()
	return true


## The most people of the company that share one floor. Seats fill up floor by floor.
func get_largest_crew(target: CompanyData) -> int:
	var largest: int = 0
	for office: FloorOffice in offices.get_company_offices(target):
		largest = maxi(largest, office.people)
	return largest


## Large companies may move to departments before a floor gets crowded.
func can_reorganize(target: CompanyData = company) -> bool:
	return target != null and not target.is_departmental and target.get_headcount() > departments.get_floor_limit()


func reorganize(target: CompanyData = company) -> bool:
	if not can_reorganize(target):
		return false
	departments.reorganize(target)
	_notify(
		target, GameSession.SEVERITY_INFO, "Reorganized into departments",
		"%d people. The best of every role stay as its heads." % target.get_headcount()
	)
	return true


func _reorganize_if_crowded(target: CompanyData) -> void:
	if not target.is_departmental and get_largest_crew(target) > departments.get_floor_limit():
		reorganize(target)


## Keys: skills, monthly_salary (per person) and fee (for everybody together).
func get_batch_offer(role_id: String, count: int, target: CompanyData = company) -> Dictionary:
	var fee_mult: float = 1.0
	if _session.research.has_open_source(target):
		fee_mult = float(_group_rules["research"]["open_source_hiring_fee_mult"])
	return departments.get_offer(role_id, count, target.reputation + group.get_prestige(), fee_mult)


## Returns why this many people cannot be hired at once, or an empty string when they can.
func get_batch_blocker(role_id: String, count: int, target: CompanyData = company) -> String:
	if target == null or not target.is_departmental:
		return "Only companies with departments hire through the agency."
	var free_seats: int = get_workstation_count(target) - target.get_headcount()
	if count <= 0 or free_seats < count:
		return "Only %d workstations are free." % maxi(free_seats, 0)
	if not can_company_afford(float(get_batch_offer(role_id, count, target)["fee"]), target):
		return "The company cannot afford the agency fee."
	return ""


func hire_batch(role_id: String, count: int, target: CompanyData = company) -> bool:
	if not get_batch_blocker(role_id, count, target).is_empty():
		return false
	var offer: Dictionary = get_batch_offer(role_id, count, target)
	departments.hire(target, role_id, count, offer, _session.get_day_number())
	move_cash(target.company_id, -float(offer["fee"]), "recruiting")
	_session.record_stat("people_hired", float(count))
	return true


## Lets average people go and pays what they earned this month.
func lay_off(role_id: String, count: int, target: CompanyData = company) -> bool:
	var department: DepartmentData = target.get_department(role_id) if target != null else null
	if department == null or count <= 0 or count > department.headcount:
		return false
	var due: float = departments.get_salary_due(department, GameState.world_clock.day - 1, _session.get_day_number())
	move_cash(target.company_id, -roundf(due * count / department.headcount), "salaries")
	departments.shrink(target, department, count)
	return true


## Who sits where on one floor. Entries: { "item": placed item, "employee": EmployeeData or null,
## "post": StaffPost }. Empty seats are free for the founder. People without a name get a face.
func get_seating(building_id: String, floor_index: int) -> Array[Dictionary]:
	var seating: Array[Dictionary] = []
	var tenant_id: String = get_floor_tenant(building_id, floor_index)
	if tenant_id == FloorSlot.NO_OCCUPANT:
		return seating
	var tenant: CompanyData = GameState.holding.get_company(tenant_id)
	for post: StaffPost in offices.get_office(building_id, floor_index).posts:
		var employee: EmployeeData = post.employee
		if post.member_index >= 0:
			employee = departments.create_member(tenant, post.member_index)
			employee.role_id = post.role_id
		seating.append({"item": post.item, "employee": employee, "post": post})
	return seating


func is_researcher(role_id: String) -> bool:
	return role_id == _group_rules["research"]["researcher_role_id"]


func is_office_hour(hour: int) -> bool:
	return hour >= int(_rules["office_hours"]["from_hour"]) and hour < int(_rules["office_hours"]["to_hour"])


func get_morale_target(target: CompanyData = company) -> float:
	return staff.get_morale_target(
		_get_office_average(offices.get_comfort, target), _get_boss_leadership(target), target.cash < 0.0
	)


func get_office_productivity(target: CompanyData = company) -> float:
	return _get_office_average(
		func(office: FloorOffice) -> float: return layout.get_productivity(office.slot), target
	)


# --- Projects ----------------------------------------------------------------------------------


## The product the team is working on, or null.
func get_active_project(target: CompanyData = company) -> ProjectData:
	return target.active_projects[0] if target != null and not target.active_projects.is_empty() else null


## Returns why the draft cannot be started, or an empty string when it can.
func get_draft_blocker(draft: Dictionary, target: CompanyData = company) -> String:
	return projects.get_draft_blocker(target, draft, _session.effects, get_mult("training_mult", get_effects(target)))


func get_upfront_cost(draft: Dictionary, target: CompanyData = company) -> float:
	return projects.get_upfront_cost(target, draft, _session.effects, get_mult("training_mult", get_effects(target)))


func start_project(draft: Dictionary, target: CompanyData = company) -> bool:
	if target == null or not get_draft_blocker(draft, target).is_empty():
		return false
	var cost: float = get_upfront_cost(draft, target)
	var project: ProjectData = projects.start_project(target, draft)
	if cost > 0.0:
		move_cash(target.company_id, -cost, "project_setup")
		project.add_cost(cost)
	EventBus.project_started.emit(target.company_id, project.project_id)
	_notify(target, GameSession.SEVERITY_INFO, "Project started", project.project_name)
	return true


## Finishes the development or the update at once, at the skill level of the founder. Debug only.
func rush_project(effort_mult: float) -> bool:
	var project: ProjectData = get_active_project()
	if project == null or project.stage == ProjectData.Stage.POLISH:
		return false
	_work_on_project(company, project, _session.founder.skills, project.effort_hours * effort_mult, 1.0, get_mult("bug_mult", get_effects()))
	return true


func cancel_project(target: CompanyData = company) -> bool:
	var project: ProjectData = get_active_project(target)
	if project == null:
		return false
	target.active_projects.erase(project)
	projects.points.forget(project)
	if project.is_launched:
		project.stage = ProjectData.Stage.LIVE
	return true


## Decides how the team works for the rest of the running phase of development.
func choose_stage_option(option_id: String, target: CompanyData = company) -> bool:
	var project: ProjectData = get_active_project(target)
	return project != null and projects.points.choose(project, option_id)


## A product in an update is in both lists of its company, but a save holds two copies of it.
func relink_projects() -> void:
	for target: CompanyData in GameState.holding.companies:
		for index: int in target.active_projects.size():
			for launched: ProjectData in target.launched_products:
				if launched.project_id == target.active_projects[index].project_id:
					target.active_projects[index] = launched


## What the critics would say today. Teams see this as a rough internal estimate.
func get_estimated_score(project: ProjectData, target: CompanyData = company) -> float:
	return projects.get_true_score(
		project, _get_best_leadership(target), get_bonus("quality_points", get_effects(target))
	)


func run_campaign(project_id: String, campaign_id: String, target: CompanyData = company) -> bool:
	var project: ProjectData = target.get_project(project_id) if target != null else null
	if project == null or project.is_launched:
		return false
	var cost: float = projects.get_campaign_cost(project, campaign_id)
	if not can_company_afford(cost, target):
		return false
	move_cash(target.company_id, -cost, "marketing")
	project.add_cost(cost)
	projects.apply_campaign(project, campaign_id)
	return true


## Rival products that would share the launch month with something launched today.
func get_current_collisions(target: CompanyData = company) -> Array[Dictionary]:
	var clock: WorldClockState = GameState.world_clock
	return calendar.get_collisions(target.vertical_id, clock.month, clock.year)


func launch_project(project_id: String, target: CompanyData = company) -> bool:
	var project: ProjectData = target.get_project(project_id) if target != null else null
	if project == null or project.stage != ProjectData.Stage.POLISH:
		return false
	var clock: WorldClockState = GameState.world_clock
	project.launch_day = clock.day
	project.launch_month = clock.month
	project.launch_year = clock.year
	var critic_score: float = press.review(project, get_estimated_score(project, target))
	projects.launch(target, project, critic_score, get_current_collisions(target).size())
	change_reputation(projects.get_launch_reputation(critic_score), target)
	EventBus.project_launched.emit(target.company_id, project.project_id, critic_score)
	var quotes: Array[String] = []
	for review: Dictionary in project.reviews:
		quotes.append(str(review["quote"]))
	EventBus.game_review_published.emit(project.project_id, critic_score, quotes)
	if target.autopilot_enabled:
		_notify(
			target, GameSession.SEVERITY_SUCCESS, "Launched by autopilot",
			"%s, critics say %d." % [project.project_name, roundi(critic_score)]
		)
	if projects.is_overhyped(project.launch_hype, critic_score):
		change_reputation(projects.get_overhype_reputation(), target)
		_notify(target, GameSession.SEVERITY_DANGER, "Review bomb", "The trailer promised a different product.")
	_session.record_stat("products_launched", 1.0)
	if critic_score >= float(DataLoader.get_entries("press_reviews", "bands")[0]["min_score"]):
		_session.record_stat("great_launches", 1.0)
	return true


func start_update(project_id: String, target: CompanyData = company) -> bool:
	var project: ProjectData = target.get_project(project_id) if target != null else null
	if project == null or not projects.start_update(target, project):
		return false
	EventBus.project_started.emit(target.company_id, project.project_id)
	return true


## One minute of the founder's own work on the active project of the managed company.
func founder_work_minute(work_effects: EffectSet, workspace_mult: float) -> void:
	var target: CompanyData = company
	var project: ProjectData = get_active_project(target)
	var founder: FounderData = _session.founder
	var effects: EffectSet = get_effects(target, work_effects)
	var speed: float = projects.get_founder_focus_mult(founder.focus) * workspace_mult
	speed *= get_team_speed_mult(target, effects)
	if target.get_headcount() == 0:
		speed *= work_effects.get_multiplier(projects.get_solo_effect_id())
	for effect_id: String in projects.get_vertical_rules(target.vertical_id)["speed_effects"]:
		speed *= work_effects.get_multiplier(effect_id)
	var weights: Dictionary = projects.get_skill_weights(project)
	var hours: float = 1.0 / FounderEngine.MINUTES_PER_HOUR
	target.research_points += float(_group_rules["research"]["founder_points_per_hour"]) * hours
	_work_on_project(target, project, founder.skills, hours, speed, get_mult("bug_mult", effects), founder_output)
	for skill_id: String in weights:
		_session.grant_xp(skill_id, float(weights[skill_id]) * projects.get_founder_xp_per_hour() * hours)


## Speed from technology, synergies and offices in a building made for this kind of work.
func get_team_speed_mult(target: CompanyData, effects: EffectSet) -> float:
	var result: float = get_mult("speed_mult", effects)
	for assignment: FloorAssignment in target.assigned_floors:
		if GameState.real_estate.get_building(assignment.building_id).bonus_vertical == target.vertical_id:
			return result * float(_group_rules["bonus_vertical_speed_mult"])
	return result


# --- Awards ------------------------------------------------------------------------------------


## True during the whole day of the event.
func is_event_active(event_id: String) -> bool:
	var clock: WorldClockState = GameState.world_clock
	return event_id == awards.get_event_id() and clock.month == awards.get_month() and clock.day == awards.get_day()


## Reveals the winners and hands out the rewards. Happens once a year, with or without the founder.
func hold_ceremony() -> bool:
	if not awards.has_pending_ceremony():
		return false
	var winners: Dictionary = awards.hold_ceremony()
	for category: Dictionary in awards.get_categories():
		var project_id: String = str(winners.get(category["category_id"], {}).get("project_id", ""))
		var winner: CompanyData = find_project_owner(project_id)
		if winner != null:
			_receive_award(winner, category, winner.get_project(project_id))
	EventBus.awards_ceremony_completed.emit(awards.year, winners)
	return true


func _receive_award(target: CompanyData, category: Dictionary, project: ProjectData) -> void:
	var rewards: Dictionary = category["winner_rewards"]
	target.trophies.append(str(rewards["trophy_item_id"]))
	change_reputation(float(rewards.get("reputation_bonus", 0.0)), target)
	if rewards.has("sales_boost_mult"):
		project.sales_boost_mult = float(rewards["sales_boost_mult"])
		project.sales_boost_days_left = int(rewards["sales_boost_days"])
	_session.post_alert(GameSession.SEVERITY_SUCCESS, str(category["label"]), "%s wins! Place the trophy with B." % project.project_name)
	_session.record_stat("awards_won", 1.0)


# --- Clock -------------------------------------------------------------------------------------


func _on_hour_passed(hour: int, _day: int) -> void:
	# The hour that just ended is the one that was worked and sold.
	if is_office_hour(hour - 1):
		for target: CompanyData in GameState.holding.companies:
			_settle_work(target)
		work_settled.emit(true)
	for target: CompanyData in GameState.holding.companies:
		_sell_hour(target, posmod(hour - 1, _hours_per_day))
		_book_team_costs(target)
	if is_event_active(awards.get_event_id()) and awards.has_pending_ceremony():
		var hall: Dictionary = DataLoader.find_entry("locations", "locations", "event_id", awards.get_event_id())
		if hour == int(hall["open_hour"]):
			_session.post_alert(GameSession.SEVERITY_INFO, "The Pixel Awards are tonight", "Pixel Hall, Pixel Quarter. Doors are open.")
			_session.interrupt_routine()
		elif hour == int(hall["close_hour"]):
			hold_ceremony()
			_session.post_alert(GameSession.SEVERITY_INFO, "The Pixel Awards are over", "See Releases on your phone for the winners.")


## The founder sees the work of their own companies grow within the hour.
func _on_routine_stepped() -> void:
	if GameState.world_clock.minute == 0:
		return
	for target: CompanyData in GameState.holding.companies:
		if get_settle_minutes(target) < FounderEngine.MINUTES_PER_HOUR:
			_settle_work(target)
	work_settled.emit(false)


func _on_day_passed(day: int, month: int, year: int) -> void:
	_tick_calendar(day, month, year)
	var is_new_week: bool = (_session.get_day_number() - 1) % staff.get_refresh_interval_days() == 0
	if is_new_week and company != null:
		_refresh_candidates()
	for target: CompanyData in GameState.holding.companies.duplicate():
		_tick_company_day(target)
	group.tick_day()
	market.tick_day()


func _tick_company_day(target: CompanyData) -> void:
	target.day_team_cost = CompanyData.UNKNOWN
	target.day_server_capacity = CompanyData.UNKNOWN
	_tick_products(target)
	target.market_reach *= 1.0 - float(offices.areas.get_rules("marketing")["reach_decay_per_day"])
	offices.tick_day(target)
	var losses: Dictionary = offices.get_department_morale_losses(target)
	for quitter: EmployeeData in staff.tick_day(target, get_morale_target(target), offices.routine.get_morale_loss(1.0)):
		_notify(target, GameSession.SEVERITY_WARNING, "Resignation", "%s could not take it anymore." % quitter.employee_name)
	var left: int = departments.tick_day(target, get_morale_target(target), _session.get_day_number(), losses)
	if left > 0:
		_notify(target, GameSession.SEVERITY_WARNING, "Resignations", "%d people could not take it anymore." % left)
	_reorganize_if_crowded(target)
	target.days_in_debt = target.days_in_debt + 1 if target.cash < 0.0 else 0
	if target.days_in_debt == 1:
		_notify(
			target, GameSession.SEVERITY_WARNING, "Company in debt",
			"Invest or earn money within %d days." % int(_rules["money"]["bankruptcy_days"])
		)
		_session.interrupt_routine()
	elif target.days_in_debt >= int(_rules["money"]["bankruptcy_days"]):
		_liquidate(target)


func _on_month_passed(month: int, _year: int) -> void:
	for target: CompanyData in GameState.holding.companies:
		_pay_monthly_bills(target)
	group.tick_month()
	for target: CompanyData in GameState.holding.companies:
		target.last_month_ledger = target.month_ledger
		target.month_ledger = {}
	market.tick_month(month)


func _pay_monthly_bills(target: CompanyData) -> void:
	var ceo: EmployeeData = group.get_ceo(target)
	var salaries: float = get_salary_due(ceo, _days_per_month) if ceo != null else 0.0
	for employee: EmployeeData in target.employees:
		salaries += get_salary_due(employee, _days_per_month)
	for department: DepartmentData in target.departments:
		salaries += departments.get_salary_due(department, _days_per_month, _session.get_day_number())
	for bill: Array in [
		["rent", real_estate.get_total_rent(target.company_id)], ["salaries", salaries],
		["engine_licenses", projects.get_monthly_license_cost(target)],
		["electricity", infrastructure.get_power_bill(target)],
	]:
		if float(bill[1]) > 0.0:
			move_cash(target.company_id, -float(bill[1]), str(bill[0]))


func _tick_calendar(day: int, month: int, year: int) -> void:
	for entry: Dictionary in calendar.collect_announcements(month, year):
		EventBus.rival_project_announced.emit(
			entry["rival_id"], entry["name"], entry["vertical"], calendar.get_quarter_label(entry), float(entry["hype"])
		)
	for entry: Dictionary in calendar.collect_launches(day, month, year):
		EventBus.rival_project_launched.emit(entry["rival_id"], entry["name"], entry["vertical"], float(entry["score"]))
		market.on_rival_launch(entry)
		if company != null and entry["vertical"] == company.vertical_id:
			_session.post_alert(GameSession.SEVERITY_INFO, "%s is out" % entry["name"], "%s, critics say %d." % [entry["studio"], roundi(entry["score"])])
	if month == awards.get_month() and day == _nominees_day:
		awards.announce_nominees(year, GameState.holding.companies, GameState.rivals)
		EventBus.awards_nominees_announced.emit(year, awards.nominations)
		_session.post_alert(GameSession.SEVERITY_INFO, "Nominees announced", "The Pixel Awards are on day %d." % awards.get_day())


## The running costs of a company belong to whatever it is working on, hour by hour.
func _book_team_costs(target: CompanyData) -> void:
	var project: ProjectData = get_active_project(target)
	if project != null:
		if target.day_team_cost == CompanyData.UNKNOWN:
			target.day_team_cost = get_monthly_costs(target) / _days_per_month
		project.add_cost(target.day_team_cost / _hours_per_day)


func _get_hour_hosting(target: CompanyData, effects: EffectSet) -> float:
	var demand: float = infrastructure.get_demand(target, get_mult("hosting_mult", effects))
	if demand <= 0.0:
		return 0.0
	if target.day_server_capacity == CompanyData.UNKNOWN:
		target.day_server_capacity = infrastructure.get_capacity(target, get_mult("compute_mult", effects))
	return infrastructure.get_rent_for(demand, target.day_server_capacity) / (_days_per_month * _hours_per_day)


## Own servers lower the bill, so every product carries its share of what is left.
func _book_hosting(target: CompanyData, bill: float) -> void:
	var full_cost: float = 0.0
	for project: ProjectData in target.launched_products:
		full_cost += projects.get_hosting_cost(project)
	if full_cost <= 0.0:
		return
	for project: ProjectData in target.launched_products:
		project.add_cost(bill * projects.get_hosting_cost(project) / full_cost)


func _tick_products(target: CompanyData) -> void:
	for project: ProjectData in target.active_projects:
		projects.points.tick_day(project)
		if not project.is_launched:
			projects.decay_hype(project)
	if target.launched_products.is_empty():
		return
	var demand_mult: float = _get_demand_mult(target, get_effects(target))
	for project: ProjectData in target.launched_products:
		projects.close_sales_day(project, demand_mult)


func _get_demand_mult(target: CompanyData, effects: EffectSet) -> float:
	var demand_mult: float = get_mult("demand_mult", effects) * (1.0 + get_bonus("demand_pct", effects) / 100.0)
	return demand_mult * (1.0 + target.market_reach / 100.0)


## Products sell around the clock. Rented servers are paid by the hour as well.
func _sell_hour(target: CompanyData, hour: int) -> void:
	if target.launched_products.is_empty():
		return
	var effects: EffectSet = get_effects(target)
	var demand_mult: float = _get_demand_mult(target, effects)
	var revenue_mult: float = 1.0 + get_bonus("revenue_pct", effects) / 100.0
	var total: float = 0.0
	for project: ProjectData in target.launched_products:
		if project.stage != ProjectData.Stage.RETIRED:
			total += projects.sell_hour(project, hour, demand_mult, revenue_mult)
	var hosting: float = _get_hour_hosting(target, effects)
	if not is_zero_approx(total):
		move_cash(target.company_id, total, "product_income")
	if hosting > 0.0:
		move_cash(target.company_id, -hosting, "cloud_hosting")
		_book_hosting(target, hosting)


## Researchers earn research points and everybody else builds, unless their area does something
## else. Only the minutes people really worked count, and how well depends on their condition.
## Minutes between two times the staff gets credit for its work. Companies with a CEO, or with
## nothing to finish, are only settled once an hour, because a group can have thousands of people.
func get_settle_minutes(target: CompanyData) -> int:
	var project: ProjectData = get_active_project(target)
	if project == null or target.autopilot_enabled or project.stage == ProjectData.Stage.POLISH:
		return int(FounderEngine.MINUTES_PER_HOUR)
	return offices.routine.get_step_minutes()


## Turns the minutes worked since the last time into progress.
func _settle_work(target: CompanyData) -> void:
	if target.get_headcount() == 0:
		return
	var office_bonus: float = get_office_productivity(target)
	var effects: EffectSet = get_effects(target)
	var project: ProjectData = get_active_project(target)
	var speed_mult: float = get_team_speed_mult(target, effects) * (1.0 + offices.rate_project(target, project))
	var bug_mult: float = get_mult("bug_mult", effects)
	for office: FloorOffice in offices.get_company_offices(target):
		for post: StaffPost in office.named_posts:
			var employee: EmployeeData = post.employee
			var productivity: float = staff.get_productivity(employee.morale, office_bonus)
			_work_post_hour(
				target, project, post, employee.skills, employee.routine.get_finished_minutes() / FounderEngine.MINUTES_PER_HOUR,
				1, productivity, speed_mult, bug_mult
			)
		for crew: Dictionary in office.member_groups:
			var post: StaffPost = crew["post"]
			var department: DepartmentData = target.get_department(post.role_id)
			if department != null and post.is_reachable:
				_work_post_hour(
					target, project, post, department.skills, office.slot.crowd.get_finished_minutes() / FounderEngine.MINUTES_PER_HOUR,
					int(crew["people"]), staff.get_productivity(department.morale, office_bonus), speed_mult, bug_mult
				)
		office.record_output()
	offices.clear_worked_minutes(target)


## Work of several people with the same role, skills and area. hours is what each of them worked.
func _work_post_hour(
	target: CompanyData, project: ProjectData, post: StaffPost, skills: Dictionary, hours: float, people: int,
	productivity: float, speed_mult: float, bug_mult: float
) -> void:
	var gains: Dictionary = {}
	post.output = gains
	if hours <= 0.0:
		return
	var config: Dictionary = _group_rules["research"]
	var report: AreaReport = offices.get_report(post)
	var job: String = offices.areas.get_job(post, report)
	var used_skills: Dictionary = skills
	productivity *= offices.get_condition_mult(post)
	if job != AreaEngine.JOB_GENERAL and offices.areas.fits(report.type, post.role_id):
		productivity *= 1.0 + report.speed_bonus
		used_skills = offices.areas.get_focused_skills(skills, report.type, staff.get_skill_max())
	var is_learning: bool = true
	# A colleague may have finished the product earlier in this hour.
	var is_busy: bool = project != null and get_active_project(target) == project
	if job == AreaEngine.JOB_RESEARCH or (job == AreaEngine.JOB_GENERAL and is_researcher(post.role_id)):
		var level: int = floori(float(used_skills.get(staff.get_role(str(config["researcher_role_id"]))["primary_skill"], 0.0)))
		var findings: float = people * hours * level * float(config["points_per_hour_per_skill"]) * productivity
		target.research_points += findings
		gains[projects.points.get_research_id()] = findings
	elif job == AreaEngine.JOB_PROMOTE:
		gains[projects.points.get_marketing_id()] = _promote(
			target, project if is_busy else null, report, used_skills, people * hours * productivity
		)
	elif job == AreaEngine.JOB_TEST:
		is_learning = is_busy
		if is_busy:
			var fix_mult: float = float(offices.areas.get_rules("testing")["bug_fix_mult"])
			projects.test(project, used_skills, people * hours, productivity * speed_mult * fix_mult, gains)
			EventBus.project_progress_updated.emit(target.company_id, project.project_id, project.progress_pct, project.bugs)
	elif job != AreaEngine.JOB_OPERATE:
		is_learning = is_busy
		if is_busy:
			target.research_points += people * hours * float(config["points_per_project_hour"]) * productivity
			_work_on_project(target, project, used_skills, people * hours, productivity * speed_mult, bug_mult, gains)
	if is_learning:
		staff.grow_skills(post.role_id, skills, hours * float(people) / _count_learners(target, post))


## A department learns as one person, however many areas its people work in.
func _count_learners(target: CompanyData, post: StaffPost) -> float:
	return 1.0 if post.employee != null else float(target.get_department(post.role_id).headcount)


## Marketing people talk about the next product, or about the company while there is none. Returns
## how much hype or reach that was.
func _promote(target: CompanyData, project: ProjectData, report: AreaReport, skills: Dictionary, hours: float) -> float:
	var rules: Dictionary = offices.areas.get_rules("marketing")
	var level: float = 0.0
	for skill_id: String in report.type["skills"]:
		level = maxf(level, float(skills.get(skill_id, 0.0)) / 100.0)
	if project != null and not project.is_launched:
		var hype_before: float = project.hype
		projects.add_hype(project, hours * level * float(rules["hype_per_hour"]))
		return project.hype - hype_before
	var reach_before: float = target.market_reach
	target.market_reach = minf(target.market_reach + hours * level * float(rules["reach_per_hour"]), float(rules["reach_max"]))
	return target.market_reach - reach_before


func _work_on_project(
	target: CompanyData, project: ProjectData, skills: Dictionary, hours: float, speed: float, bug_mult: float,
	gains: Dictionary = {}
) -> void:
	if projects.is_understaffed(target, project):
		speed *= projects.get_understaffed_mult()
	var stage_before: ProjectData.Stage = project.stage
	var phase_before: int = projects.points.get_phase_index(project)
	var stage: ProjectData.Stage = projects.work(project, skills, hours, speed, bug_mult, gains)
	EventBus.project_progress_updated.emit(target.company_id, project.project_id, project.progress_pct, project.bugs)
	if stage != stage_before:
		_call_founder(
			target, "Development finished", "%s can launch. Polishing continues until you decide." % project.project_name
		)
	elif projects.points.get_phase_index(project) != phase_before:
		_call_founder(
			target, "New stage: %s" % projects.points.get_phase_label(project),
			"%s moves on. The Projects page lets you decide how to work." % project.project_name
		)
	elif projects.is_update_finished(project):
		projects.finish_update(target, project)
		_call_founder(target, "Update released", project.project_name)


# --- Internals ---------------------------------------------------------------------------------


## Moves money of one company or of the holding and writes it into that entity's books.
func move_cash(entity_id: String, delta: float, reason: String) -> void:
	if not GameState.apply_cash_delta(entity_id, delta, reason):
		return
	var ledger: Dictionary = GameState.holding.month_ledger
	if entity_id != GameState.HOLDING_ENTITY_ID:
		ledger = GameState.holding.get_company(entity_id).month_ledger
	ledger[reason] = float(ledger.get(reason, 0.0)) + delta


## Salary for the part of the running month the employee was here. days_elapsed counts its full days.
func get_salary_due(employee: EmployeeData, days_elapsed: int) -> float:
	var days: int = mini(days_elapsed, _session.get_day_number() - employee.hired_day)
	return roundf(employee.monthly_salary * days / _days_per_month)


## Names the company in the notification when there are several.
func _notify(target: CompanyData, severity: String, title: String, text: String) -> void:
	if GameState.holding.companies.size() > 1:
		title = "%s: %s" % [target.company_name, title]
	_session.post_alert(severity, title, text)


## Something waits for a decision. Autopilot takes it without disturbing the founder.
func _call_founder(target: CompanyData, title: String, text: String) -> void:
	if not target.autopilot_enabled:
		_notify(target, GameSession.SEVERITY_SUCCESS, title, text)
		_session.interrupt_routine()


## Replaces everybody who is looking for a job, executives included.
func refresh_applicants() -> void:
	_refresh_candidates()
	group.executives.refresh_candidates(_session.effects)


func _refresh_candidates() -> void:
	var best_reputation: float = 0.0
	for target: CompanyData in GameState.holding.companies:
		best_reputation = maxf(best_reputation, target.reputation)
	staff.refresh_candidates(best_reputation + group.get_prestige(), GameState.holding.companies.size())


## The founder or the CEO, whoever leads better.
func _get_boss_leadership(target: CompanyData) -> int:
	var best: int = _session.founder.get_skill("leadership")
	var ceo: EmployeeData = group.get_ceo(target)
	return maxi(best, ceo.get_skill("leadership")) if ceo != null else best


func _get_best_leadership(target: CompanyData) -> int:
	var best: int = _get_boss_leadership(target)
	for employee: EmployeeData in target.employees:
		best = maxi(best, employee.get_skill("leadership"))
	return best


func _get_office_average(rate_floor: Callable, target: CompanyData) -> float:
	var floors: Array[FloorOffice] = offices.get_company_offices(target)
	var total: float = 0.0
	for office: FloorOffice in floors:
		total += float(rate_floor.call(office))
	return total / floors.size() if not floors.is_empty() else 0.0


## Bankruptcy closes one company. The founder, the holding and the other companies stay untouched.
func _liquidate(closed: CompanyData) -> void:
	close_company(closed)
	_session.post_alert(GameSession.SEVERITY_DANGER, "Bankruptcy", "%s was liquidated. You can found another company." % closed.company_name)
	_session.interrupt_routine()


## Takes a company out of the group: its offices are given up and its CEO leaves.
func close_company(closed: CompanyData) -> void:
	var left_floors: Array[FloorAssignment] = closed.assigned_floors.duplicate()
	for assignment: FloorAssignment in left_floors:
		real_estate.vacate_floor(GameState.holding, assignment.building_id, assignment.floor_index)
	for building: BuildingData in GameState.real_estate.buildings.values():
		for slot: FloorSlot in building.floors:
			if slot.owner_id == closed.company_id:
				real_estate.sell_floor(building.building_id, slot.floor_index)
	for assignment: FloorAssignment in left_floors:
		EventBus.real_estate_changed.emit(assignment.building_id, assignment.floor_index, OWNERSHIP_VACANT)
	group.dismiss_ceo(closed)
	GameState.holding.remove_company(closed.company_id)
