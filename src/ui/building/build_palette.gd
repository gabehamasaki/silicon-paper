class_name BuildPalette
extends Control
## Furniture bar shown at the bottom of the screen in build mode.

signal item_selected(item_id: String)
signal fill_requested(item_id: String)
signal closed

const MARGIN: float = 18.0
const PICTURE_SIZE: int = 52

var _cash_label: Label
var _info_label: Label
var _items: BoxContainer
var _fill_button: Button
var _selected_item_id: String = ""
var _building_id: String = ""
var _floor_index: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel: PanelContainer = PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var column: BoxContainer = UiFactory.box(true, 10)
	panel.add_child(column)
	var header: BoxContainer = UiFactory.box(false, 14)
	column.add_child(header)
	header.add_child(UiFactory.label("Build Mode", UiFactory.HEADING))
	_info_label = UiFactory.label("", UiFactory.MUTED)
	header.add_child(_info_label)
	header.add_child(UiFactory.spacer())
	_cash_label = UiFactory.label("", &"CashLabel")
	header.add_child(_cash_label)
	_fill_button = UiFactory.button("Fill the floor", _on_fill_pressed)
	_fill_button.tooltip_text = "Places the selected workstation in rows until space or money runs out."
	header.add_child(_fill_button)
	header.add_child(UiFactory.button("Done  [B]", closed.emit, true))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_items = UiFactory.box(false, 8)
	scroll.add_child(_items)
	EventBus.cash_changed.connect(_on_cash_changed)
	hide()


## Call before opening. Decides who pays and what may be placed.
func assign_floor(building_id: String, floor_index: int) -> void:
	_building_id = building_id
	_floor_index = floor_index


func set_open(is_open: bool) -> void:
	_selected_item_id = ""
	visible = is_open
	if is_open:
		_rebuild()


func _rebuild() -> void:
	UiFactory.clear(_items)
	var operations: CompanyOperations = GameSession.current.operations
	var tenant_id: String = operations.get_floor_tenant(_building_id, _floor_index)
	var tenant: CompanyData = GameState.holding.get_company(tenant_id)
	var slot: FloorSlot = GameState.real_estate.get_floor(_building_id, _floor_index)
	var cash: float = operations.get_entity_cash(tenant_id)
	_cash_label.text = "%s  %s" % [operations.get_entity_name(tenant_id), UiFactory.money(cash)]
	_info_label.text = "Left click places, R rotates, right click sells for half.  Power %d of %d kW." % [
		roundi(operations.layout.sum_floor(slot, "power_kw")), roundi(operations.real_estate.get_power_capacity(_building_id))
	]
	var selected: Dictionary = operations.layout.get_item(_selected_item_id)
	_fill_button.disabled = selected.is_empty() or int(selected["workstations"]) == 0
	for item: Dictionary in operations.layout.get_items():
		var item_id: String = item["item_id"]
		var price: float = operations.get_item_price(item_id, tenant_id)
		var price_text: String = UiFactory.money(price)
		if bool(item.get("requires_hq", false)) and tenant != null:
			continue
		if bool(item.get("is_trophy", false)):
			var available: int = operations.get_available_trophies(item_id, tenant)
			if available <= 0:
				continue
			price_text = "%d to place" % available
		var button: Button = UiFactory.button("%s\n%s" % [item["name"], price_text], _on_item_pressed.bind(item_id))
		var category: String = GameArt.TROPHIES if bool(item.get("is_trophy", false)) else GameArt.FURNITURE
		GameArt.decorate(button, category, item_id, PICTURE_SIZE)
		button.toggle_mode = true
		button.set_pressed_no_signal(item_id == _selected_item_id)
		button.disabled = cash < price
		button.tooltip_text = "%s\n%s" % [item["description"], _describe(item)]
		_items.add_child(button)
		if item_id == _selected_item_id:
			_info_label.text = "%s  %s" % [item["description"], _describe(item)]


func _describe(item: Dictionary) -> String:
	var parts: PackedStringArray = []
	if int(item["workstations"]) > 0:
		parts.append("%d workstation" % int(item["workstations"]))
	if float(item["comfort"]) != 0.0:
		parts.append("Morale %+.1f" % float(item["comfort"]))
	if float(item["productivity"]) != 0.0:
		parts.append("Work speed %+d%%" % roundi(float(item["productivity"]) * 100.0))
	if item.has("compute"):
		parts.append("Compute %d, %d kW" % [int(item["compute"]), int(item["power_kw"])])
	return "(%s)" % ", ".join(parts)


func _on_item_pressed(item_id: String) -> void:
	_selected_item_id = "" if item_id == _selected_item_id else item_id
	item_selected.emit(_selected_item_id)
	_rebuild.call_deferred()


func _on_fill_pressed() -> void:
	fill_requested.emit(_selected_item_id)
	_rebuild.call_deferred()


func _on_cash_changed(_entity_id: String, _new_cash: float, _delta: float, _reason: String) -> void:
	if visible:
		_rebuild.call_deferred()
