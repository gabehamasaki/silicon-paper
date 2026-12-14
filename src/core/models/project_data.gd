class_name ProjectData
extends RefCounted
## A product, from first sprint to live operation.

## DEVELOPMENT builds it, POLISH waits for the launch decision, LIVE earns money, UPDATE earns
## money while the team improves it, RETIRED has stopped selling.
enum Stage { DEVELOPMENT, POLISH, LIVE, UPDATE, RETIRED }

const NOT_SELLING: int = -1

var project_id: String = ""
var project_name: String = ""
var vertical_id: String = ""
var sub_type: String = ""
var scope: String = ""
var theme_id: String = ""
## Third-party engine id, or the in-house id of data/project_rules.json. Empty outside of games.
var engine_id: String = ""
## Maps a slider id from data/verticals.json to its allocation.
var slider_values: Dictionary = {}
var platform_ids: Array[String] = []

var stage: Stage = Stage.DEVELOPMENT
var effort_hours: float = 0.0
var done_hours: float = 0.0
## Points the work earned so far, by type. See PointEngine.
var points: Dictionary = {}
## Points of the running update, by type.
var update_points: Dictionary = {}
## Maps a phase id to the way of working somebody chose for it.
var stage_choices: Dictionary = {}
## Hours finished since midnight, and on an average day before.
var hours_today: float = 0.0
var hours_per_day: float = 0.0
var polish_hours: float = 0.0
var update_effort_hours: float = 0.0
var update_done_hours: float = 0.0
var progress_pct: float = 0.0
## Fractional bug count. The rounded value is mirrored in bugs.
var bug_points: float = 0.0
var bugs: int = 0
var hype: float = 0.0
## Campaigns that already ran before launch.
var campaigns_run: Array[String] = []

var is_launched: bool = false
## Average critic score at launch.
var launch_score: float = 0.0
## Score that drives demand today. Updates raise it, age lowers it.
var current_score: float = 0.0
var launch_day: int = 0
var launch_month: int = 0
var launch_year: int = 0
var launch_hype: float = 0.0
## Staff size at launch, which decides who still counts as independent.
var launch_staff: int = 0
## Entries: { "outlet", "score_text", "quote" }.
var reviews: Array[Dictionary] = []

var price: float = 0.0
## Audience multiplier fixed at launch from hype, reputation, platforms and colliding rivals.
var market_mult: float = 0.0
## Copies still to be sold. Only used by products sold per unit.
var remaining_units: float = 0.0
var units_sold: float = 0.0
var subscribers: float = 0.0
var revenue_total: float = 0.0
## Sales and costs since midnight, and of the whole day before. See DayReportEngine.
var sales_today: float = 0.0
var cost_today: float = 0.0
var last_day_revenue: float = 0.0
var last_day_cost: float = 0.0
## What it cost so far: setup, campaigns, the company while it worked on it, and hosting.
var spent_total: float = 0.0
## Income and costs per week, day and hour, oldest first. The last period is still running.
## SalesHistory fills them and knows which one a chart shows.
var sales_history: Array[float] = []
var cost_history: Array[float] = []
var daily_sales: Array[float] = []
var daily_costs: Array[float] = []
var hourly_sales: Array[float] = []
var hourly_costs: Array[float] = []
## Days already counted in the running week.
var sales_period_days: int = 0
## True while the last entry of daily_sales is a finished day.
var sales_day_closed: bool = false
## The hour the running day began to sell in, or NOT_SELLING before its first sale.
var sales_from_hour: int = NOT_SELLING
var sales_boost_mult: float = 1.0
var sales_boost_days_left: int = 0


func is_in_production() -> bool:
	return stage in [Stage.DEVELOPMENT, Stage.POLISH, Stage.UPDATE]


func get_profit() -> float:
	return revenue_total - spent_total


## Books something the project costs right now.
func add_cost(amount: float) -> void:
	spent_total += amount
	cost_today += amount
	for costs: Array in [cost_history, daily_costs, hourly_costs]:
		if not costs.is_empty():
			costs[-1] += amount


## Midnight: what happened today is yesterday now.
func close_books() -> void:
	last_day_revenue = sales_today
	last_day_cost = cost_today
	sales_today = 0.0
	cost_today = 0.0


func set_bug_points(amount: float) -> void:
	bug_points = maxf(amount, 0.0)
	bugs = ceili(bug_points)