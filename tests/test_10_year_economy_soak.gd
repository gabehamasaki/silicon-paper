extends HeadlessTestCase
## Ten years of a large group at full speed. Numbers stay sane, everybody keeps a valid desk and a
## game saved along the way ends like one that was never interrupted.

const SLOT: String = "slot_2"
const YEARS: int = 10
const DAYS_PER_YEAR: int = 360
const MINUTES_PER_DAY: int = 1440
const MONTH_DAYS: int = 30
## Later than half, so the second run does not double the time of the gate.
const SAVE_YEAR: int = 8
## Far above anything the rules can produce, and far below where floats lose whole dollars.
const CASH_LIMIT: float = 1.0e14
const MAX_SECONDS_PER_YEAR: float = 30.0
const ROUNDING: float = 1.0e-6


func test_ten_years_of_big_tech() -> bool:
	SimulationClock.stop()
	var content: Dictionary = SaveManager.read_slot("prepared_big_tech")
	check(not content.is_empty(), "The playtest save opens: %s" % SaveManager.last_error)
	SaveManager.apply(content)
	var place: Dictionary = content["place"]
	var start_year: int = GameState.world_clock.year
	var start_products: int = _count_products()
	var slowest: float = 0.0
	for year: int in YEARS:
		if year == SAVE_YEAR:
			check(SaveManager.save_game(SLOT, place), "Saving late in the game: %s" % SaveManager.last_error)
		var started: int = Time.get_ticks_msec()
		@warning_ignore("integer_division")
		for _month: int in DAYS_PER_YEAR / MONTH_DAYS:
			SimulationClock.advance_minutes(MONTH_DAYS * MINUTES_PER_DAY)
			_check_world()
		slowest = maxf(slowest, (Time.get_ticks_msec() - started) / 1000.0)
		# A year of problems is enough to read.
		if not failures.is_empty():
			return true
	check_equal(GameState.world_clock.year, start_year + YEARS, "Ten years passed")
	check(_count_products() > start_products, "The companies on autopilot kept launching")
	check(slowest < MAX_SECONDS_PER_YEAR, "The slowest year took %.1f seconds" % slowest)
	check(GameState.holding.companies.any(func(company: CompanyData) -> bool: return company.is_departmental), "Departments lasted")
	var expected: Dictionary = GameSession.current.capture_state()
	SaveManager.apply(SaveManager.read_slot(SLOT))
	for _month: int in (YEARS - SAVE_YEAR) * 12:
		SimulationClock.advance_minutes(MONTH_DAYS * MINUTES_PER_DAY)
	check_equal(_find_difference(expected, GameSession.current.capture_state(), ""), "", "The loaded game ends the same way")
	SaveManager.delete_slot(SLOT)
	return true


func test_ten_years_of_a_founder_alone() -> bool:
	SimulationClock.stop()
	GameSession.start_new("Lazy Founder", "garage_hacker", {}, 11)
	for _month: int in YEARS * 12:
		SimulationClock.advance_minutes(MONTH_DAYS * MINUTES_PER_DAY)
		_check_world()
		if not failures.is_empty():
			return true
	check(GameState.holding.companies.is_empty(), "Nothing happens to somebody who does nothing")
	return true


func _check_world() -> void:
	var date: String = "%d-%02d" % [GameState.world_clock.year, GameState.world_clock.month]
	var operations: CompanyOperations = GameSession.current.operations
	_check_money(GameState.founder.personal_cash, "%s founder" % date)
	_check_money(GameState.holding.cash, "%s holding" % date)
	for company: CompanyData in GameState.holding.companies:
		var label: String = "%s %s" % [date, company.company_name]
		_check_money(company.cash, label)
		check(company.reputation >= 0.0 and company.reputation <= 100.0, "%s reputation is %s" % [label, company.reputation])
		check(company.get_headcount() <= operations.get_workstation_count(company), "%s seats everybody" % label)
		for department: DepartmentData in company.departments:
			check(department.headcount > 0 and is_finite(department.morale), "%s has real departments" % label)
			check(department.monthly_payroll >= 0.0 and department.recent_joins.size() <= MONTH_DAYS + 1, "%s pays them" % label)
	_check_numbers(GameSession.current.capture_state(), date)


func _check_money(amount: float, label: String) -> void:
	check(is_finite(amount) and absf(amount) < CASH_LIMIT, "%s has %s" % [label, amount])


## Walks the whole saved state and looks for numbers that are none.
func _check_numbers(value: Variant, path: String) -> void:
	if value is float and not is_finite(value):
		check(false, "%s is %s" % [path, value])
	elif value is Dictionary:
		for key: Variant in value:
			_check_numbers(value[key], "%s/%s" % [path, key])
	elif value is Array:
		for item: Variant in value:
			_check_numbers(item, path)


func _count_products() -> int:
	var total: int = 0
	for company: CompanyData in GameState.holding.companies:
		total += company.launched_products.size()
	return total


## Returns the first place where two states differ, or an empty string. The engine rounds the last of
## 17 digits when it reads a save, so numbers only have to agree far beyond what anybody can see.
func _find_difference(expected: Variant, actual: Variant, path: String) -> String:
	if typeof(expected) != typeof(actual):
		return path
	if expected is float:
		return "" if absf(expected - actual) <= ROUNDING * maxf(1.0, absf(expected)) else "%s: %s and %s" % [path, expected, actual]
	if expected is Dictionary or expected is Array:
		if expected.size() != actual.size():
			return "%s has another size" % path
		for key: Variant in (expected if expected is Dictionary else range(expected.size())):
			if expected is Dictionary and not actual.has(key):
				return "%s/%s is missing" % [path, key]
			var difference: String = _find_difference(expected[key], actual[key], "%s/%s" % [path, key])
			if not difference.is_empty():
				return difference
		return ""
	return "" if expected == actual else "%s: %s and %s" % [path, expected, actual]
