class_name CommunityEngine
extends RefCounted
## Meetings of the communities of the city: when they take place, what the founder can do there and how
## well each community knows them. The calendar follows from data/community_events.json alone.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["standing", "visits", "reminders", "done_day", "done", "has_hinted"]

const CATALOG: String = "community_events"
const MINUTES_PER_HOUR: int = 60
const STAT_ATTENDED: String = "events_attended"
## Stands for the skill a community cares about.
const COMMUNITY_SKILL: String = "community"

## Map a community id to how well it knows the founder, and to the number of meetings they went to.
var standing: Dictionary = {}
var visits: Dictionary = {}
## Ids of the events the founder wants to be told about.
var reminders: Array = []
## What the founder did at a meeting on done_day. Entries: "event_id/activity_id".
var done_day: int = 0
var done: Array = []
## The player knows that meetings exist.
var has_hinted: bool = false

## Goes up whenever something a page shows changed. Never saved.
var revision: int = 0

var _session: GameSession
var _rules: Dictionary


func _init(session: GameSession) -> void:
	_session = session
	_rules = DataLoader.get_section(CATALOG, "rules")
	EventBus.hour_passed.connect(_on_hour_passed)


func disconnect_clock() -> void:
	EventBus.hour_passed.disconnect(_on_hour_passed)


# --- Calendar ----------------------------------------------------------------------------------


static func get_event(event_id: String) -> Dictionary:
	return DataLoader.find_entry(CATALOG, "events", "event_id", event_id)


static func get_community(community_id: String) -> Dictionary:
	return DataLoader.find_entry(CATALOG, "communities", "community_id", community_id)


static func get_place(event: Dictionary) -> Dictionary:
	return DataLoader.find_entry(CATALOG, "places", "place_id", str(event["place_id"]))


## Destination id of the closest metro station, for TravelEngine. Not every area has one of its own.
static func get_station_id(event: Dictionary) -> String:
	var place: Dictionary = get_place(event)
	return "%s/%s" % [TravelEngine.KIND_STATION, place.get("station_area_id", place["area_id"])]


static func takes_place_on(event: Dictionary, day: int) -> bool:
	return day >= int(event["first_day"]) and (day - int(event["first_day"])) % int(event["every_days"]) == 0


func get_rules() -> Dictionary:
	return _rules


## The meeting that is on right now, or an empty dictionary.
func get_current_event() -> Dictionary:
	for event: Dictionary in DataLoader.get_entries(CATALOG, "events"):
		if is_on(event):
			return event
	return {}


func is_on(event: Dictionary) -> bool:
	var hour: int = GameState.world_clock.hour
	return (
		takes_place_on(event, _session.get_day_number()) and hour >= int(event["from_hour"]) and hour < int(event["to_hour"])
	)


## Meetings of the next days, in order. Entries: { "event": Dictionary, "days": int until then }.
func get_upcoming() -> Array[Dictionary]:
	var upcoming: Array[Dictionary] = []
	for days: int in range(int(_rules["days_shown"])):
		for event: Dictionary in DataLoader.get_entries(CATALOG, "events"):
			var is_over: bool = days == 0 and GameState.world_clock.hour >= int(event["to_hour"])
			if takes_place_on(event, _session.get_day_number() + days) and not is_over:
				upcoming.append({"event": event, "days": days})
	return upcoming


## What a member answers when asked where their community meets.
func describe_next_meeting(community_id: String) -> String:
	var lines: Dictionary = DataLoader.get_section(PeopleEngine.TALK_CATALOG, "community_lines")
	for entry: Dictionary in get_upcoming():
		var event: Dictionary = entry["event"]
		if event["community_id"] == community_id:
			return str(lines["today" if int(entry["days"]) == 0 else "next"]).format({
				"community": get_community(community_id)["name"], "event": event["title"],
				"when": describe_days(int(entry["days"])), "place": get_place(event)["label"], "hour": int(event["from_hour"]),
			})
	return str(get_community(community_id)["about"])


static func describe_days(days: int) -> String:
	match days:
		0:
			return "today"
		1:
			return "tomorrow"
	return "in %d days" % days


func has_reminder(event_id: String) -> bool:
	return reminders.has(event_id)


func set_reminder(event_id: String, is_on_list: bool) -> void:
	reminders.erase(event_id)
	if is_on_list:
		reminders.append(event_id)
	revision += 1


func _on_hour_passed(hour: int, _day: int) -> void:
	_session.people.update_jobs()
	for event: Dictionary in DataLoader.get_entries(CATALOG, "events"):
		if not takes_place_on(event, _session.get_day_number()):
			continue
		var is_morning: bool = hour == mini(int(_rules["reminder_hour"]), int(event["from_hour"]) - 1)
		if has_reminder(str(event["event_id"])) and (is_morning or hour == int(event["from_hour"])):
			_session.post_alert(
				GameSession.SEVERITY_INFO, "%s %s" % [event["title"], "today" if is_morning else "starts now"], describe(event)
			)
		elif is_morning and not has_hinted:
			_session.post_alert(GameSession.SEVERITY_INFO, "%s today" % event["title"], _get_text("first_hint"))
			has_hinted = true


func describe(event: Dictionary) -> String:
	return _get_text("today").format({
		"event": event["title"], "from": int(event["from_hour"]), "to": int(event["to_hour"]), "place": get_place(event)["label"],
	})


# --- People ------------------------------------------------------------------------------------


## Ids of the residents at a meeting: its members, and a few people who are just curious.
func get_guest_ids(event: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for person: Dictionary in _session.people.get_community_people(str(event["community_id"])):
		ids.append(str(person["person_id"]))
	var everybody: Array[Dictionary] = _session.people.get_all()
	var index: int = absi(hash("%s:%d" % [event["event_id"], _session.get_day_number()])) % everybody.size()
	while ids.size() < mini(int(_rules["guests"]), everybody.size()):
		var person_id: String = everybody[index]["person_id"]
		if not ids.has(person_id):
			ids.append(person_id)
		index = (index + 1) % everybody.size()
	ids.erase(_session.people.get_waiting_id())
	return ids


func get_level(community_id: String) -> Dictionary:
	var reached: Dictionary = {}
	for level: Dictionary in DataLoader.get_entries(CATALOG, "levels"):
		if get_standing(community_id) >= int(level["standing"]):
			reached = level
	return reached


## Returns an empty dictionary at the highest level.
func get_next_level(community_id: String) -> Dictionary:
	for level: Dictionary in DataLoader.get_entries(CATALOG, "levels"):
		if get_standing(community_id) < int(level["standing"]):
			return level
	return {}


func get_standing(community_id: String) -> int:
	return int(standing.get(community_id, 0))


## Being known pays off everywhere, so the levels of all communities add up.
func get_effects() -> Array[Dictionary]:
	var effects: Array[Dictionary] = []
	for community: Dictionary in DataLoader.get_entries(CATALOG, "communities"):
		effects.append(get_level(str(community["community_id"]))["effects"])
	return effects


# --- Taking part -------------------------------------------------------------------------------


func get_activities(event: Dictionary) -> Array[Dictionary]:
	var activities: Array[Dictionary] = []
	for activity_id: String in event["activities"]:
		activities.append(DataLoader.find_entry(CATALOG, "activities", "activity_id", activity_id))
	return activities


func is_done(event_id: String, activity_id: String) -> bool:
	return done_day == _session.get_day_number() and done.has("%s/%s" % [event_id, activity_id])


## Returns why the founder cannot do this now, or an empty string.
func get_blocker(event: Dictionary, activity: Dictionary) -> String:
	if not is_on(event):
		return _get_text("wrong_time")
	if is_done(str(event["event_id"]), str(activity["activity_id"])):
		return _get_text("done")
	var clock: WorldClockState = GameState.world_clock
	if clock.hour * MINUTES_PER_HOUR + clock.minute + int(activity["minutes"]) > int(event["to_hour"]) * MINUTES_PER_HOUR:
		return _get_text("too_late")
	if bool(activity.get("needs_product", false)) and _get_latest_product() == null:
		return _get_text("no_product")
	var min_level: Dictionary = DataLoader.get_entries(CATALOG, "levels")[int(activity.get("min_level", 0))]
	if get_standing(str(event["community_id"])) < int(min_level["standing"]):
		return _get_text("level").format({"level": min_level["label"]})
	var skill_id: String = get_skill_id(event, activity)
	if _session.founder.get_skill(skill_id) < int(activity.get("min_skill", 0)):
		var labels: Dictionary = DataLoader.get_section("simulation_config", "founder")["skill_labels"]
		return _get_text("skill").format({"skill": labels[skill_id], "value": int(activity["min_skill"])})
	if _session.founder.energy + float(activity["energy"]) < float(_rules["energy_floor"]):
		return _get_text("too_tired")
	return ""


## The skill an activity asks for and teaches.
static func get_skill_id(event: Dictionary, activity: Dictionary) -> String:
	var skill_id: String = activity.get("skill", COMMUNITY_SKILL)
	return str(get_community(str(event["community_id"]))["skill_id"]) if skill_id == COMMUNITY_SKILL else skill_id


## Spends the time, hands out what it brings and returns what happened. Empty when it was not possible.
func take_part(event_id: String, activity_id: String) -> String:
	var event: Dictionary = get_event(event_id)
	var activity: Dictionary = DataLoader.find_entry(CATALOG, "activities", "activity_id", activity_id)
	if event.is_empty() or activity.is_empty() or not get_blocker(event, activity).is_empty():
		return ""
	var today: int = _session.get_day_number()
	if done_day != today:
		done_day = today
		done.clear()
	if not done.any(func(entry: String) -> bool: return entry.begins_with(event_id + "/")):
		visits[event["community_id"]] = int(visits.get(event["community_id"], 0)) + 1
		_session.record_stat(STAT_ATTENDED, 1.0)
	done.append("%s/%s" % [event_id, activity_id])
	var guests: Array[String] = get_guest_ids(event)
	var met: PackedStringArray = _introduce(guests, int(activity.get("introductions", 0)))
	for person_id: String in guests:
		# A room remembers a face. Friendships still need a conversation.
		if activity.has("guest_trust") and _session.people.is_met(person_id):
			_session.apply_effects(person_id, {"trust": int(activity["guest_trust"])})
	_session.apply_effects("", {
		"xp": {get_skill_id(event, activity): float(activity["xp"])}, "reputation": float(activity.get("reputation", 0.0)),
		"energy": float(activity["energy"]), "focus": float(activity["focus"]), "stress": float(activity["stress"]),
	})
	if activity.has("cash"):
		_session.change_cash(float(activity["cash"]), "community_grant")
	var product: ProjectData = _get_latest_product()
	if activity.has("company_reputation"):
		_session.operations.change_reputation(
			float(activity["company_reputation"]), _session.operations.find_project_owner(product.project_id)
		)
	_add_standing(str(event["community_id"]), int(activity["standing"]))
	has_hinted = true
	revision += 1
	SimulationClock.advance_minutes(int(activity["minutes"]))
	return str(activity["result"]).format({
		"people": " and ".join(met) if not met.is_empty() else "everybody you already knew, and their dogs",
		"product": product.project_name if product != null else "",
	})


func _introduce(guests: Array[String], count: int) -> PackedStringArray:
	var names: PackedStringArray = []
	for person_id: String in guests:
		if names.size() >= count:
			break
		if not _session.people.is_met(person_id):
			_session.people.meet(person_id)
			names.append(str(_session.people.get_person(person_id)["name"]))
	return names


func _add_standing(community_id: String, amount: int) -> void:
	var old_label: String = get_level(community_id)["label"]
	standing[community_id] = get_standing(community_id) + amount
	var label: String = get_level(community_id)["label"]
	if label != old_label:
		_session.rebuild_effects()
		_session.post_alert(
			GameSession.SEVERITY_SUCCESS, label,
			_get_text("level_up").format({"community": get_community(community_id)["name"], "level": label})
		)


## The newest product of any company of the founder.
func _get_latest_product() -> ProjectData:
	for company: CompanyData in GameState.holding.companies:
		if not company.launched_products.is_empty():
			return company.launched_products.back()
	return null


func _get_text(text_id: String) -> String:
	return str(DataLoader.get_section(CATALOG, "texts")[text_id])
