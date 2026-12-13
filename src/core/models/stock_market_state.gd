class_name StockMarketState
extends RefCounted
## Public market data. Populated by the market engine in Phase 4.

## Maps ticker to its current price.
var tickers: Dictionary = {}
## Maps ticker to its price history, oldest first.
var price_history: Dictionary = {}
## Maps ticker to the number of shares held by the player.
var player_investments: Dictionary = {}
