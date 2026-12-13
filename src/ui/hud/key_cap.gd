class_name KeyCap
extends PanelContainer
## A small picture of a keyboard key, shown next to what it does.


func _init(key_name: String) -> void:
	theme_type_variation = &"KeyCap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(UiFactory.label(key_name, &"KeyCapLabel"))
