class_name CityGround
extends Node3D
## Draws everything flat of the city: sidewalks, roads, lawns, squares, the beach and the water.

const WATER_SHADER: Shader = preload("res://src/world/city/water.gdshader")
const SLAB_HEIGHT: float = 0.4
## Patches lie on top of each other in the order of the data.
const LAYER_GAP: float = 0.0025
const MARK_LIFT: float = 0.006
const CROSSWALK_CLEARANCE: float = 2.4
const ROUGHNESS: float = 0.85
const CIRCLE_SEGMENTS: int = 48
const QUAY_THICKNESS: float = 0.4
const QUAY_COLOR: Color = Color("#8592A3")
const PIER_SIZE: float = 0.35
const POND_RIM: float = 1.14
const CURBED_SURFACE: String = "paving"

var _data: Dictionary
## Maps "surface color" to its material.
var _materials: Dictionary = {}


func build(map: CityMap) -> void:
	_data = map.get_data()
	var layer: int = 0
	for patch: Dictionary in _data["grounds"]:
		layer += 1
		_add_patch(patch, layer * LAYER_GAP)
	_add_roads()
	_add_crosswalks()
	_add_waters()
	_add_pond(layer * LAYER_GAP)


func _add_patch(patch: Dictionary, lift: float) -> void:
	var material: StandardMaterial3D = _get_material(str(patch["surface"]), Color(str(patch["color"])))
	if patch.has("circle"):
		var circle: Array = patch["circle"]
		_add_disc(CityMap.to_place(circle), Vector2.ONE * float(circle[2]), lift, material)
		return
	var rect: Rect2 = CityMap.to_rect(patch["rect"])
	match str(patch.get("kind", "flat")):
		"slab":
			_add_box(Vector3(rect.size.x, SLAB_HEIGHT, rect.size.y), _to_world(rect.get_center(), -SLAB_HEIGHT * 0.5), material)
			if str(patch["surface"]) == CURBED_SURFACE:
				_add_curbs(rect)
		"slope":
			var drop: float = float(patch["drop"])
			var slope: MeshInstance3D = _add_plane(
				Vector2(rect.size.x, Vector2(rect.size.y, drop).length()), _to_world(rect.get_center(), -drop * 0.5), material
			)
			slope.rotation.x = atan2(drop, rect.size.y)
		_:
			_add_plane(rect.size, _to_world(rect.get_center(), float(patch.get("y", lift))), material)


func _add_curbs(rect: Rect2) -> void:
	var look: Dictionary = _data["road_look"]
	var width: float = float(look["curb_width"])
	var material: StandardMaterial3D = _get_material("concrete", Color(str(look["curb_color"])))
	var center: Vector2 = rect.get_center()
	var inner: Vector2 = (rect.size - Vector2.ONE * width) * 0.5
	for side: float in [-1.0, 1.0] as Array[float]:
		_add_plane(Vector2(rect.size.x, width), _to_world(center + Vector2(0.0, inner.y * side), LAYER_GAP), material)
		_add_plane(Vector2(width, rect.size.y), _to_world(center + Vector2(inner.x * side, 0.0), LAYER_GAP), material)


func _add_roads() -> void:
	var look: Dictionary = _data["road_look"]
	var asphalt: StandardMaterial3D = _get_material("asphalt", Color(str(look["color"])))
	var level: float = -float(_data["road_depth"])
	var marks: Array[Transform3D] = []
	for road: Dictionary in _data["roads"]:
		var rect: Rect2 = CityMap.to_rect(road["rect"])
		_add_plane(rect.size, _to_world(rect.get_center(), level), asphalt)
		var is_along_x: bool = road["axis"] == "x"
		var length: float = rect.size.x if is_along_x else rect.size.y
		var step: float = float(look["mark_every"])
		for index: int in range(int(length / step)):
			var along: float = (index + 0.5) * step
			var offset: Vector2 = Vector2(along, rect.size.y * 0.5) if is_along_x else Vector2(rect.size.x * 0.5, along)
			var place: Vector2 = rect.position + offset
			if _is_mark_free(place, road):
				var basis: Basis = Basis.IDENTITY if is_along_x else Basis(Vector3.UP, PI * 0.5)
				marks.append(Transform3D(basis, _to_world(place, level + MARK_LIFT)))
	_add_copies(marks, CityMap.to_place(look["mark_size"]), Color(str(look["mark_color"])))


## Lane marks stop where roads meet and where people cross.
func _is_mark_free(place: Vector2, own_road: Dictionary) -> bool:
	for road: Dictionary in _data["roads"]:
		if road != own_road and CityMap.to_rect(road["rect"]).grow(1.0).has_point(place):
			return false
	for crosswalk: Dictionary in _data["crosswalks"]:
		if CityMap.to_place(crosswalk["at"]).distance_to(place) < CROSSWALK_CLEARANCE:
			return false
	return true


func _add_crosswalks() -> void:
	var look: Dictionary = _data["road_look"]
	var level: float = -float(_data["road_depth"]) + MARK_LIFT
	var every: float = float(look["stripe_every"])
	var stripes: Array[Transform3D] = []
	for crosswalk: Dictionary in _data["crosswalks"]:
		var is_across_x: bool = crosswalk["across"] == "x"
		for index: int in range(-2, 4):
			var along: float = (index - 0.5) * every
			var place: Vector2 = CityMap.to_place(crosswalk["at"])
			place += Vector2(along, 0.0) if is_across_x else Vector2(0.0, along)
			var basis: Basis = Basis.IDENTITY if is_across_x else Basis(Vector3.UP, PI * 0.5)
			stripes.append(Transform3D(basis, _to_world(place, level)))
	_add_copies(stripes, CityMap.to_place(look["stripe_size"]), Color(str(look["mark_color"])))


func _add_waters() -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = WATER_SHADER
	for water: Dictionary in _data["waters"]:
		var rect: Rect2 = CityMap.to_rect(water["rect"])
		_add_plane(rect.size, _to_world(rect.get_center(), float(water["y"])), material)
	var stone: StandardMaterial3D = _get_material("concrete", QUAY_COLOR)
	for quay: Dictionary in _data["quays"]:
		var from: Vector2 = CityMap.to_place(quay["from"])
		var to: Vector2 = CityMap.to_place(quay["to"])
		var size: Vector2 = (to - from).abs() + Vector2.ONE * QUAY_THICKNESS
		var depth: float = float(quay["depth"])
		_add_box(Vector3(size.x, depth, size.y), _to_world((from + to) * 0.5, LAYER_GAP - depth * 0.5), stone)


func _add_pond(lift: float) -> void:
	var pond: Dictionary = _data["pond"]
	var center: Vector2 = CityMap.to_place(pond["center"])
	var radius: Vector2 = CityMap.to_place(pond["radius"])
	_add_disc(center, radius * POND_RIM, lift + LAYER_GAP, _get_material("concrete", Color(str(pond["rim_color"]))))
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = WATER_SHADER
	_add_disc(center, radius, lift + LAYER_GAP * 2.0, material)


func _add_disc(center: Vector2, radius: Vector2, lift: float, material: Material) -> void:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 0.02
	mesh.radial_segments = CIRCLE_SEGMENTS
	mesh.rings = 1
	var disc: MeshInstance3D = _add_mesh(mesh, _to_world(center, lift - mesh.height * 0.5), material)
	disc.scale = Vector3(radius.x, 1.0, radius.y)


func _add_plane(size: Vector2, center: Vector3, material: Material) -> MeshInstance3D:
	var mesh: PlaneMesh = PlaneMesh.new()
	mesh.size = size
	return _add_mesh(mesh, center, material)


func _add_box(size: Vector3, center: Vector3, material: Material) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _add_mesh(mesh, center, material)


func _add_mesh(mesh: Mesh, center: Vector3, material: Material) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = center
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _add_copies(places: Array[Transform3D], size: Vector2, color: Color) -> void:
	var mesh: PlaneMesh = PlaneMesh.new()
	mesh.size = size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = ROUGHNESS
	mesh.material = material
	var copies: MultiMesh = MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.mesh = mesh
	copies.instance_count = places.size()
	for index: int in range(places.size()):
		copies.set_instance_transform(index, places[index])
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = copies
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _get_material(surface_id: String, color: Color) -> StandardMaterial3D:
	var key: String = "%s %s" % [surface_id, color.to_html()]
	if not _materials.has(key):
		_materials[key] = SurfaceDresser.create_material(surface_id, color, ROUGHNESS)
	return _materials[key]


static func _to_world(place: Vector2, height: float) -> Vector3:
	return Vector3(place.x, height, place.y)
