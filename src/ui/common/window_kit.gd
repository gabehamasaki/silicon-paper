class_name WindowKit
extends RefCounted
## Building blocks of every panel that opens over the game: title band, navigation, tiles, rows and tags.

const INNER_RADIUS: int = HudKit.RADIUS - 1
const CARD_RADII: Vector4i = Vector4i(10, 10, 10, 10)
const TAG_RADII: Vector4i = Vector4i(5, 5, 5, 5)
const BUTTON_RADII: Vector4i = Vector4i(7, 7, 7, 7)
const KNOB_SIZE: int = 20
const ICON_TILE: float = 40.0
const STATE_ACTIVE: String = "active"
const STATE_LOCKED: String = "locked"

static var _knob: Texture2D


## Adds nothing to the tree. Returns the column of a new panel; the panel itself is its parent.
static func window(title: String, icon_name: String, subtitle: String, right_text: String, window_size: Vector2, on_close: Callable) -> BoxContainer:
	var panel: PanelContainer = HudKit.panel(HudKit.floating_style(Vector2.ONE))
	panel.custom_minimum_size = window_size
	var column: BoxContainer = UiFactory.box(true, 0)
	panel.add_child(column)
	var band: PanelContainer = HudKit.panel(HudKit.style_box(
		HudKit.CARD, HudKit.BORDER, Vector4i(INNER_RADIUS, INNER_RADIUS, 0, 0), Vector4i(0, 0, 0, 1), Vector2(16.0, 9.0)
	))
	column.add_child(band)
	var row: BoxContainer = UiFactory.box(false, 10)
	band.add_child(row)
	row.add_child(UiIcons.rect(icon_name, 22.0, HudKit.CYAN))
	row.add_child(HudKit.label(title, 19))
	row.add_child(HudKit.label(subtitle, 14, HudKit.MUTED))
	row.add_child(UiFactory.spacer())
	row.add_child(HudKit.label(right_text, 17, HudKit.EMERALD))
	var close: Button = HudKit.dock_button("cross", HudKit.MUTED, "", false, Vector2(30.0, 30.0), 14.0)
	close.pressed.connect(on_close)
	row.add_child(close)
	return column


## Adds the padded content area to a panel column and returns it.
static func body(column: BoxContainer, separation: int = 12) -> BoxContainer:
	var result: BoxContainer = UiFactory.box(true, separation)
	var padding: MarginContainer = HudKit.padded(result, Vector2(16.0, 14.0))
	padding.size_flags_vertical = Control.SIZE_EXPAND_FILL
	padding.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(padding)
	return result


## Adds the dark bar at the bottom of a panel column and returns its row.
static func footer(column: BoxContainer) -> BoxContainer:
	var bar: PanelContainer = HudKit.panel(HudKit.style_box(
		HudKit.DEEP, HudKit.BORDER, Vector4i(0, 0, INNER_RADIUS, INNER_RADIUS), Vector4i(0, 1, 0, 0), Vector2(16.0, 10.0)
	))
	column.add_child(bar)
	var row: BoxContainer = UiFactory.box(false, 16)
	bar.add_child(row)
	return row


static func card(margin: Vector2 = Vector2(12.0, 10.0), border: Color = HudKit.BORDER, border_width: int = 1) -> PanelContainer:
	var widths: Vector4i = Vector4i(border_width, border_width, border_width, border_width)
	var result: PanelContainer = HudKit.panel(HudKit.style_box(HudKit.CARD, border, CARD_RADII, widths, margin))
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return result


static func tag(text: String, color: Color, icon_name: String = "") -> PanelContainer:
	var result: PanelContainer = HudKit.panel(
		HudKit.style_box(HudKit.DEEP, color, TAG_RADII, HudKit.ALL_BORDERS, Vector2(7.0, 1.0))
	)
	result.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row: BoxContainer = UiFactory.box(false, 4)
	result.add_child(row)
	if not icon_name.is_empty():
		row.add_child(UiIcons.rect(icon_name, 12.0, color))
	row.add_child(HudKit.label(text, 13, color))
	return result


## A selectable option. Active ones are cyan, locked ones are muted with a padlock.
static func option_chip(text: String, state: String) -> PanelContainer:
	var color: Color = HudKit.TEXT
	var border: Color = HudKit.BORDER
	var background: Color = HudKit.PANEL
	if state == STATE_ACTIVE:
		color = HudKit.CYAN
		border = HudKit.CYAN
		background = HudKit.DEEP
	elif state == STATE_LOCKED:
		color = HudKit.MUTED
	var result: PanelContainer = HudKit.panel(
		HudKit.style_box(background, border, BUTTON_RADII, HudKit.ALL_BORDERS, Vector2(10.0, 4.0))
	)
	var row: BoxContainer = UiFactory.box(false, 5)
	result.add_child(row)
	if state == STATE_LOCKED:
		row.add_child(UiIcons.rect("lock", 13.0, color))
	elif state == STATE_ACTIVE:
		row.add_child(UiIcons.rect("checkmark", 13.0, color))
	row.add_child(HudKit.label(text, 14, color))
	return result


## A figure tile: small label, large value and a note under it.
static func figure(caption: String, value: String, note: String, value_color: Color, note_color: Color) -> PanelContainer:
	var result: PanelContainer = card()
	var column: BoxContainer = UiFactory.box(true, -3)
	result.add_child(column)
	column.add_child(HudKit.label(caption, 13, HudKit.MUTED))
	column.add_child(HudKit.label(value, 25, value_color))
	column.add_child(HudKit.label(note, 13, note_color))
	return result


static func section_title(text: String) -> Label:
	return HudKit.label(text, 14, HudKit.MUTED)


## A list row described by data: icon, title, subtitle, and optionally progress, value, tag and action.
static func row_card(entry: Dictionary) -> PanelContainer:
	var result: PanelContainer = card()
	var row: BoxContainer = UiFactory.box(false, 12)
	result.add_child(row)
	var color: Color = HudKit.accent(str(entry.get("color", "cyan")))
	var tile: PanelContainer = HudKit.panel(
		HudKit.style_box(HudKit.DEEP, HudKit.BORDER, Vector4i(8, 8, 8, 8), HudKit.ALL_BORDERS, Vector2.ZERO)
	)
	tile.custom_minimum_size = Vector2(ICON_TILE, ICON_TILE)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_child(UiIcons.rect(str(entry.get("icon", "info")), 22.0, color))
	row.add_child(tile)
	var column: BoxContainer = UiFactory.box(true, -2)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(column)
	column.add_child(HudKit.label(str(entry["title"]), 15))
	if entry.has("subtitle"):
		var subtitle: Label = HudKit.label(str(entry["subtitle"]), 13, HudKit.MUTED)
		subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(subtitle)
	if entry.has("progress"):
		var bar: ProgressBar = colored_bar(float(entry["progress"]), HudKit.accent(str(entry.get("progress_color", "cyan"))))
		column.add_child(HudKit.padded(bar, Vector2(0.0, 5.0)))
	if entry.has("value"):
		row.add_child(HudKit.label(str(entry["value"]), 16, HudKit.accent(str(entry.get("value_color", "text")))))
	if entry.has("tag"):
		row.add_child(tag(str(entry["tag"]), HudKit.accent(str(entry.get("tag_color", "cyan")))))
	if entry.has("action"):
		row.add_child(action_button(str(entry["action"]), bool(entry.get("primary", false))))
	return result


static func colored_bar(value: float, color: Color, height: float = 8.0) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.show_percentage = false
	bar.value = value
	bar.custom_minimum_size = Vector2(0.0, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var radii: Vector4i = Vector4i(4, 4, 4, 4)
	bar.add_theme_stylebox_override("background", HudKit.style_box(HudKit.DEEP, HudKit.BORDER, radii, HudKit.NO_BORDERS, Vector2.ZERO))
	bar.add_theme_stylebox_override("fill", HudKit.style_box(color, color, radii, HudKit.NO_BORDERS, Vector2.ZERO))
	return bar


## Primary buttons are filled emerald; the others are outlined.
static func action_button(text: String, is_primary: bool, icon_name: String = "") -> Button:
	var result: Button = Button.new()
	result.text = text
	result.focus_mode = Control.FOCUS_NONE
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var margin: Vector2 = Vector2(14.0, 6.0)
	var fill: Color = HudKit.EMERALD if is_primary else HudKit.PANEL
	var border: Color = HudKit.EMERALD if is_primary else HudKit.BORDER
	var text_color: Color = HudKit.DEEP if is_primary else HudKit.TEXT
	HudKit._apply_styles(
		result,
		HudKit.style_box(fill, border, BUTTON_RADII, HudKit.ALL_BORDERS, margin),
		HudKit.style_box(fill.lightened(0.12), border.lightened(0.2), BUTTON_RADII, HudKit.ALL_BORDERS, margin),
		HudKit.style_box(fill.darkened(0.12), border, BUTTON_RADII, HudKit.ALL_BORDERS, margin)
	)
	HudKit._apply_colors(result, text_color, text_color, text_color)
	result.add_theme_font_size_override("font_size", 15)
	if not icon_name.is_empty():
		result.icon = UiIcons.texture(icon_name)
		result.add_theme_constant_override("icon_max_width", 16)
	return result


## A side navigation entry. The active one is lit and carries a cyan line on its left.
static func nav_button(icon_name: String, text: String, is_active: bool) -> Button:
	var result: Button = Button.new()
	result.text = text
	result.icon = UiIcons.texture(icon_name)
	result.alignment = HORIZONTAL_ALIGNMENT_LEFT
	result.focus_mode = Control.FOCUS_NONE
	var margin: Vector2 = Vector2(12.0, 7.0)
	var line: Vector4i = Vector4i(HudKit.ACTIVE_BORDER if is_active else 0, 0, 0, 0)
	var radii: Vector4i = Vector4i(0, 8, 8, 0) if is_active else Vector4i(8, 8, 8, 8)
	var lit: StyleBoxFlat = HudKit.style_box(HudKit.CARD, HudKit.CYAN, radii, line, margin)
	var idle: StyleBoxFlat = lit if is_active else HudKit.style_box(HudKit.CLEAR, HudKit.CLEAR, radii, line, margin)
	HudKit._apply_styles(result, idle, lit, lit)
	var color: Color = HudKit.TEXT if is_active else HudKit.MUTED
	HudKit._apply_colors(result, color, HudKit.TEXT, HudKit.TEXT)
	result.add_theme_color_override("icon_normal_color", HudKit.CYAN if is_active else HudKit.MUTED)
	result.add_theme_constant_override("icon_max_width", 18)
	result.add_theme_constant_override("h_separation", 10)
	result.add_theme_font_size_override("font_size", 15)
	return result


static func key_value(caption: String, value: String, value_color: Color = HudKit.TEXT) -> BoxContainer:
	var row: BoxContainer = UiFactory.box(false, 8)
	row.add_child(HudKit.label(caption, 14, HudKit.MUTED))
	row.add_child(UiFactory.spacer())
	row.add_child(HudKit.label(value, 14, value_color))
	return row


## A labelled slider with its percentage on the right.
static func slider_row(caption: String, value: float) -> BoxContainer:
	var column: BoxContainer = UiFactory.box(true, 2)
	column.add_child(HudKit.label(caption, 14))
	var row: BoxContainer = UiFactory.box(false, 10)
	column.add_child(row)
	var slider: HSlider = HSlider.new()
	slider.value = value
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var radii: Vector4i = Vector4i(3, 3, 3, 3)
	slider.add_theme_stylebox_override("slider", HudKit.style_box(HudKit.DEEP, HudKit.BORDER, radii, HudKit.NO_BORDERS, Vector2(0.0, 3.0)))
	for area: String in ["grabber_area", "grabber_area_highlight"]:
		slider.add_theme_stylebox_override(area, HudKit.style_box(HudKit.CYAN, HudKit.CYAN, radii, HudKit.NO_BORDERS, Vector2(0.0, 3.0)))
	for grabber: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(grabber, _get_knob())
	row.add_child(slider)
	var percent: Label = HudKit.label("%d%%" % roundi(value), 14)
	percent.custom_minimum_size.x = 44.0
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(new_value: float) -> void: percent.text = "%d%%" % roundi(new_value))
	row.add_child(percent)
	return column


## A horizontal rule with a caption in the middle.
static func titled_rule(text: String) -> BoxContainer:
	var row: BoxContainer = UiFactory.box(false, 12)
	for index: int in 2:
		var line: ColorRect = ColorRect.new()
		line.color = HudKit.BORDER
		line.custom_minimum_size.y = 1.0
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(line)
		if index == 0:
			row.add_child(HudKit.label(text, 14, HudKit.MUTED))
	return row


## A cyan disc with a dark rim, drawn once and shared by every slider.
static func _get_knob() -> Texture2D:
	if _knob != null:
		return _knob
	var image: Image = Image.create(KNOB_SIZE, KNOB_SIZE, false, Image.FORMAT_RGBA8)
	var center: Vector2 = Vector2(KNOB_SIZE, KNOB_SIZE) * 0.5
	var radius: float = KNOB_SIZE * 0.5 - 1.0
	for y: int in KNOB_SIZE:
		for x: int in KNOB_SIZE:
			var distance: float = (Vector2(x + 0.5, y + 0.5) - center).length()
			var color: Color = HudKit.CYAN if distance < radius - 2.0 else HudKit.PANEL
			color.a = clampf(radius - distance + 0.5, 0.0, 1.0)
			image.set_pixel(x, y, color)
	_knob = ImageTexture.create_from_image(image)
	return _knob
