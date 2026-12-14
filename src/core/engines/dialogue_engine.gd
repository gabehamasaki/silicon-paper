class_name DialogueEngine
extends RefCounted
## Walks one dialogue graph from data/dialogues. It decides what can be said; effects of a
## choice are returned to the caller, which applies them.

## Prefix of the flags that remember when a once-per-day choice was last used.
const DAILY_FLAG_PREFIX: String = "daily:"

var dialogue_id: String = ""
var npc_id: String = ""

var _nodes: Dictionary = {}
var _current_node_id: String = ""
var _founder: FounderData
var _npc_trust: Dictionary
var _day_number: int = 0


func _init(dialogue: Dictionary, founder: FounderData, npc_trust: Dictionary, day_number: int) -> void:
	dialogue_id = dialogue["dialogue_id"]
	npc_id = dialogue["npc_id"]
	_nodes = dialogue["nodes"]
	_founder = founder
	_npc_trust = npc_trust
	_day_number = day_number
	for entry_point: Dictionary in dialogue["entry_points"]:
		if not entry_point.has("requires_flag") or founder.has_flag(str(entry_point["requires_flag"])):
			_current_node_id = entry_point["node"]
			break


## Continues at a node reached earlier.
func resume(node_id: String) -> void:
	_current_node_id = node_id if _nodes.has(node_id) else ""


func get_node_id() -> String:
	return _current_node_id


func is_finished() -> bool:
	return _current_node_id.is_empty()


func get_text() -> String:
	return "" if is_finished() else str(_nodes[_current_node_id]["text"])


## Choices visible right now. Each entry has: index, text, is_available, skill
## (empty for a trust check) and required_value (0 when there is no check).
## Choices locked by a skill or trust check stay visible so the player knows what to work towards.
func get_choices() -> Array[Dictionary]:
	var visible_choices: Array[Dictionary] = []
	if is_finished():
		return visible_choices
	var choices: Array = _nodes[_current_node_id].get("choices", [])
	for index: int in range(choices.size()):
		var choice: Dictionary = choices[index]
		if _is_hidden(choice, index):
			continue
		visible_choices.append({
			"index": index,
			"text": choice["text"],
			"is_available": _passes_checks(choice),
			"skill": choice.get("skill", ""),
			"required_value": int(choice.get("min_skill", choice.get("min_trust", 0))),
		})
	return visible_choices


## Takes a choice and returns its effects. Unavailable choices change nothing and return {}.
func choose(index: int) -> Dictionary:
	if is_finished():
		return {}
	var choices: Array = _nodes[_current_node_id].get("choices", [])
	if index < 0 or index >= choices.size():
		return {}
	var choice: Dictionary = choices[index]
	if _is_hidden(choice, index) or not _passes_checks(choice):
		return {}
	if bool(choice.get("once_per_day", false)):
		_founder.story_flags[_get_daily_flag(index)] = _day_number
	_current_node_id = choice.get("next", "")
	return choice.get("effects", {})


func _is_hidden(choice: Dictionary, index: int) -> bool:
	if choice.has("requires_flag") and not _founder.has_flag(str(choice["requires_flag"])):
		return true
	if choice.has("blocked_by_flag") and _founder.has_flag(str(choice["blocked_by_flag"])):
		return true
	return bool(choice.get("once_per_day", false)) and _founder.story_flags.get(_get_daily_flag(index)) == _day_number


func _passes_checks(choice: Dictionary) -> bool:
	if choice.has("skill") and _founder.get_skill(str(choice["skill"])) < int(choice["min_skill"]):
		return false
	return not choice.has("min_trust") or int(_npc_trust.get(npc_id, 0)) >= int(choice["min_trust"])


func _get_daily_flag(choice_index: int) -> String:
	var choice: Dictionary = _nodes[_current_node_id]["choices"][choice_index]
	# A topic can be brought up at several nodes, and still only once a day.
	if choice.has("topic"):
		return "%s%s:%s" % [DAILY_FLAG_PREFIX, dialogue_id, choice["topic"]]
	return "%s%s:%s:%d" % [DAILY_FLAG_PREFIX, dialogue_id, _current_node_id, choice_index]
