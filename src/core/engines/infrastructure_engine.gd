class_name InfrastructureEngine
extends RefCounted
## Own servers against rented ones. One unit of compute replaces a fixed amount of hosting per month.

## Set by CompanyOperations. Compute units of one floor assignment, server rooms included.
var get_floor_compute: Callable

var _rules: Dictionary
var _layout: OfficeLayout
var _real_estate: RealEstateEngine
var _projects: ProjectEngine
var _portfolio: RealEstatePortfolio


func _init(
	rules: Dictionary, layout: OfficeLayout, real_estate: RealEstateEngine, projects: ProjectEngine,
	portfolio: RealEstatePortfolio
) -> void:
	_rules = rules
	_layout = layout
	_real_estate = real_estate
	_projects = projects
	_portfolio = portfolio


## Compute units every rack of the company provides together.
func get_capacity(company: CompanyData, compute_mult: float) -> float:
	var total: float = 0.0
	for assignment: FloorAssignment in company.assigned_floors:
		total += float(get_floor_compute.call(assignment))
	return total * compute_mult


## Compute units all live products need right now.
func get_demand(company: CompanyData, hosting_mult: float) -> float:
	var cost: float = 0.0
	for project: ProjectData in company.launched_products:
		if project.stage != ProjectData.Stage.RETIRED:
			cost += _projects.get_hosting_cost(project)
	return cost * hosting_mult / float(_rules["price_per_compute_unit"])


## Load of the own servers in percent. Without servers any demand counts as full load.
func get_load_pct(company: CompanyData, hosting_mult: float, compute_mult: float) -> float:
	var demand: float = get_demand(company, hosting_mult)
	var capacity: float = get_capacity(company, compute_mult)
	if capacity <= 0.0:
		return 100.0 if demand > 0.0 else 0.0
	return demand / capacity * 100.0


## Monthly bill for everything the own servers cannot carry.
func get_hosting_bill(company: CompanyData, hosting_mult: float, compute_mult: float) -> float:
	return get_rent_for(get_demand(company, hosting_mult), get_capacity(company, compute_mult))


## The same for a demand and a capacity that are already known.
func get_rent_for(demand: float, capacity: float) -> float:
	return maxf(demand - capacity, 0.0) * float(_rules["price_per_compute_unit"])


## Monthly electricity of every rack of the company.
func get_power_bill(company: CompanyData) -> float:
	var total: float = 0.0
	for assignment: FloorAssignment in company.assigned_floors:
		var power: float = _layout.sum_floor(_get_slot(assignment), "power_kw")
		total += power * _real_estate.get_power_price_mult(assignment.building_id)
	return total * float(_rules["hours_per_month"]) * float(_rules["power_price_per_kwh"])


func needs_expansion(company: CompanyData, hosting_mult: float, compute_mult: float) -> bool:
	return get_load_pct(company, hosting_mult, compute_mult) > float(_rules["expand_above_load_pct"])


## Racks the VP of Infrastructure may buy, biggest first.
func get_rack_item_ids() -> Array:
	return _rules["rack_item_ids"]


func _get_slot(assignment: FloorAssignment) -> FloorSlot:
	return _portfolio.get_floor(assignment.building_id, assignment.floor_index)
