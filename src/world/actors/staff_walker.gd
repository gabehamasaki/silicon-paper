class_name StaffWalker
extends RefCounted
## Takes one person of an office along the paths of the floor plan. The body is an actor with a rig of
## its own, or the double of one.

const ARRIVED: float = 0.02

var body: Node3D
var post: StaffPost
var seat: Vector3 = Vector3.ZERO
var sits_facing_left: bool = false
## Where the person wants to be: a cell with break furniture, or RoutineData.NO_SPOT for the seat.
var goal: Vector2i = RoutineData.NO_SPOT
## The need a break is for.
var need_id: String = ""
## Seconds until the person starts walking, so a crowd does not move as one.
var delay: float = 0.0
var bubble: Sprite3D
## What a double looks like while it sits.
var seated_texture: Texture2D

var _path: PackedVector3Array = []
var _next: int = 0


func is_walking() -> bool:
	return _next < _path.size()


## Includes everybody whose body shows a break.
func is_at_seat() -> bool:
	return goal == RoutineData.NO_SPOT and not is_walking()


func follow(path: PackedVector3Array) -> void:
	_path = path
	_next = 0


## Puts the body at the end of its way at once.
func finish() -> void:
	if is_walking():
		body.position = _path[_path.size() - 1]
		_path = []
		_next = 0


## Returns true when the person arrived in this very moment.
func advance(distance: float, seconds: float) -> bool:
	if not is_walking():
		return false
	if delay > 0.0:
		delay -= seconds
		return false
	var position: Vector3 = body.position
	var left: float = distance
	while left > 0.0 and is_walking():
		var offset: Vector3 = _path[_next] - position
		var length: float = offset.length()
		if length <= left + ARRIVED:
			position = _path[_next]
			_next += 1
			left -= length
		else:
			position += offset / length * left
			left = 0.0
	_move_to(position)
	return not is_walking()


func stand_still() -> void:
	if body is BaseActor3D:
		(body as BaseActor3D).glide_to(body.position)


func face_left(is_left: bool) -> void:
	if body is BaseActor3D:
		(body as BaseActor3D).set_facing_left(is_left)
	else:
		(body as Sprite3D).flip_h = is_left


func _move_to(position: Vector3) -> void:
	if body is BaseActor3D:
		(body as BaseActor3D).glide_to(position)
		return
	# Screen right is +X and -Z for the fixed camera yaw of 45 degrees.
	var screen_step: float = (position - body.position).dot(Vector3(1.0, 0.0, -1.0))
	if not is_zero_approx(screen_step):
		(body as Sprite3D).flip_h = screen_step < 0.0
	body.position = position
