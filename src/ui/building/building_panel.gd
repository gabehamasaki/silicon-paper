class_name BuildingPanel
extends ModalPanel
## Elevator panel: every floor of the building with its tenant, prices, and what the group can do
## with it. The whole building is for sale too.

const PICTURE_SIZE: float = 96.0

var _building_id: String = ""
var _current_floor: int = SceneManager.LOBBY_FLOOR


func open_building(building_id: String, current_floor: int) -> void:
	_building_id = building_id
	_current_floor = current_floor
	open()


func _rebuild() -> void:
	UiFactory.clear(_body)
	var operations: CompanyOperations = GameSession.current.operations
	var building: BuildingData = GameState.real_estate.get_building(_building_id)
	_title_label.text = building.get_sign_text()
	var intro: BoxContainer = UiFactory.box(false, 14)
	_body.add_child(intro)
	intro.add_child(UiFactory.label("%s.  %d x %d m, up to %d workstations and %d kW per floor." % [
		operations.real_estate.get_district_name(_building_id), building.grid_size_per_floor.x,
		building.grid_size_per_floor.y, building.max_workstations_per_floor,
		roundi(operations.real_estate.get_power_capacity(_building_id))
	], UiFactory.MUTED, true))
	GameArt.lead(intro, GameArt.BUILDINGS, _building_id, PICTURE_SIZE)
	if operations.company != null:
		_body.add_child(UiFactory.label(
			"%s pays from its %s. If it is short, you invest the difference from your own %s." % [
				operations.company.company_name, UiFactory.money(operations.company.cash),
				UiFactory.money(GameSession.current.founder.personal_cash)
			], UiFactory.MUTED, true
		))
	else:
		_body.add_child(UiFactory.label("Found a company at a computer to rent a floor here.", &"", true))
	var column: BoxContainer = _add_scroll_column(_body)
	_add_building_card(column, building)
	for index: int in range(building.floors.size() - 1, -1, -1):
		_add_floor(column, building.floors[index])
	_add_ride_button(_add_card(column, "Lobby", "")[0], SceneManager.LOBBY_FLOOR)


func _add_building_card(column: BoxContainer, building: BuildingData) -> void:
	var operations: CompanyOperations = GameSession.current.operations
	var group: GroupOperations = operations.group
	var buyer_name: String = operations.get_entity_name(group.get_buyer_id())
	if not building.is_wholly_owned():
		var price: float = group.get_building_price(_building_id)
		var offer: Array[Control] = _add_card(column, "Whole building", "No rent on any floor, and your name on the facade.")
		_add_group_action(offer[1], "Buy for %s" % UiFactory.money(price), price, group.buy_building.bind(_building_id))
		if not buyer_name.is_empty():
			offer[1].add_child(UiFactory.label("Paid by %s" % buyer_name, UiFactory.MUTED))
		return
	var parts: Array[Control] = _add_card(column, "Your building", "Power upgrades: %d" % building.power_upgrade_level)
	var name_edit: LineEdit = LineEdit.new()
	name_edit.text = building.get_sign_text()
	name_edit.max_length = int(DataLoader.get_section("group_rules", "property")["naming_max_length"])
	name_edit.custom_minimum_size = Vector2(280.0, 0.0)
	parts[1].add_child(name_edit)
	parts[1].add_child(UiFactory.button("Rename facade", func() -> void:
		group.rename_building(_building_id, name_edit.text)
		_rebuild()
	))
	if operations.real_estate.can_upgrade_power(_building_id):
		var upgrade_price: float = operations.real_estate.get_power_upgrade_price(_building_id)
		_add_group_action(
			parts[1], "More power and cooling %s" % UiFactory.money(upgrade_price), upgrade_price,
			group.upgrade_power.bind(_building_id)
		)


func _add_floor(column: BoxContainer, slot: FloorSlot) -> void:
	var operations: CompanyOperations = GameSession.current.operations
	var group: GroupOperations = operations.group
	var floor_index: int = slot.floor_index
	var parts: Array[Control] = _add_card(column, "Floor %d" % (floor_index + 1), _describe_floor(slot))
	var actions: Control = parts[1]
	var is_owned: bool = slot.ownership == FloorSlot.Ownership.OWNED
	var is_managed: bool = operations.company != null and slot.occupant_company_id == operations.company.company_id
	if slot.ownership == FloorSlot.Ownership.VACANT:
		var rent: float = operations.real_estate.get_monthly_rent(_building_id)
		_add_action(actions, "Rent %s / month" % UiFactory.money(rent), rent, operations.rent_floor.bind(_building_id, floor_index))
	if slot.ownership == FloorSlot.Ownership.VACANT or (is_managed and not is_owned):
		var price: float = operations.real_estate.get_buy_price(_building_id, GameSession.current.effects)
		_add_action(actions, "Buy %s" % UiFactory.money(price), price, operations.buy_floor.bind(_building_id, floor_index))
	if is_owned and slot.is_idle():
		if operations.company != null:
			_add_button(actions, "Use for %s" % operations.company.company_name, group.assign_floor.bind(_building_id, floor_index, operations.company), "")
		_add_button(
			actions, "Sublease for %s / month" % UiFactory.money(operations.real_estate.get_sublease_income(_building_id)),
			group.sublease_floor.bind(_building_id, floor_index),
			"" if group.can_sublease() else "Unlock the perk Commercial Real Estate Mogul first."
		)
	if slot.is_subleased():
		_add_button(actions, "End sublease", group.end_sublease.bind(_building_id, floor_index), "")
	if GameState.holding.is_chartered() and group.get_hq_blocker(_building_id, floor_index).is_empty():
		_add_button(actions, "Open group headquarters", group.open_hq.bind(_building_id, floor_index), "")
	if slot.ownership != FloorSlot.Ownership.VACANT and not slot.is_subleased():
		var blocker: String = operations.get_release_blocker(_building_id, floor_index)
		if is_owned and not slot.is_idle():
			_add_button(actions, "Move out", operations.move_out.bind(_building_id, floor_index), blocker)
		_add_button(actions, "Sell floor" if is_owned else "End lease", operations.release_floor.bind(_building_id, floor_index), blocker)
	_add_ride_button(parts[0], floor_index, slot.is_subleased())


func _describe_floor(slot: FloorSlot) -> String:
	var operations: CompanyOperations = GameSession.current.operations
	if slot.ownership == FloorSlot.Ownership.VACANT:
		return "Vacant"
	if slot.is_subleased():
		return "Subleased to %s" % operations.real_estate.get_tenant_name(slot.sublease_tenant_id)
	if slot.is_idle():
		return "Owned by %s, empty" % operations.get_entity_name(slot.owner_id)
	return "%s, %s, %d workstations" % [
		operations.get_entity_name(slot.occupant_company_id),
		"owned" if slot.ownership == FloorSlot.Ownership.OWNED else "rented", operations.layout.count_workstations(slot)
	]


## Returns the title row and the row for actions below it.
func _add_card(column: BoxContainer, title_text: String, status: String) -> Array[Control]:
	var card: BoxContainer = UiFactory.card(column)
	var header: BoxContainer = UiFactory.box(false, 10)
	card.add_child(header)
	header.add_child(UiFactory.label(title_text, UiFactory.HEADING))
	header.add_child(UiFactory.label(status, UiFactory.MUTED))
	header.add_child(UiFactory.spacer())
	var actions: HFlowContainer = HFlowContainer.new()
	card.add_child(actions)
	return [header, actions]


## Something the managed company pays for.
func _add_action(row: Control, text: String, price: float, action: Callable) -> void:
	var operations: CompanyOperations = GameSession.current.operations
	_add_priced_button(
		row, text, operations.get_missing_cash(price), operations.can_cover(price), action,
		"Found a company first." if operations.company == null else "You and the company cannot afford this."
	)


## Something the holding pays for once it exists.
func _add_group_action(row: Control, text: String, price: float, action: Callable) -> void:
	var group: GroupOperations = GameSession.current.operations.group
	_add_priced_button(
		row, text, group.get_missing_cash(price), group.can_cover(price), action,
		"Found a company first." if group.get_buyer_id().is_empty() else "You and the buyer cannot afford this."
	)


func _add_priced_button(
	row: Control, text: String, missing: float, is_affordable: bool, action: Callable, blocker: String
) -> void:
	if missing > 0.0 and is_affordable:
		text += "  (%s from you)" % UiFactory.money(missing)
	_add_button(row, text, action, "" if is_affordable else blocker)


## A blocker disables the button and explains why.
func _add_button(row: Control, text: String, action: Callable, blocker: String) -> void:
	var button: Button = UiFactory.button(text, _on_action_pressed.bind(action))
	button.disabled = not blocker.is_empty()
	button.tooltip_text = blocker
	row.add_child(button)


func _add_ride_button(header: Control, floor_index: int, is_locked: bool = false) -> void:
	var is_here: bool = floor_index == _current_floor
	var button: Button = UiFactory.button("You are here" if is_here else "Ride", _on_ride_pressed.bind(floor_index), true)
	button.disabled = is_here or is_locked
	button.tooltip_text = "Tenants only." if is_locked else ""
	header.add_child(button)


func _on_action_pressed(action: Callable) -> void:
	action.call()
	if visible:
		_rebuild()


func _on_ride_pressed(floor_index: int) -> void:
	close()
	EventBus.floor_transition_requested.emit(_building_id, floor_index)
