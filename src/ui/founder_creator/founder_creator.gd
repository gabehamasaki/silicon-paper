class_name FounderCreator
extends Control
## New-game screen: name, background and look of the founder.

signal founder_confirmed(founder_name: String, background_id: String, appearance: Dictionary)
signal back_requested

const MAX_NAME_LENGTH: int = 24
const LOGO_SIZE: float = 84.0
const EMBLEM_SIZE: int = 30
## Darkens the skyline, so the text in front of it stays readable.
const BACKDROP_TINT: Color = Color(0.62, 0.66, 0.78)
const EDITABLE_SLOTS: Dictionary = {
	"skin_tone": "Skin",
	"hair_style": "Hair",
	"hair_color": "Hair Color",
	"glasses": "Glasses",
	"top": "Top",
	"bottom": "Bottom",
	"shoes": "Shoes",
}

var _appearance: Dictionary = {}
var _background_id: String = ""
var _name_edit: LineEdit
var _portrait: CharacterPortrait
var _background_buttons: Dictionary = {}
var _background_details: BoxContainer
var _part_labels: Dictionary = {}


func _ready() -> void:
	var config: Dictionary = DataLoader.get_section("simulation_config", "founder")
	_appearance = DataLoader.get_section("character_parts", "default_appearance").duplicate()
	_build(str(config["default_name"]))
	_select_background(str(config["default_background_id"]))
	_refresh_look()


func _build(default_name: String) -> void:
	var background: ColorRect = ColorRect.new()
	background.color = Color("#0B1120")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var skyline: TextureRect = GameArt.rect(GameArt.BRANDING, "backdrop_city", 0.0)
	skyline.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	skyline.modulate = BACKDROP_TINT
	skyline.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(skyline)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var page: BoxContainer = UiFactory.box(true, 20)
	center.add_child(page)
	var title: Label = UiFactory.label("SILICON PAPER", UiFactory.TITLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var heading: BoxContainer = UiFactory.box(false, 16)
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(heading)
	heading.add_child(title)
	GameArt.lead(heading, GameArt.BRANDING, "logo", LOGO_SIZE)
	var subtitle: Label = UiFactory.label("Every empire starts with one tired person and a laptop.", UiFactory.MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(subtitle)

	var columns: BoxContainer = UiFactory.box(false, 20)
	page.add_child(columns)
	_build_background_column(columns)
	_portrait = CharacterPortrait.create(CharacterPortrait.Framing.FULL_BODY, Vector2(300.0, 470.0))
	columns.add_child(_portrait)
	_build_look_column(columns, default_name)

	var start_button: Button = UiFactory.button("Start Your Journey", _on_start_pressed, true)
	start_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_button.custom_minimum_size = Vector2(320.0, 52.0)
	page.add_child(start_button)
	var back_button: Button = UiFactory.button("Back  [Esc]", back_requested.emit)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.custom_minimum_size = Vector2(320.0, 40.0)
	page.add_child(back_button)


func _build_background_column(parent: Node) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(430.0, 0.0)
	parent.add_child(panel)
	var column: BoxContainer = UiFactory.box(true, 10)
	panel.add_child(column)
	column.add_child(UiFactory.label("Background", UiFactory.HEADING))
	for entry: Dictionary in DataLoader.get_entries("backgrounds", "backgrounds"):
		var background_id: String = entry["background_id"]
		var button: Button = UiFactory.button(str(entry["display_name"]), _select_background.bind(background_id))
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(0.0, 42.0)
		GameArt.decorate(button, GameArt.BACKGROUNDS, background_id, EMBLEM_SIZE)
		column.add_child(button)
		_background_buttons[background_id] = button
	_background_details = UiFactory.box(true, 6)
	column.add_child(_background_details)


func _build_look_column(parent: Node, default_name: String) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(430.0, 0.0)
	parent.add_child(panel)
	var column: BoxContainer = UiFactory.box(true, 10)
	panel.add_child(column)
	column.add_child(UiFactory.label("Founder", UiFactory.HEADING))
	_name_edit = LineEdit.new()
	_name_edit.text = default_name
	_name_edit.max_length = MAX_NAME_LENGTH
	_name_edit.placeholder_text = "Your name"
	column.add_child(_name_edit)
	for slot_id: String in EDITABLE_SLOTS:
		var row: BoxContainer = UiFactory.box(false, 8)
		column.add_child(row)
		var slot_label: Label = UiFactory.label(str(EDITABLE_SLOTS[slot_id]), UiFactory.MUTED)
		slot_label.custom_minimum_size = Vector2(100.0, 0.0)
		row.add_child(slot_label)
		row.add_child(UiFactory.button("<", _cycle_part.bind(slot_id, -1)))
		var part_label: Label = UiFactory.label("")
		part_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		part_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(part_label)
		_part_labels[slot_id] = part_label
		row.add_child(UiFactory.button(">", _cycle_part.bind(slot_id, 1)))


func _select_background(background_id: String) -> void:
	_background_id = background_id
	for other_id: String in _background_buttons:
		(_background_buttons[other_id] as Button).set_pressed_no_signal(other_id == background_id)
	var entry: Dictionary = DataLoader.find_entry("backgrounds", "backgrounds", "background_id", background_id)
	UiFactory.clear(_background_details)
	_background_details.add_child(UiFactory.label("Savings: %s" % UiFactory.money(float(entry["starting_cash"]))))
	_background_details.add_child(
		UiFactory.label(UiFactory.describe_effects(entry["passive_effects"]), UiFactory.MUTED, true)
	)
	var skills: Dictionary = entry["starting_skills"]
	for skill_id: String in skills:
		var row: BoxContainer = UiFactory.box(false, 8)
		var skill_label: Label = UiFactory.label(UiFactory.skill_label(skill_id))
		skill_label.custom_minimum_size = Vector2(130.0, 0.0)
		row.add_child(skill_label)
		var bar: ProgressBar = UiFactory.progress_bar(&"FocusBar", 8.0)
		bar.max_value = 50.0
		bar.value = float(skills[skill_id])
		row.add_child(bar)
		var value_label: Label = UiFactory.label(str(int(skills[skill_id])))
		value_label.custom_minimum_size = Vector2(28.0, 0.0)
		row.add_child(value_label)
		_background_details.add_child(row)


func _cycle_part(slot_id: String, step: int) -> void:
	var parts: Array = DataLoader.get_section("character_parts", "slots")[slot_id]
	var index: int = 0
	for candidate: int in range(parts.size()):
		if parts[candidate]["part_id"] == _appearance[slot_id]:
			index = candidate
	_appearance[slot_id] = parts[posmod(index + step, parts.size())]["part_id"]
	_refresh_look()


func _refresh_look() -> void:
	_portrait.show_character(_appearance, "idle")
	for slot_id: String in _part_labels:
		# Part ids look like "hair_short"; the first word repeats the slot name.
		var part_id: String = _appearance[slot_id]
		(_part_labels[slot_id] as Label).text = part_id.get_slice("_", 1).capitalize() if part_id.count("_") == 1 \
				else part_id.substr(part_id.find("_") + 1).capitalize()


func _on_start_pressed() -> void:
	var founder_name: String = _name_edit.text.strip_edges()
	if founder_name.is_empty():
		_name_edit.grab_focus()
		return
	founder_confirmed.emit(founder_name, _background_id, _appearance.duplicate())
