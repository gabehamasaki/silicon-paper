class_name SoundDirector
extends Node
## Plays every sound of the game. Listens to EventBus and to all buttons, so the rest of the game
## rarely needs to know that sound exists. What plays when comes from data/audio_config.json.

const CONFIG: String = "audio_config"
const BUTTON_SOUND: String = "click"
const SILENT_DB: float = -60.0
const MIX_WAIT_MS: int = 100

var _config: Dictionary
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
## Maps a sound id to the tick it was last played at.
var _last_played: Dictionary = {}
## Maps a bus to the player that is audible there right now.
var _loops: Dictionary = {}
## Maps a bus to the id of the track playing on it.
var _track_ids: Dictionary = {}
var _player: PlayerActor3D
var _walked: float = 0.0
var _last_position: Vector3 = Vector3.ZERO


func _ready() -> void:
	_config = DataLoader.get_catalog(CONFIG)
	for entry: Dictionary in _config["buses"]:
		if AudioServer.get_bus_index(str(entry["bus"])) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, str(entry["bus"]))
	for _index: int in int(_config["voices"]):
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		voice.bus = &"Sfx"
		add_child(voice)
		_voices.append(voice)
	apply_settings()
	get_tree().node_added.connect(_on_node_added)
	EventBus.market_alert_posted.connect(_on_alert)
	EventBus.cash_changed.connect(_on_cash_changed)
	EventBus.floor_transition_requested.connect(_on_floor_transition)
	EventBus.scene_transition_requested.connect(_on_scene_transition)
	EventBus.awards_ceremony_completed.connect(_on_ceremony_completed)


## The engine reports sounds that still play at the end as leaked. Its audio thread needs a moment
## to let go of them.
func _exit_tree() -> void:
	for player: Node in find_children("*", "AudioStreamPlayer", true, false):
		(player as AudioStreamPlayer).stop()
		(player as AudioStreamPlayer).stream = null
	OS.delay_msec(MIX_WAIT_MS)


## Follows the steps of the founder.
func set_player(player: PlayerActor3D) -> void:
	_player = player
	_last_position = player.global_position


## Gives a sound to buttons that were built before this node. Later ones are found on their own.
func adopt_buttons(root: Node) -> void:
	for button: Node in root.find_children("*", "BaseButton", true, false):
		_on_node_added(button)


func apply_settings() -> void:
	for entry: Dictionary in _config["buses"]:
		var bus_index: int = AudioServer.get_bus_index(str(entry["bus"]))
		var volume: float = GameSettings.get_percent(str(entry["setting_id"])) / 100.0
		AudioServer.set_bus_mute(bus_index, volume <= 0.0)
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(maxf(volume, 0.001)))


## Repeats within the minimum interval are dropped, so fast simulation does not turn into noise.
## Returns true when the sound was played.
func play(sound_id: String) -> bool:
	var sound: Dictionary = _config["sounds"][sound_id]
	var now: int = Time.get_ticks_msec()
	if _last_played.has(sound_id) and now - int(_last_played[sound_id]) < int(sound["min_interval_ms"]):
		return false
	_last_played[sound_id] = now
	var voice: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = load(str(sound["path"])) as AudioStream
	voice.volume_db = float(sound["volume_db"])
	var jitter: float = float(sound["pitch_jitter"])
	voice.pitch_scale = randf_range(1.0 - jitter, 1.0 + jitter)
	voice.play()
	return true


## Fades to the music and the surroundings of a location.
func enter_location(location_id: String) -> void:
	_enter_scene((_config["scenes"] as Dictionary).get(location_id, _config["default_scene"]))


func enter_menu() -> void:
	_enter_scene(_config["menu_scene"])


func _enter_scene(scene: Dictionary) -> void:
	_play_track(str(scene["music"]))
	_play_track(str(scene["ambience"]))


func get_track_id(bus: String) -> String:
	return str(_track_ids.get(bus, ""))


func _process(_delta: float) -> void:
	if _player == null:
		return
	var step: Vector3 = _player.global_position - _last_position
	_last_position = _player.global_position
	step.y = 0.0
	var step_length: float = float(_config["footstep_distance"])
	# Doors and desks move the founder at once, which is not walking.
	if not _player.is_input_enabled or step.length() > step_length:
		_walked = 0.0
		return
	_walked += step.length()
	if _walked >= step_length:
		_walked = 0.0
		play("footstep")


func _play_track(track_id: String) -> void:
	var track: Dictionary = _config["tracks"][track_id]
	var bus: String = track["bus"]
	if get_track_id(bus) == track_id:
		return
	_track_ids[bus] = track_id
	var fade: float = float(_config["crossfade_seconds"])
	if _loops.has(bus):
		var old: AudioStreamPlayer = _loops[bus]
		var fade_out: Tween = old.create_tween()
		fade_out.tween_property(old, "volume_db", SILENT_DB, fade)
		fade_out.tween_callback(old.queue_free)
	var loop: AudioStreamPlayer = AudioStreamPlayer.new()
	loop.bus = StringName(bus)
	loop.stream = _load_loop(str(track["path"]))
	loop.volume_db = SILENT_DB
	add_child(loop)
	loop.play()
	loop.create_tween().tween_property(loop, "volume_db", float(track["volume_db"]), fade)
	_loops[bus] = loop


func _load_loop(path: String) -> AudioStreamWAV:
	var stream: AudioStreamWAV = load(path) as AudioStreamWAV
	if stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return stream


func _on_node_added(node: Node) -> void:
	var button: BaseButton = node as BaseButton
	if button != null and not button.pressed.is_connected(_on_button_pressed):
		button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	play(BUTTON_SOUND)


func _on_alert(severity: String, _title: String, _description: String) -> void:
	var sounds: Dictionary = _config["alert_sounds"]
	if sounds.has(severity):
		play(str(sounds[severity]))


func _on_cash_changed(entity_id: String, _new_cash: float, delta: float, reason: String) -> void:
	if entity_id == GameSession.FOUNDER_ENTITY_ID and delta > 0.0 and not _config["silent_income_reasons"].has(reason):
		play("cash")


func _on_floor_transition(_building_id: String, _floor_index: int) -> void:
	play("elevator")


func _on_scene_transition(_location_id: String, _spawn_point_id: String) -> void:
	play("door")


func _on_ceremony_completed(_year: int, _winners: Dictionary) -> void:
	play("award")
