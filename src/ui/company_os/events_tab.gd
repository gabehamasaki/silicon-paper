class_name EventsTab
extends CompanyOsTab
## What the communities of the city do in the next days, and how well each of them knows the founder.

const ICON_SIZE: float = 30.0
const BAR_HEIGHT: float = 8.0
const METRO: String = "metro"

## Set by CompanyOs. Leaves with a mode id and a destination id.
var request_travel: Callable


func build(column: BoxContainer) -> void:
	var session: GameSession = GameSession.current
	var communities: CommunityEngine = session.communities
	var map: CityMapView = CityMapView.new()
	map.marker = session.travel.get_map_place()
	column.add_child(map)
	for entry: Dictionary in communities.get_upcoming():
		var event: Dictionary = entry["event"]
		if int(entry["days"]) == 0:
			map.pins.append({
				"place": CityMap.to_place(CommunityEngine.get_place(event)["at"]),
				"color": Color(str(CommunityEngine.get_community(str(event["community_id"]))["color"])),
			})
		_build_event(column, session, event, int(entry["days"]))
	column.add_child(UiFactory.label("Communities", UiFactory.HEADING))
	_add_hint(column, "Going there makes you known. Being known brings better contracts.")
	for community: Dictionary in DataLoader.get_entries(CommunityEngine.CATALOG, "communities"):
		_build_community(column, communities, community)


func _build_event(column: BoxContainer, session: GameSession, event: Dictionary, days: int) -> void:
	var event_id: String = event["event_id"]
	var communities: CommunityEngine = session.communities
	var community: Dictionary = CommunityEngine.get_community(str(event["community_id"]))
	var place: Dictionary = CommunityEngine.get_place(event)
	var card: BoxContainer = UiFactory.card(column)
	var header: BoxContainer = UiFactory.box(false, 12)
	card.add_child(header)
	header.add_child(UiIcons.rect(str(community["icon"]), ICON_SIZE, Color(str(community["color"]))))
	var titles: BoxContainer = UiFactory.box(true, 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(UiFactory.label(str(event["title"]), &"StrongLabel", true))
	var when: String = "Right now" if communities.is_on(event) else CommunityEngine.describe_days(days).capitalize()
	titles.add_child(UiFactory.label(
		"%s, %d:00 to %d:00" % [when, int(event["from_hour"]), int(event["to_hour"])], UiFactory.MUTED, true
	))
	card.add_child(UiFactory.label(
		"%s  At %s, %s." % [event["description"], place["label"], CityMap.get_area_name(str(place["area_id"]))], UiFactory.MUTED, true
	))
	var actions: HFlowContainer = HFlowContainer.new()
	card.add_child(actions)
	var is_reminded: bool = communities.has_reminder(event_id)
	_add_action(
		actions, "Reminder is on" if is_reminded else "Remind me", communities.set_reminder.bind(event_id, not is_reminded), true
	)
	if days > 0:
		return
	var destination_id: String = CommunityEngine.get_station_id(event)
	var destination: Dictionary = session.travel.get_destination(METRO, destination_id)
	if destination.is_empty():
		return
	var blocker: String = session.travel.get_blocker(METRO, destination)
	var button: Button = UiFactory.button("Take the metro", request_travel.bind(METRO, destination_id), true)
	button.disabled = not blocker.is_empty()
	button.tooltip_text = blocker
	actions.add_child(button)


func _build_community(column: BoxContainer, communities: CommunityEngine, community: Dictionary) -> void:
	var community_id: String = community["community_id"]
	var next: Dictionary = communities.get_next_level(community_id)
	var card: BoxContainer = UiFactory.card(column)
	var header: BoxContainer = UiFactory.box(false, 12)
	card.add_child(header)
	header.add_child(UiIcons.rect(str(community["icon"]), ICON_SIZE, Color(str(community["color"]))))
	var title: Label = UiFactory.label(str(community["name"]), &"StrongLabel", true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(UiFactory.label(str(communities.get_level(community_id)["label"])))
	card.add_child(UiFactory.label(str(community["about"]), UiFactory.MUTED, true))
	if not next.is_empty():
		var bar: ProgressBar = UiFactory.progress_bar(&"EnergyBar", BAR_HEIGHT)
		bar.max_value = float(next["standing"])
		bar.value = communities.get_standing(community_id)
		card.add_child(bar)
