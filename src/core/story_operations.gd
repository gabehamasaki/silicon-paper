class_name StoryOperations
extends RefCounted
## Connects the chat and the missions to the running game: who writes when, what a reply changes and
## what a mission pays. All of it is personal, nothing here decides for a company.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["is_from_before_chat"]

const HELP_ON: String = "on"
const HELP_OFF: String = "off"
const HELP_SKIP: String = "skip_mission"
const REWARD_REASON: String = "mission_reward"

## True while loading a game that was saved before the chat existed. See SaveMigrations.
var is_from_before_chat: bool = false
var chat: ChatEngine
var missions: MissionEngine
var conditions: StoryConditions

var _session: GameSession
var _config: Dictionary
## The running mission was already done when it was announced, so there is nothing to explain.
var _was_done_already: bool = false


func _init(session: GameSession) -> void:
	_session = session
	_config = DataLoader.get_catalog(ChatEngine.CONFIG)
	chat = ChatEngine.new()
	missions = MissionEngine.new(DataLoader.get_entries(MissionEngine.CATALOG, "missions"))
	conditions = StoryConditions.new(session, missions, chat)
	EventBus.hour_passed.connect(_on_hour_passed)


func disconnect_clock() -> void:
	EventBus.hour_passed.disconnect(_on_hour_passed)


## The first minute of a new game.
func begin() -> void:
	_add_contacts()
	missions.is_help_on = true
	_start_conversation(get_tutor_id(), str(_config["welcome"]["new_game"]))
	_start_next_mission(true)


## Call once everything else is loaded.
func after_load() -> void:
	chat.drop_unknown(missions)
	missions.drop_unknown()
	if is_from_before_chat:
		is_from_before_chat = false
		_adopt()
	elif missions.is_help_on and not missions.has_active():
		# New missions were added since the game was saved.
		missions.count_past(conditions, false)
		if missions.start_next():
			_announce_mission()


## The contact who hands out the missions.
func get_tutor_id() -> String:
	return str(_config["mission_contact_id"])


# --- Time --------------------------------------------------------------------------------------


## Checks what the player just did. Cheap enough to be called all the time, even while the clock rests.
func update() -> void:
	_add_contacts()
	while missions.check(conditions):
		_complete_mission()


func _on_hour_passed(_hour: int, _day: int) -> void:
	update()
	_start_conversations()


func _add_contacts() -> void:
	for contact: Dictionary in chat.get_all_contacts():
		var contact_id: String = contact["contact_id"]
		if chat.is_known(contact_id) or not conditions.is_met(contact.get("known_when", {})):
			continue
		chat.add_contact(contact_id, _session.get_day_number())
		if contact_id != get_tutor_id():
			_post(contact_id, ChatEngine.KIND_NOTE, _get_text("contact_added"))
			chat.announce(contact_id, _get_text("contact_added_notice"))


## The tutor writes when something happens. Everybody else keeps a distance, see "rules" in the data.
func _start_conversations() -> void:
	for contact: Dictionary in chat.get_known_contacts():
		var contact_id: String = contact["contact_id"]
		var is_instant: bool = contact["pace"] == ChatEngine.PACE_INSTANT
		if not is_instant and not _may_friend_write(contact_id):
			continue
		for conversation: Dictionary in chat.get_conversations(contact_id):
			var conversation_id: String = conversation["conversation_id"]
			# Without a condition it only starts when something else asks for it.
			if not conversation.has("when") or chat.was_started(conversation_id):
				continue
			if conditions.is_met(conversation["when"]):
				_start_conversation(contact_id, conversation_id)
				if not is_instant:
					chat.last_friend_day = _session.get_day_number()
				break


func _may_friend_write(contact_id: String) -> bool:
	var rules: Dictionary = _config["rules"]
	var hour: int = GameState.world_clock.hour
	var today: int = _session.get_day_number()
	if hour < int(rules["friend_from_hour"]) or hour >= int(rules["friend_to_hour"]):
		return false
	if today - chat.get_known_since(contact_id) < int(rules["friend_days_after_meeting"]):
		return false
	if chat.last_friend_day > 0 and today - chat.last_friend_day < int(rules["friend_days_between"]):
		return false
	var open_count: int = 0
	for contact: Dictionary in chat.get_known_contacts():
		var other_id: String = contact["contact_id"]
		if contact["pace"] != ChatEngine.PACE_INSTANT and not chat.get_open_conversation(other_id).is_empty():
			open_count += 1
	return chat.get_open_conversation(contact_id).is_empty() and open_count < int(rules["friend_open_conversations_max"])


# --- Talking -----------------------------------------------------------------------------------


## What the player can answer right now. Entries as in DialogueEngine.get_choices.
func get_replies(contact_id: String) -> Array[Dictionary]:
	var replies: Array[Dictionary] = []
	var dialogue: DialogueEngine = _create_dialogue(contact_id)
	if dialogue == null:
		return replies
	var choices: Array = _get_node(dialogue).get("choices", [])
	for reply_option: Dictionary in dialogue.get_choices():
		if conditions.is_met((choices[int(reply_option["index"])] as Dictionary).get("when", {})):
			reply_option["text"] = fill(str(reply_option["text"]))
			replies.append(reply_option)
	return replies


## Sends the reply with this index and applies what it changes. Returns false when it cannot be sent.
func reply(contact_id: String, index: int) -> bool:
	var text: String = ""
	for option: Dictionary in get_replies(contact_id):
		if int(option["index"]) == index and bool(option["is_available"]):
			text = option["text"]
	if text.is_empty():
		return false
	var today: int = _session.get_day_number()
	var dialogue: DialogueEngine = _create_dialogue(contact_id)
	var effects: Dictionary = dialogue.choose(index)
	chat.mark_read(contact_id)
	_post(contact_id, ChatEngine.KIND_OUT, text)
	_post_messages(contact_id, _get_node(dialogue).get("messages", []))
	chat.go_to(contact_id, dialogue.dialogue_id, dialogue.get_node_id(), today)
	_session.apply_effects(dialogue.npc_id, effects)
	match str(effects.get("help", "")):
		HELP_ON:
			set_help(true)
		HELP_OFF:
			set_help(false)
		HELP_SKIP:
			skip_mission()
	update()
	return true


func _create_dialogue(contact_id: String) -> DialogueEngine:
	if not chat.is_known(contact_id):
		return null
	return chat.create_dialogue(contact_id, _session.founder, GameState.world_clock.npc_trust, _session.get_day_number())


func _get_node(dialogue: DialogueEngine) -> Dictionary:
	var nodes: Dictionary = chat.get_conversation(dialogue.dialogue_id)["nodes"]
	return nodes.get(dialogue.get_node_id(), {})


func _start_conversation(contact_id: String, conversation_id: String) -> void:
	var conversation: Dictionary = chat.get_conversation(conversation_id)
	if conversation.is_empty():
		return
	var today: int = _session.get_day_number()
	chat.open_conversation(contact_id, conversation_id, today)
	_post_messages(contact_id, conversation["nodes"][conversation["start"]].get("messages", []))
	chat.go_to(contact_id, conversation_id, str(conversation["start"]), today)


func _post(contact_id: String, kind: String, text: String) -> void:
	var contact: Dictionary = chat.get_contact(contact_id)
	var filled: String = fill(text).replace("{contact}", str(contact["name"]))
	chat.post(contact_id, kind, filled, _session.get_day_number())


## Messages are plain texts, or stickers as { "sticker": id }.
func _post_messages(contact_id: String, messages: Array) -> void:
	for message: Variant in messages:
		if message is Dictionary:
			_post(contact_id, ChatEngine.KIND_STICKER, str(message["sticker"]))
		else:
			_post(contact_id, ChatEngine.KIND_IN, str(message))


## Replaces the placeholders a writer can use in any text.
func fill(text: String) -> String:
	if not text.contains("{"):
		return text
	var company: CompanyData = _session.operations.company
	var company_name: String = company.company_name if company != null else "your company"
	var company_cash: float = company.cash if company != null else 0.0
	return text.replace("{founder}", _session.founder.founder_name).replace("{company}", company_name).replace(
		"{cash}", _format_money(_session.founder.personal_cash)
	).replace("{company_cash}", _format_money(company_cash))


func _get_text(text_id: String) -> String:
	return str(_config["texts"][text_id])


static func _format_money(amount: float) -> String:
	var digits: String = str(absi(roundi(amount)))
	var grouped: String = ""
	for index: int in digits.length():
		if index > 0 and (digits.length() - index) % 3 == 0:
			grouped += ","
		grouped += digits[index]
	return ("-$" if roundi(amount) < 0 else "$") + grouped


# --- Missions ----------------------------------------------------------------------------------


## Turns the help of the tutor on or off. Whatever was done in the meantime counts when it returns.
func set_help(is_on: bool) -> void:
	if missions.is_help_on == is_on:
		return
	missions.is_help_on = is_on
	chat.revision += 1
	if is_on:
		_resume_missions(conditions.is_met(_config["advanced_when"]))


## Moves on without a reward. The game goes on as if the mission had never been there.
func skip_mission() -> void:
	if missions.has_active():
		missions.finish_current(MissionEngine.SKIPPED)
		_start_next_mission(true)


## Ends the running mission as if it was done. Debug only.
func finish_mission() -> void:
	if missions.has_active():
		_complete_mission()


## What a mission pays, in words. Empty when it pays nothing.
func get_reward_text(mission: Dictionary) -> String:
	var cash: float = float((mission.get("reward", {}) as Dictionary).get("cash", 0.0))
	return _get_text("reward_cash").replace("{amount}", _format_money(cash)) if cash > 0.0 else ""


func _resume_missions(is_old_game: bool) -> void:
	missions.count_past(conditions, is_old_game)
	if missions.start_next():
		_announce_mission()
	else:
		_post(get_tutor_id(), ChatEngine.KIND_IN, _get_text("nothing_left"))


func _start_next_mission(is_news: bool) -> void:
	if missions.start_next():
		_announce_mission(is_news)
	else:
		_post(get_tutor_id(), ChatEngine.KIND_IN, _get_text("all_done"))


func _announce_mission(is_news: bool = true) -> void:
	var mission: Dictionary = missions.get_mission(missions.current_id)
	_was_done_already = missions.is_satisfied(mission, conditions)
	if not _was_done_already:
		_post_messages(get_tutor_id(), mission["messages"])
	_post(get_tutor_id(), ChatEngine.KIND_MISSION, str(mission["mission_id"]))
	if is_news:
		chat.announce(get_tutor_id(), _get_text("mission_notice").replace("{mission}", str(mission["title"])))


## The notice talks about what was finished. What comes next is on the mission card anyway.
func _complete_mission() -> void:
	var mission: Dictionary = missions.get_current()
	missions.finish_current(MissionEngine.DONE)
	_session.apply_effects("", mission.get("reward", {}), REWARD_REASON)
	if _was_done_already:
		_post(get_tutor_id(), ChatEngine.KIND_IN, _get_text("already_done"))
	else:
		_post_messages(get_tutor_id(), mission["done_messages"])
	_start_next_mission(false)
	chat.announce(get_tutor_id(), _get_text("mission_done_notice").replace("{mission}", str(mission["title"])))


## Meets a player who started before the chat existed.
func _adopt() -> void:
	_add_contacts()
	for contact: Dictionary in chat.get_known_contacts():
		chat.mark_read(str(contact["contact_id"]))
	var welcome: Dictionary = _config["welcome"]
	if conditions.is_met(_config["advanced_when"]):
		_start_conversation(get_tutor_id(), str(welcome["advanced_save"]))
		return
	missions.is_help_on = true
	_start_conversation(get_tutor_id(), str(welcome["early_save"]))
	_resume_missions(true)
