class_name CityWalker
extends RefCounted
## One pedestrian on a path of the city. Most of them are the double of somebody else's picture. Residents
## have an actor of their own, so they can stop, look around, talk and stand at a meeting.

const FACING_DEAD_ZONE: float = 0.12
const ARRIVED: float = 0.06
## How far from their post somebody starts walking towards it while the founder is watching.
const APPROACH: float = 6.0
const SMALL_STOPS: Array[StringName] = [&"phone", &"look_around", &"stretch"]
const SMALL_STOP_SECONDS: float = 3.4
const SMALL_STOP_PAUSE: Vector2 = Vector2(9.0, 32.0)

var body: Node3D
## The same as body for residents, null for everybody else.
var actor: BaseActor3D
## Who this is in data/people.json. Empty for everybody else.
var person_id: String = ""
var path: CityPath
var distance: float = 0.0
## 1.0 walks the path as drawn, -1.0 the other way around.
var direction: float = 1.0
var speed: float = 1.3
## Meters to the right of the path, so a group does not walk in a line.
var side: float = 0.0
## Position among the people of the route. The last ones stay at home first.
var share: float = 0.0
## Out on the street at this hour. The body may still be hidden because nobody is near.
var is_out: bool = true
## Seconds this person keeps standing.
var stop_seconds: float = 0.0
## Seconds until the founder can make this person stop again.
var stop_again: float = 0.0
## Where this person stands instead of walking. Infinite while they just walk.
var post: Vector2 = Vector2.INF

var _post_center: Vector2 = Vector2.INF
var _is_at_post: bool = false
var _seconds_to_stop: float = randf_range(SMALL_STOP_PAUSE.x, SMALL_STOP_PAUSE.y)


func get_place() -> Vector2:
	return Vector2(body.position.x, body.position.z)


func is_at_post() -> bool:
	return _is_at_post


## The center is what everybody at a meeting looks at. Whoever is not watched is simply there.
func stand_at(new_post: Vector2, center: Vector2, animation: StringName, is_unseen: bool) -> void:
	if post == new_post:
		return
	post = new_post
	_post_center = center
	_is_at_post = is_unseen
	stop_seconds = 0.0
	actor.stop_gesture()
	actor.set_resting_animation(animation)
	var outward: Vector2 = Vector2.DOWN if post.is_equal_approx(center) else center.direction_to(post)
	_place_at(post if is_unseen else post + outward * APPROACH)
	if is_unseen:
		_look_at_center()


func leave_post() -> void:
	if not post.is_finite():
		return
	post = Vector2.INF
	_is_at_post = false
	actor.stop_gesture()
	actor.set_resting_animation(&"idle")


## Stands still and looks at somebody.
func stop_for(world_position: Vector3, seconds: float) -> void:
	stop_seconds = maxf(stop_seconds, seconds)
	actor.set_move_direction(Vector3.ZERO)
	actor.refresh_animation()
	actor.face_towards(world_position)


func advance(delta: float, screen_right: Vector3) -> void:
	stop_again -= delta
	if stop_seconds > 0.0:
		stop_seconds -= delta
		if stop_seconds <= 0.0 and _is_at_post:
			_look_at_center()
		return
	if post.is_finite():
		_walk_to_post(delta)
		return
	if actor != null and actor.visible and _rest_a_little(delta):
		return
	distance += speed * direction * delta
	if not path.is_loop and (distance <= 0.0 or distance >= path.length):
		distance = clampf(distance, 0.0, path.length)
		direction = -direction
	var heading: Vector2 = path.get_direction(distance)
	var place: Vector2 = path.get_place(distance) + heading.orthogonal() * side
	if actor != null and actor.visible and delta > 0.0:
		actor.glide_to(Vector3(place.x, 0.0, place.y))
		return
	_place_at(place)
	var screen_step: float = Vector3(heading.x, 0.0, heading.y).dot(screen_right) * direction
	if actor == null and absf(screen_step) > FACING_DEAD_ZONE:
		(body as Sprite3D).flip_h = screen_step < 0.0


func _walk_to_post(delta: float) -> void:
	if _is_at_post:
		return
	var place: Vector2 = get_place().move_toward(post, speed * delta)
	actor.glide_to(Vector3(place.x, 0.0, place.y))
	if place.distance_to(post) <= ARRIVED:
		_is_at_post = true
		actor.set_move_direction(Vector3.ZERO)
		_look_at_center()


func _look_at_center() -> void:
	if actor.is_inside_tree() and not post.is_equal_approx(_post_center):
		actor.face_towards(Vector3(_post_center.x, 0.0, _post_center.y))
	actor.refresh_animation()


## Once in a while residents look at their phone or at the sky.
func _rest_a_little(delta: float) -> bool:
	_seconds_to_stop -= delta
	if _seconds_to_stop > 0.0:
		return false
	_seconds_to_stop = randf_range(SMALL_STOP_PAUSE.x, SMALL_STOP_PAUSE.y)
	stop_seconds = SMALL_STOP_SECONDS
	actor.set_move_direction(Vector3.ZERO)
	actor.express(SMALL_STOPS[randi_range(0, SMALL_STOPS.size() - 1)], SMALL_STOP_SECONDS)
	return true


func _place_at(place: Vector2) -> void:
	body.position = Vector3(place.x, 0.0, place.y)
