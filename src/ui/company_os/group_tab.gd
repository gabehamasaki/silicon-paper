class_name GroupTab
extends CompanyOsTab
## The holding: charter, cash flow between its companies, property and synergies.

var _group_name: String = ""


func build(column: BoxContainer) -> void:
	if GameState.holding.is_chartered():
		_build_overview(column)
		_build_companies(column)
	else:
		_build_charter(column)
	_build_property(column)
	_build_synergies(column)


func _build_charter(column: BoxContainer) -> void:
	var group: GroupOperations = _get_operations().group
	column.add_child(UiFactory.label("Found a Group", UiFactory.HEADING))
	_add_hint(column, "A holding owns your companies, moves money between them without tax, and opens a headquarters with directors, CEOs and its own research. The charter costs %s." % UiFactory.money(group.get_charter_fee()))
	if _group_name.is_empty():
		_group_name = str(DataLoader.get_section("group_rules", "holding")["default_name"])
	var name_edit: LineEdit = LineEdit.new()
	name_edit.text = _group_name
	name_edit.max_length = 32
	name_edit.text_changed.connect(func(text: String) -> void: _group_name = text)
	column.add_child(name_edit)
	var row: BoxContainer = UiFactory.box(false, 10)
	column.add_child(row)
	var blocker: String = group.get_charter_blocker()
	_add_action(row, "Sign the charter", func() -> void: group.charter_holding(_group_name), blocker.is_empty(), true)
	row.add_child(UiFactory.label(blocker, UiFactory.MUTED))


func _build_overview(column: BoxContainer) -> void:
	var group: GroupOperations = _get_operations().group
	var holding: HoldingData = GameState.holding
	var row: BoxContainer = _add_row_card(column, "%s  (%s)" % [holding.group_name, holding.ticker], "%d companies. Monthly costs of the group itself: %s." % [
		holding.companies.size(), UiFactory.money(group.get_monthly_costs())
	])
	row.add_child(UiFactory.label(UiFactory.money(holding.cash), &"CashLabel"))
	if holding.has_hq():
		_add_row_card(column, "Headquarters", "%s, floor %d." % [
			GameState.real_estate.get_building(holding.hq_building_id).get_sign_text(), holding.hq_floor_index + 1
		])
	else:
		_add_hint(column, "No headquarters yet. Call the elevator of PolyCraft Studio Lofts, Silicon Tower or Apex Monolith and open it on a vacant floor.")
	var invest_row: BoxContainer = _add_row_card(column, "Invest your own money", "You have %s." % UiFactory.money(GameSession.current.founder.personal_cash))
	var withdraw_row: BoxContainer = _add_row_card(column, "Pay yourself a dividend", "Taxed at %d%%." % roundi(_get_operations().get_dividend_tax_pct()))
	for amount: int in _get_amounts():
		_add_action(invest_row, UiFactory.money(amount), group.invest.bind(float(amount)), GameSession.current.can_afford(amount))
		_add_action(withdraw_row, UiFactory.money(amount), group.withdraw.bind(float(amount)), holding.cash >= amount)


func _build_companies(column: BoxContainer) -> void:
	var group: GroupOperations = _get_operations().group
	column.add_child(UiFactory.label("Companies", UiFactory.HEADING))
	for company: CompanyData in GameState.holding.companies:
		var profit: float = 0.0
		for reason: String in company.last_month_ledger:
			profit += float(company.last_month_ledger[reason])
		var row: BoxContainer = _add_row_card(column, company.company_name, "%s.  %d people.  Cash change last month %s.  Monthly bills %s." % [
			DataLoader.find_entry("verticals", "verticals", "vertical_id", company.vertical_id)["display_name"],
			company.get_headcount(), UiFactory.money(profit), UiFactory.money(_get_operations().get_monthly_costs(company))
		])
		GameArt.lead(row, GameArt.VERTICALS, company.vertical_id)
		row.add_child(UiFactory.label(UiFactory.money(company.cash), &"CashLabel"))
		var transfers: HFlowContainer = HFlowContainer.new()
		row.get_parent().add_child(transfers)
		for amount: int in _get_amounts():
			_add_action(transfers, "Take %s" % UiFactory.money(amount), group.collect_dividend.bind(company, float(amount)), company.cash >= amount)
		for amount: int in _get_amounts():
			_add_action(transfers, "Give %s" % UiFactory.money(amount), group.inject_capital.bind(company, float(amount)), GameState.holding.cash >= amount)


func _build_property(column: BoxContainer) -> void:
	var operations: CompanyOperations = _get_operations()
	column.add_child(UiFactory.label("Property", UiFactory.HEADING))
	var is_empty: bool = true
	for building: BuildingData in GameState.real_estate.buildings.values():
		var owned: int = 0
		var subleased: int = 0
		for slot: FloorSlot in building.floors:
			owned += 1 if slot.ownership == FloorSlot.Ownership.OWNED else 0
			subleased += 1 if slot.is_subleased() else 0
		if owned == 0:
			continue
		is_empty = false
		_add_row_card(column, building.get_sign_text(), "%d of %d floors owned, %d subleased for %s a month." % [
			owned, building.floors.size(), subleased,
			UiFactory.money(subleased * operations.real_estate.get_sublease_income(building.building_id))
		])
	if is_empty:
		_add_hint(column, "You own nothing yet. Every elevator sells floors and whole buildings.")


func _build_synergies(column: BoxContainer) -> void:
	var synergies: SynergyEngine = _get_operations().synergies
	column.add_child(UiFactory.label("Synergies", UiFactory.HEADING))
	_add_hint(column, "Work once a group exists and the providing company has a live product.")
	for synergy: Dictionary in synergies.get_synergies():
		var row: BoxContainer = _add_row_card(column, str(synergy["synergy_id"]).capitalize().replace("Ai ", "AI "), "%s helps %s.  %s" % [
			_join_verticals(synergies.get_provider_verticals(synergy), " and "),
			_join_verticals(synergy["beneficiary_verticals"], ", "), UiFactory.describe_effects(synergy["effect"])
		])
		var is_active: bool = synergies.is_active(synergy, GameState.holding)
		row.add_child(UiFactory.label("Active" if is_active else "Inactive", &"CashLabel" if is_active else UiFactory.MUTED))


func _join_verticals(vertical_ids: Array, separator: String) -> String:
	var names: PackedStringArray = []
	for vertical_id: String in vertical_ids:
		names.append(vertical_id.to_upper() if vertical_id == "ai" else vertical_id.capitalize().replace("Saas", "SaaS"))
	return separator.join(names)


func _get_amounts() -> Array:
	return DataLoader.get_section("group_rules", "holding")["transfer_options"]
