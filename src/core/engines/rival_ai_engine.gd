class_name RivalAIEngine
extends RefCounted
## What rivals are worth and what they dare: their valuation follows their launches, and the bold
## ones raid listed companies whose founder lost control.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_rng"]

const FULL_PCT: float = 100.0

var _state: RivalState
var _rules: Dictionary
var _takeover: Dictionary
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(state: RivalState, rules: Dictionary, takeover_rules: Dictionary, random_seed: int) -> void:
	_state = state
	_rules = rules
	_takeover = takeover_rules
	_rng.seed = random_seed
	prepare_rivals()


## Gives every rival what the catalog does not carry. Also needed after loading an old save.
func prepare_rivals() -> void:
	for rival: Dictionary in _state.rivals.values():
		if not rival.has("valuation"):
			rival["valuation"] = float(rival["starting_valuation"])
		if not rival.has("shares_outstanding"):
			rival["shares_outstanding"] = float(rival["starting_valuation"]) / float(_rules["initial_price"])


## Returns an empty dictionary for an unknown id.
func get_rival(rival_id: String) -> Dictionary:
	return _state.rivals.get(rival_id, {})


func is_active(rival: Dictionary) -> bool:
	return not rival.is_empty() and not bool(rival.get("is_defunct", false))


## Private rivals are not traded on the exchange.
func is_listed(rival: Dictionary) -> bool:
	return is_active(rival) and not bool(rival.get("is_private", false))


func get_active_rivals() -> Array[Dictionary]:
	var active: Array[Dictionary] = []
	for rival: Dictionary in _state.rivals.values():
		if is_active(rival):
			active.append(rival)
	return active


func get_valuation(rival: Dictionary) -> float:
	return float(rival.get("valuation", 0.0))


func get_fair_price(rival: Dictionary) -> float:
	return get_valuation(rival) / float(rival["shares_outstanding"])


func get_aggression(rival: Dictionary) -> float:
	return float(rival.get("aggression", _rules["default_aggression"]))


## Rivals grow a little every month. The better their products, the faster.
func tick_month() -> void:
	var noise: float = float(_rules["growth_noise_pct"])
	for rival: Dictionary in get_active_rivals():
		var growth_pct: float = float(_rules["monthly_growth_pct"]) + _rng.randf_range(-noise, noise)
		growth_pct += (float(rival["avg_quality"]) - float(_rules["neutral_quality"])) * float(_rules["growth_pct_per_quality_point"])
		_change_valuation(rival, growth_pct)


## A launch moves the valuation with its score. Being outscored in its own month costs extra.
## Returns the change in percent.
func react_to_launch(entry: Dictionary, is_beaten: bool) -> float:
	var rival: Dictionary = get_rival(str(entry["rival_id"]))
	if not is_active(rival):
		return 0.0
	var change_pct: float = (float(entry["score"]) - float(_rules["launch_neutral_score"])) * float(_rules["launch_valuation_pct_per_point"])
	if is_beaten:
		change_pct -= float(_rules["beaten_launch_penalty_pct"])
	_change_valuation(rival, change_pct)
	return change_pct


func change_valuation_pct(rival: Dictionary, change_pct: float) -> void:
	_change_valuation(rival, change_pct)


## The rival that buys shares of a weakly held company this month, or an empty dictionary.
## Somebody who already holds shares keeps going; otherwise the boldest big rival of the trade.
func pick_raider(vertical_id: String, market_cap: float, current_raider_id: String) -> Dictionary:
	var raider: Dictionary = get_rival(current_raider_id)
	if not is_active(raider):
		raider = {}
		for rival: Dictionary in get_active_rivals():
			if not rival["primary_verticals"].has(vertical_id):
				continue
			if get_valuation(rival) < market_cap * float(_takeover["min_raider_valuation_ratio"]):
				continue
			if raider.is_empty() or get_aggression(rival) > get_aggression(raider):
				raider = rival
	if raider.is_empty():
		return {}
	var chance: float = get_aggression(raider) * float(_takeover["monthly_raid_chance_per_aggression"])
	return raider if _rng.randf() < chance else {}


## Ends a rival for good: no more launches, no more patents. Its record stays for the history.
func retire(rival_id: String, reason: String) -> void:
	var rival: Dictionary = get_rival(rival_id)
	if rival.is_empty():
		return
	rival["is_defunct"] = true
	rival["defunct_reason"] = reason
	for entry: Dictionary in _state.upcoming_launches.duplicate():
		if entry["rival_id"] == rival_id:
			_state.upcoming_launches.erase(entry)
	for tech_id: String in _state.patents.keys():
		if _state.patents[tech_id] == rival_id:
			_state.patents.erase(tech_id)


func _change_valuation(rival: Dictionary, change_pct: float) -> void:
	var floor_value: float = float(rival["starting_valuation"]) * float(_rules["min_valuation_share"])
	rival["valuation"] = maxf(get_valuation(rival) * (1.0 + change_pct / FULL_PCT), floor_value)
