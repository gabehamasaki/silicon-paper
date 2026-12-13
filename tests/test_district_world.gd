extends HeadlessTestCase
## Location scenes match the data catalogs, and the game can be played from creation to bedtime.

const GAME_ROOT_PATH: String = "res://src/world/main/game_root.tscn"


func before_each() -> void:
	SimulationClock.stop()
	GameSession.start_new("Test Founder", "garage_hacker", {}, 1)


func test_doors_and_interactables_resolve() -> bool:
	for entry: Dictionary in DataLoader.get_entries("locations", "locations"):
		var location_id: String = entry["location_id"]
		var location: WorldLocation = _instantiate_location(location_id)
		check_equal(location.location_id, location_id, "Scene of %s" % location_id)
		var interactables: Array[Node] = location.find_children("*", "Node3D", true, false).filter(
			func(node: Node) -> bool: return node is InteractableComponent
		)
		check(not interactables.is_empty(), "%s has nothing to interact with" % location_id)
		for node: Node in interactables:
			var interactable: InteractableComponent = node as InteractableComponent
			check(not interactable.prompt.is_empty(), "%s/%s has no prompt" % [location_id, interactable.name])
			check(_is_payload_valid(interactable), "%s/%s has an invalid payload" % [location_id, interactable.name])
		location.free()
	return true


func test_npc_schedules_resolve_and_do_not_overlap() -> bool:
	for entry: Dictionary in DataLoader.get_entries("locations", "locations"):
		var location: WorldLocation = _instantiate_location(str(entry["location_id"]))
		for npc: Dictionary in DataLoader.get_entries("npcs", "npcs"):
			for slot: Dictionary in npc["schedule"]:
				if slot["location_id"] == entry["location_id"]:
					check(location.has_node("NpcSpots/%s" % slot["spot_id"]), "Spot %s is missing" % slot["spot_id"])
		location.free()
	for hour: int in range(24):
		var used_spots: Array[String] = []
		for npc: Dictionary in DataLoader.get_entries("npcs", "npcs"):
			for slot: Dictionary in npc["schedule"]:
				if hour >= int(slot["from_hour"]) and hour < int(slot["to_hour"]):
					var spot: String = "%s/%s" % [slot["location_id"], slot["spot_id"]]
					check(not used_spots.has(spot), "%s is used twice at %d:00" % [spot, hour])
					used_spots.append(spot)
	return true


func test_npcs_follow_their_schedule() -> bool:
	var location: WorldLocation = _instantiate_location("interior_byte_and_brew")
	tree.root.add_child(location)
	location.refresh_npcs(13)
	check(location.get_npc_actor("npc_bea_brewster") != null, "Bea works at 13:00")
	check(location.get_npc_actor("npc_otto_kernel") != null, "Otto is in the cafe at 13:00")
	location.refresh_npcs(3)
	check(location.get_npc_actor("npc_bea_brewster") == null, "Nobody is there at 03:00")
	location.free()
	return true


func test_daylight_curve() -> bool:
	check_equal(DayNightCycle.get_daylight(0.0), 0.0, "Midnight")
	check_equal(DayNightCycle.get_daylight(12.0), 1.0, "Noon")
	check_equal(DayNightCycle.get_daylight(23.0), 0.0, "Late evening")
	return true


func test_playable_flow() -> bool:
	GameSession.end_current()
	var game: GameRoot = (load(GAME_ROOT_PATH) as PackedScene).instantiate() as GameRoot
	tree.root.add_child(game)
	await tree.process_frame
	check(GameSession.current == null, "The game waits for the founder creator")
	game.start_game("Flow Tester", "garage_hacker", {})
	var session: GameSession = GameSession.current
	await tree.process_frame
	await tree.process_frame
	check(SimulationClock.is_running, "Time runs while exploring")
	var player: PlayerActor3D = game.get_node("Player") as PlayerActor3D
	check(player.is_input_enabled, "The founder can walk")

	EventBus.interaction_requested.emit("shop", "byte_and_brew", game)
	await tree.process_frame
	check(not SimulationClock.is_running and not player.is_input_enabled, "An open window pauses the game")
	(game.get_node("%ShopPanel") as ShopPanel).close()
	var company_os: CompanyOs = game.get_node("%CompanyOs") as CompanyOs
	for tab_name: String in CompanyOs.TABS:
		company_os.open()
		company_os._select_tab(tab_name)
	company_os.close()

	game.enter_location("interior_byte_and_brew", "from_street")
	await tree.process_frame
	EventBus.interaction_requested.emit("npc", "npc_bea_brewster", game)
	check(session.dialogue != null, "Talking starts a dialogue")
	check((game.get_node("%DialogueOverlay") as DialogueOverlay).visible, "Dialogue box is visible")
	session.end_dialogue()

	session.accept_contract(session.freelance.offers[0].contract_id)
	check(session.start_work("cafe_desk", 60), "Work starts")
	var minute_before: int = GameState.world_clock.total_minutes
	for _frame: int in range(600):
		if session.activity == null:
			break
		await tree.create_timer(0.02).timeout
	check(session.activity == null, "Work session ends by itself")
	check(GameState.world_clock.total_minutes >= minute_before + 60, "Work takes time")
	game.free()
	check(GameSession.current == null, "Leaving the game ends the session")
	return true


func _instantiate_location(location_id: String) -> WorldLocation:
	var entry: Dictionary = DataLoader.find_entry("locations", "locations", "location_id", location_id)
	return (load(str(entry["scene"])) as PackedScene).instantiate() as WorldLocation


func _is_payload_valid(interactable: InteractableComponent) -> bool:
	var payload_id: String = interactable.payload_id
	match interactable.interaction_type:
		InteractableComponent.TYPE_DOOR:
			var target: WorldLocation = _instantiate_location(payload_id.get_slice("/", 0))
			var is_valid: bool = target.has_node("SpawnPoints/%s" % payload_id.get_slice("/", 1))
			target.free()
			return is_valid
		InteractableComponent.TYPE_WORKSPACE:
			return not DataLoader.find_entry("locations", "workspaces", "workspace_id", payload_id).is_empty()
		InteractableComponent.TYPE_SHOP:
			return not DataLoader.find_entry("shops", "shops", "shop_id", payload_id).is_empty()
		InteractableComponent.TYPE_BUILDING:
			return not DataLoader.find_entry("locations", "building_entrances", "building_id", payload_id).is_empty()
		InteractableComponent.TYPE_NOTICE:
			return not DataLoader.find_entry("locations", "notices", "notice_id", payload_id).is_empty()
		_:
			return InteractableComponent.TYPES.has(interactable.interaction_type)
