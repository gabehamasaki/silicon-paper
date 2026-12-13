class_name OrbFeed
extends RefCounted
## Hands points of the simulation out as orbs, a few at a time. Nothing is invented and nothing gets
## lost: what was released and what still waits always add up to what was received. Points that
## cannot leave in time join the next orb, which makes it bigger.

## Points per unit of every type. An orb stands for a whole number of units.
var _units: Dictionary = {}
## Units that still wait, by type.
var _pending: Dictionary = {}
## What waited when the running hour began.
var _hour_pending: Dictionary = {}
var _hour_total: float = 0.0
## Maps a type to the people who earned it. Each entry maps a source to what it still has to show.
var _sources: Dictionary = {}
## Units that may leave right now.
var _allowance: float = 0.0


func _init(units: Dictionary) -> void:
	_units = units


func get_unit(type_id: String) -> float:
	return float(_units.get(type_id, _units[PointEngine.DEFAULT_KEY]))


## Points of the type that have not been shown yet.
func get_waiting(type_id: String) -> float:
	return float(_pending.get(type_id, 0.0)) * get_unit(type_id)


func clear() -> void:
	_pending.clear()
	_hour_pending.clear()
	_sources.clear()
	_hour_total = 0.0
	_allowance = 0.0


## Call before the results of another hour arrive. Whoever earned the old ones may be gone by now.
func forget_sources() -> void:
	_sources.clear()


func receive(type_id: String, points: float, source: Variant) -> void:
	if points <= 0.0:
		return
	var units: float = points / get_unit(type_id)
	_pending[type_id] = float(_pending.get(type_id, 0.0)) + units
	if not _sources.has(type_id):
		_sources[type_id] = {}
	_sources[type_id][source] = float(_sources[type_id].get(source, 0.0)) + units


## Call after everything of an hour was received. It then leaves evenly over the next one.
func start_hour() -> void:
	_hour_pending = _pending.duplicate()
	_hour_total = 0.0
	for units: float in _pending.values():
		_hour_total += floorf(units)


## Lets the share of the hour that just passed leave.
func pass_time(hour_share: float) -> void:
	_allowance = minf(_allowance + _hour_total * hour_share, _hour_total)


## Lets everything leave as fast as it may.
func open() -> void:
	start_hour()
	_allowance = _hour_total


## The next orb: { "type_id", "value", "source" }, or an empty dictionary. can_show tells whether a
## source may show something right now.
func take(can_show: Callable) -> Dictionary:
	if _allowance < 1.0:
		return {}
	var best_type: String = ""
	var best_share: float = 0.0
	var best_source: Variant = null
	for type_id: String in _pending:
		var units: float = _pending[type_id]
		if units < 1.0:
			continue
		var share: float = units / maxf(float(_hour_pending.get(type_id, 1.0)), 1.0)
		if share <= best_share:
			continue
		var source: Variant = _find_source(type_id, can_show)
		if source != null:
			best_type = type_id
			best_share = share
			best_source = source
	if best_type.is_empty():
		# Nobody is at work. Their points wait without piling up into one huge orb.
		_allowance = minf(_allowance, 1.0)
		return {}
	var value: int = floori(minf(_allowance, float(_pending[best_type])))
	_allowance -= value
	_pending[best_type] -= value
	_sources[best_type][best_source] -= value
	return {"type_id": best_type, "value": value, "source": best_source}


## Whoever has the most left to show.
func _find_source(type_id: String, can_show: Callable) -> Variant:
	var sources: Dictionary = _sources.get(type_id, {})
	var best: Variant = null
	var most: float = -INF
	for source: Variant in sources:
		if float(sources[source]) > most and can_show.call(source):
			best = source
			most = sources[source]
	return best
