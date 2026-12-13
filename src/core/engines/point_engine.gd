class_name PointEngine
extends RefCounted
## Turns hours of work into points of different types. The points of a product are the record of who
## built it: their number gives its quality and their mix decides whether the audience gets what it wants.

const PHASE_NONE: int = -1
const DEFAULT_KEY: String = "default"
const EPSILON: float = 0.0001
## Sums are kept to six decimals, which a save file repeats exactly.
const PRECISION: float = 1000000.0

var _config: Dictionary
var _slider_skills: Dictionary
var _points_per_skill_hour: float = 0.0
var _affinity_floor: float = 0.0
var _phases: Array = []
var _types: Dictionary = {}
## Maps a project id to what its sliders ask for. The sliders never change once the work started.
var _plans: Dictionary = {}


## One product, prepared for adding points quickly.
class WorkPlan:
	## Share of each skill the product needs, adding up to 1.
	var weights: Dictionary = {}
	var type_ids: Array[String] = []
	var shares: PackedFloat64Array = []
	## Skills of all parts in a row, and how much of them each part needs. Part n owns the entries
	## from part_starts[n] up to part_starts[n + 1].
	var skill_ids: Array[String] = []
	var skill_shares: PackedFloat64Array = []
	var part_starts: PackedInt32Array = []
	## Share of every part in every phase, with the plain shares in the last place.
	var phase_shares: Array[PackedFloat64Array] = []


func _init(config: Dictionary, slider_skills: Dictionary) -> void:
	_config = config
	_slider_skills = slider_skills
	_points_per_skill_hour = float(config["points_per_skill_hour"])
	_affinity_floor = float(config["affinity_floor"])
	_phases = config["phases"]
	for type: Dictionary in config["types"]:
		_types[type["type_id"]] = type


# --- Catalog -----------------------------------------------------------------------------------


func get_type(type_id: String) -> Dictionary:
	return _types[type_id]


func get_bug_id() -> String:
	return _config["bug_id"]


func get_polish_id() -> String:
	return _config["polish_id"]


func get_research_id() -> String:
	return _config["research_id"]


func get_marketing_id() -> String:
	return _config["marketing_id"]


## The type of point a priority of the plan turns into.
func get_part_type(slider_id: String) -> String:
	return _config["parts"][slider_id]["type"]


# --- Phases and decisions ----------------------------------------------------------------------


func get_phases() -> Array:
	return _phases


## The phase the development is in, or PHASE_NONE once it is finished.
func get_phase_index(project: ProjectData) -> int:
	if project.stage != ProjectData.Stage.DEVELOPMENT:
		return PHASE_NONE
	for index: int in _phases.size():
		if project.done_hours < project.effort_hours * float(_phases[index]["until_share"]) - EPSILON:
			return index
	return _phases.size() - 1


## Empty once the development is finished.
func get_phase(project: ProjectData) -> Dictionary:
	var index: int = get_phase_index(project)
	return _phases[index] if index != PHASE_NONE else {}


## What the project is going through, in words.
func get_phase_label(project: ProjectData) -> String:
	match project.stage:
		ProjectData.Stage.DEVELOPMENT:
			return get_phase(project)["label"]
		ProjectData.Stage.UPDATE:
			return _config["update_label"]
	return _config["polish_label"]


## Hours of development that end the phase.
func get_phase_end(project: ProjectData, index: int) -> float:
	return project.effort_hours * float(_phases[index]["until_share"])


## The chosen way of working in a phase. Without a choice it is the first one, which changes nothing.
func get_option(project: ProjectData, index: int) -> Dictionary:
	var phase: Dictionary = _phases[index]
	var option_id: String = str(project.stage_choices.get(phase["phase_id"], ""))
	if not option_id.is_empty():
		for option: Dictionary in phase["options"]:
			if option["option_id"] == option_id:
				return option
	return phase["options"][0]


func has_open_choice(project: ProjectData) -> bool:
	var phase: Dictionary = get_phase(project)
	return not phase.is_empty() and not project.stage_choices.has(phase["phase_id"])


## Decides how the team works for the rest of the running phase. Nobody can change it afterwards.
func choose(project: ProjectData, option_id: String) -> bool:
	if not has_open_choice(project):
		return false
	var phase: Dictionary = get_phase(project)
	for option: Dictionary in phase["options"]:
		if option["option_id"] == option_id:
			project.stage_choices[phase["phase_id"]] = option_id
			return true
	return false


# --- Earning points ----------------------------------------------------------------------------


func get_plan(project: ProjectData) -> WorkPlan:
	if _plans.has(project.project_id):
		return _plans[project.project_id]
	var plan: WorkPlan = WorkPlan.new()
	var total: float = 0.0
	for value: float in project.slider_values.values():
		total += value
	for slider_id: String in project.slider_values:
		var share: float = float(project.slider_values[slider_id]) / total
		var part: Dictionary = _config["parts"][slider_id]
		plan.type_ids.append(str(part["type"]))
		plan.shares.append(share)
		plan.part_starts.append(plan.skill_ids.size())
		for skill_id: String in _slider_skills[slider_id]:
			plan.weights[skill_id] = float(plan.weights.get(skill_id, 0.0)) + share * float(_slider_skills[slider_id][skill_id])
			plan.skill_ids.append(skill_id)
			plan.skill_shares.append(float(_slider_skills[slider_id][skill_id]))
	plan.part_starts.append(plan.skill_ids.size())
	for index: int in _phases.size():
		var phase_shares: PackedFloat64Array = plan.shares.duplicate()
		var slider_ids: Array = project.slider_values.keys()
		for part_index: int in phase_shares.size():
			var timing_id: String = _config["parts"][slider_ids[part_index]]["timing"]
			phase_shares[part_index] *= float(_config["timings"][timing_id][index])
		plan.phase_shares.append(phase_shares)
	plan.phase_shares.append(plan.shares)
	if not project.project_id.is_empty():
		_plans[project.project_id] = plan
	return plan


## Products that are no longer worked on do not need their plan.
func forget(project: ProjectData) -> void:
	_plans.erase(project.project_id)


func get_points(hours: float, level: float) -> float:
	return hours * level * _points_per_skill_hour


## Shares the points out to the parts of the product: by plan, by phase and by what the person is
## good at. Adds them to the given totals and to the record of what the person just did.
func add_points(
	project: ProjectData, skills: Dictionary, points: float, phase_index: int, totals: Dictionary, gains: Dictionary
) -> void:
	if points <= 0.0:
		return
	var plan: WorkPlan = get_plan(project)
	# PHASE_NONE is -1, the last entry.
	var parts: PackedFloat64Array = plan.phase_shares[phase_index].duplicate()
	var count: int = parts.size()
	var levels: PackedFloat64Array = parts.duplicate()
	var best: float = 0.0
	for index: int in count:
		var level: float = 0.0
		for entry: int in range(plan.part_starts[index], plan.part_starts[index + 1]):
			level += skills.get(plan.skill_ids[entry], 0.0) * plan.skill_shares[entry]
		levels[index] = level
		if level > best:
			best = level
	var slope: float = (1.0 - _affinity_floor) / best if best > 0.0 else 0.0
	var total: float = 0.0
	for index: int in count:
		parts[index] *= _affinity_floor + slope * levels[index]
		total += parts[index]
	var scale: float = points / total
	for index: int in count:
		var type_id: String = plan.type_ids[index]
		var amount: float = scale * parts[index]
		totals[type_id] = roundf((totals.get(type_id, 0.0) + amount) * PRECISION) / PRECISION
		gains[type_id] = gains.get(type_id, 0.0) + amount


func add_polish(project: ProjectData, points: float, gains: Dictionary) -> void:
	_add(get_polish_id(), points, project.points, gains)


## Fills a product with the points its plan asks for, as if people of this level had made it.
func fill(project: ProjectData, level: float) -> void:
	project.points = {}
	var points: float = get_points(project.done_hours, level)
	var plan: WorkPlan = get_plan(project)
	for index: int in plan.shares.size():
		_add(plan.type_ids[index], points * plan.shares[index], project.points, {})


static func round_points(amount: float) -> float:
	return roundf(amount * PRECISION) / PRECISION


func _add(type_id: String, amount: float, totals: Dictionary, gains: Dictionary) -> void:
	totals[type_id] = round_points(float(totals.get(type_id, 0.0)) + amount)
	gains[type_id] = float(gains.get(type_id, 0.0)) + amount


# --- What the points are worth -----------------------------------------------------------------


## Points of the product itself, without the polish.
func get_built_points(project: ProjectData) -> float:
	var total: float = 0.0
	for type_id: String in project.points:
		if type_id != get_polish_id():
			total += float(project.points[type_id])
	return total


## Skill level the finished work was done at.
func get_work_quality(project: ProjectData) -> float:
	return get_built_points(project) / get_points(project.done_hours, 1.0) if project.done_hours > 0.0 else 0.0


## Points the plan asks for, when people of the given level do all the work. Maps type ids to points.
func get_planned_points(project: ProjectData, level: float) -> Dictionary:
	var planned: Dictionary = {}
	var total: float = get_points(project.effort_hours, level)
	var plan: WorkPlan = get_plan(project)
	for index: int in plan.shares.size():
		planned[plan.type_ids[index]] = total * plan.shares[index]
	return planned


## How close the mix of points is to what the audience wants, from 0 to 1. Work that is still
## missing counts as planned.
func get_mix_fit(project: ProjectData, ideal: Dictionary) -> float:
	var built: float = get_built_points(project)
	var done: float = clampf(project.done_hours / project.effort_hours, 0.0, 1.0) if built > 0.0 else 0.0
	var ideal_total: float = 0.0
	for value: float in ideal.values():
		ideal_total += value
	var wanted: Dictionary = {}
	for slider_id: String in ideal:
		wanted[get_part_type(slider_id)] = float(ideal[slider_id]) / ideal_total
	var plan: WorkPlan = get_plan(project)
	var distance: float = 0.0
	for index: int in plan.shares.size():
		var type_id: String = plan.type_ids[index]
		var share: float = plan.shares[index] * (1.0 - done)
		if done > 0.0:
			share += float(project.points.get(type_id, 0.0)) / built * done
		distance += absf(share - float(wanted.get(type_id, 0.0)))
	return 1.0 - maxf(distance / 2.0 - float(_config["mix_tolerance"]), 0.0)


## Polish compared to the size of the product, 1.0 for as much work as the development took.
func get_polish_share(project: ProjectData, target_level: float) -> float:
	return float(project.points.get(get_polish_id(), 0.0)) / get_points(project.effort_hours, target_level)


## Multiplier for the gain of an update made by better or worse people than the product asks for.
func get_update_mult(project: ProjectData, target_level: float) -> float:
	var total: float = 0.0
	for amount: float in project.update_points.values():
		total += amount
	var range_config: Dictionary = _config["update_gain"]
	return clampf(
		total / get_points(project.update_effort_hours, target_level), float(range_config["floor"]), float(range_config["ceiling"])
	)


## The points people are adding to right now: those of the update, or those of the whole product.
func get_running_points(project: ProjectData) -> Dictionary:
	return project.update_points if project.stage == ProjectData.Stage.UPDATE else project.points


## Types worth showing for a product, in the order of its plan. Polish joins once it begins.
func get_shown_types(project: ProjectData) -> Array[String]:
	var plan: WorkPlan = get_plan(project)
	var shown: Array[String] = []
	for index: int in plan.shares.size():
		if plan.shares[index] > 0.0:
			shown.append(plan.type_ids[index])
	if project.stage == ProjectData.Stage.POLISH:
		shown.append(get_polish_id())
	return shown


# --- Schedule ----------------------------------------------------------------------------------


## Closes the books of a day. The pace is an average, so a single sick day does not move the date much.
func tick_day(project: ProjectData) -> void:
	var memory: float = float(_config["estimate"]["memory"]) if project.hours_per_day > 0.0 else 0.0
	project.hours_per_day = round_points(lerpf(project.hours_today, project.hours_per_day, memory))
	project.hours_today = 0.0


## How much longer it takes, in words. Empty when there is no end to wait for.
func describe_schedule(project: ProjectData) -> String:
	if project.stage != ProjectData.Stage.DEVELOPMENT and project.stage != ProjectData.Stage.UPDATE:
		return ""
	var days: int = get_days_left(project)
	if days < 0:
		return "no estimate yet"
	return "about %d day%s left" % [days, "" if days == 1 else "s"]


## Days until the work is finished at the current pace. Negative while nobody knows.
func get_days_left(project: ProjectData) -> int:
	var pace: float = project.hours_per_day
	if pace < float(_config["estimate"]["min_hours_per_day"]):
		return -1
	var left: float = project.effort_hours - project.done_hours
	if project.stage == ProjectData.Stage.UPDATE:
		left = project.update_effort_hours - project.update_done_hours
	return ceili(maxf(left, 0.0) / pace)
