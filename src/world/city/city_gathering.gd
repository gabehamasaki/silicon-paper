class_name CityGathering
extends Node3D
## The stage of a community while it meets: a screen, something to eat, a sign and the spot where the
## founder joins in. The guests are residents, so CityCrowd sends them here.

## What guests do who react to the host. Every meeting has its own way to do it.
const REACTION: String = "clap"

var event_id: String = ""

var _stage: Dictionary


func _init() -> void:
	_stage = DataLoader.get_section(CommunityEngine.CATALOG, "stage")


## An empty event takes everything away.
func show_event(event: Dictionary) -> void:
	var new_id: String = event.get("event_id", "")
	if new_id == event_id:
		return
	event_id = new_id
	for child: Node in get_children():
		child.free()
	if event.is_empty():
		return
	var place: Dictionary = CommunityEngine.get_place(event)
	var ground: Vector2 = CityMap.to_place(place["at"])
	position = Vector3(ground.x, 0.0, ground.y)
	rotation_degrees.y = float(place["yaw"])
	for prop: Dictionary in _stage["props"]:
		_add_prop(prop)
	_add_sign(CommunityEngine.get_community(str(event["community_id"])))
	_add_light()
	_add_interactable(event)


## What has to stay visible: the host and the props around them.
func get_sights(event: Dictionary) -> PackedVector3Array:
	var sights: PackedVector3Array = []
	if event.is_empty():
		return sights
	var place: Dictionary = CommunityEngine.get_place(event)
	var locals: Array = [_stage["host_spot"]]
	for prop: Dictionary in _stage["props"]:
		locals.append(prop["at"])
	for local: Array in locals:
		var spot: Vector2 = CityMap.from_local(CityMap.to_place(place["at"]), float(place["yaw"]), CityMap.to_place(local))
		sights.append(Vector3(spot.x, 0.0, spot.y))
	return sights


## Who stands where, for CityCrowd.set_posts. The first guest is the host.
func get_posts(event: Dictionary, guest_ids: Array[String]) -> Dictionary[String, Dictionary]:
	var posts: Dictionary[String, Dictionary] = {}
	if event.is_empty() or guest_ids.is_empty():
		return posts
	var place: Dictionary = CommunityEngine.get_place(event)
	var ground: Vector2 = CityMap.to_place(place["at"])
	var yaw: float = float(place["yaw"])
	var host: Vector2 = CityMap.from_local(ground, yaw, CityMap.to_place(_stage["host_spot"]))
	posts[guest_ids[0]] = {"place": host, "center": ground, "animation": str(_stage["host_animation"])}
	var spots: Array = _stage["spots"]
	var animations: Array = _stage["guest_animations"]
	for index: int in range(mini(guest_ids.size() - 1, spots.size())):
		var animation: String = animations[index % animations.size()]
		posts[guest_ids[index + 1]] = {
			"place": CityMap.from_local(ground, yaw, CityMap.to_place(spots[index])), "center": host,
			"animation": str(event["animation"]) if animation == REACTION else animation,
		}
	return posts


func _add_prop(prop: Dictionary) -> void:
	var holder: Node3D = Node3D.new()
	var place: Vector2 = CityMap.to_place(prop["at"])
	holder.position = Vector3(place.x, 0.0, place.y)
	holder.rotation_degrees.y = CityMap.to_yaw(prop["at"])
	add_child(holder)
	var model: Node3D = ModelLibrary.create(str(prop["model"]))
	if model == null:
		push_error("CityGathering: no model '%s'" % prop["model"])
		return
	holder.add_child(model)
	var size: Vector3 = _to_vector(prop["size"])
	FurnitureBuilder.add_collider(holder, size, Vector3.UP * size.y * 0.5)


func _add_sign(community: Dictionary) -> void:
	var rule: Dictionary = _stage["sign"]
	var label: Label3D = Label3D.new()
	label.name = "Sign"
	label.text = str(community["name"])
	label.font_size = CityLocation.SIGN_FONT_SIZE
	label.outline_size = CityLocation.SIGN_OUTLINE
	label.outline_modulate = CityLocation.SIGN_OUTLINE_COLOR
	label.modulate = Color(str(community["color"]))
	label.pixel_size = float(rule["pixel_size"])
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.position = _to_vector(rule["at"])
	add_child(label)


func _add_light() -> void:
	var rule: Dictionary = _stage["light"]
	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = Color(str(rule["color"]))
	light.light_energy = float(rule["energy"])
	light.omni_range = float(rule["range"])
	light.position = _to_vector(rule["offset"])
	add_child(light)


func _add_interactable(event: Dictionary) -> void:
	var interactable: InteractableComponent = InteractableComponent.new()
	interactable.name = "Join"
	interactable.interaction_type = InteractableComponent.TYPE_COMMUNITY
	interactable.payload_id = str(event["event_id"])
	interactable.prompt = "Join: %s" % event["title"]
	interactable.radius = float(_stage["interact_radius"])
	var place: Vector2 = CityMap.to_place(_stage["interact_at"])
	interactable.position = Vector3(place.x, 0.0, place.y)
	add_child(interactable)


static func _to_vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))
