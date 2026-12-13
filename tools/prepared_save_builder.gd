class_name PreparedSaveBuilder
extends RefCounted
## Plays a whole group into existence through the normal game rules and saves it for playtests.
## Run tools/create_prepared_save.gd after the save format changed in an incompatible way.

const PATH: String = "res://prepared_saves/advanced_group.save"
const STUDIOS: String = "bldg_creative_studios"
const LOFT: String = "bldg_starter_loft"
const DATACENTER: String = "bldg_grid_datacenter"
const TOWER: String = "bldg_silicon_tower"
const HQ_FLOOR: int = 3
const MINUTES_PER_DAY: int = 1440
## Who every company starts with. The areas of its office are made for these people.
const TEAMS: Dictionary = {
	"games": ["software_engineer", "software_engineer", "systems_architect", "software_engineer", "product_designer", "product_designer", "producer", "producer"],
	"saas": ["software_engineer", "software_engineer", "systems_architect", "product_designer", "product_designer", "data_scientist", "researcher"],
	"cloud": ["systems_architect", "systems_architect", "software_engineer", "software_engineer", "software_engineer"],
	"data": ["data_scientist", "data_scientist", "software_engineer", "product_designer"],
	"ai": ["data_scientist", "data_scientist", "software_engineer", "software_engineer", "product_designer"],
}
## Simple offices: a row of desks and a break area, which the player finds gone.
const PLAIN_OFFICES: Dictionary = {"data": LOFT, "ai": TOWER}
const RANDOM_SEED: int = 2025

var problems: Array[String] = []

var _session: GameSession
var _ops: CompanyOperations
var _group: GroupOperations
var _designer: PreparedOfficeDesigner


func build() -> bool:
	SimulationClock.stop()
	_session = GameSession.start_new("Alex Paper", "garage_hacker", {}, RANDOM_SEED)
	_ops = _session.operations
	_group = _ops.group
	_designer = PreparedOfficeDesigner.new(_ops)
	_session.founder.personal_cash = 40000000.0
	DebugCommands.new().unlock_all_perks()
	_found_group()
	_hire_executives()
	_research()
	_play()
	_prepare_playtest()
	problems.append_array(_designer.problems)
	return problems.is_empty()


func _found_group() -> void:
	for entry: Array in [
		["Pixel Drama Studio", "games"], ["Spreadsheet Feelings", "saas"], ["Cirrus Basement", "cloud"],
		["Suspicious Metrics", "data"], ["Confident Parrot Labs", "ai"],
	]:
		_expect(_ops.found_company(str(entry[0]), str(entry[1]), 500000.0), "found %s" % entry[0])
	_expect(_group.charter_holding("Definitely Fine Group"), "charter")
	_expect(_group.invest(20000000.0), "invest")
	_expect(_group.buy_building(STUDIOS), "buy the studios")
	_expect(_group.rename_building(STUDIOS, "Fine House"), "name the building")
	_expect(_group.open_hq(STUDIOS, HQ_FLOOR), "headquarters")
	_expect(_group.assign_floor(STUDIOS, 0, _company("games")), "floor for games")
	_expect(_group.assign_floor(STUDIOS, 1, _company("saas")), "floor for saas")
	_expect(_group.sublease_floor(STUDIOS, 2), "sublease")
	_expect(_ops.rent_floor(DATACENTER, 0, _company("cloud")), "floor for cloud")
	_expect(_ops.rent_floor(LOFT, 0, _company("data")), "floor for data")
	_expect(_ops.rent_floor(TOWER, 0, _company("ai")), "floor for ai")
	_designer.furnish(STUDIOS, HQ_FLOOR, PreparedOfficeDesigner.HEADQUARTERS)
	_group.set_rnd_budget(100000.0)
	for vertical_id: String in TEAMS:
		_group.inject_capital(_company(vertical_id), 500000.0)
	_designer.furnish(STUDIOS, 0, PreparedOfficeDesigner.GAMES_STUDIO)
	_designer.furnish(STUDIOS, 1, PreparedOfficeDesigner.SAAS_STUDIO)
	_designer.furnish(DATACENTER, 0, PreparedOfficeDesigner.DATACENTER_OFFICE)
	for vertical_id: String in PLAIN_OFFICES:
		for index: int in (TEAMS[vertical_id] as Array).size():
			@warning_ignore("integer_division")
			var cell: Vector2i = Vector2i(index % 4 * 2, 3 + index / 4 * 3)
			_expect(_ops.place_item(PLAIN_OFFICES[vertical_id], 0, "desk_basic", cell, 0), "desk in %s" % vertical_id)
		_expect(_ops.offices.build_break_area(PLAIN_OFFICES[vertical_id], 0), "break area in %s" % vertical_id)
	for vertical_id: String in TEAMS:
		for role_id: String in TEAMS[vertical_id]:
			_hire(_company(vertical_id), role_id)


## The best of a few rounds of applicants for the job.
func _hire(company: CompanyData, role_id: String) -> void:
	var skill_id: String = _ops.staff.get_role(role_id)["primary_skill"]
	for _round: int in 40:
		var best: EmployeeData = null
		for candidate: EmployeeData in _ops.staff.candidates:
			if candidate.role_id == role_id and (best == null or float(candidate.skills[skill_id]) > float(best.skills[skill_id])):
				best = candidate
		if best != null:
			_expect(_ops.hire(best.employee_id, company), "hire a %s for %s" % [role_id, company.vertical_id])
			_ops.refresh_applicants()
			return
		_ops.refresh_applicants()
	_expect(false, "find a %s" % role_id)


## Games and SaaS run themselves. The chair of the lawyer stays free for the player to fill.
func _hire_executives() -> void:
	for vertical_id: String in ["games", "saas"]:
		var company: CompanyData = _company(vertical_id)
		_expect(_group.hire_executive(_find_executive(ExecutiveEngine.ROLE_CEO), company), "CEO")
		_expect(_group.set_autopilot(company, true), "autopilot")
		_group.set_policy(company, "QUALITY_FIRST" if vertical_id == "games" else "PROFIT_MAX")
	_expect(_group.hire_executive(_find_executive(ExecutiveEngine.ROLE_CFO)), "CFO")


func _find_executive(role_id: String) -> String:
	for _attempt: int in 300:
		for candidate: EmployeeData in _group.executives.candidates:
			if candidate.role_id == role_id:
				return candidate.employee_id
		_ops.refresh_applicants()
	return ""


## One of every license, so patents, open source and secrets can be compared.
func _research() -> void:
	for vertical_id: String in ["games", "cloud", "data", "ai"]:
		var company: CompanyData = _company(vertical_id)
		company.research_points += 20000.0
		var nodes: Array[Dictionary] = _session.research.get_company_nodes(vertical_id)
		for index: int in 2:
			var tech_id: String = nodes[index]["id"]
			var modes: Array[String] = _session.research.get_license_modes(company, tech_id, GameState.rivals)
			var mode: String = modes[-1] if vertical_id in ["cloud", "ai"] else modes[mini(index, modes.size() - 1)]
			_expect(_group.unlock_company_tech(tech_id, mode, company), "research %s" % tech_id)


## Ten months in which the founder launches a product for every company without a CEO.
func _play() -> void:
	for vertical_id: String in ["cloud", "data", "ai"]:
		var company: CompanyData = _company(vertical_id)
		_expect(_ops.start_project(_create_draft(company), company), "start in %s" % vertical_id)
	for day: int in 300:
		SimulationClock.advance_minutes(MINUTES_PER_DAY)
		for company: CompanyData in GameState.holding.companies:
			if company.cash < 400000.0:
				_group.inject_capital(company, 400000.0)
			var project: ProjectData = _ops.get_active_project(company)
			if not company.autopilot_enabled and project != null and project.stage == ProjectData.Stage.POLISH:
				_expect(_ops.launch_project(project.project_id, company), "launch in %s" % company.vertical_id)
	_expect(GameState.holding.companies.size() == 5, "every company survives")


func _create_draft(company: CompanyData) -> Dictionary:
	var draft: Dictionary = _ops.projects.create_draft(company.vertical_id)
	draft["name"] = {
		"cloud": "Somebody Else's Computer", "data": "Guess Who Clicked", "ai": "Almost Certainly True",
	}[company.vertical_id]
	return draft


## Leaves something to do at once: a product to launch, one in development, points and money.
func _prepare_playtest() -> void:
	var cloud: CompanyData = _company("cloud")
	var data: CompanyData = _company("data")
	var cloud_draft: Dictionary = _create_draft(cloud)
	cloud_draft["name"] = "Nine Nines Hosting"
	_expect(_ops.start_project(cloud_draft, cloud), "second cloud product")
	_ops.manage_company(cloud.company_id)
	DebugCommands.new().finish_project()
	var data_draft: Dictionary = _create_draft(data)
	data_draft["name"] = "Guess Who Clicked Twice"
	_expect(_ops.start_project(data_draft, data), "second data product")
	for company: CompanyData in GameState.holding.companies:
		company.research_points += 3000.0
		company.cash = maxf(company.cash, 1000000.0)
	GameState.holding.cash = maxf(GameState.holding.cash, 15000000.0)
	GameState.holding.research_points += 10000.0
	_session.founder.personal_cash = 5000000.0
	DebugCommands.new().restore_vitals()
	while GameState.world_clock.hour != 10:
		SimulationClock.advance_minutes(60)
	_ops.refresh_applicants()
	# Two floors are left for the player: one to design, one to see people wear out.
	for vertical_id: String in PLAIN_OFFICES:
		_designer.remove_break_area(PLAIN_OFFICES[vertical_id], 0)
	_find_executive(ExecutiveEngine.ROLE_LEGAL)
	_ops.manage_company(cloud.company_id)


func _company(vertical_id: String) -> CompanyData:
	for company: CompanyData in GameState.holding.companies:
		if company.vertical_id == vertical_id:
			return company
	return null


func _expect(is_ok: bool, step: String) -> void:
	if not is_ok:
		problems.append(step)
