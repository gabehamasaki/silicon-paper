class_name FurnitureBuilder
extends RefCounted
## Builds furniture from data/furniture.json: the generated model of the item, or its colored parts without one.

const ROUGHNESS: float = 0.7
const QUARTER_TURN: float = PI * 0.5
## The part of a door that swings, in data/furniture.json and in generated models.
const LEAF_NAME: String = "leaf"

static var _materials: Dictionary = {}


## The origin of the model is the center of its footprint on the ground.
static func build(item: Dictionary, has_collision: bool) -> Node3D:
	var model: Node3D = Node3D.new()
	model.name = str(item["item_id"])
	var visual: Node3D = ModelLibrary.create(str(item["item_id"]))
	if visual != null:
		model.add_child(visual)
	var bounds: AABB = AABB()
	for part: Dictionary in item["parts"]:
		var size: Vector3 = _to_vector(part["size"])
		var center: Vector3 = _to_vector(part["position"])
		var color: Color = Color(str(part["color"]))
		var glow: float = float(part.get("glow", 0.0))
		if visual == null and part.get("shape", "box") == "sphere":
			add_sphere(model, size, center, color, glow)
		elif visual == null and bool(part.get("is_leaf", false)):
			_add_leaf(model, size, center, color)
		elif visual == null:
			add_box(model, size, center, color, glow)
		var part_bounds: AABB = AABB(center - size * 0.5, size)
		bounds = part_bounds if bounds.size == Vector3.ZERO else bounds.merge(part_bounds)
	if has_collision:
		add_collider(model, bounds.size, bounds.get_center())
	return model


## The swinging part of a door, or null for everything else.
static func find_leaf(model: Node3D) -> Node3D:
	return model.find_child(LEAF_NAME + "*", true, false) as Node3D


## The leaf turns around its left side.
static func _add_leaf(parent: Node3D, size: Vector3, center: Vector3, color: Color) -> void:
	var leaf: Node3D = Node3D.new()
	leaf.name = LEAF_NAME
	leaf.position = Vector3(center.x - size.x * 0.5, 0.0, center.z)
	add_box(leaf, size, Vector3(size.x * 0.5, center.y, 0.0), color)
	parent.add_child(leaf)


static func add_box(parent: Node3D, size: Vector3, center: Vector3, color: Color, glow: float = 0.0) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _add_mesh(parent, mesh, center, color, glow)


static func add_sphere(parent: Node3D, size: Vector3, center: Vector3, color: Color, glow: float = 0.0) -> MeshInstance3D:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radial_segments = 18
	mesh.rings = 9
	var instance: MeshInstance3D = _add_mesh(parent, mesh, center, color, glow)
	instance.scale = size
	return instance


static func add_collider(parent: Node3D, size: Vector3, center: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = center
	body.collision_mask = 0
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)


static func _add_mesh(parent: Node3D, mesh: Mesh, center: Vector3, color: Color, glow: float) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = center
	instance.material_override = _get_material(color, glow)
	parent.add_child(instance)
	return instance


static func _get_material(color: Color, glow: float) -> StandardMaterial3D:
	var key: String = "%s %s" % [color.to_html(), glow]
	if not _materials.has(key):
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = ROUGHNESS
		if glow > 0.0:
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = glow
		_materials[key] = material
	return _materials[key]


static func _to_vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))
