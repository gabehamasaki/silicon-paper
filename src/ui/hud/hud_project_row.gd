class_name HudProjectRow
extends BoxContainer
## One product in the job list: its progress while it is made, its sales and its profit afterwards.

const CHART_SIZE: Vector2 = Vector2(150.0, 30.0)
const BAR_HEIGHT: float = 8.0
const GAIN_COLOR: Color = Color("#5EEAD4")
const LOSS_COLOR: Color = Color("#FDA4AF")
const READY_COLOR: Color = Color("#FBBF24")
const CHART_HINT: String = "One column per %s. Red is what it cost, amber still pays for the project, green is profit.\nToday: sold %s, cost %s, %s.\nYesterday: sold %s, cost %s, %s.\nAll time: earned %s, spent %s."
const WORK_HINT: String = "Spent so far: %s"
const CHIP_ICON_SIZE: float = 18.0
const CHIP_GAP: int = 9
const CHIP_LABEL: StringName = &"MutedLabel"

var _name: Label
var _result: Label
var _bar: ProgressBar
var _chart: SalesChart
var _detail: Label
var _stage: Label
var _stage_line: BoxContainer
var _chips: HFlowContainer = HFlowContainer.new()
## Maps a type of point to its number on the row.
var _chip_labels: Dictionary = {}


func _init() -> void:
	vertical = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 4)
	var header: BoxContainer = _add_line()
	_name = UiFactory.label("")
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_name)
	_result = UiFactory.label("", &"StrongLabel")
	header.add_child(_result)
	var line: BoxContainer = _add_line()
	_bar = UiFactory.progress_bar(&"HudFocusBar", BAR_HEIGHT)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(_bar)
	_chart = SalesChart.new(CHART_SIZE)
	line.add_child(_chart)
	_detail = UiFactory.label("", UiFactory.MUTED)
	line.add_child(_detail)
	_stage_line = _add_line()
	_stage = UiFactory.label("", UiFactory.MUTED)
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_line.add_child(_stage)
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips.add_theme_constant_override("h_separation", CHIP_GAP)
	add_child(_chips)


## get_waiting returns the points of a type that did not arrive yet.
func show_project(project: ProjectData, get_waiting: Callable = Callable()) -> void:
	_name.text = project.project_name
	_bar.visible = not project.is_launched
	_chart.visible = project.is_launched
	if project.is_launched:
		_show_sales(project)
	else:
		_show_work(project, _get_shown_progress(project, get_waiting), _get_shown_bugs(project, get_waiting))
	_stage_line.visible = project.is_in_production()
	_chips.visible = project.is_in_production()
	if project.is_in_production():
		_show_points(project, get_waiting)


## Progress grows together with the points that arrive, instead of jumping ahead of them.
func _get_shown_progress(project: ProjectData, get_waiting: Callable) -> float:
	if not get_waiting.is_valid() or project.stage != ProjectData.Stage.DEVELOPMENT:
		return project.progress_pct
	var engine: PointEngine = GameSession.current.operations.projects.points
	var earned: float = engine.get_built_points(project)
	var waiting: float = 0.0
	for type_id: String in engine.get_shown_types(project):
		waiting += float(get_waiting.call(type_id))
	return project.progress_pct * clampf(1.0 - waiting / earned, 0.0, 1.0) if earned > 0.0 else project.progress_pct


## Bugs count when their orb arrives, and the ones somebody fixed leave one by one.
func _get_shown_bugs(project: ProjectData, get_waiting: Callable) -> int:
	if not get_waiting.is_valid():
		return project.bugs
	var bug_id: String = GameSession.current.operations.projects.points.get_bug_id()
	var waiting: float = float(get_waiting.call(bug_id)) - float(get_waiting.call(ProjectEngine.FIXED_KEY))
	return maxi(project.bugs - roundi(waiting), 0)


func _show_work(project: ProjectData, progress_pct: float, bugs: int) -> void:
	var is_ready: bool = project.stage == ProjectData.Stage.POLISH
	_set_result("Ready" if is_ready else "%d%%" % floori(progress_pct), READY_COLOR if is_ready else Color.WHITE)
	_bar.value = progress_pct
	_detail.text = "%d bugs" % bugs
	tooltip_text = WORK_HINT % UiFactory.money(project.spent_total)


## The picture that points of this type fly to, or null when this row does not show them.
func get_orb_chip(type_id: String) -> Control:
	if not _chips.visible:
		return null
	if type_id == GameSession.current.operations.projects.points.get_bug_id():
		return _detail
	return _chip_labels[type_id].get_parent() if _chip_labels.has(type_id) else null


func _show_points(project: ProjectData, get_waiting: Callable) -> void:
	var engine: PointEngine = GameSession.current.operations.projects.points
	var schedule: String = engine.describe_schedule(project)
	_stage.text = engine.get_phase_label(project) + (", " + schedule if not schedule.is_empty() else "")
	var type_ids: Array[String] = engine.get_shown_types(project)
	if _chip_labels.keys() != type_ids:
		UiFactory.clear(_chips)
		_chip_labels.clear()
		for type_id: String in type_ids:
			_add_chip(type_id, str(engine.get_type(type_id)["label"]))
	var totals: Dictionary = engine.get_running_points(project)
	for type_id: String in type_ids:
		var waiting: float = float(get_waiting.call(type_id)) if get_waiting.is_valid() else 0.0
		(_chip_labels[type_id] as Label).text = OrbArt.format_points(maxf(float(totals.get(type_id, 0.0)) - waiting, 0.0))


func _add_chip(type_id: String, type_name: String) -> void:
	var chip: BoxContainer = UiFactory.box(false, 3)
	chip.tooltip_text = "%s points" % type_name
	chip.mouse_filter = Control.MOUSE_FILTER_PASS
	chip.add_child(OrbIcon.new(type_id, CHIP_ICON_SIZE))
	var label: Label = UiFactory.label("", CHIP_LABEL)
	chip.add_child(label)
	_chips.add_child(chip)
	_chip_labels[type_id] = label


func _show_sales(project: ProjectData) -> void:
	var profit: float = project.get_profit()
	_set_result(("+" if profit >= 0.0 else "") + UiFactory.money(profit), GAIN_COLOR if profit >= 0.0 else LOSS_COLOR)
	_chart.show_project(project)
	if project.stage == ProjectData.Stage.UPDATE:
		_detail.text = "Update %d%%" % floori(project.progress_pct)
	else:
		_detail.text = "%s today" % UiFactory.money(project.sales_today)
	tooltip_text = CHART_HINT % [
		_chart.scale_id,
		UiFactory.money(project.sales_today), UiFactory.money(project.cost_today),
		UiFactory.describe_profit(project.sales_today - project.cost_today),
		UiFactory.money(project.last_day_revenue), UiFactory.money(project.last_day_cost),
		UiFactory.describe_profit(project.last_day_revenue - project.last_day_cost),
		UiFactory.money(project.revenue_total), UiFactory.money(project.spent_total),
	]


func _set_result(text: String, color: Color) -> void:
	_result.text = text
	_result.add_theme_color_override("font_color", color)


func _add_line() -> BoxContainer:
	var line: BoxContainer = UiFactory.box(false, 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	return line
