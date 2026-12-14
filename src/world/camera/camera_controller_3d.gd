class_name CameraController3D
extends Node3D
## Isometric camera rig. This node is the focus point; its Camera3D child looks at it from a distance.

## Read directly, because the input map belongs to the locked project file.
const TURN_LEFT_KEY: Key = KEY_Q
const TURN_RIGHT_KEY: Key = KEY_R
## How far behind the focus point things are still drawn.
const DEPTH_BEHIND_FOCUS: float = 130.0

enum CameraMode { FOLLOW_PLAYER, BUILD_OVERVIEW, DIALOGUE_FOCUS }

@export var follow_target: Node3D
## Center of the floor shown in BUILD_OVERVIEW.
@export var overview_center: Vector3 = Vector3.ZERO
## Height above the actor origin that FOLLOW_PLAYER and DIALOGUE_FOCUS look at.
@export_range(0.0, 3.0, 0.05, "suffix:m") var look_height: float = 0.9
@export_range(0.0, 20.0, 0.1) var smoothing: float = 6.0
@export_range(1.0, 200.0, 0.5, "suffix:m") var camera_distance: float = 30.0

@export_group("Angles", "angle_")
@export_range(-180.0, 180.0, 1.0, "suffix:deg") var angle_yaw: float = 45.0
@export_range(-89.0, 0.0, 1.0, "suffix:deg") var angle_pitch: float = -32.0
@export_range(-89.0, 0.0, 1.0, "suffix:deg") var angle_overview_pitch: float = -55.0

@export_group("Orthographic Size", "size_")
@export_range(1.0, 60.0, 0.1, "suffix:m") var size_follow: float = 7.5
@export_range(1.0, 60.0, 0.1, "suffix:m") var size_overview: float = 13.0
@export_range(1.0, 60.0, 0.1, "suffix:m") var size_dialogue: float = 5.0

## Share of the screen by which a conversation moves up, because the dialogue covers the lower half.
@export_range(0.0, 0.5, 0.01) var dialogue_lift: float = 0.21

## While following, the focus is pulled from the target towards this point by follow_anchor_weight.
var follow_anchor: Vector3 = Vector3.ZERO
var follow_anchor_weight: float = 0.0

var mode: CameraMode = CameraMode.FOLLOW_PLAYER
## Turning and zooming. Only listens while the founder may walk.
var is_input_enabled: bool = false

## Rules of a place with a free view, see the camera section of data/city_map.json. Empty indoors.
var _free_view: Dictionary = {}
var _fixed_yaw: float = 0.0
var _fixed_distance: float = 0.0
## What the player chose last time, kept for the next walk through the city.
var _chosen_turn: float = 0.0
var _chosen_size: float = 0.0

var _dialogue_partner: Node3D

@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_fixed_yaw = angle_yaw
	_fixed_distance = camera_distance
	_camera.position = Vector3(0.0, 0.0, camera_distance)
	EventBus.build_mode_toggled.connect(_on_build_mode_toggled)
	EventBus.dialogue_ended.connect(_on_dialogue_ended)
	snap_to_target()


func _process(delta: float) -> void:
	_blend_to_target(1.0 - exp(-smoothing * delta))


func _unhandled_input(event: InputEvent) -> void:
	if not is_input_enabled or _free_view.is_empty() or mode != CameraMode.FOLLOW_PLAYER:
		return
	var key: InputEventKey = event as InputEventKey
	var click: InputEventMouseButton = event as InputEventMouseButton
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == TURN_LEFT_KEY:
			turn(-1)
		elif key.physical_keycode == TURN_RIGHT_KEY:
			turn(1)
	elif click != null and click.pressed:
		if click.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(-1)
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1)


## Lets the player turn and zoom. An empty dictionary brings back the fixed view of the rooms.
func set_free_view(rules: Dictionary) -> void:
	_free_view = rules
	var is_free: bool = not rules.is_empty()
	angle_yaw = _fixed_yaw + (_chosen_turn if is_free else 0.0)
	rotation.y = deg_to_rad(angle_yaw)
	camera_distance = float(rules["distance"]) if is_free else _fixed_distance
	_camera.position.z = camera_distance
	_camera.far = camera_distance + DEPTH_BEHIND_FOCUS
	if is_free and _chosen_size > 0.0:
		size_follow = _chosen_size


## Turns around the founder in steps: -1 to the left, 1 to the right.
func turn(steps: int) -> void:
	_chosen_turn = wrapf(_chosen_turn + steps * float(_free_view["turn_degrees"]), 0.0, 360.0)
	angle_yaw = _fixed_yaw + _chosen_turn


func zoom(steps: int) -> void:
	_chosen_size = clampf(
		size_follow + steps * float(_free_view["zoom_step"]), float(_free_view["smallest_size"]), float(_free_view["largest_size"])
	)
	size_follow = _chosen_size


func follow(target: Node3D) -> void:
	follow_target = target
	mode = CameraMode.FOLLOW_PLAYER


func show_build_overview(center: Vector3) -> void:
	overview_center = center
	mode = CameraMode.BUILD_OVERVIEW


## Frames the follow target together with the given partner.
func focus_dialogue(partner: Node3D) -> void:
	_dialogue_partner = partner
	mode = CameraMode.DIALOGUE_FOCUS


## Jumps to the current target without smoothing, e.g. after a scene or floor transition.
func snap_to_target() -> void:
	_blend_to_target(1.0)


func get_camera() -> Camera3D:
	return _camera


func get_target_focus() -> Vector3:
	var look_offset: Vector3 = Vector3.UP * look_height
	if mode == CameraMode.BUILD_OVERVIEW:
		return overview_center
	if not is_instance_valid(follow_target):
		return global_position
	if mode == CameraMode.DIALOGUE_FOCUS and is_instance_valid(_dialogue_partner):
		var screen_up: Vector3 = Basis.from_euler(Vector3(deg_to_rad(angle_pitch), deg_to_rad(angle_yaw), 0.0)).y
		var middle: Vector3 = follow_target.global_position.lerp(_dialogue_partner.global_position, 0.5)
		return middle + look_offset - screen_up * size_dialogue * dialogue_lift
	return follow_target.global_position.lerp(follow_anchor, follow_anchor_weight) + look_offset


func get_target_size() -> float:
	match mode:
		CameraMode.BUILD_OVERVIEW:
			return size_overview
		CameraMode.DIALOGUE_FOCUS:
			return size_dialogue
		_:
			return size_follow


## Converts WASD input (x = right, y = back) into a world direction relative to the screen.
func to_world_direction(input_vector: Vector2) -> Vector3:
	return Vector3(input_vector.x, 0.0, input_vector.y).rotated(Vector3.UP, deg_to_rad(angle_yaw))


func _blend_to_target(weight: float) -> void:
	var target_pitch: float = angle_overview_pitch if mode == CameraMode.BUILD_OVERVIEW else angle_pitch
	global_position = global_position.lerp(get_target_focus(), weight)
	rotation.x = lerp_angle(rotation.x, deg_to_rad(target_pitch), weight)
	rotation.y = lerp_angle(rotation.y, deg_to_rad(angle_yaw), weight)
	_camera.size = lerpf(_camera.size, get_target_size(), weight)


func _on_build_mode_toggled(is_active: bool) -> void:
	mode = CameraMode.BUILD_OVERVIEW if is_active else CameraMode.FOLLOW_PLAYER


func _on_dialogue_ended(_dialogue_id: String) -> void:
	_dialogue_partner = null
	mode = CameraMode.FOLLOW_PLAYER
