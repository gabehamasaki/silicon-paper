extends Node3D
## Phase 0 sandbox proving the Skeleton2D -> SubViewport -> Sprite3D pipeline in a lit 3D room.
## WASD walks, B toggles the build overview, E toggles the dialogue framing.

const PROOF_DIALOGUE_ID: String = "visual_proof"

@onready var _player: BaseActor3D = $Actors/Player
@onready var _dialogue_partner: BaseActor3D = $Actors/Talker
@onready var _camera_controller: CameraController3D = $CameraController3D


func _physics_process(_delta: float) -> void:
	var input_vector: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_player.set_move_direction(_camera_controller.to_world_direction(input_vector))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_build_mode"):
		var is_overview: bool = _camera_controller.mode == CameraController3D.CameraMode.BUILD_OVERVIEW
		EventBus.build_mode_toggled.emit(not is_overview)
	elif event.is_action_pressed("interact"):
		if _camera_controller.mode == CameraController3D.CameraMode.DIALOGUE_FOCUS:
			EventBus.dialogue_ended.emit(PROOF_DIALOGUE_ID)
		else:
			_camera_controller.focus_dialogue(_dialogue_partner)
