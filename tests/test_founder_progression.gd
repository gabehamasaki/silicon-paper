extends HeadlessTestCase
## Vitals, burnout, sleep, skills, milestones, debt and shopping of the founder.

const MINUTES_PER_DAY: int = 1440

var _session: GameSession


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 1)
	_session.founder.installed_hardware["computer"] = "pc_brickpad_refurbished"


func test_appearance_overrides_are_kept() -> bool:
	var session: GameSession = GameSession.start_new("Look", "garage_hacker", {"top": "top_cyan_tee"}, 1)
	check_equal(session.founder.appearance["top"], "top_cyan_tee", "Chosen part")
	check(session.founder.appearance.has("shoes"), "Other slots keep their defaults")
	return true


func test_sleep_restores_vitals_and_ends_at_wake_hour() -> bool:
	GameState.world_clock.hour = 23
	GameState.world_clock.minute = 30
	_session.founder.set_vitals(10.0, 10.0, 50.0)
	var minutes: int = _session.get_minutes_until_wake()
	check_equal(minutes, 510, "Minutes from 23:30 to 08:00")
	check(_session.start_sleep(minutes), "Sleep starts")
	SimulationClock.advance_minutes(minutes)
	check(_session.activity == null, "Founder wakes up")
	check_equal([GameState.world_clock.hour, GameState.world_clock.minute], [8, 0], "Wake-up time")
	check(_session.founder.energy > 90.0 and _session.founder.focus > 90.0, "Energy and focus are restored")
	check(_session.founder.stress < 10.0, "Stress drops")
	return true


func test_burnout_lasts_configured_days_and_blocks_work() -> bool:
	_session.founder.set_vitals(100.0, 100.0, 99.9)
	_session.accept_contract(_session.freelance.offers[0].contract_id)
	check(_session.start_work("home_desk", 240), "Work starts")
	SimulationClock.advance_minutes(5)
	check(_session.founder.is_burned_out(), "Maximum stress causes burnout")
	check(_session.activity == null, "Burnout interrupts work")
	check(not _session.start_work("home_desk", 60), "Work is blocked during burnout")
	SimulationClock.advance_minutes(3 * MINUTES_PER_DAY - 10)
	check(_session.founder.is_burned_out(), "Still burned out just before three days")
	SimulationClock.advance_minutes(10)
	check(not _session.founder.is_burned_out(), "Burnout ends after three days")
	check(_session.founder.stress < 50.0, "Stress is reset after burnout")
	return true


func test_levels_award_perk_points() -> bool:
	var config: Dictionary = DataLoader.get_section("simulation_config", "founder")
	var levels_needed: int = int(config["skill_levels_per_perk_point"])
	var start_level: int = _session.founder.get_skill("leadership")
	for _level: int in range(levels_needed):
		var xp: float = _session.founder_engine.get_xp_to_next_level("leadership")
		check_equal(_session.founder_engine.grant_xp("leadership", xp), 1, "Exact experience gives one level")
	check_equal(_session.founder.get_skill("leadership"), start_level + levels_needed, "Skill level")
	check_equal(_session.founder.perk_points, 1, "Perk points")
	_session.founder_engine.grant_xp("leadership", 1000000.0)
	check_equal(_session.founder.get_skill("leadership"), int(config["skill_max"]), "Skill is capped")
	return true


func test_living_costs_and_debt() -> bool:
	_session.founder.personal_cash = 10.0
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	check(_session.founder.personal_cash < 0.0, "Living costs can cause debt")
	check(_session.founder.stress > 0.0, "Debt raises stress")
	check_equal(_session.get_day_number(), 2, "Day number")
	return true


func test_shopping() -> bool:
	_session.founder.personal_cash = 800.0
	_session.founder.set_vitals(50.0, 50.0, 50.0)
	check(_session.buy_consumable("espresso"), "Coffee is bought")
	check(_session.founder.energy > 50.0, "Coffee gives energy")
	check(not _session.buy_hardware("gpu_gvidia_fx5080"), "Too expensive hardware is refused")
	check(_session.buy_hardware("cpu_intellix_kora_u9"), "Affordable hardware is bought")
	check(not _session.buy_hardware("cpu_intellix_kora_u9"), "The same part is not sold twice")
	check_equal(_session.founder.personal_cash, 76.0, "Cash after shopping")
	check(_session.founder.completed_milestones.has("first_hardware"), "Hardware milestone")
	return true


func test_new_session_replaces_the_old_one() -> bool:
	var old_founder: FounderData = _session.founder
	var second: GameSession = GameSession.start_new("Second", "product_founder", {}, 2)
	SimulationClock.advance_minutes(60)
	check_equal(old_founder.energy, 100.0, "The previous session no longer receives time")
	check(second.founder.energy < 100.0, "The new session receives time")
	return true
