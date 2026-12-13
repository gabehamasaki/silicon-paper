class_name ActivityData
extends RefCounted
## Something the founder does for a stretch of simulated time.

## Values match the keys of vital_rates_per_hour in data/simulation_config.json.
const AWAKE: String = "awake"
const WORK: String = "work"
const SLEEP: String = "sleep"
const RELAX: String = "relax"
## Lives whole days unattended: works, rests and sleeps by the clock.
const ROUTINE: String = "routine"

## What WORK is spent on.
const TARGET_CONTRACT: String = "contract"
const TARGET_PROJECT: String = "project"

var kind: String = AWAKE
var total_minutes: int = 0
var elapsed_minutes: int = 0
## Workspace entry of data/locations.json. Only used by WORK and ROUTINE.
var workspace: Dictionary = {}
var target: String = TARGET_CONTRACT


static func create(activity_kind: String, minutes: int, workspace_entry: Dictionary = {}) -> ActivityData:
	var activity: ActivityData = ActivityData.new()
	activity.kind = activity_kind
	activity.total_minutes = minutes
	activity.workspace = workspace_entry
	return activity


func get_progress() -> float:
	return float(elapsed_minutes) / float(total_minutes) if total_minutes > 0 else 1.0


func is_finished() -> bool:
	return elapsed_minutes >= total_minutes
