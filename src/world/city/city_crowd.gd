class_name CityCrowd
extends Node3D
## People of the city. A few hidden actors walk on the spot, and everybody on the street shows the picture
## of one of them, because every rig of its own would cost a render pass.

const WALK_ANIMATION: StringName = &"walk"

## Everybody who may be on foot right now.
var _walkers: Array[CityWalker] = []
var _bystanders: Array[Sprite3D] = []
var _rules: Dictionary
## Where everybody on foot is. Cars read it.
var _places: PackedVector2Array = []


func build(map: CityMap) -> void:
	_rules = map.get_data()["crowd"]
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash(CityMap.CATALOG_NAME)
	var looks: Array[BaseActor3D] = []
	for appearance: Dictionary in _rules["looks"]:
		looks.append(_create_look(appearance, WALK_ANIMATION))
	for route: Dictionary in _rules["routes"]:
		var path: CityPath = CityPath.from_points(route["points"], bool(route["is_loop"]))
		var count: int = int(route["people"])
		for index: int in range(count):
			var walker: CityWalker = CityWalker.new()
			walker.path = path
			walker.body = looks[_walkers.size() % looks.size()].create_double()
			walker.distance = path.length * (index + random.randf() * 0.7) / count
			walker.direction = 1.0 if random.randf() < 0.5 else -1.0
			walker.speed = float(_rules["walk_speed"]) + random.randf_range(-1.0, 1.0) * float(_rules["speed_spread"])
			walker.side = random.randf_range(-1.0, 1.0) * float(_rules["side_spread"])
			walker.share = (index + 0.5) / count
			walker.body.name = "Walker%d" % _walkers.size()
			add_child(walker.body)
			_walkers.append(walker)
	for group: Dictionary in _rules["standing"]:
		var look: BaseActor3D = _create_look(group["appearance"], StringName(str(group["animation"])))
		for values: Array in group["at"]:
			var body: Sprite3D = look.create_double()
			var place: Vector2 = CityMap.to_place(values)
			body.position = Vector3(place.x, 0.0, place.y)
			body.flip_h = _bystanders.size() % 2 == 1
			body.name = "Bystander%d" % _bystanders.size()
			add_child(body)
			_bystanders.append(body)
	advance(0.0, Vector3.RIGHT)


func set_hour(hour: int) -> void:
	var share: float = float((_rules["share_by_hour"] as Array)[hour])
	for walker: CityWalker in _walkers:
		walker.body.visible = walker.share <= share
	for index: int in range(_bystanders.size()):
		_bystanders[index].visible = (index + 0.5) / _bystanders.size() <= share


func get_places() -> PackedVector2Array:
	return _places


func get_visible_count() -> int:
	return _walkers.filter(func(walker: CityWalker) -> bool: return walker.body.visible).size()


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	advance(delta, camera.global_basis.x if camera != null else Vector3.RIGHT)


## The second argument is the right hand side of the screen, people look where they walk.
func advance(delta: float, screen_right: Vector3) -> void:
	_places.clear()
	for walker: CityWalker in _walkers:
		if walker.body.visible:
			walker.advance(delta, screen_right)
			_places.append(Vector2(walker.body.position.x, walker.body.position.z))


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
