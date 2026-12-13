class_name RoutineData
extends RefCounted
## How one person is doing during the workday: needs, strain and what they are up to. The people
## without a name on a floor share one of these, which then describes their average.

const AWAY: String = "away"
const WORKING: String = "working"
const GOING: String = "going"
const RESTING: String = "resting"
const RETURNING: String = "returning"
const NO_SPOT: Vector2i = Vector2i(-1, -1)

## Maps a need id of data/staff_needs.json to its level from 0 to 100. Empty before the first day.
var needs: Dictionary = {}
## What bad working days leave behind, from 0 to 100. It survives the night.
var strain: float = 0.0
var state: String = AWAY
## Minutes until the current walk or visit ends.
var minutes_left: float = 0.0
## The need the current break is for.
var need_id: String = ""
## First cell of the furniture used on the current break.
var spot: Vector2i = NO_SPOT
## Wanted a break, but every spot was taken.
var is_waiting: bool = false
## Minutes of real work nobody got credit for yet, including the booked ones.
var worked_minutes: float = 0.0
## Minutes ahead of the clock that were already worked, see RoutineEngine.
var booked_minutes: float = 0.0
## Average number of people on a break. Only used by the crowd of a floor.
var on_break: float = 0.0


func is_on_break() -> bool:
	return state in [GOING, RESTING, RETURNING]


## Minutes of real work that are over and wait for their credit.
func get_finished_minutes() -> float:
	return maxf(worked_minutes - booked_minutes, 0.0)


func get_average_need() -> float:
	if needs.is_empty():
		return 100.0
	var total: float = 0.0
	for level: float in needs.values():
		total += level
	return total / needs.size()
