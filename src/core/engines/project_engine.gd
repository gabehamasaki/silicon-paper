class_name ProjectEngine
extends RefCounted
## Builds, launches and operates the products of every vertical in data/project_rules.json.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_next_project_number"]

const DAYS_PER_MONTH: float = 30.0
## Bugs that disappeared, next to the points in the gains of a piece of work.
const FIXED_KEY: String = "fixed"

## Keeps the points every product is made of.
var points: PointEngine
## What the charts of the products show.
var sales: SalesHistory

var _rules: Dictionary
var _verticals: Array[Dictionary] = []
var _platforms: Array[Dictionary] = []
var _engines: Array[Dictionary] = []
var _next_project_number: int = 1
## Weight of every hour of the day together with all hours after it, for _get_hour_share.
var _weights_left: Array[float] = [0.0]


func _init(
	rules: Dictionary, verticals: Array[Dictionary], platforms: Array[Dictionary], engines: Array[Dictionary],
	point_rules: Dictionary
) -> void:
	_rules = rules
	_verticals = verticals
	_platforms = platforms
	_engines = engines
	points = PointEngine.new(point_rules, rules["slider_skills"])
	sales = SalesHistory.new(rules["sales_chart"])
	var weights: Array = rules["sales_day"]["hour_weights"]
	for index: int in range(weights.size() - 1, -1, -1):
		_weights_left.push_front(_weights_left[0] + float(weights[index]))


# --- Catalog lookups ---------------------------------------------------------------------------


## Production rules of a vertical, or an empty dictionary when it cannot make products yet.
func get_vertical_rules(vertical_id: String) -> Dictionary:
	return _rules["verticals"].get(vertical_id, {})


func get_scope(scope_id: String) -> Dictionary:
	return _rules["scopes"][scope_id]


func get_sub_type(sub_type_id: String) -> Dictionary:
	return _rules["sub_types"][sub_type_id]


func get_effort_hours(vertical_id: String, scope_id: String) -> float:
	return float(get_scope(scope_id)["effort_hours"]) * float(get_vertical_rules(vertical_id).get("effort_mult", 1.0))


## Price per copy, or per month for subscriptions.
func get_price(vertical_id: String, scope_id: String) -> float:
	return float(get_scope(scope_id)["price"]) * float(get_vertical_rules(vertical_id).get("price_mult", 1.0))


## False while the kind of product still needs a technology the company has not researched.
func is_sub_type_available(company: CompanyData, sub_type_id: String) -> bool:
	var tech_id: String = str(get_sub_type(sub_type_id).get("requires_tech", ""))
	return tech_id.is_empty() or company.unlocked_company_techs.has(tech_id)


func get_themes() -> Array:
	return _rules["themes"]


func get_campaigns() -> Array:
	return _rules["campaigns"]


func get_platforms() -> Array[Dictionary]:
	return _platforms


func get_slider_ids(vertical_id: String) -> Array:
	return _find(_verticals, "vertical_id", vertical_id)["sliders"]


## Engine choices for games. The first one is writing everything in house.
func get_engine_options() -> Array[Dictionary]:
	var in_house: Dictionary = {
		"engine_id": _rules["engines"]["in_house_id"], "name": _rules["engines"]["in_house_label"]
	}
	var options: Array[Dictionary] = [in_house]
	options.append_array(_engines)
	return options


# --- Planning ----------------------------------------------------------------------------------


## A valid starting point for the new project form.
func create_draft(vertical_id: String) -> Dictionary:
	var vertical: Dictionary = get_vertical_rules(vertical_id)
	var sliders: Dictionary = {}
	for slider_id: String in get_slider_ids(vertical_id):
		sliders[slider_id] = 50.0
	var uses_platforms: bool = vertical["uses_platforms"]
	return {
		"name": vertical["default_name"],
		"sub_type": vertical["sub_type_ids"][0],
		"scope": vertical["scope_ids"][0],
		"theme_id": get_themes()[0]["theme_id"] if uses_platforms else "",
		"engine_id": _rules["engines"]["in_house_id"] if uses_platforms else "",
		"sliders": sliders,
		"platform_ids": [_platforms[0]["platform_id"]] if uses_platforms else [],
	}


## Returns why the draft cannot be started, or an empty string when it can.
func get_draft_blocker(company: CompanyData, draft: Dictionary, effects: EffectSet, training_mult: float) -> String:
	var vertical: Dictionary = get_vertical_rules(company.vertical_id)
	if vertical.is_empty():
		return "This company cannot make products yet."
	if not company.active_projects.is_empty():
		return "The team is still busy with %s." % company.active_projects[0].project_name
	if str(draft["name"]).strip_edges().is_empty():
		return "Give the project a name."
	if not is_sub_type_available(company, str(draft["sub_type"])):
		return "%s needs more research first." % get_sub_type(str(draft["sub_type"]))["label"]
	if vertical["uses_platforms"] and (draft["platform_ids"] as Array).is_empty():
		return "Choose at least one platform."
	if _sum(draft["sliders"]) <= 0.0:
		return "Put some effort into something."
	var min_staff: int = int(get_scope(str(draft["scope"]))["min_staff"])
	if company.get_headcount() < min_staff:
		return "%s needs a team of %d." % [get_scope(str(draft["scope"]))["label"], min_staff]
	if company.cash < get_upfront_cost(company, draft, effects, training_mult):
		return "The company cannot afford the upfront cost."
	return ""


## Development kits the company does not own yet, and the training run of AI models.
func get_upfront_cost(company: CompanyData, draft: Dictionary, effects: EffectSet, training_mult: float) -> float:
	var total: float = 0.0
	for platform_id: String in draft["platform_ids"]:
		if not company.owned_platform_ids.has(platform_id):
			total += float(_find(_platforms, "platform_id", platform_id)["devkit_cost"])
	total *= effects.get_multiplier(str(_rules["work"]["license_effect_id"]))
	var training: Dictionary = get_vertical_rules(company.vertical_id).get("training_cost", {})
	return roundf(total + float(training.get(draft["scope"], 0.0)) * training_mult)


func start_project(company: CompanyData, draft: Dictionary) -> ProjectData:
	var project: ProjectData = ProjectData.new()
	project.project_id = "%s_project_%d" % [company.company_id, _next_project_number]
	_next_project_number += 1
	project.project_name = str(draft["name"]).strip_edges()
	project.vertical_id = company.vertical_id
	project.sub_type = draft["sub_type"]
	project.scope = draft["scope"]
	project.theme_id = draft["theme_id"]
	project.engine_id = draft["engine_id"]
	project.slider_values = (draft["sliders"] as Dictionary).duplicate()
	project.platform_ids.assign(draft["platform_ids"])
	project.effort_hours = get_effort_hours(project.vertical_id, project.scope)
	project.price = get_price(project.vertical_id, project.scope)
	for platform_id: String in project.platform_ids:
		if not company.owned_platform_ids.has(platform_id):
			company.owned_platform_ids.append(platform_id)
	company.active_projects.append(project)
	return project


## Monthly license fee for engines that charge per seat.
func get_monthly_license_cost(company: CompanyData) -> float:
	var total: float = 0.0
	for project: ProjectData in company.active_projects:
		if project.stage == ProjectData.Stage.UPDATE:
			continue
		var engine: Dictionary = _find(_engines, "engine_id", project.engine_id)
		total += float(engine.get("monthly_seat_cost", 0.0)) * (company.get_headcount() + 1)
	return total


# --- Work --------------------------------------------------------------------------------------


## Share of each skill the project needs, adding up to 1.
func get_skill_weights(project: ProjectData) -> Dictionary:
	return points.get_plan(project).weights


## Level of one person on this particular mix of work. Missing skills are covered by the best one
## at a discount, because specialists are handed the tasks they are good at.
func get_contribution(project: ProjectData, skills: Dictionary) -> float:
	var weights: Dictionary = get_skill_weights(project)
	var weighted: float = 0.0
	var specialist: float = 0.0
	for skill_id: String in weights:
		var level: float = skills.get(skill_id, 0.0)
		var weight: float = weights[skill_id]
		weighted += level * weight
		specialist = maxf(specialist, level * minf(weight * 2.0, 1.0))
	return maxf(weighted, specialist)


## Applies work by one person and returns the project stage afterwards. Everything it brought is
## added to gains, by type of point: see PointEngine. Bugs found and fixed count there as well.
func work(
	project: ProjectData, skills: Dictionary, hours: float, speed_mult: float, bug_mult: float, gains: Dictionary = {}
) -> ProjectData.Stage:
	var config: Dictionary = _rules["work"]
	var level: float = get_contribution(project, skills)
	var output: float = hours * speed_mult * (float(config["base_speed"]) + level * float(config["speed_per_skill_point"]))
	output *= _get_engine_speed(project)
	match project.stage:
		ProjectData.Stage.DEVELOPMENT:
			_develop(project, skills, output, level, bug_mult, gains)
		ProjectData.Stage.POLISH:
			project.polish_hours += output
			project.hours_today += output
			points.add_polish(project, points.get_points(output, level), gains)
			_fix_bugs(project, output, gains)
		ProjectData.Stage.UPDATE:
			var used: float = minf(output, project.update_effort_hours - project.update_done_hours)
			project.update_done_hours += used
			project.hours_today += used
			points.add_points(
				project, skills, points.get_points(used, level), PointEngine.PHASE_NONE, project.update_points, gains
			)
			_fix_bugs(project, output, gains)
			project.progress_pct = project.update_done_hours / project.update_effort_hours * 100.0
	return project.stage


## Every phase has its own way of working, so a lot of work at once is split where a phase ends.
func _develop(
	project: ProjectData, skills: Dictionary, output: float, level: float, bug_mult: float, gains: Dictionary
) -> void:
	var config: Dictionary = _rules["work"]
	var carelessness: float = maxf(1.0 - level / float(config["bug_skill_divisor"]), 0.1)
	var left: float = output
	while left > 0.0 and project.stage == ProjectData.Stage.DEVELOPMENT:
		var phase_index: int = points.get_phase_index(project)
		var option: Dictionary = points.get_option(project, phase_index)
		var speed: float = float(option.get("speed", 1.0))
		var done: float = minf(left * speed, points.get_phase_end(project, phase_index) - project.done_hours)
		left -= done / speed
		project.done_hours += done
		project.hours_today += done
		points.add_points(
			project, skills, points.get_points(done, level) * float(option.get("points", 1.0)), phase_index,
			project.points, gains
		)
		var new_bugs: float = done * float(config["bugs_per_hour"]) * carelessness * bug_mult * float(option.get("bugs", 1.0))
		project.set_bug_points(project.bug_points + new_bugs)
		gains[points.get_bug_id()] = float(gains.get(points.get_bug_id(), 0.0)) + new_bugs
		project.progress_pct = project.done_hours / project.effort_hours * 100.0
		if project.done_hours >= project.effort_hours - PointEngine.EPSILON:
			project.progress_pct = 100.0
			project.stage = ProjectData.Stage.POLISH


func _fix_bugs(project: ProjectData, output: float, gains: Dictionary) -> void:
	var before: float = project.bug_points
	project.set_bug_points(before - output * float(_rules["work"]["bug_fixes_per_hour"]))
	gains[FIXED_KEY] = float(gains.get(FIXED_KEY, 0.0)) + before - project.bug_points


## Work of testers: they only look for bugs.
func test(project: ProjectData, skills: Dictionary, hours: float, speed_mult: float, gains: Dictionary = {}) -> void:
	var config: Dictionary = _rules["work"]
	var level: float = get_contribution(project, skills)
	_fix_bugs(
		project, hours * speed_mult * (float(config["base_speed"]) + level * float(config["speed_per_skill_point"])), gains
	)


## The more people already talk about a product, the less another word adds.
func add_hype(project: ProjectData, amount: float) -> void:
	project.hype += amount * (1.0 - project.hype / float(_rules["hype"]["max"]))


## Bugs per hundred hours of work.
func get_bug_density(project: ProjectData) -> float:
	return project.bug_points / (project.effort_hours / 100.0)


func is_understaffed(company: CompanyData, project: ProjectData) -> bool:
	return company.get_headcount() < int(get_scope(project.scope)["min_staff"])


func get_understaffed_mult() -> float:
	return float(_rules["work"]["understaffed_speed_mult"])


func get_founder_focus_mult(focus: float) -> float:
	return lerpf(float(_rules["work"]["focus_speed_min"]), 1.0, focus / 100.0)


func get_founder_xp_per_hour() -> float:
	return float(_rules["work"]["founder_xp_per_hour"])


func get_solo_effect_id() -> String:
	return _rules["work"]["solo_effect_id"]


# --- Score -------------------------------------------------------------------------------------


func get_theme_points(sub_type_id: String, theme_id: String) -> float:
	var theme: Dictionary = _find(get_themes(), "theme_id", theme_id)
	var points: Dictionary = _rules["theme_fit_points"]
	if theme.is_empty():
		return 0.0
	if theme["great_with"].has(sub_type_id):
		return float(points["great"])
	return float(points["bad"]) if theme["bad_with"].has(sub_type_id) else float(points["neutral"])


## Quality the critics would see if the product launched right now.
func get_true_score(project: ProjectData, best_leadership: int, bonus_points: float = 0.0) -> float:
	var config: Dictionary = _rules["quality"]
	var scope: Dictionary = get_scope(project.scope)
	# Small products have a lower ceiling, so a great team needs a bigger stage.
	var skill_ratio: float = minf(
		points.get_work_quality(project) / float(scope["target_skill"]),
		float(scope.get("skill_ratio_max", config["skill_ratio_max"]))
	)
	var score: float = float(config["score_at_target_skill"]) * pow(skill_ratio, float(config["skill_ratio_exponent"]))
	var fit: float = points.get_mix_fit(project, get_sub_type(project.sub_type)["ideal"])
	score *= lerpf(float(config["slider_fit_floor"]), 1.0, fit)
	score += get_theme_points(project.sub_type, project.theme_id)
	score += minf(
		best_leadership * float(config["producer_bonus_per_leadership_point"]), float(config["producer_bonus_max"])
	)
	score += minf(
		points.get_polish_share(project, float(scope["target_skill"])) * float(config["polish_points_per_effort_share"]),
		float(config["polish_points_max"])
	)
	score += bonus_points - get_bug_penalty(project)
	return clampf(score, float(config["score_min"]), float(config["score_max"]))


func get_bug_penalty(project: ProjectData) -> float:
	return minf(
		get_bug_density(project) * float(_rules["quality"]["bug_penalty_per_density"]), float(_rules["quality"]["bug_penalty_max"])
	)


## Demand relative to a product with a score of 70.
func get_demand(score: float) -> float:
	var curve: Array = _rules["demand_curve"]
	for index: int in range(1, curve.size()):
		if score <= float(curve[index][0]):
			var weight: float = inverse_lerp(float(curve[index - 1][0]), float(curve[index][0]), score)
			return lerpf(float(curve[index - 1][1]), float(curve[index][1]), weight)
	return float(curve.back()[1])


# --- Marketing and launch ----------------------------------------------------------------------


func get_campaign(campaign_id: String) -> Dictionary:
	return _find(get_campaigns(), "campaign_id", campaign_id)


func get_campaign_cost(project: ProjectData, campaign_id: String) -> float:
	return float(get_campaign(campaign_id)["cost"]) * float(get_scope(project.scope)["marketing_cost_mult"])


func apply_campaign(project: ProjectData, campaign_id: String) -> void:
	add_hype(project, float(get_campaign(campaign_id)["hype"]))
	if not project.campaigns_run.has(campaign_id):
		project.campaigns_run.append(campaign_id)


func get_crowding_mult(rival_count: int) -> float:
	var config: Dictionary = _rules["crowding"]
	return maxf(1.0 - rival_count * float(config["penalty_per_rival"]), float(config["demand_min"]))


func is_overhyped(hype: float, score: float) -> bool:
	var config: Dictionary = _rules["hype"]
	return hype >= float(config["overhype_min_hype"]) and score <= float(config["overhype_max_score"])


func get_overhype_reputation() -> float:
	return float(_rules["hype"]["overhype_reputation"])


func get_launch_reputation(score: float) -> float:
	var config: Dictionary = _rules["reputation"]
	return (score - float(config["neutral_score"])) * float(config["per_score_point"])


## Moves the finished product to the market. The date fields are filled in by the caller.
func launch(company: CompanyData, project: ProjectData, critic_score: float, rival_count: int) -> void:
	project.stage = ProjectData.Stage.LIVE
	project.is_launched = true
	project.launch_score = critic_score
	project.current_score = critic_score
	project.launch_hype = project.hype
	project.launch_staff = company.get_headcount()
	var hype_config: Dictionary = _rules["hype"]
	project.market_mult = lerpf(
		float(hype_config["demand_at_zero"]), float(hype_config["demand_at_full"]),
		project.hype / float(hype_config["max"])
	)
	project.market_mult *= 1.0 + company.reputation * float(_rules["reputation"]["demand_per_point"])
	project.market_mult *= float(get_sub_type(project.sub_type)["demand_mult"]) * get_crowding_mult(rival_count)
	if is_overhyped(project.hype, critic_score):
		project.market_mult *= float(hype_config["overhype_demand_mult"])
	if _is_sold_per_unit(project):
		project.market_mult *= _get_audience_mult(project)
		project.remaining_units = float(get_scope(project.scope)["base_units"]) * get_demand(critic_score) * project.market_mult
	company.active_projects.erase(project)
	points.forget(project)
	company.launched_products.append(project)


## Sends the team back to a live product. Fixes bugs and raises its score.
func start_update(company: CompanyData, project: ProjectData) -> bool:
	if project.stage != ProjectData.Stage.LIVE or not company.active_projects.is_empty():
		return false
	project.stage = ProjectData.Stage.UPDATE
	project.progress_pct = 0.0
	project.update_done_hours = 0.0
	project.update_points = {}
	project.update_effort_hours = project.effort_hours * float(_rules["update"]["effort_share"])
	company.active_projects.append(project)
	return true


func is_update_finished(project: ProjectData) -> bool:
	return project.stage == ProjectData.Stage.UPDATE and project.update_done_hours >= project.update_effort_hours - 0.0001


## Publishes the update. The closer a product is to perfect, the less it gains.
func finish_update(company: CompanyData, project: ProjectData) -> void:
	var gain: float = float(_rules["update"]["score_gain_max"]) * (1.0 - project.current_score / 100.0) * 2.0
	gain *= points.get_update_mult(project, float(get_scope(project.scope)["target_skill"]))
	project.current_score = minf(project.current_score + gain, float(_rules["quality"]["score_max"]))
	project.set_bug_points(0.0)
	project.stage = ProjectData.Stage.LIVE
	project.progress_pct = 100.0
	if _is_sold_per_unit(project):
		project.remaining_units += project.units_sold * float(_rules["update"]["game_sales_revival_pct"]) / 100.0
	company.active_projects.erase(project)
	points.forget(project)


# --- Daily operation ---------------------------------------------------------------------------


func decay_hype(project: ProjectData) -> void:
	project.hype *= 1.0 - float(_rules["hype"]["decay_per_day_pct"]) / 100.0


## Sells what belongs to one hour of the day and returns the money it made after store fees. Hosting
## is billed to the company as a whole, because it can run its own servers.
func sell_hour(project: ProjectData, hour: int, demand_mult: float = 1.0, revenue_mult: float = 1.0) -> float:
	var boost: float = _get_boost(project, demand_mult)
	var is_per_unit: bool = _is_sold_per_unit(project)
	if project.sales_from_hour == ProjectData.NOT_SELLING:
		project.sales_from_hour = hour
		if not is_per_unit:
			_move_subscribers(project, boost)
	var share: float = _get_hour_share(hour, project.sales_from_hour)
	var revenue: float = _sell_units(project, boost, share) if is_per_unit else project.subscribers * project.price / DAYS_PER_MONTH * share
	revenue *= revenue_mult
	project.revenue_total += revenue
	project.sales_today += revenue
	sales.record(project, revenue)
	return revenue


## Ends a day on the market, after its last hour was sold.
func close_sales_day(project: ProjectData, demand_mult: float = 1.0) -> void:
	if project.sales_from_hour == ProjectData.NOT_SELLING:
		return
	if _is_sold_per_unit(project) and project.stage == ProjectData.Stage.LIVE:
		var vertical: Dictionary = get_vertical_rules(project.vertical_id)
		var kept: float = float(vertical["daily_sales_decay"])
		var day_units: float = project.remaining_units * (1.0 - kept) / kept * _get_boost(project, demand_mult)
		if day_units < float(vertical["retire_below_daily_units"]):
			project.stage = ProjectData.Stage.RETIRED
	project.sales_boost_days_left = maxi(project.sales_boost_days_left - 1, 0)
	project.sales_from_hour = ProjectData.NOT_SELLING
	sales.close_day(project)


## Award winners reach people who would never have bought the product otherwise.
func _get_boost(project: ProjectData, demand_mult: float) -> float:
	return demand_mult * (project.sales_boost_mult if project.sales_boost_days_left > 0 else 1.0)


## Part of the day's sales that falls into this hour. A product that starts to sell in the middle of a
## day makes its whole day in the hours that are left.
func _get_hour_share(hour: int, from_hour: int) -> float:
	return (_weights_left[hour] - _weights_left[hour + 1]) / _weights_left[from_hour]


## Every hour takes the same part of what is left as its share of the day, so a whole day always ends
## at the daily decay.
func _sell_units(project: ProjectData, boost: float, share: float) -> float:
	var vertical: Dictionary = get_vertical_rules(project.vertical_id)
	var units: float = project.remaining_units * (1.0 - pow(float(vertical["daily_sales_decay"]), share))
	project.remaining_units -= units
	units *= boost
	project.units_sold += units
	var royalty_pct: float = float(_find(_engines, "engine_id", project.engine_id).get("royalty_pct", 0.0))
	return units * project.price * (1.0 - _get_platform_cut_pct(project) / 100.0) * (1.0 - royalty_pct / 100.0)


## Once a day customers come and go, and the product gets a little older.
func _move_subscribers(project: ProjectData, boost: float) -> void:
	var vertical: Dictionary = get_vertical_rules(project.vertical_id)
	var scope: Dictionary = get_scope(project.scope)
	if project.stage == ProjectData.Stage.LIVE:
		var aged_score: float = project.current_score - float(vertical["score_aging_per_month"]) / DAYS_PER_MONTH
		project.current_score = maxf(aged_score, float(vertical["score_floor"]))
	var target: float = float(scope["base_units"]) * float(vertical.get("units_mult", 1.0))
	target *= get_demand(project.current_score) * project.market_mult * boost
	project.subscribers = lerpf(project.subscribers, target, float(vertical["subscriber_growth_per_day"]))


## What renting the servers for all current customers costs per month at market prices.
func get_hosting_cost(project: ProjectData) -> float:
	if _is_sold_per_unit(project):
		return 0.0
	var per_unit: float = float(get_scope(project.scope).get("hosting_cost_per_unit", 0.0))
	return project.subscribers * per_unit * float(get_vertical_rules(project.vertical_id).get("hosting_mult", 1.0))


func _is_sold_per_unit(project: ProjectData) -> bool:
	return get_vertical_rules(project.vertical_id)["uses_platforms"]


## More platforms reach more people, with diminishing returns. The first catalog platform counts 1.0.
func _get_audience_mult(project: ProjectData) -> float:
	var audience: float = 0.0
	for platform_id: String in project.platform_ids:
		audience += float(_find(_platforms, "platform_id", platform_id)["active_audience_millions"])
	return sqrt(audience / float(_platforms[0]["active_audience_millions"]))


func _get_platform_cut_pct(project: ProjectData) -> float:
	var total: float = 0.0
	for platform_id: String in project.platform_ids:
		total += float(_find(_platforms, "platform_id", platform_id)["revenue_cut_pct"])
	return total / project.platform_ids.size()


func _get_engine_speed(project: ProjectData) -> float:
	if project.engine_id.is_empty():
		return 1.0
	var config: Dictionary = _rules["engines"]
	var is_in_house: bool = project.engine_id == config["in_house_id"]
	return float(config["in_house_speed_mult"] if is_in_house else config["licensed_speed_mult"])


func _sum(values: Dictionary) -> float:
	var total: float = 0.0
	for value: float in values.values():
		total += value
	return total


func _find(entries: Array, key: String, value: String) -> Dictionary:
	for entry: Dictionary in entries:
		if entry[key] == value:
			return entry
	return {}
