extends HeadlessTestCase
## Phase 1 scope: layer 1, the founder's perk tree. Layers 2 and 3 are added in Phase 3.

var _session: GameSession


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 1)


func test_unlocking_needs_points_and_prerequisites() -> bool:
	check_equal(_get_status("perk_deep_work"), ResearchEngine.UnlockStatus.NOT_ENOUGH_POINTS, "Without points")
	_session.founder.perk_points = 3
	check_equal(_get_status("perk_pitch_master"), ResearchEngine.UnlockStatus.MISSING_PREREQUISITE, "Without prerequisite")
	check(not _session.unlock_perk("perk_pitch_master"), "Locked perk is refused")
	check(_session.unlock_perk("perk_deep_work"), "First perk unlocks")
	check_equal(_session.founder.perk_points, 2, "Points are spent")
	check(not _session.unlock_perk("perk_deep_work"), "A perk unlocks only once")
	check(_session.unlock_perk("perk_pitch_master"), "Second perk unlocks")
	check_equal(_get_status("perk_unknown"), ResearchEngine.UnlockStatus.UNKNOWN, "Unknown perk")
	return true


func test_perk_effects_apply() -> bool:
	var events: Array[Array] = []
	var on_unlocked: Callable = func(layer: String, entity_id: String, tech_id: String, _mode: String) -> void:
		events.append([layer, entity_id, tech_id])
	EventBus.research_unlocked.connect(on_unlocked)
	_session.founder.perk_points = 1
	_session.unlock_perk("perk_deep_work")
	EventBus.research_unlocked.disconnect(on_unlocked)
	check_equal(_session.effects.get_multiplier("focus_drain_mult"), 0.85, "Focus drain")
	check_equal(events, [["player", "founder", "perk_deep_work"]] as Array[Array], "research_unlocked payload")
	return true


func test_perks_belong_to_the_player() -> bool:
	_session.founder.perk_points = 1
	_session.unlock_perk("perk_deep_work")
	GameState.register_company(CompanyData.create("studio", "Studio", "games", 0.0))
	GameState.holding.remove_company("studio")
	check(_session.founder.unlocked_player_perks.has("perk_deep_work"), "Perks survive losing a company")
	return true


func _get_status(perk_id: String) -> ResearchEngine.UnlockStatus:
	return _session.research.get_player_perk_status(_session.founder, perk_id)
