class_name StoryConditions
extends RefCounted
## Answers the "when" conditions of data/missions.json and data/chat. Only reads the game.
## A condition is an object, and everything in it must be true. An empty one always is.

const ALL_KEYS: Array[String] = [
	"at_least", "at_most", "flag", "not_flag", "at_location", "trust", "mission_done", "conversation_done", "help", "any", "not",
]
## Numbers that describe the game right now. Every career counter can be used the same way.
const FACTS: Array[String] = [
	"day", "hour", "personal_cash", "reputation", "stress", "energy", "burned_out", "computer", "contracts_active",
	"work_hours", "rest_hours", "companies", "lowest_company_cash", "offices", "desks", "employees", "rooms", "work_areas",
	"break_areas", "pinned_people", "projects", "product_points", "stage_choices", "products_finished", "group", "mission_active",
]
const CAREER_STATS: Array[String] = [
	"contracts_completed", "freelance_income", "outstanding_contracts", "hardware_bought", "trips_taken", "companies_founded",
	"people_hired", "products_launched", "great_launches", "awards_won", "holdings_chartered", "buildings_bought",
	"autopilots_enabled", "company_techs", "patents_filed", "funding_rounds", "ipos_done", "rivals_acquired",
	"people_met", "contacts_saved", "street_hires", "events_attended",
]
const STAT_WORK_MINUTES: String = "work_minutes"
const STAT_REST_MINUTES: String = "rest_minutes"
const MINUTES_PER_HOUR: float = 60.0

var _session: GameSession
var _missions: MissionEngine
var _chat: ChatEngine


func _init(session: GameSession, missions: MissionEngine, chat: ChatEngine) -> void:
	_session = session
	_missions = missions
	_chat = chat


func is_met(condition: Dictionary) -> bool:
	for key: String in condition:
		if not _is_part_met(key, condition[key]):
			return false
	return true


func _is_part_met(key: String, value: Variant) -> bool:
	match key:
		"at_least":
			for fact: String in value as Dictionary:
				if get_fact(fact) < float(value[fact]):
					return false
			return true
		"at_most":
			for fact: String in value as Dictionary:
				if get_fact(fact) > float(value[fact]):
					return false
			return true
		"flag":
			return _session.founder.has_flag(str(value))
		"not_flag":
			return not _session.founder.has_flag(str(value))
		"at_location":
			return _session.travel.location_id == str(value)
		"trust":
			for npc_id: String in value as Dictionary:
				if _session.get_trust(npc_id) < int(value[npc_id]):
					return false
			return true
		"mission_done":
			return _missions.is_finished(str(value))
		"conversation_done":
			return _chat.is_conversation_finished(str(value))
		"help":
			return _missions.is_help_on == bool(value)
		"any":
			for option: Dictionary in value as Array:
				if is_met(option):
					return true
			return false
		"not":
			return not is_met(value as Dictionary)
	# A typo must never hand out a reward. StoryValidator reports it.
	return false


func get_fact(fact: String) -> float:
	var founder: FounderData = _session.founder
	match fact:
		"day":
			return _session.get_day_number()
		"hour":
			return GameState.world_clock.hour
		"personal_cash":
			return founder.personal_cash
		"reputation":
			return founder.reputation
		"stress":
			return founder.stress
		"energy":
			return founder.energy
		"burned_out":
			return float(founder.is_burned_out())
		"computer":
			return float(AccessRules.has_computer(founder))
		"contracts_active":
			return float(_session.freelance.active_contract != null)
		"work_hours":
			return founder.get_stat(STAT_WORK_MINUTES) / MINUTES_PER_HOUR
		"rest_hours":
			return founder.get_stat(STAT_REST_MINUTES) / MINUTES_PER_HOUR
		"companies":
			return GameState.holding.companies.size()
		"group":
			return float(GameState.holding.is_chartered())
		"mission_active":
			return float(_missions.has_active())
		"rooms", "work_areas", "break_areas":
			return _count_in_offices(fact)
	if FACTS.has(fact):
		return _sum_companies(fact)
	return founder.get_stat(fact)


func _sum_companies(fact: String) -> float:
	var companies: Array[CompanyData] = GameState.holding.companies
	if fact == "lowest_company_cash":
		var lowest: float = 0.0
		for company: CompanyData in companies:
			lowest = minf(lowest, company.cash)
		return lowest
	var total: float = 0.0
	for company: CompanyData in companies:
		match fact:
			"offices":
				total += company.assigned_floors.size()
			"desks":
				total += _session.operations.get_workstation_count(company)
			"employees":
				total += company.get_headcount()
			"pinned_people":
				total += _count_pinned(company)
			_:
				total += _sum_projects(company.active_projects, fact) + _sum_projects(company.launched_products, fact)
	return total


func _sum_projects(projects: Array[ProjectData], fact: String) -> float:
	var total: float = 0.0
	for project: ProjectData in projects:
		match fact:
			"projects":
				total += 1.0
			"stage_choices":
				total += project.stage_choices.size()
			"products_finished":
				total += float(project.is_launched or project.stage != ProjectData.Stage.DEVELOPMENT)
			"product_points":
				for amount: float in project.points.values():
					total += amount
	return total


func _count_pinned(company: CompanyData) -> int:
	var count: int = 0
	for employee: EmployeeData in company.employees:
		count += int(not employee.area_id.is_empty())
	for department: DepartmentData in company.departments:
		count += department.headcount if not department.area_type_id.is_empty() else 0
	return count


func _count_in_offices(fact: String) -> int:
	var count: int = 0
	for company: CompanyData in GameState.holding.companies:
		for office: FloorOffice in _session.operations.offices.get_company_offices(company):
			if fact == "rooms":
				count += office.plan.count_closed_rooms()
				continue
			for report: AreaReport in office.reports:
				var is_rest: bool = report.get_job() == AreaEngine.JOB_REST
				if fact == "break_areas":
					count += int(is_rest and report.is_complete())
				else:
					count += int(not is_rest)
	return count
