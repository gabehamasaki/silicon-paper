class_name CityLocation
extends WorldLocation
## The open city. Builds itself from data/city_map.json: the points other code asks for exist right after
## loading the scene, everything that is only there to be seen follows when it enters the tree.

signal area_changed(area_id: String)

const INTERACTABLES_NODE: String = "Interactables"
const AREA_SECONDS: float = 0.25
const DOOR_RADIUS: float = 1.4
const STATION_PROMPT: String = "Take the metro"
const STATION_MODEL: String = "metro_station"
const STATION_SIGN: Dictionary = {"color": "#5EEAD4", "pixel_size": 0.0032, "position": [0.0, 2.8, 1.17]}
const STATION_MAP: Dictionary = {"art": "decor/metro_map", "face": "+z", "position": [0.0, 1.35, -0.74], "size": [1.5, 1.0]}
const SIGN_POSITION: Array = [0.0, 3.05, 0.16]
const SIGN_FONT_SIZE: int = 96
const SIGN_OUTLINE: int = 14
const SIGN_OUTLINE_COLOR: Color = Color("#0B1120")
const PICTURE_SIZE: float = 0.7
const PICTURE_GLOW: float = 0.35
const GROUND_SIZE: Vector3 = Vector3(400.0, 1.0, 400.0)
const BARRIER_HEIGHT: float = 4.0
const BOARD_SIZE: Vector3 = Vector3(1.5, 0.34, 0.06)
const BOARD_HEIGHT: float = 2.55
const BOARD_STEP: float = 0.46
const BOARD_COLOR: Color = Color("#0F766E")
const BOARD_PIXEL_SIZE: float = 0.0028

## Whoever the city looks after: cars brake and walls fade for them.
var visitor: Node3D:
	set = set_visitor

var _map: CityMap = CityMap.new()
var _area_id: String = ""
var _area_wait: float = 0.0
var _gathering: CityGathering = CityGathering.new()
## The meeting and the waiting contact the people were last sent to.
var _posts_key: String = ""

@onready var _cycle: DayNightCycle = $DayNightCycle
@onready var _ground: CityGround = $Ground
@onready var _buildings: Node3D = $Buildings
@onready var _props: Node3D = $Props
@onready var _traffic: CityTraffic = $Traffic
@onready var _crowd: CityCrowd = $Crowd
@onready var _fader: CityFader = $Fader
@onready var _night_lights: Node3D = $NightLights


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_add_points()


func _ready() -> void:
	super()
	var view: Dictionary = _map.get_data()["camera"]
	camera_follow_size = float(view["follow_size"])
	_fader.faded_transparency = float(view["faded_transparency"])
	_fader.fade_seconds = float(view["fade_seconds"])
	_ground.build(_map)
	_add_colliders()
	for building: Dictionary in _map.get_buildings():
		_add_building(building)
	for station: Dictionary in _map.get_stations():
		_add_station(station)
	for placement: Dictionary in _map.placements:
		_add_prop(placement)
	for post: Dictionary in _map.get_data()["sign_boards"]:
		_add_sign_boards(post)
	for light: Dictionary in _map.get_data()["extra_lights"]:
		_add_light(_to_vector(light["at"]), light)
	_crowd.build(_map)
	_traffic.build(_map)
	_traffic.get_people = _get_people
	_gathering.name = "Gathering"
	add_child(_gathering)
	var hour: int = GameState.world_clock.hour
	_crowd.set_hour(hour)
	_traffic.set_hour(hour, true)
	update_posts()


func _process(delta: float) -> void:
	_area_wait -= delta
	if visitor == null or _area_wait > 0.0:
		return
	_area_wait = AREA_SECONDS
	update_posts()
	var area_id: String = CityMap.get_area_id(get_visitor_place())
	if area_id != _area_id and area_id != CityMap.NO_AREA:
		_area_id = area_id
		area_changed.emit(area_id)


func set_visitor(new_visitor: Node3D) -> void:
	visitor = new_visitor
	_fader.visitor = new_visitor
	_traffic.visitor = new_visitor
	_crowd.visitor = new_visitor
	_crowd.look_after_residents()


## Position of the founder on the plan.
func get_visitor_place() -> Vector2:
	return Vector2(visitor.global_position.x, visitor.global_position.z)


func get_map() -> CityMap:
	return _map


func get_traffic() -> CityTraffic:
	return _traffic


func get_crowd() -> CityCrowd:
	return _crowd


func get_gathering() -> CityGathering:
	return _gathering


## Residents can be talked to like everybody else.
func get_npc_actor(npc_id: String) -> BaseActor3D:
	var walker: CityWalker = _crowd.get_resident(npc_id)
	return walker.actor if walker != null else super(npc_id)


func get_fader() -> CityFader:
	return _fader


## Sends residents to the meeting that is on, and a contact to the place where they agreed to wait.
func update_posts() -> void:
	var session: GameSession = GameSession.current
	if session == null:
		return
	var event: Dictionary = session.communities.get_current_event()
	var waiting_id: String = session.people.get_waiting_id()
	var key: String = "%s|%s" % [event.get("event_id", ""), waiting_id]
	if key == _posts_key:
		return
	_posts_key = key
	_gathering.show_event(event)
	var guest_ids: Array[String] = []
	if not event.is_empty():
		guest_ids = session.communities.get_guest_ids(event)
	var posts: Dictionary[String, Dictionary] = _gathering.get_posts(event, guest_ids)
	_fader.sight_reach = float(session.communities.get_rules()["sight_reach"])
	_fader.sights = _gathering.get_sights(event)
	if not waiting_id.is_empty():
		var place: Vector2 = CityMap.to_place(session.people.get_rules()["meeting_place"]["at"])
		posts[waiting_id] = {"place": place, "center": place, "animation": "phone"}
	_crowd.set_posts(posts)


func _get_people() -> PackedVector2Array:
	var people: PackedVector2Array = _crowd.get_places().duplicate()
	if visitor != null:
		people.append(get_visitor_place())
	return people


func _on_hour_passed(hour: int, day: int) -> void:
	super(hour, day)
	_crowd.set_hour(hour)
	_traffic.set_hour(hour, false)


# --- Points ------------------------------------------------------------------------------------


func _add_points() -> void:
	var spawns: Dictionary = _map.get_spawns()
	for spawn_id: String in spawns:
		_add_marker(get_node(SPAWN_POINTS_NODE), spawn_id, spawns[spawn_id])
	for spot: Dictionary in _map.get_data()["npc_spots"]:
		_add_marker(get_node(NPC_SPOTS_NODE), str(spot["spot_id"]), CityMap.to_place(spot["at"]))
	for building: Dictionary in _map.get_buildings():
		var door: Dictionary = building.get("door", {})
		if not door.is_empty():
			var place: Vector2 = CityMap.from_local(
				CityMap.to_place(building["at"]), CityMap.to_yaw(building["at"]), Vector2(0.0, CityMap.DOOR_GAP)
			)
			_add_interactable(str(building["building_key"]), door, place, 0.0)
	for station: Dictionary in _map.get_stations():
		var rule: Dictionary = {"type": InteractableComponent.TYPE_TRAVEL, "payload": "", "prompt": STATION_PROMPT}
		_add_interactable("Metro_%s" % station["area_id"], rule, CityMap.to_place(station["at"]), 0.0)
	for index: int in range(_map.placements.size()):
		var placement: Dictionary = _map.placements[index]
		var rule: Dictionary = placement["interaction"]
		if not rule.is_empty():
			_add_interactable("%s_%d" % [placement["model"], index], rule, placement["place"], float(placement["yaw"]))


func _add_marker(parent: Node, marker_name: String, place: Vector2) -> void:
	var marker: Marker3D = Marker3D.new()
	marker.name = marker_name
	marker.position = _to_world(place)
	parent.add_child(marker)


func _add_interactable(node_name: String, rule: Dictionary, place: Vector2, yaw: float) -> void:
	var interactable: InteractableComponent = InteractableComponent.new()
	interactable.name = node_name
	interactable.interaction_type = str(rule["type"])
	interactable.payload_id = str(rule["payload"])
	interactable.prompt = str(rule["prompt"])
	interactable.radius = float(rule.get("radius", DOOR_RADIUS))
	interactable.position = _to_world(place)
	if rule.has("use_at"):
		var use_point: Marker3D = Marker3D.new()
		use_point.name = InteractableComponent.USE_POINT_NODE
		use_point.position = _to_world(CityMap.from_local(Vector2.ZERO, yaw, CityMap.to_place(rule["use_at"])))
		interactable.add_child(use_point)
	get_node(INTERACTABLES_NODE).add_child(interactable)


# --- Things ------------------------------------------------------------------------------------


func _add_colliders() -> void:
	FurnitureBuilder.add_collider(_ground, GROUND_SIZE, Vector3(0.0, -GROUND_SIZE.y * 0.5, 0.0))
	for corners: Array in _map.get_data()["barriers"]:
		var rect: Rect2 = CityMap.to_rect(corners)
		FurnitureBuilder.add_collider(
			_ground, Vector3(rect.size.x, BARRIER_HEIGHT, rect.size.y),
			_to_world(rect.get_center()) + Vector3.UP * BARRIER_HEIGHT * 0.5
		)
	for solid: Dictionary in _map.get_solids():
		var size: Vector3 = solid["size"]
		var holder: Node3D = Node3D.new()
		holder.position = _to_world(solid["place"])
		holder.rotation_degrees.y = float(solid["yaw"])
		_ground.add_child(holder)
		FurnitureBuilder.add_collider(holder, size, Vector3.UP * size.y * 0.5)


func _add_building(building: Dictionary) -> void:
	var holder: Node3D = _create_holder(str(building["building_key"]), str(building["model"]), building["at"])
	_buildings.add_child(holder)
	if building.has("sign"):
		_add_sign(holder, building["sign"])
	if building.has("picture"):
		var picture: Dictionary = building["picture"]
		SurfaceDresser.hang_picture(holder, {
			"art": picture["art"], "face": "+z", "glow": PICTURE_GLOW, "size": [PICTURE_SIZE, PICTURE_SIZE],
			"position": [float(picture["x"]), SIGN_POSITION[1], SIGN_POSITION[2]],
		})
	_watch(holder, str(building["model"]))


func _add_station(station: Dictionary) -> void:
	var holder: Node3D = _create_holder("Station_%s" % station["area_id"], STATION_MODEL, station["at"])
	_buildings.add_child(holder)
	_add_sign(holder, STATION_SIGN.merged({"text": station["sign"]}))
	SurfaceDresser.hang_picture(holder, STATION_MAP)
	_watch(holder, STATION_MODEL)


func _add_prop(placement: Dictionary) -> void:
	var model_id: String = placement["model"]
	var model: Node3D = ModelLibrary.create(model_id)
	if model == null:
		push_error("CityLocation: no model '%s'" % model_id)
		return
	model.position = _to_world(placement["place"]) + Vector3.UP * float(placement["height"])
	model.rotation_degrees.y = float(placement["yaw"])
	model.scale = Vector3.ONE * float(placement["scale"])
	_light_panes(model)
	_props.add_child(model)
	_watch(model, model_id)
	var lamp: Dictionary = _map.get_data()["lamp"]
	if (lamp["models"] as Array).has(model_id):
		_add_light(model.transform * _to_vector(lamp["offset"]), lamp)


func _create_holder(holder_name: String, model_id: String, values: Array) -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = holder_name
	holder.position = _to_world(CityMap.to_place(values))
	holder.rotation_degrees.y = CityMap.to_yaw(values)
	var model: Node3D = ModelLibrary.create(model_id)
	if model == null:
		push_error("CityLocation: no model '%s'" % model_id)
		return holder
	model.name = ModelDresser.MODEL_PREFIX + model_id
	_light_panes(model)
	holder.add_child(model)
	return holder


func _light_panes(model: Node3D) -> void:
	var panes: MeshInstance3D = model.get_node_or_null(ModelLibrary.WINDOW_MESH) as MeshInstance3D
	if panes != null:
		panes.material_override = _cycle.window_material


func _add_sign(holder: Node3D, rule: Dictionary) -> void:
	var label: BuildingSign = BuildingSign.new()
	label.name = "Sign"
	label.building_id = str(rule.get("building_id", ""))
	label.text = str(rule["text"])
	label.font_size = SIGN_FONT_SIZE
	label.outline_size = SIGN_OUTLINE
	label.outline_modulate = SIGN_OUTLINE_COLOR
	label.modulate = Color(str(rule["color"]))
	label.pixel_size = float(rule["pixel_size"])
	label.double_sided = false
	label.position = _to_vector(rule.get("position", SIGN_POSITION))
	holder.add_child(label)


func _add_sign_boards(post: Dictionary) -> void:
	var holder: Node3D = Node3D.new()
	holder.position = _to_world(CityMap.to_place(post["at"]))
	_props.add_child(holder)
	var height: float = BOARD_HEIGHT
	for board: Dictionary in post["boards"]:
		var turner: Node3D = Node3D.new()
		turner.position.y = height
		turner.rotation_degrees.y = float(board["yaw"])
		holder.add_child(turner)
		FurnitureBuilder.add_box(turner, BOARD_SIZE, Vector3(BOARD_SIZE.x * 0.4, 0.0, 0.0), BOARD_COLOR)
		for side: float in [0.0, PI] as Array[float]:
			var label: Label3D = Label3D.new()
			label.text = str(board["text"])
			label.font_size = SIGN_FONT_SIZE
			label.pixel_size = BOARD_PIXEL_SIZE
			label.outline_size = 0
			label.double_sided = false
			label.rotation.y = side
			label.position = Vector3(BOARD_SIZE.x * 0.4, 0.0, BOARD_SIZE.z * 0.6 * cos(side))
			turner.add_child(label)
		height -= BOARD_STEP


func _add_light(place: Vector3, rule: Dictionary) -> void:
	var light: OmniLight3D = OmniLight3D.new()
	light.position = place
	light.light_color = Color(str(rule["color"]))
	light.light_energy = float(rule["energy"])
	light.omni_range = float(rule["range"])
	_night_lights.add_child(light)


## Tall things fade when they hide the founder.
func _watch(node: Node3D, model_id: String) -> void:
	var rule: Dictionary = _map.get_solid_rule(model_id)
	if not bool(rule.get("fades", false)):
		return
	var bounds: AABB = AABB()
	for part: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = part as MeshInstance3D
		var box: AABB = node.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		bounds = box if bounds.size.is_zero_approx() else bounds.merge(box)
	_fader.add_target(node, bounds)


static func _to_world(place: Vector2) -> Vector3:
	return Vector3(place.x, 0.0, place.y)


static func _to_vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))
