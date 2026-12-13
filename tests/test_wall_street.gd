extends HeadlessTestCase
## Phase 4 core: valuations, funding rounds, listings, share actions, living rivals, stakes,
## acquisitions, antitrust and hostile raids.

const MINUTES_PER_DAY: int = 1440
const HOLDING: String = "holding"

var _session: GameSession
var _ops: CompanyOperations
var _market: MarketOperations


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 1)
	_ops = _session.operations
	_market = _ops.market
	_session.founder.personal_cash = 10000000.0


func test_valuation_follows_the_books() -> bool:
	_ops.found_company("Studio", "games", 500000.0)
	var studio: CompanyData = _ops.company
	var id: String = studio.company_id
	check_equal(_market.get_valuation(id), 600000.0, "Cash plus reputation")
	check_equal(_market.get_market_cap(id), 600000.0, "A private company is worth its books")
	check_equal(_market.get_owner_pct(id), 100.0, "The founder owns it all")
	studio.equity.trailing_revenue = [10000.0, 30000.0] as Array[float]
	var revenue_value: float = 20000.0 * 12.0 * _market.finance.get_multiple("games")
	check_equal(_market.get_valuation(id), 600000.0 + revenue_value, "Revenue is worth a multiple")
	studio.equity.trailing_revenue.clear()
	check(_ops.buy_floor("bldg_starter_loft", 0), "A floor is bought")
	check(_market.get_property_value(id) > 0.0, "Property counts")
	check_equal(_market.get_valuation(id), studio.cash + 100000.0 + _market.get_property_value(id), "And replaces the cash")
	studio.cash = -5000000.0
	check_equal(_market.get_valuation(id), 10000.0, "A valuation never falls below the minimum")
	_market.finance.record_month(studio.equity, {"product_income": 900.0, "rent": -500.0, "patent_royalties": 100.0})
	check_equal(studio.equity.trailing_revenue, [1000.0] as Array[float], "Only income is revenue")
	return true


func test_funding_rounds_dilute_and_bind() -> bool:
	_ops.found_company("Studio", "games", 500000.0)
	var studio: CompanyData = _ops.company
	var id: String = studio.company_id
	var offer: Dictionary = _market.get_round_offer(id)
	check_equal(offer["round"]["round_id"], "angel", "Angels come first")
	check_equal(offer["blocker"], "", "They like the company")
	_unlock("perk_pitch_master")
	var better: Dictionary = _market.get_round_offer(id)
	check(float(better["amount"]) > float(offer["amount"]), "Charisma raises the valuation")
	check(float(better["equity_pct"]) < float(offer["equity_pct"]), "And lowers the dilution")
	_session.founder.set_skill("negotiation", 80)
	check(float(_market.get_round_offer(id)["amount"]) > float(better["amount"]), "So does negotiation")
	offer = _market.get_round_offer(id)
	var cash: float = studio.cash
	check(_market.close_round(id), "The round closes")
	check_equal(studio.cash, cash + float(offer["amount"]), "The money arrives")
	check(is_equal_approx(_market.get_owner_pct(id), 100.0 - float(offer["equity_pct"])), "The founder is diluted")
	check_equal(studio.equity.rounds_closed, ["angel"] as Array[String], "The round is on record")
	check_equal(_market.get_holders(id)[1]["name"], "Halo Effect Angels", "The investor is on the cap table")
	check_equal(_session.founder.get_stat("funding_rounds"), 1.0, "It counts for the career")
	var seed_offer: Dictionary = _market.get_round_offer(id)
	check_equal(seed_offer["round"]["round_id"], "seed", "Seed is next")
	check(not str(seed_offer["blocker"]).is_empty() and not _market.close_round(id), "But wants more reputation")

	var owner_pct: float = _market.get_owner_pct(id)
	check_equal(studio.equity.covenants.size(), 1, "A covenant runs")
	studio.equity.covenants[0]["due_month"] = 0
	studio.cash = 1000.0
	SimulationClock.advance_minutes(30 * MINUTES_PER_DAY)
	check(studio.equity.covenants.is_empty(), "The covenant came due")
	check(is_equal_approx(_market.get_owner_pct(id), owner_pct - 2.0), "Breaking it costs shares")
	studio.equity.covenants.append({"round_id": "angel", "due_month": 0, "target_valuation": 1.0, "penalty_equity_pct": 2.0})
	var reputation: float = studio.reputation
	SimulationClock.advance_minutes(30 * MINUTES_PER_DAY)
	check(is_equal_approx(_market.get_owner_pct(id), owner_pct - 2.0), "Keeping it costs nothing")
	check(studio.reputation > reputation, "And earns respect")

	studio.cash = 5000000.0
	check(_market.buy_back(id, "angel", 100.0), "Investors can be bought out")
	check_equal(_market.get_owner_pct(id), 100.0, "The company is the founder's again")
	return true


func test_listing_and_share_actions() -> bool:
	_ops.found_company("Studio", "games", 500000.0)
	var studio: CompanyData = _ops.company
	var id: String = studio.company_id
	studio.cash = 6000000.0
	check(not _market.go_public(id, 20.0), "The exchange wants reputation")
	studio.reputation = 50.0
	check_equal(_market.get_ipo_blocker(id), "", "Now it is welcome")
	var updates: Array[String] = []
	var on_price: Callable = func(ticker: String, _price: float, _change: float) -> void: updates.append(ticker)
	EventBus.stock_price_updated.connect(on_price)
	var proceeds: float = _market.get_ipo_proceeds(id, 20.0)
	check(_market.go_public(id, 20.0), "The company is listed")
	check(studio.is_public and studio.ticker == "STUD", "With a ticker of its own")
	check_equal(_market.stock.get_price("STUD"), 20.0, "At the listing price")
	check_equal(studio.cash, 6000000.0 + proceeds, "The proceeds arrive")
	check(is_equal_approx(_market.get_owner_pct(id), 80.0), "The public owns a fifth")
	check(not _market.go_public(id, 10.0), "Only once")
	check(_market.get_round_offer(id).is_empty(), "Listed companies raise no more rounds")
	check(absf(_market.get_market_cap(id) / _market.get_valuation(id) - 1.0) < 0.08, "The market agrees with the books")
	SimulationClock.advance_minutes(2 * MINUTES_PER_DAY)
	EventBus.stock_price_updated.disconnect(on_price)
	check_equal(updates.count("STUD"), 3, "The price moves every day")
	check(updates.has("MCHD") and not updates.has("VLVX"), "Listed rivals trade, private ones do not")
	check(_market.stock.get_price("STUD") > 10.0, "The price stays near its value")

	var personal: float = _session.founder.personal_cash
	var tax: float = _ops.get_dividend_tax_pct() / 100.0
	check(_ops.withdraw(100000.0), "A dividend is paid")
	check(is_equal_approx(_session.founder.personal_cash, personal + 80000.0 * (1.0 - tax)), "The founder gets four fifths")
	check(studio.equity.sentiment > 0.0, "Shareholders like dividends")

	var cash: float = studio.cash
	check(_market.issue_shares(id, 10.0), "New shares are sold")
	check(studio.cash > cash and is_equal_approx(_market.get_owner_pct(id), 72.0), "They bring money and dilute")
	var shares: float = studio.equity.shares_outstanding
	check(_market.buy_back(id, "public", 10.0), "Shares are bought back")
	check(is_equal_approx(_market.get_owner_pct(id), 80.0), "Which concentrates ownership")
	check(studio.equity.shares_outstanding < shares, "And cancels the shares")
	check(not _market.buy_back(id, "founder", 10.0), "The founder's shares are not for sale")
	return true


func test_holding_stays_in_the_founders_hands() -> bool:
	_start_group(["games"])
	_ops.company.reputation = 60.0
	GameState.holding.cash = 50000000.0
	check(_market.go_public(HOLDING, 30.0), "The holding is listed")
	check(GameState.holding.is_public and _market.stock.is_listed(GameState.holding.ticker), "Under its ticker")
	var issues: int = 0
	while issues < 10 and _market.issue_shares(HOLDING, 10.0):
		issues += 1
	check_equal(issues, 3, "Shares can be issued three times")
	check(_market.get_owner_pct(HOLDING) >= 50.1, "Then the charter protects the founder")
	check(not _market.get_issue_blocker(HOLDING, 10.0).is_empty(), "And says so")
	var personal: float = _session.founder.personal_cash
	check(_ops.group.withdraw(1000000.0), "The holding pays a dividend")
	var expected: float = 1000000.0 * _market.get_owner_share(HOLDING) * (1.0 - _ops.get_dividend_tax_pct() / 100.0)
	check(is_equal_approx(_session.founder.personal_cash, personal + expected), "The public takes its part")
	return true


func test_earnings_move_the_sentiment() -> bool:
	var equity: EquityData = EquityData.new()
	equity.quarter_revenue = 1000.0
	var first: Dictionary = _market.finance.close_quarter(equity)
	check(not bool(first["has_comparison"]) and equity.sentiment == 0.0, "The first quarter has no expectations")
	equity.quarter_revenue = 2000.0
	var beat: Dictionary = _market.finance.close_quarter(equity)
	check(float(beat["surprise_pct"]) > 0.0 and equity.sentiment > 0.0, "A beat lifts the stock")
	equity.quarter_revenue = 100.0
	var mood: float = equity.sentiment
	_market.finance.close_quarter(equity)
	check(equity.sentiment < mood, "A miss sinks it")
	_market.finance.decay_sentiment(equity)
	check(absf(equity.sentiment) < 0.25, "Moods fade")
	return true


func test_rivals_live_on_the_exchange() -> bool:
	var rival: Dictionary = _market.rival_ai.get_rival("ubihard")
	check_equal(_market.stock.get_price("UBHD"), 50.0, "Rivals start at the listing price")
	check(not _market.stock.is_listed("VLVX"), "Private rivals are not listed")
	var value: float = _market.rival_ai.get_valuation(rival)
	_market.rival_ai.react_to_launch({"rival_id": "ubihard", "score": 95.0}, false)
	check(_market.rival_ai.get_valuation(rival) > value, "A hit raises the valuation")
	value = _market.rival_ai.get_valuation(rival)
	_market.rival_ai.react_to_launch({"rival_id": "ubihard", "score": 76.0}, true)
	check(_market.rival_ai.get_valuation(rival) < value, "Being outscored in the launch month costs")

	_ops.found_company("Studio", "games", 500000.0)
	var product: ProjectData = _launch(_ops.company)
	var clock: WorldClockState = GameState.world_clock
	value = _market.rival_ai.get_valuation(rival)
	var entry: Dictionary = {
		"rival_id": "ubihard", "vertical": "games", "score": product.launch_score - 1.0, "month": clock.month, "year": clock.year,
	}
	_market.on_rival_launch(entry)
	var beaten: float = _market.rival_ai.get_valuation(rival)
	rival["valuation"] = value
	entry["month"] = clock.month % 12 + 1
	_market.on_rival_launch(entry)
	check(beaten < _market.rival_ai.get_valuation(rival), "The calendar decides who collides")
	SimulationClock.advance_minutes(30 * MINUTES_PER_DAY)
	check(absf(_market.stock.get_change_pct("PEAR")) > 0.0, "Prices have a history")
	return true


func test_stakes_in_rivals() -> bool:
	check(not _market.get_stake_blocker("ubihard", 1.0).is_empty(), "Only groups invest")
	_start_group(["games"])
	GameState.holding.cash = 2000000000.0
	var price: float = _market.get_stake_price("ubihard", 10.0)
	check(_market.buy_stake("ubihard", 10.0), "A stake is bought")
	check(is_equal_approx(_market.get_stake_pct("ubihard"), 10.0), "Ten percent")
	check_equal(GameState.holding.cash, 2000000000.0 - price, "The holding pays")
	check(_market.get_stake_price("ubihard", 10.0) > price, "The next shares cost more")
	check(is_equal_approx(_market.get_portfolio_value(), _market.get_stake_value("ubihard")), "The portfolio counts it")
	for _step: int in 3:
		check(_market.buy_stake("ubihard", 10.0), "More shares")
	check(not _market.buy_stake("ubihard", 10.0), "A minority stake ends at 49%")
	check(not _market.buy_stake("valvix", 1.0), "Private companies sell no shares")
	_market.tick_month(4)
	check(float(GameState.holding.month_ledger.get("investment_income", 0.0)) > 0.0, "Stakes pay a quarterly dividend")
	var cash: float = GameState.holding.cash
	check(_market.sell_stake("ubihard"), "The stake is sold")
	check(GameState.holding.cash > cash and _market.get_stake_pct("ubihard") == 0.0, "For cash")
	return true


func test_friendly_acquisition_as_subsidiary() -> bool:
	_start_group(["games"])
	GameState.rivals.launched_rival_products.append({
		"rival_id": "ubihard", "studio": "UbiHard Entertainment", "name": "Far Cough", "vertical": "games",
		"year": 2026, "month": 1, "day": 1, "hype": 50.0, "score": 80.0, "sales": 10.0,
	})
	GameState.holding.cash = 1000000.0
	check(_market.get_acquisition_blocker("pear_inc", false, MarketOperations.MODE_SUBSIDIARY).contains("board"), "Giants ignore small groups")
	GameState.holding.cash = 5000000000.0
	var price: float = _market.get_acquisition_price("ubihard", false)
	_session.founder.set_skill("negotiation", 90)
	GameState.world_clock.npc_trust["npc_uma_hard"] = 80
	check(_market.get_acquisition_price("ubihard", false) < price, "Negotiation and the trust of their CEO lower the premium")
	price = _market.get_acquisition_price("ubihard", false)
	check(_market.acquire("ubihard", false, MarketOperations.MODE_SUBSIDIARY), "The deal closes")
	check_equal(GameState.holding.cash, 5000000000.0 - price, "The holding pays")
	check_equal(GameState.holding.companies.size(), 2, "A new subsidiary")
	var adopted: CompanyData = GameState.holding.companies[1]
	check_equal(adopted.company_name, "UbiHard Entertainment", "Under its old name")
	check(adopted.cash > 0.0 and adopted.vertical_id == "games", "With cash and its trade")
	check_equal(adopted.launched_products.size(), 1, "Its catalog comes along")
	check_equal(adopted.launched_products[0].project_name, "Far Cough", "By name")
	check(not _market.rival_ai.is_active(_market.rival_ai.get_rival("ubihard")), "The rival is gone")
	check(not _market.stock.is_listed("UBHD"), "And delisted")
	check(_market.antitrust_risk > 0.0, "Regulators noticed")
	check(not _market.acquire("ubihard", false, MarketOperations.MODE_SUBSIDIARY), "It cannot be bought twice")
	SimulationClock.advance_minutes(45 * MINUTES_PER_DAY)
	for entry: Dictionary in GameState.rivals.upcoming_launches + GameState.rivals.launched_rival_products:
		check(entry["rival_id"] != "ubihard", "It launches nothing anymore")
	check(adopted.launched_products[0].revenue_total > 0.0, "The catalog sells for the group")
	check_equal(_session.founder.get_stat("rivals_acquired"), 1.0, "It counts for the career")
	return true


func test_absorbing_closing_and_antitrust() -> bool:
	_start_group(["games"])
	var studio: CompanyData = _ops.company
	GameState.holding.cash = 5000000000.0
	GameState.rivals.patents["game_ray_tracing"] = "fromsteel"
	var points: float = studio.research_points
	var reputation: float = studio.reputation
	check(_market.acquire("fromsteel", false, MarketOperations.MODE_ABSORB), "A studio is absorbed")
	check_equal(GameState.holding.companies.size(), 1, "No new company")
	check(studio.research_points > points and studio.reputation > reputation, "Its research and fame move in")
	check(not GameState.rivals.patents.has("game_ray_tracing"), "Its patents are free")
	var cash: float = GameState.holding.cash
	var price: float = _market.get_acquisition_price("openmind", false)
	check(
		_market.get_antitrust_gain("openmind", false, MarketOperations.MODE_SHUT_DOWN)
		> _market.get_antitrust_gain("openmind", false, MarketOperations.MODE_SUBSIDIARY), "Closing rivals is the riskiest"
	)
	check(_market.acquire("openmind", false, MarketOperations.MODE_SHUT_DOWN), "A lab is closed")
	check(GameState.holding.cash > cash - price, "Its assets are sold")
	check(_market.is_under_watch(), "The antitrust office is watching")
	check(_market.get_acquisition_blocker("rockstone", false, MarketOperations.MODE_ABSORB).contains("antitrust"), "And blocks the next deal")
	_market.antitrust_risk = 80.0
	cash = GameState.holding.cash
	_market.tick_month(2)
	check(GameState.holding.cash < cash, "Too much risk ends in a fine")
	check_equal(_market.antitrust_risk, 40.0, "After which things calm down")
	_market.tick_month(3)
	check_equal(_market.antitrust_risk, 38.0, "And the risk fades")
	return true


func test_hostile_takeover_needs_a_stake() -> bool:
	_start_group(["games"])
	GameState.holding.cash = 5000000000.0
	var mode: String = MarketOperations.MODE_SHUT_DOWN
	check(_market.get_acquisition_blocker("ubihard", true, mode).contains("stake"), "No stake, no bid")
	check(not _market.get_acquisition_blocker("valvix", true, mode).is_empty(), "Private companies cannot be raided")
	for _step: int in 3:
		_market.buy_stake("ubihard", 10.0)
	check_equal(_market.get_acquisition_blocker("ubihard", true, mode), "", "Thirty percent is enough")
	check(_market.get_acquisition_price("ubihard", true) > _market.get_acquisition_price("ubihard", false) * 0.99, "Hostile costs more")
	check(_market.get_antitrust_gain("ubihard", true, mode) > _market.get_antitrust_gain("ubihard", false, mode), "And worries regulators more")
	var reputation: float = _ops.company.reputation
	check(_market.acquire("ubihard", true, mode), "The bid succeeds")
	check(_ops.company.reputation < reputation, "The industry does not like it")
	check(_market.get_stake_pct("ubihard") == 0.0, "The stake became the company")
	return true


func test_raiders_take_weakly_held_companies() -> bool:
	_ops.found_company("Studio", "games", 500000.0)
	var studio: CompanyData = _ops.company
	var id: String = studio.company_id
	studio.cash = 6000000.0
	studio.reputation = 50.0
	_market.go_public(id, 30.0)
	_tick_months(12)
	check_equal(_market.get_raider_id(id), "", "A founder in control is safe")
	while _market.get_owner_pct(id) >= _market.get_control_pct():
		check(_market.issue_shares(id, 10.0), "Shares are issued")
	for _month: int in 60:
		if _market.get_raider_id(id).is_empty():
			_tick_months(1)
	check_equal(_market.get_raider_id(id), "ubihard", "The boldest rival of the trade attacks")
	check(_market.get_owner_pct(id) > _market.finance.get_pct(studio.cap_table, "ubihard"), "It starts small")
	check(_market.adopt_poison_pill(id), "A poison pill is adopted")
	check_equal(_market.get_raider_id(id), "", "The raider is out")
	_tick_months(12)
	check_equal(_market.get_raider_id(id), "", "And stays out while the pill works")
	studio.equity.pill_until_month = EquityData.NO_PILL
	var personal: float = _session.founder.personal_cash
	_tick_months(200)
	check(GameState.holding.companies.is_empty(), "Without defense the company is taken over")
	check(_session.founder.personal_cash > personal, "The founder is paid for the shares")
	check(not _market.stock.is_listed("STUD"), "The ticker is gone")
	return true


func test_market_survives_saving() -> bool:
	_start_group(["games"])
	GameState.holding.cash = 500000000.0
	_market.buy_stake("ubihard", 5.0)
	_market.close_round(_ops.company.company_id)
	_market.antitrust_risk = 12.0
	SimulationClock.advance_minutes(3 * MINUTES_PER_DAY)
	var state: Dictionary = _session.capture_state()
	var saved: String = _snapshot(state)
	SimulationClock.advance_minutes(40 * MINUTES_PER_DAY)
	var expected: String = _snapshot(GameSession.current.capture_state())
	var restored: GameSession = GameSession.restore_state(state)
	check(_snapshot(restored.capture_state()) == saved, "The loaded market equals the saved one")
	var market: MarketOperations = restored.operations.market
	check_equal(market.antitrust_risk, 12.0, "Antitrust risk is kept")
	check(is_equal_approx(market.get_stake_pct("ubihard"), 5.0), "So are stakes")
	check_equal(restored.operations.company.equity.rounds_closed, ["angel"] as Array[String], "And funding rounds")
	SimulationClock.advance_minutes(40 * MINUTES_PER_DAY)
	check(_snapshot(restored.capture_state()) == expected, "Both markets have the same future")
	return true


func test_pages_build_in_every_state() -> bool:
	_ops.found_company("Studio", "games", 500000.0)
	check(_build_page(FinanceTab.new()) > 2, "Finance page of a private company")
	check(_build_page(MarketTab.new()) > 2, "Market page without a group")
	_start_group(["saas"])
	var studio: CompanyData = GameState.holding.companies[0]
	studio.cash = 6000000.0
	studio.reputation = 50.0
	GameState.holding.cash = 500000000.0
	_market.close_round(studio.company_id)
	_market.go_public(studio.company_id, 30.0)
	_market.go_public(HOLDING, 20.0)
	_market.finance.move_stake(studio.cap_table, "public", "ubihard", 4.0)
	_market.buy_stake("macrohard", 5.0)
	_market.acquire("fromsteel", false, MarketOperations.MODE_SHUT_DOWN)
	_ops.manage_company(studio.company_id)
	check(_build_page(FinanceTab.new()) > 8, "Finance page of listed companies under attack")
	check(_build_page(MarketTab.new()) > 12, "Market page of a group with stakes")
	return true


func test_finance_catalog_is_consistent() -> bool:
	var npc_ids: Array[String] = []
	for npc: Dictionary in DataLoader.get_entries("npcs", "npcs"):
		npc_ids.append(str(npc["npc_id"]))
	check(npc_ids.has(str(DataLoader.get_section("finance_rules", "funding")["investor_npc_id"])), "The investor scout exists")
	var tickers: Array[String] = []
	for rival: Dictionary in DataLoader.get_entries("rivals", "rivals"):
		check(not rival.has("ceo_npc_id") or npc_ids.has(str(rival["ceo_npc_id"])), "CEO of %s exists" % rival["rival_id"])
		check(not tickers.has(str(rival["ticker"])), "Ticker %s is unique" % rival["ticker"])
		tickers.append(str(rival["ticker"]))
	var modes: Dictionary = _market.get_modes()
	for mode_id: String in [MarketOperations.MODE_SUBSIDIARY, MarketOperations.MODE_ABSORB, MarketOperations.MODE_SHUT_DOWN]:
		check(modes.has(mode_id), "Mode %s has rules" % mode_id)
	check(modes.has(_market.get_default_mode_id()), "The default mode exists")
	var last_valuation: float = 0.0
	for funding_round: Dictionary in _market.finance.get_rounds():
		check(float(funding_round["min_valuation"]) > last_valuation, "Round %s asks for more than the one before" % funding_round["round_id"])
		last_valuation = float(funding_round["min_valuation"])
	return true


func _unlock(perk_id: String) -> void:
	for node: Dictionary in _session.research.get_player_nodes():
		if node["id"] == perk_id:
			for prerequisite: String in node["prereq"]:
				_unlock(prerequisite)
			_session.founder.perk_points += int(node["cost"])
			_session.unlock_perk(perk_id)


func _start_group(verticals: Array[String]) -> void:
	for node: Dictionary in _session.research.get_player_nodes():
		_unlock(str(node["id"]))
	for vertical_id: String in verticals:
		check(_ops.found_company("Company %s" % vertical_id, vertical_id, 500000.0), "Found %s" % vertical_id)
	check(_ops.group.charter_holding("Paper Group"), "Charter")


func _launch(target: CompanyData) -> ProjectData:
	var project: ProjectData = _ops.projects.start_project(target, _ops.projects.create_draft(target.vertical_id))
	project.stage = ProjectData.Stage.POLISH
	project.done_hours = project.effort_hours
	project.weighted_quality = project.effort_hours * 40.0
	check(_ops.launch_project(project.project_id, target), "%s launches" % target.company_name)
	return project


## Builds a Company OS page and returns how many rows it shows.
func _build_page(tab: CompanyOsTab) -> int:
	var column: BoxContainer = VBoxContainer.new()
	tab.refresh = func() -> void: pass
	tab.build(column)
	var count: int = column.get_child_count()
	column.free()
	return count


## Closes months for the market only, which is much faster than simulating them.
func _tick_months(count: int) -> void:
	for _month: int in count:
		_market.tick_month(2)


func _snapshot(state: Dictionary) -> String:
	return JSON.stringify(JSON.from_native(state), "", true, true)
