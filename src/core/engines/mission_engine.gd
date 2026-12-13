class_name MissionEngine
extends RefCounted
## Walks the list of data/missions.json, one mission at a time. It only knows what is done. Who
## talks about it, and what a mission pays, is up to StoryOperations.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["is_help_on", "finished", "current_id", "done_steps"]

const CATALOG: String = "missions"
const DONE: String = "done"
const SKIPPED: String = "skipped"

## False once the player prefers to manage alone. Nothing is checked or shown then.
var is_help_on: bool = false
## Maps the id of a mission that is over to DONE or SKIPPED.
var finished: Dictionary = {}
## The mission that is running, or an empty string.
var current_id: String = ""
## Steps of the running mission that were done once. They stay done, whatever happens later.
var done_steps: Array[String] = []

var _missions: Array[Dictionary] = []


func _init(missions: Array[Dictionary]) -> void:
	_missions = missions


func get_missions() -> Array[Dictionary]:
	return _missions


## Returns an empty dictionary for an unknown id.
func get_mission(mission_id: String) -> Dictionary:
	for mission: Dictionary in _missions:
		if mission["mission_id"] == mission_id:
			return mission
	return {}


## The running mission, or an empty dictionary while there is none or help is off.
func get_current() -> Dictionary:
	return get_mission(current_id) if has_active() else {}


func has_active() -> bool:
	return is_help_on and not current_id.is_empty()


func is_finished(mission_id: String) -> bool:
	return finished.has(mission_id)


func is_step_done(step_id: String) -> bool:
	return done_steps.has(step_id)


## The first step that is not done yet, or an empty dictionary.
func get_next_step() -> Dictionary:
	for step: Dictionary in get_current().get("steps", []):
		if not is_step_done(str(step["step_id"])):
			return step
	return {}


## Starts the first mission that is not over yet. False when the list is finished.
func start_next() -> bool:
	current_id = ""
	done_steps.clear()
	for mission: Dictionary in _missions:
		if not is_finished(str(mission["mission_id"])):
			current_id = mission["mission_id"]
			return true
	return false


## Ticks off what was done and returns true when the running mission is complete.
func check(conditions: StoryConditions) -> bool:
	if not has_active():
		return false
	var is_complete: bool = true
	for step: Dictionary in get_current()["steps"]:
		var step_id: String = step["step_id"]
		if is_step_done(step_id):
			continue
		if conditions.is_met(step["when"]):
			done_steps.append(step_id)
		elif not bool(step.get("optional", false)):
			is_complete = false
	return is_complete


## True when everything the mission asks for is already there, whether it is running or not.
func is_satisfied(mission: Dictionary, conditions: StoryConditions) -> bool:
	for step: Dictionary in mission["steps"]:
		if not bool(step.get("optional", false)) and not conditions.is_met(step["when"]):
			return false
	return true


func finish_current(result: String) -> void:
	finished[current_id] = result
	current_id = ""
	done_steps.clear()


## Counts what was done without anybody watching. With is_old_game, whatever comes before the last
## thing that was done counts too, so nobody is sent back to the start.
func count_past(conditions: StoryConditions, is_old_game: bool) -> void:
	var last_done: int = -1
	for index: int in _missions.size():
		if is_satisfied(_missions[index], conditions):
			last_done = index
	for index: int in _missions.size():
		var mission_id: String = _missions[index]["mission_id"]
		if not is_finished(mission_id) and (
			(is_old_game and index < last_done) or is_satisfied(_missions[index], conditions)
		):
			finished[mission_id] = DONE


## The list may have changed since the game was saved.
func drop_unknown() -> void:
	for mission_id: String in finished.keys():
		if get_mission(mission_id).is_empty():
			finished.erase(mission_id)
	if get_mission(current_id).is_empty():
		current_id = ""
		done_steps.clear()
