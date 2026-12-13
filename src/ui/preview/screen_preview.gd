class_name ScreenPreview
extends RefCounted
## Builds the sample panels of the HUD preview: Company OS, new project, awards night and a conversation.

## Emitted when a page or the navigation style changes and the open panel must be rebuilt.
signal changed
signal close_requested

const COMPANY_OS: String = "company_os"
const NEW_PROJECT: String = "new_project"
const AWARDS: String = "awards"
const DIALOGUE: String = "dialogue"
const SCREEN_IDS: Array[String] = [COMPANY_OS, NEW_PROJECT, AWARDS, DIALOGUE]
const COMPANY_OS_SIZE: Vector2 = Vector2(1140.0, 650.0)
const NEW_PROJECT_SIZE: Vector2 = Vector2(1180.0, 0.0)
const AWARDS_SIZE: Vector2 = Vector2(980.0, 0.0)
const SIDEBAR_WIDTH: float = 214.0
const TAB_HEIGHT: float = 44.0
const PORTRAIT_SIZE: Vector2 = Vector2(184.0, 204.0)
const DIALOGUE_MARGIN: int = 24
const DIM: Color = Color(0.02, 0.03, 0.07, 0.6)
const STATE_PASS: String = "pass"

var use_side_navigation: bool = false
var current_tab: String = ""

var _data: Dictionary = {}
var _hud_data: Dictionary = {}


func _init(hud_data: Dictionary) -> void:
	_hud_data = hud_data
	_data = hud_data["screens"]
	current_tab = str(_data[COMPANY_OS]["default_tab"])


func get_screen_name(screen_id: String) -> String:
	return str(_data["names"][screen_id])


func get_tab_ids() -> Array[String]:
	var ids: Array[String] = []
	for tab: Dictionary in _data[COMPANY_OS]["tabs"]:
		ids.append(str(tab["id"]))
	return ids


func select_tab(tab_id: String) -> void:
	current_tab = tab_id
	changed.emit()


func toggle_navigation() -> void:
	use_side_navigation = not use_side_navigation
	changed.emit()


## Returns a full-screen layer holding the requested panel.
func build(screen_id: String) -> Control:
	var layer: Control = Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	if screen_id == DIALOGUE:
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var overlay: Control = _build_dialogue()
		layer.add_child(overlay)
		overlay.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, DIALOGUE_MARGIN)
		overlay.grow_vertical = Control.GROW_DIRECTION_BEGIN
		return layer
	var dim: ColorRect = ColorRect.new()
	dim.color = DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	match screen_id:
		COMPANY_OS:
			center.add_child(_build_company_os())
		NEW_PROJECT:
			center.add_child(_build_new_project())
		AWARDS:
			center.add_child(_build_awards())
	return layer


func _build_company_os() -> Control:
	var column: BoxContainer = WindowKit.window(
		get_screen_name(COMPANY_OS), "laptop", str(_hud_data["company_name"]),
		UiFactory.money(_hud_data["company_cash"]), COMPANY_OS_SIZE, close_requested.emit
	)
	var tabs: Array = _data[COMPANY_OS]["tabs"]
	var page: BoxContainer
	if use_side_navigation:
		var row: BoxContainer = UiFactory.box(false, 0)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(row)
		row.add_child(_build_sidebar(tabs))
		page = WindowKit.body(row)
	else:
		column.add_child(_build_tab_strip(tabs))
		page = WindowKit.body(column)
	for tab: Dictionary in tabs:
		if str(tab["id"]) == current_tab:
			_fill_page(page, tab)
	var footer: BoxContainer = WindowKit.footer(column)
	var style_name: String = "side navigation" if use_side_navigation else "top tabs"
	footer.add_child(HudKit.label("Navigation: %s  [T]" % style_name, 14, HudKit.MUTED))
	footer.add_child(UiFactory.spacer())
	var close: Button = WindowKit.action_button("Close  [Esc]", false)
	close.pressed.connect(close_requested.emit)
	footer.add_child(close)
	return column.get_parent() as Control


func _build_tab_strip(tabs: Array) -> PanelContainer:
	var strip: PanelContainer = HudKit.panel(HudKit.style_box(
		HudKit.PANEL, HudKit.BORDER, HudKit.NO_ROUND, Vector4i(0, 0, 0, 1), Vector2(8.0, 0.0)
	))
	var row: BoxContainer = UiFactory.box(false, 2)
	strip.add_child(row)
	var group: String = ""
	for tab: Dictionary in tabs:
		if not group.is_empty() and group != str(tab["group"]):
			row.add_child(HudKit.divider(20.0))
		group = str(tab["group"])
		var tab_id: String = tab["id"]
		var button: Button = HudKit.tab_button(str(tab["icon"]), str(tab["label"]), tab_id == current_tab, TAB_HEIGHT)
		button.pressed.connect(select_tab.bind(tab_id))
		row.add_child(button)
	return strip


func _build_sidebar(tabs: Array) -> PanelContainer:
	var sidebar: PanelContainer = HudKit.panel(HudKit.style_box(
		HudKit.DEEP, HudKit.BORDER, HudKit.NO_ROUND, Vector4i(0, 0, 1, 0), Vector2(10.0, 12.0)
	))
	sidebar.custom_minimum_size.x = SIDEBAR_WIDTH
	var column: BoxContainer = UiFactory.box(true, 3)
	sidebar.add_child(column)
	var group: String = ""
	for tab: Dictionary in tabs:
		if group != str(tab["group"]):
			group = str(tab["group"])
			column.add_child(HudKit.padded(WindowKit.section_title(group), Vector2(12.0, 5.0)))
		var tab_id: String = tab["id"]
		var button: Button = WindowKit.nav_button(str(tab["icon"]), str(tab["label"]), tab_id == current_tab)
		button.pressed.connect(select_tab.bind(tab_id))
		column.add_child(button)
	return sidebar


## A page is a row of figure tiles over columns of titled row lists.
func _fill_page(page: BoxContainer, tab: Dictionary) -> void:
	var figures: BoxContainer = UiFactory.box(false, 10)
	page.add_child(figures)
	for figure: Dictionary in tab["figures"]:
		figures.add_child(WindowKit.figure(
			str(figure["caption"]), str(figure["value"]), str(figure["note"]),
			HudKit.accent(str(figure.get("value_color", "text"))), HudKit.accent(str(figure.get("note_color", "muted")))
		))
	var columns: BoxContainer = UiFactory.box(false, 14)
	page.add_child(columns)
	for sections: Array in tab["columns"]:
		var column: BoxContainer = UiFactory.box(true, 8)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(column)
		for section: Dictionary in sections:
			column.add_child(WindowKit.section_title(str(section["title"])))
			for entry: Dictionary in section["rows"]:
				column.add_child(WindowKit.row_card(entry))


func _build_new_project() -> Control:
	var project: Dictionary = _data[NEW_PROJECT]
	var column: BoxContainer = WindowKit.window(
		get_screen_name(NEW_PROJECT), "rocketship", "Configure it, set the focus, start", "", NEW_PROJECT_SIZE,
		close_requested.emit
	)
	var page: BoxContainer = WindowKit.body(column)
	var kinds: BoxContainer = _option_row(project["kinds"])
	kinds.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(kinds)
	var cards: BoxContainer = UiFactory.box(false, 12)
	page.add_child(cards)

	var setup: BoxContainer = _titled_card(cards, "Configuration")
	setup.add_child(WindowKit.section_title("Name"))
	var name_edit: LineEdit = LineEdit.new()
	name_edit.text = str(project["name"])
	setup.add_child(name_edit)
	setup.add_child(WindowKit.section_title("Genre and theme"))
	setup.add_child(_option_flow(project["genres"]))
	setup.add_child(WindowKit.section_title("Scope"))
	setup.add_child(_option_flow(project["scopes"]))
	setup.add_child(WindowKit.section_title("Platforms"))
	setup.add_child(_option_flow(project["platforms"]))

	var focus: BoxContainer = _titled_card(cards, "Development focus")
	for slider: Dictionary in project["sliders"]:
		focus.add_child(WindowKit.slider_row(str(slider["label"]), float(slider["value"])))
	focus.add_child(WindowKit.tag(str(project["fit"]), HudKit.EMERALD, "checkmark"))

	var summary: BoxContainer = _titled_card(cards, "Summary")
	for line: Dictionary in project["summary"]:
		summary.add_child(WindowKit.key_value(
			str(line["label"]), str(line["value"]), HudKit.accent(str(line.get("color", "text")))
		))
	var warning: Label = HudKit.label(str(project["warning"]), 13, HudKit.AMBER)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_child(warning)
	var gap: Control = UiFactory.spacer()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	summary.add_child(gap)
	summary.add_child(WindowKit.action_button("Start development", true, "play"))
	var cancel: Button = WindowKit.action_button("Cancel", false)
	cancel.pressed.connect(close_requested.emit)
	summary.add_child(cancel)
	return column.get_parent() as Control


func _build_awards() -> Control:
	var awards: Dictionary = _data[AWARDS]
	var column: BoxContainer = WindowKit.window(
		str(awards["title"]), "trophy", str(awards["subtitle"]), "", AWARDS_SIZE, close_requested.emit
	)
	var page: BoxContainer = WindowKit.body(column)
	page.add_child(WindowKit.titled_rule("Game of the year nominees"))
	var nominees: BoxContainer = UiFactory.box(false, 10)
	page.add_child(nominees)
	for nominee: Dictionary in awards["nominees"]:
		var is_winner: bool = nominee.get("winner", false)
		var color: Color = HudKit.AMBER if is_winner else HudKit.TEXT
		var card: PanelContainer = WindowKit.card(Vector2(12.0, 12.0), HudKit.AMBER if is_winner else HudKit.BORDER, 2 if is_winner else 1)
		nominees.add_child(card)
		var lines: BoxContainer = UiFactory.box(true, 2)
		card.add_child(lines)
		lines.add_child(_centered(HudKit.label(str(nominee["studio"]), 13, HudKit.MUTED)))
		lines.add_child(_centered(HudKit.label(str(nominee["game"]), 17)))
		lines.add_child(_centered(HudKit.label("Winner" if is_winner else "Nominee", 13, color if is_winner else HudKit.MUTED)))
		lines.add_child(WindowKit.tag("%d / 100" % int(nominee["score"]), color, "trophy" if is_winner else ""))
	page.add_child(WindowKit.titled_rule("Press reviews"))
	var reviews: BoxContainer = UiFactory.box(false, 10)
	page.add_child(reviews)
	for review: Dictionary in awards["reviews"]:
		var card: PanelContainer = WindowKit.card(Vector2(14.0, 12.0))
		reviews.add_child(card)
		var lines: BoxContainer = UiFactory.box(true, 0)
		card.add_child(lines)
		lines.add_child(_centered(HudKit.label(str(review["outlet"]), 15)))
		lines.add_child(_centered(HudKit.label(str(review["score"]), 34, HudKit.accent(str(review["color"])))))
		var quote: Label = _centered(HudKit.label("\"%s\"" % review["quote"], 14, HudKit.MUTED))
		quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(quote)
	var footer: BoxContainer = WindowKit.footer(column)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_child(WindowKit.action_button("Collect the trophy for the office", true, "trophy"))
	var close: Button = WindowKit.action_button("Close", false)
	close.pressed.connect(close_requested.emit)
	footer.add_child(close)
	return column.get_parent() as Control


## Portraits on both ends, the trust meter over the line, and the choices in one row.
func _build_dialogue() -> Control:
	var dialogue: Dictionary = _data[DIALOGUE]
	var npc: Dictionary = DataLoader.find_entry("npcs", "npcs", "npc_id", str(dialogue["npc_id"]))
	var founder_look: Dictionary = DataLoader.find_entry("npcs", "npcs", "npc_id", str(dialogue["founder_look_npc_id"]))
	var row: BoxContainer = UiFactory.box(false, 16)
	row.add_child(_portrait_column(npc["appearance"], "talk", str(npc["name"]), str(npc["role"]), HudKit.CYAN))
	var middle: BoxContainer = UiFactory.box(true, 0)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(middle)

	var trust: PanelContainer = HudKit.panel(HudKit.style_box(
		HudKit.CARD, HudKit.BORDER, Vector4i(10, 10, 0, 0), Vector4i(1, 1, 1, 0), Vector2(14.0, 5.0)
	))
	trust.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var trust_row: BoxContainer = UiFactory.box(false, 10)
	trust.add_child(trust_row)
	trust_row.add_child(HudKit.label("Trust", 14, HudKit.MUTED))
	var bar: ProgressBar = WindowKit.colored_bar(float(dialogue["trust"]), HudKit.CYAN)
	bar.custom_minimum_size.x = 190.0
	trust_row.add_child(bar)
	trust_row.add_child(HudKit.label(str(int(dialogue["trust"])), 15, HudKit.CYAN))
	middle.add_child(trust)

	var speech_style: StyleBoxFlat = HudKit.floating_style(Vector2(22.0, 18.0))
	speech_style.corner_radius_top_left = 0
	var speech: PanelContainer = HudKit.panel(speech_style)
	var line: Label = HudKit.label(str(dialogue["text"]), 19)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.y = 62.0
	speech.add_child(line)
	middle.add_child(speech)

	var choices: BoxContainer = UiFactory.box(false, 10)
	middle.add_child(HudKit.padded(choices, Vector2(0.0, 10.0)))
	var index: int = 0
	for choice: Dictionary in dialogue["choices"]:
		index += 1
		choices.add_child(_choice_card(choice, index))
	row.add_child(_portrait_column(founder_look["appearance"], "idle", "You", "Founder", HudKit.BORDER))
	return row


func _choice_card(choice: Dictionary, number: int) -> PanelContainer:
	var state: String = choice.get("state", "")
	var is_locked: bool = state == WindowKit.STATE_LOCKED
	var border: Color = HudKit.CYAN if state == STATE_PASS else HudKit.BORDER
	var card: PanelContainer = HudKit.panel(HudKit.style_box(
		HudKit.DEEP if is_locked else HudKit.PANEL, border, WindowKit.CARD_RADII, HudKit.ALL_BORDERS, Vector2(12.0, 8.0)
	))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row: BoxContainer = UiFactory.box(false, 10)
	card.add_child(row)
	var check_color: Color = HudKit.CORAL if is_locked else HudKit.EMERALD
	var icon_name: String = "lock" if is_locked else ("checkmark" if state == STATE_PASS else "speech_bubble")
	row.add_child(UiIcons.rect(icon_name, 20.0, check_color if choice.has("check") else HudKit.MUTED))
	var lines: BoxContainer = UiFactory.box(true, -2)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(lines)
	var text: Label = HudKit.label(str(choice["text"]), 15, HudKit.MUTED if is_locked else HudKit.TEXT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(text)
	if choice.has("check"):
		lines.add_child(HudKit.label(str(choice["check"]), 13, check_color))
	var key: Label = HudKit.label("[%d]" % number, 13, HudKit.MUTED)
	key.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(key)
	return card


func _portrait_column(appearance: Dictionary, animation_name: String, title: String, caption: String, border: Color) -> BoxContainer:
	var column: BoxContainer = UiFactory.box(true, 0)
	column.alignment = BoxContainer.ALIGNMENT_END
	var frame: PanelContainer = HudKit.panel(HudKit.style_box(
		HudKit.PANEL, border, Vector4i(12, 12, 12, 12), Vector4i(2, 2, 2, 2), Vector2(2.0, 2.0)
	))
	var portrait: CharacterPortrait = CharacterPortrait.create(CharacterPortrait.Framing.BUST, PORTRAIT_SIZE)
	frame.add_child(portrait)
	portrait.show_character(appearance, animation_name)
	column.add_child(frame)
	column.add_child(HudKit.padded(_centered(HudKit.label(title, 17)), Vector2(0.0, 3.0)))
	column.add_child(_centered(HudKit.label(caption, 14, HudKit.CYAN if border == HudKit.CYAN else HudKit.MUTED)))
	return column


## Adds a titled card to the row and returns the column inside it.
func _titled_card(row: BoxContainer, title: String) -> BoxContainer:
	var card: PanelContainer = WindowKit.card(Vector2(14.0, 12.0))
	row.add_child(card)
	var column: BoxContainer = UiFactory.box(true, 8)
	card.add_child(column)
	column.add_child(HudKit.label(title, 17))
	return column


func _option_row(options: Array) -> BoxContainer:
	var row: BoxContainer = UiFactory.box(false, 8)
	for option: Dictionary in options:
		row.add_child(WindowKit.option_chip(str(option["label"]), str(option.get("state", ""))))
	return row


func _option_flow(options: Array) -> HFlowContainer:
	var flow: HFlowContainer = HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for option: Dictionary in options:
		flow.add_child(WindowKit.option_chip(str(option["label"]), str(option.get("state", ""))))
	return flow


func _centered(label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
