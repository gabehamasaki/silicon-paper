class_name ModalPanel
extends Control
## Base of every window that covers the game: dimmed backdrop, title bar and a body column.

signal closed

const OPEN_SECONDS: float = 0.12
const BACKDROP_COLOR: Color = Color(0.02, 0.03, 0.07, 0.62)

@export var title: String = ""
@export var window_size: Vector2 = Vector2(900.0, 600.0)

var _backdrop: ColorRect
## Centers the window on the screen.
var _frame: CenterContainer
var _title_label: Label
var _header: BoxContainer
var _body: BoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop = ColorRect.new()
	_backdrop.color = BACKDROP_COLOR
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	_frame = CenterContainer.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_frame)
	var window: PanelContainer = PanelContainer.new()
	window.custom_minimum_size = window_size
	_frame.add_child(window)
	var column: BoxContainer = UiFactory.box(true, 14)
	window.add_child(column)
	_header = UiFactory.box(false, 12)
	column.add_child(_header)
	_title_label = UiFactory.label(title, UiFactory.TITLE)
	_header.add_child(_title_label)
	_header.add_child(UiFactory.spacer())
	_header.add_child(UiFactory.button("Close  [Esc]", close))
	_body = UiFactory.box(true, 10)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_body)
	hide()


func open() -> void:
	_rebuild()
	if not visible and is_inside_tree():
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, OPEN_SECONDS)
	show()


func close() -> void:
	if visible:
		hide()
		closed.emit()


## What escape does. Override when there is something to leave before the whole panel.
func cancel() -> void:
	close()


## Override to fill _body from the current session.
func _rebuild() -> void:
	pass


## Adds a scrollable column to the parent and returns it.
func _add_scroll_column(parent: Node) -> BoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var column: BoxContainer = UiFactory.box(true, 8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	return column
