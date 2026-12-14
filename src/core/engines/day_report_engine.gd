class_name DayReportEngine
extends RefCounted
## Keeps the books of every day and closes them at midnight. A report tells two stories: the result,
## where every day carries its part of the monthly bills, and the cash that really moved.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["reports", "seen_day", "is_partial", "_books"]

const CATALOG: String = "day_report"
## Far below a cent. Keeps the last digits a save file loses out of the reports.
const PRECISION: float = 0.000001

## Closed days, oldest first. See _build for what is inside.
var reports: Array[Dictionary] = []
## Number of the last day the player has read about.
var seen_day: int = 0
## The books of the running day began in the middle of it.
var is_partial: bool = false

## Maps an entity id to { "name", "movements", "month_close" }. The last two map a cash reason to its sum.
var _books: Dictionary = {}
var _session: GameSession
var _rules: Dictionary
var _clock_config: Dictionary
## True from the last midnight of a month until its bills are paid.
var _is_month_closing: bool = false


func _init(session: GameSession) -> void:
	_session = session
	_rules = DataLoader.get_catalog(CATALOG)
	_clock_config = DataLoader.get_section("simulation_config", "clock")
	EventBus.cash_changed.connect(_on_cash_changed)
	EventBus.day_passed.connect(_on_day_passed)
	EventBus.month_passed.connect(_on_month_passed)


func disconnect_clock() -> void:
	EventBus.cash_changed.disconnect(_on_cash_changed)
	EventBus.day_passed.disconnect(_on_day_passed)
	EventBus.month_passed.disconnect(_on_month_passed)


# --- Reports -----------------------------------------------------------------------------------


## The day until now. Monthly bills count for the hours that passed.
func get_running() -> Dictionary:
	var clock: WorldClockState = GameState.world_clock
	var minutes_per_hour: float = float(_clock_config["minutes_per_hour"])
	var hours: float = clock.hour + clock.minute / minutes_per_hour
	return _build(
		_session.get_day_number(), {"day": clock.day, "month": clock.month, "year": clock.year},
		hours / float(_clock_config["hours_per_day"]), true
	)


## Closed days the player has not read about yet, oldest first.
func get_unseen() -> Array[Dictionary]:
	var unseen: Array[Dictionary] = []
	for report: Dictionary in reports:
		if int(report["last_day_number"]) > seen_day:
			unseen.append(report)
	return unseen


func has_unseen() -> bool:
	return not reports.is_empty() and int(reports[-1]["last_day_number"]) > seen_day


func mark_seen() -> void:
	if not reports.is_empty():
		seen_day = int(reports[-1]["last_day_number"])


## Several days as one report of the same shape.
static func merge(days: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = days[0].duplicate(true)
	for index: int in range(1, days.size()):
		var report: Dictionary = days[index]
		result["last_day_number"] = report["last_day_number"]
		result["date"] = report["date"]
		result["is_partial"] = result["is_partial"] or report["is_partial"]
		for entity: Dictionary in report["entities"]:
			var known: Dictionary = _find(result["entities"], "entity_id", str(entity["entity_id"]))
			if known.is_empty():
				(result["entities"] as Array).append(entity.duplicate(true))
				continue
			known["name"] = entity["name"]
			known["cash"] = entity["cash"]
			for part: String in ["movements", "month_close", "bills"]:
				for reason: String in entity[part]:
					_add(known[part], reason, float(entity[part][reason]))
			for product: Dictionary in entity["products"]:
				var known_product: Dictionary = _find(known["products"], "project_id", str(product["project_id"]))
				if known_product.is_empty():
					(known["products"] as Array).append(product.duplicate())
				else:
					known_product["sales"] += product["sales"]
					known_product["cost"] += product["cost"]
	return result


static func get_day_count(report: Dictionary) -> int:
	return int(report["last_day_number"]) - int(report["day_number"]) + 1


# --- Reading one report ------------------------------------------------------------------------


## What the entity earned and what it cost, by reason. Costs are negative. Monthly bills count with the
## part of these days, and money that only changed its owner does not count at all.
func get_result_lines(entity: Dictionary) -> Dictionary:
	var lines: Dictionary = {}
	for reason: String in entity["movements"]:
		if not _is_transfer(reason) and not (_rules["accrued_reasons"] as Array).has(reason):
			_add(lines, reason, float(entity["movements"][reason]))
	for reason: String in entity["month_close"]:
		if not _is_transfer(reason) and not (_rules["monthly_reasons"] as Array).has(reason):
			_add(lines, reason, float(entity["month_close"][reason]))
	for reason: String in entity["bills"]:
		_add(lines, reason, float(entity["bills"][reason]))
	return lines


func get_result(entity: Dictionary) -> float:
	return _sum(get_result_lines(entity))


## Investments, dividends and property: money that moved without being earned or lost.
func get_transfers(entity: Dictionary) -> float:
	var total: float = 0.0
	for part: String in ["movements", "month_close"]:
		for reason: String in entity[part]:
			if _is_transfer(reason):
				total += float(entity[part][reason])
	return total


func get_cash_change(entity: Dictionary) -> float:
	return _sum(entity["movements"]) + _sum(entity["month_close"])


## Rent, salaries and the like that were really paid or received in these days.
func get_monthly_paid(entity: Dictionary) -> float:
	var total: float = 0.0
	for reason: String in entity["month_close"]:
		if (_rules["monthly_reasons"] as Array).has(reason):
			total += float(entity["month_close"][reason])
	return total


static func is_personal(entity: Dictionary) -> bool:
	return entity["entity_id"] == GameSession.FOUNDER_ENTITY_ID


## Companies and the holding together.
func get_business_result(report: Dictionary) -> float:
	var total: float = 0.0
	for entity: Dictionary in report["entities"]:
		if not is_personal(entity):
			total += get_result(entity)
	return total


static func has_business(report: Dictionary) -> bool:
	return (report["entities"] as Array).any(func(entity: Dictionary) -> bool: return not is_personal(entity))


## The reason that brought in the most, or the one that cost the most. Empty when there is none.
## Without a company the books of the founder count.
func get_main_reason(report: Dictionary, is_income: bool) -> Dictionary:
	var totals: Dictionary = {}
	for entity: Dictionary in report["entities"]:
		if is_personal(entity) != has_business(report):
			var lines: Dictionary = get_result_lines(entity)
			for reason: String in lines:
				_add(totals, reason, float(lines[reason]))
	var best: Dictionary = {}
	for reason: String in totals:
		var amount: float = float(totals[reason])
		if is_income == (amount > 0.0) and absf(amount) > absf(float(best.get("amount", 0.0))):
			best = {"reason": reason, "amount": amount}
	return best


# --- Internals ---------------------------------------------------------------------------------


func _build(day_number: int, date: Dictionary, share: float, is_running: bool) -> Dictionary:
	var entities: Array[Dictionary] = []
	entities.append(_build_entity(GameSession.FOUNDER_ENTITY_ID, _session.founder.founder_name, _session.founder.personal_cash))
	for company: CompanyData in GameState.holding.companies:
		var entity: Dictionary = _build_entity(company.company_id, company.company_name, company.cash)
		entity["bills"] = _get_bills(company.company_id, _session.operations.get_monthly_bills(company), share)
		entity["products"] = _get_products(company, is_running)
		entities.append(entity)
	if GameState.holding.is_chartered():
		var group: Dictionary = _build_entity(GameState.HOLDING_ENTITY_ID, GameState.holding.group_name, GameState.holding.cash)
		group["bills"] = _get_bills(GameState.HOLDING_ENTITY_ID, _session.operations.group.get_monthly_bills(), share)
		entities.append(group)
	# Companies that were sold or went bankrupt today still had a day.
	for entity_id: String in _books:
		if _find(entities, "entity_id", entity_id).is_empty():
			entities.append(_build_entity(entity_id, str(_books[entity_id]["name"]), 0.0))
	return {
		"day_number": day_number, "last_day_number": day_number, "date": date,
		"is_partial": is_partial, "entities": entities,
	}


func _build_entity(entity_id: String, entity_name: String, cash: float) -> Dictionary:
	var book: Dictionary = _books.get(entity_id, {"movements": {}, "month_close": {}})
	return {
		"entity_id": entity_id, "name": entity_name, "cash": cash,
		"movements": _snap(book["movements"]), "month_close": _snap(book["month_close"]),
		"bills": {}, "products": [],
	}


## The part of everything that is paid or received once a month.
func _get_bills(entity_id: String, costs: Dictionary, share: float) -> Dictionary:
	var bills: Dictionary = {}
	var days: float = float(_clock_config["days_per_month"])
	for reason: String in costs:
		if float(costs[reason]) > 0.0:
			bills[reason] = -float(costs[reason]) / days * share
	var income: Dictionary = _session.operations.group.get_monthly_income(entity_id)
	for reason: String in income:
		if float(income[reason]) > 0.0:
			bills[reason] = float(income[reason]) / days * share
	return bills


func _get_products(company: CompanyData, is_running: bool) -> Array[Dictionary]:
	var products: Array[Dictionary] = []
	for project: ProjectData in _get_projects(company):
		if project.sales_today != 0.0 or project.cost_today != 0.0 or (is_running and project.stage == ProjectData.Stage.LIVE):
			products.append({
				"project_id": project.project_id, "name": project.project_name,
				"sales": snappedf(project.sales_today, PRECISION), "cost": snappedf(project.cost_today, PRECISION),
			})
	return products


## A product in an update is in both lists.
func _get_projects(company: CompanyData) -> Array[ProjectData]:
	var projects: Array[ProjectData] = company.launched_products.duplicate()
	for project: ProjectData in company.active_projects:
		if not projects.has(project):
			projects.append(project)
	return projects


func _on_cash_changed(entity_id: String, _new_cash: float, delta: float, reason: String) -> void:
	if not _books.has(entity_id):
		_books[entity_id] = {"name": _get_name(entity_id), "movements": {}, "month_close": {}}
	_add(_books[entity_id]["month_close" if _is_month_closing else "movements"], reason, delta)


func _get_name(entity_id: String) -> String:
	var company: CompanyData = GameState.holding.get_company(entity_id)
	return company.company_name if company != null else GameState.holding.group_name


## The bills of a month belong to its last day, so that day stays open until they are paid.
func _on_day_passed(day: int, month: int, year: int) -> void:
	if day == 1:
		_is_month_closing = true
	else:
		_close_day({"day": day - 1, "month": month, "year": year})


func _on_month_passed(month: int, year: int) -> void:
	_is_month_closing = false
	var is_new_year: bool = month == 1
	_close_day({
		"day": int(_clock_config["days_per_month"]), "month": int(_clock_config["months_per_year"]) if is_new_year else month - 1,
		"year": year - 1 if is_new_year else year,
	})


func _close_day(date: Dictionary) -> void:
	reports.append(_build(_session.get_day_number() - 1, date, 1.0, false))
	while reports.size() > int(_rules["days_kept"]):
		reports.pop_front()
	for company: CompanyData in GameState.holding.companies:
		for project: ProjectData in _get_projects(company):
			project.close_books()
	_books.clear()
	is_partial = false


func _is_transfer(reason: String) -> bool:
	return (_rules["transfer_reasons"] as Array).has(reason)


static func _add(totals: Dictionary, key: String, amount: float) -> void:
	totals[key] = float(totals.get(key, 0.0)) + amount


static func _snap(totals: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key: String in totals:
		result[key] = snappedf(float(totals[key]), PRECISION)
	return result


static func _sum(totals: Dictionary) -> float:
	var total: float = 0.0
	for amount: float in totals.values():
		total += amount
	return total


static func _find(entries: Array, key: String, value: String) -> Dictionary:
	for entry: Dictionary in entries:
		if entry[key] == value:
			return entry
	return {}
