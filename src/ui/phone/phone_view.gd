class_name PhoneView
extends Control
## The phone in the founder's hand: body, status line, home screen and one app at a time.
## CompanyOs fills the column of an app with the same pages the computers show.

signal app_opened(page_id: String)
signal home_requested
signal contact_opened(contact_id: String)
## The button of an app leaves a conversation first, and then the app.
signal back_requested
signal put_away_requested

const FRAME_ID: String = "phone_frame"
const WALLPAPER_ID: String = "phone_wallpaper"
const CHAT_PATTERN_ID: String = "chat_background"
const SCREEN_SIZE: Vector2 = Vector2(412.0, 790.0)
## Transparent edge of the frame picture around the screen.
const FRAME_EDGE: float = 50.0
const BEZEL: float = 14.0
const RIGHT_MARGIN: float = 82.0
const BOTTOM_MARGIN: float = 26.0
const SCREEN_RADIUS: int = 46
const STATUS_HEIGHT: float = 54.0
const STATUS_MARGIN: float = 34.0
const ISLAND_SIZE: Vector2 = Vector2(105.0, 28.0)
const HEADER_HEIGHT: float = 122.0
const HEADER_DARKNESS: float = 0.68
const SCREEN_COLOR: Color = Color("#0B1120")
const HINT_COLOR: Color = Color("#FBBF24")
const CLOSE_COLOR: Color = Color("#CBD5E1")
const PAGE_MARGIN: float = 16.0
const HOME_MARGIN: float = 20.0
const SCROLLBAR_SPACE: int = 12
## Strip at the lower edge that holds the home bar.
const FOOTER_HEIGHT: float = 30.0
const HOME_BAR_SIZE: Vector2 = Vector2(125.0, 6.0)
const HEADER_TILE_SIZE: float = 42.0
const HEADER_ICON_SIZE: float = 24.0
const CLOSE_SIZE: float = 44.0
const CONTACT_PHOTO_SIZE: float = 46.0
const KEY_NAME: String = "Tab"
const MISSION_WIDTH: float = 380.0
## Space between the phone and the mission beside it.
const MISSION_GAP: float = 34.0
const MISSION_TOP: float = 60.0
const RISE_DISTANCE: float = 120.0
const RISE_SECONDS: float = 0.18

var _screen: Control
var _clock: Label
var _cash: Label
var _content: Control
var _mission: MissionCard
var _session: GameSession


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -RIGHT_MARGIN - SCREEN_SIZE.x
	offset_right = -RIGHT_MARGIN
	offset_top = -BOTTOM_MARGIN - SCREEN_SIZE.y
	offset_bottom = -BOTTOM_MARGIN
	_screen = Control.new()
	_screen.size = SCREEN_SIZE
	add_child(_screen)
	_screen.add_child(_create_picture(FRAME_ID, Vector2.ONE * -FRAME_EDGE, SCREEN_SIZE + Vector2.ONE * FRAME_EDGE * 2.0))
	_content = Control.new()
	_content.size = SCREEN_SIZE
	_screen.add_child(_content)
	_build_status()
	_build_home_bar()
	var put_away: HudKeyButton = HudKeyButton.new(KEY_NAME, "Put it away")
	put_away.pressed.connect(put_away_requested.emit)
	add_child(put_away)
	put_away.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	put_away.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	put_away.grow_vertical = Control.GROW_DIRECTION_BEGIN
	put_away.offset_left = -BEZEL * 2.0
	put_away.offset_right = -BEZEL * 2.0
	# The phone covers the mission of the HUD, so it stands beside the phone instead.
	_mission = MissionCard.new(MISSION_WIDTH, false, true)
	_mission.pressed.connect(func() -> void: contact_opened.emit(_session.story.get_tutor_id()))
	add_child(_mission)
	_mission.position = Vector2(-MISSION_GAP - MISSION_WIDTH, MISSION_TOP)


func _process(_delta: float) -> void:
	if _session != null and _session == GameSession.current and is_visible_in_tree():
		_update_status()


func clear() -> void:
	UiFactory.clear(_content)


func show_home(access: AccessRules, session: GameSession) -> void:
	_reset(session)
	_content.add_child(_create_picture(WALLPAPER_ID, Vector2.ZERO, SCREEN_SIZE))
	var home: PhoneHome = PhoneHome.new(access, session)
	home.position = Vector2(HOME_MARGIN, STATUS_HEIGHT)
	_content.add_child(home)
	# Offsets instead of a size, because texts need more height until they know their width.
	home.offset_right = SCREEN_SIZE.x - HOME_MARGIN
	home.offset_bottom = SCREEN_SIZE.y - FOOTER_HEIGHT
	home.app_opened.connect(app_opened.emit)


## Returns the column for the page. The hint tells where its decisions are made and stays in view.
func show_app(page_id: String, note: String, hint: String, session: GameSession) -> BoxContainer:
	_reset(session)
	_build_background()
	_build_header(page_id, note)
	var page: BoxContainer = UiFactory.box(true, 10)
	_place_page(page)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(scroll)
	var column: BoxContainer = UiFactory.box(true, 10)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	if not hint.is_empty():
		_build_hint(page, hint)
	return column


## Shows the contacts, or the conversation with one of them.
func show_chat(contact_id: String, session: GameSession) -> void:
	_reset(session)
	_build_background()
	var contact: Dictionary = session.story.chat.get_contact(contact_id)
	if contact.is_empty():
		_build_header(CompanyOs.TAB_CHAT, "")
	else:
		var pattern: TextureRect = _create_picture(
			CHAT_PATTERN_ID, Vector2(0.0, HEADER_HEIGHT), Vector2(SCREEN_SIZE.x, SCREEN_SIZE.y - HEADER_HEIGHT - SCREEN_RADIUS)
		)
		pattern.stretch_mode = TextureRect.STRETCH_TILE
		_content.add_child(pattern)
		_build_bar(
			Color(str(contact["color"])), ChatArt.photo(contact, CONTACT_PHOTO_SIZE), str(contact["name"]), str(contact["role"])
		)
	var view: ChatView = ChatView.new(session, contact_id)
	view.contact_opened.connect(contact_opened.emit)
	_place_page(view)


## Width a page has without the scroll bar lying on it.
static func get_page_width() -> float:
	return SCREEN_SIZE.x - PAGE_MARGIN * 2.0 - SCROLLBAR_SPACE


func rise() -> void:
	_screen.position.y = RISE_DISTANCE
	var tween: Tween = create_tween()
	tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(_screen, "position:y", 0.0, RISE_SECONDS)


func _reset(session: GameSession) -> void:
	clear()
	_session = session
	_update_status()


## Messages and rewards arrive while the phone is out, so this never waits for the next page.
func _update_status() -> void:
	_clock.text = "%02d:%02d" % [GameState.world_clock.hour, GameState.world_clock.minute]
	_cash.text = UiFactory.money(_session.founder.personal_cash)
	_mission.show_mission(_session.story)


func _build_status() -> void:
	var island: PanelContainer = PanelContainer.new()
	island.theme_type_variation = &"PhoneIsland"
	island.mouse_filter = Control.MOUSE_FILTER_IGNORE
	island.size = ISLAND_SIZE
	island.position = Vector2((SCREEN_SIZE.x - ISLAND_SIZE.x) * 0.5, (STATUS_HEIGHT - ISLAND_SIZE.y) * 0.5)
	_screen.add_child(island)
	var row: BoxContainer = UiFactory.box(false, 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(row)
	row.position = Vector2(STATUS_MARGIN, 0.0)
	row.size = Vector2(SCREEN_SIZE.x - STATUS_MARGIN * 2.0, STATUS_HEIGHT)
	_clock = UiFactory.label("", &"StrongLabel")
	row.add_child(_clock)
	row.add_child(UiFactory.spacer())
	_cash = UiFactory.label("", &"StrongLabel")
	_cash.add_theme_color_override("font_color", HudProjectRow.GAIN_COLOR)
	row.add_child(_cash)


func _build_home_bar() -> void:
	var button: Button = UiFactory.button("", home_requested.emit)
	button.flat = true
	button.tooltip_text = "Home screen"
	button.size = Vector2(HOME_BAR_SIZE.x + 40.0, FOOTER_HEIGHT)
	button.position = Vector2((SCREEN_SIZE.x - button.size.x) * 0.5, SCREEN_SIZE.y - FOOTER_HEIGHT)
	_screen.add_child(button)
	var bar: PanelContainer = PanelContainer.new()
	bar.theme_type_variation = &"PhoneBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.size = HOME_BAR_SIZE
	bar.position = (button.size - HOME_BAR_SIZE) * 0.5
	button.add_child(bar)


func _build_background() -> void:
	var background: PanelContainer = PanelContainer.new()
	background.theme_type_variation = &"PhoneScreen"
	_content.add_child(background)
	background.size = SCREEN_SIZE


func _place_page(page: BoxContainer) -> void:
	page.position = Vector2(PAGE_MARGIN, HEADER_HEIGHT + 12.0)
	_content.add_child(page)
	page.size = Vector2(SCREEN_SIZE.x - PAGE_MARGIN * 2.0, SCREEN_SIZE.y - page.position.y - FOOTER_HEIGHT)


func _build_header(page_id: String, note: String) -> void:
	var color: Color = CompanyOs.get_color(page_id)
	var tile: TextureRect = GameArt.rect(GameArt.UI, OsAppButton.TILE_ID, HEADER_TILE_SIZE)
	tile.self_modulate = color
	var icon: TextureRect = UiIcons.rect(str(CompanyOs.TAB_ICONS[page_id]), HEADER_ICON_SIZE, Color.WHITE)
	icon.position = Vector2.ONE * (HEADER_TILE_SIZE - HEADER_ICON_SIZE) * 0.5
	tile.add_child(icon)
	var row: BoxContainer = _build_bar(color, tile, CompanyOs.get_caption(page_id))
	if not note.is_empty():
		row.add_child(UiFactory.label(note))
		row.move_child(row.get_child(-1), -2)


## The colored bar on top of an app, with a picture, a title and the button that leaves it.
func _build_bar(color: Color, picture: Control, title_text: String, subtitle: String = "") -> BoxContainer:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color.lerp(SCREEN_COLOR, HEADER_DARKNESS)
	style.corner_radius_top_left = SCREEN_RADIUS
	style.corner_radius_top_right = SCREEN_RADIUS
	style.corner_detail = 16
	var header: Panel = Panel.new()
	header.add_theme_stylebox_override("panel", style)
	header.size = Vector2(SCREEN_SIZE.x, HEADER_HEIGHT)
	_content.add_child(header)
	var row: BoxContainer = UiFactory.box(false, 14)
	header.add_child(row)
	row.position = Vector2(PAGE_MARGIN + 6.0, STATUS_HEIGHT)
	row.size = Vector2(SCREEN_SIZE.x - row.position.x - PAGE_MARGIN, HEADER_HEIGHT - STATUS_HEIGHT - 8.0)
	row.add_child(picture)
	var titles: BoxContainer = UiFactory.box(true, -2)
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(titles)
	var title: Label = UiFactory.label(title_text, &"PhoneTitle" if subtitle.is_empty() else &"StrongLabel")
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(title)
	if not subtitle.is_empty():
		var details: Label = UiFactory.label(subtitle, UiFactory.MUTED)
		details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		titles.add_child(details)
	var close: Button = UiFactory.button("", back_requested.emit)
	close.flat = true
	close.tooltip_text = "Back"
	close.custom_minimum_size = Vector2(CLOSE_SIZE, CLOSE_SIZE)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(close)
	var cross: TextureRect = UiIcons.rect("cross", HEADER_ICON_SIZE, CLOSE_COLOR)
	cross.position = Vector2.ONE * (CLOSE_SIZE - HEADER_ICON_SIZE) * 0.5
	close.add_child(cross)
	return row


func _build_hint(page: BoxContainer, hint: String) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"PhoneHint"
	page.add_child(panel)
	var row: BoxContainer = UiFactory.box(false, 12)
	panel.add_child(row)
	row.add_child(UiIcons.rect("desktop", 30.0, HINT_COLOR))
	row.add_child(UiFactory.label(hint, UiFactory.MUTED, true))


func _create_picture(picture_id: String, picture_position: Vector2, picture_size: Vector2) -> TextureRect:
	var result: TextureRect = GameArt.rect(GameArt.UI, picture_id, 0.0)
	result.stretch_mode = TextureRect.STRETCH_SCALE
	result.position = picture_position
	result.size = picture_size
	return result
