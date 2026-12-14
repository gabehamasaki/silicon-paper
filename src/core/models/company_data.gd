class_name CompanyData
extends RefCounted
## One independent subsidiary. Nothing here is shared with sibling companies.

const UNKNOWN: float = -1.0

var company_id: String = ""
var company_name: String = ""
var logo_id: String = ""
var vertical_id: String = ""
var cash: float = 0.0
var debt: float = 0.0
var reputation: float = 0.0
var research_points: float = 0.0
var is_public: bool = false
var ticker: String = ""
## Maps a shareholder id to its ownership percentage.
var cap_table: Dictionary = {}
## Funding rounds, covenants and everything the stock market needs to know.
var equity: EquityData = EquityData.new()

var autopilot_enabled: bool = false
var autopilot_policy: String = ""
var assigned_ceo_id: String = ""

var assigned_floors: Array[FloorAssignment] = []
## People known by name: the whole team of a small company, the heads of a departmental one.
var employees: Array[EmployeeData] = []
## True once the company is too large to know everybody by name. See DepartmentEngine.
var is_departmental: bool = false
var departments: Array[DepartmentData] = []
var department_headcounts: Dictionary = {}
var active_projects: Array[ProjectData] = []
var launched_products: Array[ProjectData] = []
var unlocked_company_techs: Array[String] = []
## Maps a tech id to { "mode": license mode, "month": month index of the unlock }.
var tech_licenses: Dictionary = {}

## Platforms whose development kit is already paid for.
var owned_platform_ids: Array[String] = []
## Awards won but not necessarily placed in an office yet. Furniture item ids.
var trophies: Array[String] = []
## Maps a cash reason to its sum for the running and the previous month.
var month_ledger: Dictionary = {}
var last_month_ledger: Dictionary = {}
## Measured once a day, because products are billed every hour. UNKNOWN until somebody asks.
var day_team_cost: float = UNKNOWN
var day_server_capacity: float = UNKNOWN
## Consecutive days that ended with a negative balance.
var days_in_debt: int = 0
## Day number of the last visit of the founder to an office of this company.
var last_floor_walk_day: int = 0
## Extra demand in percent from the work of the marketing areas. Fades without them.
var market_reach: float = 0.0


static func create(id: String, display_name: String, vertical: String, starting_cash: float) -> CompanyData:
	var company: CompanyData = CompanyData.new()
	company.company_id = id
	company.company_name = display_name
	company.vertical_id = vertical
	company.cash = starting_cash
	return company


func get_employee(employee_id: String) -> EmployeeData:
	for employee: EmployeeData in employees:
		if employee.employee_id == employee_id:
			return employee
	return null


## Everybody on the payroll except the CEO.
func get_headcount() -> int:
	var total: int = employees.size()
	for department: DepartmentData in departments:
		total += department.headcount
	return total


func get_department(role_id: String) -> DepartmentData:
	for department: DepartmentData in departments:
		if department.role_id == role_id:
			return department
	return null


func get_project(project_id: String) -> ProjectData:
	for project: ProjectData in active_projects + launched_products:
		if project.project_id == project_id:
			return project
	return null


func has_floor(building_id: String, floor_index: int) -> bool:
	for assignment: FloorAssignment in assigned_floors:
		if assignment.building_id == building_id and assignment.floor_index == floor_index:
			return true
	return false
