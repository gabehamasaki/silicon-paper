class_name CommunityPanel
extends ModalPanel
## The window of a community meeting: what there is to do, what it costs and what came of it.

## The founder did something, so the world can show the gesture that belongs to it.
signal took_part(animation: StringName)

const WINDOW: Vector2 = Vector2(900.0, 640.0)
const GESTURE_SECONDS: float = 3.0
const ICON_SIZE: float = 40.0
const BAR_HEIGHT: float = 10.0
const BAR_WIDTH: float = 220.0

var _event_id: String = ""
## What the last activity led to.
var _result: String = ""
var _gesture: StringName = &""


func _init() -> void:
	window_size = WINDOW


func open_event(event_id: String) -> void:
	_event_id = event_id
	_result = ""
	_gesture = &""
	open()


func close() -> void:
	var was_visible: bool = visible
	super()
	if was_visible and not _gesture.is_empty():
		took_part.emit(_gesture)


func _rebuild() -> void:
	UiFactory.clear(_body)
	var session: GameSession = GameSession.current
	var communities: CommunityEngine = session.communities
	var event: Dictionary = CommunityEngine.get_event(_event_id)
	var community: Dictionary = CommunityEngine.get_community(str(event["community_id"]))
	_title_label.text = event["title"]
	_build_header(communities, event, community)
	if not _result.is_empty():
		UiFactory.card(_body).add_child(UiFactory.label(_result, &"StrongLabel", true))
	var column: BoxContainer = _add_scroll_column(_body)
	for activity: Dictionary in communities.get_activities(event):
		_build_activity(column, communities, event, activity)


func _build_header(communities: CommunityEngine, event: Dictionary, community: Dictionary) -> void:
	var community_id: String = community["community_id"]
	var row: BoxContainer = UiFactory.box(false, 14)
	_body.add_child(row)
	row.add_child(UiIcons.rect(str(community["icon"]), ICON_SIZE, Color(str(community["color"]))))
	var texts: BoxContainer = UiFactory.box(true, 2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	texts.add_child(UiFactory.label(str(community["name"]), UiFactory.HEADING))
	texts.add_child(UiFactory.label(str(event["description"]), UiFactory.MUTED, true))
	var standing: BoxContainer = UiFactory.box(true, 4)
	standing.custom_minimum_size.x = BAR_WIDTH
	row.add_child(standing)
	standing.add_child(UiFactory.label(str(communities.get_level(community_id)["label"]), &"StrongLabel"))
	var next: Dictionary = communities.get_next_level(community_id)
	if not next.is_empty():
		var bar: ProgressBar = UiFactory.progress_bar(&"EnergyBar", BAR_HEIGHT)
		bar.max_value = float(next["standing"])
		bar.value = communities.get_standing(community_id)
		standing.add_child(bar)
		standing.add_child(UiFactory.label(
			"%d of %d to %s" % [communities.get_standing(community_id), int(next["standing"]), next["label"]], UiFactory.MUTED
		))


func _build_activity(
	column: BoxContainer, communities: CommunityEngine, event: Dictionary, activity: Dictionary
) -> void:
	var blocker: String = communities.get_blocker(event, activity)
	var card: BoxContainer = UiFactory.card(column)
	var row: BoxContainer = UiFactory.box(false, 10)
	card.add_child(row)
	row.add_child(UiFactory.label(str(activity["label"]), UiFactory.HEADING))
	row.add_child(UiFactory.spacer())
	row.add_child(UiFactory.label("%d minutes" % int(activity["minutes"]), UiFactory.MUTED))
	var button: Button = UiFactory.button("Do it", _on_activity_pressed.bind(str(activity["activity_id"])), true)
	button.disabled = not blocker.is_empty()
	row.add_child(button)
	card.add_child(UiFactory.label(str(activity["details"]), UiFactory.MUTED, true))
	card.add_child(UiFactory.label(
		blocker if not blocker.is_empty() else _describe(event, activity), &"" if blocker.is_empty() else UiFactory.MUTED, true
	))


func _describe(event: Dictionary, activity: Dictionary) -> String:
	var parts: PackedStringArray = [
		"%s +%d XP" % [UiFactory.skill_label(CommunityEngine.get_skill_id(event, activity)), int(activity["xp"])]
	]
	for vital: String in ["energy", "focus", "stress"]:
		if int(activity[vital]) != 0:
			parts.append("%s %+d" % [vital.capitalize(), int(activity[vital])])
	if activity.has("reputation"):
		parts.append("Reputation +%d" % int(activity["reputation"]))
	if activity.has("company_reputation"):
		parts.append("Company reputation +%d" % int(activity["company_reputation"]))
	if activity.has("cash"):
		parts.append("+%s" % UiFactory.money(float(activity["cash"])))
	return ",  ".join(parts)


func _on_activity_pressed(activity_id: String) -> void:
	var activity: Dictionary = DataLoader.find_entry(CommunityEngine.CATALOG, "activities", "activity_id", activity_id)
	_result = GameSession.current.communities.take_part(_event_id, activity_id)
	if not _result.is_empty():
		_gesture = StringName(str(activity["animation"]))
	_rebuild()
