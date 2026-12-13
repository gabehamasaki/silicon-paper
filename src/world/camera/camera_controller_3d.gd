class_name CameraController3D
extends Node3D
## Isometric camera rig. This node is the focus point; its Camera3D child looks at it from a distance.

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
@export_range(1.0, 60.0, 0.1, "suffix:m") var size_dialogue: float = 3.6

## While following, the focus is pulled from the target towards this point by follow_anchor_weight.
var follow_anchor: Vector3 = Vector3.ZERO
var follow_anchor_weight: float = 0.0

var mode: CameraMode = CameraMode.FOLLOW_PLAYER

var _dialogue_partner: Node3D

@onready var _camera: Camera3D = $Camera3D


func _ready() -> void:
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position = Vector3(0.0, 0.0, camera_distance)
	EventBus.build_mode_toggled.connect(_on_build_mode_toggled)
	EventBus.dialogue_ended.connect(_on_dialogue_ended)
	snap_to_target()


func _process(delta: float) -> void:
	_blend_to_target(1.0 - exp(-smoothing * delta))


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
		return follow_target.global_position.lerp(_dialogue_partner.global_position, 0.5) + look_offset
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
	rotation.y = deg_to_rad(angle_yaw)
	_camera.size = lerpf(_camera.size, get_target_size(), weight)


func _on_build_mode_toggled(is_active: bool) -> void:
	mode = CameraMode.BUILD_OVERVIEW if is_active else CameraMode.FOLLOW_PLAYER


func _on_dialogue_ended(_dialogue_id: String) -> void:
	_dialogue_partner = null
	mode = CameraMode.FOLLOW_PLAYER
