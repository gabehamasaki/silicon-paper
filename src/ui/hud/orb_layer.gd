class_name OrbLayer
extends Control
## Orbs on their way from the people who earned them to the product on the HUD.

signal arrived(type_id: String)

## Turns a place in the world into a point on the screen.
var project: Callable
## Returns where the points of a company go: get_target(company_id, type_id) -> Vector2.
var get_target: Callable

var _config: Dictionary
var _bug_id: String
## Entries: { "type_id", "value", "company_id", "place", "age", "start" }.
var _orbs: Array[Dictionary] = []
## Entries: { "strip", "type_id", "age", "center" or "place" }.
var _effects: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_config = DataLoader.get_section("project_points", "orbs")
	_bug_id = str(DataLoader.get_catalog("project_points")["bug_id"])


func get_count() -> int:
	return _orbs.size() + _effects.size()


func has_room() -> bool:
	return get_count() < int(_config["max_visible"])


## Units of the type that are still in the air.
func get_flying(company_id: String, type_id: String) -> int:
	var total: int = 0
	for orb: Dictionary in _orbs:
		if orb["company_id"] == company_id and orb["type_id"] == type_id:
			total += int(orb["value"])
	return total


func add_orb(type_id: String, value: int, company_id: String, place: Vector3) -> void:
	_orbs.append({"type_id": type_id, "value": value, "company_id": company_id, "place": place, "age": 0.0})
	queue_redraw()


## Bugs that get fixed burst where somebody found them.
func add_fix(type_id: String, place: Vector3) -> void:
	_effects.append({"strip": OrbArt.FIXED_STRIP, "type_id": type_id, "place": place, "age": 0.0})
	queue_redraw()


func clear() -> void:
	_orbs.clear()
	_effects.clear()
	queue_redraw()


func _process(delta: float) -> void:
	if get_count() > 0:
		advance(delta)


func advance(delta: float) -> void:
	var lifetime: float = float(_config["rise_seconds"]) + float(_config["fly_seconds"])
	var effect_seconds: float = float(_config["arrive_frames"]) / float(_config["arrive_fps"])
	for index: int in range(_effects.size() - 1, -1, -1):
		_effects[index]["age"] += delta
		if float(_effects[index]["age"]) >= effect_seconds:
			_effects.remove_at(index)
	for index: int in range(_orbs.size() - 1, -1, -1):
		var orb: Dictionary = _orbs[index]
		orb["age"] += delta
		if float(orb["age"]) >= lifetime:
			_orbs.remove_at(index)
			_effects.append({
				"strip": OrbArt.ARRIVE_STRIP, "type_id": orb["type_id"], "age": 0.0,
				"center": get_target.call(orb["company_id"], orb["type_id"])
			})
			arrived.emit(orb["type_id"])
	queue_redraw()


func _draw() -> void:
	# Bugs come last, so nothing hides them.
	for is_bug: bool in [false, true]:
		for orb: Dictionary in _orbs:
			if (orb["type_id"] == _bug_id) == is_bug:
				OrbArt.draw(self, str(orb["type_id"]), _get_position(orb), get_orb_size(int(orb["value"])), _get_alpha(orb))
	var seconds: float = float(_config["arrive_frames"]) / float(_config["arrive_fps"])
	for effect: Dictionary in _effects:
		var center: Vector2 = effect["center"] if effect.has("center") else get_start(effect["place"])
		OrbArt.draw_strip(self, str(effect["strip"]), str(effect["type_id"]), center, float(_config["size_max"]), float(effect["age"]) / seconds)


## An orb that stands for more points is bigger, but only up to a limit.
func get_orb_size(value: int) -> float:
	var grown: float = float(_config["size"]) + float(_config["size_per_value"]) * log(maxf(value, 1.0)) / log(2.0)
	return minf(grown, float(_config["size_max"]))


## Where something in the world begins to rise. Whoever works outside of the picture shows at the edge
## closest to them.
func get_start(place: Vector3) -> Vector2:
	var margin: float = float(_config["edge_margin"])
	var point: Vector2 = project.call(place)
	return point.clamp(Vector2(margin, margin + float(_config["rise_pixels"])), size - Vector2(margin, margin))


## First straight up from the person, then faster and faster to the product.
func _get_position(orb: Dictionary) -> Vector2:
	var rise_seconds: float = float(_config["rise_seconds"])
	var age: float = orb["age"]
	var start: Vector2 = get_start(orb["place"])
	var top: Vector2 = start + Vector2.UP * float(_config["rise_pixels"])
	if age <= rise_seconds:
		return start.lerp(top, ease(age / rise_seconds, 0.4))
	var target: Vector2 = get_target.call(orb["company_id"], orb["type_id"])
	return top.lerp(target, ease((age - rise_seconds) / float(_config["fly_seconds"]), 2.4))


func _get_alpha(orb: Dictionary) -> float:
	return clampf(float(orb["age"]) / (float(_config["rise_seconds"]) * 0.3), 0.0, 1.0)
