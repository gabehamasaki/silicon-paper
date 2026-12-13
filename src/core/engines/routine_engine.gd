class_name RoutineEngine
extends RefCounted
## The workday of people: their needs fall while they work, they walk to a break area when they have
## to, recover there and return. Runs in small steps during office hours and looks at nothing but
## the layout, so a floor nobody watches behaves exactly like one that is on screen.

const WALK_FALLBACK_CELLS: int = 4
const MAX_TRANSITIONS: int = 12

var _rules: Dictionary
var _breaks: Dictionary
var _strain: Dictionary
var _need_ids: Array[String] = []
var _drains: Dictionary = {}
var _overnight: Dictionary = {}
# Read once, because every person needs them many times a day.
var _critical_below: float = 0.0
var _seek_below: float = 0.0
var _seek_stagger: float = 0.0
var _quiet_minutes: float = 0.0


func _init(rules: Dictionary) -> void:
	_rules = rules
	_breaks = rules["breaks"]
	_strain = rules["strain"]
	_critical_below = float(_strain["critical_below"])
	_seek_below = float(_breaks["seek_below"])
	_seek_stagger = float(_breaks["seek_stagger"])
	_quiet_minutes = float(_breaks["none_before_close_minutes"])
	for need: Dictionary in rules["needs"]:
		var need_id: String = need["need_id"]
		_need_ids.append(need_id)
		_drains[need_id] = float(need["drain_per_hour"])
		_overnight[need_id] = float(need["overnight"])


func get_step_minutes() -> int:
	return int(_rules["step_minutes"])


func get_need_ids() -> Array[String]:
	return _need_ids


func get_need(need_id: String) -> Dictionary:
	for need: Dictionary in _rules["needs"]:
		if need["need_id"] == need_id:
			return need
	return {}


func get_activity_text(activity_id: String) -> String:
	return str(_rules["activity_texts"][activity_id])


func get_grace_days(key: String) -> int:
	return int(_rules["grace_days"][key])


func get_morale_loss(strain: float) -> float:
	return strain * float(_strain["morale_per_point"])


## How well somebody works in their current shape. 1.0 is an ordinary day. Nobody pays for a
## missing break area while the grace period lasts.
func get_condition_mult(routine: RoutineData, has_grace: bool) -> float:
	if routine.needs.is_empty():
		return 1.0
	var config: Dictionary = _rules["condition_mult"]
	var mult: float = lerpf(float(config["at_zero"]), float(config["at_full"]), routine.get_average_need() / 100.0)
	return maxf(mult, 1.0) if has_grace else mult


func get_lowest_need(routine: RoutineData) -> String:
	var lowest: String = ""
	for need_id: String in routine.needs:
		if lowest.is_empty() or float(routine.needs[need_id]) < float(routine.needs[lowest]):
			lowest = need_id
	return lowest


func is_critical(level: float) -> bool:
	return level < _critical_below


func start_day(routine: RoutineData) -> void:
	routine.state = RoutineData.WORKING
	var loss: float = routine.strain * float(_strain["overnight_loss_per_point"])
	for need_id: String in _need_ids:
		routine.needs[need_id] = maxf(float(_overnight[need_id]) - loss, 0.0)


func end_day(routine: RoutineData) -> void:
	routine.state = RoutineData.AWAY
	routine.minutes_left = 0.0
	routine.need_id = ""
	routine.spot = RoutineData.NO_SPOT
	routine.is_waiting = false
	routine.on_break = 0.0
	routine.booked_minutes = 0.0


## Sends everybody back to work at once, for example because their floor was rebuilt.
func cancel_break(routine: RoutineData) -> void:
	if routine.is_on_break():
		routine.state = RoutineData.WORKING
		routine.minutes_left = 0.0
		routine.need_id = ""
		routine.spot = RoutineData.NO_SPOT


# --- One step ----------------------------------------------------------------------------------


## Lets a floor live through the given minutes.
func step_floor(office: FloorOffice, minutes: float, minutes_to_close: float, has_grace: bool) -> void:
	var recovery: float = float(_strain["recover_per_hour"]) * minutes / 60.0
	var wear: float = 0.0 if has_grace else float(_strain["gain_per_need_hour"]) * minutes / 60.0
	var resting: int = _count_taken(office)
	var limit: int = maxi(ceili(office.people * float(_breaks["max_share"])), 1)
	for post: StaffPost in office.named_posts:
		var routine: RoutineData = post.employee.routine
		if routine.booked_minutes > 0.0:
			routine.booked_minutes -= minutes
			continue
		if routine.state == RoutineData.WORKING:
			var minutes_after: float = fmod(minutes_to_close, 60.0)
			if office.rest_spots.is_empty():
				_endure_hour(post, minutes, minutes_after, recovery, wear)
				continue
			if _book_hour(post, minutes, minutes_after, recovery):
				continue
		var was_on_break: bool = routine.is_on_break()
		_step_person(post, office, minutes, minutes_to_close, resting < limit)
		if routine.is_on_break() != was_on_break:
			resting += -1 if was_on_break else 1
		_change_strain(routine, recovery, wear)
	if office.members > 0:
		_step_crowd(office, office.members, limit - resting, minutes)
		_change_strain(office.slot.crowd, recovery, wear)


## Most people are far from needing a break most of the time. They work in one go until they might
## need one, or until the next full hour, which saves most of the steps. Returns false without doing
## anything for everybody else.
func _book_hour(post: StaffPost, minutes: float, minutes_after: float, recovery: float) -> bool:
	var routine: RoutineData = post.employee.routine
	var steps: float = 1.0 + minutes_after / minutes
	var safe_level: float = _get_seek_level(post)
	for need_id: String in _need_ids:
		var loss: float = float(_drains[need_id]) * minutes / 60.0
		steps = minf(steps, floorf((float(routine.needs[need_id]) - safe_level) / loss))
	if steps < 1.0:
		return false
	var total: float = steps * minutes
	_drain(routine, total)
	routine.is_waiting = false
	routine.worked_minutes += total if post.is_reachable else 0.0
	routine.strain = maxf(routine.strain - recovery * total / minutes, 0.0)
	routine.booked_minutes = total - minutes
	return true


## Without any place to rest there is nothing to decide. People go on until the next full hour, or
## until one more need becomes critical.
func _endure_hour(post: StaffPost, minutes: float, minutes_after: float, recovery: float, wear: float) -> void:
	var routine: RoutineData = post.employee.routine
	var steps: float = 1.0 + minutes_after / minutes
	var critical: int = 0
	for need_id: String in _need_ids:
		var level: float = float(routine.needs[need_id])
		var loss: float = float(_drains[need_id]) * minutes / 60.0
		if level - loss < _critical_below:
			critical += 1
		else:
			steps = minf(steps, floorf((level - _critical_below) / loss))
	_drain(routine, steps * minutes)
	routine.is_waiting = false
	routine.worked_minutes += steps * minutes if post.is_reachable else 0.0
	if critical > 0:
		routine.strain = minf(routine.strain + wear * critical * steps, 100.0)
	else:
		routine.strain = maxf(routine.strain - recovery * steps, 0.0)
	routine.booked_minutes = (steps - 1.0) * minutes


## Breaks end when the furniture they were for is gone.
func _count_taken(office: FloorOffice) -> int:
	var count: int = 0
	for spot: RestSpot in office.rest_spots:
		spot.taken = 0
	for post: StaffPost in office.named_posts:
		var routine: RoutineData = post.employee.routine
		if routine.booked_minutes > 0.0 or not routine.is_on_break():
			continue
		if routine.state != RoutineData.RETURNING:
			var spot: RestSpot = _find_spot(office, routine.spot)
			if spot == null or not spot.needs.has(routine.need_id):
				cancel_break(routine)
				continue
			spot.taken += 1
		count += 1
	return count


func _step_person(
	post: StaffPost, office: FloorOffice, minutes: float, minutes_to_close: float, may_leave: bool
) -> void:
	var routine: RoutineData = post.employee.routine
	if routine.state == RoutineData.AWAY or routine.needs.size() != _need_ids.size():
		start_day(routine)
	var left: float = minutes
	for _transition: int in MAX_TRANSITIONS:
		if left <= 0.0:
			return
		if routine.state == RoutineData.WORKING:
			if may_leave and minutes_to_close > _quiet_minutes and _start_break(post, office):
				may_leave = false
				continue
			# Whoever cannot get to the desk waits, and gets hungry all the same.
			routine.worked_minutes += left if post.is_reachable else 0.0
			_drain(routine, left)
			return
		var passed: float = minf(left, routine.minutes_left)
		routine.minutes_left -= passed
		left -= passed
		if routine.state == RoutineData.RESTING:
			var gain: float = float(_find_spot(office, routine.spot).needs[routine.need_id])
			var level: float = float(routine.needs[routine.need_id]) + gain * passed / float(_breaks["visit_minutes"])
			routine.needs[routine.need_id] = minf(level, 100.0)
		if routine.minutes_left <= 0.0:
			_finish_stage(post, office)


func _finish_stage(post: StaffPost, office: FloorOffice) -> void:
	var routine: RoutineData = post.employee.routine
	match routine.state:
		RoutineData.GOING:
			routine.state = RoutineData.RESTING
			routine.minutes_left = float(_breaks["visit_minutes"])
		RoutineData.RESTING:
			var here: RestSpot = _find_spot(office, routine.spot)
			here.taken -= 1
			var next: RestSpot = _choose_spot(routine, office, float(_breaks["chain_below"]))
			if next != null:
				_walk_to(routine, next, office, here.cell)
			else:
				routine.state = RoutineData.RETURNING
				routine.minutes_left = _get_walk_minutes(office, here.cell, post.cell)
		_:
			cancel_break(routine)


func _start_break(post: StaffPost, office: FloorOffice) -> bool:
	var routine: RoutineData = post.employee.routine
	routine.is_waiting = false
	var lowest: float = 100.0
	for need_id: String in _need_ids:
		lowest = minf(lowest, float(routine.needs[need_id]))
	if lowest >= _seek_below + _seek_stagger or not post.is_reachable:
		return false
	if lowest >= _get_seek_level(post):
		return false
	var spot: RestSpot = null
	if _has_free_spot(office):
		spot = _choose_spot(routine, office, float(_breaks["chain_below"]))
	if spot == null:
		routine.is_waiting = not office.rest_spots.is_empty()
		return false
	_walk_to(routine, spot, office, post.cell)
	return true


func _has_free_spot(office: FloorOffice) -> bool:
	for spot: RestSpot in office.rest_spots:
		if spot.taken < spot.places:
			return true
	return false


## Everybody gets tired at a slightly different level, so the office never empties at once.
func _get_seek_level(post: StaffPost) -> float:
	if post.seek_level < 0.0:
		post.seek_level = _seek_below + _seek_stagger * (float(posmod(post.employee.employee_id.hash(), 1000)) / 500.0 - 1.0)
	return post.seek_level


## The best free spot for the lowest need, or for the next one when that has to wait.
func _choose_spot(routine: RoutineData, office: FloorOffice, below: float) -> RestSpot:
	var best: RestSpot = null
	var best_level: float = below
	var best_need: String = ""
	for need_id: String in _need_ids:
		var level: float = float(routine.needs[need_id])
		if level >= best_level:
			continue
		var found: RestSpot = null
		for spot: RestSpot in office.rest_spots:
			if spot.is_free() and spot.needs.has(need_id):
				if found == null or float(spot.needs[need_id]) > float(found.needs[need_id]):
					found = spot
		if found != null:
			best = found
			best_level = level
			best_need = need_id
	if best != null:
		routine.need_id = best_need
	return best


func _walk_to(routine: RoutineData, spot: RestSpot, office: FloorOffice, from: Vector2i) -> void:
	spot.taken += 1
	routine.spot = spot.cell
	routine.state = RoutineData.GOING
	routine.minutes_left = _get_walk_minutes(office, from, spot.cell)


func _get_walk_minutes(office: FloorOffice, from: Vector2i, to: Vector2i) -> float:
	var cells: int = office.plan.get_distance(from, to)
	return maxf(float(cells if cells >= 0 else WALK_FALLBACK_CELLS), 1.0) / float(_breaks["walk_cells_per_minute"])


func _find_spot(office: FloorOffice, cell: Vector2i) -> RestSpot:
	for spot: RestSpot in office.rest_spots:
		if spot.cell == cell:
			return spot
	return null


func _drain(routine: RoutineData, minutes: float) -> void:
	var needs: Dictionary = routine.needs
	for need_id: String in _need_ids:
		needs[need_id] = maxf(float(needs[need_id]) - float(_drains[need_id]) * minutes / 60.0, 0.0)


## Every need below the critical level wears people out, and a step without one lets them recover.
func _change_strain(routine: RoutineData, recovery: float, wear: float) -> void:
	var critical: int = 0
	var needs: Dictionary = routine.needs
	for need_id: String in _need_ids:
		if float(needs[need_id]) < _critical_below:
			critical += 1
	if critical > 0:
		routine.strain = minf(routine.strain + wear * critical, 100.0)
	elif routine.strain > 0.0:
		routine.strain = maxf(routine.strain - recovery, 0.0)


## The people without a name take breaks as a stream: as many at once as it takes to stay fresh,
## but never more than there are places.
func _step_crowd(office: FloorOffice, members: int, places: int, minutes: float) -> void:
	var crowd: RoutineData = office.slot.crowd
	if crowd.state == RoutineData.AWAY or crowd.needs.size() != _need_ids.size():
		start_day(crowd)
	var config: Dictionary = _rules["crowd"]
	var total: float = 0.0
	var gains: Dictionary = {}
	var left: float = maxf(float(places), 0.0)
	for need_id: String in _need_ids:
		var free_places: int = 0
		var strength: float = 0.0
		for spot: RestSpot in office.rest_spots:
			if spot.needs.has(need_id):
				var free: int = maxi(spot.places - spot.taken, 0)
				free_places += free
				strength += free * float(spot.needs[need_id]) / float(_breaks["visit_minutes"])
		if free_places == 0:
			continue
		strength /= free_places
		var drain: float = float(_drains[need_id]) / 60.0
		var urgency: float = (100.0 - float(crowd.needs[need_id])) / (100.0 - float(config["comfortable_level"]))
		var wanted: float = members * drain / strength * clampf(urgency, 0.0, 2.0)
		var resting: float = minf(minf(wanted, float(free_places)), left)
		left -= resting
		total += resting
		gains[need_id] = resting * strength / members
	for need_id: String in _need_ids:
		var level: float = float(crowd.needs[need_id]) + float(gains.get(need_id, 0.0)) * minutes
		level -= float(_drains[need_id]) / 60.0 * minutes * (1.0 - total / members)
		crowd.needs[need_id] = clampf(level, 0.0, 100.0)
	crowd.on_break = total
	crowd.worked_minutes += minutes * maxf(1.0 - total * (1.0 + float(config["walk_overhead"])) / members, 0.0)
