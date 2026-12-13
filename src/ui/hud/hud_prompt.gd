class_name HudPrompt
extends PanelContainer
## Says what the interaction key does right now, in a bubble above the founder.

const KEY_NAME: String = "E"
const TAIL_SIZE: Vector2 = Vector2(18.0, 10.0)
const SCREEN_MARGIN: float = 12.0

var _label: Label


func _init() -> void:
	theme_type_variation = &"HudCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row: BoxContainer = UiFactory.box(false, 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.add_child(KeyCap.new(KEY_NAME))
	_label = UiFactory.label("", &"StrongLabel")
	row.add_child(_label)
	hide()


func _draw() -> void:
	var panel: StyleBoxFlat = get_theme_stylebox("panel") as StyleBoxFlat
	if panel == null:
		return
	var center: float = size.x * 0.5
	draw_colored_polygon(PackedVector2Array([
		Vector2(center - TAIL_SIZE.x * 0.5, size.y), Vector2(center + TAIL_SIZE.x * 0.5, size.y),
		Vector2(center, size.y + TAIL_SIZE.y)
	]), panel.bg_color)


## An empty text hides the bubble.
func show_text(text: String) -> void:
	visible = not text.is_empty()
	_label.text = text
	reset_size()


## Puts the tip of the bubble on the given point, as far as the free part of the screen allows.
func point_at(screen_point: Vector2, free_area: Rect2) -> void:
	var lowest: Vector2 = free_area.position + Vector2.ONE * SCREEN_MARGIN
	var highest: Vector2 = free_area.end - size - Vector2(SCREEN_MARGIN, SCREEN_MARGIN + TAIL_SIZE.y)
	var wanted: Vector2 = screen_point - Vector2(size.x * 0.5, size.y + TAIL_SIZE.y)
	position = wanted.clamp(lowest, highest.max(lowest)).round()
