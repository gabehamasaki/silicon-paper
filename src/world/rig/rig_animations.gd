class_name RigAnimations
extends RefCounted
## Adds the gestures of data/animations.json to the AnimationPlayer of a rig. The rig scene itself stays
## as it is. A rig without the needed bones simply keeps its own animations.

const CATALOG: String = "animations"
const LIBRARY: StringName = &"gestures"
const TURN_PROPERTY: String = "rotation"
const PLACE_PROPERTY: String = "position"
const SCALE_PROPERTY: String = "scale"

## Every rig plays the same clips, so they are only built once.
static var _library: AnimationLibrary
## Maps a clip id to its name inside of the library.
static var _names: Dictionary[StringName, StringName] = {}


static func attach(rig: Node2D, player: AnimationPlayer) -> void:
	if player == null or player.has_animation_library(LIBRARY) or not _fits(rig):
		return
	if _library == null:
		_library = _create_library()
	player.add_animation_library(LIBRARY, _library)
	player.playback_default_blend_time = float(DataLoader.get_catalog(CATALOG)["blend_seconds"])


## Name the AnimationPlayer knows a clip by. Clips of the rig itself come first.
static func resolve(player: AnimationPlayer, clip_id: StringName) -> StringName:
	if player.has_animation(clip_id):
		return clip_id
	if not _names.has(clip_id):
		_names[clip_id] = StringName("%s/%s" % [LIBRARY, clip_id])
	var own_name: StringName = _names[clip_id]
	return own_name if player.has_animation(own_name) else &""


static func get_clip_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(DataLoader.get_section(CATALOG, "clips").keys())
	return ids


## What the hand holds during a clip. Empty when it is up to the appearance.
static func get_prop(clip_id: StringName) -> String:
	var clip: Dictionary = DataLoader.get_section(CATALOG, "clips").get(str(clip_id), {})
	return str(clip.get("prop", ""))


static func _fits(rig: Node2D) -> bool:
	for path: String in DataLoader.get_section(CATALOG, "bones").values():
		if not rig.has_node(path):
			return false
	return true


static func _create_library() -> AnimationLibrary:
	var library: AnimationLibrary = AnimationLibrary.new()
	var clips: Dictionary = DataLoader.get_section(CATALOG, "clips")
	for clip_id: String in clips:
		library.add_animation(StringName(clip_id), _create_clip(clips[clip_id]))
	return library


## Every clip moves every part, so nothing of the previous one is left over.
static func _create_clip(clip: Dictionary) -> Animation:
	var animation: Animation = Animation.new()
	animation.length = float(clip["length"])
	animation.loop_mode = Animation.LOOP_LINEAR if bool(clip["loop"]) else Animation.LOOP_NONE
	var bones: Dictionary = DataLoader.get_section(CATALOG, "bones")
	var rest_pose: Dictionary = DataLoader.get_section(CATALOG, "rest_pose")
	var rest_places: Dictionary = DataLoader.get_section(CATALOG, "rest_places")
	var turns: Dictionary = clip.get("turns", {})
	var places: Dictionary = clip.get("places", {})
	var scales: Dictionary = clip.get("scales", {})
	for part_id: String in bones:
		if part_id in ["eyes", "mouth"]:
			_add_track(animation, bones[part_id], SCALE_PROPERTY, scales.get(part_id, [[0, 1, 1]]))
		else:
			_add_track(animation, bones[part_id], TURN_PROPERTY, turns.get(part_id, [[0, rest_pose.get(part_id, 0)]]))
		if rest_places.has(part_id):
			_add_track(animation, bones[part_id], PLACE_PROPERTY, places.get(part_id, [[0] + (rest_places[part_id] as Array)]))
	return animation


static func _add_track(animation: Animation, path: String, property: String, keys: Array) -> void:
	var track: int = animation.add_track(Animation.TYPE_VALUE)
	animation.track_set_path(track, NodePath("%s:%s" % [path, property]))
	# A smooth curve swings past its keys, which would stretch the eyes at every blink.
	animation.track_set_interpolation_type(
		track, Animation.INTERPOLATION_LINEAR if property == SCALE_PROPERTY else Animation.INTERPOLATION_CUBIC
	)
	for key: Array in keys:
		var value: Variant = (
			deg_to_rad(float(key[1])) if property == TURN_PROPERTY else Vector2(float(key[1]), float(key[2]))
		)
		animation.track_insert_key(track, float(key[0]), value)
