class_name ActivityMenu
extends ModalPanel
## Asks how long to work, sleep, relax or live the routine at the furniture the founder is using.

signal station_requested(station_id: String)

var _kind: String = ActivityData.WORK
var _workspace_id: String = ""


func open_work(workspace_id: String) -> void:
	_kind = ActivityData.WORK
	_workspace_id = workspace_id
	open()


func open_rest(kind: String) -> void:
	_kind = kind
	open()


func _rebuild() -> void:
	UiFactory.clear(_body)
	match _kind:
		ActivityData.WORK:
			_build_work()
		ActivityData.SLEEP:
			_build_sleep()
		_:
			_build_relax()


func _build_work() -> void:
	var session: GameSession = GameSession.current
	var workspace: Dictionary = DataLoader.find_entry("locations", "workspaces", "workspace_id", _workspace_id)
	_title_label.text = workspace["name"]
	var workspace_blocker: String = session.get_workspace_blocker(_workspace_id)
	if not workspace_blocker.is_empty():
		_body.add_child(UiFactory.label(workspace_blocker, &"", true))
		return
	if workspace.has("station_id"):
		_add_option("Use the computer", station_requested.emit.bind(str(workspace["station_id"])))
	var contract: FreelanceContract = session.freelance.active_contract
	if contract != null:
		_add_work_options(workspace, ActivityData.TARGET_CONTRACT, contract.title, "%d%% done, due in %dh" % [
			floori(contract.get_progress_pct()), floori(session.get_hours_until_deadline())
		])
	var project: ProjectData = session.operations.get_active_project()
	if project != null:
		_add_work_options(workspace, ActivityData.TARGET_PROJECT, project.project_name, "%d%% done, %d known bugs" % [
			floori(project.progress_pct), project.bugs
		])
	if contract == null and project == null:
		_body.add_child(UiFactory.label(session.get_work_blocker(), &"", true))
	if not session.get_routine_blocker().is_empty():
		return
	_body.add_child(UiFactory.label("Live Your Routine", UiFactory.HEADING))
	_body.add_child(UiFactory.label(
		"Work by day, rest in the evening, sleep at night. Stops when something needs you.", UiFactory.MUTED, true
	))
	var row: BoxContainer = UiFactory.box(false, 8)
	_body.add_child(row)
	for days: int in DataLoader.get_section("company_rules", "routine")["options_days"]:
		_add_option("%d day%s" % [days, "" if days == 1 else "s"], session.start_routine.bind(days), row)


func _add_work_options(workspace: Dictionary, target: String, title_text: String, status: String) -> void:
	var session: GameSession = GameSession.current
	_body.add_child(UiFactory.label(title_text, UiFactory.HEADING))
	var blocker: String = session.get_work_blocker(target)
	_body.add_child(UiFactory.label(status if blocker.is_empty() else blocker, UiFactory.MUTED, true))
	if not blocker.is_empty():
		return
	var row: BoxContainer = UiFactory.box(false, 8)
	_body.add_child(row)
	for minutes: int in _get_config()["work_session_minutes"]:
		var cost: float = session.get_workspace_cost(workspace, minutes)
		var text: String = "Work for %s" % _format_duration(minutes)
		if cost > 0.0:
			text += "  (%s)" % UiFactory.money(cost)
		var button: Button = _add_option(text, session.start_work.bind(_workspace_id, minutes, target), row)
		button.disabled = not session.can_afford(cost)


func _build_sleep() -> void:
	var session: GameSession = GameSession.current
	_title_label.text = "Bed"
	_body.add_child(UiFactory.label("Sleep restores energy and focus, and calms you down.", UiFactory.MUTED, true))
	var minutes: int = session.get_minutes_until_wake()
	_add_option(
		"Sleep until %02d:00  (%s)" % [int(_get_config()["wake_hour"]), _format_duration(minutes)],
		session.start_sleep.bind(minutes)
	)
	var nap_minutes: int = int(_get_config()["nap_minutes"])
	_add_option("Nap for %s" % _format_duration(nap_minutes), session.start_sleep.bind(nap_minutes))


func _build_relax() -> void:
	_title_label.text = "Take a Break"
	_body.add_child(UiFactory.label("Nothing lowers stress faster than doing nothing.", UiFactory.MUTED, true))
	var minutes: int = int(_get_config()["relax_minutes"])
	_add_option("Relax for %s" % _format_duration(minutes), GameSession.current.start_relax.bind(minutes))


func _add_option(text: String, start: Callable, parent: BoxContainer = _body) -> Button:
	var button: Button = UiFactory.button(text, _on_option_pressed.bind(start))
	button.custom_minimum_size = Vector2(0.0, 46.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


func _on_option_pressed(start: Callable) -> void:
	start.call()
	close()


func _get_config() -> Dictionary:
	return DataLoader.get_section("simulation_config", "founder")


func _format_duration(minutes: int) -> String:
	@warning_ignore("integer_division")
	var hours: int = minutes / 60
	var rest: int = minutes % 60
	return "%dh" % hours if rest == 0 else "%dh %02dm" % [hours, rest]
