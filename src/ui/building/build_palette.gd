class_name BuildPalette
extends Control
## Bar at the bottom of the screen in build mode: furniture, walls, doors and areas by category.

signal item_selected(item_id: String)
signal area_selected(type_id: String)
signal move_selected
signal break_area_requested
signal fill_requested(item_id: String)
signal closed

const MARGIN: float = 18.0
const PICTURE_SIZE: int = 52
const CATEGORY_AREAS: String = "areas"
const CATEGORY_WALLS: String = "walls"
const CATEGORY_DOORS: String = "doors"
const DEFAULT_CATEGORY: String = "desks"
const MAX_WARNINGS: int = 3
const WARNING_COLOR: Color = Color("#FBBF24")
const PROBLEM_COLOR: Color = Color("#FB7185")
const HINTS: Dictionary = {
	"": "Left click places, R rotates, right click sells for half.",
	CATEGORY_AREAS: "Drag over the floor, or click inside a closed room. Right click clears.",
	CATEGORY_WALLS: "Drag from corner to corner, or diagonally for a whole room. Right click sells for half.",
	CATEGORY_DOORS: "Click a wall to put a door into it. Right click sells for half.",
}
const MOVE_HINT: String = "Click furniture to pick it up, click again to put it down. R rotates, moving is free."

var _cash_label: Label
var _info_label: Label
var _warning_label: Label
var _categories: BoxContainer
var _items: BoxContainer
var _fill_button: Button
var _move_button: Button
var _category_id: String = DEFAULT_CATEGORY
var _selected_item_id: String = ""
var _selected_area_id: String = ""
var _is_moving: bool = false
var _building_id: String = ""
var _floor_index: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel: PanelContainer = PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var column: BoxContainer = UiFactory.box(true, 8)
	panel.add_child(column)
	var header: BoxContainer = UiFactory.box(false, 14)
	column.add_child(header)
	header.add_child(UiFactory.label("Build Mode", UiFactory.HEADING))
	_warning_label = UiFactory.label("", UiFactory.MUTED)
	_warning_label.clip_text = true
	_warning_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_warning_label)
	_cash_label = UiFactory.label("", &"CashLabel")
	header.add_child(_cash_label)
	_fill_button = UiFactory.button("Fill the floor", _on_fill_pressed)
	_fill_button.tooltip_text = "Places the selected workstation in rows until space or money runs out."
	header.add_child(_fill_button)
	_move_button = UiFactory.button("Move", _on_move_pressed)
	_move_button.tooltip_text = MOVE_HINT
	_move_button.toggle_mode = true
	header.add_child(_move_button)
	header.add_child(UiFactory.button("Done  [B]", closed.emit, true))
	_categories = UiFactory.box(false, 6)
	column.add_child(_categories)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_items = UiFactory.box(false, 8)
	scroll.add_child(_items)
	_info_label = UiFactory.label("", UiFactory.MUTED)
	_info_label.clip_text = true
	column.add_child(_info_label)
	EventBus.cash_changed.connect(_on_cash_changed)
	hide()


## Call before opening. Decides who pays and what may be placed.
func assign_floor(building_id: String, floor_index: int) -> void:
	_building_id = building_id
	_floor_index = floor_index


func set_open(is_open: bool) -> void:
	_clear_selection()
	visible = is_open
	if is_open:
		_rebuild()


## Call after something was built, because not everything costs money.
func refresh() -> void:
	if visible:
		_rebuild.call_deferred()


## What the next click does, for example its price.
func show_preview(text: String, is_possible: bool) -> void:
	_info_label.text = text
	_info_label.modulate = Color.WHITE if is_possible else PROBLEM_COLOR


func select_category(category_id: String) -> void:
	_category_id = category_id
	_clear_selection()
	item_selected.emit("")
	_rebuild()


func _clear_selection() -> void:
	_selected_item_id = ""
	_selected_area_id = ""
	_is_moving = false


func _rebuild() -> void:
	UiFactory.clear(_items)
	UiFactory.clear(_categories)
	var operations: CompanyOperations = GameSession.current.operations
	var tenant_id: String = operations.get_floor_tenant(_building_id, _floor_index)
	# A company can lose its floor while this is open.
	if tenant_id.is_empty():
		return
	var cash: float = operations.get_entity_cash(tenant_id)
	_cash_label.text = "%s  %s" % [operations.get_entity_name(tenant_id), UiFactory.money(cash)]
	for category: Dictionary in DataLoader.get_entries("furniture", "categories"):
		var category_id: String = category["category_id"]
		var button: Button = UiFactory.button(str(category["label"]), select_category.bind(category_id))
		button.toggle_mode = true
		button.set_pressed_no_signal(category_id == _category_id)
		_categories.add_child(button)
	var selected: Dictionary = operations.layout.get_item(_selected_item_id)
	_fill_button.disabled = selected.is_empty() or int(selected["workstations"]) == 0
	_move_button.set_pressed_no_signal(_is_moving)
	_show_warnings(operations)
	_show_hint(operations, selected)
	if _category_id == CATEGORY_AREAS:
		_add_areas(operations, cash)
	elif _category_id in [CATEGORY_WALLS, CATEGORY_DOORS]:
		for structure: Dictionary in operations.layout.get_structures():
			if structure["category"] == _category_id:
				_add_item(structure, float(structure["price"]), "", cash)
	else:
		_add_furniture(operations, tenant_id, cash)


func _show_warnings(operations: CompanyOperations) -> void:
	var warnings: Array[String] = operations.offices.get_floor_warnings(
		operations.offices.get_office(_building_id, _floor_index)
	)
	var shown: PackedStringArray = PackedStringArray(warnings.slice(0, MAX_WARNINGS))
	if warnings.size() > MAX_WARNINGS:
		shown.append("%d more" % (warnings.size() - MAX_WARNINGS))
	_warning_label.text = ".  ".join(shown)
	_warning_label.tooltip_text = "\n".join(PackedStringArray(warnings))
	_warning_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_warning_label.modulate = WARNING_COLOR


func _show_hint(operations: CompanyOperations, selected: Dictionary) -> void:
	var hint: String = str(HINTS.get(_category_id, HINTS[""]))
	if _is_moving:
		hint = MOVE_HINT
	elif not selected.is_empty():
		hint = "%s  %s" % [selected["description"], _describe(selected)]
	elif not _selected_area_id.is_empty():
		hint = "%s  %s" % [operations.offices.areas.get_type(_selected_area_id)["description"], hint]
	elif _category_id == "servers":
		var slot: FloorSlot = GameState.real_estate.get_floor(_building_id, _floor_index)
		hint += "  Power %d of %d kW." % [
			roundi(operations.layout.sum_floor(slot, "power_kw")), roundi(operations.real_estate.get_power_capacity(_building_id))
		]
	show_preview(hint, true)


func _add_areas(operations: CompanyOperations, cash: float) -> void:
	var offer: Dictionary = operations.offices.get_break_area_offer(_building_id, _floor_index)
	var quick: Button = UiFactory.button("Set up a break area", _on_break_area_pressed, true)
	if offer.is_empty():
		quick.text += "\nNo room or money"
		quick.disabled = true
		quick.tooltip_text = "It needs 3 x 2 free cells that people can reach."
	else:
		var price: float = operations.offices.planner.get_price(offer["module"])
		quick.text += "\n%s  %s" % [offer["module"]["label"], UiFactory.money(price)]
		quick.disabled = price > cash
		quick.tooltip_text = "Puts a complete break area where there is room. You can move everything later."
	_items.add_child(quick)
	for type: Dictionary in operations.offices.areas.get_types():
		var type_id: String = type["type_id"]
		var needed: PackedStringArray = []
		for requirement: Dictionary in type["requires"]:
			needed.append(str(requirement["label"]))
		var button: Button = UiFactory.button(str(type["label"]), _on_area_pressed.bind(type_id))
		button.icon = UiIcons.texture(str(type["icon"]))
		button.expand_icon = false
		button.add_theme_constant_override("icon_max_width", GameArt.BUTTON_SIZE)
		for color_name: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
			button.add_theme_color_override(color_name, Color(str(type["color"])))
		button.toggle_mode = true
		button.set_pressed_no_signal(type_id == _selected_area_id)
		button.tooltip_text = "%s\nNeeds %s." % [type["description"], ", ".join(needed)]
		_items.add_child(button)


func _add_furniture(operations: CompanyOperations, tenant_id: String, cash: float) -> void:
	var tenant: CompanyData = GameState.holding.get_company(tenant_id)
	for item: Dictionary in operations.layout.get_items():
		if item["category"] != _category_id or (bool(item.get("requires_hq", false)) and tenant != null):
			continue
		var price_text: String = ""
		if bool(item.get("is_trophy", false)):
			var available: int = operations.get_available_trophies(str(item["item_id"]), tenant)
			if available <= 0:
				continue
			price_text = "%d to place" % available
		_add_item(item, operations.get_item_price(str(item["item_id"]), tenant_id), price_text, cash)
	if _items.get_child_count() == 0:
		_items.add_child(UiFactory.label("Nothing here yet.", UiFactory.MUTED))


func _add_item(item: Dictionary, price: float, price_text: String, cash: float) -> void:
	var item_id: String = item["item_id"]
	var text: String = price_text if not price_text.is_empty() else UiFactory.money(price)
	var button: Button = UiFactory.button("%s\n%s" % [item["name"], text], _on_item_pressed.bind(item_id))
	var art: String = GameArt.TROPHIES if bool(item.get("is_trophy", false)) else GameArt.FURNITURE
	GameArt.decorate(button, art, item_id, PICTURE_SIZE)
	button.toggle_mode = true
	button.set_pressed_no_signal(item_id == _selected_item_id)
	button.disabled = cash < price
	button.tooltip_text = str(item["description"])
	if item.has("footprint"):
		button.tooltip_text += "\n%s" % _describe(item)
	_items.add_child(button)


func _describe(item: Dictionary) -> String:
	var parts: PackedStringArray = ["%d x %d" % [int(item["footprint"][0]), int(item["footprint"][1])]]
	if int(item["workstations"]) > 0:
		parts.append("%d workstation" % int(item["workstations"]))
	for need_id: String in item.get("needs", {}):
		var need: Dictionary = GameSession.current.operations.offices.routine.get_need(need_id)
		parts.append("%s +%d for %d at once" % [need["label"], int(item["needs"][need_id]), int(item["spots"])])
	for type_id: String in item.get("boosts", {}):
		var type: Dictionary = GameSession.current.operations.offices.areas.get_type(type_id)
		parts.append("%s +%d%%" % [type["label"], roundi(float(item["boosts"][type_id]) * 100.0)])
	if float(item["comfort"]) != 0.0:
		parts.append("Morale %+.1f" % float(item["comfort"]))
	if float(item["productivity"]) != 0.0:
		parts.append("Work speed %+d%%" % roundi(float(item["productivity"]) * 100.0))
	if item.has("compute"):
		parts.append("Compute %d, %d kW" % [int(item["compute"]), int(item["power_kw"])])
	return "(%s)" % ", ".join(parts)


func _on_item_pressed(item_id: String) -> void:
	var next_id: String = "" if item_id == _selected_item_id else item_id
	_clear_selection()
	_selected_item_id = next_id
	item_selected.emit(next_id)
	refresh()


func _on_area_pressed(type_id: String) -> void:
	var next_id: String = "" if type_id == _selected_area_id else type_id
	_clear_selection()
	_selected_area_id = next_id
	if next_id.is_empty():
		item_selected.emit("")
	else:
		area_selected.emit(next_id)
	refresh()


func _on_move_pressed() -> void:
	var starts: bool = not _is_moving
	_clear_selection()
	_is_moving = starts
	if starts:
		move_selected.emit()
	else:
		item_selected.emit("")
	refresh()


func _on_break_area_pressed() -> void:
	break_area_requested.emit()
	refresh()


func _on_fill_pressed() -> void:
	fill_requested.emit(_selected_item_id)
	refresh()


func _on_cash_changed(_entity_id: String, _new_cash: float, _delta: float, _reason: String) -> void:
	refresh()
