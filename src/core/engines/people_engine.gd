class_name PeopleEngine
extends RefCounted
## The residents of the city: who the founder met, who is in their contacts and who can be talked into a job.
## Who they are comes from data/people.json. Trust is kept with the trust of all other characters.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["records"]

const CATALOG: String = "people"
const TALK_CATALOG: String = "people_talk"
const STATUS_LOOKING: String = "looking"
## Career counters. Missions and milestones read them.
const STAT_MET: String = "people_met"
const STAT_CONTACTS: String = "contacts_saved"
const STAT_STREET_HIRES: String = "street_hires"
## Flags of the founder that close a topic of the conversation.
const FLAG_ABOUT: String = "knows:"
const FLAG_CONTACT: String = "contact:"
## Keys of a record. Days count from the start of the game.
const MET_DAY: String = "met_day"
const SAVED_DAY: String = "saved_day"
const HELLO_DAY: String = "hello_day"
const WAVE_DAY: String = "wave_day"
const COMPANY: String = "company_id"

## Maps a person id to what the founder knows about them. Nobody is in here before they were met.
var records: Dictionary = {}

## Goes up whenever something a page shows changed. Never saved.
var revision: int = 0

var _session: GameSession
var _rules: Dictionary
var _people: Array[Dictionary] = []
var _by_id: Dictionary[String, Dictionary] = {}
## Who waits at the meeting place, and on which day. One person at a time, never saved.
var _waiting_id: String = ""
var _waiting_day: int = 0


func _init(session: GameSession) -> void:
	_session = session
	_rules = DataLoader.get_section(CATALOG, "rules")
	_people = DataLoader.get_entries(CATALOG, "people")
	for person: Dictionary in _people:
		_by_id[str(person["person_id"])] = person


# --- Who is who --------------------------------------------------------------------------------


func get_all() -> Array[Dictionary]:
	return _people


func get_rules() -> Dictionary:
	return _rules


## Returns an empty dictionary for an unknown id.
func get_person(person_id: String) -> Dictionary:
	return _by_id.get(person_id, {})


func is_resident(person_id: String) -> bool:
	return _by_id.has(person_id)


func get_community_people(community_id: String) -> Array[Dictionary]:
	return _people.filter(func(person: Dictionary) -> bool: return person["community_id"] == community_id)


func get_role_label(person: Dictionary) -> String:
	return str(_session.operations.staff.get_role(str(person["role_id"]))["label"])


func get_tier_label(person: Dictionary) -> String:
	return str(_session.operations.staff.get_tier(str(person["tier_id"]))["label"])


## Name, role and appearance of anybody the founder can talk to, residents as well as data/npcs.json.
func get_character(npc_id: String) -> Dictionary:
	if not is_resident(npc_id):
		return DataLoader.find_entry("npcs", "npcs", "npc_id", npc_id)
	var person: Dictionary = get_person(npc_id)
	return {
		"npc_id": npc_id, "name": person["name"], "appearance": person["appearance"],
		"role": "%s %s" % [get_tier_label(person), get_role_label(person)],
	}


## Part of the city the daily walk of this person leads through.
func get_usual_area_name(person: Dictionary) -> String:
	var routes: Array = DataLoader.get_section(CityMap.CATALOG_NAME, "crowd")["routes"]
	var route: Dictionary = routes[int(person["route"]) % routes.size()]
	return CityMap.get_area_name(str(route["area_id"]))


# --- Knowing people ----------------------------------------------------------------------------


func is_met(person_id: String) -> bool:
	return records.has(person_id)


func meet(person_id: String) -> void:
	if not is_resident(person_id) or is_met(person_id):
		return
	records[person_id] = {MET_DAY: _session.get_day_number()}
	revision += 1
	_session.record_stat(STAT_MET, 1.0)


func has_contact(person_id: String) -> bool:
	return get_record(person_id).has(SAVED_DAY)


func get_record(person_id: String) -> Dictionary:
	return records.get(person_id, {})


## Everybody in the phone book, the most trusted first.
func get_contacts() -> Array[Dictionary]:
	var contacts: Array[Dictionary] = _people.filter(
		func(person: Dictionary) -> bool: return has_contact(str(person["person_id"]))
	)
	contacts.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var left_trust: int = _session.get_trust(str(left["person_id"]))
		var right_trust: int = _session.get_trust(str(right["person_id"]))
		return left_trust > right_trust if left_trust != right_trust else str(left["name"]) < str(right["name"])
	)
	return contacts


## People the founder talked to without asking for a number.
func get_acquaintances() -> Array[Dictionary]:
	return _people.filter(func(person: Dictionary) -> bool:
		return is_met(str(person["person_id"])) and not has_contact(str(person["person_id"]))
	)


func save_contact(person_id: String) -> void:
	if not is_resident(person_id) or has_contact(person_id):
		return
	meet(person_id)
	var old_level: String = get_network_level()["label"]
	records[person_id][SAVED_DAY] = _session.get_day_number()
	_session.founder.story_flags[FLAG_CONTACT + person_id] = _session.get_day_number()
	revision += 1
	_session.rebuild_effects()
	_session.post_alert(GameSession.SEVERITY_SUCCESS, "Contact saved", str(get_person(person_id)["name"]))
	var level: Dictionary = get_network_level()
	if level["label"] != old_level:
		_session.post_alert(GameSession.SEVERITY_SUCCESS, "Your network grows", str(level["label"]))
	_session.record_stat(STAT_CONTACTS, 1.0)


## They forget nothing, but the number is gone until the founder asks again.
func remove_contact(person_id: String) -> void:
	if not has_contact(person_id):
		return
	(records[person_id] as Dictionary).erase(SAVED_DAY)
	_session.founder.story_flags.erase(FLAG_CONTACT + person_id)
	if _waiting_id == person_id:
		_waiting_id = ""
	revision += 1
	_session.rebuild_effects()


## The highest level the number of contacts reaches.
func get_network_level() -> Dictionary:
	var count: int = get_contacts().size()
	var reached: Dictionary = {}
	for level: Dictionary in DataLoader.get_entries(CATALOG, "network_levels"):
		if count >= int(level["contacts"]):
			reached = level
	return reached


## Returns an empty dictionary at the highest level.
func get_next_network_level() -> Dictionary:
	for level: Dictionary in DataLoader.get_entries(CATALOG, "network_levels"):
		if get_contacts().size() < int(level["contacts"]):
			return level
	return {}


func get_network_effects() -> Dictionary:
	return get_network_level()["effects"]


# --- On the phone ------------------------------------------------------------------------------


func can_say_hello(person_id: String) -> bool:
	return has_contact(person_id) and int(get_record(person_id).get(HELLO_DAY, 0)) != _session.get_day_number()


## Returns what they write back, or an empty string when the founder wrote today already.
func say_hello(person_id: String) -> String:
	if not can_say_hello(person_id):
		return ""
	records[person_id][HELLO_DAY] = _session.get_day_number()
	change_trust(person_id, "hello")
	revision += 1
	return pick(DataLoader.get_section(TALK_CATALOG, "phone")["hello"], person_id)


## A greeting on the street counts once a day.
func wave_back(person_id: String) -> void:
	if not is_met(person_id) or int(get_record(person_id).get(WAVE_DAY, 0)) == _session.get_day_number():
		return
	records[person_id][WAVE_DAY] = _session.get_day_number()
	change_trust(person_id, "wave")


## Returns why nobody can be asked to come over right now, or an empty string.
func get_meeting_blocker(person_id: String) -> String:
	var hour: int = GameState.world_clock.hour
	if not has_contact(person_id):
		return "Save the contact first."
	if hour < int(_rules["meeting_from_hour"]) or hour >= int(_rules["meeting_until_hour"]):
		return "Ask between %d:00 and %d:00." % [int(_rules["meeting_from_hour"]), int(_rules["meeting_until_hour"])]
	if is_waiting(person_id):
		return "Waiting for you at %s." % _rules["meeting_place"]["label"]
	return ""


## Asks a contact to the meeting place. Whoever waited there before goes back to their day.
func ask_to_meet(person_id: String) -> bool:
	if not get_meeting_blocker(person_id).is_empty():
		return false
	_waiting_id = person_id
	_waiting_day = _session.get_day_number()
	revision += 1
	return true


func is_waiting(person_id: String) -> bool:
	return not _waiting_id.is_empty() and _waiting_id == person_id and get_waiting_id() == person_id


## Who stands at the meeting place right now, or an empty string.
func get_waiting_id() -> String:
	var is_over: bool = GameState.world_clock.hour >= int(_rules["meeting_until_hour"])
	return "" if is_over or _waiting_day != _session.get_day_number() else _waiting_id


# --- Talking -----------------------------------------------------------------------------------


func create_dialogue(person_id: String) -> Dictionary:
	return PeopleTalk.new(_session, self).create(get_person(person_id))


## What a conversation with a resident changes besides the usual effects.
func apply(person_id: String, effects: Dictionary) -> void:
	match str(effects.get("person", "")):
		"save_contact":
			save_contact(person_id)
		"hire":
			hire(person_id, float(effects["salary_mult"]))


func change_trust(person_id: String, reason: String) -> void:
	_session.apply_effects(person_id, {"trust": int(_rules["trust"][reason])})


## The same choice all day, so nobody changes their mind between two sentences.
func pick(options: Array, person_id: String) -> String:
	return str(options[absi(hash("%s:%d" % [person_id, _session.get_day_number()])) % options.size()])


# --- Jobs --------------------------------------------------------------------------------------


## The company of the founder this person works for, or null.
func get_employer(person_id: String) -> CompanyData:
	var company: CompanyData = GameState.holding.get_company(str(get_record(person_id).get(COMPANY, "")))
	if company == null:
		return null
	# Large companies only know their heads by name, everybody else is part of a department.
	return company if company.get_employee(person_id) != null or company.is_departmental else null


func get_trust_to_hire(person: Dictionary) -> int:
	return int(_rules["hire_trust"][person["tier_id"]])


## The person as a candidate. The same person always brings the same skills.
func create_candidate(person_id: String, bargain_mult: float = 1.0) -> EmployeeData:
	var person: Dictionary = get_person(person_id)
	var candidate: EmployeeData = _session.operations.staff.create_known_person(person)
	var status_mult: float = float(_rules["salary_mult"][person["status"]])
	candidate.monthly_salary = snappedf(candidate.monthly_salary * status_mult * bargain_mult, 10.0)
	return candidate


## Returns why this person cannot join the company, or an empty string.
func get_hire_blocker(person_id: String, company: CompanyData) -> String:
	if get_employer(person_id) != null:
		return "Works for you already."
	var blocker: String = _session.operations.get_hiring_blocker(company)
	if blocker.is_empty() and _session.get_trust(person_id) < get_trust_to_hire(get_person(person_id)):
		return "Needs trust %d." % get_trust_to_hire(get_person(person_id))
	return blocker


## Knowing somebody saves the fee of the recruiter.
func hire(person_id: String, bargain_mult: float = 1.0, company: CompanyData = _session.operations.company) -> bool:
	if not is_resident(person_id) or not get_hire_blocker(person_id, company).is_empty():
		return false
	meet(person_id)
	records[person_id][COMPANY] = company.company_id
	_session.operations.welcome(create_candidate(person_id, bargain_mult), company)
	change_trust(person_id, "hired")
	revision += 1
	_session.record_stat(STAT_STREET_HIRES, 1.0)
	return true


## Notices who does not work for the founder anymore.
func update_jobs() -> void:
	for person_id: String in records:
		if (records[person_id] as Dictionary).has(COMPANY) and get_employer(person_id) == null:
			leave_company(person_id)


## Somebody was let go or quit. They are free again, and not happy about it.
func leave_company(person_id: String) -> void:
	if not get_record(person_id).has(COMPANY):
		return
	records[person_id].erase(COMPANY)
	change_trust(person_id, "let_go")
	revision += 1
