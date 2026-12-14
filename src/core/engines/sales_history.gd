class_name SalesHistory
extends RefCounted
## Keeps the income and the costs of products per hour, day and week, and decides which of them tells
## the most about a product. New products show hours, old ones weeks.

const SCALE_HOUR: String = "hour"
const SCALE_DAY: String = "day"
const SCALE_WEEK: String = "week"

var _days_per_week: int = 1
## Finest first. Every entry has "scale_id", "until_days" and "columns".
var _scales: Array[Dictionary] = []


func _init(rules: Dictionary) -> void:
	_days_per_week = int(rules["days_per_week"])
	_scales.assign(rules["scales"])


## Adds what one hour brought in. Costs of the same hour follow with ProjectData.add_cost.
func record(project: ProjectData, revenue: float) -> void:
	if project.sales_history.is_empty() or project.sales_period_days >= _days_per_week:
		_open_period(project.sales_history, project.cost_history, SCALE_WEEK)
		project.sales_period_days = 0
	project.sales_history[-1] += revenue
	# The first sale of a day opens it.
	if project.daily_sales.is_empty() or project.sales_day_closed:
		_open_period(project.daily_sales, project.daily_costs, SCALE_DAY)
		project.sales_day_closed = false
	project.daily_sales[-1] += revenue
	if get_days_on_sale(project) < int(_get_scale(SCALE_HOUR)["until_days"]):
		_open_period(project.hourly_sales, project.hourly_costs, SCALE_HOUR)
		project.hourly_sales[-1] += revenue
	elif not project.hourly_sales.is_empty():
		project.hourly_sales.clear()
		project.hourly_costs.clear()


func close_day(project: ProjectData) -> void:
	project.sales_period_days += 1
	project.sales_day_closed = true


## Full days on the market, as far as the weeks reach back.
func get_days_on_sale(project: ProjectData) -> int:
	return maxi(project.sales_history.size() - 1, 0) * _days_per_week + project.sales_period_days


## The finest scale that shows everything there is to see about all of these products.
func get_scale(projects: Array[ProjectData]) -> Dictionary:
	var index: int = 0
	for project: ProjectData in projects:
		while index < _scales.size() - 1 and not _suits(project, _scales[index]):
			index += 1
	return _scales[index]


## Income per period of the scale, oldest first.
func get_sales(project: ProjectData, scale_id: String) -> Array[float]:
	match scale_id:
		SCALE_HOUR:
			return project.hourly_sales
		SCALE_DAY:
			return project.daily_sales
	return project.sales_history


## Costs per period, as long as get_sales. Saves from before costs were kept start with zeros.
func get_costs(project: ProjectData, scale_id: String) -> Array[float]:
	var costs: Array[float] = project.cost_history
	match scale_id:
		SCALE_HOUR:
			costs = project.hourly_costs
		SCALE_DAY:
			costs = project.daily_costs
	costs = costs.duplicate()
	while costs.size() < get_sales(project, scale_id).size():
		costs.push_front(0.0)
	return costs


func _suits(project: ProjectData, scale: Dictionary) -> bool:
	# Nothing sold yet, so any scale is as empty as the next.
	if project.sales_history.is_empty():
		return true
	var days: int = get_days_on_sale(project)
	if days >= int(scale["until_days"]):
		return false
	# Products from old saves only know their weeks.
	var known_days: int = project.daily_sales.size() - (0 if project.sales_day_closed else 1)
	return known_days >= days


func _open_period(sales: Array[float], costs: Array[float], scale_id: String) -> void:
	while costs.size() < sales.size():
		costs.push_front(0.0)
	sales.append(0.0)
	costs.append(0.0)
	if sales.size() > int(_get_scale(scale_id)["columns"]):
		sales.pop_front()
		costs.pop_front()


func _get_scale(scale_id: String) -> Dictionary:
	for scale: Dictionary in _scales:
		if scale["scale_id"] == scale_id:
			return scale
	return {}
