class_name SocialDirector
extends Node
## Makes people notice each other: somebody the founder knows waves, both sides move while they talk, and
## gestures of the founder get an answer. Nothing here decides anything, it only plays.

const CATALOG: String = "animations"
const BUBBLE_SECONDS: float = 1.6
const TALK: StringName = &"talk"
const LISTEN: StringName = &"listen"
const WAVE: StringName = &"wave"
const CHEER: StringName = &"cheer"
const BURNOUT: StringName = &"burnout"
const CHEER_SECONDS: float = 1.6
const ANSWER_SECONDS: float = 2.0
## Keeps talking a moment longer than the text needs to appear.
const TALK_MARGIN: float = 0.4
const ICON_TRUST_UP: String = "heart"
const ICON_TRUST_DOWN: String = "mood_sad"
const ICON_SKILL: String = "star"
const FOUNDER_FIDGETS: Array[StringName] = [&"look_around", &"stretch"]
const NPC_FIDGETS: Array[StringName] = [&"look_around", &"stretch"]

## Set by GameRoot. Returns the WorldLocation the founder is in.
var get_location: Callable

var _player: PlayerActor3D
var _greeted: Dictionary[String, bool] = {}
var _speaker: BaseActor3D
var _speaker_id: String = ""
var _speaker_trust: int = 0
var _node_id: String = ""


func setup(player: PlayerActor3D) -> void:
	_player = player
	EventBus.dialogue_started.connect(_on_dialogue_started)
	EventBus.dialogue_ended.connect(_on_dialogue_ended)
	EventBus.npc_trust_changed.connect(_on_trust_changed)
	EventBus.founder_skill_leveled_up.connect(_on_skill_up)


static func get_emotes() -> Array[Dictionary]:
	return DataLoader.get_entries(CATALOG, "emotes")


func _process(_delta: float) -> void:
	var session: GameSession = GameSession.current
	if session == null or _get_location() == null:
		return
	_update_dialogue(session)
	_greet_people(session)


## Call after every change of place, so people greet again.
func enter() -> void:
	_greeted.clear()
	_speaker = null
	_player.stop_gesture()


## Who stands around idles with small gestures, whoever is busy does not.
func set_founder_idle(is_idle: bool) -> void:
	if is_idle != _player.fidgets.is_empty():
		return
	if is_idle:
		_player.fidgets = FOUNDER_FIDGETS
	else:
		_player.fidgets = []


## Returns true when the key belongs to a gesture.
func handle_key(key: Key) -> bool:
	for emote: Dictionary in get_emotes():
		if OS.find_keycode_from_string(str(emote["key"])) == key:
			play_emote(emote)
			return true
	return false


func play_emote(emote: Dictionary) -> void:
	var seconds: float = float(emote["seconds"])
	_player.express(StringName(str(emote["clip"])), seconds)
	_player.show_bubble(str(emote["icon"]), BUBBLE_SECONDS)
	var location: WorldLocation = _get_location()
	var reach: float = float(DataLoader.get_catalog(CATALOG)["emote_reach"])
	var answers: Array = emote["answers"]
	for npc_id: String in location.get_npc_actors():
		var actor: BaseActor3D = location.get_npc_actor(npc_id)
		if actor.global_position.distance_to(_player.global_position) <= reach:
			_answer(actor, answers)
	var city: CityLocation = location as CityLocation
	if city == null:
		return
	for walker: CityWalker in city.get_crowd().get_residents_near(_player.global_position, reach):
		walker.stop_for(_player.global_position, seconds + 1.0)
		_answer(walker.actor, answers)
		if StringName(str(emote["clip"])) == WAVE:
			GameSession.current.people.wave_back(walker.person_id)


func _answer(actor: BaseActor3D, answers: Array) -> void:
	if actor.resting_animation == BURNOUT:
		return
	actor.face_towards(_player.global_position)
	actor.express(StringName(str(answers[randi_range(0, answers.size() - 1)])), ANSWER_SECONDS)


func _greet_people(session: GameSession) -> void:
	if session.dialogue != null:
		return
	var location: WorldLocation = _get_location()
	var reach: float = float(DataLoader.get_catalog(CATALOG)["greet_reach"])
	for npc_id: String in location.get_npc_actors():
		var actor: BaseActor3D = location.get_npc_actor(npc_id)
		if actor.resting_animation == BURNOUT:
			continue
		if actor.resting_animation == &"idle" and actor.fidgets.is_empty():
			actor.fidgets = NPC_FIDGETS
		if actor.global_position.distance_to(_player.global_position) > reach:
			_greeted.erase(npc_id)
		elif not _greeted.has(npc_id):
			_greeted[npc_id] = true
			if session.get_trust(npc_id) > 0:
				actor.face_towards(_player.global_position)
				actor.express(WAVE)


func _get_location() -> WorldLocation:
	return get_location.call() as WorldLocation


# --- Conversations -----------------------------------------------------------------------------


## Whoever says something moves, and the other side listens.
func _update_dialogue(session: GameSession) -> void:
	if session.dialogue == null or not is_instance_valid(_speaker) or _node_id == session.dialogue.get_node_id():
		return
	_node_id = session.dialogue.get_node_id()
	if _speaker.resting_animation != BURNOUT:
		_speaker.express(TALK, session.dialogue.get_text().length() / DialogueOverlay.CHARACTERS_PER_SECOND + TALK_MARGIN)
	_player.express(LISTEN, INF)


func _on_dialogue_started(_dialogue_id: String, npc_id: String) -> void:
	_speaker = _get_location().get_npc_actor(npc_id) if _get_location() != null else null
	_speaker_id = npc_id
	_speaker_trust = GameSession.current.get_trust(npc_id)
	_node_id = ""


func _on_dialogue_ended(_dialogue_id: String) -> void:
	_speaker = null
	_player.stop_gesture()


func _on_trust_changed(npc_id: String, new_trust: int) -> void:
	if npc_id != _speaker_id or not is_instance_valid(_speaker) or new_trust == _speaker_trust:
		return
	_speaker.show_bubble(ICON_TRUST_UP if new_trust > _speaker_trust else ICON_TRUST_DOWN, BUBBLE_SECONDS)
	_speaker_trust = new_trust


func _on_skill_up(_skill_id: String, _new_level: int) -> void:
	var session: GameSession = GameSession.current
	if session == null or not _player.is_visible_in_tree():
		return
	if session.activity == null and session.dialogue == null:
		_player.express(CHEER, CHEER_SECONDS)
	_player.show_bubble(ICON_SKILL, BUBBLE_SECONDS)
