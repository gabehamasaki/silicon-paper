class_name ReleaseCalendarEngine
extends RefCounted
## Plans, announces and launches the products of rivals. Entries are dictionaries with the keys
## rival_id, studio, name, vertical, year, month, day, hype, score and sales.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_name_uses", "_rng"]

const LATEST_LAUNCH_DAY: int = 28

var _state: RivalState
var _rules: Dictionary
var _names: Dictionary
var _months_per_year: int = 12
var _months_per_quarter: int = 3
var _name_uses: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(state: RivalState, catalog: Dictionary, clock_config: Dictionary, random_seed: int) -> void:
	_state = state
	_rules = catalog["rules"]
	_names = catalog["names"]
	_months_per_year = int(clock_config["months_per_year"])
	_months_per_quarter = int(clock_config["months_per_quarter"])
	_rng.seed = random_seed


## Gives every rival a first launch within its own cadence, so launches spread over the year.
func schedule_first_launches(month: int, year: int) -> void:
	for rival: Dictionary in _state.rivals.values():
		if _is_defunct(rival):
			continue
		_plan_next_launch(rival, get_month_index(month, year), _rng.randi_range(1, int(rival["launch_cadence_months"])))


func get_month_index(month: int, year: int) -> int:
	return year * _months_per_year + month - 1


func get_quarter_label(entry: Dictionary) -> String:
	@warning_ignore("integer_division")
	return "Q%d %d" % [(int(entry["month"]) - 1) / _months_per_quarter + 1, int(entry["year"])]


## Announces launches that came into sight and returns them.
func collect_announcements(month: int, year: int) -> Array[Dictionary]:
	var announced: Array[Dictionary] = []
	var horizon: int = get_month_index(month, year) + int(_rules["announce_months_ahead"])
	for rival: Dictionary in _state.rivals.values():
		if _is_defunct(rival):
			continue
		if int(rival["next_launch_index"]) <= horizon and not bool(rival["is_next_announced"]):
			rival["is_next_announced"] = true
			var entry: Dictionary = _create_entry(rival)
			_state.upcoming_launches.append(entry)
			announced.append(entry)
	_state.upcoming_launches.sort_custom(_is_earlier)
	return announced


## Moves every launch that is due into the list of released products and returns them.
func collect_launches(day: int, month: int, year: int) -> Array[Dictionary]:
	var launched: Array[Dictionary] = []
	for entry: Dictionary in _state.upcoming_launches.duplicate():
		var month_offset: int = get_month_index(int(entry["month"]), int(entry["year"])) - get_month_index(month, year)
		if month_offset > 0 or (month_offset == 0 and int(entry["day"]) > day):
			continue
		_state.upcoming_launches.erase(entry)
		_state.launched_rival_products.append(entry)
		launched.append(entry)
		var rival: Dictionary = _state.rivals[entry["rival_id"]]
		_plan_next_launch(rival, get_month_index(month, year), int(rival["launch_cadence_months"]))
	_forget_old_products(year)
	return launched


## Announced or released rival products that share the month and the vertical.
func get_collisions(vertical_id: String, month: int, year: int) -> Array[Dictionary]:
	var collisions: Array[Dictionary] = []
	for entry: Dictionary in _state.upcoming_launches + _state.launched_rival_products:
		if entry["vertical"] == vertical_id and int(entry["month"]) == month and int(entry["year"]) == year:
			collisions.append(entry)
	return collisions


## Rivals that were bought or closed launch nothing anymore.
func _is_defunct(rival: Dictionary) -> bool:
	return bool(rival.get("is_defunct", false))


func _plan_next_launch(rival: Dictionary, from_index: int, months_ahead: int) -> void:
	rival["next_launch_index"] = from_index + months_ahead
	rival["is_next_announced"] = false


func _create_entry(rival: Dictionary) -> Dictionary:
	var verticals: Array = rival["primary_verticals"]
	var vertical_id: String = verticals[_rng.randi_range(0, verticals.size() - 1)]
	var launch_index: int = int(rival["next_launch_index"])
	var noise: float = float(_rules["score_noise"])
	var hype_noise: float = float(_rules["hype_noise"])
	var score: float = float(rival["avg_quality"]) + _rng.randf_range(-noise, noise)
	@warning_ignore("integer_division")
	return {
		"rival_id": rival["rival_id"],
		"studio": rival["name"],
		"name": _pick_name(vertical_id),
		"vertical": vertical_id,
		"year": launch_index / _months_per_year,
		"month": launch_index % _months_per_year + 1,
		"day": _rng.randi_range(1, LATEST_LAUNCH_DAY),
		"hype": float(_rules["announced_hype"]) + _rng.randf_range(0.0, hype_noise),
		"score": clampf(score, float(_rules["score_min"]), float(_rules["score_max"])),
		"sales": minf(float(rival["starting_valuation"]) / float(_rules["valuation_for_full_sales"]), 1.0) * 100.0,
	}


## Uses fresh names first. Once a name comes around again it becomes a sequel.
func _pick_name(vertical_id: String) -> String:
	var options: Array = _names[vertical_id]
	var fewest_uses: int = -1
	var candidates: Array[String] = []
	for option: String in options:
		var uses: int = int(_name_uses.get(option, 0))
		if fewest_uses < 0 or uses < fewest_uses:
			fewest_uses = uses
			candidates.clear()
		if uses == fewest_uses:
			candidates.append(option)
	var picked: String = candidates[_rng.randi_range(0, candidates.size() - 1)]
	_name_uses[picked] = fewest_uses + 1
	return picked if fewest_uses == 0 else "%s: Part %d" % [picked, fewest_uses + 1]


func _forget_old_products(year: int) -> void:
	for entry: Dictionary in _state.launched_rival_products.duplicate():
		if int(entry["year"]) <= year - int(_rules["history_years"]):
			_state.launched_rival_products.erase(entry)


func _is_earlier(first: Dictionary, second: Dictionary) -> bool:
	var first_index: int = get_month_index(int(first["month"]), int(first["year"]))
	var second_index: int = get_month_index(int(second["month"]), int(second["year"]))
	if first_index != second_index:
		return first_index < second_index
	return int(first["day"]) < int(second["day"])
