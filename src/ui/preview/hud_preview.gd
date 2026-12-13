class_name HudPreview
extends Control
## Standalone gallery of candidate game frames, filled with sample data from data/hud_preview.json.
## Run this scene on its own (F6). Nothing in the game loads it.

const CATALOG: String = "hud_preview"
const MARGIN: float = 16.0
const BAR_HEIGHT: float = 58.0
const SLIM_BAR_HEIGHT: float = 46.0
const TRACKER_WIDTH: float = 310.0
const NOTIFICATION_WIDTH: float = 540.0
const VITAL_WIDTH: float = 150.0
const DOCK_BUTTON: Vector2 = Vector2(92.0, 74.0)
const NAV_BUTTON: Vector2 = Vector2(88.0, 50.0)
const ICON_BUTTON: Vector2 = Vector2(44.0, 40.0)
const SYSTEM_FONTS: PackedStringArray = ["Bahnschrift", "Segoe UI", "Roboto", "Noto Sans"]
const WORLD_BACK: Color = Color("16202F")
const WORLD_FLOOR: Color = Color("22304A")
const WORLD_WALL: Color = Color("2C3E5C")
const WORLD_BLOCK: Color = Color("3A4E70")
const BLOCK_SPOTS: Array[Vector2] = [
	Vector2(-0.45, 0.0), Vector2(-0.2, -0.3), Vector2(0.1, 0.2), Vector2(0.35, -0.1), Vector2(-0.1, 0.45)
]
const OFFICE_DOCK: Array[Array] = [
	["hammer", "cyan", "Build"],
	["folder", "amber", "Projects"],
	["people", "emerald", "Staff"],
	["calendar", "coral", "Releases"],
	["laptop", "cyan", "Company OS"],
]
const STREET_DOCK: Array[Array] = [
	["briefcase", "amber", "Contracts"],
	["brain", "emerald", "Skills"],
	["laptop", "cyan", "Company OS"],
]
const TABS: Array[Array] = [
	["building", "Office"], ["people", "Staff"], ["rocketship", "Projects"], ["calendar", "Releases"], ["person", "Founder"]
]
const ACTIVE_TAB: String = "Projects"
const ACTIVE_DOCK: String = "Staff"
const SCREEN_KEYS: Dictionary = {
	KEY_Q: ScreenPreview.COMPANY_OS, KEY_W: ScreenPreview.NEW_PROJECT, KEY_E: ScreenPreview.AWARDS, KEY_R: ScreenPreview.DIALOGUE
}

var _data: Dictionary = {}
var _layout_root: Control
var _layout_buttons: Array[Button] = []
var _font_button: Button
var _switcher: PanelContainer
var _screen_root: Control
var _screen_buttons: Dictionary = {}
var _screens: ScreenPreview
var _current_screen: String = ""
var _builders: Array[Callable] = []
var _current: int = 0
var _default_theme: Theme
var _system_theme: Theme


func _ready() -> void:
	_data = DataLoader.get_catalog(CATALOG)
	_builders = [_build_notch, _build_strip, _build_two_rows, _build_floating, _build_status_bar]
	_default_theme = theme
	_system_theme = theme.duplicate() as Theme
	var font: SystemFont = SystemFont.new()
	font.font_names = SYSTEM_FONTS
	_system_theme.default_font = font
	_layout_root = Control.new()
	_layout_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layout_root)
	_layout_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen_root = Control.new()
	_screen_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen_root)
	_screen_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screens = ScreenPreview.new(_data)
	_screens.changed.connect(_refresh_screen)
	_screens.close_requested.connect(show_screen.bind(""))
	_build_switcher()
	show_layout(0)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var index: int = key.physical_keycode - KEY_1
	if index >= 0 and index < _builders.size():
		show_layout(index)
	elif SCREEN_KEYS.has(key.physical_keycode):
		show_screen(str(SCREEN_KEYS[key.physical_keycode]))
	elif key.physical_keycode == KEY_F:
		toggle_font()
	elif key.physical_keycode == KEY_T:
		_screens.toggle_navigation()
	elif key.physical_keycode == KEY_H:
		_switcher.visible = not _switcher.visible
	elif key.physical_keycode == KEY_ESCAPE:
		show_screen("")


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), WORLD_BACK)
	var center: Vector2 = size * 0.5
	var half: Vector2 = Vector2(size.x * 0.34, size.y * 0.3)
	var wall: Vector2 = Vector2(0.0, size.y * 0.16)
	var left: Vector2 = center - Vector2(half.x, 0.0)
	var top: Vector2 = center - Vector2(0.0, half.y)
	var right: Vector2 = center + Vector2(half.x, 0.0)
	draw_colored_polygon(PackedVector2Array([left, top, top - wall, left - wall]), WORLD_WALL)
	draw_colored_polygon(PackedVector2Array([top, right, right - wall, top - wall]), WORLD_FLOOR.lightened(0.06))
	draw_colored_polygon(PackedVector2Array([left, top, right, center + Vector2(0.0, half.y)]), WORLD_FLOOR)
	for spot: Vector2 in BLOCK_SPOTS:
		_draw_block(center + Vector2((spot.x - spot.y) * half.x, (spot.x + spot.y) * half.y) * 0.8, half * 0.09)


func get_layout_count() -> int:
	return _builders.size()


func get_layout_root() -> Control:
	return _layout_root


func show_layout(index: int) -> void:
	_current = index
	UiFactory.clear(_layout_root)
	_builders[index].call()
	for button_index: int in _layout_buttons.size():
		_layout_buttons[button_index].set_pressed_no_signal(button_index == index)


func toggle_font() -> void:
	theme = _system_theme if theme == _default_theme else _default_theme
	_font_button.text = "Font: %s  [F]" % ("system" if theme == _system_theme else "default")


func get_screens() -> ScreenPreview:
	return _screens


func get_screen_root() -> Control:
	return _screen_root


## Opens one of the sample panels over the current frame. An empty id, or the open one again, closes it.
func show_screen(screen_id: String) -> void:
	_current_screen = "" if screen_id == _current_screen else screen_id
	_refresh_screen()


func _refresh_screen() -> void:
	UiFactory.clear(_screen_root)
	if not _current_screen.is_empty():
		_screen_root.add_child(_screens.build(_current_screen))
	for screen_id: String in _screen_buttons:
		(_screen_buttons[screen_id] as Button).set_pressed_no_signal(screen_id == _current_screen)


func _draw_block(origin: Vector2, half: Vector2) -> void:
	var rise: Vector2 = Vector2(0.0, half.y * 1.6)
	var left: Vector2 = origin - Vector2(half.x, 0.0)
	var right: Vector2 = origin + Vector2(half.x, 0.0)
	var bottom: Vector2 = origin + Vector2(0.0, half.y)
	draw_colored_polygon(PackedVector2Array([left - rise, origin - Vector2(0.0, half.y) - rise, right - rise, bottom - rise]), WORLD_BLOCK)
	draw_colored_polygon(PackedVector2Array([left - rise, bottom - rise, bottom, left]), WORLD_BLOCK.darkened(0.25))
	draw_colored_polygon(PackedVector2Array([bottom - rise, right - rise, right, bottom]), WORLD_BLOCK.darkened(0.4))


func _build_switcher() -> void:
	var panel: PanelContainer = HudKit.panel(HudKit.floating_style())
	var column: BoxContainer = UiFactory.box(true, 6)
	panel.add_child(column)
	column.add_child(HudKit.label("HUD preview", 16))
	column.add_child(HudKit.label("Keys 1 to %d change the frame" % _builders.size(), 13, HudKit.MUTED))
	var names: Array = _data["layouts"]
	for index: int in _builders.size():
		var button: Button = UiFactory.button(str(names[index]), show_layout.bind(index))
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		column.add_child(button)
		_layout_buttons.append(button)
	column.add_child(HSeparator.new())
	column.add_child(HudKit.label("Panels", 16))
	for key: Key in SCREEN_KEYS:
		var screen_id: String = SCREEN_KEYS[key]
		var text: String = "%s  [%s]" % [_screens.get_screen_name(screen_id), OS.get_keycode_string(key)]
		var button: Button = UiFactory.button(text, show_screen.bind(screen_id))
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		column.add_child(button)
		_screen_buttons[screen_id] = button
	column.add_child(UiFactory.button("Tabs or side menu  [T]", _screens.toggle_navigation))
	column.add_child(HSeparator.new())
	_font_button = UiFactory.button("Font: default  [F]", toggle_font)
	column.add_child(_font_button)
	column.add_child(HudKit.label("[H] hides this menu", 13, HudKit.MUTED))
	_switcher = panel
	add_child(panel)
	_anchor(panel, Control.PRESET_CENTER_LEFT, MARGIN, 0.0)


## V1: money on the left, the clock hanging from the middle, alerts on the right, icon dock below.
func _build_notch() -> void:
	var row: BoxContainer = _add_bar(Control.PRESET_TOP_WIDE, BAR_HEIGHT, HudKit.PANEL, 0.0)
	_add_cash_stats(row)
	row.add_child(UiFactory.spacer())
	row.add_child(_alert_chip())
	row.add_child(HudKit.inline_stat("star", HudKit.AMBER, "Reputation %d" % int(_data["reputation"])))
	row.add_child(HudKit.chip("list_unordered", "Menu", HudKit.TEXT))
	var notch_style: StyleBoxFlat = HudKit.style_box(
		HudKit.PANEL, HudKit.BORDER, Vector4i(0, 0, 14, 14), Vector4i(1, 0, 1, 1), Vector2(22.0, 9.0)
	)
	var notch: PanelContainer = HudKit.panel(notch_style)
	var column: BoxContainer = UiFactory.box(true, 9)
	notch.add_child(column)
	var date: Label = HudKit.label("%s · %s" % [_data["date_text"], _data["time_text"]], 17)
	date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(date)
	column.add_child(HudKit.speed_controls())
	_place(notch, Control.PRESET_CENTER_TOP, 0.0, 0.0)
	_place(_founder_card(false), Control.PRESET_TOP_LEFT, MARGIN, BAR_HEIGHT)
	_place(_trackers(), Control.PRESET_TOP_RIGHT, MARGIN, BAR_HEIGHT)
	_place(_dock(OFFICE_DOCK, ""), Control.PRESET_CENTER_BOTTOM, 0.0, 0.0)


## V2: one bar holds the company, the money, the clock and the navigation.
func _build_strip() -> void:
	var row: BoxContainer = _add_bar(Control.PRESET_TOP_WIDE, BAR_HEIGHT, HudKit.PANEL, 0.0)
	var company_name: String = _data["company_name"]
	row.add_child(HudKit.logo(company_name, 38.0))
	row.add_child(_two_lines(company_name, "%s · %s" % [_data["date_text"], _data["time_text"]], HudKit.TEXT))
	row.add_child(HudKit.divider())
	row.add_child(_two_lines(
		UiFactory.money(_data["company_cash"]), "%s personal" % UiFactory.money(_data["personal_cash"]), HudKit.EMERALD
	))
	row.add_child(HudKit.divider())
	row.add_child(HudKit.speed_controls())
	row.add_child(_alert_chip())
	row.add_child(UiFactory.spacer())
	for entry: Array in OFFICE_DOCK:
		row.add_child(HudKit.dock_button(
			str(entry[0]), HudKit.accent(str(entry[1])), str(entry[2]), str(entry[2]) == ACTIVE_DOCK, NAV_BUTTON, 22.0
		))
	_place(_trackers(), Control.PRESET_TOP_RIGHT, MARGIN, BAR_HEIGHT)
	_place(_vitals_strip(), Control.PRESET_BOTTOM_LEFT, MARGIN, 0.0)


## V3: figures on the first row, centered tabs on the second, like management software.
func _build_two_rows() -> void:
	var top: BoxContainer = _add_bar(Control.PRESET_TOP_WIDE, SLIM_BAR_HEIGHT, HudKit.DEEP, 0.0)
	top.add_child(UiIcons.rect("cpu", 22.0, HudKit.CYAN))
	top.add_child(HudKit.label(str(_data["company_name"]), 17))
	top.add_child(HudKit.label("%s · %s" % [_data["date_text"], _data["time_text"]], 14, HudKit.MUTED))
	top.add_child(UiFactory.spacer())
	top.add_child(HudKit.inline_stat("coins", HudKit.EMERALD, UiFactory.money(_data["company_cash"]), HudKit.EMERALD))
	top.add_child(HudKit.inline_stat("coin", HudKit.MUTED, UiFactory.money(_data["personal_cash"])))
	top.add_child(HudKit.inline_stat("star", HudKit.AMBER, "Rep %d" % int(_data["reputation"])))
	top.add_child(HudKit.inline_stat("people", HudKit.CYAN, _desks_text()))
	var bottom: BoxContainer = _add_bar(Control.PRESET_TOP_WIDE, SLIM_BAR_HEIGHT, HudKit.PANEL, SLIM_BAR_HEIGHT)
	bottom.add_child(HudKit.speed_controls())
	bottom.add_child(UiFactory.spacer())
	bottom.add_child(_alert_chip())
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.get_parent().add_child(center)
	var tabs: BoxContainer = UiFactory.box(false, 4)
	center.add_child(tabs)
	for entry: Array in TABS:
		tabs.add_child(HudKit.tab_button(str(entry[0]), str(entry[1]), str(entry[1]) == ACTIVE_TAB, SLIM_BAR_HEIGHT))
	_place(_founder_card(false), Control.PRESET_TOP_LEFT, MARGIN, SLIM_BAR_HEIGHT * 2.0)
	_place(_production_strip(), Control.PRESET_BOTTOM_LEFT, MARGIN, 0.0)


## V4: no bar at all. Cards float over the world and the founder comes first.
func _build_floating() -> void:
	_place(_founder_card(true), Control.PRESET_TOP_LEFT, MARGIN, 0.0)
	var date_card: PanelContainer = HudKit.panel(HudKit.floating_style(Vector2(22.0, 8.0)))
	var column: BoxContainer = UiFactory.box(true, -3)
	date_card.add_child(column)
	for line: Label in [
		HudKit.label(str(_data["date_text"]), 17),
		HudKit.label("%s · %s" % [_data["time_text"], _data["location"]], 14, HudKit.MUTED),
	]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(line)
	_place(date_card, Control.PRESET_CENTER_TOP, MARGIN, 0.0)
	var speed_card: PanelContainer = HudKit.panel(HudKit.floating_style(Vector2(10.0, 8.0)))
	var row: BoxContainer = UiFactory.box(false, 10)
	speed_card.add_child(row)
	row.add_child(HudKit.speed_controls())
	row.add_child(_alert_chip())
	_place(speed_card, Control.PRESET_TOP_RIGHT, MARGIN, 0.0)
	_place(_trackers(), Control.PRESET_TOP_RIGHT, MARGIN, BAR_HEIGHT + MARGIN * 0.5)
	_place(_dock(STREET_DOCK, ""), Control.PRESET_CENTER_BOTTOM, 0.0, 0.0)


## V5: everything sits in one bar at the bottom and notifications stack at the top.
func _build_status_bar() -> void:
	var row: BoxContainer = _add_bar(Control.PRESET_BOTTOM_WIDE, SLIM_BAR_HEIGHT + 6.0, HudKit.PANEL, 0.0)
	var company_name: String = _data["company_name"]
	row.add_child(HudKit.logo(company_name, 34.0))
	row.add_child(HudKit.label(company_name, 16))
	row.add_child(HudKit.divider())
	row.add_child(HudKit.inline_stat("coins", HudKit.EMERALD, UiFactory.money(_data["company_cash"]), HudKit.EMERALD))
	row.add_child(HudKit.inline_stat("coin", HudKit.MUTED, UiFactory.money(_data["personal_cash"])))
	row.add_child(HudKit.inline_stat("people", HudKit.CYAN, _desks_text()))
	row.add_child(HudKit.divider())
	for entry: Array in OFFICE_DOCK:
		var button: Button = HudKit.dock_button(
			str(entry[0]), HudKit.accent(str(entry[1])), "", str(entry[2]) == ACTIVE_DOCK, ICON_BUTTON, 24.0
		)
		button.tooltip_text = str(entry[2])
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(button)
	row.add_child(UiFactory.spacer())
	row.add_child(HudKit.label("%s · %s" % [_data["date_text"], _data["time_text"]], 15))
	row.add_child(HudKit.speed_controls())
	row.add_child(_alert_chip())
	var stack: BoxContainer = UiFactory.box(true, 6)
	for entry: Dictionary in _data["notifications"]:
		stack.add_child(HudKit.notification_card(
			str(entry["icon"]), HudKit.accent(str(entry["color"])), str(entry["title"]), str(entry["text"]), NOTIFICATION_WIDTH
		))
	_place(stack, Control.PRESET_CENTER_TOP, MARGIN, 0.0)
	_place(_founder_card(false), Control.PRESET_TOP_LEFT, MARGIN, 0.0)
	_place(_trackers(), Control.PRESET_TOP_RIGHT, MARGIN, 0.0)


## Adds a full-width bar on the given edge and returns the row inside it.
func _add_bar(preset: Control.LayoutPreset, height: float, background: Color, drop: float) -> BoxContainer:
	var border: Vector4i = Vector4i(0, 1, 0, 0) if preset == Control.PRESET_BOTTOM_WIDE else Vector4i(0, 0, 0, 1)
	var bar: PanelContainer = HudKit.panel(
		HudKit.style_box(background, HudKit.BORDER, HudKit.NO_ROUND, border, Vector2(MARGIN, 0.0))
	)
	bar.custom_minimum_size.y = height
	var row: BoxContainer = UiFactory.box(false, 14)
	bar.add_child(row)
	_place(bar, preset, 0.0, drop)
	return row


func _add_cash_stats(row: BoxContainer) -> void:
	row.add_child(HudKit.stat(
		"coins", HudKit.EMERALD, UiFactory.money(_data["company_cash"]), str(_data["company_name"]), HudKit.EMERALD
	))
	row.add_child(HudKit.divider())
	row.add_child(HudKit.stat("coin", HudKit.MUTED, UiFactory.money(_data["personal_cash"]), "Personal"))


func _two_lines(title: String, caption: String, title_color: Color) -> BoxContainer:
	var column: BoxContainer = UiFactory.box(true, -5)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(HudKit.label(title, 18, title_color))
	column.add_child(HudKit.label(caption, 13, HudKit.MUTED))
	return column


func _alert_chip() -> PanelContainer:
	return HudKit.chip("bell", "%d alerts" % int(_data["alerts"]), HudKit.AMBER)


func _desks_text() -> String:
	return "%d / %d desks" % [int(_data["desks_used"]), int(_data["desks_total"])]


func _vitals(is_vertical: bool) -> BoxContainer:
	var box: BoxContainer = UiFactory.box(is_vertical, 4 if is_vertical else 16)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(HudKit.vital("lightning_bolt", HudKit.EMERALD, _data["energy"], VITAL_WIDTH))
	box.add_child(HudKit.vital("bullseye", HudKit.CYAN, _data["focus"], VITAL_WIDTH))
	box.add_child(HudKit.vital("fire", HudKit.CORAL, _data["stress"], VITAL_WIDTH))
	return box


func _vitals_strip() -> PanelContainer:
	var panel: PanelContainer = HudKit.panel(HudKit.floating_style())
	panel.add_child(_vitals(false))
	return panel


## Portrait and vitals. With money it becomes the main card of the street frame.
func _founder_card(has_money: bool) -> PanelContainer:
	var panel: PanelContainer = HudKit.panel(HudKit.floating_style())
	var row: BoxContainer = UiFactory.box(false, 14)
	panel.add_child(row)
	row.add_child(HudKit.avatar(64.0 if has_money else 52.0, HudKit.CYAN))
	row.add_child(_vitals(true))
	if has_money:
		row.add_child(HudKit.divider(52.0))
		var column: BoxContainer = UiFactory.box(true, -4)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_child(HudKit.label(UiFactory.money(_data["personal_cash"]), 26))
		column.add_child(HudKit.label(
			"%s %s" % [_data["company_name"], UiFactory.money(_data["company_cash"])], 14, HudKit.EMERALD
		))
		row.add_child(column)
	return panel


func _trackers() -> BoxContainer:
	var column: BoxContainer = UiFactory.box(true, 10)
	var project: Dictionary = _data["project"]
	var contract: Dictionary = _data["contract"]
	column.add_child(HudKit.tracker_card(
		"Project: %s" % project["name"], project["progress"], str(project["status"]), HudKit.CYAN, TRACKER_WIDTH
	))
	column.add_child(HudKit.tracker_card(
		"Contract: %s" % contract["name"], contract["progress"], str(contract["status"]), HudKit.EMERALD, TRACKER_WIDTH
	))
	return column


func _production_strip() -> PanelContainer:
	var project: Dictionary = _data["project"]
	var panel: PanelContainer = HudKit.panel(HudKit.floating_style(Vector2(0.0, 0.0)))
	var row: BoxContainer = UiFactory.box(false, 12)
	panel.add_child(row)
	var stripe: ColorRect = ColorRect.new()
	stripe.color = HudKit.AMBER
	stripe.custom_minimum_size.x = 4.0
	row.add_child(stripe)
	row.add_child(UiIcons.rect("code", 26.0, HudKit.AMBER))
	var column: BoxContainer = UiFactory.box(true, -3)
	column.add_child(HudKit.label("In production: %s" % project["name"], 15))
	column.add_child(HudKit.label("%d%% · %s" % [int(project["progress"]), project["status"]], 13, HudKit.MUTED))
	row.add_child(HudKit.padded(column, Vector2(0.0, 8.0)))
	row.add_child(UiFactory.spacer())
	return panel


func _dock(entries: Array[Array], active: String) -> PanelContainer:
	var style: StyleBoxFlat = HudKit.style_box(
		HudKit.PANEL, HudKit.BORDER, Vector4i(14, 14, 0, 0), Vector4i(1, 1, 1, 0), Vector2(10.0, 6.0)
	)
	var panel: PanelContainer = HudKit.panel(style)
	var row: BoxContainer = UiFactory.box(false, 4)
	panel.add_child(row)
	for entry: Array in entries:
		row.add_child(HudKit.dock_button(
			str(entry[0]), HudKit.accent(str(entry[1])), str(entry[2]), str(entry[2]) == active, DOCK_BUTTON, 32.0
		))
	return panel


func _place(control: Control, preset: Control.LayoutPreset, margin: float, drop: float) -> void:
	_layout_root.add_child(control)
	_anchor(control, preset, margin, drop)


## Pins a control to a corner or an edge. A positive drop moves it down from where the preset puts it.
func _anchor(control: Control, preset: Control.LayoutPreset, margin: float, drop: float) -> void:
	control.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, int(margin))
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_END
	if preset in [Control.PRESET_TOP_LEFT, Control.PRESET_BOTTOM_LEFT, Control.PRESET_CENTER_LEFT]:
		control.grow_horizontal = Control.GROW_DIRECTION_END
	elif preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT]:
		control.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM, Control.PRESET_BOTTOM_WIDE]:
		control.grow_vertical = Control.GROW_DIRECTION_BEGIN
	elif preset == Control.PRESET_CENTER_LEFT:
		control.grow_vertical = Control.GROW_DIRECTION_BOTH
	control.offset_top += drop
	control.offset_bottom += drop
