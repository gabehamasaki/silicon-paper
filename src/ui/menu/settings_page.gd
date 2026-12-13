class_name SettingsPage
extends VBoxContainer
## One row per preference of data/settings_config.json. Changes apply at once.

signal settings_changed

const LABEL_SIZE: Vector2 = Vector2(260.0, 34.0)
const PERCENT_WIDTH: float = 52.0


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	for definition: Dictionary in GameSettings.get_definitions():
		var setting_id: String = definition["setting_id"]
		var row: BoxContainer = UiFactory.box(false, 14)
		UiFactory.card(self).add_child(row)
		var label: Label = UiFactory.label(str(definition["label"]))
		label.custom_minimum_size = LABEL_SIZE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(label)
		if definition["kind"] == GameSettings.KIND_TOGGLE:
			_add_toggle(row, setting_id)
		else:
			_add_slider(row, setting_id)


func _add_toggle(row: BoxContainer, setting_id: String) -> void:
	row.add_child(UiFactory.spacer())
	var toggle: CheckButton = CheckButton.new()
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.set_pressed_no_signal(GameSettings.is_on(setting_id))
	toggle.toggled.connect(_on_changed.bind(setting_id))
	row.add_child(toggle)


func _add_slider(row: BoxContainer, setting_id: String) -> void:
	var slider: HSlider = HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	slider.max_value = 100.0
	slider.set_value_no_signal(GameSettings.get_percent(setting_id))
	row.add_child(slider)
	var percent: Label = UiFactory.label("", UiFactory.MUTED)
	percent.custom_minimum_size.x = PERCENT_WIDTH
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(percent)
	_show_percent(slider.value, percent)
	slider.value_changed.connect(_show_percent.bind(percent))
	slider.value_changed.connect(_on_changed.bind(setting_id))


func _show_percent(value: float, percent: Label) -> void:
	percent.text = "%d%%" % roundi(value)


func _on_changed(value: Variant, setting_id: String) -> void:
	GameSettings.set_value(setting_id, value)
	settings_changed.emit()
