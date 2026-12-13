class_name FinanceTab
extends CompanyOsTab
## Capital of the managed company and of the holding: valuation, shareholders, funding rounds,
## the listing on the exchange and what listed companies do with their shares.


func build(column: BoxContainer) -> void:
	var operations: CompanyOperations = _get_operations()
	if operations.company == null:
		_add_hint(column, "Found a company first. Investors want something to invest in.")
		return
	_add_hint(column, "Investors pay for a share of what a company is worth: its cash, its property, its reputation and above all its revenue. Their money stays in the company. Dividends are split among all shareholders.")
	_build_entity(column, operations.company.company_id)
	if GameState.holding.is_chartered():
		_build_entity(column, GameState.HOLDING_ENTITY_ID)


func _build_entity(column: BoxContainer, entity_id: String) -> void:
	var market: MarketOperations = _get_operations().market
	var entity_name: String = _get_operations().get_entity_name(entity_id)
	column.add_child(UiFactory.label(entity_name, UiFactory.HEADING))
	var details: String = "Valuation %s. Your stake is worth %s." % [
		UiFactory.money(market.get_valuation(entity_id)), UiFactory.money(market.get_owner_value(entity_id))
	]
	var title: String = "Private company"
	if market.is_public(entity_id):
		var ticker: String = market.get_ticker(entity_id)
		title = "%s on %s" % [ticker, market.get_exchange_name()]
		details = "Share price $%.2f (%+.1f%% in a month). Market value %s. %s" % [
			market.stock.get_price(ticker), market.stock.get_change_pct(ticker),
			UiFactory.money(market.get_market_cap(entity_id)), details
		]
	var row: BoxContainer = _add_row_card(column, title, details)
	row.add_child(UiFactory.label("You own %.1f%%" % market.get_owner_pct(entity_id), &"CashLabel"))
	_build_holders(column, entity_id)
	_build_covenants(column, entity_id)
	if market.is_public(entity_id):
		_build_share_actions(column, entity_id)
	else:
		_build_round(column, entity_id)
		_build_listing(column, entity_id)


func _build_holders(column: BoxContainer, entity_id: String) -> void:
	var market: MarketOperations = _get_operations().market
	var options: Array = DataLoader.get_section("finance_rules", "shares")["buyback_options_pct"]
	for holder: Dictionary in market.get_holders(entity_id):
		var holder_id: String = holder["holder_id"]
		if holder_id == market.finance.get_founder_id():
			continue
		var row: BoxContainer = _add_row_card(column, "%s  %.1f%%" % [holder["name"], float(holder["pct"])], "Buying shares back cancels them, so your own stake grows.")
		for pct: float in options:
			_add_action(
				row, "Buy back %d%% for %s" % [int(pct), UiFactory.money(market.get_buyback_cost(entity_id, holder_id, pct))],
				market.buy_back.bind(entity_id, holder_id, pct), market.can_buy_back(entity_id, holder_id, pct)
			)


func _build_covenants(column: BoxContainer, entity_id: String) -> void:
	var market: MarketOperations = _get_operations().market
	var month_index: int = _get_operations().group.get_month_index()
	for covenant: Dictionary in market.get_equity(entity_id).covenants:
		_add_row_card(column, "Covenant with %s" % market.get_holder_name(str(covenant["round_id"])), "Be worth %s in %d months, or hand over %.1f%% of your shares." % [
			UiFactory.money(float(covenant["target_valuation"])), int(covenant["due_month"]) - month_index,
			float(covenant["penalty_equity_pct"])
		])


func _build_round(column: BoxContainer, entity_id: String) -> void:
	var market: MarketOperations = _get_operations().market
	var offer: Dictionary = market.get_round_offer(entity_id)
	if offer.is_empty():
		_add_hint(column, "Every funding round is closed. What is left is the exchange.")
		return
	var funding_round: Dictionary = offer["round"]
	var covenant: Dictionary = offer["covenant"]
	var scout: Dictionary = DataLoader.find_entry(
		"npcs", "npcs", "npc_id", str(DataLoader.get_section("finance_rules", "funding")["investor_npc_id"])
	)
	var row: BoxContainer = _add_row_card(column, "%s round: %s" % [funding_round["label"], funding_round["investor"]], "%s for %.1f%% of the shares. Covenant: be worth %s within %d months. Negotiation, perks and the trust of %s improve the terms." % [
		UiFactory.money(float(offer["amount"])), float(offer["equity_pct"]),
		UiFactory.money(float(covenant["target_valuation"])), int(funding_round["covenant"]["months"]), scout["name"]
	])
	_add_action(row, "Sign", market.close_round.bind(entity_id), str(offer["blocker"]).is_empty(), true)
	if not str(offer["blocker"]).is_empty():
		_add_hint(column, str(offer["blocker"]))


func _build_listing(column: BoxContainer, entity_id: String) -> void:
	var market: MarketOperations = _get_operations().market
	var config: Dictionary = DataLoader.get_section("finance_rules", "ipo")
	var blocker: String = market.get_ipo_blocker(entity_id)
	var row: BoxContainer = _add_row_card(column, "Go public on %s" % market.get_exchange_name(), "Sells new shares to everybody. Banks keep %d%% of the money. Listed companies report every quarter, and rivals may buy their shares." % int(config["fee_pct"]))
	var buttons: HFlowContainer = HFlowContainer.new()
	row.get_parent().add_child(buttons)
	for float_pct: float in config["float_options_pct"]:
		var is_possible: bool = blocker.is_empty() and market.get_float_blocker(entity_id, float_pct).is_empty()
		_add_action(
			buttons, "List %d%% for %s" % [int(float_pct), UiFactory.money(market.get_ipo_proceeds(entity_id, float_pct))],
			market.go_public.bind(entity_id, float_pct), is_possible, true
		)
	if not blocker.is_empty():
		_add_hint(column, blocker)


func _build_share_actions(column: BoxContainer, entity_id: String) -> void:
	var market: MarketOperations = _get_operations().market
	var config: Dictionary = DataLoader.get_section("finance_rules", "shares")
	var row: BoxContainer = _add_row_card(column, "Issue shares", "Sells new shares %d%% below the market price. Everybody is diluted, and the market does not like it." % int(config["issue_discount_pct"]))
	for pct: float in config["issue_options_pct"]:
		_add_action(
			row, "%d%% for %s" % [int(pct), UiFactory.money(market.get_issue_proceeds(entity_id, pct))],
			market.issue_shares.bind(entity_id, pct), market.get_issue_blocker(entity_id, pct).is_empty()
		)
	var raider_id: String = market.get_raider_id(entity_id)
	if market.has_poison_pill(entity_id):
		_add_hint(column, "A poison pill keeps raiders away for now.")
	elif not raider_id.is_empty():
		var pill_row: BoxContainer = _add_row_card(column, "%s is buying your company" % market.get_holder_name(raider_id), "Once it owns more than you, the company is gone. A poison pill sends its shares back to the public.")
		_add_action(
			pill_row, "Poison pill for %s" % UiFactory.money(market.get_pill_cost(entity_id)),
			market.adopt_poison_pill.bind(entity_id), market.can_adopt_poison_pill(entity_id), true
		)
	elif entity_id != GameState.HOLDING_ENTITY_ID and market.get_owner_pct(entity_id) < market.get_control_pct():
		_add_hint(column, "You own less than %.1f%%. Rivals can raid this company." % market.get_control_pct())
