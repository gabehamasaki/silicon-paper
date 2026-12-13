class_name HudKit
extends RefCounted
## Building blocks of the game frame: bars, stats, speed controls, dock buttons and tracker cards.

const DEEP: Color = Color("0B1120")
const PANEL: Color = Color("111827")
const CARD: Color = Color("1E293B")
const BORDER: Color = Color("334155")
const TEXT: Color = Color("E2E8F0")
const MUTED: Color = Color("94A3B8")
const CYAN: Color = Color("38BDF8")
const EMERALD: Color = Color("10B981")
const AMBER: Color = Color("F59E0B")
const CORAL: Color = Color("F43F5E")
const CLEAR: Color = Color(0.0, 0.0, 0.0, 0.0)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.35)
const ACCENTS: Dictionary = {
	"cyan": CYAN, "emerald": EMERALD, "amber": AMBER, "coral": CORAL, "text": TEXT, "muted": MUTED
}

const RADIUS: int = 12
const ALL_ROUND: Vector4i = Vector4i(RADIUS, RADIUS, RADIUS, RADIUS)
const NO_ROUND: Vector4i = Vector4i.ZERO
const ALL_BORDERS: Vector4i = Vector4i.ONE
const NO_BORDERS: Vector4i = Vector4i.ZERO
const ACTIVE_BORDER: int = 3
const SHADOW_SIZE: int = 10
const SMALL_BUTTON_SIZE: Vector2 = Vector2(38.0, 30.0)
const SMALL_ICON_WIDTH: int = 16


static func accent(color_name: String) -> Color:
	return ACCENTS.get(color_name, TEXT)


## Radii are top-left, top-right, bottom-right, bottom-left. Borders are left, top, right, bottom.
static func style_box(background: Color, border: Color, radii: Vector4i, borders: Vector4i, margin: Vector2) -> StyleBoxFlat:
	var result: StyleBoxFlat = StyleBoxFlat.new()
	result.bg_color = background
	result.border_color = border
	result.corner_radius_top_left = radii.x
	result.corner_radius_top_right = radii.y
	result.corner_radius_bottom_right = radii.z
	result.corner_radius_bottom_left = radii.w
	result.border_width_left = borders.x
	result.border_width_top = borders.y
	result.border_width_right = borders.z
	result.border_width_bottom = borders.w
	result.content_margin_left = margin.x
	result.content_margin_right = margin.x
	result.content_margin_top = margin.y
	result.content_margin_bottom = margin.y
	return result


## The style of every panel that floats over the world.
static func floating_style(margin: Vector2 = Vector2(14.0, 10.0)) -> StyleBoxFlat:
	var result: StyleBoxFlat = style_box(PANEL, BORDER, ALL_ROUND, ALL_BORDERS, margin)
	result.shadow_color = SHADOW
	result.shadow_size = SHADOW_SIZE
	return result


static func panel(style: StyleBox) -> PanelContainer:
	var result: PanelContainer = PanelContainer.new()
	result.add_theme_stylebox_override("panel", style)
	return result


static func label(text: String, font_size: int, color: Color = TEXT) -> Label:
	var result: Label = Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	return result


## An icon beside a large value with a small caption under it.
static func stat(icon_name: String, icon_color: Color, value: String, caption: String, value_color: Color = TEXT) -> BoxContainer:
	var row: BoxContainer = UiFactory.box(false, 10)
	row.add_child(UiIcons.rect(icon_name, 28.0, icon_color))
	var column: BoxContainer = UiFactory.box(true, -5)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(label(value, 20, value_color))
	column.add_child(label(caption, 13, MUTED))
	row.add_child(column)
	return row


## A small icon followed by one line of text.
static func inline_stat(icon_name: String, icon_color: Color, text: String, text_color: Color = TEXT) -> BoxContainer:
	var row: BoxContainer = UiFactory.box(false, 6)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(UiIcons.rect(icon_name, 18.0, icon_color))
	row.add_child(label(text, 15, text_color))
	return row


static func divider(height: float = 28.0) -> ColorRect:
	var result: ColorRect = ColorRect.new()
	result.color = BORDER
	result.custom_minimum_size = Vector2(1.0, height)
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return result


static func chip(icon_name: String, text: String, color: Color) -> PanelContainer:
	var result: PanelContainer = panel(style_box(CARD, BORDER, Vector4i(8, 8, 8, 8), ALL_BORDERS, Vector2(10.0, 4.0)))
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row: BoxContainer = UiFactory.box(false, 6)
	result.add_child(row)
	row.add_child(UiIcons.rect(icon_name, 16.0, color))
	if not text.is_empty():
		row.add_child(label(text, 14, color))
	return result


## Pause, play and one button per faster speed. They only toggle; the caller wires them to the clock.
static func speed_controls() -> BoxContainer:
	var row: BoxContainer = UiFactory.box(false, 6)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var group: ButtonGroup = ButtonGroup.new()
	for multiplier: float in SimulationClock.get_speed_multipliers():
		var button: Button = Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = SMALL_BUTTON_SIZE
		_apply_small_button_look(button)
		if multiplier <= 1.0:
			button.icon = UiIcons.texture("pause" if multiplier == 0.0 else "play")
		else:
			button.text = "%dx" % int(multiplier)
		button.set_pressed_no_signal(multiplier == 1.0)
		row.add_child(button)
	return row


static func vital(icon_name: String, color: Color, value: float, bar_width: float) -> BoxContainer:
	var row: BoxContainer = UiFactory.box(false, 6)
	row.add_child(UiIcons.rect(icon_name, 16.0, color))
	var bar: ProgressBar = ProgressBar.new()
	bar.show_percentage = false
	bar.value = value
	bar.custom_minimum_size = Vector2(bar_width, 8.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", style_box(DEEP, BORDER, Vector4i(4, 4, 4, 4), NO_BORDERS, Vector2.ZERO))
	bar.add_theme_stylebox_override("fill", style_box(color, color, Vector4i(4, 4, 4, 4), NO_BORDERS, Vector2.ZERO))
	row.add_child(bar)
	var number: Label = label(str(roundi(value)), 13, MUTED)
	number.custom_minimum_size.x = 24.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	return row


## A round portrait frame. The founder's face goes here once the frame is wired to the game.
static func avatar(diameter: float, color: Color) -> PanelContainer:
	var half: int = roundi(diameter * 0.5)
	var style: StyleBoxFlat = style_box(CARD, color, Vector4i(half, half, half, half), Vector4i(2, 2, 2, 2), Vector2.ZERO)
	var result: PanelContainer = panel(style)
	result.custom_minimum_size = Vector2(diameter, diameter)
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.add_child(UiIcons.rect("person", diameter * 0.55, color))
	return result


## A square tile with the first letter of a company name.
static func logo(company_name: String, side: float) -> PanelContainer:
	var result: PanelContainer = panel(style_box(CYAN, CYAN, Vector4i(8, 8, 8, 8), NO_BORDERS, Vector2.ZERO))
	result.custom_minimum_size = Vector2(side, side)
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var letter: Label = label(company_name.left(1), roundi(side * 0.55), DEEP)
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result.add_child(letter)
	return result


## A large icon over a caption. The active one carries a cyan line under it.
static func dock_button(icon_name: String, color: Color, text: String, is_active: bool, button_size: Vector2, icon_size: float) -> Button:
	var result: Button = Button.new()
	result.focus_mode = Control.FOCUS_NONE
	result.custom_minimum_size = button_size
	var radii: Vector4i = Vector4i(10, 10, 10, 10)
	var idle: StyleBoxFlat = style_box(CLEAR, CLEAR, radii, NO_BORDERS, Vector2.ZERO)
	if is_active:
		idle = style_box(CARD, CYAN, Vector4i(10, 10, 0, 0), Vector4i(0, 0, 0, ACTIVE_BORDER), Vector2.ZERO)
	var hover: StyleBoxFlat = idle if is_active else style_box(CARD, CARD, radii, NO_BORDERS, Vector2.ZERO)
	_apply_styles(result, idle, hover, hover)
	var column: BoxContainer = UiFactory.box(true, 2)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(UiIcons.rect(icon_name, icon_size, color))
	if not text.is_empty():
		var caption: Label = label(text, 13, TEXT if is_active else MUTED)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
	result.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return result


## A flat tab with an icon and a label. The active one is cyan and underlined.
static func tab_button(icon_name: String, text: String, is_active: bool, height: float) -> Button:
	var result: Button = Button.new()
	result.focus_mode = Control.FOCUS_NONE
	result.text = text
	result.icon = UiIcons.texture(icon_name)
	result.custom_minimum_size.y = height
	var color: Color = CYAN if is_active else MUTED
	var margin: Vector2 = Vector2(12.0, 0.0)
	var underline: Vector4i = Vector4i(0, 0, 0, ACTIVE_BORDER if is_active else 0)
	var idle: StyleBoxFlat = style_box(CLEAR, CYAN, NO_ROUND, underline, margin)
	_apply_styles(result, idle, style_box(CARD, CYAN, NO_ROUND, underline, margin), idle)
	_apply_colors(result, color, TEXT if not is_active else CYAN, color)
	result.add_theme_constant_override("icon_max_width", 18)
	result.add_theme_font_size_override("font_size", 15)
	return result


## A window-style card: title band, percentage, bar and one line of status.
static func tracker_card(title: String, progress: float, status: String, color: Color, width: float) -> PanelContainer:
	var result: PanelContainer = panel(floating_style(Vector2.ZERO))
	result.custom_minimum_size.x = width
	var column: BoxContainer = UiFactory.box(true, 0)
	result.add_child(column)
	var band_radii: Vector4i = Vector4i(RADIUS - 1, RADIUS - 1, 0, 0)
	var band: PanelContainer = panel(style_box(CARD, BORDER, band_radii, Vector4i(1, 1, 1, 1), Vector2(12.0, 6.0)))
	band.add_child(label(title, 15))
	column.add_child(band)
	var body: BoxContainer = UiFactory.box(true, 5)
	body.add_child(label("%d%% completed" % roundi(progress), 13, color))
	var bar: ProgressBar = UiFactory.progress_bar(&"", 8.0)
	bar.value = progress
	bar.add_theme_stylebox_override("fill", style_box(color, color, Vector4i(4, 4, 4, 4), NO_BORDERS, Vector2.ZERO))
	body.add_child(bar)
	body.add_child(label(status, 13, MUTED))
	column.add_child(padded(body, Vector2(12.0, 9.0)))
	return result


static func notification_card(icon_name: String, color: Color, title: String, text: String, width: float) -> PanelContainer:
	var result: PanelContainer = panel(floating_style(Vector2(14.0, 8.0)))
	result.custom_minimum_size.x = width
	var row: BoxContainer = UiFactory.box(false, 12)
	result.add_child(row)
	row.add_child(UiIcons.rect(icon_name, 26.0, color))
	var column: BoxContainer = UiFactory.box(true, -3)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(label(title, 13, MUTED))
	column.add_child(label(text, 15))
	row.add_child(column)
	row.add_child(UiIcons.rect("cross", 14.0, MUTED))
	return result


static func padded(content: Control, margin: Vector2) -> MarginContainer:
	var result: MarginContainer = MarginContainer.new()
	result.add_theme_constant_override("margin_left", roundi(margin.x))
	result.add_theme_constant_override("margin_right", roundi(margin.x))
	result.add_theme_constant_override("margin_top", roundi(margin.y))
	result.add_theme_constant_override("margin_bottom", roundi(margin.y))
	result.add_child(content)
	return result


static func _apply_small_button_look(button: Button) -> void:
	var radii: Vector4i = Vector4i(6, 6, 6, 6)
	var margin: Vector2 = Vector2(6.0, 2.0)
	_apply_styles(
		button,
		style_box(CARD, BORDER, radii, ALL_BORDERS, margin),
		style_box(CARD, MUTED, radii, ALL_BORDERS, margin),
		style_box(DEEP, CYAN, radii, Vector4i(2, 2, 2, 2), margin)
	)
	_apply_colors(button, TEXT, TEXT, CYAN)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", SMALL_ICON_WIDTH)
	button.add_theme_font_size_override("font_size", 14)


static func _apply_styles(button: Button, idle: StyleBox, hover: StyleBox, pressed: StyleBox) -> void:
	button.add_theme_stylebox_override("normal", idle)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)


static func _apply_colors(button: Button, idle: Color, hover: Color, pressed: Color) -> void:
	var states: Dictionary = {"": idle, "_hover": hover, "_pressed": pressed, "_hover_pressed": pressed}
	for state: String in states:
		var color: Color = states[state]
		button.add_theme_color_override("font%s_color" % state, color)
		button.add_theme_color_override("icon%s_color" % ("_normal" if state.is_empty() else state), color)
