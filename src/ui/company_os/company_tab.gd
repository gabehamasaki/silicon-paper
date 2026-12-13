class_name CompanyTab
extends CompanyOsTab
## Founding form, balance sheet and the flow of money between founder and company.

var _company_name: String = ""
var _vertical_id: String = ""
var _is_founding: bool = false


func build(column: BoxContainer) -> void:
	if _get_operations().company == null or (_is_founding and _get_operations().can_found_company()):
		_build_founding(column)
	else:
		_build_overview(column, _get_operations().company)
		_add_expansion(column)


func _build_founding(column: BoxContainer) -> void:
	var rules: Dictionary = DataLoader.get_section("company_rules", "founding")
	if _vertical_id.is_empty():
		_select_vertical(str(rules["vertical_ids"][0]))
	column.add_child(UiFactory.label("Found a Company", UiFactory.HEADING))
	_add_hint(column, "Registration costs %s. The rest of what you put in stays in the company account." % UiFactory.money(_get_operations().get_registration_fee()))
	var verticals: HFlowContainer = HFlowContainer.new()
	column.add_child(verticals)
	for vertical_id: String in rules["vertical_ids"]:
		var entry: Dictionary = DataLoader.find_entry("verticals", "verticals", "vertical_id", vertical_id)
		var button: Button = _add_action(verticals, str(entry["display_name"]), _select_vertical.bind(vertical_id), true)
		button.toggle_mode = true
		button.set_pressed_no_signal(vertical_id == _vertical_id)
		GameArt.decorate(button, GameArt.VERTICALS, vertical_id)
	var name_edit: LineEdit = LineEdit.new()
	name_edit.text = _company_name
	name_edit.max_length = 32
	name_edit.text_changed.connect(func(text: String) -> void: _company_name = text)
	column.add_child(name_edit)
	var buttons: HFlowContainer = HFlowContainer.new()
	column.add_child(buttons)
	for capital: int in rules["capital_options"]:
		var total: float = capital + _get_operations().get_registration_fee()
		_add_action(
			buttons, "Found with %s" % UiFactory.money(capital), _found.bind(float(capital)),
			GameSession.current.can_afford(total), true
		)
	if _get_operations().company != null:
		_add_action(buttons, "Back", _set_founding.bind(false), true)


func _set_founding(is_founding: bool) -> void:
	_is_founding = is_founding


func _add_expansion(column: BoxContainer) -> void:
	var operations: CompanyOperations = _get_operations()
	var count: int = GameState.holding.companies.size()
	var details: String = "You run %d of %d companies your perks allow." % [count, operations.get_max_companies()]
	if not operations.can_found_company():
		details += " The perks Serial Entrepreneur and Holding Group Charter allow more."
	var row: BoxContainer = _add_row_card(column, "Found another company", details)
	_add_action(row, "New company", _set_founding.bind(true), operations.can_found_company(), true)


func _select_vertical(vertical_id: String) -> void:
	_vertical_id = vertical_id
	_company_name = DataLoader.get_section("company_rules", "founding")["default_names"][vertical_id]


func _found(capital: float) -> void:
	if _get_operations().found_company(_company_name, _vertical_id, capital):
		_is_founding = false


func _build_overview(column: BoxContainer, company: CompanyData) -> void:
	var operations: CompanyOperations = _get_operations()
	var money: Dictionary = DataLoader.get_section("company_rules", "money")
	var row: BoxContainer = _add_row_card(column, company.company_name, "%s. Reputation %d. %d people, %d workstations, %d floors." % [
		DataLoader.find_entry("verticals", "verticals", "vertical_id", company.vertical_id)["display_name"],
		roundi(company.reputation), company.get_headcount(), operations.get_workstation_count(), company.assigned_floors.size()
	])
	GameArt.lead(row, GameArt.VERTICALS, company.vertical_id)
	row.add_child(UiFactory.label(UiFactory.money(company.cash), &"CashLabel"))
	if company.cash < 0.0:
		column.add_child(UiFactory.label("In debt. Liquidation in %d days unless money comes in." % (int(money["bankruptcy_days"]) - company.days_in_debt)))
	_add_hint(column, "Monthly bills: %s, due when the month ends." % UiFactory.money(operations.get_monthly_costs()))
	var invest_row: BoxContainer = _add_row_card(column, "Invest your own money", "You have %s." % UiFactory.money(GameSession.current.founder.personal_cash))
	for amount: int in money["withdraw_options"]:
		_add_action(invest_row, UiFactory.money(amount), operations.invest.bind(float(amount)), GameSession.current.can_afford(amount))
	var withdraw_row: BoxContainer = _add_row_card(column, "Pay yourself a dividend", "Taxed at %d%%." % roundi(operations.get_dividend_tax_pct()))
	for amount: int in money["withdraw_options"]:
		_add_action(withdraw_row, UiFactory.money(amount), operations.withdraw.bind(float(amount)), company.cash >= amount)
	var servers: String = "No live product needs hosting."
	if operations.get_server_load_pct() > 0.0:
		servers = "Load %d%%. Renting what is missing costs %s a month." % [
			roundi(operations.get_server_load_pct()), UiFactory.money(operations.get_hosting_bill())
		]
	_add_row_card(column, "Servers", "%s Your racks provide %d compute units and use %s of electricity a month." % [
		servers, roundi(operations.get_server_capacity()), UiFactory.money(operations.infrastructure.get_power_bill(company))
	])
	_add_ledger(column, "This month", company.month_ledger)
	_add_ledger(column, "Last month", company.last_month_ledger)
	if not company.trophies.is_empty():
		var names: PackedStringArray = []
		for item_id: String in company.trophies:
			names.append(str(operations.layout.get_item(item_id)["name"]))
		var trophy_row: BoxContainer = _add_row_card(column, "Trophies", ", ".join(names))
		for item_id: String in company.trophies:
			if GameArt.has(GameArt.TROPHIES, item_id):
				trophy_row.add_child(GameArt.rect(GameArt.TROPHIES, item_id, GameArt.ROW_SIZE))


func _add_ledger(column: BoxContainer, title: String, ledger: Dictionary) -> void:
	if ledger.is_empty():
		return
	var parts: PackedStringArray = []
	var total: float = 0.0
	for reason: String in ledger:
		total += float(ledger[reason])
		parts.append("%s %s" % [reason.capitalize(), UiFactory.money(float(ledger[reason]))])
	var row: BoxContainer = _add_row_card(column, title, ",  ".join(parts))
	row.add_child(UiFactory.label(UiFactory.money(total), UiFactory.HEADING))
