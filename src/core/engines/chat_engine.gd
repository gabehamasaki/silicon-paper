class_name ChatEngine
extends RefCounted
## Contacts and their message history. Conversations come from data/chat/conversations, and the
## replies follow the rules of DialogueEngine. Effects and conditions are up to StoryOperations.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["threads", "started", "finished", "last_friend_day"]

const CONFIG: String = "chat/config"
const CONVERSATIONS_PREFIX: String = "chat/conversations/"
const PACE_INSTANT: String = "instant"

## Kinds of messages. A mission message carries the id of the mission as its text.
const KIND_IN: String = "in"
const KIND_OUT: String = "out"
const KIND_STICKER: String = "sticker"
const KIND_MISSION: String = "mission"
const KIND_NOTE: String = "note"

## Maps a contact id to { "messages", "unread", "conversation_id", "node_id", "since_day" }.
## Every message has: kind, text, day and minute, the minute of that day.
var threads: Dictionary = {}
## Map a conversation id to the day it started and ended.
var started: Dictionary = {}
var finished: Dictionary = {}
## Day somebody other than the tutor last wrote first.
var last_friend_day: int = 0

## Goes up with every change, so the UI knows when to draw again. Never saved.
var revision: int = 0

var _config: Dictionary
var _contacts: Array[Dictionary] = []
## Maps a contact id to its conversations, in the order of the file.
var _conversations: Dictionary = {}
var _conversations_by_id: Dictionary = {}
## Maps a contact id to the headline the player has not been told about yet. Never saved.
var _news: Dictionary = {}


func _init() -> void:
	_config = DataLoader.get_catalog(CONFIG)
	_contacts = DataLoader.get_entries(CONFIG, "contacts")
	for catalog_name: String in DataLoader.get_catalog_names():
		if not catalog_name.begins_with(CONVERSATIONS_PREFIX):
			continue
		var contact_id: String = DataLoader.get_catalog(catalog_name)["contact_id"]
		for conversation: Dictionary in DataLoader.get_entries(catalog_name, "conversations"):
			if not _conversations.has(contact_id):
				_conversations[contact_id] = [] as Array[Dictionary]
			(_conversations[contact_id] as Array[Dictionary]).append(conversation)
			_conversations_by_id[conversation["conversation_id"]] = conversation


# --- Contacts ----------------------------------------------------------------------------------


func get_all_contacts() -> Array[Dictionary]:
	return _contacts


## Returns an empty dictionary for an unknown id.
func get_contact(contact_id: String) -> Dictionary:
	for contact: Dictionary in _contacts:
		if contact["contact_id"] == contact_id:
			return contact
	return {}


func is_known(contact_id: String) -> bool:
	return threads.has(contact_id)


## Contacts of the player, the one who wrote last first.
func get_known_contacts() -> Array[Dictionary]:
	var known: Array[Dictionary] = []
	for contact: Dictionary in _contacts:
		if is_known(str(contact["contact_id"])):
			known.append(contact)
	known.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var left_time: int = _get_last_time(str(left["contact_id"]))
		var right_time: int = _get_last_time(str(right["contact_id"]))
		# sort_custom is not stable, so equal times need an order of their own.
		return left_time > right_time if left_time != right_time else _contacts.find(left) < _contacts.find(right)
	)
	return known


func add_contact(contact_id: String, day: int) -> void:
	if is_known(contact_id):
		return
	threads[contact_id] = {"messages": [], "unread": 0, "conversation_id": "", "node_id": "", "since_day": day}
	revision += 1


func get_known_since(contact_id: String) -> int:
	return int(threads[contact_id]["since_day"]) if is_known(contact_id) else 0


# --- Messages ----------------------------------------------------------------------------------


func get_messages(contact_id: String) -> Array:
	return threads[contact_id]["messages"] if is_known(contact_id) else []


func get_unread(contact_id: String) -> int:
	return int(threads[contact_id]["unread"]) if is_known(contact_id) else 0


func get_total_unread() -> int:
	var total: int = 0
	for contact_id: String in threads:
		total += get_unread(contact_id)
	return total


func mark_read(contact_id: String) -> void:
	_news.erase(contact_id)
	if get_unread(contact_id) > 0:
		threads[contact_id]["unread"] = 0
		revision += 1


## Adds a message to the history and tells the player about it.
func post(contact_id: String, kind: String, text: String, day: int) -> void:
	if not is_known(contact_id):
		return
	var clock: WorldClockState = GameState.world_clock
	var messages: Array = threads[contact_id]["messages"]
	messages.append({
		"kind": kind, "text": text, "day": day,
		"minute": clock.hour * int(StoryConditions.MINUTES_PER_HOUR) + clock.minute, "time": clock.total_minutes,
	})
	while messages.size() > int(_config["rules"]["messages_kept_per_contact"]):
		messages.pop_front()
	if kind != KIND_OUT and kind != KIND_NOTE:
		threads[contact_id]["unread"] = mini(get_unread(contact_id) + 1, messages.size())
	if kind == KIND_IN and not _news.has(contact_id):
		_news[contact_id] = text
	revision += 1


## Replaces what the next notice about this contact says.
func announce(contact_id: String, headline: String) -> void:
	_news[contact_id] = headline


## One headline per contact for everything that arrived since the last call. Keys: contact_id, text.
func take_news() -> Array[Dictionary]:
	var news: Array[Dictionary] = []
	for contact_id: String in _news:
		news.append({"contact_id": contact_id, "text": _news[contact_id]})
	_news.clear()
	return news


# --- Conversations -----------------------------------------------------------------------------


func get_conversations(contact_id: String) -> Array[Dictionary]:
	return _conversations.get(contact_id, [] as Array[Dictionary])


func get_conversation(conversation_id: String) -> Dictionary:
	return _conversations_by_id.get(conversation_id, {})


func is_conversation_finished(conversation_id: String) -> bool:
	return finished.has(conversation_id)


func was_started(conversation_id: String) -> bool:
	return started.has(conversation_id)


## The conversation that waits for a reply, or an empty string.
func get_open_conversation(contact_id: String) -> String:
	return str(threads[contact_id]["conversation_id"]) if is_known(contact_id) else ""


func open_conversation(contact_id: String, conversation_id: String, day: int) -> void:
	_close(contact_id, day)
	started[conversation_id] = day
	threads[contact_id]["conversation_id"] = conversation_id
	threads[contact_id]["node_id"] = get_conversation(conversation_id)["start"]
	revision += 1


## The graph the replies of a contact come from right now: the open conversation, or else the menu.
## Returns null when there is nothing to answer.
func create_dialogue(contact_id: String, founder: FounderData, npc_trust: Dictionary, day: int) -> DialogueEngine:
	var conversation_id: String = get_open_conversation(contact_id)
	var contact: Dictionary = get_contact(contact_id)
	if conversation_id.is_empty():
		conversation_id = str(contact.get("menu_id", ""))
	var conversation: Dictionary = get_conversation(conversation_id)
	if conversation.is_empty():
		return null
	var graph: Dictionary = {
		"dialogue_id": conversation_id, "npc_id": str(contact.get("npc_id", "")), "nodes": conversation["nodes"],
		"entry_points": [{"node": conversation["start"]}],
	}
	var dialogue: DialogueEngine = DialogueEngine.new(graph, founder, npc_trust, day)
	if not get_open_conversation(contact_id).is_empty():
		dialogue.resume(str(threads[contact_id]["node_id"]))
	return dialogue


## Follows a reply. An empty node ends the conversation, and so does a node nobody can answer.
func go_to(contact_id: String, conversation_id: String, node_id: String, day: int) -> void:
	var nodes: Dictionary = get_conversation(conversation_id).get("nodes", {})
	if node_id.is_empty() or (nodes.get(node_id, {}) as Dictionary).get("choices", []).is_empty():
		threads[contact_id]["conversation_id"] = conversation_id
		_close(contact_id, day)
		return
	threads[contact_id]["conversation_id"] = conversation_id
	threads[contact_id]["node_id"] = node_id
	revision += 1


func _close(contact_id: String, day: int) -> void:
	var conversation_id: String = get_open_conversation(contact_id)
	if not conversation_id.is_empty():
		finished[conversation_id] = day
	threads[contact_id]["conversation_id"] = ""
	threads[contact_id]["node_id"] = ""
	revision += 1


## The texts may have changed since the game was saved. History stays, broken references go.
func drop_unknown(missions: MissionEngine) -> void:
	for contact_id: String in threads.keys():
		if get_contact(contact_id).is_empty():
			threads.erase(contact_id)
			continue
		var thread: Dictionary = threads[contact_id]
		var nodes: Dictionary = get_conversation(str(thread["conversation_id"])).get("nodes", {})
		if not nodes.has(thread["node_id"]):
			thread["conversation_id"] = ""
			thread["node_id"] = ""
		thread["messages"] = (thread["messages"] as Array).filter(func(message: Dictionary) -> bool:
			return message["kind"] != KIND_MISSION or not missions.get_mission(str(message["text"])).is_empty()
		)
		thread["unread"] = mini(int(thread["unread"]), (thread["messages"] as Array).size())
	_news.clear()
	revision += 1


func _get_last_time(contact_id: String) -> int:
	var messages: Array = get_messages(contact_id)
	return int(messages[-1]["time"]) if not messages.is_empty() else 0
