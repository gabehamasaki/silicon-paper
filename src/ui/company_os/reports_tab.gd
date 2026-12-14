class_name ReportsTab
extends CompanyOsTab
## How today is going so far, and the books of the days before.

## Set by CompanyOs. Opens the report of a day.
var request_report: Callable


func build(column: BoxContainer) -> void:
	var engine: DayReportEngine = GameSession.current.reports
	column.add_child(UiFactory.label("Today until now", UiFactory.HEADING))
	DayReportView.build(column, engine.get_running())
	column.add_child(UiFactory.label("Days before", UiFactory.HEADING))
	if engine.reports.is_empty():
		_add_hint(column, "The first report is written at midnight.")
	for index: int in range(engine.reports.size() - 1, -1, -1):
		var report: Dictionary = engine.reports[index]
		var row: BoxContainer = UiFactory.box(false, 10)
		UiFactory.card(column).add_child(row)
		row.add_child(UiFactory.label(DayReportView.get_title(report), &"", true))
		var result: float = DayReportView.get_headline_result(report)
		row.add_child(DayReportView.paint(UiFactory.label(UiFactory.signed_money(result), &"StrongLabel"), result))
		row.add_child(UiFactory.button("Open", request_report.bind(int(report["day_number"]))))
