class_name StoryValidator
extends RefCounted
## Reads every conversation and mission and says in words what a writer got wrong. The test suite and
## tools/check_story.gd use it, the game does not.

const EFFECTS: Array[String] = ["set_flag", "trust", "xp", "cash", "reputation", "perk_points", "stress", "help"]
const HELP_VALUES: Array[String] = [StoryOperations.HELP_ON, StoryOperations.HELP_OFF, StoryOperations.HELP_SKIP]
const PLACEHOLDERS: Array[String] = ["founder", "company", "cash", "company_cash"]

var problems: Array[String] = []

var _stickers: Array[String] = []
var _contacts: Dictionary = {}
var _conversations: Dictionary = {}
var _missions: Dictionary = {}
var _npc_ids: Array[String] = []
var _location_ids: Array[String] = []


## The stickers are the ids of pictures, which the core cannot know by itself.
static func find_problems(sticker_ids: Array[String]) -> Array[String]:
	var validator: StoryValidator = StoryValidator.new()
	validator._stickers = sticker_ids
	validator._run()
	return validator.problems


func _run() -> void:
	var config: Dictionary = DataLoader.get_catalog(ChatEngine.CONFIG)
	for npc: Dictionary in DataLoader.get_entries("npcs", "npcs"):
		_npc_ids.append(str(npc["npc_id"]))
	for location: Dictionary in DataLoader.get_entries("locations", "locations"):
		_location_ids.append(str(location["location_id"]))
	for contact: Dictionary in config["contacts"]:
		_add_id(_contacts, contact, "contact_id", "data/chat/config.json")
	var files: Array[String] = []
	for catalog_name: String in DataLoader.get_catalog_names():
		if catalog_name.begins_with(ChatEngine.CONVERSATIONS_PREFIX):
			files.append(catalog_name)
			for conversation: Dictionary in DataLoader.get_entries(catalog_name, "conversations"):
				_add_id(_conversations, conversation, "conversation_id", catalog_name)
	for mission: Dictionary in DataLoader.get_entries(MissionEngine.CATALOG, "missions"):
		_add_id(_missions, mission, "mission_id", "data/missions.json")
	_check_config(config)
	for catalog_name: String in files:
		_check_conversations(catalog_name)
	for mission: Dictionary in _missions.values():
		_check_mission(mission)


func _add_id(known: Dictionary, entry: Dictionary, key: String, place: String) -> void:
	var id: String = str(entry.get(key, ""))
	if id.is_empty():
		problems.append("%s: an entry has no %s" % [place, key])
	elif known.has(id):
		problems.append("%s: %s '%s' is used twice" % [place, key, id])
	else:
		known[id] = entry


func _check_config(config: Dictionary) -> void:
	var place: String = "data/chat/config.json"
	if not _contacts.has(str(config.get("mission_contact_id", ""))):
		problems.append("%s: mission_contact_id is not a contact" % place)
	_check_condition(config.get("advanced_when", {}), place)
	for conversation_id: Variant in (config.get("welcome", {}) as Dictionary).values():
		if not _conversations.has(conversation_id):
			problems.append("%s: welcome uses the unknown conversation '%s'" % [place, conversation_id])
	for contact: Dictionary in _contacts.values():
		var contact_place: String = "%s, contact '%s'" % [place, contact["contact_id"]]
		for key: String in ["name", "role", "pace"]:
			if str(contact.get(key, "")).is_empty():
				problems.append("%s: no %s" % [contact_place, key])
		if not Color.html_is_valid(str(contact.get("color", ""))):
			problems.append("%s: color must look like #10B981" % contact_place)
		if contact.has("npc_id") and not _npc_ids.has(str(contact["npc_id"])):
			problems.append("%s: unknown npc_id '%s'" % [contact_place, contact["npc_id"]])
		if contact.has("menu_id") and not _conversations.has(contact["menu_id"]):
			problems.append("%s: unknown menu_id '%s'" % [contact_place, contact["menu_id"]])
		_check_condition(contact.get("known_when", {}), contact_place)


func _check_conversations(catalog_name: String) -> void:
	var contact_id: String = str(DataLoader.get_catalog(catalog_name).get("contact_id", ""))
	if not _contacts.has(contact_id):
		problems.append("data/%s.json: '%s' is not a contact" % [catalog_name, contact_id])
		return
	var has_npc: bool = (_contacts[contact_id] as Dictionary).has("npc_id")
	for conversation: Dictionary in DataLoader.get_entries(catalog_name, "conversations"):
		var place: String = "data/%s.json, '%s'" % [catalog_name, conversation.get("conversation_id", "?")]
		var nodes: Dictionary = conversation.get("nodes", {})
		if not nodes.has(conversation.get("start", "")):
			problems.append("%s: start '%s' is not a node" % [place, conversation.get("start", "")])
		_check_condition(conversation.get("when", {}), place)
		for node_id: String in nodes:
			_check_node(nodes[node_id], nodes, has_npc, "%s, node '%s'" % [place, node_id])


func _check_node(node: Dictionary, nodes: Dictionary, has_npc: bool, place: String) -> void:
	_check_messages(node.get("messages", []), place)
	for choice: Dictionary in node.get("choices", []):
		if str(choice.get("text", "")).is_empty():
			problems.append("%s: a reply has no text" % place)
		_check_text(str(choice.get("text", "")), place)
		var next: String = str(choice.get("next", ""))
		if not next.is_empty() and not nodes.has(next):
			problems.append("%s: next '%s' is not a node" % [place, next])
		if choice.has("skill") != choice.has("min_skill"):
			problems.append("%s: skill and min_skill belong together" % place)
		_check_condition(choice.get("when", {}), place)
		_check_effects(choice.get("effects", {}), has_npc, place)


func _check_mission(mission: Dictionary) -> void:
	var place: String = "data/missions.json, '%s'" % mission["mission_id"]
	if str(mission.get("title", "")).is_empty():
		problems.append("%s: no title" % place)
	_check_messages(mission.get("messages", []), place)
	_check_messages(mission.get("done_messages", []), place)
	for key: String in ["messages", "done_messages", "steps"]:
		if not mission.get(key) is Array:
			problems.append("%s: %s must be a list" % [place, key])
	var step_ids: Dictionary = {}
	var required: int = 0
	for step: Dictionary in mission.get("steps", []):
		_add_id(step_ids, step, "step_id", place)
		required += int(not bool(step.get("optional", false)))
		if str(step.get("text", "")).is_empty():
			problems.append("%s: a step has no text" % place)
		if (step.get("when", {}) as Dictionary).is_empty():
			problems.append("%s: step '%s' has no when, so it is done at once" % [place, step.get("step_id", "?")])
		_check_condition(step.get("when", {}), place)
	if required == 0:
		problems.append("%s: at least one step must not be optional" % place)
	_check_effects(mission.get("reward", {}), false, place)


func _check_messages(messages: Array, place: String) -> void:
	for message: Variant in messages:
		if message is Dictionary:
			if not _stickers.has(str((message as Dictionary).get("sticker", ""))):
				problems.append("%s: unknown sticker '%s'" % [place, (message as Dictionary).get("sticker", "")])
		else:
			_check_text(str(message), place)


func _check_text(text: String, place: String) -> void:
	for part: String in text.split("{").slice(1):
		if not PLACEHOLDERS.has(part.get_slice("}", 0)):
			problems.append("%s: unknown placeholder {%s}" % [place, part.get_slice("}", 0)])


func _check_effects(effects: Dictionary, has_npc: bool, place: String) -> void:
	for effect: String in effects:
		if not EFFECTS.has(effect):
			problems.append("%s: unknown effect '%s'" % [place, effect])
	if effects.has("trust") and not has_npc:
		problems.append("%s: trust only works for contacts with an npc_id" % place)
	if effects.has("help") and not HELP_VALUES.has(str(effects["help"])):
		problems.append("%s: help must be one of %s" % [place, ", ".join(HELP_VALUES)])
	var skill_ids: Array = DataLoader.get_section("simulation_config", "founder")["skill_ids"]
	for skill_id: String in effects.get("xp", {}):
		if not skill_ids.has(skill_id):
			problems.append("%s: unknown skill '%s'" % [place, skill_id])


func _check_condition(condition: Dictionary, place: String) -> void:
	for key: String in condition:
		var value: Variant = condition[key]
		match key:
			"at_least", "at_most":
				for fact: String in value as Dictionary:
					if not StoryConditions.FACTS.has(fact) and not StoryConditions.CAREER_STATS.has(fact):
						problems.append("%s: unknown fact '%s'" % [place, fact])
			"at_location":
				if not _location_ids.has(str(value)):
					problems.append("%s: unknown location '%s'" % [place, value])
			"trust":
				for npc_id: String in value as Dictionary:
					if not _npc_ids.has(npc_id):
						problems.append("%s: unknown person '%s'" % [place, npc_id])
			"mission_done":
				if not _missions.has(value):
					problems.append("%s: unknown mission '%s'" % [place, value])
			"conversation_done":
				if not _conversations.has(value):
					problems.append("%s: unknown conversation '%s'" % [place, value])
			"any":
				for option: Dictionary in value as Array:
					_check_condition(option, place)
			"not":
				_check_condition(value as Dictionary, place)
			_:
				if not StoryConditions.ALL_KEYS.has(key):
					problems.append("%s: unknown condition '%s'" % [place, key])
