class_name ExplorationHud
extends Control
## Always-visible overlay of the world: the strip on top, running jobs, prompts, news and the phone.

signal company_os_requested
signal travel_requested
signal chat_requested(contact_id: String)

const HINT_INDOORS: String = "WASD or click to walk, Z X C V for gestures"
const HINT_OUTDOORS: String = "WASD or click to walk, Shift to run, Q and R to turn, wheel to zoom, Z X C V for gestures"
const TOAST_SECONDS: float = 4.5
const MAX_TOASTS: int = 4
const TOAST_WIDTH: float = 320.0
## A full stack of news has to end above the phone.
const TOAST_TITLE_LINES: int = 2
const TOAST_TEXT_LINES: int = 4
const MARGIN: float = 18.0
const ACTIVITY_WIDTH: float = 440.0
const MESSAGE_PHOTO_SIZE: float = 44.0
const MESSAGE_PADDING: Vector4 = Vector4(20.0, 16.0, 20.0, 22.0)
const MESSAGE_LINES: int = 2
const HINT_OUTLINE: int = 6
const HINT_OUTLINE_COLOR: Color = Color("#0B1120")
const CONTRACT_COLOR: Color = Color("#10B981")
const JOB_GAP: int = 8
const SEVERITY_COLORS: Dictionary = {
	GameSession.SEVERITY_INFO: "#38BDF8",
	GameSession.SEVERITY_SUCCESS: "#10B981",
	GameSession.SEVERITY_WARNING: "#F59E0B",
	GameSession.SEVERITY_DANGER: "#F43F5E",
}
const ACTIVITY_LABELS: Dictionary = {
	ActivityData.WORK: "Working",
	ActivityData.SLEEP: "Sleeping",
	ActivityData.RELAX: "Relaxing",
	ActivityData.ROUTINE: "Living your routine",
}

## Longest time between two looks at the game. Most changes show in the next frame, this catches the
## ones nobody announces, also while the clock stands still.
const REFRESH_SECONDS: float = 0.1

## Returns the screen position the prompt points at, usually right above the founder.
var get_prompt_anchor: Callable

var _top_bar: HudTopBar
var _mission_card: MissionCard
var _contract_tracker: HudTracker
var _company_list: HudCompanyList
var _prompt: HudPrompt
var _activity_panel: PanelContainer
var _activity_label: Label
var _activity_bar: ProgressBar
var _toasts: BoxContainer
var _walk_hint: Label
var _travel_dock: BoxContainer
var _phone_dock: PhoneDock
## Something changed since the last frame. Fast simulation changes things hundreds of times per frame.
var _is_outdated: bool = false
var _seconds_since_refresh: float = 0.0
## The game whose news is on screen.
var _session_id: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar = HudTopBar.new()
	add_child(_top_bar)
	_top_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_build_trackers()
	_build_toasts()
	_build_docks()
	_build_activity()
	_prompt = HudPrompt.new()
	add_child(_prompt)
	resized.connect(_fit_jobs)
	EventBus.minute_passed.connect(_on_minute_passed)
	EventBus.cash_changed.connect(_on_cash_changed)
	EventBus.founder_vitals_changed.connect(_on_vitals_changed)
	EventBus.simulation_speed_changed.connect(_top_bar.show_speed)
	EventBus.market_alert_posted.connect(_show_toast)


func _process(delta: float) -> void:
	_seconds_since_refresh += delta
	if _is_outdated or (_seconds_since_refresh >= REFRESH_SECONDS and is_visible_in_tree()):
		refresh()
	if _prompt.visible:
		_place_prompt()


func refresh() -> void:
	_is_outdated = false
	_seconds_since_refresh = 0.0
	var session: GameSession = GameSession.current
	if session == null:
		return
	_forget_old_game()
	_top_bar.show_founder(session.founder)
	_top_bar.show_time(GameState.world_clock)
	_top_bar.show_speed(SimulationClock.speed_multiplier)
	_mission_card.show_mission(session.story)
	_phone_dock.show_unread(session.story.chat.get_total_unread())
	_refresh_contract(session)
	_refresh_companies(session.operations)
	_refresh_activity(session)


## Something on the HUD changed, so it follows in the next frame.
func mark_outdated() -> void:
	_is_outdated = true


func set_location_name(location_name: String) -> void:
	_top_bar.show_location(location_name)


## Says how many points are still on their way, see OrbDirector.get_waiting.
## Outdoors there is room to run and a camera to turn.
func set_outdoors(is_outdoors: bool) -> void:
	_walk_hint.text = HINT_OUTDOORS if is_outdoors else HINT_INDOORS


func set_points_in_flight(get_waiting: Callable) -> void:
	_company_list.get_waiting = get_waiting


## Where the points of a company arrive.
func get_orb_target(company_id: String, type_id: String) -> Vector2:
	if not _company_list.is_visible_in_tree():
		return Vector2(size.x - HudTracker.WIDTH * 0.5, HudTopBar.HEIGHT + MARGIN)
	return _company_list.get_orb_target(company_id, type_id)


func set_dock_visible(is_dock_visible: bool) -> void:
	_travel_dock.visible = is_dock_visible
	_phone_dock.visible = is_dock_visible


## An empty text hides the prompt.
func set_prompt(text: String) -> void:
	_prompt.show_text(text)
	if _prompt.visible:
		_place_prompt()


func _place_prompt() -> void:
	var anchor: Vector2 = size * 0.5
	if get_prompt_anchor.is_valid():
		anchor = get_prompt_anchor.call()
	_prompt.point_at(anchor, Rect2(0.0, HudTopBar.HEIGHT, size.x, size.y - HudTopBar.HEIGHT))


func _build_trackers() -> void:
	var column: BoxContainer = UiFactory.box(true, JOB_GAP)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission_card = MissionCard.new(HudTracker.WIDTH, false, true)
	_mission_card.pressed.connect(func() -> void: chat_requested.emit(GameSession.current.story.get_tutor_id()))
	column.add_child(_mission_card)
	_contract_tracker = HudTracker.new("briefcase", CONTRACT_COLOR, &"HudEnergyBar")
	_contract_tracker.hide()
	column.add_child(_contract_tracker)
	_company_list = HudCompanyList.new()
	_company_list.hide()
	column.add_child(_company_list)
	_place(column, Control.PRESET_TOP_RIGHT, HudTopBar.HEIGHT)


func _build_toasts() -> void:
	_toasts = UiFactory.box(true, 8)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.custom_minimum_size = Vector2(TOAST_WIDTH, 0.0)
	_place(_toasts, Control.PRESET_TOP_LEFT, HudTopBar.HEIGHT)


func _build_docks() -> void:
	_travel_dock = UiFactory.box(false, 14)
	_travel_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var travel: HudKeyButton = HudKeyButton.new("M", "Travel")
	travel.pressed.connect(travel_requested.emit)
	_travel_dock.add_child(travel)
	var hint: Label = UiFactory.label(HINT_INDOORS)
	_walk_hint = hint
	# It lies right on the world, which can be bright.
	hint.add_theme_constant_override("outline_size", HINT_OUTLINE)
	hint.add_theme_color_override("font_outline_color", HINT_OUTLINE_COLOR)
	_travel_dock.add_child(hint)
	_place(_travel_dock, Control.PRESET_BOTTOM_LEFT)
	_phone_dock = PhoneDock.new()
	_phone_dock.pressed.connect(company_os_requested.emit)
	_place(_phone_dock, Control.PRESET_BOTTOM_RIGHT, 0.0)
	_phone_dock.offset_top += MARGIN
	_phone_dock.offset_bottom += MARGIN


func _build_activity() -> void:
	_activity_panel = PanelContainer.new()
	_activity_panel.theme_type_variation = &"HudCard"
	_activity_panel.custom_minimum_size = Vector2(ACTIVITY_WIDTH, 0.0)
	var row: BoxContainer = UiFactory.box(false, 12)
	_activity_panel.add_child(row)
	_activity_label = UiFactory.label("", &"StrongLabel")
	row.add_child(_activity_label)
	_activity_bar = UiFactory.progress_bar(&"HudFocusBar")
	_activity_bar.max_value = 1.0
	row.add_child(_activity_bar)
	row.add_child(UiFactory.button("Stop", _on_stop_pressed))
	_activity_panel.hide()
	_place(_activity_panel, Control.PRESET_CENTER_BOTTOM)


## Pins the control to a corner or edge. The inset keeps it clear of the strip on top.
func _place(control: Control, preset: Control.LayoutPreset, top_inset: float = 0.0) -> void:
	add_child(control)
	control.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	control.offset_top += top_inset
	control.offset_bottom += top_inset
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if preset in [Control.PRESET_TOP_LEFT, Control.PRESET_BOTTOM_LEFT]:
		control.grow_horizontal = Control.GROW_DIRECTION_END
	elif preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT]:
		control.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM]:
		control.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _refresh_contract(session: GameSession) -> void:
	var contract: FreelanceContract = session.freelance.active_contract
	_contract_tracker.visible = contract != null
	if contract != null:
		_contract_tracker.show_job(contract.title, contract.get_progress_pct(), "%d%%, %dh left" % [
			floori(contract.get_progress_pct()), floori(session.get_hours_until_deadline())
		])


func _refresh_companies(operations: CompanyOperations) -> void:
	_company_list.show_companies(GameState.holding.companies, operations.company)
	_fit_jobs()


## The list of companies ends above the phone, whether the phone is out or not.
func _fit_jobs() -> void:
	var height: float = size.y - HudTopBar.HEIGHT - MARGIN * 2.0 - PhoneDock.DOCK_SIZE.y
	for card: Control in [_mission_card, _contract_tracker] as Array[Control]:
		if card.visible:
			height -= card.get_combined_minimum_size().y + JOB_GAP
	_company_list.available_height = height


func _refresh_activity(session: GameSession) -> void:
	_activity_panel.visible = session.activity != null
	if session.activity != null:
		_activity_label.text = ACTIVITY_LABELS[session.activity.kind]
		_activity_bar.value = session.activity.get_progress()


func _show_toast(severity: String, title: String, description: String) -> void:
	_forget_old_game()
	var color: Color = Color(str(SEVERITY_COLORS.get(severity, "#FFFFFF")))
	_phone_dock.show_news(title, color)
	var toast: PanelContainer = PanelContainer.new()
	toast.theme_type_variation = &"HudCard"
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column: BoxContainer = UiFactory.box(true, 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.add_child(column)
	var title_label: Label = UiFactory.label(title, UiFactory.HEADING, true)
	title_label.add_theme_color_override("font_color", color)
	title_label.max_lines_visible = TOAST_TITLE_LINES
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(title_label)
	var description_label: Label = UiFactory.label(description, UiFactory.MUTED, true)
	description_label.max_lines_visible = TOAST_TEXT_LINES
	description_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(description_label)
	_add_toast(toast)


## Says that somebody wrote. A newer message of the same contact takes the place of the old notice.
func show_message(contact: Dictionary, text: String) -> void:
	_forget_old_game()
	var contact_id: String = contact["contact_id"]
	for other: Node in _toasts.get_children():
		if str(other.get_meta(&"contact_id", "")) == contact_id:
			_remove_toast(other)
	_phone_dock.show_news(str(contact["name"]), Color(str(contact["color"])))
	var toast: PanelContainer = ChatArt.panel("notice", MESSAGE_PADDING)
	toast.set_meta(&"contact_id", contact_id)
	var row: BoxContainer = UiFactory.box(false, 12)
	toast.add_child(row)
	row.add_child(ChatArt.photo(contact, MESSAGE_PHOTO_SIZE))
	var column: BoxContainer = UiFactory.box(true, 0)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	column.add_child(UiFactory.label(str(contact["name"]), &"StrongLabel"))
	var text_label: Label = UiFactory.label(text, UiFactory.MUTED, true)
	text_label.max_lines_visible = MESSAGE_LINES
	text_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(text_label)
	var button: Button = UiFactory.button("", chat_requested.emit.bind(contact_id))
	button.flat = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	toast.add_child(button)
	_add_toast(toast)


func _remove_toast(toast: Node) -> void:
	_toasts.remove_child(toast)
	toast.queue_free()


func _add_toast(toast: PanelContainer) -> void:
	while _toasts.get_child_count() >= MAX_TOASTS:
		_remove_toast(_toasts.get_child(0))
	_toasts.add_child(toast)
	var tween: Tween = toast.create_tween()
	tween.tween_interval(TOAST_SECONDS)
	tween.tween_property(toast, "modulate:a", 0.0, 0.4)
	tween.tween_callback(toast.queue_free)


func _on_stop_pressed() -> void:
	GameSession.current.stop_activity()
	refresh()


## News of one game has no place in the next one.
func _forget_old_game() -> void:
	var session_id: int = GameSession.current.get_instance_id() if GameSession.current != null else 0
	if session_id == _session_id:
		return
	_session_id = session_id
	UiFactory.clear(_toasts)
	_company_list.clear()
	_phone_dock.clear_news()


func _on_minute_passed(_total_minutes: int) -> void:
	_is_outdated = true


func _on_vitals_changed(_energy: float, _focus: float, _stress: float) -> void:
	_is_outdated = true


func _on_cash_changed(entity_id: String, _new_cash: float, delta: float, _reason: String) -> void:
	_is_outdated = true
	if entity_id == GameSession.FOUNDER_ENTITY_ID and is_visible_in_tree():
		_top_bar.flash_cash(delta > 0.0)
