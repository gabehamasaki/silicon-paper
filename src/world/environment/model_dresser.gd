class_name ModelDresser
extends RefCounted
## Swaps the plain boxes of a location for the models listed in data/world_models.json.
## The boxes stay in the scene, hidden, so colliders, labels and scripts that know them keep working.

const CATALOG_NAME: String = "world_models"
const MODEL_PREFIX: String = "Model_"

var _location: Node3D
## Glows at night. Null indoors.
var _window_material: StandardMaterial3D


static func dress(location: Node3D, location_id: String) -> void:
	var rules: Array = DataLoader.get_section(CATALOG_NAME, "locations").get(location_id, [])
	if rules.is_empty():
		return
	var dresser: ModelDresser = ModelDresser.new()
	dresser._location = location
	for node: Node in location.find_children("*", "DayNightCycle", true, false):
		dresser._window_material = (node as DayNightCycle).window_material
	for rule: Dictionary in rules:
		dresser._apply(rule)


## Nodes below the location whose path matches the pattern. A "*" stands for a part of one name.
## Colliders are left out, because they are often called almost like the thing they belong to.
static func find_nodes(location: Node, pattern: String) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for node: Node in location.find_children("*", "Node3D", true, false):
		var path: String = str(location.get_path_to(node))
		if not node is CollisionObject3D and path.match(pattern) and path.count("/") == pattern.count("/"):
			found.append(node as Node3D)
	return found


func _apply(rule: Dictionary) -> void:
	var targets: Array[Node3D] = find_nodes(_location, str(rule["node"]))
	for pattern: String in rule.get("hide", []):
		for node: Node3D in find_nodes(_location, pattern):
			node.hide()
	for target: Node3D in targets:
		_replace(target, rule)


## A box is replaced by a model next to it, a group of boxes by a model inside the group.
func _replace(target: Node3D, rule: Dictionary) -> void:
	var model: Node3D = ModelLibrary.create(str(rule["model"]))
	if model == null:
		push_error("ModelDresser: no model '%s'" % rule["model"])
		return
	var offset: Vector3 = _to_vector(rule.get("offset", [0.0, 0.0, 0.0]))
	var parent: Node3D = target
	if target is GeometryInstance3D:
		parent = target.get_parent() as Node3D
		offset += target.position
		target.visible = bool(rule.get("keep_visible", false))
	else:
		_hide_boxes(target, rule.get("keep", []))
	model.name = "%s%s_%s" % [MODEL_PREFIX, rule["model"], target.name]
	model.position = offset
	# Takes the labels and pictures of the group along.
	target.position += _to_vector(rule.get("shift", [0.0, 0.0, 0.0]))
	for collider: Dictionary in rule.get("colliders", []):
		FurnitureBuilder.add_collider(model, _to_vector(collider["size"]), _to_vector(collider["center"]))
	model.rotation_degrees.y = float(rule.get("yaw", 0.0))
	_light_panes(model)
	parent.add_child(model)


## Labels and the pictures of SurfaceDresser stay.
func _hide_boxes(group: Node3D, keep: Array) -> void:
	for child: Node in group.get_children():
		var is_box: bool = child is MeshInstance3D or child is MultiMeshInstance3D
		var child_name: String = str(child.name)
		if is_box and not child_name.begins_with(SurfaceDresser.PICTURE_PREFIX) and not keep.has(child_name):
			(child as Node3D).hide()


func _light_panes(model: Node3D) -> void:
	var panes: MeshInstance3D = model.get_node_or_null(ModelLibrary.WINDOW_MESH) as MeshInstance3D
	if panes != null and _window_material != null:
		panes.material_override = _window_material


static func _to_vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))
