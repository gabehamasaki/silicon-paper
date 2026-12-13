class_name ExecutiveEngine
extends RefCounted
## Market for directors of the group and CEOs of its companies. Their craft is the leadership skill.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["candidates", "_rng"]

const ROLE_CEO: String = "subsidiary_ceo"
const ROLE_CFO: String = "group_cfo"
const ROLE_HR: String = "vp_hr"
const ROLE_INFRASTRUCTURE: String = "vp_infra"
const ROLE_LEGAL: String = "chief_legal"
const SKILL: String = "leadership"

var candidates: Array[EmployeeData] = []

var _catalog: Dictionary
var _staff: StaffEngine
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(catalog: Dictionary, staff: StaffEngine, random_seed: int) -> void:
	_catalog = catalog
	_staff = staff
	_rng.seed = random_seed


func get_roles() -> Array:
	return _catalog["roles"]


func get_role(role_id: String) -> Dictionary:
	return _find(get_roles(), "role_id", role_id)


func get_tier(tier_id: String) -> Dictionary:
	return _find(_catalog["tiers"], "tier_id", tier_id)


func get_director_effect(role_id: String, effect_id: String) -> float:
	return float(_catalog["director_effects"][role_id][effect_id])


func get_refresh_interval_days() -> int:
	return int(_catalog["rules"]["refresh_every_days"])


## Replaces the candidates. The first one is always a CEO, because every company needs one.
func refresh_candidates(effects: EffectSet) -> void:
	candidates.clear()
	var open_tiers: Array[Dictionary] = []
	for tier: Dictionary in _catalog["tiers"]:
		if not tier.has("requires_effect") or effects.has_feature(str(tier["requires_effect"])):
			open_tiers.append(tier)
	for index: int in range(int(_catalog["rules"]["candidates"])):
		var role: Dictionary = get_role(ROLE_CEO) if index == 0 else _pick_weighted(get_roles())
		candidates.append(_create_candidate(role, _pick_weighted(open_tiers)))


func get_candidate(employee_id: String) -> EmployeeData:
	for candidate: EmployeeData in candidates:
		if candidate.employee_id == employee_id:
			return candidate
	return null


func get_signing_fee(candidate: EmployeeData) -> float:
	return roundf(candidate.monthly_salary * float(_catalog["rules"]["signing_fee_salary_pct"]) / 100.0)


func _create_candidate(role: Dictionary, tier: Dictionary) -> EmployeeData:
	var person: EmployeeData = _staff.create_person()
	person.role_id = role["role_id"]
	person.tier_id = tier["tier_id"]
	person.department_id = "executive"
	var level: int = _rng.randi_range(int(tier["skill_range"][0]), int(tier["skill_range"][1]))
	person.skills[SKILL] = float(level)
	var salary: float = float(role["salary_per_skill"]) * pow(level, float(_catalog["rules"]["salary_exponent"]))
	person.monthly_salary = snappedf(salary, 100.0)
	return person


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
