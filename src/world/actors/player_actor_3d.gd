class_name PlayerActor3D
extends BaseActor3D
## The founder in the world. Walks with WASD or by clicking the ground and finds things to use.

signal nearest_interactable_changed(interactable: InteractableComponent)

const ARRIVAL_DISTANCE: float = 0.15
## Click-to-walk gives up when the actor covers less than this share of the expected distance.
const STUCK_SPEED_RATIO: float = 0.15
const STUCK_SECONDS: float = 0.35
## Read directly, because the input map belongs to the locked project file.
const RUN_KEY: Key = KEY_SHIFT

var is_input_enabled: bool = false:
	set = set_input_enabled

## Pace while the run key is held. 1.0 where there is no room to run.
var run_multiplier: float = 1.0

var _camera_controller: CameraController3D
var _nearest_interactable: InteractableComponent
var _walk_target: Vector3 = Vector3.INF
var _stuck_time: float = 0.0


func _physics_process(delta: float) -> void:
	pace = run_multiplier if is_input_enabled and Input.is_physical_key_pressed(RUN_KEY) else 1.0
	set_move_direction(_get_wanted_direction(delta) if is_input_enabled else Vector3.ZERO)
	super(delta)
	_update_nearest_interactable()


func _unhandled_input(event: InputEvent) -> void:
	if not is_input_enabled:
		return
	if event.is_action_pressed("interact") and _nearest_interactable != null:
		get_viewport().set_input_as_handled()
		_nearest_interactable.interact()
	elif event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		if click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			_walk_to_screen_point(click.position)


func set_camera_controller(camera_controller: CameraController3D) -> void:
	_camera_controller = camera_controller


func set_input_enabled(enabled: bool) -> void:
	is_input_enabled = enabled
	if not enabled:
		_walk_target = Vector3.INF


func teleport(world_position: Vector3) -> void:
	global_position = world_position
	velocity = Vector3.ZERO
	_walk_target = Vector3.INF
	# The place it belonged to may be gone. The next physics frame finds the new one.
	_nearest_interactable = null


func get_nearest_interactable() -> InteractableComponent:
	return _nearest_interactable


func _get_wanted_direction(delta: float) -> Vector3:
	var input_vector: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if not input_vector.is_zero_approx():
		_walk_target = Vector3.INF
		return _camera_controller.to_world_direction(input_vector)
	if not _walk_target.is_finite():
		return Vector3.ZERO
	var offset: Vector3 = _walk_target - global_position
	offset.y = 0.0
	var is_stuck: bool = Vector2(velocity.x, velocity.z).length() < move_speed * STUCK_SPEED_RATIO
	_stuck_time = _stuck_time + delta if is_stuck else 0.0
	if offset.length() <= ARRIVAL_DISTANCE or _stuck_time > STUCK_SECONDS:
		_walk_target = Vector3.INF
		return Vector3.ZERO
	return offset.normalized()


func _walk_to_screen_point(screen_point: Vector2) -> void:
	var camera: Camera3D = _camera_controller.get_camera()
	var ground: Plane = Plane(Vector3.UP, global_position.y)
	var hit: Variant = ground.intersects_ray(
		camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point)
	)
	if hit is Vector3:
		_walk_target = hit
		_stuck_time = 0.0


func _update_nearest_interactable() -> void:
	var nearest: InteractableComponent = null
	for candidate: Node in get_tree().get_nodes_in_group(InteractableComponent.GROUP):
		var interactable: InteractableComponent = candidate as InteractableComponent
		if not interactable.is_in_reach(global_position):
			continue
		if (
			nearest == null
			or interactable.get_ground_distance(global_position) < nearest.get_ground_distance(global_position)
		):
			nearest = interactable
	if nearest != _nearest_interactable:
		_nearest_interactable = nearest
		nearest_interactable_changed.emit(nearest)
