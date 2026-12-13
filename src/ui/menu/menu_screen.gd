class_name MenuScreen
extends ModalPanel
## Base of the main menu and the pause menu: a list of entries on the left, and next to it the page
## one of them opened. Works with the mouse and with the keyboard.

signal save_requested(slot_id: String)
signal load_requested(slot_id: String)
signal settings_changed
signal quit_requested

const PAGE_NONE: String = ""
const PAGE_SAVE: String = "save"
const PAGE_LOAD: String = "load"
const PAGE_SETTINGS: String = "settings"
const NAVIGATION_WIDTH: float = 400.0
const PAGE_SIZE: Vector2 = Vector2(880.0, 700.0)
const PAGE_GAP: int = 50
const SIDE_MARGIN: Vector2 = Vector2(90.0, 40.0)
const ENTRY_HEIGHT: float = 52.0
const ENTRY_FONT_SIZE: int = 21
const ENTRY_ICON_WIDTH: int = 24
const ENTRY_MARGIN: Vector2 = Vector2(18.0, 8.0)
const ENTRY_RADII: Vector4i = Vector4i(4, 10, 10, 4)
const ENTRY_ACCENT: Vector4i = Vector4i(4, 0, 0, 0)
const MESSAGE_HEIGHT: float = 44.0
const HINT: String = "Arrows choose.  Enter confirms.  Esc goes back."

var _navigation: BoxContainer
var _page_panel: PanelContainer
var _page_id: String = PAGE_NONE
var _message: String = ""
var _is_error: bool = false
## Maps an entry id to its button.
var _entry_buttons: Dictionary = {}


## Does not call the base on purpose: these menus cover the screen instead of opening a window.
func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	var row: BoxContainer = UiFactory.box(false, PAGE_GAP)
	var margin: MarginContainer = HudKit.padded(row, SIDE_MARGIN)
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(margin)
	_navigation = UiFactory.box(true, 6)
	_navigation.custom_minimum_size.x = NAVIGATION_WIDTH
	_navigation.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_navigation)
	_page_panel = HudKit.panel(HudKit.floating_style(Vector2(24.0, 20.0)))
	_page_panel.custom_minimum_size = PAGE_SIZE
	_page_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_page_panel)
	_body = UiFactory.box(true, 12)
	_page_panel.add_child(_body)
	hide()


func open() -> void:
	_page_id = PAGE_NONE
	_message = ""
	super()
	_focus_entry("")


func close() -> void:
	if visible:
		GameSettings.save()
	super()


## Escape leaves the page first and the menu afterwards.
func cancel() -> void:
	if _page_id == PAGE_NONE:
		_leave()
	else:
		open_page(PAGE_NONE)


func open_page(page_id: String) -> void:
	var left_page: String = _page_id
	if left_page == PAGE_SETTINGS:
		GameSettings.save()
	_page_id = page_id
	_message = ""
	_rebuild()
	_focus_entry(page_id if page_id != PAGE_NONE else left_page)


func get_page_id() -> String:
	return _page_id


func show_message(message: String, is_error: bool = false) -> void:
	_message = message
	_is_error = is_error
	if visible:
		_rebuild.call_deferred()


## Override to draw whatever is behind the menu.
func _build_background() -> void:
	pass


## Override to add the title above the entries.
func _add_header(_column: BoxContainer) -> void:
	pass


## Override to list the entries. Keys: entry_id, label, icon, action, and optionally note.
func _get_entries() -> Array[Dictionary]:
	return []


## Override together with _build_page for pages that only one of the menus has.
func _get_page_title() -> String:
	return {PAGE_SAVE: "Save Game", PAGE_LOAD: "Load Game", PAGE_SETTINGS: "Settings"}.get(_page_id, "")


func _build_page(_column: BoxContainer) -> void:
	pass


## Override when escape on the list of entries does something.
func _leave() -> void:
	pass


func _rebuild() -> void:
	var focused_id: String = _get_focused_entry()
	UiFactory.clear(_navigation)
	_entry_buttons.clear()
	_add_header(_navigation)
	for entry: Dictionary in _get_entries():
		_add_entry(entry)
	var message: Label = HudKit.label(_message, 16, HudKit.CORAL if _is_error else HudKit.EMERALD)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size = Vector2(NAVIGATION_WIDTH, MESSAGE_HEIGHT)
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_navigation.add_child(message)
	_navigation.add_child(HudKit.label(HINT, 14, HudKit.MUTED))
	UiFactory.clear(_body)
	_page_panel.visible = _page_id != PAGE_NONE
	if _page_panel.visible:
		_fill_page()
	_focus_entry(focused_id)


func _fill_page() -> void:
	var header: BoxContainer = UiFactory.box(false, 12)
	_body.add_child(header)
	header.add_child(UiFactory.label(_get_page_title(), UiFactory.TITLE))
	header.add_child(UiFactory.spacer())
	header.add_child(UiFactory.button("Back  [Esc]", cancel))
	match _page_id:
		PAGE_SAVE, PAGE_LOAD:
			var slots: SaveSlotsPage = SaveSlotsPage.new()
			slots.save_requested.connect(save_requested.emit)
			slots.load_requested.connect(load_requested.emit)
			slots.slot_deleted.connect(show_message)
			_add_scroll_column(_body).add_child(slots)
			slots.build(_page_id == PAGE_SAVE)
		PAGE_SETTINGS:
			var settings: SettingsPage = SettingsPage.new()
			settings.settings_changed.connect(settings_changed.emit)
			_add_scroll_column(_body).add_child(settings)
		_:
			_build_page(_body)


func _add_entry(entry: Dictionary) -> void:
	var entry_id: String = entry["entry_id"]
	var button: Button = UiFactory.button(str(entry["label"]), entry["action"])
	button.focus_mode = Control.FOCUS_ALL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon = UiIcons.texture(str(entry["icon"]))
	button.custom_minimum_size.y = ENTRY_HEIGHT
	button.add_theme_constant_override("icon_max_width", ENTRY_ICON_WIDTH)
	button.add_theme_constant_override("h_separation", 16)
	button.add_theme_font_size_override("font_size", ENTRY_FONT_SIZE)
	_apply_entry_look(button, entry_id == _page_id)
	# One highlight for both hands: pointing at an entry also moves the keyboard there.
	button.mouse_entered.connect(button.grab_focus)
	_navigation.add_child(button)
	_entry_buttons[entry_id] = button
	var note: String = entry.get("note", "")
	if not note.is_empty():
		var label: Label = HudKit.label(note, 14, HudKit.MUTED)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_navigation.add_child(HudKit.padded(label, Vector2(ENTRY_MARGIN.x, 2.0)))


func _apply_entry_look(button: Button, is_open: bool) -> void:
	var lit: StyleBoxFlat = HudKit.style_box(Color(HudKit.CARD, 0.95), HudKit.CYAN, ENTRY_RADII, ENTRY_ACCENT, ENTRY_MARGIN)
	var idle: StyleBoxFlat = HudKit.style_box(HudKit.CLEAR, HudKit.CLEAR, ENTRY_RADII, ENTRY_ACCENT, ENTRY_MARGIN)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, lit)
	button.add_theme_stylebox_override("normal", lit if is_open else idle)
	# The focus style lies on top of the others, so it is nearly transparent.
	button.add_theme_stylebox_override(
		"focus", HudKit.style_box(Color(HudKit.CYAN, 0.12), HudKit.CYAN, ENTRY_RADII, ENTRY_ACCENT, ENTRY_MARGIN)
	)
	button.add_theme_color_override("font_color", HudKit.TEXT)
	button.add_theme_color_override("font_focus_color", Color.WHITE)
	button.add_theme_color_override("icon_normal_color", HudKit.CYAN if is_open else HudKit.MUTED)
	for state: String in ["focus", "hover", "pressed"]:
		button.add_theme_color_override("icon_%s_color" % state, HudKit.CYAN)


func _get_focused_entry() -> String:
	for entry_id: String in _entry_buttons:
		if (_entry_buttons[entry_id] as Button).has_focus():
			return entry_id
	return ""


## Falls back to the first entry, so the keyboard always has somewhere to start.
func _focus_entry(entry_id: String) -> void:
	if not is_visible_in_tree() or _entry_buttons.is_empty():
		return
	var button: Button = _entry_buttons.get(entry_id, _entry_buttons.values()[0])
	button.grab_focus()
