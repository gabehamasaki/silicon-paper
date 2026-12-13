extends HeadlessTestCase
## The playtest menu opens with F1 and its shortcuts do what they say.

var _root: GameRoot
var _panel: DebugPanel
var _session: GameSession


func test_debug_menu() -> bool:
	SimulationClock.stop()
	_root = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(_root)
	_root.start_game("Test Founder", "garage_hacker", {})
	await tree.process_frame
	_session = GameSession.current
	_panel = _root._debug_panel
	_root._is_transitioning = false
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_F1
	key.pressed = true
	tree.root.push_input(key)
	check(_panel.visible, "F1 opens the menu")

	var cash: float = _session.founder.personal_cash
	_press("+$10,000")
	check_equal(_session.founder.personal_cash, cash + 10000.0, "Cash is added")
	_session.founder.set_vitals(0.0, 0.0, 100.0)
	_session.founder.burnout_minutes_left = 500
	_press("Restore all")
	check_equal(_session.founder.energy, 100.0, "Energy is full")
	check(not _session.founder.is_burned_out() and _session.founder.stress == 0.0, "Burnout is over")
	var skill: int = _session.founder.get_skill("engineering")
	_press("All skills +10")
	check_equal(_session.founder.get_skill("engineering"), mini(skill + 10, 100), "Skills rise")
	_session.accept_contract(_session.freelance.offers[0].contract_id)
	_panel._rebuild()
	_press("Finish contract")
	check_equal(_session.founder.get_stat("contracts_completed"), 1.0, "The contract is delivered")

	var operations: CompanyOperations = _session.operations
	operations.found_company("Studio", "games", 1000.0)
	operations.start_project(operations.projects.create_draft("games"))
	_panel._rebuild()
	_press("Finish development")
	check_equal(operations.get_active_project().stage, ProjectData.Stage.POLISH, "The project can launch")
	_press("Fix all bugs")
	check_equal(operations.get_active_project().bugs, 0, "Bugs are gone")
	var day: int = _session.get_day_number()
	_press("+7 days")
	check_equal(_session.get_day_number(), day + 7, "Time passes")
	check(not _session.founder.is_burned_out(), "Skipping time does not exhaust the founder")
	_press("Next awards night")
	check(SceneManager.is_open("interior_awards_hall", GameState.world_clock.hour), "The awards are tonight")

	_panel._on_teleport_pressed("interior_awards_hall", "")
	check(not _panel.visible, "Travelling closes the menu")
	await tree.create_timer(GameRoot.FADE_SECONDS * 3.0).timeout
	check_equal(_root._scene_manager.get_location().location_id, "interior_awards_hall", "The founder arrives")
	SimulationClock.stop()
	_root.free()
	return true


func _press(text: String) -> void:
	_panel._rebuild()
	for button: Button in _panel.find_children("*", "Button", true, false):
		if button.text == text:
			check(not button.disabled, "'%s' is enabled" % text)
			button.pressed.emit()
			return
	check(false, "No button '%s'" % text)
