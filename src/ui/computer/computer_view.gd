class_name ComputerView
extends Control
## A computer seen from the chair: the room, a monitor, and on it a desktop with one app window.
## CompanyOs fills the window with the pages of the station the founder sits at.

signal app_opened(page_id: String)
signal window_closed
signal stand_up_requested

const ROOM_ID: String = "computer_room"
const MONITOR_ID: String = "computer_monitor"
const WALLPAPER_ID: String = "backdrop_city"
const ROOM_SIZE: Vector2 = Vector2(2400.0, 1300.0)
## Where the room picture starts, seen from the corner of the monitor picture.
const ROOM_OFFSET: Vector2 = Vector2(-400.0, -200.0)
const MONITOR_SIZE: Vector2 = Vector2(1600.0, 900.0)
const SCREEN_RECT: Rect2 = Rect2(65.0, 32.0, 1470.0, 758.0)
## Cups on the desk: item id and position.
const CUPS: Dictionary = {"flat_bit": Vector2(28.0, 806.0), "espresso": Vector2(1480.0, 806.0)}
const CUP_SIZE: float = 90.0
const KEY_NAME: String = "Esc"
const KEY_POSITION: Vector2 = Vector2(160.0, 836.0)
const KEY_SIZE: Vector2 = Vector2(162.0, 46.0)
## A note on the lower edge of the monitor, between the key and the cup.
const MISSION_POSITION: Vector2 = Vector2(342.0, 838.0)
const MISSION_WIDTH: float = 1110.0
const SYSTEM_NAME: String = "Company OS"
const BAR_HEIGHT: float = 42.0
const VITAL_BAR_SIZE: Vector2 = Vector2(58.0, 8.0)
const VITAL_ICON_SIZE: float = 18.0
const DOCK_TOP: float = 50.0
const DOCK_TILE_SIZE: float = 48.0
const DOCK_APP_WIDTH: float = 92.0
const WINDOW_RECT: Rect2 = Rect2(105.0, 160.0, 1260.0, 584.0)
const WINDOW_MARGIN: int = 18
const TITLE_TILE_SIZE: float = 30.0
const TITLE_ICON_SIZE: float = 17.0
const TITLE_HEIGHT: float = 46.0
const TITLE_RADIUS: int = 13
const TITLE_DARKNESS: float = 0.66
const WINDOW_COLOR: Color = Color("#141D2B")
const CLOSE_COLOR: Color = Color("#CBD5E1")
const CLOSE_ICON_SIZE: float = 18.0
const CLOSE_SIZE: float = 34.0
const NOTE_WIDTH: float = 560.0

var _monitor: Control
var _screen: Control
var _content: Control
var _mission: MissionCard


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Nothing behind the desk may be clicked.
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_monitor = Control.new()
	_monitor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_monitor)
	_monitor.set_anchors_preset(Control.PRESET_CENTER)
	_monitor.offset_left = -MONITOR_SIZE.x * 0.5
	_monitor.offset_right = MONITOR_SIZE.x * 0.5
	_monitor.offset_top = -MONITOR_SIZE.y * 0.5
	_monitor.offset_bottom = MONITOR_SIZE.y * 0.5
	_monitor.add_child(_create_picture(GameArt.UI, ROOM_ID, Rect2(ROOM_OFFSET, ROOM_SIZE)))
	_monitor.add_child(_create_picture(GameArt.UI, MONITOR_ID, Rect2(Vector2.ZERO, MONITOR_SIZE)))
	for item_id: String in CUPS:
		_monitor.add_child(_create_picture(GameArt.ITEMS, item_id, Rect2(CUPS[item_id] as Vector2, Vector2.ONE * CUP_SIZE)))
	var stand_up: HudKeyButton = HudKeyButton.new(KEY_NAME, "Stand up")
	stand_up.pressed.connect(stand_up_requested.emit)
	stand_up.custom_minimum_size = KEY_SIZE
	stand_up.position = KEY_POSITION
	stand_up.size = KEY_SIZE
	_monitor.add_child(stand_up)
	_mission = MissionCard.new(MISSION_WIDTH, true, false)
	_mission.position = MISSION_POSITION
	_monitor.add_child(_mission)
	_screen = Control.new()
	_screen.position = SCREEN_RECT.position
	_screen.size = SCREEN_RECT.size
	_screen.clip_contents = true
	_monitor.add_child(_screen)
	var wallpaper: TextureRect = _create_picture(GameArt.BRANDING, WALLPAPER_ID, Rect2(Vector2.ZERO, SCREEN_RECT.size))
	wallpaper.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_screen.add_child(wallpaper)
	_content = Control.new()
	_content.size = SCREEN_RECT.size
	_screen.add_child(_content)


func _process(_delta: float) -> void:
	if GameSession.current != null and is_visible_in_tree():
		_mission.show_mission(GameSession.current.story)


func clear() -> void:
	UiFactory.clear(_content)


## The bar and the apps of a station. An empty page id leaves the desktop without a window.
func show_desktop(access: AccessRules, session: GameSession, open_page_id: String) -> void:
	clear()
	_build_bar(access, session)
	_build_dock(access, session, open_page_id)
	if open_page_id.is_empty():
		_build_note(access.get_intro())


## Opens the window of an app and returns the column for its page. The control goes into the title bar.
func add_window(page_id: String, title_control: Control = null) -> BoxContainer:
	var window: PanelContainer = PanelContainer.new()
	window.theme_type_variation = &"DeskWindow"
	_content.add_child(window)
	# Offsets instead of a size, because texts need more height until they know their width.
	window.offset_left = WINDOW_RECT.position.x
	window.offset_top = WINDOW_RECT.position.y
	window.offset_right = WINDOW_RECT.end.x
	window.offset_bottom = WINDOW_RECT.end.y
	var column: BoxContainer = UiFactory.box(true, 0)
	window.add_child(column)
	_build_title(column, page_id, title_control)
	var padding: MarginContainer = MarginContainer.new()
	padding.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		padding.add_theme_constant_override(side, WINDOW_MARGIN)
	column.add_child(padding)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	padding.add_child(scroll)
	var page: BoxContainer = UiFactory.box(true, 8)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	return page


func _build_bar(access: AccessRules, session: GameSession) -> void:
	var bar: PanelContainer = PanelContainer.new()
	bar.theme_type_variation = &"DeskBar"
	_content.add_child(bar)
	bar.size = Vector2(SCREEN_RECT.size.x, BAR_HEIGHT)
	var row: BoxContainer = UiFactory.box(false, 18)
	bar.add_child(row)
	row.add_child(UiFactory.label(SYSTEM_NAME, &"StrongLabel"))
	row.add_child(UiFactory.label(access.get_title(), UiFactory.MUTED))
	row.add_child(UiFactory.spacer())
	var founder: FounderData = session.founder
	var values: Array[float] = [founder.energy, founder.focus, founder.stress]
	for index: int in HudTopBar.VITALS.size():
		var vital: Dictionary = HudTopBar.VITALS[index]
		var pair: BoxContainer = UiFactory.box(false, 7)
		pair.tooltip_text = "%s %d%%" % [vital["name"], roundi(values[index])]
		pair.mouse_filter = Control.MOUSE_FILTER_STOP
		row.add_child(pair)
		pair.add_child(UiIcons.rect(str(vital["icon"]), VITAL_ICON_SIZE, vital["color"]))
		var meter: ProgressBar = UiFactory.progress_bar(vital["bar"], VITAL_BAR_SIZE.y)
		meter.custom_minimum_size = VITAL_BAR_SIZE
		meter.value = values[index]
		meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(meter)
	var cash: Label = UiFactory.label(UiFactory.money(founder.personal_cash), &"StrongLabel")
	cash.add_theme_color_override("font_color", HudProjectRow.GAIN_COLOR)
	row.add_child(cash)
	var clock: WorldClockState = GameState.world_clock
	row.add_child(UiFactory.label("Day %d, Month %d, %d" % [clock.day, clock.month, clock.year], UiFactory.MUTED))
	row.add_child(UiFactory.label("%02d:%02d" % [clock.hour, clock.minute], &"StrongLabel"))


func _build_dock(access: AccessRules, session: GameSession, open_page_id: String) -> void:
	var dock: PanelContainer = PanelContainer.new()
	dock.theme_type_variation = &"DeskDock"
	_content.add_child(dock)
	dock.set_anchors_preset(Control.PRESET_CENTER_TOP)
	dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dock.offset_left = 0.0
	dock.offset_right = 0.0
	dock.offset_top = DOCK_TOP
	dock.offset_bottom = DOCK_TOP
	var row: BoxContainer = UiFactory.box(false, 0)
	dock.add_child(row)
	for page_id: String in access.get_pages():
		var app: OsAppButton = OsAppButton.new(page_id, DOCK_TILE_SIZE)
		app.custom_minimum_size = Vector2(DOCK_APP_WIDTH, 0.0)
		app.pressed.connect(app_opened.emit.bind(page_id))
		app.show_open(page_id == open_page_id)
		row.add_child(app)
		if not access.can_act(page_id, session.operations.company):
			app.show_lock()


func _build_note(text: String) -> void:
	var note: PanelContainer = PanelContainer.new()
	note.theme_type_variation = &"PhoneGlass"
	_content.add_child(note)
	note.custom_minimum_size = Vector2(NOTE_WIDTH, 0.0)
	note.position = Vector2((SCREEN_RECT.size.x - NOTE_WIDTH) * 0.5, WINDOW_RECT.position.y)
	var label: Label = UiFactory.label(text, UiFactory.MUTED, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_child(label)


func _build_title(column: BoxContainer, page_id: String, title_control: Control) -> void:
	var color: Color = CompanyOs.get_color(page_id)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color.lerp(WINDOW_COLOR, TITLE_DARKNESS)
	style.corner_radius_top_left = TITLE_RADIUS
	style.corner_radius_top_right = TITLE_RADIUS
	style.content_margin_left = 10.0
	style.content_margin_right = 8.0
	var bar: PanelContainer = PanelContainer.new()
	bar.add_theme_stylebox_override("panel", style)
	bar.custom_minimum_size = Vector2(0.0, TITLE_HEIGHT)
	column.add_child(bar)
	var row: BoxContainer = UiFactory.box(false, 12)
	bar.add_child(row)
	var tile: TextureRect = GameArt.rect(GameArt.UI, OsAppButton.TILE_ID, TITLE_TILE_SIZE)
	tile.self_modulate = color
	row.add_child(tile)
	var icon: TextureRect = UiIcons.rect(str(CompanyOs.TAB_ICONS[page_id]), TITLE_ICON_SIZE, Color.WHITE)
	icon.position = Vector2.ONE * (TITLE_TILE_SIZE - TITLE_ICON_SIZE) * 0.5
	tile.add_child(icon)
	row.add_child(UiFactory.label(CompanyOs.get_caption(page_id), &"StrongLabel"))
	row.add_child(UiFactory.spacer())
	if title_control != null:
		title_control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(title_control)
	var close: Button = UiFactory.button("", window_closed.emit)
	close.flat = true
	close.tooltip_text = "Close"
	close.custom_minimum_size = Vector2(CLOSE_SIZE, CLOSE_SIZE)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(close)
	var cross: TextureRect = UiIcons.rect("cross", CLOSE_ICON_SIZE, CLOSE_COLOR)
	cross.position = Vector2.ONE * (CLOSE_SIZE - CLOSE_ICON_SIZE) * 0.5
	close.add_child(cross)


func _create_picture(category: String, picture_id: String, area: Rect2) -> TextureRect:
	var result: TextureRect = GameArt.rect(category, picture_id, 0.0)
	result.stretch_mode = TextureRect.STRETCH_SCALE
	result.position = area.position
	result.size = area.size
	return result
