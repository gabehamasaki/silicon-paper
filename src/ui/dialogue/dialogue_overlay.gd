class_name DialogueOverlay
extends Control
## RPG conversation box with portrait, trust bar and skill-checked choices.

const CHARACTERS_PER_SECOND: float = 70.0
const TALK_ANIMATION: String = "talk"
const LISTEN_ANIMATION: String = "listen"

var _portrait: CharacterPortrait
var _name_label: Label
var _role_label: Label
var _trust_bar: ProgressBar
var _trust_label: Label
var _text_label: Label
var _choices: BoxContainer
var _npc: Dictionary = {}
var _visible_characters: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	EventBus.dialogue_started.connect(_on_dialogue_started)
	EventBus.dialogue_ended.connect(_on_dialogue_ended)
	EventBus.npc_trust_changed.connect(_on_trust_changed)
	hide()


func _process(delta: float) -> void:
	if not visible or _text_label.visible_characters < 0:
		return
	_visible_characters += delta * CHARACTERS_PER_SECOND
	_text_label.visible_characters = int(_visible_characters)
	if _text_label.visible_characters >= _text_label.text.length():
		_text_label.visible_characters = -1
		_portrait.show_character(_npc["appearance"], LISTEN_ANIMATION)


func _build() -> void:
	var panel: PanelContainer = PanelContainer.new()
	add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -560.0
	panel.offset_right = 560.0
	panel.offset_bottom = -24.0
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var row: BoxContainer = UiFactory.box(false, 20)
	panel.add_child(row)
	_portrait = CharacterPortrait.create(CharacterPortrait.Framing.BUST, Vector2(190.0, 210.0))
	row.add_child(_portrait)
	var column: BoxContainer = UiFactory.box(true, 8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var header: BoxContainer = UiFactory.box(false, 12)
	column.add_child(header)
	_name_label = UiFactory.label("", UiFactory.HEADING)
	header.add_child(_name_label)
	_role_label = UiFactory.label("", UiFactory.MUTED)
	header.add_child(_role_label)
	header.add_child(UiFactory.spacer())
	_trust_label = UiFactory.label("", UiFactory.MUTED)
	header.add_child(_trust_label)
	_trust_bar = UiFactory.progress_bar(&"EnergyBar", 8.0)
	_trust_bar.custom_minimum_size.x = 140.0
	_trust_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	header.add_child(_trust_bar)
	_text_label = UiFactory.label("", &"", true)
	_text_label.custom_minimum_size = Vector2(0.0, 56.0)
	column.add_child(_text_label)
	_choices = UiFactory.box(true, 6)
	column.add_child(_choices)


func _refresh() -> void:
	var dialogue: DialogueEngine = GameSession.current.dialogue
	if dialogue == null:
		return
	_text_label.text = dialogue.get_text()
	_visible_characters = 0.0
	_text_label.visible_characters = 0
	_portrait.show_character(_npc["appearance"], TALK_ANIMATION)
	UiFactory.clear(_choices)
	for choice: Dictionary in dialogue.get_choices():
		var text: String = choice["text"]
		var required_value: int = choice["required_value"]
		if required_value > 0:
			var skill_id: String = choice["skill"]
			var check_name: String = "Trust" if skill_id.is_empty() else UiFactory.skill_label(skill_id)
			text = "[%s %d]  %s" % [check_name, required_value, text]
		var button: Button = UiFactory.button(text, _on_choice_pressed.bind(int(choice["index"])))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.disabled = not bool(choice["is_available"])
		_choices.add_child(button)


func _refresh_trust(trust: int) -> void:
	_trust_label.text = "Trust %d" % trust
	_trust_bar.value = trust


func _on_choice_pressed(index: int) -> void:
	GameSession.current.choose_dialogue_option(index)
	_refresh()


func _on_dialogue_started(_dialogue_id: String, npc_id: String) -> void:
	_npc = GameSession.current.people.get_character(npc_id)
	_name_label.text = _npc["name"]
	_role_label.text = _npc["role"]
	_refresh_trust(GameSession.current.get_trust(npc_id))
	_refresh()
	show()


func _on_dialogue_ended(_dialogue_id: String) -> void:
	hide()


func _on_trust_changed(npc_id: String, new_trust: int) -> void:
	if _npc.get("npc_id", "") == npc_id:
		_refresh_trust(new_trust)
