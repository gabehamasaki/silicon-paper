extends Node
## Owns the root of every simulation model and is the only place that broadcasts their changes.
## Models in src/core stay free of autoloads, so all EventBus emissions happen here.

const HOLDING_ENTITY_ID: String = "holding"

var founder: FounderData
var holding: HoldingData
var real_estate: RealEstatePortfolio
var stock_market: StockMarketState
var rivals: RivalState
var world_clock: WorldClockState


func _ready() -> void:
	var founder_config: Dictionary = DataLoader.get_section("simulation_config", "founder")
	start_new_game(str(founder_config.get("default_name", "")), str(founder_config.get("default_background_id", "")))


## Replaces the whole state with a fresh one built from data catalogs.
func start_new_game(founder_name: String, background_id: String) -> void:
	founder = FounderData.from_catalog(
		founder_name,
		DataLoader.find_entry("backgrounds", "backgrounds", "background_id", background_id),
		DataLoader.get_section("simulation_config", "founder"),
		DataLoader.get_section("character_parts", "default_appearance")
	)
	holding = HoldingData.new()
	real_estate = RealEstatePortfolio.from_catalog(DataLoader.get_entries("real_estate", "buildings"))
	stock_market = StockMarketState.new()
	rivals = RivalState.from_catalog(DataLoader.get_entries("rivals", "rivals"))
	world_clock = WorldClockState.from_config(DataLoader.get_section("simulation_config", "clock"))


## Adds a company to the group. Returns false if the id is empty or already taken.
func register_company(company: CompanyData) -> bool:
	if company.company_id == HOLDING_ENTITY_ID or not holding.add_company(company):
		push_error("GameState: cannot register company '%s'" % company.company_id)
		return false
	EventBus.company_founded.emit(company.company_id, company.vertical_id)
	return true


## Applies a cash movement to one entity only (a company id or HOLDING_ENTITY_ID).
func apply_cash_delta(entity_id: String, delta: float, reason: String) -> bool:
	if not is_finite(delta):
		push_error("GameState: rejected non-finite cash delta for '%s'" % entity_id)
		return false
	var new_cash: float = 0.0
	if entity_id == HOLDING_ENTITY_ID:
		holding.cash += delta
		new_cash = holding.cash
	else:
		var company: CompanyData = holding.get_company(entity_id)
		if company == null:
			push_error("GameState: unknown cash entity '%s'" % entity_id)
			return false
		company.cash += delta
		new_cash = company.cash
	EventBus.cash_changed.emit(entity_id, new_cash, delta, reason)
	return true
