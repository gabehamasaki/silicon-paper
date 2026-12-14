class_name UiFactory
extends RefCounted
## Small builders for the widgets shared by every panel. Colors and fonts come from the theme.

const TITLE: StringName = &"TitleLabel"
const HEADING: StringName = &"HeadingLabel"
const MUTED: StringName = &"MutedLabel"
const CARD: StringName = &"CardPanel"
const PRIMARY_BUTTON: StringName = &"PrimaryButton"


static func label(text: String, variation: StringName = &"", wraps: bool = false) -> Label:
	var result: Label = Label.new()
	result.text = text
	result.theme_type_variation = variation
	if wraps:
		result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return result


static func button(text: String, on_pressed: Callable, is_primary: bool = false) -> Button:
	var result: Button = Button.new()
	result.text = text
	result.focus_mode = Control.FOCUS_NONE
	if is_primary:
		result.theme_type_variation = PRIMARY_BUTTON
	result.pressed.connect(on_pressed)
	return result


static func box(is_vertical: bool, separation: int) -> BoxContainer:
	var result: BoxContainer = BoxContainer.new()
	result.vertical = is_vertical
	result.add_theme_constant_override("separation", separation)
	return result


## Adds a themed card to the parent and returns the column inside it.
static func card(parent: Node, separation: int = 6) -> BoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = CARD
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var column: BoxContainer = box(true, separation)
	panel.add_child(column)
	return column


static func progress_bar(variation: StringName, height: float = 12.0) -> ProgressBar:
	var result: ProgressBar = ProgressBar.new()
	result.theme_type_variation = variation
	result.show_percentage = false
	result.custom_minimum_size = Vector2(0.0, height)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return result


static func spacer() -> Control:
	var result: Control = Control.new()
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


## Formats money with thousands separators, e.g. "-$12,345".
static func money(amount: float) -> String:
	var digits: String = str(absi(roundi(amount)))
	var grouped: String = ""
	while digits.length() > 3:
		grouped = "," + digits.right(3) + grouped
		digits = digits.left(-3)
	return "%s$%s%s" % ["-" if roundi(amount) < 0 else "", digits, grouped]


## Money that came or went, e.g. "+$340".
static func signed_money(amount: float) -> String:
	return ("+" if roundi(amount) > 0 else "") + money(amount)


static func describe_profit(amount: float) -> String:
	if roundi(amount) == 0:
		return "break even"
	return "%s %s" % ["profit" if amount > 0.0 else "loss", money(absf(amount))]


## Money where there is little room, e.g. "$1.2M". Small amounts stay exact.
static func short_money(amount: float) -> String:
	for step: Array in [[1000000000.0, "B"], [1000000.0, "M"], [1000.0, "K"]]:
		var unit: float = step[0]
		if absf(amount) >= unit * (10.0 if unit == 1000.0 else 1.0):
			return "%s$%.1f%s" % ["-" if amount < 0.0 else "", absf(amount) / unit, step[1]]
	return money(amount)


static func skill_label(skill_id: String) -> String:
	return str(DataLoader.get_section("simulation_config", "founder")["skill_labels"][skill_id])


## Describes effects such as {"compile_speed": 1.2} as "Compile Speed +20%".
static func describe_effects(effects: Dictionary) -> String:
	var parts: PackedStringArray = []
	for effect_id: String in effects:
		var value: Variant = effects[effect_id]
		var effect_name: String = effect_id.trim_prefix("tech_").trim_suffix("_multiplier").trim_suffix("_mult").trim_suffix("_pct").capitalize().replace("Ai ", "AI ")
		if value is bool:
			parts.append(effect_name)
		elif effect_id.ends_with("_mult") or effect_id.ends_with("_multiplier") or effect_id.ends_with("_speed"):
			parts.append("%s %+d%%" % [effect_name, roundi((float(value) - 1.0) * 100.0)])
		elif effect_id.ends_with("_bonus") and absf(float(value)) < 1.0:
			parts.append("%s %+d%%" % [effect_name, roundi(float(value) * 100.0)])
		elif effect_id.ends_with("_pct"):
			parts.append("%s %d%%" % [effect_name, roundi(float(value))])
		else:
			parts.append("%s %d" % [effect_name, roundi(float(value))])
	return ", ".join(parts)
