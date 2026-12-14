class_name GameSession
extends RefCounted
## One playthrough. Connects the simulation engines to the clock and broadcasts through EventBus.
## The world and the UI change the game only through this class.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_day_number", "activity"]

const FOUNDER_ENTITY_ID: String = "founder"
const SEVERITY_INFO: String = "info"
const SEVERITY_SUCCESS: String = "success"
const SEVERITY_WARNING: String = "warning"
const SEVERITY_DANGER: String = "danger"

## The running playthrough, or null before a founder exists.
static var current: GameSession

var founder: FounderData
var founder_engine: FounderEngine
var research: ResearchEngine
var freelance: FreelanceEngine
var operations: CompanyOperations
var travel: TravelEngine
## Contacts, messages and the missions of the tutor.
var story: StoryOperations
## The residents of the city and the contacts of the founder.
var people: PeopleEngine
## Meetings of the communities.
var communities: CommunityEngine
## The books of every day.
var reports: DayReportEngine
## The conversation in progress, or null.
var dialogue: DialogueEngine
## The activity in progress, or null while the founder is free.
var activity: ActivityData
var effects: EffectSet = EffectSet.new()

var _config: Dictionary
var _routine: Dictionary
var _minutes_per_day: int = 0
var _day_number: int = 1


## Starts a new game and makes it the current session. Appearance slots override the defaults.
static func start_new(founder_name: String, background_id: String, appearance: Dictionary, random_seed: int) -> GameSession:
	_create(founder_name, background_id, appearance, random_seed)
	current.story.begin()
	return current


static func _create(founder_name: String, background_id: String, appearance: Dictionary, random_seed: int) -> GameSession:
	if current != null:
		current._disconnect_clock()
	GameState.start_new_game(founder_name, background_id)
	GameState.founder.appearance.merge(appearance, true)
	current = GameSession.new(random_seed)
	return current


## Everything needed to continue this game later, as plain data.
func capture_state() -> Dictionary:
	var buildings: Dictionary = {}
	for building: BuildingData in GameState.real_estate.buildings.values():
		var floors: Array = []
		for slot: FloorSlot in building.floors:
			floors.append(SaveCodec.capture(slot))
		buildings[building.building_id] = {"building": SaveCodec.capture(building), "floors": floors}
	var engines: Dictionary = {}
	var saved_engines: Dictionary = _get_saved_engines()
	for engine_id: String in saved_engines:
		engines[engine_id] = SaveCodec.capture(saved_engines[engine_id] as Object)
	return {
		"founder": SaveCodec.capture(GameState.founder),
		"holding": SaveCodec.capture(GameState.holding),
		"world_clock": SaveCodec.capture(GameState.world_clock),
		"stock_market": SaveCodec.capture(GameState.stock_market),
		"rivals": SaveCodec.capture(GameState.rivals),
		"buildings": buildings,
		"engines": engines,
	}


## Continues a captured game and makes it the current session. A fresh game is built from the
## catalogs first, so content added after the save was made is present too.
static func restore_state(state: Dictionary) -> GameSession:
	var saved_founder: Dictionary = state["founder"]
	var session: GameSession = _create(str(saved_founder["founder_name"]), str(saved_founder["background_id"]), {}, 0)
	SaveCodec.restore(GameState.founder, saved_founder)
	SaveCodec.restore(GameState.holding, state["holding"])
	SaveCodec.restore(GameState.world_clock, state["world_clock"])
	SaveCodec.restore(GameState.stock_market, state.get("stock_market", {}))
	var fresh_rivals: Dictionary = GameState.rivals.rivals
	SaveCodec.restore(GameState.rivals, state.get("rivals", {}))
	for rival_id: String in fresh_rivals:
		var rival: Dictionary = fresh_rivals[rival_id]
		rival.merge(GameState.rivals.rivals.get(rival_id, {}), true)
		GameState.rivals.rivals[rival_id] = rival
	var buildings: Dictionary = state["buildings"]
	for building_id: String in buildings:
		var building: BuildingData = GameState.real_estate.get_building(building_id)
		if building == null:
			continue
		SaveCodec.restore(building, buildings[building_id]["building"])
		var floors: Array = buildings[building_id]["floors"]
		for index: int in mini(floors.size(), building.floors.size()):
			SaveCodec.restore(building.floors[index], floors[index])
	var engines: Dictionary = state["engines"]
	var saved_engines: Dictionary = session._get_saved_engines()
	for engine_id: String in saved_engines:
		SaveCodec.restore(saved_engines[engine_id] as Object, engines.get(engine_id, {}))
	# Saves from before the stock market existed carry no tickers.
	session.operations.market.sync_listings()
	session.rebuild_effects()
	session.operations.relink_projects()
	session.operations.offices.reset()
	session.story.after_load()
	return session


func _get_saved_engines() -> Dictionary:
	return {
		"session": self, "research": research, "freelance": freelance, "operations": operations,
		"real_estate": operations.real_estate, "staff": operations.staff, "projects": operations.projects,
		"press": operations.press, "calendar": operations.calendar, "awards": operations.awards,
		"executives": operations.group.executives, "autopilot": operations.group.autopilot,
		"market": operations.market, "stock": operations.market.stock, "rival_ai": operations.market.rival_ai,
		"story": story, "chat": story.chat, "missions": story.missions, "people": people, "communities": communities,
		"reports": reports,
	}


static func end_current() -> void:
	if current != null:
		current._disconnect_clock()
		current = null


func _init(random_seed: int) -> void:
	founder = GameState.founder
	_config = DataLoader.get_section("simulation_config", "founder")
	_routine = DataLoader.get_section("company_rules", "routine")
	var clock_config: Dictionary = DataLoader.get_section("simulation_config", "clock")
	_minutes_per_day = int(clock_config["minutes_per_hour"]) * int(clock_config["hours_per_day"])
	founder_engine = FounderEngine.new(
		founder, _config, DataLoader.get_entries("milestones", "milestones"), _minutes_per_day
	)
	research = ResearchEngine.new(
		DataLoader.get_catalog("research_trees"), DataLoader.get_catalog("group_rules"), random_seed + 8
	)
	freelance = FreelanceEngine.new(DataLoader.get_catalog("freelance_contracts"), random_seed)
	for npc: Dictionary in DataLoader.get_entries("npcs", "npcs"):
		GameState.world_clock.npc_trust[npc["npc_id"]] = int(npc["starting_trust"])
	people = PeopleEngine.new(self)
	communities = CommunityEngine.new(self)
	rebuild_effects()
	_refresh_contract_board()
	EventBus.minute_passed.connect(_on_minute_passed)
	EventBus.day_passed.connect(_on_day_passed)
	# Connected last, so that the day number is already up to date when the company is simulated.
	operations = CompanyOperations.new(self, random_seed)
	travel = TravelEngine.new(self)
	story = StoryOperations.new(self)
	# Closes the books after everybody else has moved the money of the day.
	reports = DayReportEngine.new(self)


func get_day_number() -> int:
	return _day_number


# --- Money -----------------------------------------------------------------------------------


func change_cash(delta: float, reason: String) -> void:
	founder.personal_cash += delta
	EventBus.cash_changed.emit(FOUNDER_ENTITY_ID, founder.personal_cash, delta, reason)


func can_afford(price: float) -> bool:
	return founder.personal_cash >= price


# --- Activities ------------------------------------------------------------------------------


## Returns why work on a contract or on the company project cannot start, or an empty string.
func get_work_blocker(target: String = ActivityData.TARGET_CONTRACT) -> String:
	if founder.is_burned_out():
		return "You are burned out. Rest until it passes."
	if target == ActivityData.TARGET_PROJECT:
		if operations.get_active_project() == null:
			return "Start a project first, at the company's office terminal or at a computer."
	elif freelance.active_contract == null:
		return "Accept a contract first, at a computer."
	if not founder_engine.can_work():
		return "You are too tired to work. Sleep or take a break."
	return ""


func start_work(workspace_id: String, minutes: int, target: String = ActivityData.TARGET_CONTRACT) -> bool:
	if activity != null or not get_work_blocker(target).is_empty() or not get_workspace_blocker(workspace_id).is_empty():
		return false
	var workspace: Dictionary = DataLoader.find_entry("locations", "workspaces", "workspace_id", workspace_id)
	var cost: float = get_workspace_cost(workspace, minutes)
	if not can_afford(cost):
		return false
	if cost > 0.0:
		change_cash(-cost, "coworking_fee")
	activity = ActivityData.create(ActivityData.WORK, minutes, workspace)
	activity.target = target
	return true


func get_workspace_cost(workspace: Dictionary, minutes: int) -> float:
	return float(workspace["cost_per_hour"]) * minutes / FounderEngine.MINUTES_PER_HOUR


func start_sleep(minutes: int) -> bool:
	return _start_activity(ActivityData.SLEEP, minutes)


func start_relax(minutes: int) -> bool:
	return _start_activity(ActivityData.RELAX, minutes)


## Returns why nobody can work at this place, or an empty string. Work at home needs a computer.
func get_workspace_blocker(workspace_id: String) -> String:
	return AccessRules.get_workspace_blocker(
		founder, DataLoader.find_entry("locations", "workspaces", "workspace_id", workspace_id)
	)


## The routine is lived at home, so it needs whatever the desk there needs.
func get_routine_blocker() -> String:
	return get_workspace_blocker(str(_routine["workspace_id"]))


## Lives whole days by the clock: working, resting and sleeping without further decisions.
func start_routine(days: int) -> bool:
	if not get_routine_blocker().is_empty() or not _start_activity(ActivityData.ROUTINE, days * _minutes_per_day):
		return false
	activity.workspace = DataLoader.find_entry("locations", "workspaces", "workspace_id", str(_routine["workspace_id"]))
	return true


## Hands control back when something happened that the founder should decide about.
func interrupt_routine() -> void:
	if activity != null and activity.kind == ActivityData.ROUTINE:
		activity = null


func stop_activity() -> void:
	activity = null


## Minutes from now until the configured wake-up hour, at least min_sleep_minutes.
func get_minutes_until_wake() -> int:
	var clock: WorldClockState = GameState.world_clock
	@warning_ignore("integer_division")
	var minutes_per_hour: int = _minutes_per_day / int(
		DataLoader.get_section("simulation_config", "clock")["hours_per_day"]
	)
	var now: int = clock.hour * minutes_per_hour + clock.minute
	var remaining: int = posmod(int(_config["wake_hour"]) * minutes_per_hour - now, _minutes_per_day)
	return remaining if remaining >= int(_config["min_sleep_minutes"]) else remaining + _minutes_per_day


# --- Travel ----------------------------------------------------------------------------------


## Pays the fare and lets the time of the trip pass. The world moves the founder afterwards.
func travel_to(mode_id: String, destination_id: String) -> bool:
	var destination: Dictionary = travel.get_destination(mode_id, destination_id)
	if not travel.get_blocker(mode_id, destination).is_empty():
		return false
	var minutes: int = travel.get_minutes(mode_id, destination)
	change_cash(-travel.get_cost(mode_id, destination), "travel")
	SimulationClock.advance_minutes(minutes)
	founder.add_stat("trips_taken", 1.0)
	return true


# --- Freelance contracts ---------------------------------------------------------------------


func accept_contract(contract_id: String) -> bool:
	if not freelance.accept(contract_id, GameState.world_clock.total_minutes, _minutes_per_day):
		return false
	EventBus.project_started.emit(FOUNDER_ENTITY_ID, contract_id)
	post_alert(SEVERITY_INFO, "Contract accepted", freelance.active_contract.title)
	return true


func abandon_contract() -> void:
	if freelance.active_contract != null:
		_fail_contract("Contract abandoned")


## Hours left until the active contract is due.
func get_hours_until_deadline() -> float:
	if freelance.active_contract == null:
		return 0.0
	return (freelance.active_contract.deadline_minute - GameState.world_clock.total_minutes) / FounderEngine.MINUTES_PER_HOUR


# --- Perks -----------------------------------------------------------------------------------


func unlock_perk(perk_id: String) -> bool:
	if not research.unlock_player_perk(founder, perk_id):
		return false
	rebuild_effects()
	EventBus.research_unlocked.emit(ResearchEngine.LAYER_PLAYER, FOUNDER_ENTITY_ID, perk_id, "")
	return true


# --- Shopping --------------------------------------------------------------------------------


func buy_consumable(item_id: String) -> bool:
	var item: Dictionary = DataLoader.find_entry("shops", "consumables", "item_id", item_id)
	if item.is_empty() or not can_afford(float(item["price"])):
		return false
	change_cash(-float(item["price"]), "consumable")
	_change_vitals(float(item["energy"]), float(item["focus"]), float(item["stress"]))
	return true


func has_hardware(item_id: String) -> bool:
	return founder.installed_hardware.values().has(item_id)


## Buys a computer or a part for it, replacing the one of the same category. Parts need a computer.
func buy_hardware(item_id: String) -> bool:
	var item: Dictionary = DataLoader.find_entry("parody_registry", "hardware_items", "item_id", item_id)
	if item.is_empty() or has_hardware(item_id) or not can_afford(float(item["price"])):
		return false
	if not AccessRules.get_hardware_blocker(founder, item).is_empty():
		return false
	change_cash(-float(item["price"]), "hardware")
	founder.installed_hardware[item["category"]] = item_id
	founder.add_stat("hardware_bought", 1.0)
	post_alert(SEVERITY_SUCCESS, "Hardware installed", str(item["name"]))
	collect_milestones()
	return true


# --- Dialogue --------------------------------------------------------------------------------


func start_dialogue(npc_id: String) -> bool:
	if dialogue != null or activity != null:
		return false
	var character: Dictionary = people.get_character(npc_id)
	if character.is_empty():
		return false
	var graph: Dictionary = {}
	if people.is_resident(npc_id):
		graph = people.create_dialogue(npc_id)
		people.meet(npc_id)
	else:
		graph = DataLoader.get_catalog("dialogues/%s" % character["dialogue_id"])
	dialogue = DialogueEngine.new(graph, founder, GameState.world_clock.npc_trust, _day_number)
	EventBus.dialogue_started.emit(dialogue.dialogue_id, npc_id)
	return true


func choose_dialogue_option(index: int) -> void:
	if dialogue == null:
		return
	var npc_id: String = dialogue.npc_id
	var chosen: Dictionary = dialogue.choose(index)
	apply_effects(npc_id, chosen)
	people.apply(npc_id, chosen)
	if dialogue != null and dialogue.is_finished():
		end_dialogue()


func end_dialogue() -> void:
	if dialogue == null:
		return
	var finished_id: String = dialogue.dialogue_id
	dialogue = null
	EventBus.dialogue_ended.emit(finished_id)


func get_trust(npc_id: String) -> int:
	return int(GameState.world_clock.npc_trust.get(npc_id, 0))


# --- Internals -------------------------------------------------------------------------------


func _start_activity(kind: String, minutes: int) -> bool:
	if activity != null or dialogue != null or minutes <= 0:
		return false
	activity = ActivityData.create(kind, minutes)
	return true


func _on_minute_passed(total_minutes: int) -> void:
	var kind: String = ActivityData.AWAKE if activity == null else activity.kind
	if kind == ActivityData.ROUTINE:
		kind = _get_routine_kind()
	var stress_mult: float = 1.0
	if kind == ActivityData.WORK:
		stress_mult = float(activity.workspace["stress_mult"])
		founder.add_stat(StoryConditions.STAT_WORK_MINUTES, 1.0)
	elif kind in [ActivityData.SLEEP, ActivityData.RELAX]:
		founder.add_stat(StoryConditions.STAT_REST_MINUTES, 1.0)
	if founder_engine.tick_minute(kind, effects, stress_mult):
		_announce_burnout()
	if activity != null:
		activity.elapsed_minutes += 1
		if kind == ActivityData.WORK:
			_tick_work()
		if activity != null and activity.is_finished():
			activity = null
	if freelance.is_overdue(total_minutes):
		_fail_contract("Deadline missed")
	EventBus.founder_vitals_changed.emit(founder.energy, founder.focus, founder.stress)


func _on_day_passed(_day: int, _month: int, _year: int) -> void:
	_day_number += 1
	change_cash(-float(_config["daily_living_cost"]), "living_costs")
	if founder.personal_cash < 0.0:
		post_alert(SEVERITY_WARNING, "You are in debt", "Unpaid bills are raising your stress.")
		_change_vitals(0.0, 0.0, float(_config["debt_daily_stress"]))
	_refresh_contract_board()


func _tick_work() -> void:
	var work_effects: EffectSet = _get_work_effects(activity.workspace)
	if activity.target == ActivityData.TARGET_PROJECT:
		_tick_project_work(work_effects)
		return
	var contract: FreelanceContract = freelance.active_contract
	var xp: float = freelance.work_minute(founder, work_effects, float(activity.workspace["speed_mult"]))
	grant_xp(contract.skill_id, xp)
	EventBus.project_progress_updated.emit(FOUNDER_ENTITY_ID, contract.contract_id, contract.get_progress_pct(), 0)
	if contract.is_finished():
		complete_contract()
	elif not founder_engine.can_work() and activity.kind == ActivityData.WORK:
		activity = null
		if not founder.is_burned_out():
			post_alert(SEVERITY_WARNING, "Work stopped", "You are too tired to continue.")


func _tick_project_work(work_effects: EffectSet) -> void:
	operations.founder_work_minute(work_effects, float(activity.workspace["speed_mult"]))
	if activity == null or activity.kind != ActivityData.WORK:
		return
	if operations.get_active_project() == null:
		activity = null
	elif not founder_engine.can_work():
		activity = null
		if not founder.is_burned_out():
			post_alert(SEVERITY_WARNING, "Work stopped", "You are too tired to continue.")


## What the founder does right now while living the routine. Company projects come first.
func _get_routine_kind() -> String:
	var hour: int = GameState.world_clock.hour
	if hour >= int(_routine["sleep_from_hour"]) or hour < int(_config["wake_hour"]):
		return ActivityData.SLEEP
	if hour >= int(_routine["work_from_hour"]) and hour < int(_routine["work_to_hour"]):
		for target: String in [ActivityData.TARGET_PROJECT, ActivityData.TARGET_CONTRACT] as Array[String]:
			if get_work_blocker(target).is_empty():
				activity.target = target
				return ActivityData.WORK
	return ActivityData.RELAX


func complete_contract() -> void:
	var contract: FreelanceContract = freelance.active_contract
	var quality: float = contract.get_quality()
	var band: Dictionary = freelance.complete_active()
	var payout: float = roundf(contract.payout * float(band["payout_mult"]))
	activity = null
	change_cash(payout, "freelance_payout")
	founder_engine.change_reputation(contract.reputation_reward * float(band["reputation_mult"]))
	founder.add_stat("contracts_completed", 1.0)
	founder.add_stat("freelance_income", payout)
	if float(band["reputation_mult"]) > 1.0:
		founder.add_stat("outstanding_contracts", 1.0)
	EventBus.project_launched.emit(FOUNDER_ENTITY_ID, contract.contract_id, quality)
	post_alert(SEVERITY_SUCCESS, "Contract delivered", "%s work: +$%d" % [band["label"], int(payout)])
	collect_milestones()


func _fail_contract(title: String) -> void:
	var contract_title: String = freelance.active_contract.title
	founder_engine.change_reputation(-freelance.fail_active())
	if activity != null and activity.kind == ActivityData.WORK:
		activity = null
	post_alert(SEVERITY_DANGER, title, contract_title)


func _change_vitals(energy: float, focus: float, stress: float) -> void:
	if founder_engine.change_vitals(energy, focus, stress):
		_announce_burnout()
	EventBus.founder_vitals_changed.emit(founder.energy, founder.focus, founder.stress)


func _announce_burnout() -> void:
	if activity != null and activity.kind in [ActivityData.WORK, ActivityData.ROUTINE]:
		activity = null
	post_alert(SEVERITY_DANGER, "Burnout", "You cannot work for %d days." % int(_config["burnout"]["duration_days"]))


func grant_xp(skill_id: String, amount: float) -> void:
	if founder_engine.grant_xp(skill_id, amount) > 0:
		var level: int = founder.get_skill(skill_id)
		EventBus.founder_skill_leveled_up.emit(skill_id, level)
		post_alert(SEVERITY_SUCCESS, "Skill up", "%s %d" % [_config["skill_labels"][skill_id], level])


## What a conversation or a mission changes. Only personal things, so a chat can do it from anywhere.
func apply_effects(npc_id: String, dialogue_effects: Dictionary, cash_reason: String = "dialogue") -> void:
	if dialogue_effects.has("set_flag"):
		founder.story_flags[dialogue_effects["set_flag"]] = _day_number
	if dialogue_effects.has("trust"):
		var trust: int = get_trust(npc_id) + int(dialogue_effects["trust"])
		trust = clampi(trust, int(_config["trust_min"]), int(_config["trust_max"]))
		GameState.world_clock.npc_trust[npc_id] = trust
		EventBus.npc_trust_changed.emit(npc_id, trust)
	var xp_rewards: Dictionary = dialogue_effects.get("xp", {})
	for skill_id: String in xp_rewards:
		grant_xp(skill_id, float(xp_rewards[skill_id]))
	if dialogue_effects.has("cash"):
		change_cash(float(dialogue_effects["cash"]), cash_reason)
	if dialogue_effects.has("reputation"):
		founder_engine.change_reputation(float(dialogue_effects["reputation"]))
	if dialogue_effects.has("perk_points"):
		founder.perk_points += int(dialogue_effects["perk_points"])
		post_alert(SEVERITY_SUCCESS, "Perk point earned", "Spend it on your phone.")
	var energy: float = float(dialogue_effects.get("energy", 0.0))
	var focus: float = float(dialogue_effects.get("focus", 0.0))
	var stress: float = float(dialogue_effects.get("stress", 0.0))
	if energy != 0.0 or focus != 0.0 or stress != 0.0:
		_change_vitals(energy, focus, stress)


## Adds to a career counter and completes the milestones it reaches.
func record_stat(stat_id: String, amount: float) -> void:
	founder.add_stat(stat_id, amount)
	collect_milestones()


func collect_milestones() -> void:
	for milestone: Dictionary in founder_engine.collect_milestones():
		post_alert(
			SEVERITY_SUCCESS, "Milestone: %s" % milestone["label"], "+%d perk point(s)" % int(milestone["perk_points"])
		)


func _refresh_contract_board() -> void:
	freelance.refresh_board(founder, GameState.world_clock.npc_trust, effects)


## Personal effects that always apply: background, perks and who the founder knows.
func rebuild_effects() -> void:
	effects = _create_personal_effects()


## Installed hardware only helps at workspaces that use it.
func _get_work_effects(workspace: Dictionary) -> EffectSet:
	if not bool(workspace["uses_hardware"]) or founder.installed_hardware.is_empty():
		return effects
	var work_effects: EffectSet = _create_personal_effects()
	for item_id: String in founder.installed_hardware.values():
		var item: Dictionary = DataLoader.find_entry("parody_registry", "hardware_items", "item_id", item_id)
		work_effects.add_source(item["effects"])
	return work_effects


func _create_personal_effects() -> EffectSet:
	var result: EffectSet = EffectSet.new()
	var background: Dictionary = DataLoader.find_entry(
		"backgrounds", "backgrounds", "background_id", founder.background_id
	)
	result.add_source(background["passive_effects"])
	for perk_effects: Dictionary in research.get_unlocked_effects(founder):
		result.add_source(perk_effects)
	result.add_source(people.get_network_effects())
	for community_effects: Dictionary in communities.get_effects():
		result.add_source(community_effects)
	return result


func post_alert(severity: String, title: String, description: String) -> void:
	EventBus.market_alert_posted.emit(severity, title, description)


func _disconnect_clock() -> void:
	EventBus.minute_passed.disconnect(_on_minute_passed)
	EventBus.day_passed.disconnect(_on_day_passed)
	operations.disconnect_clock()
	story.disconnect_clock()
	communities.disconnect_clock()
	reports.disconnect_clock()
