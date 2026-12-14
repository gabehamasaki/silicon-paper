class_name CityCar
extends AnimatableBody3D
## One car of the traffic. CityTraffic drives it, its model only needs to know how fast the wheels turn.

const HEIGHT: float = 1.4
const WIDTH: float = 1.7

var speed: float = 0.0
## Meters along the loop.
var distance: float = 0.0
var path: CityPath
## Somebody stands in front of the bumper.
var is_blocked: bool = false
var is_wanted: bool = true

var _shape: CollisionShape3D


static func create(model_id: String, length: float) -> CityCar:
	var car: CityCar = CityCar.new()
	car.sync_to_physics = false
	car.collision_mask = 0
	var model: Node3D = ModelLibrary.create(model_id)
	if model != null:
		car.add_child(model)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(length, HEIGHT, WIDTH)
	car._shape = CollisionShape3D.new()
	car._shape.shape = box
	car._shape.position.y = HEIGHT * 0.5
	car.add_child(car._shape)
	return car


func set_on_road(is_on_road: bool) -> void:
	visible = is_on_road
	_shape.disabled = not is_on_road


## Puts the car where its distance says. Models look along +x.
func place(height: float) -> void:
	var spot: Vector2 = path.get_place(distance)
	var direction: Vector2 = path.get_direction(distance)
	position = Vector3(spot.x, height, spot.y)
	rotation.y = -direction.angle()


## True when a point is on the lane right in front of the car.
func is_in_the_way(spot: Vector2, look_ahead: float, half_width: float) -> bool:
	var offset: Vector2 = spot - Vector2(position.x, position.z)
	if offset.length_squared() > look_ahead * look_ahead * 4.0:
		return false
	var direction: Vector2 = Vector2.from_angle(-rotation.y)
	var ahead: float = direction.dot(offset)
	return ahead > 0.0 and ahead < look_ahead and absf(direction.cross(offset)) < half_width
