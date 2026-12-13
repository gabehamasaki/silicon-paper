class_name AwardsPanel
extends ModalPanel
## The Pixel Awards on stage. Opens one envelope per category.

const TROPHY_SIZE: float = 72.0

var _category_index: int = 0
var _is_revealed: bool = false


func open_ceremony() -> void:
	_category_index = 0
	_is_revealed = false
	open()


func _rebuild() -> void:
	UiFactory.clear(_body)
	var awards: AwardsEngine = GameSession.current.operations.awards
	_title_label.text = awards.get_display_name()
	if awards.nominations.is_empty():
		_body.add_child(UiFactory.label("The stage is empty. Come back in December."))
		return
	var category: Dictionary = awards.get_categories()[_category_index]
	var heading: BoxContainer = UiFactory.box(false, 14)
	_body.add_child(heading)
	heading.add_child(UiFactory.label(str(category["label"]), UiFactory.TITLE))
	GameArt.lead(heading, GameArt.TROPHIES, str(category["winner_rewards"]["trophy_item_id"]), TROPHY_SIZE)
	var column: BoxContainer = _add_scroll_column(_body)
	var nominees: Array = awards.nominations[category["category_id"]]
	if nominees.is_empty():
		column.add_child(UiFactory.label("Nobody qualified this year. Awkward applause.", UiFactory.MUTED))
	# Listed by name, because the engine keeps the winner first.
	var listed: Array = nominees.duplicate()
	listed.sort_custom(func(first: Dictionary, second: Dictionary) -> bool: return str(first["name"]) < str(second["name"]))
	for nominee: Dictionary in listed:
		var card: BoxContainer = UiFactory.card(column)
		var row: BoxContainer = UiFactory.box(false, 10)
		card.add_child(row)
		row.add_child(UiFactory.label(str(nominee["name"]), UiFactory.HEADING))
		row.add_child(UiFactory.label(str(nominee["studio"]), UiFactory.MUTED))
		row.add_child(UiFactory.spacer())
		if not str(nominee["project_id"]).is_empty():
			row.add_child(UiFactory.label("Your product"))
		if _is_revealed and nominee == nominees[0]:
			row.add_child(UiFactory.label("WINNER", &"CashLabel"))
	var is_last: bool = _category_index == awards.get_categories().size() - 1
	var text: String = "Open the envelope"
	if _is_revealed:
		text = "Leave the stage" if is_last else "Next category"
	_body.add_child(UiFactory.button(text, _on_next_pressed, true))


func _on_next_pressed() -> void:
	var operations: CompanyOperations = GameSession.current.operations
	if not _is_revealed:
		operations.hold_ceremony()
		_is_revealed = true
	elif _category_index < operations.awards.get_categories().size() - 1:
		_category_index += 1
		_is_revealed = false
	else:
		close()
		return
	_rebuild.call_deferred()
