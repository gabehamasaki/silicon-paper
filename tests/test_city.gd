extends HeadlessTestCase
## The open city: nothing stands in anything else, every place can be walked to, and the streets are alive.

const CELL: float = 0.5
## Half the width of somebody on foot, with a little room to spare.
const BODY: float = 0.3
const OVERLAP_TOLERANCE: float = 0.05
const PREPARED_SLOT: String = "prepared_big_tech"

var _map: CityMap
var _city: CityLocation


func before_each() -> void:
	SimulationClock.stop()
	GameSession.start_new("Test Founder", "garage_hacker", {}, 3)
	_map = CityMap.new()


func test_the_plan_is_complete() -> bool:
	var area_ids: Array[String] = []
	for area: Dictionary in DataLoader.get_entries(CityMap.CATALOG_NAME, "areas"):
		area_ids.append(str(area["area_id"]))
	check_equal(area_ids.size(), 6, "Six areas")
	var keys: Array[String] = []
	for building: Dictionary in CityMap.get_buildings():
		check(not keys.has(str(building["building_key"])), "%s is there once" % building["building_key"])
		keys.append(str(building["building_key"]))
		check(ModelLibrary.has_model(str(building["model"])), "%s has its model" % building["building_key"])
		check(not _map.get_solid_rule(str(building["model"])).is_empty(), "%s has walls" % building["building_key"])
	for placement: Dictionary in _map.placements:
		check(ModelLibrary.has_model(str(placement["model"])), "Model %s exists" % placement["model"])
	for entry: Dictionary in DataLoader.get_entries("locations", "building_entrances"):
		var door: Vector2 = CityMap.find_door("", str(entry["building_id"]))
		check(door.is_finite(), "%s has a door" % entry["building_id"])
		check_equal(CityMap.get_area_id(door), entry["area_id"], "%s stands in its area" % entry["building_id"])
	for place: Dictionary in DataLoader.get_entries("travel_rules", "places"):
		var door: Vector2 = CityMap.find_door(str(place["location_id"]), "")
		check_equal(CityMap.get_area_id(door), place["area_id"], "%s stands in its area" % place["location_id"])
	for station: Dictionary in CityMap.get_stations():
		check_equal(CityMap.get_area_id(CityMap.to_place(station["at"])), station["area_id"], "%s" % station["label"])
	return true


func test_nothing_stands_in_a_building_or_on_a_road() -> bool:
	var solids: Array[Dictionary] = _map.get_solids()
	var building_count: int = CityMap.get_buildings().size() + CityMap.get_stations().size()
	for index: int in range(solids.size()):
		var corners: PackedVector2Array = _get_corners(solids[index], -OVERLAP_TOLERANCE)
		for other: int in range(mini(index, building_count)):
			check(
				Geometry2D.intersect_polygons(corners, _get_corners(solids[other], -OVERLAP_TOLERANCE)).is_empty(),
				"%s at %s is clear of %s at %s" % [
					solids[index]["model"], solids[index]["place"], solids[other]["model"], solids[other]["place"]
				]
			)
		for road: Dictionary in _map.get_data()["roads"]:
			check(
				Geometry2D.intersect_polygons(corners, _to_polygon(CityMap.to_rect(road["rect"]))).is_empty(),
				"%s at %s is not on the road" % [solids[index]["model"], solids[index]["place"]]
			)
	return true


func test_every_place_can_be_walked_to() -> bool:
	var reached: Dictionary = _walk_everywhere(_map.get_spawns()["from_apartment"])
	for spawn_id: String in _map.get_spawns():
		check(_is_reached(reached, _map.get_spawns()[spawn_id], 0.0), "%s can be walked to" % spawn_id)
	for spot: Dictionary in _map.get_data()["npc_spots"]:
		check(_is_reached(reached, CityMap.to_place(spot["at"]), 1.0), "%s can be walked to" % spot["spot_id"])
	var city: CityLocation = _instantiate()
	for node: Node in city.get_node("Interactables").get_children():
		var interactable: InteractableComponent = node as InteractableComponent
		var place: Vector2 = Vector2(interactable.position.x, interactable.position.z)
		check(_is_reached(reached, place, interactable.radius), "%s at %s can be used" % [interactable.name, place])
		var use_point: Marker3D = interactable.get_use_point()
		if use_point != null:
			var seat: Vector2 = place + Vector2(use_point.position.x, use_point.position.z)
			check(_is_reached(reached, seat, 0.0), "The spot in front of %s is free" % interactable.name)
	city.free()
	for event: Dictionary in DataLoader.get_entries(CommunityEngine.CATALOG, "events"):
		var gathering: CityGathering = CityGathering.new()
		tree.root.add_child(gathering)
		gathering.show_event(event)
		var guests: Array[String] = GameSession.current.communities.get_guest_ids(event)
		var posts: Dictionary[String, Dictionary] = gathering.get_posts(event, guests)
		for person_id: String in posts:
			check(_is_reached(reached, posts[person_id]["place"], 0.3), "%s: the spot at %s is free" % [event["event_id"], posts[person_id]["place"]])
		gathering.free()
	for route: Dictionary in _map.get_data()["crowd"]["routes"]:
		var path: CityPath = CityPath.from_points(route["points"], bool(route["is_loop"]))
		var steps: int = int(path.length)
		for step: int in range(steps):
			check(_is_reached(reached, path.get_place(float(step)), 0.6), "Nobody walks through things at %s" % path.get_place(float(step)))
			for solid: Dictionary in _map.get_solids():
				var local: Vector2 = (path.get_place(float(step)) - (solid["place"] as Vector2)).rotated(deg_to_rad(float(solid["yaw"])))
				var size: Vector3 = solid["size"]
				var is_inside: bool = absf(local.x) < size.x * 0.5 and absf(local.y) < size.z * 0.5
				check(not is_inside, "Nobody walks through the %s at %s" % [solid["model"], solid["place"]])
	var bounds: Rect2 = CityMap.to_rect(_map.get_data()["bounds"]).grow(0.5)
	for cell: Vector2i in reached:
		if not bounds.has_point(Vector2(cell) * CELL):
			check(false, "Nobody leaves the city at %s" % (Vector2(cell) * CELL))
			break
	return true


func test_the_scene_matches_the_plan() -> bool:
	_open_city()
	for spawn_id: String in _map.get_spawns():
		check(_city.has_node("SpawnPoints/%s" % spawn_id), "%s exists" % spawn_id)
	check_equal(_city.get_node("Buildings").get_child_count(), CityMap.get_buildings().size() + CityMap.get_stations().size(), "Every building")
	check_equal(
		_city.get_node("Props").get_child_count(),
		_map.placements.size() + DataLoader.get_entries(CityMap.CATALOG_NAME, "sign_boards").size(), "Everything else"
	)
	var cycle: DayNightCycle = _city.get_node("DayNightCycle") as DayNightCycle
	for node: Node in _city.get_node("Buildings").get_children():
		for pane: Node in node.find_children("window", "MeshInstance3D", true, false):
			check((pane as MeshInstance3D).material_override == cycle.window_material, "%s glows at night" % node.name)
	_city.free()
	return true


func test_cars_keep_their_distance_and_brake() -> bool:
	_open_city()
	var traffic: CityTraffic = _city.get_traffic()
	traffic.set_hour(12, true)
	var walker: Node3D = Node3D.new()
	tree.root.add_child(walker)
	walker.position = Vector3(-60.0, 0.0, 40.0)
	_city.visitor = walker
	_city.get_crowd().set_hour(3)
	_city.get_crowd().advance(0.0, Vector3.RIGHT)
	for _step: int in range(600):
		traffic.advance(0.05)
	var cars: Array[CityCar] = traffic.get_cars()
	var moved: int = cars.filter(func(car: CityCar) -> bool: return car.speed > 1.0).size()
	check(moved > cars.size() / 2, "Traffic flows: %d of %d" % [moved, cars.size()])
	for index: int in range(cars.size()):
		for other: int in range(index):
			check(cars[index].position.distance_to(cars[other].position) > 2.0, "Cars %d and %d do not touch" % [index, other])
	var car: CityCar = cars[0]
	var ahead: Vector2 = car.path.get_place(car.distance + 5.0)
	walker.position = Vector3(ahead.x, 0.0, ahead.y)
	for _step: int in range(60):
		traffic.advance(0.05)
	check(car.speed < 0.01, "The car waits for the founder")
	check(Vector2(car.position.x, car.position.z).distance_to(ahead) > 1.85, "And does not touch them")
	walker.position = Vector3(0.0, 0.0, 8.0)
	for _step: int in range(40):
		traffic.advance(0.05)
	check(car.speed > 1.0, "And drives on")
	traffic.set_hour(3, true)
	check(traffic.get_cars().filter(func(some: CityCar) -> bool: return some.visible).size() < cars.size() / 2, "Nights are quiet")
	walker.free()
	_city.free()
	return true


func test_people_come_and_go() -> bool:
	_open_city()
	var crowd: CityCrowd = _city.get_crowd()
	crowd.set_hour(12)
	var at_noon: int = crowd.get_visible_count()
	crowd.advance(1.0, Vector3.RIGHT)
	var before: PackedVector2Array = crowd.get_places().duplicate()
	crowd.advance(1.0, Vector3.RIGHT)
	check_equal(before.size(), at_noon, "Everybody is somewhere")
	for index: int in range(before.size()):
		check(before[index] != crowd.get_places()[index], "Walker %d walks" % index)
	crowd.set_hour(3)
	check(at_noon > 40 and crowd.get_visible_count() < at_noon / 4, "Noon is busier than the night")
	_city.free()
	return true


func test_walls_fade_in_front_of_the_founder() -> bool:
	_open_city()
	var fader: CityFader = _city.get_fader()
	var tower: Node3D = _city.get_node("Buildings/apex_monolith") as Node3D
	var to_camera: Vector3 = Basis.from_euler(Vector3(deg_to_rad(-32.0), deg_to_rad(45.0), 0.0)).z
	fader.look(tower.global_position + Vector3(-4.0, 0.0, -10.0), to_camera)
	fader.advance(1.0)
	check(fader.get_amount(tower) > 0.5, "The tower lets the founder be seen")
	fader.look(tower.global_position + Vector3(0.0, 0.0, 6.0), to_camera)
	fader.advance(1.0)
	check_equal(fader.get_amount(tower), 0.0, "And is solid again in front of it")
	_city.free()
	return true


func test_the_founder_explores_the_city() -> bool:
	var root: GameRoot = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(root)
	root.load_game(SaveManager.read_slot(PREPARED_SLOT))
	root.enter_location("city", "from_apartment")
	await tree.process_frame
	var travel: TravelEngine = GameSession.current.travel
	check_equal(travel.get_current_area(), "silicon_row", "The walk starts at home")
	check(root._player.run_multiplier > 1.0, "There is room to run")
	root._player.teleport(Vector3(0.0, 0.0, 9.0))
	root.get_node("SceneManager").call("get_location").call("_process", 1.0)
	check_equal(travel.get_current_area(), "kernel_park", "Areas change without a door")
	check_equal(root._hud._top_bar._location_label.text, "Kernel Park", "The strip tells the area")
	var camera: CameraController3D = root._camera_controller
	var yaw: float = camera.angle_yaw
	camera.turn(1)
	check(not is_equal_approx(camera.angle_yaw, yaw), "The view turns")
	for _step: int in range(40):
		camera.zoom(1)
	check_equal(camera.size_follow, float(_map.get_data()["camera"]["largest_size"]), "Zooming out has an end")
	root._open_travel()
	var views: Array[Node] = root._company_os.find_children("*", "Control", true, false).filter(
		func(node: Node) -> bool: return node is CityMapView
	)
	check_equal(views.size(), 1, "The phone shows a map")
	check((views[0] as CityMapView).marker.is_finite(), "With the founder on it")
	root._open_travel()
	root.enter_location("interior_byte_and_brew", "from_street")
	check_equal(camera.angle_yaw, yaw, "Rooms have their fixed view")
	check_equal(travel.get_current_area(), "silicon_row", "The cafe belongs to its area")
	check(travel.get_map_place().is_finite(), "And is on the map")
	root._update_player(GameSession.current)
	check_equal(root._player.run_multiplier, 1.0, "Nobody runs in the cafe")
	root.free()
	return true


func test_old_streets_lead_into_the_city() -> bool:
	for old_id: String in ["district_street", "district_pixel_quarter"]:
		var content: Dictionary = {"place": {"location_id": old_id, "building_id": "", "floor_index": -1, "position": Vector3(40.0, 0.0, -3.0)}}
		SaveMigrations.migrate(content, 5)
		var place: Dictionary = content["place"]
		check_equal(place["location_id"], "city", "%s is part of the city" % old_id)
		var position: Vector3 = place["position"]
		check(_map.get_spawns().values().has(Vector2(position.x, position.z)), "At a place to stand on")
	var indoors: Dictionary = {"place": {"location_id": "interior_bank", "position": Vector3(1.0, 0.0, 2.0)}}
	SaveMigrations.migrate(indoors, 5)
	check_equal(indoors["place"]["position"], Vector3(1.0, 0.0, 2.0), "Rooms stay as they were")
	return true


func _instantiate() -> CityLocation:
	return (load(str(SceneManager.find_location("city")["scene"])) as PackedScene).instantiate() as CityLocation


func _open_city() -> void:
	_city = _instantiate()
	tree.root.add_child(_city)
	_city.set_process(false)
	_city.get_traffic().set_physics_process(false)
	_city.get_crowd().set_process(false)
	_city.get_fader().set_process(false)


func _get_corners(solid: Dictionary, margin: float) -> PackedVector2Array:
	var size: Vector3 = solid["size"]
	var half: Vector2 = Vector2(size.x, size.z) * 0.5 + Vector2.ONE * margin
	var corners: PackedVector2Array = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)] as Array[Vector2]:
		corners.append(CityMap.from_local(solid["place"], float(solid["yaw"]), corner * half))
	return corners


func _to_polygon(rect: Rect2) -> PackedVector2Array:
	return [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]


## Flood fill over the plan. The keys of the result are the cells somebody can stand on.
func _walk_everywhere(from: Vector2) -> Dictionary:
	var blocked: Dictionary = {}
	var shapes: Array[PackedVector2Array] = []
	for solid: Dictionary in _map.get_solids():
		shapes.append(_get_corners(solid, BODY))
	for corners: Array in _map.get_data()["barriers"]:
		shapes.append(_to_polygon(CityMap.to_rect(corners).grow(BODY)))
	for shape: PackedVector2Array in shapes:
		var box: Rect2 = Rect2(shape[0], Vector2.ZERO)
		for corner: Vector2 in shape:
			box = box.expand(corner)
		for x: int in range(floori(box.position.x / CELL), ceili(box.end.x / CELL) + 1):
			for y: int in range(floori(box.position.y / CELL), ceili(box.end.y / CELL) + 1):
				if Geometry2D.is_point_in_polygon(Vector2(x, y) * CELL, shape):
					blocked[Vector2i(x, y)] = true
	var limits: Rect2i = Rect2i(-200, -200, 400, 400)
	var start: Vector2i = Vector2i((from / CELL).round())
	var reached: Dictionary = {start: true}
	var open: Array[Vector2i] = [start]
	while not open.is_empty():
		var cell: Vector2i = open.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN] as Array[Vector2i]:
			var next: Vector2i = cell + step
			if not reached.has(next) and not blocked.has(next) and limits.has_point(next):
				reached[next] = true
				open.append(next)
	return reached


func _is_reached(reached: Dictionary, place: Vector2, radius: float) -> bool:
	var reach: float = maxf(radius, CELL)
	var steps: int = ceili(reach / CELL)
	var center: Vector2i = Vector2i((place / CELL).round())
	for x: int in range(-steps, steps + 1):
		for y: int in range(-steps, steps + 1):
			var cell: Vector2i = center + Vector2i(x, y)
			if reached.has(cell) and (Vector2(cell) * CELL).distance_to(place) <= reach:
				return true
	return false
