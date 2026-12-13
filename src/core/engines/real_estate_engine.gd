class_name RealEstateEngine
extends RefCounted
## Prices and tenancy of floors and whole buildings. Money is moved by the caller.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_rng"]

var _portfolio: RealEstatePortfolio
var _districts: Dictionary = {}
var _rules: Dictionary
var _property: Dictionary
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(
	portfolio: RealEstatePortfolio, districts: Array[Dictionary], rules: Dictionary, property: Dictionary, random_seed: int
) -> void:
	_portfolio = portfolio
	_rules = rules
	_property = property
	_rng.seed = random_seed
	for district: Dictionary in districts:
		_districts[district["district_id"]] = district


# --- Prices ------------------------------------------------------------------------------------


func get_monthly_rent(building_id: String) -> float:
	var building: BuildingData = _portfolio.get_building(building_id)
	return roundf(building.rent_per_floor_monthly * float(_get_district(building_id)["rent_multiplier"]))


func get_buy_price(building_id: String, effects: EffectSet) -> float:
	return _discount(_portfolio.get_building(building_id).buy_floor_price, effects)


## The package price, minus the share of floors the group already owns.
func get_building_price(building_id: String, effects: EffectSet) -> float:
	var building: BuildingData = _portfolio.get_building(building_id)
	var missing: int = 0
	for slot: FloorSlot in building.floors:
		missing += 0 if slot.ownership == FloorSlot.Ownership.OWNED else 1
	return _discount(building.buy_whole_building_price * missing / building.floors.size(), effects)


func get_resale_value(building_id: String) -> float:
	return roundf(_portfolio.get_building(building_id).buy_floor_price * float(_rules["resale_pct"]) / 100.0)


func get_sublease_income(building_id: String) -> float:
	return _portfolio.get_building(building_id).sublease_monthly_yield_per_floor


func get_power_upgrade_price(building_id: String) -> float:
	return roundf(
		_portfolio.get_building(building_id).buy_whole_building_price * float(_property["power_upgrade_cost_pct"]) / 100.0
	)


func can_upgrade_power(building_id: String) -> bool:
	var building: BuildingData = _portfolio.get_building(building_id)
	return building.is_wholly_owned() and building.power_upgrade_level < int(_property["power_upgrade_levels"])


## Kilowatts each floor may draw, including upgrades of the whole building.
func get_power_capacity(building_id: String) -> float:
	var building: BuildingData = _portfolio.get_building(building_id)
	return building.power_capacity_kw_per_floor * (
		1.0 + building.power_upgrade_level * float(_property["power_upgrade_pct"]) / 100.0
	)


func get_power_price_mult(building_id: String) -> float:
	return float(_get_district(building_id).get("power_cost_multiplier", 1.0))


func get_district_name(building_id: String) -> String:
	return str(_get_district(building_id)["name"])


func get_tenant_name(tenant_id: String) -> String:
	for tenant: Dictionary in _property["tenants"]:
		if tenant["tenant_id"] == tenant_id:
			return str(tenant["name"])
	return ""


## Rent due every month for everything one company, or the holding, leases.
func get_total_rent(occupant_id: String) -> float:
	var total: float = 0.0
	for building: BuildingData in _portfolio.buildings.values():
		for slot: FloorSlot in building.floors:
			if slot.ownership == FloorSlot.Ownership.RENTED and slot.occupant_company_id == occupant_id:
				total += get_monthly_rent(building.building_id)
	return total


## What subtenants pay one owner every month.
func get_total_sublease_income(owner_id: String) -> float:
	var total: float = 0.0
	for building: BuildingData in _portfolio.buildings.values():
		for slot: FloorSlot in building.floors:
			if slot.is_subleased() and slot.owner_id == owner_id:
				total += get_sublease_income(building.building_id)
	return total


# --- Contracts ---------------------------------------------------------------------------------


func rent_floor(company: CompanyData, building_id: String, floor_index: int) -> bool:
	var slot: FloorSlot = _portfolio.get_floor(building_id, floor_index)
	if slot == null or slot.ownership != FloorSlot.Ownership.VACANT:
		return false
	slot.ownership = FloorSlot.Ownership.RENTED
	_occupy(company, building_id, slot)
	return true


## Buys a vacant floor, or converts the company's own lease into property.
func buy_floor(company: CompanyData, building_id: String, floor_index: int) -> bool:
	var slot: FloorSlot = _portfolio.get_floor(building_id, floor_index)
	if slot == null or slot.ownership == FloorSlot.Ownership.OWNED:
		return false
	if slot.ownership == FloorSlot.Ownership.RENTED and slot.occupant_company_id != company.company_id:
		return false
	slot.ownership = FloorSlot.Ownership.OWNED
	slot.owner_id = company.company_id
	_occupy(company, building_id, slot)
	return true


## Buys every floor the group does not own yet. Whoever works on a leased floor stays there.
func buy_building(owner_id: String, building_id: String) -> bool:
	var building: BuildingData = _portfolio.get_building(building_id)
	if building == null or building.is_wholly_owned():
		return false
	for slot: FloorSlot in building.floors:
		if slot.ownership != FloorSlot.Ownership.OWNED:
			slot.ownership = FloorSlot.Ownership.OWNED
			slot.owner_id = owner_id
	return true


func upgrade_power(building_id: String) -> bool:
	if not can_upgrade_power(building_id):
		return false
	_portfolio.get_building(building_id).power_upgrade_level += 1
	return true


## Hands an idle floor of the group to one of its companies.
func assign_floor(company: CompanyData, building_id: String, floor_index: int) -> bool:
	if not _is_idle_property(building_id, floor_index):
		return false
	_occupy(company, building_id, _portfolio.get_floor(building_id, floor_index))
	return true


## Opens the headquarters on a vacant floor, which is then leased, or on an idle floor of the group.
func open_hq(holding: HoldingData, holding_id: String, building_id: String, floor_index: int) -> bool:
	var building: BuildingData = _portfolio.get_building(building_id)
	var slot: FloorSlot = _portfolio.get_floor(building_id, floor_index)
	if slot == null or not building.allows_holding_hq or holding.has_hq():
		return false
	if slot.ownership == FloorSlot.Ownership.VACANT:
		slot.ownership = FloorSlot.Ownership.RENTED
	elif not _is_idle_property(building_id, floor_index):
		return false
	slot.occupant_company_id = holding_id
	holding.hq_building_id = building_id
	holding.hq_floor_index = floor_index
	return true


func sublease_floor(building_id: String, floor_index: int) -> bool:
	if not _is_idle_property(building_id, floor_index):
		return false
	var tenants: Array = _property["tenants"]
	_portfolio.get_floor(building_id, floor_index).sublease_tenant_id = str(
		tenants[_rng.randi_range(0, tenants.size() - 1)]["tenant_id"]
	)
	return true


func end_sublease(building_id: String, floor_index: int) -> bool:
	var slot: FloorSlot = _portfolio.get_floor(building_id, floor_index)
	if slot == null or not slot.is_subleased():
		return false
	slot.sublease_tenant_id = FloorSlot.NO_OCCUPANT
	return true


## Moves the occupant out. Leases end, property stays with its owner. Furniture does not survive.
func vacate_floor(holding: HoldingData, building_id: String, floor_index: int) -> void:
	var slot: FloorSlot = _portfolio.get_floor(building_id, floor_index)
	var company: CompanyData = holding.get_company(slot.occupant_company_id)
	if company != null:
		for index: int in range(company.assigned_floors.size() - 1, -1, -1):
			var assignment: FloorAssignment = company.assigned_floors[index]
			if assignment.building_id == building_id and assignment.floor_index == floor_index:
				company.assigned_floors.remove_at(index)
	elif holding.hq_building_id == building_id and holding.hq_floor_index == floor_index:
		holding.hq_building_id = ""
		holding.hq_floor_index = HoldingData.NO_FLOOR
	slot.occupant_company_id = FloorSlot.NO_OCCUPANT
	slot.grid_items.clear()
	if slot.ownership == FloorSlot.Ownership.RENTED:
		slot.ownership = FloorSlot.Ownership.VACANT


## Gives up the property of a floor. Anybody of the group still working there gets a lease.
func sell_floor(building_id: String, floor_index: int) -> void:
	var building: BuildingData = _portfolio.get_building(building_id)
	var slot: FloorSlot = building.get_floor(floor_index)
	slot.owner_id = FloorSlot.NO_OCCUPANT
	slot.sublease_tenant_id = FloorSlot.NO_OCCUPANT
	var is_occupied: bool = slot.occupant_company_id != FloorSlot.NO_OCCUPANT
	slot.ownership = FloorSlot.Ownership.RENTED if is_occupied else FloorSlot.Ownership.VACANT
	building.naming_rights_label = ""


func _occupy(company: CompanyData, building_id: String, slot: FloorSlot) -> void:
	slot.occupant_company_id = company.company_id
	if not company.has_floor(building_id, slot.floor_index):
		company.assigned_floors.append(FloorAssignment.create(building_id, slot.floor_index))


func _is_idle_property(building_id: String, floor_index: int) -> bool:
	var slot: FloorSlot = _portfolio.get_floor(building_id, floor_index)
	return slot != null and slot.ownership == FloorSlot.Ownership.OWNED and slot.is_idle()


func _get_district(building_id: String) -> Dictionary:
	return _districts[_portfolio.get_building(building_id).district_id]


func _discount(price: float, effects: EffectSet) -> float:
	return roundf(price * (1.0 - effects.get_bonus("building_purchase_discount_pct") / 100.0))
