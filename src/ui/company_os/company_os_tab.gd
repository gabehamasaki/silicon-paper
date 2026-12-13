class_name CompanyOsTab
extends RefCounted
## One business page of Company OS. Fills a column from the session and asks for a redraw after acting.

## Set by CompanyOs. Redraws the window.
var refresh: Callable
## Set by CompanyOs. Opens the planning form.
var request_new_project: Callable
## Set by CompanyOs. Which half of a page with company and group content the station shows.
var scope: String = AccessRules.TAB_SCOPE_ALL
## Set by CompanyOs. True on the phone, where pages have little room and only tell the essentials.
var is_compact: bool = false


func build(_column: BoxContainer) -> void:
	pass


func _get_operations() -> CompanyOperations:
	return GameSession.current.operations


## Adds a card with a title row and returns the row, so that buttons can be appended to it.
func _add_row_card(column: BoxContainer, title: String, details: String) -> BoxContainer:
	var card: BoxContainer = UiFactory.card(column)
	var row: BoxContainer = UiFactory.box(false, 10)
	card.add_child(row)
	row.add_child(UiFactory.label(title, UiFactory.HEADING))
	row.add_child(UiFactory.spacer())
	card.add_child(UiFactory.label(details, UiFactory.MUTED, true))
	return row


func _add_action(row: Control, text: String, action: Callable, is_enabled: bool, is_primary: bool = false) -> Button:
	var button: Button = UiFactory.button(text, _run.bind(action), is_primary)
	button.disabled = not is_enabled
	row.add_child(button)
	return button


func _add_hint(column: BoxContainer, text: String) -> void:
	column.add_child(UiFactory.label(text, UiFactory.MUTED, true))


func _run(action: Callable) -> void:
	action.call()
	refresh.call()
