class_name CityPath
extends RefCounted
## A way through the city that cars and pedestrians follow: a loop, or a line walked back and forth.

const CORNER_STEPS: int = 6

var is_loop: bool = true
var length: float = 0.0

var _curve: Curve2D = Curve2D.new()


static func from_points(points: Array, loop: bool) -> CityPath:
	var path: CityPath = CityPath.new()
	path.is_loop = loop
	for point: Array in points:
		path._curve.add_point(CityMap.to_place(point))
	if loop:
		path._curve.add_point(CityMap.to_place(points[0]))
	path.length = path._curve.get_baked_length()
	return path


## A block with round corners, seen from above.
static func around(rect: Rect2, radius: float, is_clockwise: bool) -> CityPath:
	var inner: Rect2 = rect.grow(-radius)
	var corners: Array[Vector2] = [
		inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)
	]
	var points: Array[Vector2] = []
	for index: int in range(corners.size()):
		for step: int in range(CORNER_STEPS + 1):
			var angle: float = PI + (index + float(step) / CORNER_STEPS) * PI * 0.5
			points.append(corners[index] + Vector2.from_angle(angle) * radius)
	if not is_clockwise:
		points.reverse()
	var path: CityPath = CityPath.new()
	for point: Vector2 in points:
		path._curve.add_point(point)
	path._curve.add_point(points[0])
	path.length = path._curve.get_baked_length()
	return path


func get_place(distance: float) -> Vector2:
	return _curve.sample_baked(_fit(distance))


## Direction of travel towards larger distances.
func get_direction(distance: float) -> Vector2:
	var start: float = minf(_fit(distance), length - 0.1)
	return _curve.sample_baked(start).direction_to(_curve.sample_baked(start + 0.1))


func _fit(distance: float) -> float:
	return fposmod(distance, length) if is_loop else clampf(distance, 0.0, length)
