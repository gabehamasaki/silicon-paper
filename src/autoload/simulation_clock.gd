extends Node
## Converts real time into simulated minutes and broadcasts calendar boundaries through EventBus.
## Every payload carries the date that was just entered, not the one that ended.

var speed_multiplier: float = 0.0
var is_running: bool = false

var _speed_multipliers: Array[float] = []
var _real_seconds_per_game_minute: float = 0.0
var _max_minutes_per_frame: int = 0
var _accumulated_minutes: float = 0.0


func _ready() -> void:
	var config: Dictionary = DataLoader.get_section("simulation_config", "clock")
	_speed_multipliers.assign(config.get("speed_multipliers", []))
	_real_seconds_per_game_minute = float(config.get("real_seconds_per_game_minute", 0.0))
	_max_minutes_per_frame = int(config.get("max_minutes_per_frame", 0))
	speed_multiplier = float(config.get("default_speed_multiplier", 0.0))
	if _real_seconds_per_game_minute <= 0.0:
		push_error("SimulationClock: real_seconds_per_game_minute must be positive")


func _process(delta: float) -> void:
	if not is_running or speed_multiplier <= 0.0 or _real_seconds_per_game_minute <= 0.0:
		return
	_accumulated_minutes += delta * speed_multiplier / _real_seconds_per_game_minute
	var whole_minutes: int = mini(int(_accumulated_minutes), _max_minutes_per_frame)
	if whole_minutes <= 0:
		return
	# Time beyond the frame cap is dropped so a long stall cannot cause a burst of simulation.
	_accumulated_minutes = fposmod(_accumulated_minutes, 1.0)
	advance_minutes(whole_minutes)


func start() -> void:
	is_running = true


func stop() -> void:
	is_running = false


func get_speed_multipliers() -> Array[float]:
	return _speed_multipliers.duplicate()


## Accepts only multipliers listed in data/simulation_config.json. 0.0 pauses the simulation.
func set_speed(new_multiplier: float) -> bool:
	if not _speed_multipliers.has(new_multiplier):
		push_warning("SimulationClock: unsupported speed multiplier %s" % new_multiplier)
		return false
	if new_multiplier != speed_multiplier:
		speed_multiplier = new_multiplier
		EventBus.simulation_speed_changed.emit(speed_multiplier)
	return true


## Advances the simulation deterministically, independent of real time.
func advance_minutes(minute_count: int) -> void:
	for _step: int in range(minute_count):
		var clock: WorldClockState = GameState.world_clock
		var boundary: WorldClockState.Boundary = clock.advance_one_minute()
		EventBus.minute_passed.emit(clock.total_minutes)
		if boundary >= WorldClockState.Boundary.HOUR:
			EventBus.hour_passed.emit(clock.hour, clock.day)
		if boundary >= WorldClockState.Boundary.DAY:
			EventBus.day_passed.emit(clock.day, clock.month, clock.year)
		if boundary >= WorldClockState.Boundary.MONTH:
			EventBus.month_passed.emit(clock.month, clock.year)
		if boundary >= WorldClockState.Boundary.QUARTER:
			EventBus.quarter_passed.emit(clock.get_quarter(), clock.year)
