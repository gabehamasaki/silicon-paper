class_name AwardsEngine
extends RefCounted
## The yearly Pixel Awards. Nominees are dictionaries with the keys name, studio, vertical, score,
## hype, sales, points and project_id, where project_id is empty unless the player made it.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["nominations", "winners", "year", "_rng"]

const MAX_NOMINEES: int = 5
const GAMES_VERTICAL: String = "games"

## Maps a category id to its nominees, best first. Empty until they are announced.
var nominations: Dictionary = {}
## Maps a category id to the winning nominee. Empty until the ceremony.
var winners: Dictionary = {}
## Year the nominations belong to.
var year: int = 0

var _config: Dictionary
var _indie_nominees: Array = []
var _indie_count: int = 0
var _indie_score_range: Array = []
var _full_sales_revenue: float = 0.0
## Only launches up to this score can win a category for the worst product.
var _broken_launch_max_score: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(config: Dictionary, rival_catalog: Dictionary, random_seed: int) -> void:
	_config = config
	_indie_nominees = rival_catalog["indie_nominees"]
	_indie_count = int(rival_catalog["indie_nominees_per_year"])
	_indie_score_range = rival_catalog["indie_score_range"]
	_full_sales_revenue = float(rival_catalog["rules"]["player_revenue_for_full_sales"])
	_broken_launch_max_score = float(rival_catalog["rules"]["broken_launch_max_score"])
	_rng.seed = random_seed


func get_event_id() -> String:
	return _config["event_id"]


func get_display_name() -> String:
	return _config["display_name"]


func get_month() -> int:
	return int(_config["trigger_month"])


func get_day() -> int:
	return int(_config["trigger_day"])


func get_categories() -> Array:
	return _config["categories"]


func has_pending_ceremony() -> bool:
	return not nominations.is_empty() and winners.is_empty()


## Picks the nominees among everything launched this year.
func announce_nominees(current_year: int, companies: Array[CompanyData], rivals: RivalState) -> void:
	year = current_year
	winners.clear()
	nominations.clear()
	var products: Array[Dictionary] = _collect_player_products(companies)
	for entry: Dictionary in rivals.launched_rival_products:
		if int(entry["year"]) == year:
			var nominee: Dictionary = entry.duplicate()
			nominee["project_id"] = ""
			nominee["staff"] = -1
			products.append(nominee)
	var indies: Array[Dictionary] = _create_indie_nominees()
	for category: Dictionary in get_categories():
		var pool: Array[Dictionary] = products
		if category.has("max_company_staff"):
			pool = products + indies
		nominations[category["category_id"]] = _pick_nominees(category, pool)


## Decides every category. The best nominee by points wins.
func hold_ceremony() -> Dictionary:
	for category: Dictionary in get_categories():
		var nominees: Array = nominations.get(category["category_id"], [])
		if not nominees.is_empty():
			winners[category["category_id"]] = nominees[0]
	return winners


func _collect_player_products(companies: Array[CompanyData]) -> Array[Dictionary]:
	var products: Array[Dictionary] = []
	for company: CompanyData in companies:
		for project: ProjectData in company.launched_products:
			if project.launch_year == year:
				products.append({
					"name": project.project_name, "studio": company.company_name, "vertical": project.vertical_id,
					"score": project.launch_score, "hype": project.launch_hype,
					"sales": minf(project.revenue_total / _full_sales_revenue, 1.0) * 100.0,
					"staff": project.launch_staff, "project_id": project.project_id,
				})
	return products


func _create_indie_nominees() -> Array[Dictionary]:
	var remaining: Array = _indie_nominees.duplicate()
	var nominees: Array[Dictionary] = []
	while nominees.size() < _indie_count and not remaining.is_empty():
		var template: Dictionary = remaining.pop_at(_rng.randi_range(0, remaining.size() - 1))
		nominees.append({
			"name": template["name"], "studio": template["studio"], "vertical": GAMES_VERTICAL,
			"score": _rng.randf_range(float(_indie_score_range[0]), float(_indie_score_range[1])),
			"hype": 10.0, "sales": 5.0, "staff": 1, "project_id": "",
		})
	return nominees


func _pick_nominees(category: Dictionary, pool: Array[Dictionary]) -> Array[Dictionary]:
	var nominees: Array[Dictionary] = []
	var is_lowest: bool = bool(category.get("select_lowest_score", false))
	for product: Dictionary in pool:
		if not category["eligible_verticals"].has(product["vertical"]):
			continue
		if is_lowest and float(product["score"]) > _broken_launch_max_score:
			continue
		if category.has("max_company_staff"):
			var staff: int = int(product["staff"])
			if staff < 0 or staff > int(category["max_company_staff"]):
				continue
		var nominee: Dictionary = product.duplicate()
		if is_lowest:
			nominee["points"] = -float(product["score"])
		else:
			nominee["points"] = (
				float(product["score"]) * float(category["weight_score"])
				+ float(product["hype"]) * float(category["weight_hype"])
				+ float(product["sales"]) * float(category["weight_sales"])
			)
		nominees.append(nominee)
	nominees.sort_custom(_has_more_points)
	return nominees.slice(0, MAX_NOMINEES)


func _has_more_points(first: Dictionary, second: Dictionary) -> bool:
	return float(first["points"]) > float(second["points"])
