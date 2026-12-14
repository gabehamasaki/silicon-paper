class_name SalesChart
extends Control
## Small column chart that grows to the right, one column per hour, day or week of sales.
## The red foot of a column is what that period cost. Above it, amber still pays for the project and
## green is profit.

const GAP: float = 2.0
const MIN_COLUMN_HEIGHT: float = 2.0
const BASELINE_HEIGHT: float = 1.0
const RUNNING_COST_COLOR: Color = Color("#F43F5E")
const COST_COLOR: Color = Color("#F59E0B")
const PROFIT_COLOR: Color = Color("#10B981")
const BASELINE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.18)
## The running period is not over yet, so its column is a little lighter.
const RUNNING_ALPHA: float = 0.65

## Id of the shown scale, see SalesHistory.
var scale_id: String = SalesHistory.SCALE_HOUR

var _values: Array[float] = []
var _costs: Array[float] = []
var _colors: Array[Color] = []
var _period_count: int = 1


func _init(chart_size: Vector2) -> void:
	custom_minimum_size = chart_size
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_project(project: ProjectData) -> void:
	var history: SalesHistory = _choose_scale([project])
	var sales: Array[float] = history.get_sales(project, scale_id)
	var colors: Array[Color] = []
	# Everything sold before the first column, because old periods leave the chart.
	var earned: float = project.revenue_total
	for value: float in sales:
		earned -= value
	for value: float in sales:
		earned += value
		colors.append(PROFIT_COLOR if earned >= project.spent_total else COST_COLOR)
	_show(sales, history.get_costs(project, scale_id), colors)


## All products of a company in one chart. Every history ends today, so the last columns line up.
func show_total(projects: Array[ProjectData]) -> void:
	var history: SalesHistory = _choose_scale(projects)
	var totals: Array[float] = []
	var total_costs: Array[float] = []
	var profit: float = 0.0
	for project: ProjectData in projects:
		profit += project.get_profit()
		_add_up(totals, history.get_sales(project, scale_id))
		_add_up(total_costs, history.get_costs(project, scale_id))
	var colors: Array[Color] = []
	colors.resize(totals.size())
	colors.fill(PROFIT_COLOR if profit >= 0.0 else COST_COLOR)
	_show(totals, total_costs, colors)


func _choose_scale(projects: Array[ProjectData]) -> SalesHistory:
	var history: SalesHistory = GameSession.current.operations.projects.sales
	var chosen: Dictionary = history.get_scale(projects)
	scale_id = chosen["scale_id"]
	_period_count = int(chosen["columns"])
	return history


## Every history ends now, so the last periods line up.
func _add_up(totals: Array[float], values: Array[float]) -> void:
	while totals.size() < values.size():
		totals.push_front(0.0)
	var offset: int = totals.size() - values.size()
	for index: int in values.size():
		totals[offset + index] += values[index]


func _draw() -> void:
	draw_rect(Rect2(0.0, size.y - BASELINE_HEIGHT, size.x, BASELINE_HEIGHT), BASELINE_COLOR)
	var highest: float = 0.0
	for index: int in _values.size():
		highest = maxf(highest, maxf(_values[index], _costs[index]))
	if highest <= 0.0:
		return
	var step: float = size.x / _period_count
	for index: int in _values.size():
		_draw_column(index, step, maxf(_values[index] / highest * (size.y - BASELINE_HEIGHT), MIN_COLUMN_HEIGHT), _colors[index])
		_draw_column(index, step, _costs[index] / highest * (size.y - BASELINE_HEIGHT), RUNNING_COST_COLOR)


func _draw_column(index: int, step: float, height: float, color: Color) -> void:
	if height <= 0.0:
		return
	if index == _values.size() - 1:
		color.a = RUNNING_ALPHA
	draw_rect(Rect2(index * step, size.y - BASELINE_HEIGHT - height, maxf(step - GAP, 1.0), height), color)


func _show(values: Array[float], costs: Array[float], colors: Array[Color]) -> void:
	if values == _values and costs == _costs and colors == _colors:
		return
	_values = values.duplicate()
	_costs = costs
	_colors = colors
	queue_redraw()
