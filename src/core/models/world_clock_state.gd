class_name WorldClockState
extends RefCounted
## Calendar, NPC trust and NPC schedules. Calendar lengths come from data/simulation_config.json.

## Largest calendar unit crossed by a step. Ordered, so larger values imply the smaller ones.
enum Boundary { MINUTE, HOUR, DAY, MONTH, QUARTER }

var total_minutes: int = 0
var minute: int = 0
var hour: int = 0
var day: int = 1
var month: int = 1
var year: int = 1
var npc_trust: Dictionary = {}
var npc_schedules: Dictionary = {}

var _minutes_per_hour: int = 1
var _hours_per_day: int = 1
var _days_per_month: int = 1
var _months_per_year: int = 1
var _months_per_quarter: int = 1


static func from_config(config: Dictionary) -> WorldClockState:
	var state: WorldClockState = WorldClockState.new()
	state._minutes_per_hour = int(config["minutes_per_hour"])
	state._hours_per_day = int(config["hours_per_day"])
	state._days_per_month = int(config["days_per_month"])
	state._months_per_year = int(config["months_per_year"])
	state._months_per_quarter = int(config["months_per_quarter"])
	var start: Dictionary = config["start"]
	state.minute = int(start["minute"])
	state.hour = int(start["hour"])
	state.day = int(start["day"])
	state.month = int(start["month"])
	state.year = int(start["year"])
	return state


func get_quarter() -> int:
	@warning_ignore("integer_division")
	return (month - 1) / _months_per_quarter + 1


func advance_one_minute() -> Boundary:
	total_minutes += 1
	minute += 1
	if minute < _minutes_per_hour:
		return Boundary.MINUTE
	minute = 0
	hour += 1
	if hour < _hours_per_day:
		return Boundary.HOUR
	hour = 0
	day += 1
	if day <= _days_per_month:
		return Boundary.DAY
	day = 1
	var previous_quarter: int = get_quarter()
	month += 1
	if month > _months_per_year:
		month = 1
		year += 1
		return Boundary.QUARTER
	return Boundary.QUARTER if get_quarter() != previous_quarter else Boundary.MONTH
