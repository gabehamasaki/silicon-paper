extends HeadlessTestCase
## Contacts, conversations and the missions of the tutor, without any screen.

const SAVE_PATH: String = "user://test_saves/story.save"
const EARLY_SAVE: String = "res://tests/support/save_version_4_early.save"
const ADVANCED_SAVE: String = "res://tests/support/save_version_4.save"
const TUTOR: String = "uncle_sam"
const MINUTES_PER_DAY: int = 1440
const MINUTES_PER_HOUR: int = 60

var _session: GameSession
var _story: StoryOperations


func before_each() -> void:
	SimulationClock.stop()
	_use(GameSession.start_new("Test Founder", "garage_hacker", {}, 7))


# --- The files of the writer -------------------------------------------------------------------


func test_the_story_files_have_no_mistakes() -> bool:
	check_empty(StoryValidator.find_problems(ChatArt.get_sticker_ids()), "Problems in the story")
	check(DataLoader.get_catalog("missions").get("provisional") is bool, "The missions say whether they are provisional")
	for catalog_name: String in DataLoader.get_catalog_names():
		if catalog_name.begins_with("chat/"):
			check(DataLoader.get_catalog(catalog_name).get("provisional") is bool, "%s says whether it is provisional" % catalog_name)
	for contact: Dictionary in _story.chat.get_all_contacts():
		check(not contact.has("picture") or GameArt.has(GameArt.UI, "chat_%s" % contact["picture"]), "The picture of %s exists" % contact["name"])
	return true


func test_the_checker_finds_typical_mistakes() -> bool:
	var validator: StoryValidator = StoryValidator.new()
	validator._check_condition({"at_least": {"contracts_compleeted": 1}}, "here")
	validator._check_condition({"any": [{"mission_dome": "first_contract"}]}, "here")
	validator._check_effects({"trust": 5}, false, "here")
	validator._check_effects({"help": "maybe"}, true, "here")
	validator._check_text("Hello {foundr}", "here")
	validator._check_messages([{"sticker": "unicorn"}], "here")
	validator._check_node({"choices": [{"text": "Yes", "next": "nowhere"}]}, {}, true, "here")
	check_equal(validator.problems.size(), 7, "Every mistake is named: %s" % [validator.problems])
	check(not _story.conditions.is_met({"mission_dome": "first_contract"}), "A typo never counts as done")
	return true


## The texts name prices, so they have to follow the economy.
func test_the_texts_name_the_right_prices() -> bool:
	var cheapest: float = INF
	for item: Dictionary in DataLoader.get_entries("parody_registry", "hardware_items"):
		if item["category"] == "computer":
			cheapest = minf(cheapest, float(item["price"]))
	var founding: float = _session.operations.get_registration_fee()
	var smallest_capital: float = INF
	for amount: float in DataLoader.get_section("company_rules", "founding")["capital_options"]:
		smallest_capital = minf(smallest_capital, amount)
	founding += smallest_capital
	var expected: Dictionary = {"own_computer": cheapest, "found_company": founding}
	for mission_id: String in expected:
		var step: Dictionary = _story.missions.get_mission(mission_id)["steps"][0]
		check_equal(step["when"]["any"][0]["at_least"]["personal_cash"], expected[mission_id], "The goal of %s" % mission_id)
		check(str(step["text"]).contains(UiFactory.money(float(expected[mission_id]))), "And its text")
	return true


# --- The chat ----------------------------------------------------------------------------------


func test_the_tutor_writes_first_and_waits_for_an_answer() -> bool:
	check_equal(_story.chat.get_known_contacts().size(), 1, "Only the tutor is known at the start")
	check(not _story.chat.get_contact(TUTOR).has("npc_id"), "He is nobody who walks around")
	check(_story.chat.get_unread(TUTOR) > 0, "His messages are unread")
	check_equal(_story.missions.current_id, "first_contract", "The first mission runs without an answer")
	check_equal(_story.chat.take_news().size(), 1, "One notice for all of it")
	check(_story.chat.take_news().is_empty(), "And only once")
	var replies: Array[Dictionary] = _story.get_replies(TUTOR)
	check_equal(replies.size(), 2, "He asks whether he may help")
	var count: int = _story.chat.get_messages(TUTOR).size()
	check(_story.reply(TUTOR, int(replies[0]["index"])), "The reply is sent")
	var messages: Array = _story.chat.get_messages(TUTOR)
	check_equal(messages[count]["kind"], ChatEngine.KIND_OUT, "It is in the history")
	check_equal(messages[count + 1]["kind"], ChatEngine.KIND_IN, "With an answer after it")
	check(_story.chat.get_open_conversation(TUTOR).is_empty(), "The conversation is over")
	_story.chat.mark_read(TUTOR)
	check_equal(_story.chat.get_total_unread(), 0, "Reading clears the count")
	check(not _story.reply(TUTOR, 99), "An unknown reply does nothing")
	return true


func test_people_become_contacts_when_the_player_meets_them() -> bool:
	_story.chat.take_news()
	check(not _story.chat.is_known("bea_brewster"), "A stranger has no chat")
	_session.start_dialogue("npc_bea_brewster")
	_session.choose_dialogue_option(0)
	_session.end_dialogue()
	_story.update()
	check(_story.chat.is_known("bea_brewster"), "Now she has one")
	var news: Array[Dictionary] = _story.chat.take_news()
	check(news.size() == 1 and news[0]["contact_id"] == "bea_brewster", "With one small notice")
	check_equal(_story.chat.get_unread("bea_brewster"), 0, "And nothing to read yet")
	return true


func test_friends_write_rarely_and_a_reply_changes_trust() -> bool:
	for flag: String in ["met_bea", "met_otto", "met_nia"]:
		_session.founder.story_flags[flag] = 1
	_story.update()
	SimulationClock.advance_minutes(MINUTES_PER_HOUR * 8)
	check(_get_friend_conversations().is_empty(), "Nobody writes on the day they met")
	SimulationClock.advance_minutes(MINUTES_PER_DAY * 2)
	check_equal(_get_friend_conversations().size(), 1, "Then one of them does")
	var hour: int = int(_story.chat.get_messages("bea_brewster")[-1]["minute"]) / MINUTES_PER_HOUR
	var rules: Dictionary = DataLoader.get_section("chat/config", "rules")
	check(hour >= int(rules["friend_from_hour"]) and hour < int(rules["friend_to_hour"]), "At a decent hour: %d" % hour)
	SimulationClock.advance_minutes(MINUTES_PER_DAY * 10)
	check_equal(_get_friend_conversations().size(), 1, "The others wait while a question is open")
	var trust: int = _session.get_trust("npc_bea_brewster")
	check(_story.reply("bea_brewster", 0), "The player answers")
	check_equal(_session.get_trust("npc_bea_brewster"), trust + 2, "Trust grows like in person")
	SimulationClock.advance_minutes(MINUTES_PER_DAY * 4)
	check_equal(_get_friend_conversations().size(), 2, "And the next one writes")
	return true


func test_a_long_history_stays_small() -> bool:
	var limit: int = int(DataLoader.get_section("chat/config", "rules")["messages_kept_per_contact"])
	for index: int in limit * 2:
		_story.chat.post(TUTOR, ChatEngine.KIND_IN, str(index), 1)
	var messages: Array = _story.chat.get_messages(TUTOR)
	check_equal(messages.size(), limit, "Old messages go")
	check_equal(messages[-1]["text"], str(limit * 2 - 1), "New ones stay")
	check(_story.chat.get_unread(TUTOR) <= limit, "Nobody can read what is gone")
	return true


# --- Missions ----------------------------------------------------------------------------------


func test_the_first_missions_follow_the_first_days() -> bool:
	_session.travel.arrive("interior_byte_and_brew", "", -1)
	_story.update()
	check(_story.missions.is_step_done("visit_cafe"), "A visit is ticked off")
	_session.travel.arrive("city", "", -1)
	_story.update()
	check(_story.missions.is_step_done("visit_cafe"), "And stays that way")
	var cash: float = _session.founder.personal_cash
	_session.accept_contract(_session.freelance.offers[0].contract_id)
	_story.update()
	check(_story.missions.is_finished("first_contract"), "A contract completes the first mission at once")
	check_equal(_session.founder.personal_cash, cash + _get_reward("first_contract"), "The reward is the player's own money")
	check_equal(_story.missions.current_id, "first_hours", "The next one follows")
	check_equal(_story.missions.get_next_step()["step_id"], "work", "With its first step")
	_session.start_work("cafe_desk", MINUTES_PER_HOUR * 2)
	SimulationClock.advance_minutes(MINUTES_PER_HOUR * 2)
	_story.update()
	check_equal(_story.missions.get_next_step()["step_id"], "rest", "Two hours of work are enough")
	_session.stop_activity()
	_session.start_relax(MINUTES_PER_HOUR)
	SimulationClock.advance_minutes(MINUTES_PER_HOUR)
	_story.update()
	check_equal(_story.missions.current_id, "first_delivery", "And one hour of rest")
	return true


func test_what_was_done_before_counts() -> bool:
	_do_early_game()
	var cash: float = _session.founder.personal_cash
	_story.update()
	for mission_id: String in ["first_contract", "first_hours", "first_delivery", "own_computer", "found_company"]:
		check_equal(_story.missions.finished.get(mission_id), MissionEngine.DONE, "%s counts" % mission_id)
		cash += _get_reward(mission_id)
	check_equal(_story.missions.current_id, "first_project", "The first thing that is really missing")
	check_equal(_session.founder.personal_cash, cash, "Every reward was paid")
	check_equal(_story.chat.take_news().size(), 1, "With a single notice")
	return true


func test_a_product_an_office_and_people() -> bool:
	_do_early_game()
	_story.update()
	var operations: CompanyOperations = _session.operations
	GameState.apply_cash_delta(operations.company.company_id, 5000000.0, "test")
	operations.start_project(operations.projects.create_draft("games"))
	operations.get_active_project().points = {"art": 20.0}
	_story.update()
	check_equal(_story.missions.current_id, "first_launch", "The choice of a stage is optional")
	operations.rush_project(20.0)
	_story.update()
	check(_story.missions.is_step_done("finish"), "Development is over")
	operations.launch_project(operations.get_active_project().project_id)
	_story.update()
	check_equal(_story.missions.current_id, "first_contact", "Before anybody is hired, the founder meets people")
	_session.people.save_contact(str(_session.people.get_all()[0]["person_id"]))
	_story.update()
	check_equal(_story.missions.current_id, "first_office", "Then comes an office")

	operations.rent_floor("bldg_creative_studios", 0)
	_story.update()
	check_equal(_story.missions.get_next_step()["step_id"], "desk", "Rent first, then a desk")
	operations.place_item("bldg_creative_studios", 0, "desk_basic", Vector2i(5, 5), 0)
	operations.hire(operations.staff.candidates[0].employee_id)
	_story.update()
	check_equal(_story.missions.current_id, "first_room", "The first employee is there")

	var offices: OfficeOperations = operations.offices
	check_equal(_story.conditions.get_fact("rooms"), 0.0, "One open floor has no rooms")
	var edges: Array[Vector3i] = []
	for x: int in 3:
		edges.append(Vector3i(4 + x, 4, FloorPlan.AXIS_BACK))
		edges.append(Vector3i(4 + x, 7, FloorPlan.AXIS_BACK))
		edges.append(Vector3i(4, 4 + x, FloorPlan.AXIS_LEFT))
		edges.append(Vector3i(7, 4 + x, FloorPlan.AXIS_LEFT))
	check(offices.build_walls("bldg_creative_studios", 0, "wall_drywall", edges) > 0, "Walls go up")
	check_equal(_story.conditions.get_fact("rooms"), 0.0, "A room without a door does not count")
	offices.build_walls("bldg_creative_studios", 0, "door_wood", [edges[0]] as Array[Vector3i])
	check_equal(_story.conditions.get_fact("rooms"), 1.0, "With a door it does")
	offices.paint_area("bldg_creative_studios", 0, "development", [
		Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4), Vector2i(4, 5), Vector2i(5, 5), Vector2i(6, 5), Vector2i(4, 6), Vector2i(5, 6), Vector2i(6, 6)
	] as Array[Vector2i])
	_story.update()
	check_equal(_story.missions.current_id, "break_area", "A room and an area are enough")
	check(offices.build_break_area("bldg_creative_studios", 0), "The break area has room")
	_story.update()
	check_equal(_story.missions.current_id, "pin_people", "Now somebody needs a place")
	operations.company.employees[0].area_id = operations.get_company_slots()[0].areas[0].area_id
	_story.update()
	check(not _story.missions.has_active(), "The list is done")
	SimulationClock.advance_minutes(MINUTES_PER_HOUR)
	check(_story.chat.was_started("sam_goodbye"), "And the tutor says so")
	return true


func test_no_mission_blocks_the_game() -> bool:
	_answer_hello(0)
	for mission: Dictionary in _story.missions.get_missions():
		check_equal(_story.missions.current_id, mission["mission_id"], "The running mission")
		var cash: float = _session.founder.personal_cash
		check(_send("Skip this mission."), "%s can be skipped" % mission["title"])
		check_equal(_story.missions.finished[mission["mission_id"]], MissionEngine.SKIPPED, "And is marked as skipped")
		check_equal(_session.founder.personal_cash, cash, "Without a reward")
	check(not _story.missions.has_active(), "Nothing is left")
	check(not _send("Skip this mission."), "So there is nothing to skip")
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	check(_session.accept_contract(_session.freelance.offers[0].contract_id), "The game goes on")
	return true


func test_help_can_be_sent_away_and_called_back() -> bool:
	_answer_hello(1)
	check(not _story.missions.is_help_on and not _story.missions.has_active(), "No more missions")
	var count: int = _story.chat.get_messages(TUTOR).size()
	_session.founder.personal_cash = -500.0
	_session.founder.burnout_minutes_left = 5000
	SimulationClock.advance_minutes(MINUTES_PER_HOUR * 5)
	check_equal(_story.chat.get_messages(TUTOR).size(), count, "And no advice either")
	_session.founder.personal_cash = 50000.0
	_do_early_game()
	var cash: float = _session.founder.personal_cash
	_story.update()
	check(_story.missions.finished.is_empty(), "Nobody counts along")
	check(_send("I could use your help again."), "The way back is in the chat")
	check_equal(_story.missions.current_id, "first_project", "He starts where the player is")
	check_equal(_session.founder.personal_cash, cash, "Without a pile of rewards")
	check(_send("I will manage on my own now."), "He can be sent away again")
	check(not _story.missions.has_active(), "At any time")
	return true


func test_the_tutor_keeps_the_wallets_apart() -> bool:
	_session.founder.personal_cash = 100000.0
	_session.operations.found_company("Studio", "games", 2000.0)
	var text: String = _story.fill("{company}: {company_cash}, {founder}: {cash}")
	check_equal(text, "Studio: $2,000, Test Founder: %s" % UiFactory.money(_session.founder.personal_cash), "Both wallets by name")
	check_equal(_story.fill("{cash}"), UiFactory.money(_session.founder.personal_cash), "Money looks the same everywhere")
	_session.operations.company.cash = -10.0
	SimulationClock.advance_minutes(MINUTES_PER_HOUR)
	check(_story.chat.was_started("sam_company_debt") and not _story.chat.was_started("sam_debt"), "He knows which one is empty")
	return true


# --- Saving ------------------------------------------------------------------------------------


func test_a_save_keeps_every_conversation() -> bool:
	_answer_hello(0)
	_session.founder.story_flags["met_bea"] = 1
	_session.travel.arrive("interior_byte_and_brew", "", -1)
	_story.update()
	SimulationClock.advance_minutes(MINUTES_PER_DAY * 3)
	var threads: Dictionary = _story.chat.threads.duplicate(true)
	var done_steps: Array[String] = _story.missions.done_steps.duplicate()
	check(not _story.chat.get_open_conversation("bea_brewster").is_empty(), "A question is open")
	_load(SAVE_PATH if SaveManager.write_file(SAVE_PATH, {}) else "")
	check_equal(_story.chat.threads, threads, "History, unread messages and open questions")
	check_equal(_story.missions.done_steps, done_steps, "Steps that are done")
	check_equal(_story.missions.current_id, "first_contract", "The running mission")
	check(_story.chat.take_news().is_empty(), "Old messages are not announced again")
	check(_story.reply("bea_brewster", 0), "The open question can be answered")
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	check_equal(_count_started("sam_hello"), 1, "Nobody introduces himself twice")
	return true


func test_a_save_survives_changes_by_the_writer() -> bool:
	_story.chat.threads["nobody"] = _story.chat.threads[TUTOR].duplicate(true)
	_story.chat.threads[TUTOR]["node_id"] = "a_node_that_is_gone"
	_story.chat.post(TUTOR, ChatEngine.KIND_MISSION, "a_mission_that_is_gone", 1)
	_story.missions.current_id = "a_mission_that_is_gone"
	_story.missions.finished = {"another_one": MissionEngine.DONE}
	check(SaveManager.write_file(SAVE_PATH, {}), "The game is saved")
	_load(SAVE_PATH)
	check(not _story.chat.threads.has("nobody"), "An unknown contact is gone")
	check(_story.chat.get_open_conversation(TUTOR).is_empty(), "So is the broken question")
	for message: Dictionary in _story.chat.get_messages(TUTOR):
		check(message["text"] != "a_mission_that_is_gone", "And the card of the old mission")
	check_equal(_story.missions.current_id, "first_contract", "The missions go on with one that exists")
	check_equal(_story.missions.finished.size(), 0, "Unknown results are forgotten")
	return true


func test_an_advanced_save_is_left_alone() -> bool:
	_load(ADVANCED_SAVE)
	check(not _story.missions.is_help_on and not _story.missions.has_active(), "No mission on the screen")
	check_equal(_count_started("sam_hello_advanced_save"), 1, "One short message")
	check_equal(_story.chat.get_unread(TUTOR), 1, "And only one")
	var cash: float = _session.founder.personal_cash
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	check_equal(_story.chat.get_unread(TUTOR), 1, "Nothing follows by itself")
	cash = _session.founder.personal_cash
	check(_story.reply(TUTOR, 1), "The player may still ask for the list")
	check(_story.missions.is_finished("first_contract") and _story.missions.is_finished("first_launch"), "The start is behind them")
	check_equal(_session.founder.personal_cash, cash, "And pays nothing afterwards")
	return true


func test_a_young_save_continues_where_it_is() -> bool:
	_load(EARLY_SAVE)
	check(_story.missions.is_help_on, "Help is offered")
	check_equal(_story.missions.current_id, "found_company", "One contract and a computer are done")
	check_equal(_story.missions.finished.size(), 4, "Everything before counts")
	check_equal(_story.chat.take_news().size(), 1, "One notice")
	SaveManager.write_file(SAVE_PATH, {})
	_load(SAVE_PATH)
	check_equal(_count_started("sam_hello_early_save"), 1, "He introduces himself once")
	return true


func test_the_tutor_costs_no_time() -> bool:
	_load(ADVANCED_SAVE)
	_story.missions.is_help_on = true
	var slowest: int = 0
	for mission: Dictionary in _story.missions.get_missions():
		_story.missions.current_id = mission["mission_id"]
		_story.missions.done_steps.clear()
		var start: int = Time.get_ticks_usec()
		for repeat: int in 10:
			_story.missions.check(_story.conditions)
		@warning_ignore("integer_division")
		slowest = maxi(slowest, (Time.get_ticks_usec() - start) / 10)
	print("       slowest mission check: %d us" % slowest)
	check(slowest < 4000, "A look at a big group stays far below one frame: %d us" % slowest)
	return true


# --- Helpers -----------------------------------------------------------------------------------


func _use(session: GameSession) -> void:
	_session = session
	_story = session.story


func _load(path: String) -> void:
	var slots: Dictionary = {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	slots = JSON.parse_string(file.get_line())
	var content: Dictionary = JSON.to_native(JSON.parse_string(file.get_line()))
	SaveMigrations.migrate(content, int(slots["save_version"]))
	SaveManager.apply(content)
	_use(GameSession.current)


func _answer_hello(index: int) -> void:
	check(_story.reply(TUTOR, index), "The first question is answered")


## Sends a reply by its text.
func _send(text: String) -> bool:
	for reply: Dictionary in _story.get_replies(TUTOR):
		if reply["text"] == text:
			return _story.reply(TUTOR, int(reply["index"]))
	return false


func _get_reward(mission_id: String) -> float:
	return float(_story.missions.get_mission(mission_id)["reward"]["cash"])


func _count_started(conversation_id: String) -> int:
	return int(_story.chat.was_started(conversation_id))


func _get_friend_conversations() -> Array[String]:
	var ids: Array[String] = []
	for conversation_id: String in _story.chat.started:
		if not conversation_id.begins_with("sam_"):
			ids.append(conversation_id)
	return ids


## A contract, a computer and a company, behind the back of the tutor.
func _do_early_game() -> void:
	_session.founder.personal_cash = maxf(_session.founder.personal_cash, 20000.0)
	if _session.freelance.active_contract == null:
		_session.accept_contract(_session.freelance.offers[0].contract_id)
	_session.freelance.active_contract.progress_hours = _session.freelance.active_contract.effort_hours
	_session.complete_contract()
	_session.buy_hardware("pc_brickpad_refurbished")
	_session.operations.found_company("Studio", "games", 2000.0)
