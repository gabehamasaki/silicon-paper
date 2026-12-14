class_name CityCrowd
extends Node3D
## People of the city. A few hidden actors walk on the spot, and most people on the street show the picture
## of one of them, because every rig of its own would cost a render pass. The residents of data/people.json
## do have their own, and it only runs while the founder is close enough to see them.

const WALK_ANIMATION: StringName = &"walk"
const CARE_SECONDS: float = 0.2
## Share of the height of the view that reaches from its middle into its corners, and some room around it.
const VIEW_REACH: float = 1.35
const VIEW_MARGIN: float = 3.0
const TALK_RADIUS: float = 1.9
const ICON_STRANGER: String = "speech_bubble"
const ICON_MET: String = "person_plus"
const ICON_CONTACT: String = "star"
const ICON_COLLEAGUE: String = "briefcase"
const PROMPT_STRANGER: String = "Say hi"
const PROMPT_KNOWN: String = "Talk to %s"

## Whom the residents notice. May be null.
var visitor: Node3D

## Everybody who may be on foot right now.
var _walkers: Array[CityWalker] = []
var _residents: Dictionary[String, CityWalker] = {}
var _bystanders: Array[Sprite3D] = []
var _rules: Dictionary
var _people: PeopleEngine
var _hour: int = 0
## Where everybody on foot is. Cars read it.
var _places: PackedVector2Array = []
var _seconds_to_care: float = 0.0


func build(map: CityMap) -> void:
	_rules = map.get_data()["crowd"]
	_people = GameSession.current.people if GameSession.current != null else null
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(CityMap.CATALOG_NAME)
	var looks: Array[BaseActor3D] = []
	for appearance: Dictionary in _rules["looks"]:
		looks.append(_create_look(appearance, WALK_ANIMATION))
	var routes: Array = _rules["routes"]
	for route_index: int in range(routes.size()):
		var route: Dictionary = routes[route_index]
		var path: CityPath = CityPath.from_points(route["points"], bool(route["is_loop"]))
		var residents: Array[Dictionary] = _get_residents_of(route_index, routes.size())
		var count: int = maxi(int(route["people"]), residents.size())
		for index: int in range(count):
			var walker: CityWalker = CityWalker.new()
			walker.path = path
			walker.distance = path.length * (index + random.randf() * 0.7) / count
			walker.direction = 1.0 if random.randf() < 0.5 else -1.0
			walker.speed = float(_rules["walk_speed"]) + random.randf_range(-1.0, 1.0) * float(_rules["speed_spread"])
			walker.side = random.randf_range(-1.0, 1.0) * float(_rules["side_spread"])
			walker.share = (index + 0.5) / count
			if index < residents.size():
				_give_resident(walker, residents[index])
			else:
				walker.body = looks[_walkers.size() % looks.size()].create_double()
				walker.body.name = "Walker%d" % _walkers.size()
				add_child(walker.body)
			_walkers.append(walker)
	for group: Dictionary in _rules["standing"]:
		var look: BaseActor3D = _create_look(group["appearance"], StringName(str(group["animation"])))
		for values: Array in group["at"]:
			var body: Sprite3D = look.create_double()
			var place: Vector2 = CityMap.to_place(values)
			body.position = Vector3(place.x, float(group.get("height", 0.0)), place.y)
			body.flip_h = _bystanders.size() % 2 == 1
			body.name = "Bystander%d" % _bystanders.size()
			add_child(body)
			_bystanders.append(body)
	advance(0.0, Vector3.RIGHT)


func set_hour(hour: int) -> void:
	_hour = hour
	_update_who_is_out()


func get_places() -> PackedVector2Array:
	return _places


func get_visible_count() -> int:
	return _walkers.filter(func(walker: CityWalker) -> bool: return walker.is_out).size()


func get_resident(person_id: String) -> CityWalker:
	return _residents.get(person_id) as CityWalker


## Maps person ids to { "place": Vector2, "center": Vector2, "animation": String }. Everybody else walks.
func set_posts(posts: Dictionary[String, Dictionary]) -> void:
	for person_id: String in _residents:
		var walker: CityWalker = _residents[person_id]
		if posts.has(person_id):
			var post: Dictionary = posts[person_id]
			var place: Vector2 = post["place"]
			walker.stand_at(place, post["center"], StringName(str(post["animation"])), not _is_in_view(place))
		else:
			walker.leave_post()
	_update_who_is_out()


## Residents close to a place, for gestures they answer.
func get_residents_near(world_position: Vector3, reach: float) -> Array[CityWalker]:
	var near: Array[CityWalker] = []
	for walker: CityWalker in _residents.values():
		if walker.actor.visible and walker.actor.position.distance_to(world_position) <= reach:
			near.append(walker)
	return near


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	advance(delta, camera.global_basis.x if camera != null else Vector3.RIGHT)
	_seconds_to_care -= delta
	if _seconds_to_care <= 0.0:
		_seconds_to_care = CARE_SECONDS
		look_after_residents()


## The second argument is the right hand side of the screen, people look where they walk.
func advance(delta: float, screen_right: Vector3) -> void:
	_places.clear()
	for walker: CityWalker in _walkers:
		if walker.is_out:
			walker.advance(delta, screen_right)
			_places.append(walker.get_place())


## Wakes whoever comes into view, and lets people react to the founder.
func look_after_residents() -> void:
	for walker: CityWalker in _residents.values():
		var is_seen: bool = walker.is_out and _is_in_view(walker.get_place())
		if is_seen != walker.actor.visible:
			walker.actor.set_asleep(not is_seen)
		if is_seen:
			_react(walker)


func _react(walker: CityWalker) -> void:
	var rules: Dictionary = _people.get_rules()
	var gap: float = Vector2(visitor.global_position.x, visitor.global_position.z).distance_to(walker.get_place())
	var person_id: String = walker.person_id
	var dialogue: DialogueEngine = GameSession.current.dialogue if GameSession.current != null else null
	if dialogue != null and dialogue.npc_id == person_id:
		walker.stop_seconds = maxf(walker.stop_seconds, CARE_SECONDS * 4.0)
		return
	if gap > float(rules["notice_distance"]):
		return
	walker.actor.show_bubble(_get_icon(person_id), CARE_SECONDS * 2.0)
	_get_interactable(walker).prompt = _get_prompt(person_id)
	if gap <= float(rules["stop_distance"]) and walker.stop_again <= 0.0:
		walker.stop_again = float(rules["stop_again_seconds"])
		walker.stop_for(visitor.global_position, float(rules["stop_seconds"]))
		if _people.is_met(person_id):
			walker.actor.express(&"wave")


func _get_icon(person_id: String) -> String:
	if _people.get_employer(person_id) != null:
		return ICON_COLLEAGUE
	if _people.has_contact(person_id):
		return ICON_CONTACT
	return ICON_MET if _people.is_met(person_id) else ICON_STRANGER


func _get_prompt(person_id: String) -> String:
	if not _people.is_met(person_id):
		return PROMPT_STRANGER
	return PROMPT_KNOWN % _people.get_person(person_id)["name"]


func _get_interactable(walker: CityWalker) -> InteractableComponent:
	return walker.actor.get_node("Interactable") as InteractableComponent


func _update_who_is_out() -> void:
	var share: float = float((_rules["share_by_hour"] as Array)[_hour])
	for walker: CityWalker in _walkers:
		walker.is_out = walker.share <= share or walker.post.is_finite()
		if walker.actor == null:
			walker.body.visible = walker.is_out
	for index: int in range(_bystanders.size()):
		_bystanders[index].visible = (index + 0.5) / _bystanders.size() <= share
	look_after_residents()


## Without a founder nobody is watching.
func _is_in_view(place: Vector2) -> bool:
	if visitor == null or not visitor.is_inside_tree() or not is_inside_tree():
		return false
	var camera: Camera3D = get_viewport().get_camera_3d()
	var reach: float = VIEW_MARGIN + (camera.size * VIEW_REACH if camera != null else 0.0)
	return place.distance_to(Vector2(visitor.global_position.x, visitor.global_position.z)) <= reach


func _get_residents_of(route_index: int, route_count: int) -> Array[Dictionary]:
	if _people == null:
		return []
	return _people.get_all().filter(
		func(person: Dictionary) -> bool: return int(person["route"]) % route_count == route_index
	)


func _give_resident(walker: CityWalker, person: Dictionary) -> void:
	var person_id: String = person["person_id"]
	var actor: BaseActor3D = WorldLocation.ACTOR_SCENE.instantiate() as BaseActor3D
	actor.name = person_id
	actor.appearance = person["appearance"]
	actor.collision_layer = 0
	var interactable: InteractableComponent = InteractableComponent.new()
	interactable.name = "Interactable"
	interactable.interaction_type = InteractableComponent.TYPE_NPC
	interactable.payload_id = person_id
	interactable.prompt = _get_prompt(person_id)
	interactable.radius = TALK_RADIUS
	actor.add_child(interactable)
	add_child(actor)
	actor.set_physics_process(false)
	actor.set_asleep(true)
	walker.person_id = person_id
	walker.actor = actor
	walker.body = actor
	_residents[person_id] = walker


## Only its picture is used, so it stays out of sight.
func _create_look(appearance: Dictionary, animation: StringName) -> BaseActor3D:
	var look: BaseActor3D = WorldLocation.ACTOR_SCENE.instantiate() as BaseActor3D
	look.appearance = appearance
	look.resting_animation = animation
	look.collision_layer = 0
	look.visible = false
	add_child(look)
	look.set_physics_process(false)
	return look
