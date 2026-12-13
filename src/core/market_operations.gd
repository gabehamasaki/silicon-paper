class_name MarketOperations
extends RefCounted
## Runs the capital markets for the founder: valuations, funding rounds, listings, share actions,
## stakes in rivals, acquisitions and the antitrust office. An entity id names a company of the
## group or the holding itself.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["antitrust_risk"]

const FULL_PCT: float = 100.0
const BILLION: float = 1000000000.0
const TICKER_LENGTH: int = 4
const TICKER_SUFFIXES: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const MODE_SUBSIDIARY: String = "subsidiary"
const MODE_ABSORB: String = "absorb"
const MODE_SHUT_DOWN: String = "shut_down"

var finance: FinanceEngine
var stock: StockMarketEngine
var rival_ai: RivalAIEngine
## How closely regulators watch the group, from zero to the maximum of data/finance_rules.json.
var antitrust_risk: float = 0.0

var _session: GameSession
var _operations: CompanyOperations
var _rules: Dictionary
var _public_id: String = ""
var _months_per_quarter: int = 3


func _init(session: GameSession, operations: CompanyOperations, random_seed: int) -> void:
	_session = session
	_operations = operations
	_rules = DataLoader.get_catalog("finance_rules")
	_public_id = str(_rules["holder_ids"]["public"])
	var clock_config: Dictionary = DataLoader.get_section("simulation_config", "clock")
	_months_per_quarter = int(clock_config["months_per_quarter"])
	finance = FinanceEngine.new(
		_rules, DataLoader.get_entries("verticals", "verticals"),
		str(DataLoader.get_section("company_rules", "founding")["founder_holder_id"]), int(clock_config["months_per_year"])
	)
	stock = StockMarketEngine.new(GameState.stock_market, _rules["market"], random_seed + 9)
	rival_ai = RivalAIEngine.new(GameState.rivals, _rules["rival_ai"], _rules["takeover"], random_seed + 10)
	sync_listings()


# --- Entities ----------------------------------------------------------------------------------


## Every company, and the holding once it is chartered.
func get_entity_ids() -> Array[String]:
	var ids: Array[String] = []
	for company: CompanyData in GameState.holding.companies:
		ids.append(company.company_id)
	if GameState.holding.is_chartered():
		ids.append(GameState.HOLDING_ENTITY_ID)
	return ids


func has_entity(entity_id: String) -> bool:
	return get_entity_ids().has(entity_id)


func get_equity(entity_id: String) -> EquityData:
	if _is_holding(entity_id):
		return GameState.holding.equity
	var company: CompanyData = GameState.holding.get_company(entity_id)
	return company.equity if company != null else null


func get_cap_table(entity_id: String) -> Dictionary:
	if _is_holding(entity_id):
		return GameState.holding.cap_table
	var company: CompanyData = GameState.holding.get_company(entity_id)
	return company.cap_table if company != null else {}


func is_public(entity_id: String) -> bool:
	if _is_holding(entity_id):
		return GameState.holding.is_public
	var company: CompanyData = GameState.holding.get_company(entity_id)
	return company != null and company.is_public


func get_ticker(entity_id: String) -> String:
	if _is_holding(entity_id):
		return GameState.holding.ticker
	var company: CompanyData = GameState.holding.get_company(entity_id)
	return company.ticker if company != null else ""


## The holding is as famous as its best company.
func get_reputation(entity_id: String) -> float:
	var company: CompanyData = GameState.holding.get_company(entity_id)
	if company != null:
		return company.reputation
	var best: float = 0.0
	for owned: CompanyData in GameState.holding.companies:
		best = maxf(best, owned.reputation)
	return best


## The founder's stake in percent.
func get_owner_pct(entity_id: String) -> float:
	return finance.get_owner_pct(get_cap_table(entity_id))


## The founder's stake as a share of one. Dividends are split by it.
func get_owner_share(entity_id: String) -> float:
	return get_owner_pct(entity_id) / FULL_PCT


## Everybody on the cap table, the founder first. Entries: { "holder_id", "name", "pct" }.
func get_holders(entity_id: String) -> Array[Dictionary]:
	var holders: Array[Dictionary] = [
		{"holder_id": finance.get_founder_id(), "name": get_holder_name(finance.get_founder_id()), "pct": get_owner_pct(entity_id)}
	]
	var cap_table: Dictionary = get_cap_table(entity_id)
	for holder_id: String in cap_table:
		if holder_id != finance.get_founder_id():
			holders.append({"holder_id": holder_id, "name": get_holder_name(holder_id), "pct": float(cap_table[holder_id])})
	return holders


func get_holder_name(holder_id: String) -> String:
	var labels: Dictionary = _rules["holder_labels"]
	if labels.has(holder_id):
		return str(labels[holder_id])
	var funding_round: Dictionary = finance.get_round(holder_id)
	if not funding_round.is_empty():
		return str(funding_round["investor"])
	var rival: Dictionary = rival_ai.get_rival(holder_id)
	return str(rival["name"]) if not rival.is_empty() else holder_id


# --- Valuation ---------------------------------------------------------------------------------


## Resale value of the floors an entity owns.
func get_property_value(entity_id: String) -> float:
	var total: float = 0.0
	for building: BuildingData in GameState.real_estate.buildings.values():
		for slot: FloorSlot in building.floors:
			if slot.owner_id == entity_id:
				total += _operations.real_estate.get_resale_value(building.building_id)
	return total


## What the books say an entity is worth.
func get_valuation(entity_id: String) -> float:
	if not _is_holding(entity_id):
		var company: CompanyData = GameState.holding.get_company(entity_id)
		return finance.get_company_valuation(company, get_property_value(entity_id)) if company != null else 0.0
	var holdings_value: float = get_portfolio_value()
	for company: CompanyData in GameState.holding.companies:
		holdings_value += get_market_cap(company.company_id) * get_owner_share(company.company_id)
	return finance.get_holding_valuation(GameState.holding, get_property_value(entity_id), holdings_value)


## What the market pays for a listed entity. Equals the valuation while it is private.
func get_market_cap(entity_id: String) -> float:
	var ticker: String = get_ticker(entity_id)
	if is_public(entity_id) and stock.is_listed(ticker):
		return stock.get_price(ticker) * get_equity(entity_id).shares_outstanding
	return get_valuation(entity_id)


## Worth of the founder's own stake.
func get_owner_value(entity_id: String) -> float:
	return get_market_cap(entity_id) * get_owner_share(entity_id)


# --- Funding rounds ----------------------------------------------------------------------------


## What the next investor offers, or an empty dictionary when nobody does. Keys: round,
## valuation, amount, equity_pct, covenant and blocker.
func get_round_offer(entity_id: String) -> Dictionary:
	var equity: EquityData = get_equity(entity_id)
	if equity == null or is_public(entity_id):
		return {}
	var funding_round: Dictionary = finance.get_next_round(equity)
	if funding_round.is_empty():
		return {}
	var config: Dictionary = _rules["funding"]
	var valuation: float = get_valuation(entity_id)
	var negotiated: float = finance.get_negotiated_valuation(
		valuation, _get_negotiation(), _session.get_trust(str(config["investor_npc_id"]))
	)
	var nominal_pct: float = float(funding_round["equity_pct"])
	var amount: float = roundf(finance.get_issue_proceeds(negotiated, nominal_pct))
	var equity_pct: float = nominal_pct * _session.effects.get_multiplier(str(config["dilution_effect_id"]))
	var blocker: String = finance.get_round_blocker(funding_round, valuation, get_reputation(entity_id))
	if blocker.is_empty():
		blocker = _get_control_blocker(entity_id, get_owner_pct(entity_id) * (FULL_PCT - equity_pct) / FULL_PCT)
	return {
		"round": funding_round, "valuation": negotiated, "amount": amount, "equity_pct": equity_pct,
		"covenant": finance.create_covenant(funding_round, negotiated + amount, _operations.group.get_month_index()),
		"blocker": blocker,
	}


## Takes the money of the next investor and gives up the equity.
func close_round(entity_id: String) -> bool:
	var offer: Dictionary = get_round_offer(entity_id)
	if offer.is_empty() or not str(offer["blocker"]).is_empty():
		return false
	var funding_round: Dictionary = offer["round"]
	var equity: EquityData = get_equity(entity_id)
	finance.add_holder(get_cap_table(entity_id), str(funding_round["round_id"]), float(offer["equity_pct"]))
	equity.rounds_closed.append(str(funding_round["round_id"]))
	equity.covenants.append(offer["covenant"])
	_operations.move_cash(entity_id, float(offer["amount"]), "funding_round")
	_session.post_alert(
		GameSession.SEVERITY_SUCCESS, "%s round closed" % funding_round["label"],
		"%s wires $%d to %s." % [funding_round["investor"], int(offer["amount"]), _operations.get_entity_name(entity_id)]
	)
	_session.record_stat("funding_rounds", 1.0)
	return true


# --- Listing -----------------------------------------------------------------------------------


func get_exchange_name() -> String:
	return str(_rules["ipo"]["exchange_name"])


## Returns why the entity cannot be listed, or an empty string when it can.
func get_ipo_blocker(entity_id: String) -> String:
	if not has_entity(entity_id):
		return "Found a company first."
	if is_public(entity_id):
		return "Already listed."
	return finance.get_ipo_blocker(get_valuation(entity_id), get_reputation(entity_id))


## Returns why this much cannot be sold to the public, or an empty string.
func get_float_blocker(entity_id: String, float_pct: float) -> String:
	return _get_control_blocker(entity_id, get_owner_pct(entity_id) * (FULL_PCT - float_pct) / FULL_PCT)


## What a listing raises after the fee of the banks.
func get_ipo_proceeds(entity_id: String, float_pct: float) -> float:
	var gross: float = finance.get_issue_proceeds(get_valuation(entity_id), float_pct)
	return roundf(gross * (1.0 - float(_rules["ipo"]["fee_pct"]) / FULL_PCT))


## Lists the entity and sells new shares to the public.
func go_public(entity_id: String, float_pct: float) -> bool:
	if not get_ipo_blocker(entity_id).is_empty() or not get_float_blocker(entity_id, float_pct).is_empty():
		return false
	if float_pct <= 0.0 or float_pct >= FULL_PCT:
		return false
	var config: Dictionary = _rules["ipo"]
	var price: float = float(config["listing_price"])
	var proceeds: float = get_ipo_proceeds(entity_id, float_pct)
	var ticker: String = _create_ticker(entity_id)
	get_equity(entity_id).shares_outstanding = get_valuation(entity_id) / price / (1.0 - float_pct / FULL_PCT)
	finance.add_holder(get_cap_table(entity_id), _public_id, float_pct)
	if _is_holding(entity_id):
		GameState.holding.is_public = true
		GameState.holding.ticker = ticker
	else:
		var company: CompanyData = GameState.holding.get_company(entity_id)
		company.is_public = true
		company.ticker = ticker
		_operations.change_reputation(float(config["reputation_bonus"]), company)
	stock.list(ticker, price)
	_operations.move_cash(entity_id, proceeds, "ipo_proceeds")
	EventBus.stock_price_updated.emit(ticker, price, 0.0)
	_session.post_alert(
		GameSession.SEVERITY_SUCCESS, "%s rings the bell" % ticker,
		"%s is listed on %s and raised $%d." % [_operations.get_entity_name(entity_id), config["exchange_name"], int(proceeds)]
	)
	_session.record_stat("ipos_done", 1.0)
	return true


# --- Share actions -----------------------------------------------------------------------------


## Returns why new shares cannot be sold, or an empty string when they can.
func get_issue_blocker(entity_id: String, pct: float) -> String:
	if not is_public(entity_id):
		return "Only listed companies issue shares."
	return _get_control_blocker(entity_id, get_owner_pct(entity_id) * (FULL_PCT - pct) / FULL_PCT)


func get_issue_proceeds(entity_id: String, pct: float) -> float:
	var gross: float = finance.get_issue_proceeds(get_market_cap(entity_id), pct)
	return roundf(gross * (1.0 - float(_rules["shares"]["issue_discount_pct"]) / FULL_PCT))


## Sells new shares to the public a little below the market price.
func issue_shares(entity_id: String, pct: float) -> bool:
	if pct <= 0.0 or pct >= FULL_PCT or not get_issue_blocker(entity_id, pct).is_empty():
		return false
	var proceeds: float = get_issue_proceeds(entity_id, pct)
	var equity: EquityData = get_equity(entity_id)
	equity.shares_outstanding /= 1.0 - pct / FULL_PCT
	finance.add_holder(get_cap_table(entity_id), _public_id, pct)
	finance.change_sentiment(equity, pct * float(_rules["shares"]["issue_sentiment_per_pct"]))
	_operations.move_cash(entity_id, proceeds, "share_issue")
	return true


## Cost of buying a stake back from another shareholder, premium included.
func get_buyback_cost(entity_id: String, holder_id: String, pct: float) -> float:
	var stake: float = minf(pct, finance.get_pct(get_cap_table(entity_id), holder_id))
	return roundf(get_market_cap(entity_id) * stake / FULL_PCT * (1.0 + float(_rules["shares"]["buyback_premium_pct"]) / FULL_PCT))


func can_buy_back(entity_id: String, holder_id: String, pct: float) -> bool:
	if holder_id == finance.get_founder_id() or finance.get_pct(get_cap_table(entity_id), holder_id) <= 0.0:
		return false
	return pct > 0.0 and _operations.get_entity_cash(entity_id) >= get_buyback_cost(entity_id, holder_id, pct)


## The entity buys its own shares and cancels them, so everybody who stays owns more.
func buy_back(entity_id: String, holder_id: String, pct: float) -> bool:
	if not can_buy_back(entity_id, holder_id, pct):
		return false
	var cost: float = get_buyback_cost(entity_id, holder_id, pct)
	var equity: EquityData = get_equity(entity_id)
	var cap_table: Dictionary = get_cap_table(entity_id)
	var removed: float = finance.remove_stake(cap_table, holder_id, pct)
	if removed <= 0.0:
		return false
	_operations.move_cash(entity_id, -cost, "share_buyback")
	if is_public(entity_id):
		equity.shares_outstanding *= 1.0 - removed / FULL_PCT
		finance.change_sentiment(equity, removed * float(_rules["shares"]["buyback_sentiment_per_pct"]))
	if not cap_table.has(holder_id):
		for covenant: Dictionary in equity.covenants.duplicate():
			if covenant["round_id"] == holder_id:
				equity.covenants.erase(covenant)
	return true


## Shareholders like dividends. Called whenever an entity pays one.
func on_dividend_paid(entity_id: String, amount: float) -> void:
	if not is_public(entity_id):
		return
	var market_cap: float = get_market_cap(entity_id)
	if market_cap > 0.0:
		var yield_pct: float = amount / market_cap * FULL_PCT
		finance.change_sentiment(get_equity(entity_id), yield_pct * float(_rules["shares"]["dividend_sentiment_per_yield_pct"]))


# --- Defense against raiders -------------------------------------------------------------------


func get_control_pct() -> float:
	return float(_rules["takeover"]["control_pct"])


## The rival that is buying up an entity, or an empty string.
func get_raider_id(entity_id: String) -> String:
	for holder_id: String in get_cap_table(entity_id):
		if GameState.rivals.rivals.has(holder_id):
			return holder_id
	return ""


func has_poison_pill(entity_id: String) -> bool:
	var equity: EquityData = get_equity(entity_id)
	return equity != null and equity.pill_until_month > _operations.group.get_month_index()


func get_pill_cost(entity_id: String) -> float:
	return roundf(get_market_cap(entity_id) * float(_rules["takeover"]["poison_pill_cost_pct"]) / FULL_PCT)


func can_adopt_poison_pill(entity_id: String) -> bool:
	if get_raider_id(entity_id).is_empty() or has_poison_pill(entity_id):
		return false
	return _operations.get_entity_cash(entity_id) >= get_pill_cost(entity_id)


## Floods the raider out: its shares go back to the public, and nobody tries again for a while.
func adopt_poison_pill(entity_id: String) -> bool:
	if not can_adopt_poison_pill(entity_id):
		return false
	var raider_id: String = get_raider_id(entity_id)
	_operations.move_cash(entity_id, -get_pill_cost(entity_id), "poison_pill")
	finance.move_stake(get_cap_table(entity_id), raider_id, _public_id, FULL_PCT)
	get_equity(entity_id).pill_until_month = (
		_operations.group.get_month_index() + int(_rules["takeover"]["poison_pill_months"])
	)
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "Poison pill adopted", "%s gives up." % get_holder_name(raider_id))
	return true


# --- Stakes in rivals --------------------------------------------------------------------------


## What the market pays for a whole rival. Private ones go by their books.
func get_rival_market_cap(rival_id: String) -> float:
	var rival: Dictionary = rival_ai.get_rival(rival_id)
	if rival.is_empty():
		return 0.0
	if rival_ai.is_listed(rival) and stock.is_listed(str(rival["ticker"])):
		return stock.get_price(str(rival["ticker"])) * float(rival["shares_outstanding"])
	return rival_ai.get_valuation(rival)


## The group's stake in a rival, in percent.
func get_stake_pct(rival_id: String) -> float:
	var rival: Dictionary = rival_ai.get_rival(rival_id)
	if rival.is_empty():
		return 0.0
	return stock.get_shares(str(rival["ticker"])) / float(rival["shares_outstanding"]) * FULL_PCT


func get_stake_value(rival_id: String) -> float:
	return get_rival_market_cap(rival_id) * get_stake_pct(rival_id) / FULL_PCT


## Worth of every stake the group holds in rivals.
func get_portfolio_value() -> float:
	var total: float = 0.0
	for rival: Dictionary in rival_ai.get_active_rivals():
		total += get_stake_value(str(rival["rival_id"]))
	return total


## Buying moves the price: the more the group already owns, the more the rest costs.
func get_stake_price(rival_id: String, pct: float) -> float:
	var impact_pct: float = (get_stake_pct(rival_id) + pct) * float(_rules["mna"]["stake_premium_pct_per_owned_pct"])
	return roundf(get_rival_market_cap(rival_id) * pct / FULL_PCT * (1.0 + impact_pct / FULL_PCT))


## Returns why the stake cannot be bought, or an empty string when it can.
func get_stake_blocker(rival_id: String, pct: float) -> String:
	var rival: Dictionary = rival_ai.get_rival(rival_id)
	if not GameState.holding.is_chartered():
		return "Only a group invests in rivals. Found one first."
	if not rival_ai.is_active(rival):
		return "This company is gone."
	if not rival_ai.is_listed(rival):
		return "%s is private. Its shares are not for sale." % rival["name"]
	if get_stake_pct(rival_id) + pct > float(_rules["mna"]["max_minority_pct"]):
		return "More than %d%% takes a takeover bid." % int(_rules["mna"]["max_minority_pct"])
	if GameState.holding.cash < get_stake_price(rival_id, pct):
		return "The holding needs $%d." % int(get_stake_price(rival_id, pct))
	return ""


func buy_stake(rival_id: String, pct: float) -> bool:
	if pct <= 0.0 or not get_stake_blocker(rival_id, pct).is_empty():
		return false
	var rival: Dictionary = rival_ai.get_rival(rival_id)
	_operations.move_cash(GameState.HOLDING_ENTITY_ID, -get_stake_price(rival_id, pct), "stake_purchase")
	stock.change_shares(str(rival["ticker"]), float(rival["shares_outstanding"]) * pct / FULL_PCT)
	return true


func get_stake_sale_value(rival_id: String) -> float:
	return roundf(get_stake_value(rival_id) * (1.0 - float(_rules["mna"]["sell_discount_pct"]) / FULL_PCT))


## Sells the whole stake at the market price.
func sell_stake(rival_id: String) -> bool:
	var rival: Dictionary = rival_ai.get_rival(rival_id)
	if rival.is_empty() or get_stake_pct(rival_id) <= 0.0 or not GameState.holding.is_chartered():
		return false
	_operations.move_cash(GameState.HOLDING_ENTITY_ID, get_stake_sale_value(rival_id), "stake_sale")
	stock.change_shares(str(rival["ticker"]), -stock.get_shares(str(rival["ticker"])))
	return true


# --- Acquisitions ------------------------------------------------------------------------------


## Maps a mode id to its rules: what happens to a rival once it is bought.
func get_modes() -> Dictionary:
	return _rules["mna"]["modes"]


func get_default_mode_id() -> String:
	return str(_rules["mna"]["default_mode"])


## What is paid on top of the market price. Negotiation helps, and so does the trust of their CEO
## when the offer is friendly.
func get_acquisition_premium_pct(rival_id: String, is_hostile: bool) -> float:
	var config: Dictionary = _rules["mna"]
	var rival: Dictionary = rival_ai.get_rival(rival_id)
	var premium_pct: float = float(config["hostile_premium_pct"] if is_hostile else config["friendly_premium_pct"])
	premium_pct -= _get_negotiation() * float(config["premium_points_per_negotiation_point"])
	if not is_hostile and rival.has("ceo_npc_id"):
		premium_pct -= _session.get_trust(str(rival["ceo_npc_id"])) * float(config["premium_points_per_trust_point"])
	return maxf(premium_pct, float(config["min_premium_pct"]))


## Price of everything the group does not own yet.
func get_acquisition_price(rival_id: String, is_hostile: bool) -> float:
	var remaining_pct: float = FULL_PCT - get_stake_pct(rival_id)
	var premium_pct: float = get_acquisition_premium_pct(rival_id, is_hostile)
	return roundf(get_rival_market_cap(rival_id) * remaining_pct / FULL_PCT * (1.0 + premium_pct / FULL_PCT))


## Points a deal adds to the antitrust risk.
func get_antitrust_gain(rival_id: String, is_hostile: bool, mode_id: String) -> float:
	var config: Dictionary = _rules["antitrust"]
	var gain: float = float(get_modes()[mode_id]["antitrust_risk"])
	gain += get_rival_market_cap(rival_id) / BILLION * float(config["risk_per_billion_valuation"])
	if is_hostile:
		gain *= float(config["hostile_risk_mult"])
	var holding_effects: EffectSet = EffectSet.new().combined_with(_session.research.get_holding_effects(GameState.holding))
	gain *= holding_effects.get_multiplier(str(config["risk_effect_id"]))
	var lawyer: EmployeeData = GameState.holding.get_director(ExecutiveEngine.ROLE_LEGAL)
	if lawyer != null:
		var relief_pct: float = lawyer.get_skill(ExecutiveEngine.SKILL) * _operations.group.executives.get_director_effect(
			ExecutiveEngine.ROLE_LEGAL, "antitrust_risk_pct_per_skill"
		)
		gain *= maxf(1.0 - relief_pct / FULL_PCT, 0.0)
	return gain


func is_under_watch() -> bool:
	return antitrust_risk >= float(_rules["antitrust"]["watch_threshold"])


## The company that receives the research and the fame of an absorbed rival, or null.
func get_absorb_target(rival_id: String) -> CompanyData:
	var rival: Dictionary = rival_ai.get_rival(rival_id)
	for company: CompanyData in GameState.holding.companies:
		if not rival.is_empty() and rival["primary_verticals"].has(company.vertical_id):
			return company
	return _operations.company


## Returns why the deal cannot happen, or an empty string when it can.
func get_acquisition_blocker(rival_id: String, is_hostile: bool, mode_id: String) -> String:
	var config: Dictionary = _rules["mna"]
	var rival: Dictionary = rival_ai.get_rival(rival_id)
	if not GameState.holding.is_chartered():
		return "Only a group buys companies. Found one first."
	if not rival_ai.is_active(rival) or not get_modes().has(mode_id):
		return "This company is gone."
	if is_under_watch():
		return "The antitrust office blocks your deals until the risk falls below %d." % int(_rules["antitrust"]["watch_threshold"])
	if is_hostile:
		if not rival_ai.is_listed(rival):
			return "%s is private. Only a friendly offer works." % rival["name"]
		if get_stake_pct(rival_id) < float(config["hostile_min_stake_pct"]):
			return "A hostile bid needs a stake of %d%%." % int(config["hostile_min_stake_pct"])
	else:
		var needed: float = get_rival_market_cap(rival_id) * float(config["friendly_size_ratio"])
		if get_valuation(GameState.HOLDING_ENTITY_ID) < needed:
			return "Their board only talks to groups worth $%d or more." % int(needed)
	if mode_id == MODE_SUBSIDIARY and not _operations.can_found_company():
		return "Your group cannot hold another company."
	if mode_id == MODE_ABSORB and get_absorb_target(rival_id) == null:
		return "Absorbing needs a company of your own."
	var price: float = get_acquisition_price(rival_id, is_hostile)
	if GameState.holding.cash < price:
		return "The holding needs $%d." % int(price)
	return ""


## Buys the rest of a rival and does with it what the mode says.
func acquire(rival_id: String, is_hostile: bool, mode_id: String) -> bool:
	if not get_acquisition_blocker(rival_id, is_hostile, mode_id).is_empty():
		return false
	var rival: Dictionary = rival_ai.get_rival(rival_id)
	var market_cap: float = get_rival_market_cap(rival_id)
	var risk_gain: float = get_antitrust_gain(rival_id, is_hostile, mode_id)
	_operations.move_cash(GameState.HOLDING_ENTITY_ID, -get_acquisition_price(rival_id, is_hostile), "acquisition")
	stock.delist(str(rival["ticker"]))
	rival_ai.retire(rival_id, mode_id)
	var mode: Dictionary = get_modes()[mode_id]
	var outcome: String = ""
	match mode_id:
		MODE_SUBSIDIARY:
			outcome = _keep_as_subsidiary(rival, mode, market_cap)
		MODE_ABSORB:
			outcome = _absorb(rival, mode)
		_:
			var liquidation: float = roundf(market_cap * float(mode["liquidation_pct_of_valuation"]) / FULL_PCT)
			_operations.move_cash(GameState.HOLDING_ENTITY_ID, liquidation, "asset_liquidation")
			outcome = "Its assets were sold for $%d." % int(liquidation)
	if is_hostile:
		for company: CompanyData in GameState.holding.companies:
			_operations.change_reputation(-float(_rules["mna"]["hostile_reputation_penalty"]), company)
	antitrust_risk = minf(antitrust_risk + risk_gain, float(_rules["antitrust"]["max_risk"]))
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "%s acquired" % rival["name"], outcome)
	_session.record_stat("rivals_acquired", 1.0)
	return true


func _keep_as_subsidiary(rival: Dictionary, mode: Dictionary, market_cap: float) -> String:
	var adopted: CompanyData = _operations.adopt_company(
		str(rival["name"]), str(rival["primary_verticals"][0]),
		roundf(market_cap * float(mode["cash_pct_of_valuation"]) / FULL_PCT),
		float(rival["avg_quality"]) * float(mode["reputation_per_quality"])
	)
	if adopted == null:
		return "The company could not be registered."
	var config: Dictionary = _rules["mna"]
	var projects: ProjectEngine = _operations.projects
	var scope_ids: Array = projects.get_vertical_rules(adopted.vertical_id)["scope_ids"]
	var scope_id: String = str(scope_ids[mini(int(config["adopted_scope_index"]), scope_ids.size() - 1)])
	var catalog: Array[Dictionary] = []
	for entry: Dictionary in GameState.rivals.launched_rival_products:
		if entry["rival_id"] == rival["rival_id"] and entry["vertical"] == adopted.vertical_id:
			catalog.append(entry)
	var clock: WorldClockState = GameState.world_clock
	for entry: Dictionary in catalog.slice(maxi(catalog.size() - int(config["adopted_products"]), 0)):
		var draft: Dictionary = projects.create_draft(adopted.vertical_id)
		draft["name"] = entry["name"]
		draft["scope"] = scope_id
		var project: ProjectData = projects.start_project(adopted, draft)
		project.stage = ProjectData.Stage.POLISH
		project.done_hours = project.effort_hours
		project.weighted_quality = project.effort_hours * float(rival["avg_quality"])
		project.progress_pct = FULL_PCT
		project.launch_day = clock.day
		project.launch_month = clock.month
		project.launch_year = clock.year
		projects.launch(adopted, project, float(entry["score"]), 0)
		GameState.rivals.launched_rival_products.erase(entry)
	return "It joins the group with $%d and %d live products. Give it an office to grow." % [
		int(adopted.cash), adopted.launched_products.size()
	]


func _absorb(rival: Dictionary, mode: Dictionary) -> String:
	var target: CompanyData = get_absorb_target(str(rival["rival_id"]))
	var points: float = float(rival["avg_quality"]) * float(mode["research_points_per_quality"])
	target.research_points += points
	_operations.change_reputation(float(mode["reputation_bonus"]), target)
	return "%s gains %d research points and its patents." % [target.company_name, int(points)]


# --- Clock -------------------------------------------------------------------------------------


## Puts every rival that trades on the exchange. Needed at the start and after loading old saves.
func sync_listings() -> void:
	rival_ai.prepare_rivals()
	for rival: Dictionary in rival_ai.get_active_rivals():
		if rival_ai.is_listed(rival) and not stock.is_listed(str(rival["ticker"])):
			stock.list(str(rival["ticker"]), rival_ai.get_fair_price(rival))


func tick_day() -> void:
	sync_listings()
	var fair_prices: Dictionary = {}
	for rival: Dictionary in rival_ai.get_active_rivals():
		if rival_ai.is_listed(rival):
			fair_prices[rival["ticker"]] = rival_ai.get_fair_price(rival)
	for entity_id: String in get_entity_ids():
		var equity: EquityData = get_equity(entity_id)
		if is_public(entity_id) and equity.shares_outstanding > 0.0:
			fair_prices[get_ticker(entity_id)] = get_valuation(entity_id) / equity.shares_outstanding * (1.0 + equity.sentiment)
	var changes: Dictionary = stock.tick_day(fair_prices)
	for ticker: String in changes:
		EventBus.stock_price_updated.emit(ticker, stock.get_price(ticker), float(changes[ticker]))


## A rival that is outscored by the group in its own launch month loses value.
func on_rival_launch(entry: Dictionary) -> void:
	var is_beaten: bool = false
	for company: CompanyData in GameState.holding.companies:
		for product: ProjectData in company.launched_products:
			if product.vertical_id != entry["vertical"] or product.launch_score <= float(entry["score"]):
				continue
			if product.launch_month == int(entry["month"]) and product.launch_year == int(entry["year"]):
				is_beaten = true
	rival_ai.react_to_launch(entry, is_beaten)


## Runs after the books of the month are closed. The month is the one that just began.
func tick_month(month: int) -> void:
	var month_index: int = _operations.group.get_month_index()
	rival_ai.tick_month()
	for entity_id: String in get_entity_ids():
		var equity: EquityData = get_equity(entity_id)
		finance.record_month(equity, _get_closed_ledger(entity_id))
		finance.decay_sentiment(equity)
		_check_covenants(entity_id, month_index)
	_run_raids(month_index)
	_tick_antitrust()
	if (month - 1) % _months_per_quarter == 0:
		_close_quarter()
	_post_cfo_alert()


func _check_covenants(entity_id: String, month_index: int) -> void:
	var equity: EquityData = get_equity(entity_id)
	for covenant: Dictionary in equity.covenants.duplicate():
		if int(covenant["due_month"]) > month_index:
			continue
		equity.covenants.erase(covenant)
		var investor: String = get_holder_name(str(covenant["round_id"]))
		var entity_name: String = _operations.get_entity_name(entity_id)
		if get_valuation(entity_id) >= float(covenant["target_valuation"]):
			var company: CompanyData = GameState.holding.get_company(entity_id)
			if company != null:
				_operations.change_reputation(float(_rules["funding"]["covenant_met_reputation"]), company)
			_session.post_alert(GameSession.SEVERITY_SUCCESS, "Covenant met", "%s is pleased with %s." % [investor, entity_name])
			continue
		var moved: float = finance.move_stake(
			get_cap_table(entity_id), finance.get_founder_id(), str(covenant["round_id"]), float(covenant["penalty_equity_pct"])
		)
		_session.post_alert(
			GameSession.SEVERITY_DANGER, "Covenant broken",
			"%s missed its target. %s takes %.1f%% of your shares." % [entity_name, investor, moved]
		)
		_session.interrupt_routine()


## Rivals buy the public shares of listed companies whose founder lost control.
func _run_raids(month_index: int) -> void:
	var config: Dictionary = _rules["takeover"]
	for company: CompanyData in GameState.holding.companies.duplicate():
		var entity_id: String = company.company_id
		if not company.is_public or company.equity.pill_until_month > month_index:
			continue
		if get_owner_pct(entity_id) >= float(config["control_pct"]):
			continue
		var raider: Dictionary = rival_ai.pick_raider(company.vertical_id, get_market_cap(entity_id), get_raider_id(entity_id))
		if raider.is_empty():
			continue
		var raider_id: String = raider["rival_id"]
		var moved: float = finance.move_stake(company.cap_table, _public_id, raider_id, float(config["raid_step_pct"]))
		var raider_pct: float = finance.get_pct(company.cap_table, raider_id)
		if raider_pct > get_owner_pct(entity_id):
			_complete_takeover(company, raider)
		elif moved > 0.0:
			_session.post_alert(
				GameSession.SEVERITY_WARNING, "Hostile raid on %s" % company.ticker,
				"%s now owns %.1f%%, you own %.1f%%. Buy shares back or adopt a poison pill." % [
					raider["name"], raider_pct, get_owner_pct(entity_id)
				]
			)
			_session.interrupt_routine()


## The raider owns more than the founder: the company leaves the group, and the founder is paid.
func _complete_takeover(company: CompanyData, raider: Dictionary) -> void:
	var market_cap: float = get_market_cap(company.company_id)
	var payout: float = roundf(
		market_cap * get_owner_share(company.company_id) * (1.0 + float(_rules["takeover"]["payout_premium_pct"]) / FULL_PCT)
	)
	stock.delist(company.ticker)
	_operations.close_company(company)
	if GameState.holding.is_chartered():
		_operations.move_cash(GameState.HOLDING_ENTITY_ID, payout, "company_sale")
	else:
		_session.change_cash(payout, "company_sale")
	raider["valuation"] = rival_ai.get_valuation(raider) + market_cap
	_session.post_alert(
		GameSession.SEVERITY_DANGER, "Hostile takeover",
		"%s now owns %s. Your shares were paid out with $%d." % [raider["name"], company.company_name, int(payout)]
	)
	_session.interrupt_routine()


func _tick_antitrust() -> void:
	var config: Dictionary = _rules["antitrust"]
	antitrust_risk = maxf(antitrust_risk - float(config["monthly_decay"]), 0.0)
	if antitrust_risk < float(config["investigation_threshold"]) or not GameState.holding.is_chartered():
		return
	var fine: float = roundf(get_valuation(GameState.HOLDING_ENTITY_ID) * float(config["fine_pct_of_group_valuation"]) / FULL_PCT)
	_operations.move_cash(GameState.HOLDING_ENTITY_ID, -fine, "antitrust_fine")
	antitrust_risk = float(config["risk_after_fine"])
	_session.post_alert(
		GameSession.SEVERITY_DANGER, "Antitrust fine", "Regulators fine %s $%d for its deals." % [GameState.holding.group_name, int(fine)]
	)
	_session.interrupt_routine()


## Earnings calls of listed entities, and the dividends rivals pay on the group's stakes.
func _close_quarter() -> void:
	for entity_id: String in get_entity_ids():
		var result: Dictionary = finance.close_quarter(get_equity(entity_id))
		if not is_public(entity_id) or not bool(result["has_comparison"]):
			continue
		var is_beat: bool = float(result["surprise_pct"]) >= 0.0
		_session.post_alert(
			GameSession.SEVERITY_SUCCESS if is_beat else GameSession.SEVERITY_WARNING,
			"Earnings call: %s" % get_ticker(entity_id),
			"Revenue of $%d %s expectations by %d%%." % [
				int(result["revenue"]), "beats" if is_beat else "misses", roundi(absf(float(result["surprise_pct"])))
			]
		)
	if not GameState.holding.is_chartered():
		return
	var income: float = roundf(get_portfolio_value() * float(_rules["rival_ai"]["quarterly_dividend_yield_pct"]) / FULL_PCT)
	if income > 0.0:
		_operations.move_cash(GameState.HOLDING_ENTITY_ID, income, "investment_income")


## The Group CFO points at the rival stock that fell the most, when it fell far enough.
func _post_cfo_alert() -> void:
	if GameState.holding.get_director(ExecutiveEngine.ROLE_CFO) == null:
		return
	var threshold: float = -_operations.group.executives.get_director_effect(ExecutiveEngine.ROLE_CFO, "stock_alert_drop_pct")
	var worst: Dictionary = {}
	var worst_change: float = threshold
	for rival: Dictionary in rival_ai.get_active_rivals():
		var change_pct: float = stock.get_change_pct(str(rival["ticker"]))
		if rival_ai.is_listed(rival) and change_pct <= worst_change:
			worst = rival
			worst_change = change_pct
	if not worst.is_empty():
		_session.post_alert(
			GameSession.SEVERITY_INFO, "CFO: %s is cheap" % worst["ticker"],
			"%s fell %d%% in a month. A stake costs less now." % [worst["name"], roundi(-worst_change)]
		)


# --- Internals ---------------------------------------------------------------------------------


func _is_holding(entity_id: String) -> bool:
	return entity_id == GameState.HOLDING_ENTITY_ID


func _get_closed_ledger(entity_id: String) -> Dictionary:
	if _is_holding(entity_id):
		return GameState.holding.last_month_ledger
	return GameState.holding.get_company(entity_id).last_month_ledger


## Skill of the founder at the table, perks included.
func _get_negotiation() -> float:
	var config: Dictionary = _rules["funding"]
	return _session.founder.get_skill(str(config["negotiation_skill_id"])) + _session.effects.get_bonus(
		str(config["negotiation_effect_id"])
	)


## The charter keeps the holding in the hands of the founder. Companies may be sold down freely.
func _get_control_blocker(entity_id: String, owner_pct_after: float) -> String:
	var floor_pct: float = float(_rules["ipo"]["holding_min_control_pct"])
	if _is_holding(entity_id) and owner_pct_after < floor_pct:
		return "The charter keeps %.1f%% of the group in your hands." % floor_pct
	return ""


## Up to four letters of the name, changed until no other ticker uses them.
func _create_ticker(entity_id: String) -> String:
	var letters: String = ""
	for character: String in _operations.get_entity_name(entity_id).to_upper():
		if character >= "A" and character <= "Z":
			letters += character
	var ticker: String = letters.left(TICKER_LENGTH)
	if ticker.is_empty():
		ticker = str(_rules["ipo"]["fallback_ticker"])
	if not _is_ticker_taken(ticker, entity_id):
		return ticker
	for suffix: String in TICKER_SUFFIXES:
		var candidate: String = ticker.left(TICKER_LENGTH - 1) + suffix
		if not _is_ticker_taken(candidate, entity_id):
			return candidate
	return ticker + str(_session.get_day_number())


func _is_ticker_taken(ticker: String, entity_id: String) -> bool:
	if stock.is_listed(ticker):
		return true
	for rival: Dictionary in GameState.rivals.rivals.values():
		if rival["ticker"] == ticker:
			return true
	for other_id: String in get_entity_ids():
		if other_id != entity_id and is_public(other_id) and get_ticker(other_id) == ticker:
			return true
	return false
