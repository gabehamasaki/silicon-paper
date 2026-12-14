class_name CityWalker
extends RefCounted
## One pedestrian: a picture that moves along a path of the city.

const FACING_DEAD_ZONE: float = 0.12

var body: Sprite3D
var path: CityPath
var distance: float = 0.0
## 1.0 walks the path as drawn, -1.0 the other way around.
var direction: float = 1.0
var speed: float = 1.3
## Meters to the right of the path, so a group does not walk in a line.
var side: float = 0.0
## Position among the people of the route. The last ones stay at home first.
var share: float = 0.0


func advance(delta: float, screen_right: Vector3) -> void:
	distance += speed * direction * delta
	if not path.is_loop and (distance <= 0.0 or distance >= path.length):
		distance = clampf(distance, 0.0, path.length)
		direction = -direction
	var place: Vector2 = path.get_place(distance)
	var heading: Vector2 = path.get_direction(distance)
	place += heading.orthogonal() * side
	body.position = Vector3(place.x, 0.0, place.y)
	var screen_step: float = Vector3(heading.x, 0.0, heading.y).dot(screen_right) * direction
	if absf(screen_step) > FACING_DEAD_ZONE:
		body.flip_h = screen_step < 0.0
