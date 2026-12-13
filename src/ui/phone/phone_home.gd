class_name PhoneHome
extends BoxContainer
## Home screen of the phone: the date, what the founder works on, every app and a note about the rules.

signal app_opened(page_id: String)

const COLUMNS: int = 4
const TILE_SIZE: float = 68.0
const GAP: int = 14
const ROW_GAP: int = 12
const WIDGET_ICON_SIZE: float = 30.0
const WIDGET_BAR_HEIGHT: float = 10.0
const LOCK_COLOR: Color = Color("#94A3B8")


func _init(access: AccessRules, session: GameSession) -> void:
	vertical = true
	add_theme_constant_override("separation", GAP)
	var clock: WorldClockState = GameState.world_clock
	var date: Label = UiFactory.label("Day %d, Month %d, %d" % [clock.day, clock.month, clock.year], UiFactory.MUTED)
	date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(date)
	_add_widget(session)
	_add_apps(access, session)
	var gap: Control = Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gap)
	_add_note(access)


func _add_apps(access: AccessRules, session: GameSession) -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 0)
	grid.add_theme_constant_override("v_separation", ROW_GAP)
	add_child(grid)
	for page_id: String in access.get_pages():
		var app: OsAppButton = OsAppButton.new(page_id, TILE_SIZE)
		app.pressed.connect(app_opened.emit.bind(page_id))
		grid.add_child(app)
		if page_id == CompanyOs.TAB_PERKS and session.founder.perk_points > 0:
			app.show_count(session.founder.perk_points)
		elif page_id == CompanyOs.TAB_CHAT and session.story.chat.get_total_unread() > 0:
			app.show_count(session.story.chat.get_total_unread())
		elif not access.can_act(page_id, session.operations.company):
			app.show_lock()


## The running contract comes first, then the product in production.
func _add_widget(session: GameSession) -> void:
	var contract: FreelanceContract = session.freelance.active_contract
	var project: ProjectData = session.operations.get_active_project()
	if contract != null:
		_build_widget(
			CompanyOs.TAB_CONTRACTS, contract.title,
			"Due in %dh, %s" % [floori(session.get_hours_until_deadline()), contract.client], contract.get_progress_pct()
		)
	elif project != null:
		_build_widget(
			CompanyOs.TAB_PROJECTS, project.project_name,
			"%s, %s" % [session.operations.projects.points.get_phase_label(project), _describe_project(session, project)],
			project.progress_pct
		)
	else:
		_build_widget(CompanyOs.TAB_CONTRACTS, "No contract", "%d offers are waiting" % session.freelance.offers.size(), -1.0)


func _describe_project(session: GameSession, project: ProjectData) -> String:
	var schedule: String = session.operations.projects.points.describe_schedule(project)
	return schedule if not schedule.is_empty() else "%d bugs" % project.bugs


## A negative progress hides the bar.
func _build_widget(page_id: String, title: String, details: String, progress_pct: float) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"PhoneGlass"
	add_child(panel)
	var column: BoxContainer = UiFactory.box(true, 9)
	panel.add_child(column)
	var row: BoxContainer = UiFactory.box(false, 12)
	column.add_child(row)
	row.add_child(UiIcons.rect(str(CompanyOs.TAB_ICONS[page_id]), WIDGET_ICON_SIZE, CompanyOs.get_color(page_id)))
	var texts: BoxContainer = UiFactory.box(true, 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	texts.add_child(_clipped(title, &"StrongLabel"))
	texts.add_child(_clipped(details, UiFactory.MUTED))
	if progress_pct >= 0.0:
		var bar_row: BoxContainer = UiFactory.box(false, 12)
		column.add_child(bar_row)
		var bar: ProgressBar = UiFactory.progress_bar(&"HudEnergyBar", WIDGET_BAR_HEIGHT)
		bar.value = progress_pct
		bar_row.add_child(bar)
		bar_row.add_child(UiFactory.label("%d%%" % floori(progress_pct), &"StrongLabel"))
	# Lies over the whole panel, so a click anywhere opens the app.
	var button: Button = UiFactory.button("", app_opened.emit.bind(page_id))
	button.flat = true
	for state: String in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.add_child(button)


func _add_note(access: AccessRules) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"PhoneGlass"
	add_child(panel)
	var row: BoxContainer = UiFactory.box(false, 12)
	panel.add_child(row)
	row.add_child(UiIcons.rect("lock", 18.0, LOCK_COLOR))
	row.add_child(UiFactory.label(access.get_intro(), UiFactory.MUTED, true))


func _clipped(text: String, variation: StringName) -> Label:
	var result: Label = UiFactory.label(text, variation)
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return result
