class_name ShopPanel
extends ModalPanel
## Counter of any shop listed in data/shops.json.

const ITEM_PICTURE_SIZE: float = 64.0

const COMPUTER_TEXT: String = "Lets you work from home."

var _shop_id: String = ""


func open_shop(shop_id: String) -> void:
	_shop_id = shop_id
	open()


func _rebuild() -> void:
	UiFactory.clear(_body)
	var session: GameSession = GameSession.current
	var shop: Dictionary = DataLoader.find_entry("shops", "shops", "shop_id", _shop_id)
	_title_label.text = shop["name"]
	var info: BoxContainer = UiFactory.box(false, 8)
	_body.add_child(info)
	GameArt.lead(info, GameArt.BRANDS, _shop_id)
	info.add_child(UiFactory.label(str(shop["tagline"]), UiFactory.MUTED))
	info.add_child(UiFactory.spacer())
	info.add_child(UiFactory.label(UiFactory.money(session.founder.personal_cash), &"CashLabel"))
	var column: BoxContainer = _add_scroll_column(_body)
	for item_id: String in shop["consumable_ids"]:
		var item: Dictionary = DataLoader.find_entry("shops", "consumables", "item_id", item_id)
		_add_item(column, item, "%s  %s" % [item["description"], _describe_consumable(item)], "Buy", false, _on_buy_consumable)
	for item_id: String in shop["hardware_ids"]:
		var item: Dictionary = DataLoader.find_entry("parody_registry", "hardware_items", "item_id", item_id)
		var is_installed: bool = session.has_hardware(item_id)
		var blocker: String = AccessRules.get_hardware_blocker(session.founder, item)
		var details: String = UiFactory.describe_effects(item["effects"])
		if AccessRules.is_computer(item):
			details = ("%s  %s" % [COMPUTER_TEXT, details]).strip_edges()
		if not blocker.is_empty():
			details = "%s  %s" % [blocker, details]
		var button_text: String = "Installed" if is_installed else "Buy"
		_add_item(column, item, details, button_text, is_installed or not blocker.is_empty(), _on_buy_hardware)


func _add_item(
	column: BoxContainer, item: Dictionary, details: String, button_text: String, is_owned: bool, on_buy: Callable
) -> void:
	var card: BoxContainer = UiFactory.card(column)
	var header: BoxContainer = UiFactory.box(false, 14)
	card.add_child(header)
	GameArt.lead(header, GameArt.ITEMS, str(item["item_id"]), ITEM_PICTURE_SIZE)
	header.add_child(UiFactory.label(str(item["name"]), UiFactory.HEADING))
	header.add_child(UiFactory.spacer())
	header.add_child(UiFactory.label(UiFactory.money(float(item["price"])), &"CashLabel"))
	var button: Button = UiFactory.button(button_text, on_buy.bind(str(item["item_id"])), true)
	button.disabled = is_owned or not GameSession.current.can_afford(float(item["price"]))
	header.add_child(button)
	card.add_child(UiFactory.label(details, UiFactory.MUTED, true))


func _describe_consumable(item: Dictionary) -> String:
	var parts: PackedStringArray = []
	for vital: String in ["energy", "focus", "stress"]:
		if int(item[vital]) != 0:
			parts.append("%s %+d" % [vital.capitalize(), int(item[vital])])
	return "(%s)" % ", ".join(parts)


func _on_buy_consumable(item_id: String) -> void:
	GameSession.current.buy_consumable(item_id)
	_rebuild()


func _on_buy_hardware(item_id: String) -> void:
	GameSession.current.buy_hardware(item_id)
	_rebuild()
