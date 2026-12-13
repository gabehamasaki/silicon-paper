class_name ReviewPanel
extends ModalPanel
## Launch day: what every outlet wrote about the product.

const GOOD_SCORE: float = 70.0
const POOR_SCORE: float = 50.0

var _project_id: String = ""


func open_project(project_id: String) -> void:
	_project_id = project_id
	open()


func _rebuild() -> void:
	UiFactory.clear(_body)
	var operations: CompanyOperations = GameSession.current.operations
	var project: ProjectData = operations.find_project_owner(_project_id).get_project(_project_id)
	_title_label.text = project.project_name
	var score_label: Label = UiFactory.label("Critics average  %d" % roundi(project.launch_score), UiFactory.TITLE)
	score_label.add_theme_color_override("font_color", _get_score_color(project.launch_score))
	_body.add_child(score_label)
	var rivals: Array[Dictionary] = operations.calendar.get_collisions(
		project.vertical_id, project.launch_month, project.launch_year
	)
	if not rivals.is_empty():
		_body.add_child(UiFactory.label(
			"Sharing the month with %s by %s cost some attention." % [rivals[0]["name"], rivals[0]["studio"]], UiFactory.MUTED, true
		))
	var column: BoxContainer = _add_scroll_column(_body)
	for review: Dictionary in project.reviews:
		var card: BoxContainer = UiFactory.card(column)
		var header: BoxContainer = UiFactory.box(false, 8)
		card.add_child(header)
		header.add_child(UiFactory.label(str(review["outlet"]), UiFactory.HEADING))
		GameArt.lead(header, GameArt.BRANDS, _get_outlet_id(str(review["outlet"])))
		header.add_child(UiFactory.spacer())
		header.add_child(UiFactory.label(str(review["score_text"]), UiFactory.HEADING))
		card.add_child(UiFactory.label("\"%s\"" % review["quote"], UiFactory.MUTED, true))


## Saved reviews only know the name of the outlet.
func _get_outlet_id(outlet_name: String) -> String:
	for outlet: Dictionary in DataLoader.get_entries("parody_registry", "press_outlets"):
		if outlet["name"] == outlet_name:
			return outlet["outlet_id"]
	return ""


func _get_score_color(score: float) -> Color:
	if score >= GOOD_SCORE:
		return Color("#10B981")
	return Color("#F59E0B") if score >= POOR_SCORE else Color("#F43F5E")
