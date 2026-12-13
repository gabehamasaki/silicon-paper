extends HeadlessTestCase
## Verifies calendar math, EventBus time signals and real-time pacing.


func before_each() -> void:
	SimulationClock.stop()
	GameState.start_new_game("Test Founder", "garage_hacker")


func test_clock_starts_at_configured_date() -> bool:
	var start: Dictionary = DataLoader.get_section("simulation_config", "clock")["start"]
	var clock: WorldClockState = GameState.world_clock
	check_equal(clock.hour, int(start["hour"]), "Start hour")
	check_equal(clock.day, int(start["day"]), "Start day")
	check_equal(clock.year, int(start["year"]), "Start year")
	check_equal(clock.get_quarter(), 1, "Start quarter")
	return true


func test_signals_fire_once_per_boundary() -> bool:
	var config: Dictionary = DataLoader.get_section("simulation_config", "clock")
	var days_per_quarter: int = int(config["days_per_month"]) * int(config["months_per_quarter"])
	var hours_per_quarter: int = days_per_quarter * int(config["hours_per_day"])
	var minutes_per_quarter: int = hours_per_quarter * int(config["minutes_per_hour"])
	var counts: Dictionary = {"minute": 0, "hour": 0, "day": 0, "month": 0, "quarter": 0}
	var on_minute: Callable = func(_total: int) -> void: counts["minute"] += 1
	var on_hour: Callable = func(_hour: int, _day: int) -> void: counts["hour"] += 1
	var on_day: Callable = func(_day: int, _month: int, _year: int) -> void: counts["day"] += 1
	var on_month: Callable = func(_month: int, _year: int) -> void: counts["month"] += 1
	var on_quarter: Callable = func(_quarter: int, _year: int) -> void: counts["quarter"] += 1
	EventBus.minute_passed.connect(on_minute)
	EventBus.hour_passed.connect(on_hour)
	EventBus.day_passed.connect(on_day)
	EventBus.month_passed.connect(on_month)
	EventBus.quarter_passed.connect(on_quarter)
	SimulationClock.advance_minutes(minutes_per_quarter)
	EventBus.minute_passed.disconnect(on_minute)
	EventBus.hour_passed.disconnect(on_hour)
	EventBus.day_passed.disconnect(on_day)
	EventBus.month_passed.disconnect(on_month)
	EventBus.quarter_passed.disconnect(on_quarter)
	check_equal(counts["minute"], minutes_per_quarter, "minute_passed count")
	check_equal(counts["hour"], hours_per_quarter, "hour_passed count")
	check_equal(counts["day"], days_per_quarter, "day_passed count")
	check_equal(counts["month"], int(config["months_per_quarter"]), "month_passed count")
	check_equal(counts["quarter"], 1, "quarter_passed count")
	check_equal(GameState.world_clock.get_quarter(), 2, "Quarter after advancing")
	return true


func test_year_rolls_over() -> bool:
	var config: Dictionary = DataLoader.get_section("simulation_config", "clock")
	var clock: WorldClockState = WorldClockState.from_config(config)
	var first_year: int = clock.year
	clock.month = int(config["months_per_year"])
	clock.day = int(config["days_per_month"])
	clock.hour = int(config["hours_per_day"]) - 1
	clock.minute = int(config["minutes_per_hour"]) - 1
	check_equal(clock.advance_one_minute(), WorldClockState.Boundary.QUARTER, "Year end is also a quarter boundary")
	check_equal([clock.minute, clock.hour, clock.day, clock.month], [0, 0, 1, 1], "Date after rollover")
	check_equal(clock.year, first_year + 1, "Year after rollover")
	return true


func test_real_time_pacing_and_pause() -> bool:
	var seconds_per_minute: float = DataLoader.get_section("simulation_config", "clock")["real_seconds_per_game_minute"]
	var original_speed: float = SimulationClock.speed_multiplier
	var clock: WorldClockState = GameState.world_clock
	SimulationClock.start()
	check(SimulationClock.set_speed(1.0), "Speed 1.0 is supported")
	SimulationClock._process(seconds_per_minute * 10.0)
	check_equal(clock.total_minutes, 10, "Minutes at normal speed")
	SimulationClock.set_speed(2.0)
	SimulationClock._process(seconds_per_minute * 10.0)
	check_equal(clock.total_minutes, 30, "Minutes at double speed")
	SimulationClock.set_speed(0.0)
	SimulationClock._process(seconds_per_minute * 10.0)
	check_equal(clock.total_minutes, 30, "Minutes while paused")
	SimulationClock.set_speed(original_speed)
	SimulationClock.stop()
	return true
