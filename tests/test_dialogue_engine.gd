extends HeadlessTestCase
## Dialogue graph integrity, skill and trust checks, and effects.

const KNOWN_EFFECTS: Array[String] = ["trust", "set_flag", "xp", "cash", "reputation", "perk_points", "stress"]

var _session: GameSession


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 1)


func test_every_dialogue_graph_is_valid() -> bool:
	var skill_ids: Array = DataLoader.get_section("simulation_config", "founder")["skill_ids"]
	for npc: Dictionary in DataLoader.get_entries("npcs", "npcs"):
		var graph: Dictionary = DataLoader.get_catalog("dialogues/%s" % npc["dialogue_id"])
		var nodes: Dictionary = graph["nodes"]
		check_equal(graph["npc_id"], npc["npc_id"], "Dialogue owner")
		var reachable: Array[String] = []
		for entry_point: Dictionary in graph["entry_points"]:
			reachable.append(str(entry_point["node"]))
		check(not (graph["entry_points"] as Array).back().has("requires_flag"), "The last entry point is unconditional")
		for node_id: String in nodes:
			var has_open_choice: bool = false
			for choice: Dictionary in nodes[node_id]["choices"]:
				var next_id: String = choice["next"]
				check(next_id.is_empty() or nodes.has(next_id), "%s/%s leads to unknown '%s'" % [npc["npc_id"], node_id, next_id])
				reachable.append(next_id)
				if choice.has("skill"):
					check(skill_ids.has(choice["skill"]), "%s/%s checks an unknown skill" % [npc["npc_id"], node_id])
				var is_conditional: bool = false
				for condition: String in ["skill", "min_trust", "requires_flag", "blocked_by_flag", "once_per_day"]:
					is_conditional = is_conditional or choice.has(condition)
				has_open_choice = has_open_choice or not is_conditional
				for effect_id: String in choice.get("effects", {}):
					check(KNOWN_EFFECTS.has(effect_id), "%s/%s has unknown effect %s" % [npc["npc_id"], node_id, effect_id])
			check(has_open_choice, "%s/%s can trap the player" % [npc["npc_id"], node_id])
		for node_id: String in nodes:
			check(reachable.has(node_id), "%s/%s is unreachable" % [npc["npc_id"], node_id])
	return true


func test_first_meeting_changes_trust_and_next_conversation() -> bool:
	check(_session.start_dialogue("npc_bea_brewster"), "Dialogue starts")
	check(not _session.start_dialogue("npc_max_watts"), "Only one dialogue at a time")
	var first_text: String = _session.dialogue.get_text()
	_session.choose_dialogue_option(0)
	check_equal(_session.get_trust("npc_bea_brewster"), 15, "Trust after a friendly answer")
	_session.end_dialogue()
	_session.start_dialogue("npc_bea_brewster")
	check(_session.dialogue.get_text() != first_text, "Bea remembers the founder")
	_session.end_dialogue()
	check(_session.dialogue == null, "Dialogue ends")
	return true


func test_skill_check_locks_choice() -> bool:
	_session.start_dialogue("npc_priya_pitchford")
	var pitch: Dictionary = _session.dialogue.get_choices()[0]
	check(not pitch["is_available"], "Negotiation 5 is not enough")
	check_equal([pitch["skill"], pitch["required_value"]], ["negotiation", 15], "Requirement shown to the player")
	var text_before: String = _session.dialogue.get_text()
	_session.choose_dialogue_option(0)
	check_equal(_session.dialogue.get_text(), text_before, "A locked choice does nothing")
	_session.founder.set_skill("negotiation", 15)
	check(_session.dialogue.get_choices()[0]["is_available"], "Enough skill unlocks the choice")
	_session.choose_dialogue_option(0)
	check_equal(_session.get_trust("npc_priya_pitchford"), 18, "Trust after the skill check")
	_session.end_dialogue()
	return true


func test_daily_choice_returns_next_day() -> bool:
	_session.founder.story_flags["met_otto"] = 1
	var count_first: int = _count_choices("npc_otto_kernel")
	_session.start_dialogue("npc_otto_kernel")
	_session.choose_dialogue_option(0)
	_session.end_dialogue()
	check_equal(_count_choices("npc_otto_kernel"), count_first - 1, "Daily choice disappears after use")
	SimulationClock.advance_minutes(1440)
	check_equal(_count_choices("npc_otto_kernel"), count_first, "Daily choice returns the next day")
	return true


func _count_choices(npc_id: String) -> int:
	_session.start_dialogue(npc_id)
	var count: int = _session.dialogue.get_choices().size()
	_session.end_dialogue()
	return count
