class_name OrbIcon
extends Control
## The orb of one type of point, as a small picture in front of a number.

var type_id: String = "":
	set = set_type_id


func _init(new_type_id: String, icon_size: float) -> void:
	type_id = new_type_id
	custom_minimum_size = Vector2(icon_size, icon_size)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func set_type_id(value: String) -> void:
	type_id = value
	queue_redraw()


func _draw() -> void:
	OrbArt.draw(self, type_id, size * 0.5, minf(size.x, size.y))
