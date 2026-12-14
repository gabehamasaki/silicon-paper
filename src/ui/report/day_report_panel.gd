class_name DayReportPanel
extends ModalPanel
## The books of the day that just ended. Opens at midnight, or from the phone for any day before.

const SETTING: String = "day_report"
const WINDOW: Vector2 = Vector2(820.0, 640.0)

## What is shown. Several days at once after a routine.
var _days: Array[Dictionary] = []


func _init() -> void:
	window_size = WINDOW


## Everything that happened since the last report, in one.
func open_unseen() -> void:
	var reports: DayReportEngine = GameSession.current.reports
	_days = reports.get_unseen()
	reports.mark_seen()
	open()


func open_day(day_number: int) -> void:
	for report: Dictionary in GameSession.current.reports.reports:
		if int(report["day_number"]) == day_number:
			_days = [report]
			open()


func _rebuild() -> void:
	UiFactory.clear(_body)
	var report: Dictionary = DayReportEngine.merge(_days)
	_title_label.text = DayReportView.get_title(report)
	DayReportView.build(_add_scroll_column(_body), report)
	_build_buttons()


func _build_buttons() -> void:
	var reports: Array[Dictionary] = GameSession.current.reports.reports
	var row: BoxContainer = UiFactory.box(false, 12)
	_body.add_child(row)
	var last_number: int = int(_days[-1]["day_number"])
	if _days.size() > 1:
		row.add_child(UiFactory.button("Day by day", _show_day.bind(last_number)))
	else:
		_add_step(row, "Day before", last_number - 1, last_number > int(reports[0]["day_number"]))
		_add_step(row, "Day after", last_number + 1, last_number < int(reports[-1]["day_number"]))
	row.add_child(UiFactory.spacer())
	var toggle: CheckButton = CheckButton.new()
	toggle.text = "Show at midnight"
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.set_pressed_no_signal(GameSettings.is_on(SETTING))
	toggle.toggled.connect(_on_toggled)
	row.add_child(toggle)
	row.add_child(UiFactory.button("Continue  [Enter]", close, true))


func _add_step(row: BoxContainer, text: String, day_number: int, is_possible: bool) -> void:
	var button: Button = UiFactory.button(text, _show_day.bind(day_number))
	button.disabled = not is_possible
	row.add_child(button)


## Buttons must not be freed while they still emit their signal.
func _show_day(day_number: int) -> void:
	open_day.call_deferred(day_number)


func _on_toggled(is_on: bool) -> void:
	GameSettings.set_value(SETTING, is_on)
	GameSettings.save()
