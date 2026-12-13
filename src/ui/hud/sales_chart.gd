class_name SalesChart
extends Control
## Small column chart that grows to the right, one column per period of sales.
## Amber columns still pay for the costs of the project, green ones are profit.

const GAP: float = 2.0
const MIN_COLUMN_HEIGHT: float = 2.0
const BASELINE_HEIGHT: float = 1.0
const COST_COLOR: Color = Color("#F59E0B")
const PROFIT_COLOR: Color = Color("#10B981")
const BASELINE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.18)
## The running period is not over yet, so its column is a little lighter.
const RUNNING_ALPHA: float = 0.65

var _values: Array[float] = []
var _colors: Array[Color] = []
var _period_count: int = 1


func _init(chart_size: Vector2) -> void:
	custom_minimum_size = chart_size
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_period_count = maxi(int(DataLoader.get_section("project_rules", "sales_chart")["periods_kept"]), 1)


func show_project(project: ProjectData) -> void:
	var colors: Array[Color] = []
	# Everything sold before the first column, because old periods leave the chart.
	var earned: float = project.revenue_total
	for value: float in project.sales_history:
		earned -= value
	for value: float in project.sales_history:
		earned += value
		colors.append(PROFIT_COLOR if earned >= project.spent_total else COST_COLOR)
	_show(project.sales_history, colors)


## All products of a company in one chart. Every history ends today, so the last columns line up.
func show_total(projects: Array[ProjectData]) -> void:
	var totals: Array[float] = []
	var profit: float = 0.0
	for project: ProjectData in projects:
		profit += project.get_profit()
		while totals.size() < project.sales_history.size():
			totals.push_front(0.0)
		var offset: int = totals.size() - project.sales_history.size()
		for index: int in project.sales_history.size():
			totals[offset + index] += project.sales_history[index]
	var colors: Array[Color] = []
	colors.resize(totals.size())
	colors.fill(PROFIT_COLOR if profit >= 0.0 else COST_COLOR)
	_show(totals, colors)


func _draw() -> void:
	draw_rect(Rect2(0.0, size.y - BASELINE_HEIGHT, size.x, BASELINE_HEIGHT), BASELINE_COLOR)
	var highest: float = 0.0
	for value: float in _values:
		highest = maxf(highest, value)
	if highest <= 0.0:
		return
	var step: float = size.x / _period_count
	for index: int in _values.size():
		var height: float = maxf(_values[index] / highest * (size.y - BASELINE_HEIGHT), MIN_COLUMN_HEIGHT)
		var color: Color = _colors[index]
		if index == _values.size() - 1:
			color.a = RUNNING_ALPHA
		draw_rect(Rect2(index * step, size.y - BASELINE_HEIGHT - height, maxf(step - GAP, 1.0), height), color)


func _show(values: Array[float], colors: Array[Color]) -> void:
	if values == _values and colors == _colors:
		return
	_values = values.duplicate()
	_colors = colors
	queue_redraw()
