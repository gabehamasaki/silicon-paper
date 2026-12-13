class_name HoldingData
extends RefCounted
## Root of the corporate model. It exists from day one with an empty group name; chartering the
## group later only fills in these fields, so a solo company and a 12-company group share one shape.

const NO_FLOOR: int = -1

var group_name: String = ""
var ticker: String = ""
var is_public: bool = false
## Maps a shareholder id to its ownership percentage. Empty while the founder owns everything.
var cap_table: Dictionary = {}
var equity: EquityData = EquityData.new()
var hq_building_id: String = ""
var hq_floor_index: int = NO_FLOOR
var cash: float = 0.0
var research_points: float = 0.0
## Dollars the holding spends on research every month.
var rnd_budget: float = 0.0
var unlocked_hq_techs: Array[String] = []
## Maps a director role id to an employee id.
var c_suite_directors: Dictionary = {}
## Everybody hired by the group itself: directors and the CEOs of subsidiaries.
var executives: Array[EmployeeData] = []
var companies: Array[CompanyData] = []
var month_ledger: Dictionary = {}
var last_month_ledger: Dictionary = {}


func is_chartered() -> bool:
	return not group_name.is_empty()


func has_hq() -> bool:
	return not hq_building_id.is_empty()


## Returns null when nobody with this id works for the group.
func get_executive(employee_id: String) -> EmployeeData:
	for executive: EmployeeData in executives:
		if executive.employee_id == employee_id:
			return executive
	return null


## Returns null while the role is vacant.
func get_director(role_id: String) -> EmployeeData:
	return get_executive(str(c_suite_directors.get(role_id, "")))


func add_company(company: CompanyData) -> bool:
	if company.company_id.is_empty() or get_company(company.company_id) != null:
		return false
	companies.append(company)
	return true


## Detaches a company (sale, liquidation) without touching the rest of the group.
func remove_company(company_id: String) -> CompanyData:
	var company: CompanyData = get_company(company_id)
	companies.erase(company)
	return company


## Returns null when the group does not own the company.
func get_company(company_id: String) -> CompanyData:
	for company: CompanyData in companies:
		if company.company_id == company_id:
			return company
	return null
