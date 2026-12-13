class_name MissionCard
extends PanelContainer
## The running mission and its next step. The world, the phone and the computer show the same card.
## A click opens the chat with whoever gave the mission, where that is possible.

signal pressed

const ACCENT: Color = Color("#F59E0B")
const ACCENT_WIDTH: float = 4.0
const ICON_SIZE: float = 20.0
## Padding of the theme around the content.
const PADDING: float = 26.0
const GAP: int = 10
const MAX_LINES: int = 4

var _title: Label
var _count: Label
var _step: Label


## A flat card is one line high, for the edge of a screen.
func _init(width: float, is_flat: bool, can_open: bool) -> void:
	theme_type_variation = &"HudCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(width, 0.0)
	var row: BoxContainer = _add_box(self, false, GAP)
	var accent: ColorRect = ColorRect.new()
	accent.color = ACCENT
	accent.custom_minimum_size = Vector2(ACCENT_WIDTH, 0.0)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(accent)
	var content: BoxContainer = row if is_flat else _add_box(row, true, 4)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var header: BoxContainer = _add_box(content, false, 8)
	header.add_child(UiIcons.rect("mission_main", ICON_SIZE, ACCENT))
	_title = UiFactory.label("", &"StrongLabel")
	header.add_child(_title)
	_count = UiFactory.label("", UiFactory.MUTED)
	header.add_child(_count)
	_step = UiFactory.label("", &"", not is_flat)
	_step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(_step)
	if not is_flat:
		_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		# Gives the text its width from the start, so it never asks for the height of a narrow column.
		_step.custom_minimum_size.x = width - PADDING - ACCENT_WIDTH - GAP
		_step.max_lines_visible = MAX_LINES
	if can_open:
		_add_button()
	hide()


## Hides the card while there is no mission. Cheap enough to be called all the time.
func show_mission(story: StoryOperations) -> void:
	var mission: Dictionary = story.missions.get_current()
	visible = not mission.is_empty()
	if mission.is_empty():
		return
	_set_text(_title, str(mission["title"]))
	_set_text(_count, "%d/%d" % [story.missions.done_steps.size(), (mission["steps"] as Array).size()])
	_set_text(_step, story.fill(str(story.missions.get_next_step().get("text", ""))))


func _add_button() -> void:
	# Lies over the whole card, so a click anywhere works.
	var button: Button = UiFactory.button("", pressed.emit)
	button.flat = true
	button.tooltip_text = "Open the conversation"
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_child(button)


static func _set_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


static func _add_box(parent: Node, is_vertical: bool, separation: int) -> BoxContainer:
	var result: BoxContainer = UiFactory.box(is_vertical, separation)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(result)
	return result
