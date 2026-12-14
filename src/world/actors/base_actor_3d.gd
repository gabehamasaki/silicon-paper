class_name BaseActor3D
extends CharacterBody3D
## A character in the 2.5D world. Its 2D rig renders into a transparent SubViewport, and the
## resulting texture is shown on a lit, shadow-casting billboard.

const MIN_FACING_SPEED: float = 0.05
## From this pace on people run.
const RUN_PACE: float = 1.3
const RUN_ANIMATION: StringName = &"run"
const BUBBLE_GAP: float = 0.28
const BUBBLE_SIZE: float = 0.46
const BUBBLE_POP_SECONDS: float = 0.16

## Point this at character_rig_2d.tscn once the final rig exists.
@export var rig_scene: PackedScene
## Appearance slot overrides, see data/character_parts.json.
@export var appearance: Dictionary = {}
## Played whenever the actor stands still.
@export var resting_animation: StringName = &"idle"
@export var walk_animation: StringName = &"walk"
@export_range(0.1, 10.0, 0.1, "suffix:m/s") var move_speed: float = 2.6
@export_range(0.5, 3.0, 0.01, "suffix:m") var body_height: float = 1.75

## Small gestures while standing around, played once in a while. Empty for people who stand still.
var fidgets: Array[StringName] = []

## Share of the normal walking speed. Runners also move their legs faster.
var pace: float = 1.0

var _rig: Node2D
var _animation_player: AnimationPlayer
var _move_direction: Vector3 = Vector3.ZERO
## A gesture that plays on top of the resting animation until its time is over.
var _gesture: StringName = &""
var _gesture_seconds: float = 0.0
var _seconds_to_fidget: float = 0.0
var _shown_prop: String = ""
var _bubble: Sprite3D
var _bubble_seconds: float = 0.0
var _bubble_icon: String = ""

@onready var _rig_viewport: SubViewport = $RigViewport
@onready var _billboard: Sprite3D = $Billboard


func _ready() -> void:
	_setup_rig()
	_setup_billboard()
	_seconds_to_fidget = _pick_fidget_pause()
	_update_animation()


func _process(delta: float) -> void:
	advance_gestures(delta)


func _physics_process(delta: float) -> void:
	velocity.x = _move_direction.x * move_speed * pace
	velocity.z = _move_direction.z * move_speed * pace
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	_update_facing()
	_update_animation()


## World-space direction on the ground plane. Vector3.ZERO stops the actor.
func set_move_direction(direction: Vector3) -> void:
	_move_direction = Vector3(direction.x, 0.0, direction.z).limit_length(1.0)


## Moves without physics, for people whose way is known to be free. Staying in place ends the walk.
func glide_to(new_position: Vector3) -> void:
	var step: Vector3 = new_position - position
	position = new_position
	set_move_direction(step.normalized())
	velocity = step
	_update_facing()
	velocity = Vector3.ZERO
	_update_animation()


func set_appearance(new_appearance: Dictionary) -> void:
	appearance = new_appearance.duplicate()
	if _rig != null:
		AppearanceApplier.apply(_rig, appearance)
		_shown_prop = ""
		_update_prop()


func set_resting_animation(animation_name: StringName) -> void:
	resting_animation = animation_name
	_update_animation()


## Call after set_move_direction when the actor does not run its own physics.
func refresh_animation() -> void:
	_update_animation()


func set_facing_left(is_left: bool) -> void:
	_billboard.flip_h = is_left


## Plays a gesture. Without a time it lasts as long as the clip. Walking away ends it.
func express(clip_id: StringName, seconds: float = 0.0) -> void:
	if _animation_player == null:
		return
	var animation_name: StringName = RigAnimations.resolve(_animation_player, clip_id)
	if animation_name.is_empty():
		return
	_gesture = clip_id
	_gesture_seconds = seconds if seconds > 0.0 else _animation_player.get_animation(animation_name).length
	_update_animation()


func stop_gesture() -> void:
	_gesture = &""
	_update_animation()


## Lets gestures and bubbles end, and starts a fidget now and then.
func advance_gestures(delta: float) -> void:
	if _bubble_seconds > 0.0:
		_bubble_seconds -= delta
		if _bubble_seconds <= 0.0:
			_bubble.hide()
	if not _gesture.is_empty():
		_gesture_seconds -= delta
		if _gesture_seconds <= 0.0 or not _move_direction.is_zero_approx():
			stop_gesture()
	elif not fidgets.is_empty() and _move_direction.is_zero_approx():
		_seconds_to_fidget -= delta
		if _seconds_to_fidget <= 0.0:
			_seconds_to_fidget = _pick_fidget_pause()
			express(fidgets[randi_range(0, fidgets.size() - 1)], 0.0)


## An icon over the head, for example a heart.
func show_bubble(icon_id: String, seconds: float) -> void:
	if _bubble == null:
		_bubble = Sprite3D.new()
		_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_bubble.position.y = body_height + BUBBLE_GAP
		_bubble.shaded = false
		_bubble.hide()
		add_child(_bubble)
	_bubble_seconds = seconds
	if _bubble.visible and _bubble_icon == icon_id:
		return
	_bubble_icon = icon_id
	_bubble.texture = GameArt.texture(GameArt.ICONS, icon_id)
	_bubble.pixel_size = BUBBLE_SIZE / maxf(_bubble.texture.get_width(), 1.0)
	_bubble.show()
	if is_inside_tree():
		_bubble.scale = Vector3.ONE * 0.2
		create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(
			_bubble, "scale", Vector3.ONE, BUBBLE_POP_SECONDS
		)


func is_bubble_visible() -> bool:
	return _bubble != null and _bubble.visible


## Nobody sees it, so its picture does not need to be drawn.
func set_asleep(is_asleep: bool) -> void:
	visible = not is_asleep
	_rig_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if is_asleep else SubViewport.UPDATE_ALWAYS
	if _animation_player != null:
		_animation_player.active = not is_asleep


## Turns to the side of the screen on which the given world position lies.
func face_towards(world_position: Vector3) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		set_facing_left(camera.global_basis.x.dot(world_position - global_position) < 0.0)


## A still-life copy that shows the same picture as this actor without a viewport of its own.
## Crowds use it, because every viewport costs a render pass. Lives only as long as this actor.
func create_double() -> Sprite3D:
	return _billboard.duplicate() as Sprite3D


## What the billboard shows. Lives only as long as this actor.
func get_picture() -> Texture2D:
	return _rig_viewport.get_texture()


func get_rig() -> Node2D:
	return _rig


func get_current_animation() -> StringName:
	return &"" if _animation_player == null else StringName(_animation_player.current_animation)


func _setup_rig() -> void:
	if rig_scene == null:
		push_error("BaseActor3D: rig_scene is not set on '%s'" % name)
		return
	_rig = rig_scene.instantiate() as Node2D
	_rig_viewport.size = RigContract.CANVAS_SIZE
	_rig_viewport.add_child(_rig)
	_rig.position = RigContract.FEET_ORIGIN
	_animation_player = _rig.find_child(RigContract.ANIMATION_PLAYER_NODE, true, false) as AnimationPlayer
	RigAnimations.attach(_rig, _animation_player)
	AppearanceApplier.apply(_rig, appearance)


func _setup_billboard() -> void:
	_billboard.texture = _rig_viewport.get_texture()
	_billboard.pixel_size = body_height / RigContract.STANDING_HEIGHT_PX
	# Lifts the centered quad so the feet origin of the canvas touches the actor origin.
	_billboard.offset = Vector2(0.0, RigContract.FEET_ORIGIN.y - RigContract.CANVAS_SIZE.y * 0.5)


## Rigs are authored facing right, so the billboard mirrors when moving left on screen.
func _update_facing() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var screen_speed: float = camera.global_basis.x.dot(velocity)
	if absf(screen_speed) > MIN_FACING_SPEED:
		_billboard.flip_h = screen_speed < 0.0


func _update_animation() -> void:
	if _animation_player == null:
		return
	var clip_id: StringName = _get_wanted_clip()
	var target: StringName = RigAnimations.resolve(_animation_player, clip_id)
	if target.is_empty():
		push_error("BaseActor3D: rig has no animation '%s'" % clip_id)
		return
	_animation_player.speed_scale = pace if target == walk_animation else 1.0
	if _animation_player.current_animation == target:
		return
	_animation_player.play(target)
	_update_prop()


func _get_wanted_clip() -> StringName:
	if _move_direction.is_zero_approx():
		return resting_animation if _gesture.is_empty() else _gesture
	var runs: bool = pace >= RUN_PACE and not RigAnimations.resolve(_animation_player, RUN_ANIMATION).is_empty()
	return RUN_ANIMATION if runs else walk_animation


## Some gestures need something in the hand.
func _update_prop() -> void:
	var prop_id: String = RigAnimations.get_prop(_get_wanted_clip())
	if prop_id != _shown_prop:
		_shown_prop = prop_id
		AppearanceApplier.set_prop(_rig, appearance, prop_id)


func _pick_fidget_pause() -> float:
	var span: Array = DataLoader.get_catalog(RigAnimations.CATALOG)["fidget_seconds"]
	return randf_range(float(span[0]), float(span[1]))
