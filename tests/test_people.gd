extends HeadlessTestCase
## Residents: getting to know them, saving their number, hiring them, and the gestures everybody uses.

const LENA: String = "resident_lena_loop"
const LOFT: String = "bldg_starter_loft"

var _session: GameSession
var _people: PeopleEngine


func before_each() -> void:
	SimulationClock.stop()
	GameSession.end_current()
	GameSession.start_new("Test Founder", "garage_hacker", {}, 7)
	_session = GameSession.current
	_people = _session.people


func test_the_residents_are_complete() -> bool:
	var parts: Dictionary = {}
	for community: Dictionary in DataLoader.get_entries(CommunityEngine.CATALOG, "communities"):
		parts[community["community_id"]] = 0
	var names: Dictionary = {}
	var talk: Dictionary = DataLoader.get_section(PeopleEngine.TALK_CATALOG, "personalities")
	for person: Dictionary in _people.get_all():
		var person_id: String = person["person_id"]
		check(not names.has(person["name"]), "%s is only one person" % person["name"])
		names[person["name"]] = true
		check(parts.has(person["community_id"]), "%s belongs to a community" % person_id)
		parts[person["community_id"]] = int(parts.get(person["community_id"], 0)) + 1
		check(talk.has(person["personality"]), "%s has something to say" % person_id)
		check(not _people.get_usual_area_name(person).is_empty(), "%s can be found somewhere" % person_id)
		var candidate: EmployeeData = _people.create_candidate(person_id)
		check(candidate.monthly_salary > 0.0 and not candidate.skills.is_empty(), "%s can work" % person_id)
		check_equal(candidate.skills, _people.create_candidate(person_id).skills, "%s is always the same" % person_id)
	for community_id: String in parts:
		check(int(parts[community_id]) >= 4, "%s has members" % community_id)
	return true


## Plays every choice of every resident, before and after the founder has a company.
func test_every_conversation_is_whole() -> bool:
	for has_company: bool in [false, true]:
		if has_company:
			_found_company()
		for person: Dictionary in _people.get_all():
			var dialogue: Dictionary = _people.create_dialogue(str(person["person_id"]))
			var nodes: Dictionary = dialogue["nodes"]
			for node_id: String in nodes:
				check(not _has_placeholder(str(nodes[node_id]["text"])), "%s/%s is filled in" % [person["person_id"], node_id])
				for choice: Dictionary in nodes[node_id]["choices"]:
					check(not _has_placeholder(str(choice["text"])), "So is %s" % choice["text"])
					var next: String = choice["next"]
					check(next.is_empty() or nodes.has(next), "%s leads somewhere" % choice["text"])
	return true


func test_a_stranger_becomes_a_contact() -> bool:
	check(not _people.is_met(LENA) and _people.get_contacts().is_empty(), "Nobody is known at first")
	_session.start_dialogue(LENA)
	check(_session.dialogue != null, "Strangers can be talked to")
	check(_people.is_met(LENA), "A conversation is a meeting")
	check(_find_choice("contact") == -1 or not bool(_get_choice("contact")["is_available"]), "Nobody gives a number away at once")
	_session.founder.skills["engineering"] = 40
	for topic: String in ["about", "shop_talk", "small_talk"]:
		check(_choose(topic), "The founder can ask: %s" % topic)
		check(_choose("back"), "And ask something else")
	check_equal(_find_choice("small_talk"), -1, "Small talk works once a day")
	check(_session.get_trust(LENA) >= int(_people.get_rules()["contact_trust"]), "Talking builds trust")
	check(_choose("contact"), "Then there is a number")
	check(_people.has_contact(LENA), "And it is in the phone")
	check_equal(float(_session.founder.career_stats.get(PeopleEngine.STAT_CONTACTS, 0.0)), 1.0, "It is counted once")
	_people.remove_contact(LENA)
	check(not _people.has_contact(LENA) and _people.is_met(LENA), "A number can be deleted, a person cannot")
	return true


func test_a_network_pays_off() -> bool:
	var levels: Array[Dictionary] = DataLoader.get_entries(PeopleEngine.CATALOG, "network_levels")
	var needed: int = int(levels[1]["contacts"])
	for index: int in range(needed):
		_people.save_contact(str(_people.get_all()[index]["person_id"]))
	check_equal(_people.get_network_level()["label"], levels[1]["label"], "Contacts raise the level")
	check(not _people.get_network_effects().is_empty(), "And that is worth something")
	return true


func test_the_phone_keeps_in_touch() -> bool:
	_people.save_contact(LENA)
	var trust: int = _session.get_trust(LENA)
	check(not _people.say_hello(LENA).is_empty(), "A hello gets an answer")
	check(_session.get_trust(LENA) > trust, "And is appreciated")
	check(not _people.can_say_hello(LENA), "Once a day is enough")
	GameState.world_clock.hour = 12
	check_equal(_people.get_meeting_blocker(LENA), "", "Friends can be asked to meet")
	check(_people.ask_to_meet(LENA) and _people.is_waiting(LENA), "They come")
	GameState.world_clock.hour = int(_people.get_rules()["meeting_until_hour"])
	check(not _people.is_waiting(LENA), "And leave when it gets late")
	return true


func test_hiring_somebody_from_the_street() -> bool:
	check(not _people.hire(LENA), "There has to be a company")
	_found_company()
	var company: CompanyData = _session.operations.company
	check(not _people.hire(LENA), "And trust")
	_session.apply_effects(LENA, {"trust": 60})
	var blocker: String = _people.get_hire_blocker(LENA, company)
	if not blocker.is_empty():
		check_equal(blocker, _session.operations.get_hiring_blocker(company), "Only the usual rules are in the way")
		_give_desks(company)
	check_equal(_people.get_hire_blocker(LENA, company), "", "Now nothing is in the way")
	var cash: float = company.cash
	_session.start_dialogue(LENA)
	check(_choose("offer") and _choose("accept"), "The offer is made in person")
	check(company.get_employee(LENA) != null, "They work here")
	check_equal(company.cash, cash, "Without a fee")
	check_equal(_people.get_employer(LENA), company, "And everybody knows it")
	check(not _people.hire(LENA), "Nobody is hired twice")
	var trust: int = _session.get_trust(LENA)
	_session.operations.dismiss(LENA)
	check(_people.get_employer(LENA) == null, "They can be let go")
	check(_session.get_trust(LENA) < trust, "Which costs trust")
	return true


func test_people_survive_saving() -> bool:
	_people.save_contact(LENA)
	_session.communities.standing["pixel_jammers"] = 30
	_session.communities.set_reminder("patch_night", true)
	var saved: Dictionary = _session.capture_state()
	GameSession.end_current()
	GameSession.restore_state(JSON.parse_string(JSON.stringify(saved)))
	check(GameSession.current.people.has_contact(LENA), "Contacts stay")
	check_equal(GameSession.current.communities.get_standing("pixel_jammers"), 30, "So does the standing")
	check(GameSession.current.communities.has_reminder("patch_night"), "And reminders")
	return true


func test_every_gesture_moves_and_ends_where_it_began() -> bool:
	var actor: BaseActor3D = _create_actor()
	var player: AnimationPlayer = _find_animation_player(actor)
	check(player != null, "The rig can be animated")
	for clip_id: String in RigAnimations.get_clip_ids():
		var clip: Animation = player.get_animation(RigAnimations.resolve(player, StringName(clip_id)))
		check(clip != null and clip.get_track_count() > 0, "%s exists" % clip_id)
		for track: int in range(clip.get_track_count()):
			check(clip.track_get_key_count(track) > 0, "%s has keys" % clip_id)
	for emote: Dictionary in SocialDirector.get_emotes():
		check(RigAnimations.get_clip_ids().has(str(emote["clip"])), "%s can be played" % emote["label"])
		check(OS.find_keycode_from_string(str(emote["key"])) != KEY_NONE, "And has a key")
	actor.free()
	return true


func test_a_gesture_passes() -> bool:
	var actor: BaseActor3D = _create_actor()
	actor.express(&"wave", 1.0)
	check(str(actor.get_current_animation()).ends_with("wave"), "It starts")
	actor.advance_gestures(1.1)
	check(actor.get_current_animation() == &"idle", "And ends")
	actor.show_bubble("heart", 1.0)
	check(actor.is_bubble_visible(), "A bubble shows a thought")
	actor.advance_gestures(1.1)
	check(not actor.is_bubble_visible(), "Which passes too")
	actor.free()
	return true


func _create_actor() -> BaseActor3D:
	var actor: BaseActor3D = WorldLocation.ACTOR_SCENE.instantiate() as BaseActor3D
	tree.root.add_child(actor)
	return actor


func _find_animation_player(node: Node) -> AnimationPlayer:
	var found: Array[Node] = node.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null


func _found_company() -> void:
	_session.founder.personal_cash = 500000.0
	_session.operations.found_company("Studio", "games", 200000.0)


func _give_desks(company: CompanyData) -> void:
	check(_session.operations.rent_floor(LOFT, 0), "%s rents an office" % company.company_name)
	check(_session.operations.place_item(LOFT, 0, "desk_basic", Vector2i.ZERO, 0), "With a desk")


func _get_question(topic: String) -> String:
	return str(DataLoader.get_section(PeopleEngine.TALK_CATALOG, "questions")[topic]).get_slice("{", 0)


func _find_choice(topic: String) -> int:
	var choices: Array[Dictionary] = _session.dialogue.get_choices()
	for index: int in range(choices.size()):
		if str(choices[index]["text"]).contains(_get_question(topic)):
			return index
	return -1


func _get_choice(topic: String) -> Dictionary:
	return _session.dialogue.get_choices()[_find_choice(topic)]


func _choose(topic: String) -> bool:
	if _session.dialogue == null or _find_choice(topic) == -1:
		return false
	_session.choose_dialogue_option(int(_get_choice(topic)["index"]))
	return true


static func _has_placeholder(text: String) -> bool:
	return text.is_empty() or text.contains("{")
