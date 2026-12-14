class_name DayReportView
extends RefCounted
## Writes one report into a column: the verdict first, then every account on its own. The panel at
## midnight and the page on the phone both use it.

const GAIN_COLOR: Color = Color("#10B981")
const LOSS_COLOR: Color = Color("#F43F5E")
const PARTIAL_NOTE: String = "This game was saved before days were written down, so money that moved earlier on that day is missing."


static func build(column: BoxContainer, report: Dictionary) -> void:
	var engine: DayReportEngine = GameSession.current.reports
	_build_verdict(column, engine, report)
	if bool(report["is_partial"]):
		column.add_child(UiFactory.label(PARTIAL_NOTE, UiFactory.MUTED, true))
	for entity: Dictionary in report["entities"]:
		if not DayReportEngine.is_personal(entity):
			_build_entity(column, engine, entity, report)
	for entity: Dictionary in report["entities"]:
		if DayReportEngine.is_personal(entity):
			_build_entity(column, engine, entity, report)


## The number the whole report is about: the businesses together, or the founder before there are any.
static func get_headline_result(report: Dictionary) -> float:
	var engine: DayReportEngine = GameSession.current.reports
	if DayReportEngine.has_business(report):
		return engine.get_business_result(report)
	return engine.get_result(report["entities"][0])


static func get_title(report: Dictionary) -> String:
	var date: Dictionary = report["date"]
	var end: String = "Day %d, Month %d, %d" % [int(date["day"]), int(date["month"]), int(date["year"])]
	if DayReportEngine.get_day_count(report) == 1:
		return end
	return "%d days until %s" % [DayReportEngine.get_day_count(report), end]


static func paint(label: Label, amount: float) -> Label:
	if roundi(amount) != 0:
		label.add_theme_color_override("font_color", GAIN_COLOR if amount > 0.0 else LOSS_COLOR)
	return label


static func _build_verdict(column: BoxContainer, engine: DayReportEngine, report: Dictionary) -> void:
	var result: float = get_headline_result(report)
	var verdict: String = "Break even"
	if roundi(result) != 0:
		verdict = "%s of %s" % ["Profit" if result > 0.0 else "Loss", UiFactory.money(absf(result))]
	column.add_child(paint(UiFactory.label(verdict, UiFactory.TITLE), result))
	var reasons: PackedStringArray = []
	var income: Dictionary = engine.get_main_reason(report, true)
	var cost: Dictionary = engine.get_main_reason(report, false)
	if income.is_empty():
		reasons.append("Nothing came in.")
	else:
		reasons.append("%s brought in the most: %s." % [_name(income), UiFactory.money(float(income["amount"]))])
	if not cost.is_empty():
		reasons.append("%s cost the most: %s." % [_name(cost), UiFactory.money(absf(float(cost["amount"])))])
	column.add_child(UiFactory.label(" ".join(reasons), &"", true))


static func _build_entity(column: BoxContainer, engine: DayReportEngine, entity: Dictionary, report: Dictionary) -> void:
	var is_personal: bool = DayReportEngine.is_personal(entity)
	var result: float = engine.get_result(entity)
	var card: BoxContainer = UiFactory.card(column)
	_add_row(card, "Your own pocket" if is_personal else str(entity["name"]), result, UiFactory.HEADING)
	_build_products(card, entity, result)
	var lines: Dictionary = engine.get_result_lines(entity)
	var reasons: Array = lines.keys()
	reasons.sort_custom(func(first: String, second: String) -> bool: return float(lines[first]) > float(lines[second]))
	for reason: String in reasons:
		_add_row(card, _describe_reason(reason, entity, report), float(lines[reason]), &"")
	if lines.is_empty():
		card.add_child(UiFactory.label("No income and no costs.", UiFactory.MUTED))
	card.add_child(UiFactory.label(_describe_cash(engine, entity), UiFactory.MUTED, true))


## Products carry their own costs. What is left belongs to the company as a whole.
static func _build_products(card: BoxContainer, entity: Dictionary, result: float) -> void:
	var rest: float = result
	for product: Dictionary in entity["products"]:
		var profit: float = float(product["sales"]) - float(product["cost"])
		rest -= profit
		_add_row(card, "%s: sold %s, cost %s" % [
			product["name"], UiFactory.money(float(product["sales"])), UiFactory.money(float(product["cost"]))
		], profit, &"StrongLabel")
	if not (entity["products"] as Array).is_empty():
		if roundi(rest) != 0:
			_add_row(card, "Not part of a product", rest, &"StrongLabel")
		card.add_child(HSeparator.new())


static func _describe_reason(reason: String, entity: Dictionary, report: Dictionary) -> String:
	if not (entity["bills"] as Dictionary).has(reason):
		return reason.capitalize()
	var days: int = DayReportEngine.get_day_count(report)
	return "%s, %s" % [reason.capitalize(), "one day of the month" if days == 1 else "%d days of the month" % days]


static func _describe_cash(engine: DayReportEngine, entity: Dictionary) -> String:
	var text: String = "Cash %s, changed by %s." % [
		UiFactory.money(float(entity["cash"])), UiFactory.signed_money(engine.get_cash_change(entity))
	]
	var monthly: float = engine.get_monthly_paid(entity)
	var transfers: float = engine.get_transfers(entity)
	if roundi(monthly) != 0:
		text += " The month ended: %s of monthly bills and income are in it." % UiFactory.signed_money(monthly)
	elif not (entity["bills"] as Dictionary).is_empty():
		text += " Monthly bills are only paid when the month ends."
	if roundi(transfers) != 0:
		text += " %s is money that only moved, such as investments and dividends." % UiFactory.signed_money(transfers)
	return text


static func _add_row(parent: Node, text: String, amount: float, variation: StringName) -> void:
	var row: BoxContainer = UiFactory.box(false, 12)
	parent.add_child(row)
	row.add_child(UiFactory.label(text, variation, true))
	row.add_child(paint(UiFactory.label(UiFactory.signed_money(amount), variation), amount))


static func _name(line: Dictionary) -> String:
	return str(line["reason"]).capitalize()
