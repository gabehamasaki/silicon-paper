class_name StockMarketEngine
extends RefCounted
## The exchange: lists tickers, moves their prices every day and keeps the shares the group holds.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_rng"]

const FULL_PCT: float = 100.0

var _state: StockMarketState
var _rules: Dictionary
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(state: StockMarketState, rules: Dictionary, random_seed: int) -> void:
	_state = state
	_rules = rules
	_rng.seed = random_seed


func is_listed(ticker: String) -> bool:
	return _state.tickers.has(ticker)


func get_tickers() -> Array[String]:
	var tickers: Array[String] = []
	tickers.assign(_state.tickers.keys())
	return tickers


func list(ticker: String, price: float) -> void:
	_state.tickers[ticker] = maxf(price, float(_rules["min_price"]))
	_state.price_history[ticker] = [_state.tickers[ticker]]


## Shares of a company that left the exchange are worthless paper.
func delist(ticker: String) -> void:
	_state.tickers.erase(ticker)
	_state.price_history.erase(ticker)
	_state.player_investments.erase(ticker)


## Zero for a ticker that is not listed.
func get_price(ticker: String) -> float:
	return float(_state.tickers.get(ticker, 0.0))


## Price change over the last days, in percent.
func get_change_pct(ticker: String, days: int = 0) -> float:
	var history: Array = _state.price_history.get(ticker, [])
	if history.size() < 2:
		return 0.0
	var window: int = days if days > 0 else int(_rules["change_window_days"])
	var before: float = float(history[maxi(history.size() - 1 - window, 0)])
	return (float(history[-1]) - before) / before * FULL_PCT if before > 0.0 else 0.0


## Moves every ticker towards its fair price with some noise. Tickers without a fair price left
## the market. Returns the change of each remaining ticker in percent.
func tick_day(fair_prices: Dictionary) -> Dictionary:
	var changes: Dictionary = {}
	for ticker: String in get_tickers():
		if not fair_prices.has(ticker):
			delist(ticker)
			continue
		var before: float = get_price(ticker)
		var price: float = before + (float(fair_prices[ticker]) - before) * float(_rules["daily_reversion"])
		price += before * _rng.randfn(0.0, float(_rules["daily_volatility"]))
		price = maxf(price, float(_rules["min_price"]))
		_state.tickers[ticker] = price
		var history: Array = _state.price_history[ticker]
		history.append(price)
		while history.size() > int(_rules["history_days"]):
			history.pop_front()
		changes[ticker] = (price - before) / before * FULL_PCT
	return changes


# --- Shares held by the group ------------------------------------------------------------------


func get_shares(ticker: String) -> float:
	return float(_state.player_investments.get(ticker, 0.0))


func change_shares(ticker: String, delta: float) -> void:
	var shares: float = get_shares(ticker) + delta
	if shares > 0.0:
		_state.player_investments[ticker] = shares
	else:
		_state.player_investments.erase(ticker)
