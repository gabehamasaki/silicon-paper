extends HeadlessTestCase
## Meetings of the communities: when they happen, what they bring and what they look like in the city.

const JAM: String = "weekend_jam"
const MINUTES_PER_HOUR: int = 60

var _session: GameSession
var _communities: CommunityEngine


func before_each() -> void:
	SimulationClock.stop()
	GameSession.end_current()
	GameSession.start_new("Test Founder", "garage_hacker", {}, 7)
	_session = GameSession.current
	_communities = _session.communities


func test_the_calendar_is_consistent() -> bool:
	var visited: Dictionary = {}
	var actor: BaseActor3D = WorldLocation.ACTOR_SCENE.instantiate() as BaseActor3D
	tree.root.add_child(actor)
	var player: AnimationPlayer = actor.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for event: Dictionary in DataLoader.get_entries(CommunityEngine.CATALOG, "events"):
		var event_id: String = event["event_id"]
		check(not CommunityEngine.get_community(str(event["community_id"])).is_empty(), "%s has a host" % event_id)
		check(not CommunityEngine.get_place(event).is_empty(), "%s has a place" % event_id)
		check(int(event["from_hour"]) < int(event["to_hour"]), "%s has an end" % event_id)
		check(_communities.get_activities(event).size() >= 3, "%s offers a choice" % event_id)
		for activity: Dictionary in _communities.get_activities(event):
			check(not activity.is_empty(), "%s knows its activities" % event_id)
			check(not RigAnimations.resolve(player, StringName(str(activity["animation"]))).is_empty(), "%s can be shown" % activity["label"])
		visited[event["community_id"]] = true
		var destination: String = CommunityEngine.get_station_id(event)
		check(not _session.travel.get_destination(EventsTab.METRO, destination).is_empty(), "The metro goes to %s" % event_id)
	actor.free()
	check_equal(visited.size(), DataLoader.get_entries(CommunityEngine.CATALOG, "communities").size(), "Every community meets")
	for day: int in range(1, 40):
		var events: Array[Dictionary] = DataLoader.get_entries(CommunityEngine.CATALOG, "events").filter(
			func(event: Dictionary) -> bool: return CommunityEngine.takes_place_on(event, day)
		)
		for first: int in range(events.size()):
			for second: int in range(first + 1, events.size()):
				check(
					int(events[first]["to_hour"]) <= int(events[second]["from_hour"])
					or int(events[second]["to_hour"]) <= int(events[first]["from_hour"]),
					"Nothing overlaps on day %d" % day
				)
	return true


func test_taking_part_brings_something() -> bool:
	var event: Dictionary = CommunityEngine.get_event(JAM)
	var activity: Dictionary = _find_activity(event, "introductions")
	var activity_id: String = activity["activity_id"]
	check_equal(_communities.take_part(JAM, activity_id), "", "Nobody is there on the wrong day")
	_go_to(event)
	var minutes: int = _get_minutes()
	var energy: float = _session.founder.energy
	var result: String = _communities.take_part(JAM, activity_id)
	check(not result.is_empty() and not result.contains("{"), "Something happened: %s" % result)
	check_equal(_get_minutes() - minutes, int(activity["minutes"]), "It took its time")
	check(_session.founder.energy < energy, "And energy")
	check_equal(_session.people.get_acquaintances().size(), int(activity["introductions"]), "New people are known")
	check(_communities.get_standing(str(event["community_id"])) > 0, "And they remember the founder")
	check(_communities.is_done(JAM, activity_id), "Once is enough")
	check_equal(_communities.take_part(JAM, activity_id), "", "Really")
	check_equal(float(_session.founder.career_stats.get(CommunityEngine.STAT_ATTENDED, 0.0)), 1.0, "One visit")
	return true


func test_a_community_opens_up_with_time() -> bool:
	var event: Dictionary = CommunityEngine.get_event(JAM)
	var community_id: String = event["community_id"]
	var levels: Array[Dictionary] = DataLoader.get_entries(CommunityEngine.CATALOG, "levels")
	check(_communities.get_effects().all(func(effects: Dictionary) -> bool: return effects.is_empty()), "Strangers get nothing")
	_communities.standing[community_id] = int(levels[levels.size() - 1]["standing"])
	check_equal(_communities.get_level(community_id)["label"], levels[levels.size() - 1]["label"], "The top")
	check(_communities.get_next_level(community_id).is_empty(), "Nothing comes after it")
	check(_communities.get_effects().any(func(effects: Dictionary) -> bool: return not effects.is_empty()), "Friends help")
	return true


func test_a_reminder_rings() -> bool:
	var event: Dictionary = CommunityEngine.get_event(JAM)
	_communities.set_reminder(JAM, true)
	check(_communities.has_reminder(JAM), "It is on")
	var alerts: Array[String] = []
	var listener: Callable = func(_severity: String, title: String, _text: String) -> void: alerts.append(title)
	EventBus.market_alert_posted.connect(listener)
	for hour: int in range(int(event["first_day"]) * 24):
		SimulationClock.advance_minutes(MINUTES_PER_HOUR)
	EventBus.market_alert_posted.disconnect(listener)
	check(alerts.any(func(title: String) -> bool: return title.contains(str(event["title"]))), "And rings: %s" % [alerts])
	return true


func test_every_meeting_stands_in_the_city() -> bool:
	var city: CityLocation = (load(str(SceneManager.find_location("city")["scene"])) as PackedScene).instantiate() as CityLocation
	tree.root.add_child(city)
	for event: Dictionary in DataLoader.get_entries(CommunityEngine.CATALOG, "events"):
		_go_to(event)
		city.update_posts()
		check_equal(city.get_gathering().event_id, str(event["event_id"]), "%s is built" % event["title"])
		var guests: Array[String] = _communities.get_guest_ids(event)
		check(guests.size() >= 4, "%s has guests" % event["title"])
		var posts: Dictionary[String, Dictionary] = city.get_gathering().get_posts(event, guests)
		for person_id: String in posts:
			check(city.get_crowd().get_resident(person_id).is_at_post(), "%s is at %s" % [person_id, event["title"]])
	_go_to(CommunityEngine.get_event("open_critique"))
	city.update_posts()
	var fader: CityFader = city.get_fader()
	var to_camera: Vector3 = Basis.from_euler(Vector3(deg_to_rad(-32.0), deg_to_rad(45.0), 0.0)).z
	var place: Vector2 = CityMap.to_place(CommunityEngine.get_place(CommunityEngine.get_event("open_critique"))["at"])
	var studios: Node3D = city.get_node("Buildings/creative_studios") as Node3D
	fader.look(Vector3(place.x, 0.0, place.y + 2.0), to_camera)
	fader.advance(1.0)
	check(fader.get_amount(studios) > 0.5, "No building hides the stage from a guest")
	GameState.world_clock.hour = 3
	city.update_posts()
	check_equal(city.get_gathering().event_id, "", "At night it is gone")
	for person_id: String in [_session.people.get_all()[0]["person_id"]]:
		check(not city.get_crowd().get_resident(person_id).is_at_post(), "And people go on")
	city.free()
	return true


func test_the_window_of_a_meeting() -> bool:
	var panel: CommunityPanel = CommunityPanel.new()
	tree.root.add_child(panel)
	var event: Dictionary = CommunityEngine.get_event(JAM)
	_go_to(event)
	var gestures: Array[StringName] = []
	panel.took_part.connect(func(animation: StringName) -> void: gestures.append(animation))
	panel.open_event(JAM)
	check(panel.visible, "It opens")
	panel.close()
	check(gestures.is_empty(), "Looking is free")
	panel.open_event(JAM)
	panel._on_activity_pressed(str(_find_activity(event, "introductions")["activity_id"]))
	panel.close()
	check_equal(gestures.size(), 1, "Whoever takes part shows it")
	panel.free()
	return true


func _go_to(event: Dictionary) -> void:
	_session._day_number = int(event["first_day"])
	GameState.world_clock.hour = int(event["from_hour"])
	GameState.world_clock.minute = 0


func _get_minutes() -> int:
	return GameState.world_clock.hour * MINUTES_PER_HOUR + GameState.world_clock.minute


func _find_activity(event: Dictionary, key: String) -> Dictionary:
	for activity: Dictionary in _communities.get_activities(event):
		if int(activity.get(key, 0)) > 0:
			return activity
	return {}
