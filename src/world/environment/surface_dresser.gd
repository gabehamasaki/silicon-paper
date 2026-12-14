class_name SurfaceDresser
extends RefCounted
## Puts the generated surfaces and pictures of data/world_art.json onto the plain boxes of a location.
## Scenes and builders keep their flat colors, which the near-white surface textures only add detail to.

const CATALOG_NAME: String = "world_art"
const ART_PATH: String = "res://assets/art/%s.png"
const PICTURE_PREFIX: String = "Art_"
## Keeps a picture in front of the face it hangs on.
const FACE_GAP: float = 0.004
const PICTURE_ROUGHNESS: float = 0.9

## Maps "material id, surface" to the textured copy, so equal boxes keep sharing one material.
var _materials: Dictionary = {}
var _location: Node3D


static func dress(location: Node3D, location_id: String) -> void:
	var entry: Dictionary = DataLoader.get_section(CATALOG_NAME, "locations").get(location_id, {})
	if entry.is_empty():
		return
	var dresser: SurfaceDresser = SurfaceDresser.new()
	dresser._location = location
	dresser._dress_meshes(entry.get("surfaces", []), entry.get("hidden", []))
	for picture: Dictionary in entry.get("pictures", []):
		dresser._hang(picture)


## A material for ground and walls that are built by code.
static func create_material(surface_id: String, color: Color, roughness: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	_set_surface(material, surface_id)
	return material


## Hangs one picture onto a node. Same keys as the pictures with a "parent" in data/world_art.json.
static func hang_picture(parent: Node3D, picture: Dictionary) -> void:
	var dresser: SurfaceDresser = SurfaceDresser.new()
	dresser._location = parent
	dresser._hang(picture)


func _dress_meshes(surfaces: Array, hidden: Array) -> void:
	for node: Node in _location.find_children("*", "GeometryInstance3D", true, false):
		var path: String = str(_location.get_path_to(node))
		for pattern: String in hidden:
			if path.match(pattern):
				(node as GeometryInstance3D).hide()
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh == null:
			continue
		for rule: Dictionary in surfaces:
			if path.match(str(rule["node"])):
				_apply_surface(mesh, str(rule["surface"]))
				break


func _apply_surface(mesh: MeshInstance3D, surface_id: String) -> void:
	var source: StandardMaterial3D = mesh.get_active_material(0) as StandardMaterial3D
	if source == null:
		return
	var key: String = "%d %s" % [source.get_instance_id(), surface_id]
	if not _materials.has(key):
		var material: StandardMaterial3D = source.duplicate() as StandardMaterial3D
		_set_surface(material, surface_id)
		_materials[key] = material
	mesh.material_override = _materials[key]


static func _set_surface(material: StandardMaterial3D, surface_id: String) -> void:
	material.albedo_texture = load(ART_PATH % ("surfaces/%s" % surface_id)) as Texture2D
	# World space mapping needs no UVs and keeps the scale equal on boxes of any size.
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / float(DataLoader.get_section(CATALOG_NAME, "surface_sizes")[surface_id])
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


## A picture either covers one face of the meshes matching "node" or hangs freely below "parent".
func _hang(picture: Dictionary) -> void:
	var face: String = picture["face"]
	if picture.has("node"):
		for node: Node in _location.find_children("*", "MeshInstance3D", true, false):
			var mesh: MeshInstance3D = node as MeshInstance3D
			if str(_location.get_path_to(mesh)).match(str(picture["node"])):
				var bounds: AABB = mesh.get_aabb()
				var normal: Vector3 = _get_basis(face).z
				var center: Vector3 = bounds.get_center() + normal * ((bounds.size * 0.5).dot(normal) + FACE_GAP)
				_add_quad(mesh, picture, center, _get_face_size(bounds.size, face))
		return
	var parent: Node3D = _location.get_node_or_null(str(picture.get("parent", "."))) as Node3D
	if parent == null:
		push_error("SurfaceDresser: no node '%s' in '%s'" % [picture.get("parent", "."), _location.name])
		return
	var place: Array = picture["position"]
	var size: Array = picture["size"]
	_add_quad(
		parent, picture, Vector3(float(place[0]), float(place[1]), float(place[2])), Vector2(float(size[0]), float(size[1]))
	)


func _add_quad(parent: Node3D, picture: Dictionary, center: Vector3, size: Vector2) -> void:
	var texture: Texture2D = load(ART_PATH % str(picture["art"])) as Texture2D
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_texture = texture
	material.roughness = PICTURE_ROUGHNESS
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	if bool(picture.get("two_sided", false)):
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glow: float = float(picture.get("glow", 0.0))
	if glow > 0.0:
		material.emission_enabled = true
		material.emission_texture = texture
		material.emission = Color.BLACK
		material.emission_energy_multiplier = glow
	_crop_to_fill(material, texture.get_size().aspect(), size.aspect())
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = PICTURE_PREFIX + str(picture["art"]).get_file()
	instance.mesh = quad
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.transform = Transform3D(_get_basis(str(picture["face"])), center)
	parent.add_child(instance)


## Cuts the longer side of the picture instead of stretching it.
func _crop_to_fill(material: StandardMaterial3D, picture_aspect: float, face_aspect: float) -> void:
	var share: Vector2 = Vector2(minf(face_aspect / picture_aspect, 1.0), minf(picture_aspect / face_aspect, 1.0))
	material.uv1_scale = Vector3(share.x, share.y, 1.0)
	material.uv1_offset = Vector3((1.0 - share.x) * 0.5, (1.0 - share.y) * 0.5, 0.0)


## The local Z axis of the basis points away from the face. The fixed camera sees +x, +y and +z.
static func _get_basis(face: String) -> Basis:
	match face:
		"+x":
			return Basis(Vector3.UP, PI * 0.5)
		"+y":
			return Basis(Vector3.RIGHT, -PI * 0.5)
	return Basis.IDENTITY


static func _get_face_size(size: Vector3, face: String) -> Vector2:
	match face:
		"+x":
			return Vector2(size.z, size.y)
		"+y":
			return Vector2(size.x, size.z)
	return Vector2(size.x, size.y)
