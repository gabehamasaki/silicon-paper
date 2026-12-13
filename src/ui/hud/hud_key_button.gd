class_name HudKeyButton
extends Button
## A button that shows the key doing the same thing.

const GAP: int = 10

var _row: BoxContainer


func _init(key_name: String, caption: String) -> void:
	theme_type_variation = &"HudKeyButton"
	focus_mode = Control.FOCUS_NONE
	_row = UiFactory.box(false, GAP)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	_row.add_child(KeyCap.new(key_name))
	_row.add_child(UiFactory.label(caption, &"StrongLabel"))
	_row.minimum_size_changed.connect(update_minimum_size)
	add_child(_row)


func _get_minimum_size() -> Vector2:
	return _row.get_combined_minimum_size() + get_theme_stylebox("normal").get_minimum_size()
