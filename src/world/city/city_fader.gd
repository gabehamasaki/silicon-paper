class_name CityFader
extends Node
## Makes whatever stands between the camera and the founder see-through, so nobody gets lost behind a tower.

const CHECK_SECONDS: float = 0.08
## Heights of the founder that must stay visible.
const WATCHED_HEIGHTS: Array[float] = [0.4, 1.5]
## Things stay faded a little longer than needed, so edges do not flicker.
const MARGIN: float = 0.35
const VIEW_LENGTH: float = 60.0

var visitor: Node3D
## More places to keep in sight while the founder is close to them, like the stage of a meeting.
var sights: PackedVector3Array = []
## Meters between the founder and a sight that matters.
var sight_reach: float = 0.0
var faded_transparency: float = 0.8
var fade_seconds: float = 0.25

var _targets: Array[Node3D] = []
var _bounds: Array[AABB] = []
var _parts: Array[Array] = []
var _amounts: PackedFloat32Array = []
var _is_hiding: PackedByteArray = []
var _wait: float = 0.0


## The box is in the space of the node.
func add_target(node: Node3D, box: AABB) -> void:
	_targets.append(node)
	_bounds.append(box.grow(MARGIN))
	_parts.append(node.find_children("*", "GeometryInstance3D", true, false))
	_amounts.append(0.0)
	_is_hiding.append(0)


func get_amount(node: Node3D) -> float:
	return _amounts[_targets.find(node)]


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if visitor == null or camera == null:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = CHECK_SECONDS
		look(visitor.global_position, camera.global_basis.z)
	advance(delta)


## Finds out what hides the spot or one of the sights close to it. The direction points to the camera.
func look(spot: Vector3, to_camera: Vector3) -> void:
	var spots: PackedVector3Array = [spot]
	for sight: Vector3 in sights:
		if sight.distance_to(spot) <= sight_reach:
			spots.append(sight)
	for index: int in range(_targets.size()):
		var target: Node3D = _targets[index]
		var box: AABB = _bounds[index]
		var is_hiding: bool = false
		for watched: Vector3 in spots:
			is_hiding = is_hiding or _is_between(target, box, watched, to_camera)
		_is_hiding[index] = 1 if is_hiding else 0


func _is_between(target: Node3D, box: AABB, spot: Vector3, to_camera: Vector3) -> bool:
	# Nothing is in the way when it is further away than its shadow towards the camera could reach.
	var reach: float = box.size.y / maxf(to_camera.y, 0.1) + box.size.x + box.size.z
	if target.global_position.distance_squared_to(spot) >= reach * reach:
		return false
	var to_local: Transform3D = target.global_transform.affine_inverse()
	for height: float in WATCHED_HEIGHTS:
		var from: Vector3 = spot + Vector3.UP * height
		if box.intersects_segment(to_local * from, to_local * (from + to_camera * VIEW_LENGTH)) != null:
			return true
	return false


func advance(delta: float) -> void:
	for index: int in range(_targets.size()):
		var wanted: float = faded_transparency if _is_hiding[index] == 1 else 0.0
		if is_equal_approx(_amounts[index], wanted):
			continue
		_amounts[index] = move_toward(_amounts[index], wanted, faded_transparency / fade_seconds * delta)
		for part: GeometryInstance3D in _parts[index]:
			part.transparency = _amounts[index]
