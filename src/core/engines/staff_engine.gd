class_name StaffEngine
extends RefCounted
## Job market, morale and productivity of employees.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["candidates", "_next_employee_number", "_rng"]

var candidates: Array[EmployeeData] = []

var _rules: Dictionary
var _tiers: Array = []
var _roles: Array = []
var _first_names: Array = []
var _last_names: Array = []
var _appearance_slots: Dictionary
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_employee_number: int = 1


func _init(catalog: Dictionary, appearance_slots: Dictionary, random_seed: int) -> void:
	_rules = catalog["rules"]
	_tiers = catalog["tiers"]
	_roles = catalog["roles"]
	_first_names = catalog["first_names"]
	_last_names = catalog["last_names"]
	_appearance_slots = appearance_slots
	_rng.seed = random_seed


## Replaces the candidates. Better people only answer to companies with a reputation.
func refresh_candidates(company_reputation: float, company_count: int = 1) -> void:
	candidates.clear()
	var open_tiers: Array[Dictionary] = _get_open_tiers(company_reputation)
	var count: int = int(_rules["candidates_per_week"])
	count += maxi(company_count - 1, 0) * int(_rules["candidates_per_extra_company"])
	for _index: int in range(count):
		candidates.append(_create_candidate(_pick_weighted(_roles), _pick_weighted(open_tiers)))


func get_refresh_interval_days() -> int:
	return int(_rules["refresh_every_days"])


func get_role(role_id: String) -> Dictionary:
	return _find(_roles, "role_id", role_id)


func get_tier(tier_id: String) -> Dictionary:
	return _find(_tiers, "tier_id", tier_id)


func get_candidate(employee_id: String) -> EmployeeData:
	for candidate: EmployeeData in candidates:
		if candidate.employee_id == employee_id:
			return candidate
	return null


func get_hiring_fee(candidate: EmployeeData) -> float:
	return roundf(get_fee_for_salary(candidate.monthly_salary))


func get_fee_for_salary(monthly_salary: float) -> float:
	return monthly_salary * float(_rules["hiring_fee_salary_pct"]) / 100.0


func get_starting_morale() -> float:
	return float(_rules["starting_morale"])


func get_roles() -> Array:
	return _roles


## What somebody of this role is like on average for a company with this reputation, without luck.
## Keys: skills and monthly_salary.
func get_average_candidate(role_id: String, company_reputation: float) -> Dictionary:
	var role: Dictionary = get_role(role_id)
	var total_weight: float = 0.0
	var level: float = 0.0
	for tier: Dictionary in _get_open_tiers(company_reputation):
		total_weight += float(tier["weight"])
		level += float(tier["weight"]) * (float(tier["skill_range"][0]) + float(tier["skill_range"][1])) * 0.5
	level = roundf(level / total_weight)
	var skills: Dictionary = {role["primary_skill"]: level}
	var ratio: Array = _rules["secondary_skill_ratio"]
	for skill_id: String in role["secondary_skills"]:
		skills[skill_id] = roundf(level * (float(ratio[0]) + float(ratio[1])) * 0.5)
	return {"skills": skills, "monthly_salary": _get_salary(level)}


func hire(company: CompanyData, candidate: EmployeeData, day_number: int) -> void:
	candidates.erase(candidate)
	candidate.hired_day = day_number
	candidate.morale = get_starting_morale()
	company.employees.append(candidate)
	count_departments(company)


func dismiss(company: CompanyData, employee: EmployeeData) -> void:
	company.employees.erase(employee)
	count_departments(company)


func get_total_salaries(company: CompanyData) -> float:
	var total: float = 0.0
	for employee: EmployeeData in company.employees:
		total += employee.monthly_salary
	for department: DepartmentData in company.departments:
		total += department.monthly_payroll
	return total


## Work done per hour relative to a content colleague in a plain office.
func get_productivity(morale: float, office_bonus: float) -> float:
	var morale_mult: float = lerpf(
		float(_rules["productivity_at_zero_morale"]), float(_rules["productivity_at_full_morale"]),
		morale / 100.0
	)
	return morale_mult * (1.0 + office_bonus)


## Hours of learning for one person, or for every member of a department.
func grow_skills(role_id: String, skills: Dictionary, hours: float) -> void:
	var skill_id: String = get_role(role_id)["primary_skill"]
	var level: float = float(skills[skill_id]) + hours * float(_rules["skill_gain_per_work_hour"])
	skills[skill_id] = minf(level, float(_rules["skill_max"]))


func get_skill_max() -> float:
	return float(_rules["skill_max"])


func get_morale_target(comfort: float, founder_leadership: int, is_unpaid: bool) -> float:
	var target: float = float(_rules["morale_base"]) + comfort
	target += founder_leadership * float(_rules["morale_per_founder_leadership"])
	if is_unpaid:
		target -= float(_rules["morale_unpaid_penalty"])
	return clampf(target, 0.0, 100.0)


func lift_morale(company: CompanyData, amount: float) -> void:
	for employee: EmployeeData in company.employees:
		employee.morale = minf(employee.morale + amount, 100.0)
	for department: DepartmentData in company.departments:
		department.morale = minf(department.morale + amount, 100.0)


func drift_morale(morale: float, morale_target: float) -> float:
	return lerpf(morale, morale_target, float(_rules["morale_drift_per_day"]))


func is_quitting(morale: float) -> bool:
	return morale < float(_rules["morale_quit_below"])


## Moves morale towards its target for one day and returns everyone who just quit. Every point of
## personal strain lowers the target by morale_per_strain.
func tick_day(company: CompanyData, morale_target: float, morale_per_strain: float = 0.0) -> Array[EmployeeData]:
	var quitters: Array[EmployeeData] = []
	for employee: EmployeeData in company.employees:
		var own_target: float = maxf(morale_target - employee.routine.strain * morale_per_strain, 0.0)
		employee.morale = drift_morale(employee.morale, own_target)
		if is_quitting(employee.morale):
			quitters.append(employee)
	for employee: EmployeeData in quitters:
		dismiss(company, employee)
	return quitters


## Somebody with a name and a face, but without a job or skills yet.
func create_person() -> EmployeeData:
	var person: EmployeeData = EmployeeData.new()
	person.employee_id = "employee_%d" % _next_employee_number
	_next_employee_number += 1
	person.employee_name = "%s %s" % [_pick(_first_names), _pick(_last_names)]
	for slot_id: String in _appearance_slots:
		# Everyone brings their own face, but props are handed out by animations.
		if slot_id != "prop":
			person.appearance[slot_id] = _pick(_appearance_slots[slot_id])["part_id"]
	return person


func _create_candidate(role: Dictionary, tier: Dictionary) -> EmployeeData:
	var employee: EmployeeData = create_person()
	_give_job(employee, role, tier, _rng)
	return employee


func _give_job(employee: EmployeeData, role: Dictionary, tier: Dictionary, generator: RandomNumberGenerator) -> void:
	employee.role_id = role["role_id"]
	employee.tier_id = tier["tier_id"]
	employee.department_id = role["department_id"]
	var level: int = generator.randi_range(int(tier["skill_range"][0]), int(tier["skill_range"][1]))
	employee.skills[role["primary_skill"]] = float(level)
	var ratio: Array = _rules["secondary_skill_ratio"]
	for skill_id: String in role["secondary_skills"]:
		employee.skills[skill_id] = roundf(level * generator.randf_range(float(ratio[0]), float(ratio[1])))
	employee.monthly_salary = _get_salary(level)


## Somebody from data/people.json as a candidate. Skills depend only on who they are, not on luck.
func create_known_person(person: Dictionary) -> EmployeeData:
	var employee: EmployeeData = EmployeeData.new()
	employee.employee_id = person["person_id"]
	employee.employee_name = person["name"]
	employee.appearance = (person["appearance"] as Dictionary).duplicate()
	var generator: RandomNumberGenerator = RandomNumberGenerator.new()
	generator.seed = hash(employee.employee_id)
	_give_job(employee, get_role(str(person["role_id"])), get_tier(str(person["tier_id"])), generator)
	return employee


## A face that depends only on the seed, so it needs no place in a save.
func create_appearance(appearance_seed: int) -> Dictionary:
	var generator: RandomNumberGenerator = RandomNumberGenerator.new()
	generator.seed = appearance_seed
	var appearance: Dictionary = {}
	for slot_id: String in _appearance_slots:
		if slot_id != "prop":
			var parts: Array = _appearance_slots[slot_id]
			appearance[slot_id] = parts[generator.randi_range(0, parts.size() - 1)]["part_id"]
	return appearance


func _get_salary(level: float) -> float:
	return snappedf(float(_rules["salary_base"]) + level * level * float(_rules["salary_per_skill_squared"]), 50.0)


func _get_open_tiers(company_reputation: float) -> Array[Dictionary]:
	var open_tiers: Array[Dictionary] = []
	for tier: Dictionary in _tiers:
		if company_reputation >= float(tier["min_reputation"]):
			open_tiers.append(tier)
	return open_tiers


func count_departments(company: CompanyData) -> void:
	company.department_headcounts.clear()
	for employee: EmployeeData in company.employees:
		var count: int = int(company.department_headcounts.get(employee.department_id, 0))
		company.department_headcounts[employee.department_id] = count + 1
	for department: DepartmentData in company.departments:
		var count: int = int(company.department_headcounts.get(department.department_id, 0))
		company.department_headcounts[department.department_id] = count + department.headcount


func _pick(options: Array) -> Variant:
	return options[_rng.randi_range(0, options.size() - 1)]


func _pick_weighted(options: Array) -> Dictionary:
	var total: int = 0
	for option: Dictionary in options:
		total += int(option["weight"])
	var roll: int = _rng.randi_range(1, total)
	for option: Dictionary in options:
		roll -= int(option["weight"])
		if roll <= 0:
			return option
	return options.back()


func _find(entries: Array, key: String, value: String) -> Dictionary:
	for entry: Dictionary in entries:
		if entry[key] == value:
			return entry
	return {}
