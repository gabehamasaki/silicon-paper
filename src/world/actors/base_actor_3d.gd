class_name BaseActor3D
extends CharacterBody3D
## A character in the 2.5D world. Its 2D rig renders into a transparent SubViewport, and the
## resulting texture is shown on a lit, shadow-casting billboard.

const MIN_FACING_SPEED: float = 0.05

## Point this at character_rig_2d.tscn once the final rig exists.
@export var rig_scene: PackedScene
## Appearance slot overrides, see data/character_parts.json.
@export var appearance: Dictionary = {}
## Played whenever the actor stands still.
@export var resting_animation: StringName = &"idle"
@export var walk_animation: StringName = &"walk"
@export_range(0.1, 10.0, 0.1, "suffix:m/s") var move_speed: float = 2.6
@export_range(0.5, 3.0, 0.01, "suffix:m") var body_height: float = 1.75

## Share of the normal walking speed. Runners also move their legs faster.
var pace: float = 1.0

var _rig: Node2D
var _animation_player: AnimationPlayer
var _move_direction: Vector3 = Vector3.ZERO

@onready var _rig_viewport: SubViewport = $RigViewport
@onready var _billboard: Sprite3D = $Billboard


func _ready() -> void:
	_setup_rig()
	_setup_billboard()
	_update_animation()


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


func set_resting_animation(animation_name: StringName) -> void:
	resting_animation = animation_name
	_update_animation()


func set_facing_left(is_left: bool) -> void:
	_billboard.flip_h = is_left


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
	var target: StringName = resting_animation if _move_direction.is_zero_approx() else walk_animation
	_animation_player.speed_scale = pace if target == walk_animation else 1.0
	if _animation_player.current_animation == target:
		return
	if not _animation_player.has_animation(target):
		push_error("BaseActor3D: rig has no animation '%s'" % target)
		return
	_animation_player.play(target)
