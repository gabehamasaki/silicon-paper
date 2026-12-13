class_name HudProjectRow
extends BoxContainer
## One product in the job list: its progress while it is made, its sales and its profit afterwards.

const CHART_SIZE: Vector2 = Vector2(150.0, 30.0)
const BAR_HEIGHT: float = 8.0
const GAIN_COLOR: Color = Color("#5EEAD4")
const LOSS_COLOR: Color = Color("#FDA4AF")
const READY_COLOR: Color = Color("#FBBF24")
const CHART_HINT: String = "One column per week. Amber still pays for the project, green is profit.\nEarned %s, spent %s."
const WORK_HINT: String = "Spent so far: %s"

var _name: Label
var _result: Label
var _bar: ProgressBar
var _chart: SalesChart
var _detail: Label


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


func show_project(project: ProjectData) -> void:
	_name.text = project.project_name
	_bar.visible = not project.is_launched
	_chart.visible = project.is_launched
	if project.is_launched:
		_show_sales(project)
	else:
		_show_work(project)


func _show_work(project: ProjectData) -> void:
	var is_ready: bool = project.stage == ProjectData.Stage.POLISH
	_set_result("Ready" if is_ready else "%d%%" % floori(project.progress_pct), READY_COLOR if is_ready else Color.WHITE)
	_bar.value = project.progress_pct
	_detail.text = "%d bugs" % project.bugs
	tooltip_text = WORK_HINT % UiFactory.money(project.spent_total)


func _show_sales(project: ProjectData) -> void:
	var profit: float = project.get_profit()
	_set_result(("+" if profit >= 0.0 else "") + UiFactory.money(profit), GAIN_COLOR if profit >= 0.0 else LOSS_COLOR)
	_chart.show_project(project)
	if project.stage == ProjectData.Stage.UPDATE:
		_detail.text = "Update %d%%" % floori(project.progress_pct)
	else:
		_detail.text = "%s a day" % UiFactory.money(project.last_day_revenue)
	tooltip_text = CHART_HINT % [UiFactory.money(project.revenue_total), UiFactory.money(project.spent_total)]


func _set_result(text: String, color: Color) -> void:
	_result.text = text
	_result.add_theme_color_override("font_color", color)


func _add_line() -> BoxContainer:
	var line: BoxContainer = UiFactory.box(false, 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	return line
