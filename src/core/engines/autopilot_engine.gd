class_name AutopilotEngine
extends RefCounted
## Decisions a CEO takes for one company, once a day. Acts through the same operations as the
## founder, so autopilot can never do anything the player could not do by hand.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_rng"]

var _config: Dictionary
var _operations: CompanyOperations
var _group: GroupOperations
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(config: Dictionary, operations: CompanyOperations, group: GroupOperations, random_seed: int) -> void:
	_config = config
	_operations = operations
	_group = group
	_rng.seed = random_seed


func get_policies() -> Dictionary:
	return _config["policies"]


func get_default_policy_id() -> String:
	return _config["default_policy"]


## Money that stays in the company: a few months of bills, but never less than the minimum.
func get_reserve(target: CompanyData) -> float:
	return maxf(
		_operations.get_monthly_costs(target) * float(_config["cash_reserve_months"]), float(_config["cash_reserve_min"])
	)


func run_day(target: CompanyData, ceo: EmployeeData) -> void:
	var policy: Dictionary = get_policies()[target.autopilot_policy]
	_operations.offices.ensure_break_areas(target)
	if bool(policy["researches"]):
		_research(target)
	if bool(policy["hires"]):
		hire_best(target, get_reserve(target))
	var project: ProjectData = _operations.get_active_project(target)
	if project == null:
		_plan(target, ceo, policy)
	elif project.stage != ProjectData.Stage.UPDATE:
		_choose_way_of_working(target, project, policy)
		_promote(target, project, policy)
		if project.stage == ProjectData.Stage.POLISH and _is_ready(target, project, policy):
			_operations.launch_project(project.project_id, target)


## Sends a share of last month's profit to the holding, unless the company needs the money itself.
func pay_dividend(target: CompanyData) -> void:
	var share: float = float(get_policies()[target.autopilot_policy]["dividend_pct"]) / 100.0
	var profit: float = 0.0
	for reason: String in target.month_ledger:
		if not _config["transfer_reasons"].has(reason):
			profit += float(target.month_ledger[reason])
	_group.collect_dividend(target, roundf(minf(profit * share, target.cash - get_reserve(target))))


## Hires the strongest applicant if a desk is free and the given amount stays in the bank.
## Departmental companies hire through the agency, as many as fit.
func hire_best(target: CompanyData, reserve: float) -> bool:
	if not _operations.get_hiring_blocker(target).is_empty():
		return false
	if target.is_departmental:
		return _hire_batch(target, reserve)
	var best: EmployeeData = null
	var best_value: float = 0.0
	for candidate: EmployeeData in _operations.staff.candidates:
		if target.cash - _operations.get_hiring_fee(candidate, target) - candidate.monthly_salary < reserve:
			continue
		if candidate.role_id == str(_config["researcher_role_id"]) and not _needs_researcher(target):
			continue
		var value: float = _get_usefulness(target, candidate)
		if value > best_value:
			best = candidate
			best_value = value
	return best != null and _operations.hire(best.employee_id, target)


func _hire_batch(target: CompanyData, reserve: float) -> bool:
	var role_id: String = str(_config["researcher_role_id"])
	if not _needs_researcher(target):
		role_id = _get_best_builder_role(target)
	var batches: Array = _operations.departments.get_hire_batches()
	for index: int in range(batches.size() - 1, -1, -1):
		var count: int = int(batches[index])
		var offer: Dictionary = _operations.get_batch_offer(role_id, count, target)
		if target.cash - float(offer["fee"]) - float(offer["monthly_salary"]) * count >= reserve:
			if _operations.hire_batch(role_id, count, target):
				return true
	return false


func _get_best_builder_role(target: CompanyData) -> String:
	var best_role_id: String = ""
	var best_value: float = -1.0
	for role: Dictionary in _operations.staff.get_roles():
		if role["role_id"] == str(_config["researcher_role_id"]):
			continue
		var value: float = _get_skill_usefulness(
			target, _operations.get_batch_offer(str(role["role_id"]), 1, target)["skills"]
		)
		if value > best_value:
			best_role_id = role["role_id"]
			best_value = value
	return best_role_id


func _research(target: CompanyData) -> void:
	var research: ResearchEngine = GameSession.current.research
	for node: Dictionary in research.get_company_nodes(target.vertical_id):
		var tech_id: String = node["id"]
		if research.get_company_tech_status(target, tech_id) != ResearchEngine.UnlockStatus.AVAILABLE:
			continue
		var modes: Array[String] = research.get_license_modes(target, tech_id, GameState.rivals)
		if modes.has(ResearchEngine.LICENSE_RIVAL):
			if target.cash - research.get_rival_license_cost(target, tech_id) < get_reserve(target):
				continue
		# The most valuable right comes last in the list: open source, patent, then private use.
		_group.unlock_company_tech(tech_id, modes[-1], target)
		return


func _plan(target: CompanyData, ceo: EmployeeData, policy: Dictionary) -> void:
	if _count_builders(target) == 0:
		return
	if _rng.randf() < float(policy["update_chance"]):
		for index: int in range(target.launched_products.size() - 1, -1, -1):
			var product: ProjectData = target.launched_products[index]
			var lost_score: float = product.launch_score - product.current_score
			if lost_score >= float(_config["update_after_lost_score"]):
				if _operations.start_update(product.project_id, target):
					return
	if not bool(policy["starts_projects"]):
		return
	var draft: Dictionary = create_draft(target, ceo, policy)
	# Without a product there is no income, so even a poor company may spend a little on the next one.
	var budget: float = maxf(target.cash - get_reserve(target), target.cash * float(_config["setup_budget_share"]))
	if _operations.get_upfront_cost(draft, target) <= maxf(budget, 0.0):
		_operations.start_project(draft, target)


## A complete plan. The better the CEO, the closer the priorities are to what the audience wants.
func create_draft(target: CompanyData, ceo: EmployeeData, policy: Dictionary) -> Dictionary:
	var projects: ProjectEngine = _operations.projects
	var vertical: Dictionary = projects.get_vertical_rules(target.vertical_id)
	var draft: Dictionary = projects.create_draft(target.vertical_id)
	draft["name"] = _create_name(target.vertical_id)
	var options: Array[String] = []
	for sub_type_id: String in vertical["sub_type_ids"]:
		if projects.is_sub_type_available(target, sub_type_id):
			options.append(sub_type_id)
	options.sort_custom(func(first: String, second: String) -> bool:
		return float(projects.get_sub_type(first)["demand_mult"]) > float(projects.get_sub_type(second)["demand_mult"])
	)
	draft["sub_type"] = options[_rng.randi_range(0, mini(options.size(), int(_config["sub_type_choices"])) - 1)]
	draft["scope"] = _pick_scope(target, vertical["scope_ids"], float(policy["scope_ambition"]))
	var ideal: Dictionary = projects.get_sub_type(str(draft["sub_type"]))["ideal"]
	var error: float = float(_config["slider_error"]) * (1.0 - ceo.get_skill(ExecutiveEngine.SKILL) / 100.0)
	for slider_id: String in draft["sliders"]:
		draft["sliders"][slider_id] = clampf(float(ideal[slider_id]) + _rng.randf_range(-error, error) * 0.5, 1.0, 100.0)
	if bool(vertical["uses_platforms"]):
		for theme: Dictionary in projects.get_themes():
			if theme["great_with"].has(draft["sub_type"]):
				draft["theme_id"] = theme["theme_id"]
		_add_platforms(target, draft)
	return draft


func _add_platforms(target: CompanyData, draft: Dictionary) -> void:
	var budget: float = (target.cash - get_reserve(target)) * float(_config["devkit_budget_share"])
	var platform_ids: Array = draft["platform_ids"]
	for platform: Dictionary in _operations.projects.get_platforms():
		if platform_ids.has(platform["platform_id"]):
			continue
		platform_ids.append(platform["platform_id"])
		if _operations.get_upfront_cost(draft, target) > budget:
			platform_ids.pop_back()


## The biggest scope the team is skilled enough for and can finish in a sensible time.
func _pick_scope(target: CompanyData, scope_ids: Array, ambition: float) -> String:
	var builders: int = _count_builders(target)
	var skill: float = 0.0
	for employee: EmployeeData in target.employees:
		if employee.role_id != str(_config["researcher_role_id"]):
			skill += float(employee.skills.values().max()) / builders
	for department: DepartmentData in target.departments:
		if department.role_id != str(_config["researcher_role_id"]):
			skill += float(department.skills.values().max()) * department.headcount / builders
	var max_hours: float = builders * float(_config["work_hours_per_month"]) * float(_config["max_project_months"]) * ambition
	for index: int in range(scope_ids.size() - 1, 0, -1):
		var scope: Dictionary = _operations.projects.get_scope(str(scope_ids[index]))
		if target.get_headcount() < int(scope["min_staff"]) or skill < float(scope["target_skill"]) * float(_config["min_skill_share"]):
			continue
		if _operations.projects.get_effort_hours(target.vertical_id, str(scope_ids[index])) <= max_hours:
			return scope_ids[index]
	return scope_ids[0]


## Every policy has its own habits for each phase of development.
func _choose_way_of_working(target: CompanyData, project: ProjectData, policy: Dictionary) -> void:
	if _operations.projects.points.has_open_choice(project):
		var phase_id: String = _operations.projects.points.get_phase(project)["phase_id"]
		_operations.choose_stage_option(str(policy["stage_choices"][phase_id]), target)


## Starts at most one campaign a day once the product is nearly finished.
func _promote(target: CompanyData, project: ProjectData, policy: Dictionary) -> void:
	if project.progress_pct < float(_config["promote_from_progress_pct"]):
		return
	var budget: float = (target.cash - get_reserve(target)) * float(_config["campaign_budget_share"])
	for campaign_id: String in policy["campaigns"]:
		if project.campaigns_run.has(campaign_id):
			continue
		if _operations.projects.get_campaign_cost(project, campaign_id) <= budget:
			_operations.run_campaign(project.project_id, campaign_id, target)
			return


func _is_ready(target: CompanyData, project: ProjectData, policy: Dictionary) -> bool:
	var polish: float = project.polish_hours / project.effort_hours
	# Nobody polishes forever, whatever the calendar or the bug tracker say.
	if polish >= float(policy["polish_share"]) + float(_config["max_extra_polish_share"]):
		return true
	if polish < float(policy["polish_share"]):
		return false
	if project.bug_points / project.effort_hours * 100.0 > float(policy["max_bug_density"]):
		return false
	return not bool(policy["waits_for_calendar"]) or _operations.get_current_collisions(target).is_empty()


func _needs_researcher(target: CompanyData) -> bool:
	var researchers: int = target.get_headcount() - _count_builders(target)
	return researchers < floori(target.get_headcount() / float(_config["staff_per_researcher"]))


func _count_builders(target: CompanyData) -> int:
	var count: int = 0
	for employee: EmployeeData in target.employees:
		count += 0 if employee.role_id == str(_config["researcher_role_id"]) else 1
	for department: DepartmentData in target.departments:
		count += 0 if department.role_id == str(_config["researcher_role_id"]) else department.headcount
	return count


## How well the skills of a candidate match the average product of this vertical.
func _get_usefulness(target: CompanyData, candidate: EmployeeData) -> float:
	if candidate.role_id == str(_config["researcher_role_id"]):
		return 100.0
	return _get_skill_usefulness(target, candidate.skills)


func _get_skill_usefulness(target: CompanyData, skills: Dictionary) -> float:
	var probe: ProjectData = ProjectData.new()
	for slider_id: String in _operations.projects.get_slider_ids(target.vertical_id):
		probe.slider_values[slider_id] = 1.0
	return _operations.projects.get_contribution(probe, skills)


func _create_name(vertical_id: String) -> String:
	var first_words: Array = _config["product_first_words"]
	var second_words: Array = _config["product_second_words"][vertical_id]
	return "%s %s" % [
		first_words[_rng.randi_range(0, first_words.size() - 1)], second_words[_rng.randi_range(0, second_words.size() - 1)]
	]
