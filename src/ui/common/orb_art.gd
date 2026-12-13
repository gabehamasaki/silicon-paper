class_name OrbArt
extends RefCounted
## Draws the points of a product as orbs. A type without a picture becomes a plain ball of its color.

const PICTURE: String = "orb_%s"
const ARRIVE_STRIP: String = "orb_arrive"
const FIXED_STRIP: String = "orb_bug_splat"
const SHINE_OFFSET: Vector2 = Vector2(-0.16, -0.2)
const SHINE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.55)
const EDGE_COLOR: Color = Color("#0B1120")

## A drawing does not keep its picture alive, and a picture nobody holds turns into a white square.
static var _pictures: Dictionary = {}


static func get_picture(picture_id: String) -> Texture2D:
	if not _pictures.has(picture_id):
		_pictures[picture_id] = GameArt.texture(GameArt.ORBS, picture_id)
	return _pictures[picture_id]


static func get_types() -> Array:
	return DataLoader.get_entries("project_points", "types")


static func get_type(type_id: String) -> Dictionary:
	return DataLoader.find_entry("project_points", "types", "type_id", type_id)


static func draw(canvas: CanvasItem, type_id: String, center: Vector2, size: float, alpha: float = 1.0) -> void:
	var picture: Texture2D = get_picture(PICTURE % type_id)
	if picture != null:
		var corner: Vector2 = center - Vector2(size, size) * 0.5
		canvas.draw_texture_rect(picture, Rect2(corner, Vector2(size, size)), false, Color(1.0, 1.0, 1.0, alpha))
		return
	var color: Color = Color(str(get_type(type_id).get("color", "#FFFFFF")))
	canvas.draw_circle(center, size * 0.46, Color(EDGE_COLOR, alpha))
	canvas.draw_circle(center, size * 0.41, Color(color, alpha))
	canvas.draw_circle(center + SHINE_OFFSET * size, size * 0.1, Color(SHINE_COLOR, SHINE_COLOR.a * alpha))


## One picture of an effect strip, which is white, in the color of a type. Progress goes from 0 to 1.
static func draw_strip(
	canvas: CanvasItem, strip_id: String, type_id: String, center: Vector2, size: float, progress: float
) -> void:
	var strip: Texture2D = get_picture(strip_id)
	if strip == null:
		return
	var frame_size: float = strip.get_height()
	var count: int = roundi(strip.get_width() / frame_size)
	var frame: int = clampi(floori(progress * count), 0, count - 1)
	canvas.draw_texture_rect_region(
		strip, Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size)),
		Rect2(frame * frame_size, 0.0, frame_size, frame_size), Color(str(get_type(type_id)["color"]))
	)


## Points where there is little room, e.g. "12.4k".
static func format_points(points: float) -> String:
	return "%d" % floori(points) if points < 10000.0 else "%.1fk" % (points / 1000.0)
