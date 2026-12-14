class_name CityTraffic
extends Node3D
## Drives the cars around the blocks. Every loop keeps to its own lane, so they never cross each other.
## Cars keep their distance and stop for everybody on foot.

## Cars look around in turns, one group per physics frame.
const LOOK_GROUPS: int = 4
## Cars come and go only where nobody sees it.
const OUT_OF_SIGHT: float = 45.0

## Returns the PackedVector2Array of everybody on foot.
var get_people: Callable
var visitor: Node3D

var _rules: Dictionary
var _loops: Array[Array] = []
var _road_level: float = 0.0
var _frame: int = 0


func build(map: CityMap) -> void:
	_rules = map.get_data()["traffic"]
	_road_level = -float(map.get_data()["road_depth"])
	var models: Array = _rules["models"]
	var number: int = 0
	for loop: Dictionary in _rules["loops"]:
		var path: CityPath = CityPath.around(
			CityMap.to_rect(loop["rect"]), float(loop["radius"]), bool(loop["is_clockwise"])
		)
		var cars: Array[CityCar] = []
		var count: int = int(loop["cars"])
		for index: int in range(count):
			var car: CityCar = CityCar.create(str(models[number % models.size()]), float(_rules["car_length"]))
			car.path = path
			car.distance = path.length * index / count
			car.speed = float(_rules["speed"])
			car.name = "Car%d" % number
			add_child(car)
			car.place(_road_level)
			cars.append(car)
			number += 1
		_loops.append(cars)


func get_cars() -> Array[CityCar]:
	var cars: Array[CityCar] = []
	for loop: Array in _loops:
		for car: CityCar in loop:
			cars.append(car)
	return cars


## Fewer people drive at night. The first call of a visit applies at once.
func set_hour(hour: int, is_at_once: bool) -> void:
	var share: float = float((_rules["share_by_hour"] as Array)[hour])
	for loop: Array in _loops:
		var wanted: int = ceili(loop.size() * share)
		for index: int in range(loop.size()):
			var car: CityCar = loop[index]
			car.is_wanted = index < wanted
			if is_at_once:
				car.set_on_road(car.is_wanted)


func _physics_process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_frame += 1
	var people: PackedVector2Array = get_people.call() if get_people.is_valid() else PackedVector2Array()
	var number: int = 0
	for loop: Array in _loops:
		var driving: Array = loop.filter(func(car: CityCar) -> bool: return car.visible)
		for index: int in range(driving.size()):
			var car: CityCar = driving[index]
			number += 1
			if number % LOOK_GROUPS == _frame % LOOK_GROUPS:
				car.is_blocked = _is_blocked(car, people)
			_drive(car, driving[(index + 1) % driving.size()], delta)
		for car: CityCar in loop:
			if car.visible != car.is_wanted and _is_out_of_sight(car):
				car.set_on_road(car.is_wanted)


func _drive(car: CityCar, next: CityCar, delta: float) -> void:
	var wanted: float = float(_rules["speed"])
	if car.is_blocked:
		wanted = 0.0
	elif next != car:
		var room: float = fposmod(next.distance - car.distance, car.path.length) - float(_rules["car_length"])
		wanted *= clampf((room - 1.0) / float(_rules["gap"]), 0.0, 1.0)
	var change: float = float(_rules["acceleration"] if wanted > car.speed else _rules["braking"])
	car.speed = move_toward(car.speed, wanted, change * delta)
	car.distance = fposmod(car.distance + car.speed * delta, car.path.length)
	car.place(_road_level)


func _is_blocked(car: CityCar, people: PackedVector2Array) -> bool:
	var look_ahead: float = float(_rules["car_length"]) * 0.5 + float(_rules["look_ahead"])
	var half_width: float = float(_rules["lane_half_width"])
	for person: Vector2 in people:
		if car.is_in_the_way(person, look_ahead, half_width):
			return true
	return false


func _is_out_of_sight(car: CityCar) -> bool:
	return visitor == null or visitor.global_position.distance_to(car.global_position) > OUT_OF_SIGHT
