class_name DebugCommands
extends RefCounted
## Shortcuts for playtesting. They change the running session directly and skip every rule.

const REASON: String = "debug"
const FULL: float = 100.0

## While true, energy and focus stay full and stress stays at zero.
var holds_vitals: bool = false

var _config: Dictionary


func _init() -> void:
	_config = DataLoader.get_catalog("debug_menu")
	EventBus.minute_passed.connect(_on_minute_passed)


func get_config() -> Dictionary:
	return _config


func add_personal_cash(amount: float) -> void:
	GameSession.current.change_cash(amount, REASON)


func add_company_cash(amount: float) -> void:
	var company: CompanyData = GameSession.current.operations.company
	if company != null:
		GameState.apply_cash_delta(company.company_id, amount, REASON)


## Full energy and focus, no stress, and an end to any burnout.
func restore_vitals() -> void:
	var founder: FounderData = GameSession.current.founder
	founder.burnout_minutes_left = 0
	founder.set_vitals(FULL, FULL, 0.0)
	EventBus.founder_vitals_changed.emit(founder.energy, founder.focus, founder.stress)


func set_holds_vitals(is_on: bool) -> void:
	holds_vitals = is_on
	if is_on:
		restore_vitals()


func raise_skills() -> void:
	var founder: FounderData = GameSession.current.founder
	for skill_id: String in founder.skills:
		founder.set_skill(skill_id, founder.get_skill(skill_id) + int(_config["skill_levels"]))


func add_perk_points() -> void:
	GameSession.current.founder.perk_points += int(_config["perk_points"])


## Raises the standing of the founder and of the company.
func add_reputation() -> void:
	var session: GameSession = GameSession.current
	session.founder_engine.change_reputation(float(_config["reputation"]))
	session.operations.change_reputation(float(_config["reputation"]))


## Delivers the accepted contract at once.
func finish_contract() -> void:
	var contract: FreelanceContract = GameSession.current.freelance.active_contract
	if contract == null:
		return
	contract.progress_hours = contract.effort_hours
	contract.weighted_quality = contract.effort_hours * float(_config["contract_quality"])
	GameSession.current.complete_contract()


func finish_project() -> void:
	GameSession.current.operations.rush_project(float(_config["rush_effort_mult"]))


## Works until the next stage of development begins, at the skill level of the founder.
func finish_stage() -> void:
	var operations: CompanyOperations = GameSession.current.operations
	var project: ProjectData = operations.get_active_project()
	if project == null or project.stage != ProjectData.Stage.DEVELOPMENT:
		return
	var phase_index: int = operations.projects.points.get_phase_index(project)
	while operations.projects.points.get_phase_index(project) == phase_index:
		operations.rush_project(float(_config["rush_step"]))


func add_bugs() -> void:
	var project: ProjectData = GameSession.current.operations.get_active_project()
	if project != null:
		project.set_bug_points(project.bug_points + float(_config["bugs"]))


func fix_bugs() -> void:
	var project: ProjectData = GameSession.current.operations.get_active_project()
	if project != null:
		project.set_bug_points(0.0)


func add_hype() -> void:
	var project: ProjectData = GameSession.current.operations.get_active_project()
	if project != null:
		project.hype = minf(project.hype + float(_config["hype"]), FULL)


## Simulates the hours at once. The founder stays fresh, everything else happens as usual.
func skip_hours(hours: int) -> void:
	var held_before: bool = holds_vitals
	set_holds_vitals(true)
	SimulationClock.advance_minutes(hours * int(FounderEngine.MINUTES_PER_HOUR))
	holds_vitals = held_before


## Jumps to the next awards evening, right when the doors open.
func skip_to_awards() -> void:
	var operations: CompanyOperations = GameSession.current.operations
	var clock: WorldClockState = GameState.world_clock
	var hall: Dictionary = DataLoader.find_entry("locations", "locations", "event_id", operations.awards.get_event_id())
	var calendar: Dictionary = DataLoader.get_section("simulation_config", "clock")
	skip_hours(1)
	for _hour: int in range(
		int(calendar["hours_per_day"]) * int(calendar["days_per_month"]) * int(calendar["months_per_year"])
	):
		if operations.is_event_active(operations.awards.get_event_id()) and clock.hour == int(hall["open_hour"]):
			return
		skip_hours(1)


func _on_minute_passed(_total_minutes: int) -> void:
	if holds_vitals and GameSession.current != null:
		var founder: FounderData = GameSession.current.founder
		founder.burnout_minutes_left = 0
		founder.set_vitals(FULL, FULL, 0.0)


## One break area on every floor of the managed company that lacks one.
func build_break_areas() -> void:
	var offices: OfficeOperations = GameSession.current.operations.offices
	for office: FloorOffice in offices.get_company_offices(GameSession.current.operations.company):
		if not offices.has_enough_rest(office):
			offices.order_break_area(office.building.building_id, office.slot.floor_index)


## Everybody wants a break at the next opportunity.
func tire_staff() -> void:
	for routine: RoutineData in _get_routines():
		for need_id: String in routine.needs:
			routine.needs[need_id] = float(_config["tired_need"])
		routine.booked_minutes = 0.0


## What weeks without a break do.
func wear_staff_out() -> void:
	for routine: RoutineData in _get_routines():
		routine.strain = float(_config["worn_out_strain"])


func refresh_staff() -> void:
	for routine: RoutineData in _get_routines():
		routine.strain = 0.0
		for need_id: String in routine.needs:
			routine.needs[need_id] = FULL


## From now on a missing break area counts.
func end_grace() -> void:
	for slot: FloorSlot in GameSession.current.operations.get_company_slots():
		# Zero would mean that it has not started yet.
		slot.rest_grace_until_day = -1


func _get_routines() -> Array[RoutineData]:
	var operations: CompanyOperations = GameSession.current.operations
	var routines: Array[RoutineData] = []
	for employee: EmployeeData in operations.company.employees:
		routines.append(employee.routine)
	for slot: FloorSlot in operations.get_company_slots():
		routines.append(slot.crowd)
	return routines


## Every founder perk at once, whatever it costs.
func unlock_all_perks() -> void:
	var session: GameSession = GameSession.current
	for node: Dictionary in session.research.get_player_nodes():
		session.founder.perk_points += int(node["cost"])
		session.unlock_perk(str(node["id"]))


func add_research_points() -> void:
	var company: CompanyData = GameSession.current.operations.company
	if company != null:
		company.research_points += float(_config["research_points"])


func add_group_cash(amount: float) -> void:
	if GameState.holding.is_chartered():
		GameState.apply_cash_delta(GameState.HOLDING_ENTITY_ID, amount, REASON)


func add_group_research_points() -> void:
	GameState.holding.research_points += float(_config["research_points"])


## Regulators forget every deal of the group.
func clear_antitrust_risk() -> void:
	GameSession.current.operations.market.antitrust_risk = 0.0


## Every rival loses a part of its value, which makes stakes and takeovers cheaper.
func crash_rivals() -> void:
	var rival_ai: RivalAIEngine = GameSession.current.operations.market.rival_ai
	for rival: Dictionary in rival_ai.get_active_rivals():
		rival_ai.change_valuation_pct(rival, -float(_config["rival_crash_pct"]))


## New faces on both job markets.
func refresh_applicants() -> void:
	GameSession.current.operations.refresh_applicants()


## Puts the cheapest computer on the home desk without a trip to the shop.
func give_computer() -> void:
	var founder: FounderData = GameSession.current.founder
	var item: Dictionary = DataLoader.find_entry(
		"parody_registry", "hardware_items", "item_id", str(_config["computer_item_id"])
	)
	founder.installed_hardware[item["category"]] = item["item_id"]


## Leaves the running mission behind as if it was done, with its reward.
func finish_mission() -> void:
	GameSession.current.story.finish_mission()


func set_help(is_on: bool) -> void:
	GameSession.current.story.set_help(is_on)


## Adds everybody who has a chat, without meeting them.
func add_all_contacts() -> void:
	var session: GameSession = GameSession.current
	for contact: Dictionary in session.story.chat.get_all_contacts():
		session.story.chat.add_contact(str(contact["contact_id"]), session.get_day_number())
