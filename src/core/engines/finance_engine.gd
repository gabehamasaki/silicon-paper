class_name FinanceEngine
extends RefCounted
## Money math of the capital markets: valuations, cap tables, funding rounds, listings and
## earnings. Changes only the models it is given.

const FULL_PCT: float = 100.0
## Stakes smaller than this are rounding dust and leave the cap table.
const DUST_PCT: float = 0.0001

var _rules: Dictionary
var _founder_id: String = ""
var _months_per_year: int = 12
## Maps a vertical id to the multiple investors pay on its yearly revenue.
var _multiples: Dictionary = {}


func _init(rules: Dictionary, verticals: Array[Dictionary], founder_id: String, months_per_year: int) -> void:
	_rules = rules
	_founder_id = founder_id
	_months_per_year = months_per_year
	for vertical: Dictionary in verticals:
		_multiples[str(vertical["vertical_id"])] = float(vertical["valuation_multiple"])


func get_founder_id() -> String:
	return _founder_id


# --- Valuation ---------------------------------------------------------------------------------


## Money a ledger shows as earned from customers, tenants, licenses and investments.
func get_revenue(ledger: Dictionary) -> float:
	var total: float = 0.0
	for reason: String in _rules["valuation"]["revenue_reasons"]:
		total += float(ledger.get(reason, 0.0))
	return total


## Closes the books of a month: remembers its revenue and adds it to the running quarter.
func record_month(equity: EquityData, ledger: Dictionary) -> void:
	var revenue: float = get_revenue(ledger)
	equity.trailing_revenue.append(revenue)
	while equity.trailing_revenue.size() > int(_rules["valuation"]["trailing_months"]):
		equity.trailing_revenue.pop_front()
	equity.quarter_revenue += revenue


## Average revenue of the last closed months.
func get_monthly_revenue(equity: EquityData) -> float:
	if equity.trailing_revenue.is_empty():
		return 0.0
	var total: float = 0.0
	for revenue: float in equity.trailing_revenue:
		total += revenue
	return total / equity.trailing_revenue.size()


func get_multiple(vertical_id: String) -> float:
	return float(_multiples.get(vertical_id, _rules["valuation"]["default_multiple"]))


## Cash, property, fame and a multiple of the yearly revenue, less the debt.
func get_company_valuation(company: CompanyData, property_value: float) -> float:
	var config: Dictionary = _rules["valuation"]
	var value: float = company.cash - company.debt + property_value
	value += get_monthly_revenue(company.equity) * _months_per_year * get_multiple(company.vertical_id)
	value += company.reputation * float(config["reputation_value"])
	return maxf(value, float(config["min_valuation"]))


## What the holding owns itself plus its share of every company and its stakes in rivals.
func get_holding_valuation(holding: HoldingData, property_value: float, holdings_value: float) -> float:
	var config: Dictionary = _rules["valuation"]
	var value: float = holding.cash + property_value + holdings_value
	value += get_monthly_revenue(holding.equity) * _months_per_year * float(config["holding_multiple"])
	return maxf(value, float(config["min_valuation"]))


# --- Cap tables --------------------------------------------------------------------------------


## An empty cap table belongs to the founder alone.
func get_pct(cap_table: Dictionary, holder_id: String) -> float:
	if cap_table.is_empty():
		return FULL_PCT if holder_id == _founder_id else 0.0
	return float(cap_table.get(holder_id, 0.0))


func get_owner_pct(cap_table: Dictionary) -> float:
	return get_pct(cap_table, _founder_id)


## New shares for a holder. Everybody else is diluted to make room.
func add_holder(cap_table: Dictionary, holder_id: String, pct: float) -> void:
	_claim(cap_table)
	var keep: float = (FULL_PCT - pct) / FULL_PCT
	for existing_id: String in cap_table:
		cap_table[existing_id] = float(cap_table[existing_id]) * keep
	cap_table[holder_id] = float(cap_table.get(holder_id, 0.0)) + pct
	_sweep(cap_table)


## Cancels shares of a holder, so everybody else owns more. Returns the stake actually cancelled.
func remove_stake(cap_table: Dictionary, holder_id: String, pct: float) -> float:
	_claim(cap_table)
	var removed: float = minf(pct, float(cap_table.get(holder_id, 0.0)))
	if removed <= 0.0 or removed >= FULL_PCT:
		return 0.0
	cap_table[holder_id] = float(cap_table[holder_id]) - removed
	var grow: float = FULL_PCT / (FULL_PCT - removed)
	for existing_id: String in cap_table:
		cap_table[existing_id] = float(cap_table[existing_id]) * grow
	_sweep(cap_table)
	return removed


## Hands existing shares from one holder to another. Returns the stake actually moved.
func move_stake(cap_table: Dictionary, from_id: String, to_id: String, pct: float) -> float:
	_claim(cap_table)
	var moved: float = minf(pct, float(cap_table.get(from_id, 0.0)))
	if moved <= 0.0:
		return 0.0
	cap_table[from_id] = float(cap_table[from_id]) - moved
	cap_table[to_id] = float(cap_table.get(to_id, 0.0)) + moved
	_sweep(cap_table)
	return moved


## Money raised by selling new shares that will be this stake afterwards.
func get_issue_proceeds(value_before: float, pct: float) -> float:
	return value_before * pct / (FULL_PCT - pct) if pct < FULL_PCT else 0.0


func _claim(cap_table: Dictionary) -> void:
	if cap_table.is_empty():
		cap_table[_founder_id] = FULL_PCT


func _sweep(cap_table: Dictionary) -> void:
	for holder_id: String in cap_table.keys():
		if holder_id != _founder_id and float(cap_table[holder_id]) < DUST_PCT:
			cap_table.erase(holder_id)


# --- Funding rounds ----------------------------------------------------------------------------


func get_rounds() -> Array:
	return _rules["funding"]["rounds"]


func get_round(round_id: String) -> Dictionary:
	for funding_round: Dictionary in get_rounds():
		if funding_round["round_id"] == round_id:
			return funding_round
	return {}


## The first round that was not closed yet, or an empty dictionary after the last one.
func get_next_round(equity: EquityData) -> Dictionary:
	for funding_round: Dictionary in get_rounds():
		if not equity.rounds_closed.has(str(funding_round["round_id"])):
			return funding_round
	return {}


## Returns why investors do not sign, or an empty string when they do.
func get_round_blocker(funding_round: Dictionary, valuation: float, reputation: float) -> String:
	if valuation < float(funding_round["min_valuation"]):
		return "%s wants a valuation of $%d." % [funding_round["investor"], int(funding_round["min_valuation"])]
	if reputation < float(funding_round["min_reputation"]):
		return "%s wants a reputation of %d." % [funding_round["investor"], int(funding_round["min_reputation"])]
	return ""


## A founder who negotiates well, and whom the investor trusts, is worth more on paper.
func get_negotiated_valuation(valuation: float, negotiation: float, trust: float) -> float:
	var config: Dictionary = _rules["funding"]
	var bonus_pct: float = negotiation * float(config["valuation_pct_per_negotiation_point"])
	bonus_pct += trust * float(config["valuation_pct_per_trust_point"])
	return valuation * (1.0 + bonus_pct / FULL_PCT)


func create_covenant(funding_round: Dictionary, negotiated_valuation: float, month_index: int) -> Dictionary:
	var covenant: Dictionary = funding_round["covenant"]
	return {
		"round_id": funding_round["round_id"],
		"due_month": month_index + int(covenant["months"]),
		"target_valuation": roundf(negotiated_valuation * (1.0 + float(covenant["growth_pct"]) / FULL_PCT)),
		"penalty_equity_pct": float(covenant["penalty_equity_pct"]),
	}


# --- Listing -----------------------------------------------------------------------------------


## Returns why the exchange refuses the listing, or an empty string when it accepts.
func get_ipo_blocker(valuation: float, reputation: float) -> String:
	var config: Dictionary = _rules["ipo"]
	if valuation < float(config["min_valuation"]):
		return "%s lists companies worth $%d or more." % [config["exchange_name"], int(config["min_valuation"])]
	if reputation < float(config["min_reputation"]):
		return "%s wants a reputation of %d." % [config["exchange_name"], int(config["min_reputation"])]
	return ""


# --- Earnings and sentiment --------------------------------------------------------------------


func change_sentiment(equity: EquityData, delta: float) -> void:
	var limit: float = float(_rules["shares"]["sentiment_max"])
	equity.sentiment = clampf(equity.sentiment + delta, -limit, limit)


func decay_sentiment(equity: EquityData) -> void:
	equity.sentiment *= float(_rules["shares"]["sentiment_monthly_keep"])


## Ends the quarter and compares it with what analysts expected. Returns
## { "revenue", "expected", "surprise_pct", "has_comparison" } and moves the sentiment.
func close_quarter(equity: EquityData) -> Dictionary:
	var config: Dictionary = _rules["earnings"]
	var revenue: float = equity.quarter_revenue
	var has_comparison: bool = equity.last_quarter_revenue > 0.0
	var expected: float = 0.0
	var surprise_pct: float = 0.0
	if has_comparison:
		expected = equity.last_quarter_revenue * (1.0 + float(config["expected_growth_pct"]) / FULL_PCT)
		surprise_pct = (revenue - expected) / expected * FULL_PCT
		var limit: float = float(config["max_sentiment_change"])
		change_sentiment(equity, clampf(surprise_pct * float(config["sentiment_per_surprise_pct"]), -limit, limit))
	equity.last_quarter_revenue = revenue
	equity.quarter_revenue = 0.0
	return {"revenue": revenue, "expected": expected, "surprise_pct": surprise_pct, "has_comparison": has_comparison}
