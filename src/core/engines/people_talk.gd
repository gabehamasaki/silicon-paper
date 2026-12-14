class_name PeopleTalk
extends RefCounted
## Writes the conversation with a resident from data/people_talk.json. The result has the shape of a file in
## data/dialogues, so DialogueEngine runs it like any other. It is written anew for every conversation.

const PREFIX: String = "talk:"
const START: String = "start"
const HUB: String = "hub"
const END: String = ""

var _session: GameSession
var _people: PeopleEngine
var _rules: Dictionary
var _questions: Dictionary


func _init(session: GameSession, people: PeopleEngine) -> void:
	_session = session
	_people = people
	_rules = people.get_rules()
	_questions = DataLoader.get_section(PeopleEngine.TALK_CATALOG, "questions")


func create(person: Dictionary) -> Dictionary:
	var person_id: String = person["person_id"]
	var company: CompanyData = _session.operations.company
	var lines: Dictionary = DataLoader.get_section(PeopleEngine.TALK_CATALOG, "personalities")[person["personality"]]
	var wrap: Dictionary = DataLoader.get_section(PeopleEngine.TALK_CATALOG, "wrap")
	var skill_id: String = _session.operations.staff.get_role(str(person["role_id"]))["primary_skill"]
	var tier_id: String = person["tier_id"]
	var employer: CompanyData = _people.get_employer(person_id)
	var values: Dictionary = {
		"name": person["name"], "founder": _session.founder.founder_name,
		"role": _people.get_role_label(person).to_lower(), "skill": _get_skill_label(skill_id),
		"company": company.company_name if company != null else "",
	}
	var greeting: String = "colleague" if employer != null else ("again" if _people.is_met(person_id) else "first")
	var is_funny: bool = (_rules["jokes_liked_by"] as Array).has(person["personality"])
	var gains: Dictionary = _rules["trust"]
	var topics: Array = [
		{"text": _questions["about"], "next": "about", "topic": "about", "blocked_by_flag": PeopleEngine.FLAG_ABOUT + person_id,
			"effects": {"trust": gains["about"], "set_flag": PeopleEngine.FLAG_ABOUT + person_id}},
		{"text": _questions["shop_talk"], "next": "shop_talk", "topic": "shop_talk", "once_per_day": true,
			"skill": skill_id, "min_skill": _rules["shop_talk_skill"][tier_id],
			"effects": {"trust": gains["shop_talk"], "xp": {skill_id: _rules["shop_talk_xp"]}}},
		{"text": _questions["small_talk"], "next": "small_talk", "topic": "small_talk", "once_per_day": true,
			"effects": {"trust": gains["small_talk"]}},
		{"text": _questions["joke"], "next": "joke", "topic": "joke", "once_per_day": true,
			"effects": {"trust": gains["joke_works" if is_funny else "joke_fails"]}},
		{"text": _questions["community"], "next": "community", "topic": "community", "once_per_day": true},
		{"text": _questions["contact"], "next": "contact", "min_trust": _rules["contact_trust"],
			"blocked_by_flag": PeopleEngine.FLAG_CONTACT + person_id, "effects": {"person": "save_contact"}},
	]
	var nodes: Dictionary = {
		START: {"text": _people.pick(lines[greeting], person_id), "choices": topics},
		HUB: {"text": _people.pick(lines["hub"], person_id), "choices": topics},
		"about": _answer(str(person["about"])),
		"shop_talk": _answer(_people.pick(lines["shop_talk"], person_id)),
		"small_talk": _answer(_people.pick(lines["small_talk"], person_id)),
		"joke": _answer("\"%s\"\n%s" % [
			_people.pick(DataLoader.get_catalog(PeopleEngine.TALK_CATALOG)["joke_lines"], person_id),
			lines["joke_good" if is_funny else "joke_bad"],
		]),
		"community": _answer(_session.communities.describe_next_meeting(str(person["community_id"]))),
		"contact": _answer(str(wrap["contact"])),
	}
	if company != null and employer == null:
		topics.append({"text": _questions["offer"], "next": "offer", "min_trust": _people.get_trust_to_hire(person)})
		_add_offer(nodes, person, company, lines, wrap, values)
	topics.append({"text": _questions["bye"], "next": END})
	return {
		"dialogue_id": PREFIX + person_id, "npc_id": person_id, "entry_points": [{"node": START}],
		"nodes": _fill(nodes, values),
	}


## Asking for less is worth a try for people who can negotiate.
func _add_offer(
	nodes: Dictionary, person: Dictionary, company: CompanyData, lines: Dictionary, wrap: Dictionary, values: Dictionary
) -> void:
	var person_id: String = person["person_id"]
	var blocker: String = _session.operations.get_hiring_blocker(company)
	if not blocker.is_empty():
		nodes["offer"] = _answer(str(wrap["busy"]).replace("{blocker}", blocker))
		return
	var bargain_mult: float = float(_rules["bargain_salary_mult"])
	values["salary"] = _money(_people.create_candidate(person_id).monthly_salary)
	values["bargain"] = _money(_people.create_candidate(person_id, bargain_mult).monthly_salary)
	var decline: Dictionary = {"text": _questions["decline"], "next": HUB}
	nodes["offer"] = {"text": lines["offer"], "choices": [
		{"text": _questions["accept"], "next": "hired", "effects": {"person": "hire", "salary_mult": 1.0}},
		{"text": _questions["bargain"], "next": "offer_low", "skill": "negotiation", "min_skill": _rules["bargain_skill"][person["tier_id"]]},
		decline,
	]}
	nodes["offer_low"] = {"text": lines["offer_low"], "choices": [
		{"text": _questions["accept"], "next": "hired", "effects": {"person": "hire", "salary_mult": bargain_mult}}, decline,
	]}
	nodes["hired"] = {"text": wrap["hired"], "choices": [{"text": _questions["bye"], "next": END}]}


func _answer(text: String) -> Dictionary:
	return {"text": text, "choices": [{"text": _questions["back"], "next": HUB}, {"text": _questions["bye"], "next": END}]}


static func _get_skill_label(skill_id: String) -> String:
	return str(DataLoader.get_section("simulation_config", "founder")["skill_labels"][skill_id])


static func _money(amount: float) -> String:
	return "$%d" % roundi(amount)


static func _fill(value: Variant, values: Dictionary) -> Variant:
	if value is String:
		return (value as String).format(values)
	if value is Array:
		return (value as Array).map(func(entry: Variant) -> Variant: return _fill(entry, values))
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in value as Dictionary:
			result[key] = _fill(value[key], values)
		return result
	return value
