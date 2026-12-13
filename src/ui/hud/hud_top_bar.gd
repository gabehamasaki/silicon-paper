class_name HudTopBar
extends PanelContainer
## The thin strip along the upper edge: the founder, the place, the money and the clock.

const HEIGHT: float = 50.0
const PORTRAIT_SIZE: Vector2 = Vector2(38.0, 38.0)
const ICON_SIZE: float = 20.0
const BAR_SIZE: Vector2 = Vector2(104.0, 9.0)
const GROUP_GAP: int = 18
## Keeps the strip from twitching while the digits change.
const CLOCK_WIDTH: float = 50.0
const CASH_FLASH_SECONDS: float = 0.7
const GAIN_COLOR: Color = Color(1.7, 1.7, 1.7)
const LOSS_COLOR: Color = Color(1.6, 0.55, 0.6)
const PLACE_COLOR: Color = Color("#CBD5E1")
const BURNOUT_COLOR: Color = Color("#FDA4AF")
## Name, icon, color and bar style of every vital, in reading order.
const VITALS: Array[Dictionary] = [
	{"name": "Energy", "icon": "lightning_bolt", "color": Color("#10B981"), "bar": &"HudEnergyBar"},
	{"name": "Focus", "icon": "bullseye", "color": Color("#38BDF8"), "bar": &"HudFocusBar"},
	{"name": "Stress", "icon": "fire", "color": Color("#F43F5E"), "bar": &"HudStressBar"},
]

var _portrait: CharacterPortrait
var _portrait_frame: PanelContainer
var _shown_appearance: Dictionary = {}
var _bars: Array[ProgressBar] = []
var _status_label: Label
var _location_label: Label
var _cash_label: Label
var _date_label: Label
var _clock_label: Label
var _speed_buttons: Dictionary = {}
var _cash_flash: Tween


func _init() -> void:
	theme_type_variation = &"HudStrip"
	custom_minimum_size = Vector2(0.0, HEIGHT)
	var row: BoxContainer = UiFactory.box(false, GROUP_GAP)
	add_child(row)
	# Both sides take the same share, which keeps the place in the middle of the screen.
	var left: BoxContainer = _add_group(row, GROUP_GAP)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_founder(left)
	var middle: BoxContainer = _add_group(row, 8)
	middle.add_child(UiIcons.rect("building", ICON_SIZE, PLACE_COLOR))
	_location_label = UiFactory.label("", &"StrongLabel")
	middle.add_child(_location_label)
	var right: BoxContainer = _add_group(row, GROUP_GAP)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_END
	_build_clock(right)


func show_founder(founder: FounderData) -> void:
	if _shown_appearance != founder.appearance:
		_shown_appearance = founder.appearance.duplicate()
		_portrait.show_character(founder.appearance, "idle")
	_portrait_frame.tooltip_text = founder.founder_name
	var values: Array[float] = [founder.energy, founder.focus, founder.stress]
	for index: int in _bars.size():
		_bars[index].value = values[index]
		(_bars[index].get_parent() as Control).tooltip_text = "%s %d%%" % [VITALS[index]["name"], roundi(values[index])]
	_cash_label.text = UiFactory.money(founder.personal_cash)
	_status_label.text = "Reputation %d" % roundi(founder.reputation)
	_status_label.remove_theme_color_override("font_color")
	if founder.is_burned_out():
		_status_label.text = "BURNOUT %dh" % ceili(founder.burnout_minutes_left / FounderEngine.MINUTES_PER_HOUR)
		_status_label.add_theme_color_override("font_color", BURNOUT_COLOR)


func show_time(clock: WorldClockState) -> void:
	_date_label.text = "Day %d, Month %d, %d" % [clock.day, clock.month, clock.year]
	_clock_label.text = "%02d:%02d" % [clock.hour, clock.minute]


func show_location(location_name: String) -> void:
	_location_label.text = location_name


func show_speed(multiplier: float) -> void:
	for candidate: float in _speed_buttons:
		(_speed_buttons[candidate] as Button).set_pressed_no_signal(candidate == multiplier)


func flash_cash(is_gain: bool) -> void:
	if _cash_flash != null:
		_cash_flash.kill()
	_cash_label.modulate = GAIN_COLOR if is_gain else LOSS_COLOR
	_cash_flash = create_tween()
	_cash_flash.tween_property(_cash_label, "modulate", Color.WHITE, CASH_FLASH_SECONDS)


func _build_founder(group: BoxContainer) -> void:
	_portrait_frame = PanelContainer.new()
	_portrait_frame.theme_type_variation = &"HudPortrait"
	_portrait_frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait = CharacterPortrait.create(CharacterPortrait.Framing.BUST, PORTRAIT_SIZE)
	_portrait_frame.add_child(_portrait)
	group.add_child(_portrait_frame)
	for vital: Dictionary in VITALS:
		var pair: BoxContainer = _add_group(group, 8)
		pair.mouse_filter = Control.MOUSE_FILTER_STOP
		pair.add_child(UiIcons.rect(str(vital["icon"]), ICON_SIZE, vital["color"]))
		var bar: ProgressBar = UiFactory.progress_bar(vital["bar"], BAR_SIZE.y)
		bar.custom_minimum_size = BAR_SIZE
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(bar)
		_bars.append(bar)
	_status_label = UiFactory.label("", UiFactory.MUTED)
	group.add_child(_status_label)


func _build_clock(group: BoxContainer) -> void:
	_cash_label = UiFactory.label("", &"CashLabel")
	group.add_child(_cash_label)
	_date_label = UiFactory.label("", UiFactory.MUTED)
	group.add_child(_date_label)
	_clock_label = UiFactory.label("", &"StrongLabel")
	_clock_label.custom_minimum_size = Vector2(CLOCK_WIDTH, 0.0)
	group.add_child(_clock_label)
	var speeds: BoxContainer = _add_group(group, 2)
	for multiplier: float in SimulationClock.get_speed_multipliers():
		var button: Button = UiFactory.button("", _on_speed_pressed.bind(multiplier))
		button.theme_type_variation = &"HudSpeedButton"
		button.toggle_mode = true
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if multiplier == 0.0:
			button.icon = UiIcons.texture("pause")
			button.add_theme_constant_override("icon_max_width", int(ICON_SIZE))
			button.tooltip_text = "Pause"
		else:
			button.text = "%dx" % int(multiplier)
		speeds.add_child(button)
		_speed_buttons[multiplier] = button


func _add_group(parent: Node, separation: int) -> BoxContainer:
	var result: BoxContainer = UiFactory.box(false, separation)
	parent.add_child(result)
	return result


func _on_speed_pressed(multiplier: float) -> void:
	SimulationClock.set_speed(multiplier)
	show_speed(SimulationClock.speed_multiplier)
