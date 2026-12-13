class_name DebugPanel
extends ModalPanel
## Playtest shortcuts, opened with F1. Only reachable in debug builds and in the editor.

signal teleport_requested(location_id: String, building_id: String)
signal station_requested(station_id: String)

const LABEL_WIDTH: float = 150.0

var _commands: DebugCommands


## The commands read a data catalog, which is not loaded yet when the scene is built.
func _ready() -> void:
	super()
	_commands = DebugCommands.new()


func _rebuild() -> void:
	UiFactory.clear(_body)
	var session: GameSession = GameSession.current
	var operations: CompanyOperations = session.operations
	var config: Dictionary = _commands.get_config()
	var clock: WorldClockState = GameState.world_clock
	_body.add_child(UiFactory.label("Day %d, month %d, %d, %02d:%02d.  You: %s.  Company: %s." % [
		clock.day, clock.month, clock.year, clock.hour, clock.minute, UiFactory.money(session.founder.personal_cash),
		UiFactory.money(operations.company.cash) if operations.company != null else "none"
	], UiFactory.MUTED))
	var column: BoxContainer = _add_scroll_column(_body)
	var personal_row: HFlowContainer = _add_row(column, "Your cash")
	var company_row: HFlowContainer = _add_row(column, "Company cash")
	var group_row: HFlowContainer = _add_row(column, "Group cash")
	for amount: int in config["cash_amounts"]:
		var text: String = "+%s" % UiFactory.money(amount)
		_add_action(personal_row, text, _commands.add_personal_cash.bind(float(amount)))
		_add_action(company_row, text, _commands.add_company_cash.bind(float(amount)), operations.company != null)
		_add_action(group_row, text, _commands.add_group_cash.bind(float(amount)), GameState.holding.is_chartered())
	var vitals_row: HFlowContainer = _add_row(column, "Energy")
	_add_action(vitals_row, "Restore all", _commands.restore_vitals)
	var hold_button: Button = _add_action(
		vitals_row, "Never get tired: %s" % ("on" if _commands.holds_vitals else "off"),
		_commands.set_holds_vitals.bind(not _commands.holds_vitals)
	)
	hold_button.toggle_mode = true
	hold_button.set_pressed_no_signal(_commands.holds_vitals)
	var founder_row: HFlowContainer = _add_row(column, "Founder")
	_add_action(founder_row, "All skills +%d" % int(config["skill_levels"]), _commands.raise_skills)
	_add_action(founder_row, "Perk points +%d" % int(config["perk_points"]), _commands.add_perk_points)
	_add_action(founder_row, "Unlock all perks", _commands.unlock_all_perks)
	_add_action(founder_row, "Reputation +%d" % int(config["reputation"]), _commands.add_reputation)
	_add_action(founder_row, "Give computer", _commands.give_computer, not AccessRules.has_computer(session.founder))
	_add_action(
		founder_row, "Finish contract", _commands.finish_contract, session.freelance.active_contract != null
	)
	_add_project_row(column, operations.get_active_project())
	_add_office_row(column, operations.company)
	var research_row: HFlowContainer = _add_row(column, "Research")
	var points: int = int(config["research_points"])
	_add_action(research_row, "Company +%d" % points, _commands.add_research_points, operations.company != null)
	_add_action(
		research_row, "Headquarters +%d" % points, _commands.add_group_research_points, GameState.holding.is_chartered()
	)
	_add_action(research_row, "New applicants", _commands.refresh_applicants, operations.company != null)
	var market_row: HFlowContainer = _add_row(column, "Market")
	_add_action(market_row, "Rivals -%d%% value" % int(config["rival_crash_pct"]), _commands.crash_rivals)
	_add_action(market_row, "Clear antitrust risk", _commands.clear_antitrust_risk)
	var time_row: HFlowContainer = _add_row(column, "Skip time")
	for skip: Dictionary in config["time_skips"]:
		_add_action(time_row, str(skip["label"]), _commands.skip_hours.bind(int(skip["hours"])))
	_add_action(time_row, "Next awards night", _commands.skip_to_awards)
	var story_row: HFlowContainer = _add_row(column, "Chat")
	var has_help: bool = session.story.missions.is_help_on
	_add_action(story_row, "Finish mission", _commands.finish_mission, session.story.missions.has_active())
	_add_action(story_row, "Help off" if has_help else "Help on", _commands.set_help.bind(not has_help))
	_add_action(story_row, "All contacts", _commands.add_all_contacts)
	var station_row: HFlowContainer = _add_row(column, "Open anywhere")
	for station_id: String in AccessRules.get_station_ids():
		station_row.add_child(UiFactory.button(station_id.capitalize(), station_requested.emit.bind(station_id)))
	_add_teleports(column)


func _add_project_row(column: BoxContainer, project: ProjectData) -> void:
	var row: HFlowContainer = _add_row(column, "Project")
	var can_finish: bool = project != null and project.stage != ProjectData.Stage.POLISH
	_add_action(row, "Finish development", _commands.finish_project, can_finish)
	var is_developing: bool = project != null and project.stage == ProjectData.Stage.DEVELOPMENT
	_add_action(row, "Next stage", _commands.finish_stage, is_developing)
	_add_action(row, "Bugs +%d" % int(_commands.get_config()["bugs"]), _commands.add_bugs, project != null)
	_add_action(row, "Fix all bugs", _commands.fix_bugs, project != null)
	_add_action(
		row, "Hype +%d" % int(_commands.get_config()["hype"]), _commands.add_hype,
		project != null and not project.is_launched
	)


## For the floors of the managed company.
func _add_office_row(column: BoxContainer, company: CompanyData) -> void:
	var row: HFlowContainer = _add_row(column, "Office")
	var has_staff: bool = company != null and company.get_headcount() > 0
	_add_action(row, "Break areas everywhere", _commands.build_break_areas, has_staff)
	_add_action(row, "Make staff tired", _commands.tire_staff, has_staff)
	_add_action(row, "Wear staff out", _commands.wear_staff_out, has_staff)
	_add_action(row, "Refresh staff", _commands.refresh_staff, has_staff)
	_add_action(row, "End adaptation time", _commands.end_grace, has_staff)


## Closed places can be entered too. Lobbies need a building, so they are listed by its name.
func _add_teleports(column: BoxContainer) -> void:
	var row: HFlowContainer = _add_row(column, "Go to")
	for entry: Dictionary in DataLoader.get_entries("locations", "locations"):
		var location_id: String = entry["location_id"]
		if location_id not in [SceneManager.LOBBY_LOCATION, SceneManager.OFFICE_LOCATION]:
			row.add_child(UiFactory.button(str(entry["name"]), _on_teleport_pressed.bind(location_id, "")))
	for entrance: Dictionary in DataLoader.get_entries("locations", "building_entrances"):
		var building_id: String = entrance["building_id"]
		row.add_child(UiFactory.button(
			GameState.real_estate.get_building(building_id).building_name,
			_on_teleport_pressed.bind(SceneManager.LOBBY_LOCATION, building_id)
		))


func _add_row(column: BoxContainer, label_text: String) -> HFlowContainer:
	var card: BoxContainer = UiFactory.card(column)
	var row: BoxContainer = UiFactory.box(false, 10)
	card.add_child(row)
	var label: Label = UiFactory.label(label_text, UiFactory.HEADING)
	label.custom_minimum_size = Vector2(LABEL_WIDTH, 0.0)
	row.add_child(label)
	var flow: HFlowContainer = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(flow)
	return flow


func _add_action(row: HFlowContainer, text: String, action: Callable, is_enabled: bool = true) -> Button:
	var button: Button = UiFactory.button(text, _run.bind(action))
	button.disabled = not is_enabled
	row.add_child(button)
	return button


func _run(action: Callable) -> void:
	action.call()
	if visible:
		_rebuild.call_deferred()


func _on_teleport_pressed(location_id: String, building_id: String) -> void:
	close()
	teleport_requested.emit(location_id, building_id)
