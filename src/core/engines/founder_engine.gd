class_name FounderEngine
extends RefCounted
## Vitals, burnout, skill experience and career milestones of the founder.

const MINUTES_PER_HOUR: float = 60.0

var _founder: FounderData
var _config: Dictionary
var _milestones: Array[Dictionary] = []
var _minutes_per_day: int = 0


func _init(
	founder: FounderData, founder_config: Dictionary, milestones: Array[Dictionary], minutes_per_day: int
) -> void:
	_founder = founder
	_config = founder_config
	_milestones = milestones
	_minutes_per_day = minutes_per_day


## Applies one simulated minute. Returns true when this minute triggered a burnout.
func tick_minute(activity_kind: String, effects: EffectSet, stress_mult: float = 1.0) -> bool:
	var rates: Dictionary = _config["vital_rates_per_hour"][activity_kind]
	var focus_rate: float = float(rates["focus"])
	if focus_rate < 0.0:
		focus_rate *= effects.get_multiplier("focus_drain_mult")
	var stress_rate: float = float(rates["stress"])
	if stress_rate > 0.0:
		stress_rate *= stress_mult
	if _founder.is_exhausted() and activity_kind != ActivityData.SLEEP:
		stress_rate += float(_config["exhaustion_stress_per_hour"])
	_founder.set_vitals(
		_founder.energy + float(rates["energy"]) / MINUTES_PER_HOUR,
		_founder.focus + focus_rate / MINUTES_PER_HOUR,
		_founder.stress + stress_rate / MINUTES_PER_HOUR
	)
	if _founder.is_burned_out():
		_founder.burnout_minutes_left -= 1
		if not _founder.is_burned_out():
			_founder.set_vitals(_founder.energy, _founder.focus, float(_config["burnout"]["stress_after"]))
		return false
	return _check_burnout()


## Adds instant changes, e.g. from a coffee. Returns true when it triggered a burnout.
func change_vitals(energy: float, focus: float, stress: float) -> bool:
	_founder.set_vitals(_founder.energy + energy, _founder.focus + focus, _founder.stress + stress)
	return false if _founder.is_burned_out() else _check_burnout()


func can_work() -> bool:
	return (
		not _founder.is_burned_out()
		and _founder.energy >= float(_config["min_energy_to_work"])
		and _founder.focus >= float(_config["min_focus_to_work"])
	)


func get_xp_to_next_level(skill_id: String) -> float:
	return float(_config["skill_xp_base"]) + float(_config["skill_xp_per_level"]) * _founder.get_skill(skill_id)


## Returns the number of levels gained. Every few levels also award a perk point.
func grant_xp(skill_id: String, amount: float) -> int:
	if amount <= 0.0 or _founder.is_skill_maxed(skill_id):
		return 0
	var xp: float = float(_founder.skill_xp.get(skill_id, 0.0)) + amount
	var levels: int = 0
	while not _founder.is_skill_maxed(skill_id) and xp >= get_xp_to_next_level(skill_id):
		xp -= get_xp_to_next_level(skill_id)
		_founder.set_skill(skill_id, _founder.get_skill(skill_id) + 1)
		levels += 1
		_founder.skill_levels_gained += 1
		if _founder.skill_levels_gained % int(_config["skill_levels_per_perk_point"]) == 0:
			_founder.perk_points += 1
	_founder.skill_xp[skill_id] = 0.0 if _founder.is_skill_maxed(skill_id) else xp
	return levels


func change_reputation(amount: float) -> void:
	_founder.reputation = clampf(_founder.reputation + amount, 0.0, float(_config["reputation_max"]))


## Completes every milestone whose threshold is met and returns the newly completed entries.
func collect_milestones() -> Array[Dictionary]:
	var completed: Array[Dictionary] = []
	for milestone: Dictionary in _milestones:
		var milestone_id: String = milestone["milestone_id"]
		if _founder.completed_milestones.has(milestone_id):
			continue
		if _founder.get_stat(str(milestone["stat"])) >= float(milestone["threshold"]):
			_founder.completed_milestones.append(milestone_id)
			_founder.perk_points += int(milestone["perk_points"])
			completed.append(milestone)
	return completed


func _check_burnout() -> bool:
	if not _founder.is_stress_maxed():
		return false
	_founder.burnout_minutes_left = int(_config["burnout"]["duration_days"]) * _minutes_per_day
	return true
