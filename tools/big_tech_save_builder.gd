class_name BigTechSaveBuilder
extends RefCounted
## Grows the group of the first playtest save into a large company with departments, through the
## normal game rules. Run tools/create_big_tech_save.gd after the save format changed.

const SOURCE_SLOT: String = "prepared_group"
const PATH: String = "res://prepared_saves/big_tech_group.save"
const SKYSCRAPER: String = "bldg_apex_monolith"
const DESK: String = "desk_basic"
const FOUNDER_CASH: float = 5000000.0
const COMPANY_CASH: float = 12000000.0
const HOLDING_CASH: float = 30000000.0
## The departments of the games studio after the agency is done.
const AGENCY_ORDERS: Dictionary = {"software_engineer": 5, "product_designer": 5}
const MINUTES_PER_DAY: int = 1440
const START_HOUR: int = 10

var problems: Array[String] = []

var _operations: CompanyOperations
var _limit: int = 0


func build() -> bool:
	SimulationClock.stop()
	SaveManager.apply(SaveManager.read_slot(SOURCE_SLOT))
	_operations = GameSession.current.operations
	_limit = _operations.departments.get_floor_limit()
	GameState.holding.cash = maxf(GameState.holding.cash, HOLDING_CASH)
	var designer: PreparedOfficeDesigner = PreparedOfficeDesigner.new(_operations)
	var games: CompanyData = _move_into_skyscraper("games", 0, designer)
	var saas: CompanyData = _move_into_skyscraper("saas", 1)
	_hire_by_name(games, _limit + 1)
	if not games.is_departmental:
		_expect(_operations.reorganize(games), "departments for games")
	for role_id: String in AGENCY_ORDERS:
		_expect(_operations.hire_batch(role_id, int(AGENCY_ORDERS[role_id]), games), "agency sends %s" % role_id)
	# One more person here and the crew no longer fits by name, or the player reorganizes first.
	_hire_by_name(saas, _limit + 1)
	# The whole design department sits together.
	games.get_department("product_designer").area_type_id = "creative"
	_expect(not saas.is_departmental and _operations.can_reorganize(saas), "saas is about to reorganize")
	# An empty floor for the player to furnish.
	_expect(_operations.rent_floor(SKYSCRAPER, 2, games), "spare floor")
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	while GameState.world_clock.hour != START_HOUR:
		SimulationClock.advance_minutes(60)
	for company: CompanyData in GameState.holding.companies:
		company.cash = maxf(company.cash, COMPANY_CASH if company in [games, saas] else company.cash)
	GameState.founder.personal_cash = FOUNDER_CASH
	DebugCommands.new().restore_vitals()
	_operations.manage_company(games.company_id)
	problems.append_array(designer.problems)
	return problems.is_empty()


## Without a designer the floor is nothing but desks, and the CEO has to think of breaks.
func _move_into_skyscraper(vertical_id: String, floor_index: int, designer: PreparedOfficeDesigner = null) -> CompanyData:
	for company: CompanyData in GameState.holding.companies:
		if company.vertical_id == vertical_id:
			company.cash = maxf(company.cash, COMPANY_CASH)
			_expect(_operations.rent_floor(SKYSCRAPER, floor_index, company), "floor for %s" % vertical_id)
			if designer != null:
				designer.furnish(SKYSCRAPER, floor_index, PreparedOfficeDesigner.SKYSCRAPER_OFFICE)
			else:
				_operations.fill_floor(SKYSCRAPER, floor_index, DESK)
			var slot: FloorSlot = GameState.real_estate.get_floor(SKYSCRAPER, floor_index)
			_expect(_operations.layout.count_workstations(slot) > _limit, "desks for %s" % vertical_id)
			return company
	return null


func _hire_by_name(company: CompanyData, target_headcount: int) -> void:
	for _round: int in target_headcount * 2:
		if company.get_headcount() >= target_headcount or company.is_departmental:
			return
		for candidate: EmployeeData in _operations.staff.candidates.duplicate():
			if company.get_headcount() < target_headcount and candidate.role_id != "researcher":
				_operations.hire(candidate.employee_id, company)
		_operations.refresh_applicants()
	_expect(false, "enough applicants for %s" % company.company_name)


func _expect(is_ok: bool, step: String) -> void:
	if not is_ok:
		problems.append(step)
