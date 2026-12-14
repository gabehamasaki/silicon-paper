class_name CityMapView
extends Control
## A small map of the city with the metro stations and the founder on it.

const MARGIN: float = 4.0
const MARKER_RADIUS: float = 6.0
const STATION_RADIUS: float = 4.5
const FONT_SIZE: int = 13
const LABEL_OUTLINE: int = 5
const LABEL_OUTLINE_COLOR: Color = Color("#0B1120")
const NARROW_WIDTH: float = 260.0
const PULSE_SECONDS: float = 1.2
const PIN_HEIGHT: float = 15.0
const PIN_RADIUS: float = 7.0

## Place of the founder on the plan. Infinite when nobody knows.
var marker: Vector2 = Vector2.INF
## Places worth a visit. Entries: { "place": Vector2, "color": Color }.
var pins: Array[Dictionary] = []

var _plan: Dictionary = {}
var _colors: Dictionary = {}
var _bounds: Rect2 = Rect2()


func _init() -> void:
	_plan = DataLoader.get_catalog(CityMap.CATALOG_NAME)
	_colors = _plan["map_view"]
	_bounds = CityMap.to_rect(_plan["bounds"])
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true


func _ready() -> void:
	resized.connect(_fit_height)
	_fit_height()


func _process(_delta: float) -> void:
	queue_redraw()


func _fit_height() -> void:
	custom_minimum_size.y = maxf(size.x, NARROW_WIDTH) * _bounds.size.y / _bounds.size.x


## Place on the plan to pixels of this control.
func to_pixels(place: Vector2) -> Vector2:
	var factor: float = (size.x - MARGIN * 2.0) / _bounds.size.x
	return Vector2.ONE * MARGIN + (place - _bounds.position) * factor


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), _get_color("land"))
	for patch: Dictionary in _plan["grounds"]:
		if patch.get("kind", "") == "slab":
			_draw_area(CityMap.to_rect(patch["rect"]), _get_color("block"))
		elif patch.get("kind", "") == "slope":
			_draw_area(CityMap.to_rect(patch["rect"]), _get_color("sand"))
	for water: Dictionary in _plan["waters"]:
		_draw_area(CityMap.to_rect(water["rect"]), _get_color("water"))
	for patch: Dictionary in _plan["grounds"]:
		if patch.has("rect") and patch["surface"] == "grass" and not patch.has("y"):
			_draw_area(CityMap.to_rect(patch["rect"]), _get_color("park"))
		elif patch.get("kind", "") == "slab" and patch["surface"] == "wood_planks":
			_draw_area(CityMap.to_rect(patch["rect"]), _get_color("sand"))
	for road: Dictionary in _plan["roads"]:
		_draw_area(CityMap.to_rect(road["rect"]), _get_color("road"))
	for building: Dictionary in CityMap.get_buildings():
		_draw_building(building)
	for station: Dictionary in CityMap.get_stations():
		var spot: Vector2 = to_pixels(CityMap.to_place(station["at"]))
		draw_circle(spot, STATION_RADIUS + 1.5, Color.WHITE)
		draw_circle(spot, STATION_RADIUS, _get_color("station"))
	for area: Dictionary in _plan["areas"]:
		_draw_name(area)
	for pin: Dictionary in pins:
		var tip: Vector2 = to_pixels(pin["place"])
		var head: Vector2 = tip + Vector2.UP * PIN_HEIGHT
		draw_colored_polygon([tip, head + Vector2.LEFT * PIN_RADIUS, head + Vector2.RIGHT * PIN_RADIUS], Color.WHITE)
		draw_circle(head, PIN_RADIUS + 1.5, Color.WHITE)
		draw_circle(head, PIN_RADIUS, pin["color"])
	if marker.is_finite():
		var pulse: float = fposmod(Time.get_ticks_msec() / 1000.0 / PULSE_SECONDS, 1.0)
		var color: Color = _get_color("marker")
		draw_circle(to_pixels(marker), MARKER_RADIUS * (1.0 + pulse * 1.6), Color(color, 0.45 * (1.0 - pulse)))
		draw_circle(to_pixels(marker), MARKER_RADIUS + 1.5, Color.WHITE)
		draw_circle(to_pixels(marker), MARKER_RADIUS, color)


func _draw_area(rect: Rect2, color: Color) -> void:
	var start: Vector2 = to_pixels(rect.position)
	draw_rect(Rect2(start, to_pixels(rect.end) - start), color)


func _draw_building(building: Dictionary) -> void:
	var rule: Dictionary = _get_solid_rule(str(building["model"]))
	var half: Vector2 = Vector2(float(rule["size"][0]), float(rule["size"][2])) * 0.5
	var place: Vector2 = CityMap.to_place(building["at"])
	var yaw: float = CityMap.to_yaw(building["at"])
	var one: Vector2 = CityMap.from_local(place, yaw, Vector2(-half.x, -half.y * 2.0))
	var other: Vector2 = CityMap.from_local(place, yaw, Vector2(half.x, 0.0))
	_draw_area(Rect2(one, other - one).abs(), _get_color("building"))


func _get_solid_rule(model_id: String) -> Dictionary:
	var rules: Dictionary = _plan["solids"]
	return rules[model_id] if rules.has(model_id) else rules[model_id.left(model_id.rfind("_"))]


func _draw_name(area: Dictionary) -> void:
	var rect: Rect2 = CityMap.to_rect(area["bounds"]).intersection(_bounds)
	var font: Font = get_theme_default_font()
	var text: String = area["name"]
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var spot: Vector2 = to_pixels(rect.get_center()) - Vector2(text_size.x * 0.5, -text_size.y * 0.25)
	spot.x = clampf(spot.x, MARGIN, size.x - text_size.x - MARGIN)
	draw_string_outline(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, LABEL_OUTLINE, LABEL_OUTLINE_COLOR)
	draw_string(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(str(area["color"])))


func _get_color(color_id: String) -> Color:
	return Color(str(_colors[color_id]))
