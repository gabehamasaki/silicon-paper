class_name FreelanceEngine
extends RefCounted
## Generates the contract board and simulates solo work on one contract at a time.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["offers", "active_contract", "_next_contract_number", "_rng"]

const MINUTES_PER_HOUR: float = 60.0

var offers: Array[FreelanceContract] = []
var active_contract: FreelanceContract

var _rules: Dictionary
var _quality_bands: Array = []
var _templates: Array = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_contract_number: int = 1


func _init(catalog: Dictionary, random_seed: int) -> void:
	_rules = catalog["rules"]
	_quality_bands = catalog["quality_bands"]
	_templates = catalog["templates"]
	_rng.seed = random_seed


## Replaces the offers with a new selection the founder qualifies for.
func refresh_board(founder: FounderData, npc_trust: Dictionary, effects: EffectSet) -> void:
	offers.clear()
	var candidates: Array[Dictionary] = []
	for template: Dictionary in _templates:
		if active_contract != null and active_contract.template_id == template["template_id"]:
			continue
		if _is_eligible(template, founder, npc_trust):
			candidates.append(template)
	while not candidates.is_empty() and offers.size() < int(_rules["board_size"]):
		var index: int = _rng.randi_range(0, candidates.size() - 1)
		offers.append(_create_contract(candidates.pop_at(index), founder, effects))


func accept(contract_id: String, current_minute: int, minutes_per_day: int) -> bool:
	if active_contract != null:
		return false
	for offer: FreelanceContract in offers:
		if offer.contract_id == contract_id:
			offer.deadline_minute = current_minute + offer.deadline_days * minutes_per_day
			active_contract = offer
			offers.erase(offer)
			return true
	return false


## Hours of contract effort done per hour of real work.
func get_work_speed(contract: FreelanceContract, founder: FounderData, effects: EffectSet, workspace_mult: float) -> float:
	var skill_gap: int = founder.get_skill(contract.skill_id) - contract.difficulty
	var speed: float = clampf(
		1.0 + skill_gap * float(_rules["speed_per_skill_point"]), float(_rules["speed_min"]), float(_rules["speed_max"])
	)
	speed *= lerpf(float(_rules["focus_speed_min"]), 1.0, founder.focus / 100.0)
	speed *= effects.get_multiplier("solo_code_speed_mult") * workspace_mult
	for effect_id: String in contract.speed_effects:
		speed *= effects.get_multiplier(effect_id)
	return speed


## Applies one minute of work and returns the experience earned in the contract's skill.
func work_minute(founder: FounderData, effects: EffectSet, workspace_mult: float) -> float:
	var contract: FreelanceContract = active_contract
	var progress: float = get_work_speed(contract, founder, effects, workspace_mult) / MINUTES_PER_HOUR
	progress = minf(progress, contract.effort_hours - contract.progress_hours)
	contract.progress_hours += progress
	contract.weighted_quality += progress * _get_current_quality(contract, founder)
	var difficulty_bonus: float = 1.0 + contract.difficulty * float(_rules["xp_difficulty_bonus"])
	return float(_rules["xp_per_work_hour"]) * difficulty_bonus / MINUTES_PER_HOUR


## Closes the active contract and returns its quality band.
func complete_active() -> Dictionary:
	var quality: float = active_contract.get_quality()
	active_contract = null
	for band: Dictionary in _quality_bands:
		if quality >= float(band["min_quality"]):
			return band
	return _quality_bands.back()


## Drops the active contract and returns the reputation it costs.
func fail_active() -> float:
	active_contract = null
	return float(_rules["reputation_loss_on_failure"])


func is_overdue(current_minute: int) -> bool:
	return active_contract != null and current_minute >= active_contract.deadline_minute


func _is_eligible(template: Dictionary, founder: FounderData, npc_trust: Dictionary) -> bool:
	if founder.reputation < float(template["min_reputation"]):
		return false
	if not template.has("required_npc_id"):
		return true
	return int(npc_trust.get(template["required_npc_id"], 0)) >= int(template["required_trust"])


func _create_contract(template: Dictionary, founder: FounderData, effects: EffectSet) -> FreelanceContract:
	var contract: FreelanceContract = FreelanceContract.new()
	contract.contract_id = "freelance_%d" % _next_contract_number
	_next_contract_number += 1
	contract.template_id = template["template_id"]
	contract.title = template["title"]
	contract.client = template["client"]
	contract.description = template["description"]
	contract.skill_id = template["skill_id"]
	contract.difficulty = int(template["difficulty"])
	contract.effort_hours = float(template["effort_hours"])
	contract.deadline_days = int(template["deadline_days"])
	contract.reputation_reward = float(template["reputation"])
	contract.speed_effects.assign(template["speed_effects"])
	var variance: float = float(_rules["payout_variance"])
	var negotiation: float = founder.get_skill("negotiation") + effects.get_bonus("negotiation_bonus")
	var payout: float = float(template["payout"]) * _rng.randf_range(1.0 - variance, 1.0 + variance)
	payout *= 1.0 + negotiation * float(_rules["payout_bonus_per_negotiation_point"])
	payout *= effects.get_multiplier("contract_value_mult")
	contract.payout = roundf(payout)
	return contract


func _get_current_quality(contract: FreelanceContract, founder: FounderData) -> float:
	var skill_gap: int = founder.get_skill(contract.skill_id) - contract.difficulty
	var quality: float = float(_rules["quality_base"])
	quality += skill_gap * float(_rules["quality_per_skill_point"])
	quality += founder.focus * float(_rules["quality_per_focus_point"])
	return clampf(quality, float(_rules["quality_min"]), float(_rules["quality_max"]))
