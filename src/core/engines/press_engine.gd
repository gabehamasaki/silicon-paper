class_name PressEngine
extends RefCounted
## Turns the true quality of a product into critic scores and quotes.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_rng"]

var _outlets: Array[Dictionary] = []
var _bands: Array = []
var _noise: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(outlets: Array[Dictionary], review_catalog: Dictionary, random_seed: int) -> void:
	_outlets = outlets
	_bands = review_catalog["bands"]
	_noise = float(review_catalog["score_noise"])
	_rng.seed = random_seed


## Fills in the reviews and returns the average critic score from 0 to 100.
func review(project: ProjectData, true_score: float) -> float:
	project.reviews.clear()
	var total: float = 0.0
	var used_quotes: Array[String] = []
	for outlet: Dictionary in _outlets:
		var score: float = clampf(true_score + _rng.randf_range(-_noise, _noise), 1.0, 100.0)
		var scale: int = int(outlet["scale"])
		var score_text: String = "%d/100" % roundi(score)
		if scale != 100:
			score_text = "%.1f/%d" % [score * scale / 100.0, scale]
		var quote: String = _pick_quote(score, used_quotes)
		used_quotes.append(quote)
		project.reviews.append({"outlet": str(outlet["name"]), "score_text": score_text, "quote": quote})
		total += score
	return total / _outlets.size()


func _pick_quote(score: float, used_quotes: Array[String]) -> String:
	for band: Dictionary in _bands:
		if score < float(band["min_score"]):
			continue
		var options: Array[String] = []
		for quote: String in band["quotes"]:
			if not used_quotes.has(quote):
				options.append(quote)
		return options[_rng.randi_range(0, options.size() - 1)] if not options.is_empty() else ""
	return ""
