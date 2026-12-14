extends HeadlessTestCase
## Fast travel takes the founder to the right place, the fare and the time, or explains why not.

const LOFT: String = "bldg_starter_loft"
const PREPARED_SLOT: String = "prepared_big_tech"

var _session: GameSession


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 5)
	_session.travel.arrive("interior_apartment", "", -1)
	_wait_until(10)


func test_every_stop_exists() -> bool:
	for mode: Dictionary in _session.travel.get_modes():
		for destination: Dictionary in _session.travel.get_destinations(str(mode["mode_id"])):
			var scene: PackedScene = load(str(SceneManager.find_location(str(destination["location_id"]))["scene"])) as PackedScene
			var location: Node = scene.instantiate()
			var path: String = "%s/%s" % [WorldLocation.SPAWN_POINTS_NODE, destination["spawn_point_id"]]
			check(location.has_node(path), "%s has %s" % [destination["location_id"], path])
			location.free()
			check(_session.travel.get_minutes(str(mode["mode_id"]), destination) > 0, "A trip takes time")
			check(_session.travel.get_cost(str(mode["mode_id"]), destination) > 0.0, "And money")
	return true


func test_a_trip_costs_time_and_money() -> bool:
	_session.founder.personal_cash = 100.0
	var destination: Dictionary = _session.travel.get_destination("metro", "station/pixel_quarter")
	var minutes: int = _session.travel.get_minutes("metro", destination)
	var cost: float = _session.travel.get_cost("metro", destination)
	var before: int = GameState.world_clock.hour * 60 + GameState.world_clock.minute
	check(_session.travel_to("metro", "station/pixel_quarter"), "The metro leaves")
	check_equal(GameState.world_clock.hour * 60 + GameState.world_clock.minute, before + minutes, "The clock moves on")
	check(is_equal_approx(_session.founder.personal_cash, 100.0 - cost), "The fare is paid")
	var near: Dictionary = _session.travel.get_destination("cab", "place/interior_techware")
	var far: Dictionary = _session.travel.get_destination("cab", "place/interior_bank")
	check(_session.travel.get_cost("cab", far) > _session.travel.get_cost("cab", near), "Another district costs more")
	return true


func test_blocked_trips_change_nothing() -> bool:
	_session.founder.personal_cash = 1000.0
	check(not _session.travel_to("metro", "place/interior_bank"), "The metro does not stop at the bank")
	check(not _session.travel_to("cab", "place/interior_apartment"), "The founder is already home")
	_session.founder.personal_cash = 1.0
	check(not _session.travel_to("cab", "place/interior_bank"), "No free rides")
	_session.founder.personal_cash = 1000.0
	_wait_until(3)
	var cash: float = _session.founder.personal_cash
	check(not _session.travel_to("metro", "station/silicon_row"), "The metro sleeps at night")
	check(not _session.travel_to("cab", "place/interior_bank"), "The bank sleeps as well")
	check_equal(GameState.world_clock.hour, 3, "No time passed")
	check_equal(_session.founder.personal_cash, cash, "No money was spent")
	return true


func test_cabs_stop_at_own_offices() -> bool:
	_session.founder.personal_cash = 1000000.0
	var office_id: String = "office/%s/0" % LOFT
	check(_session.travel.get_destination("cab", office_id).is_empty(), "Not at offices of strangers")
	var company: CompanyData = _session.operations.adopt_company("Roomy", "saas", 500000.0, 5.0)
	check(_session.operations.rent_floor(LOFT, 0, company), "A lease")
	check(not _session.travel.get_destination("cab", office_id).is_empty(), "Now there is a stop")
	_session.travel.arrive("office_floor", LOFT, 0)
	check_equal(
		_session.travel.get_blocker("cab", _session.travel.get_destination("cab", office_id)), "You are here.", "Already there"
	)
	return true


func test_the_phone_moves_the_founder() -> bool:
	var root: GameRoot = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(root)
	root.load_game(SaveManager.read_slot(PREPARED_SLOT))
	root._open_travel()
	check(root._company_os.visible, "The travel page opens")
	root._open_travel()
	check(not root._company_os.visible, "And closes with the same key")
	for destination_id: String in ["place/interior_bank", "office/bldg_silicon_tower/0", "office/bldg_apex_monolith/1"]:
		root._travel("cab", destination_id)
		var expected: Dictionary = GameSession.current.travel.get_destination("cab", destination_id)
		check_equal(root.get_place()["location_id"], expected["location_id"], "Arrived at %s" % destination_id)
		check_equal(root.get_place()["building_id"], expected["building_id"], "In the right building")
		check_equal(GameSession.current.travel.get_blocker("cab", expected), "You are here.", "The phone knows it")
	root._travel("metro", "station/pixel_quarter")
	check_equal(root.get_place()["location_id"], "city", "The metro arrives as well")
	check_equal(GameSession.current.travel.get_current_area(), "pixel_quarter", "In the right part of the city")
	check_equal(
		GameSession.current.travel.get_blocker("metro", GameSession.current.travel.get_destination("metro", "station/pixel_quarter")),
		"You are here.", "And does not go there again"
	)
	root.free()
	return true


func _wait_until(hour: int) -> void:
	while GameState.world_clock.hour != hour:
		SimulationClock.advance_minutes(60 - GameState.world_clock.minute)
