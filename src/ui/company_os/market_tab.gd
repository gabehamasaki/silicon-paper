class_name MarketTab
extends CompanyOsTab
## The exchange and the rivals: share prices, the group's stakes, takeovers and the antitrust office.

var _mode_id: String = ""


func build(column: BoxContainer) -> void:
	var market: MarketOperations = _get_operations().market
	if _mode_id.is_empty():
		_mode_id = market.get_default_mode_id()
	if not GameState.holding.is_chartered():
		_add_hint(column, "Only a group buys shares and companies. Found one on the Group page, then put money into the holding.")
	else:
		_build_overview(column)
		_build_modes(column)
	column.add_child(UiFactory.label("Rivals", UiFactory.HEADING))
	for rival: Dictionary in GameState.rivals.rivals.values():
		_build_rival(column, rival)


func _build_overview(column: BoxContainer) -> void:
	var market: MarketOperations = _get_operations().market
	var antitrust: Dictionary = DataLoader.get_section("finance_rules", "antitrust")
	var row: BoxContainer = _add_row_card(column, GameState.holding.group_name, "Group valuation %s. Stakes in rivals are worth %s and pay a small dividend every quarter." % [
		UiFactory.money(market.get_valuation(GameState.HOLDING_ENTITY_ID)), UiFactory.money(market.get_portfolio_value())
	])
	row.add_child(UiFactory.label(UiFactory.money(GameState.holding.cash), &"CashLabel"))
	var risk_row: BoxContainer = _add_row_card(column, "Antitrust risk", "Every acquisition adds to it, and it fades by %d a month. From %d on your deals are blocked, from %d on the group is fined. A Chief Legal Officer keeps it lower." % [
		int(antitrust["monthly_decay"]), int(antitrust["watch_threshold"]), int(antitrust["investigation_threshold"])
	])
	risk_row.add_child(UiFactory.label(
		"%d / %d" % [roundi(market.antitrust_risk), int(antitrust["max_risk"])],
		UiFactory.HEADING if market.is_under_watch() else UiFactory.MUTED
	))


func _build_modes(column: BoxContainer) -> void:
	var market: MarketOperations = _get_operations().market
	column.add_child(UiFactory.label("After a takeover", UiFactory.HEADING))
	var buttons: HFlowContainer = HFlowContainer.new()
	column.add_child(buttons)
	var modes: Dictionary = market.get_modes()
	for mode_id: String in modes:
		var button: Button = _add_action(buttons, str(modes[mode_id]["label"]), _select_mode.bind(mode_id), true)
		button.toggle_mode = true
		button.set_pressed_no_signal(mode_id == _mode_id)
	_add_hint(column, str(modes[_mode_id]["description"]))


func _select_mode(mode_id: String) -> void:
	_mode_id = mode_id


func _build_rival(column: BoxContainer, rival: Dictionary) -> void:
	var market: MarketOperations = _get_operations().market
	var rival_id: String = rival["rival_id"]
	if not market.rival_ai.is_active(rival):
		GameArt.lead(_add_row_card(column, str(rival["name"]), "Acquired by your group."), GameArt.BRANDS, rival_id)
		return
	var ticker: String = rival["ticker"]
	var is_listed: bool = market.rival_ai.is_listed(rival)
	var details: String = "Private company. Worth about %s." % UiFactory.money(market.get_rival_market_cap(rival_id))
	if is_listed:
		details = "%s  $%.2f (%+.1f%% in a month). Market value %s." % [
			ticker, market.stock.get_price(ticker), market.stock.get_change_pct(ticker),
			UiFactory.money(market.get_rival_market_cap(rival_id))
		]
	var row: BoxContainer = _add_row_card(column, str(rival["name"]), details)
	GameArt.lead(row, GameArt.BRANDS, rival_id)
	var stake_pct: float = market.get_stake_pct(rival_id)
	if stake_pct > 0.0:
		row.add_child(UiFactory.label("You own %.1f%%" % stake_pct, &"CashLabel"))
	if not GameState.holding.is_chartered():
		return
	var buttons: HFlowContainer = HFlowContainer.new()
	row.get_parent().add_child(buttons)
	if is_listed:
		for pct: float in DataLoader.get_section("finance_rules", "mna")["stake_options_pct"]:
			_add_action(
				buttons, "Buy %d%% for %s" % [int(pct), UiFactory.money(market.get_stake_price(rival_id, pct))],
				market.buy_stake.bind(rival_id, pct), market.get_stake_blocker(rival_id, pct).is_empty()
			)
		_add_action(
			buttons, "Sell stake for %s" % UiFactory.money(market.get_stake_sale_value(rival_id)),
			market.sell_stake.bind(rival_id), stake_pct > 0.0
		)
	var friendly_blocker: String = market.get_acquisition_blocker(rival_id, false, _mode_id)
	_add_action(
		buttons, "Friendly offer %s" % UiFactory.money(market.get_acquisition_price(rival_id, false)),
		market.acquire.bind(rival_id, false, _mode_id), friendly_blocker.is_empty(), true
	)
	var hostile_blocker: String = market.get_acquisition_blocker(rival_id, true, _mode_id)
	if is_listed:
		_add_action(
			buttons, "Hostile bid %s" % UiFactory.money(market.get_acquisition_price(rival_id, true)),
			market.acquire.bind(rival_id, true, _mode_id), hostile_blocker.is_empty()
		)
	if not friendly_blocker.is_empty():
		_add_hint(row.get_parent(), "Friendly: %s%s" % [friendly_blocker, "  Hostile: %s" % hostile_blocker if is_listed else ""])
