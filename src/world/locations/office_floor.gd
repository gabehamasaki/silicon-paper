class_name OfficeFloor
extends WorldLocation
## One office floor of any building. The room is sized by the building, the furniture comes from
## the saved layout, and everybody with a desk sits at it during office hours.

const WORKSPACE_ID: String = "office_desk"
const SEAT_OFFSET: Vector3 = Vector3(-0.5, 0.0, 0.0)
const SEAT_RADIUS: float = 1.1
const WALL_HEIGHT: float = 2.8
const WALL_THICKNESS: float = 0.2
const PLANK_WIDTH: float = 1.0
const WINDOW_SPACING: float = 2.6
const ELEVATOR_WIDTH: float = 1.5
const BODY_HEIGHT: float = 3.0
const FLOOR_COLOR: Color = Color("#8796AB")
const SEAM_COLOR: Color = Color("#76859A")
const BACK_WALL_COLOR: Color = Color("#DBE4EE")
const SIDE_WALL_COLOR: Color = Color("#B9C6D6")
const TRIM_COLOR: Color = Color("#334155")
const GLASS_COLOR: Color = Color("#A5D8F5")
const METAL_COLOR: Color = Color("#94A3B8")
const NIGHT_GLASS_COLOR: Color = Color("#16213D")
const GLASS_GLOW: float = 0.45
## Share of the sunlight that stays at night, standing in for the ceiling lights.
const NIGHT_SUN_SHARE: float = 0.35
const LAMP_COLOR: Color = Color("#38BDF8")
## Up to this width the whole room stays in view, larger rooms scroll with the founder.
const SMALL_ROOM_SIZE: int = 12
const OVERVIEW_MARGIN: float = 1.55
## Share of the room size the overview looks past the center, which leaves space for the build palette.
const OVERVIEW_SHIFT: float = 0.13
const SIGN_COLOR: Color = Color("#334155")
const SIGN_PIXEL_SIZE: float = 0.006
## Distance between the elevator and the wall terminal next to it.
const TERMINAL_OFFSET: float = 2.2
const TERMINAL_RADIUS: float = 1.3

var building_id: String = ""
var floor_index: int = 0
var build_grid: BuildGrid3D

var _grid_size: Vector2i = Vector2i(10, 10)
var _staff_root: Node3D = Node3D.new()
var _crew: OfficeCrew = OfficeCrew.new()
var _area_view: AreaView3D = AreaView3D.new()
var _was_open: bool = false
var _tenant_sign: Label3D = Label3D.new()
## Describes who sits where, so actors are only rebuilt when something changed.
var _seating_key: String = ""
## People on this floor drawn as doubles of others. See BaseActor3D.create_double.
var _crowd_count: int = 0
## Shared by every window of this floor, so they all follow the time of day.
var _glass: StandardMaterial3D = StandardMaterial3D.new()
var _sun_energy: float = 0.0
var _terminal: InteractableComponent = InteractableComponent.new()

@onready var _sun: DirectionalLight3D = $Sun
@onready var _elevator: InteractableComponent = $Interactables/Elevator
@onready var _elevator_spawn: Marker3D = $SpawnPoints/from_elevator


## Call before adding the scene to the tree.
func assign_floor(new_building_id: String, new_floor_index: int) -> void:
	building_id = new_building_id
	floor_index = new_floor_index
	_grid_size = GameState.real_estate.get_building(building_id).grid_size_per_floor
	var is_small: bool = maxi(_grid_size.x, _grid_size.y) <= SMALL_ROOM_SIZE
	camera_follow_size = 9.4 if is_small else 10.0
	camera_anchor_weight = 0.7 if is_small else 0.15


func _ready() -> void:
	super()
	_sun_energy = _sun.light_energy
	_glass.emission_enabled = true
	_glass.roughness = 0.2
	_apply_daylight(GameState.world_clock.hour)
	_build_room()
	var elevator_x: float = _grid_size.x * 0.5 - ELEVATOR_WIDTH
	_elevator.position = Vector3(elevator_x, 0.0, -_grid_size.y * 0.5 + 0.5)
	_elevator_spawn.position = Vector3(elevator_x, 0.0, -_grid_size.y * 0.5 + 1.5)
	if building_id.is_empty():
		return
	build_grid = BuildGrid3D.new()
	build_grid.name = "BuildGrid3D"
	add_child(build_grid)
	build_grid.setup(building_id, floor_index)
	build_grid.layout_changed.connect(_on_layout_changed)
	build_grid.active_changed.connect(_area_view.set_building)
	_area_view.name = "Areas"
	add_child(_area_view)
	_staff_root.name = "Staff"
	add_child(_staff_root)
	_crew.name = "Crew"
	add_child(_crew)
	_crew.setup(building_id, floor_index, build_grid.get_walls())
	_was_open = GameSession.current.operations.is_office_hour(GameState.world_clock.hour)
	GameSession.current.operations.offices.routine_stepped.connect(_area_view.refresh_status)
	EventBus.project_started.connect(_on_project_started)
	EventBus.real_estate_changed.connect(_on_real_estate_changed)
	_on_layout_changed()
	_build_tenant_sign()
	_build_terminal()


func get_crew() -> OfficeCrew:
	return _crew


func get_overview_size() -> float:
	return maxi(_grid_size.x, _grid_size.y) * OVERVIEW_MARGIN


func get_overview_center() -> Vector3:
	return global_position + Vector3(1.0, 0.0, 1.0) * maxi(_grid_size.x, _grid_size.y) * OVERVIEW_SHIFT


## Seats the staff and turns every free workstation into a desk the founder can use.
func refresh_staff() -> void:
	var operations: CompanyOperations = GameSession.current.operations
	var is_open: bool = operations.is_office_hour(GameState.world_clock.hour)
	var seating: Array[Dictionary] = operations.get_seating(building_id, floor_index)
	var tenant: CompanyData = GameState.holding.get_company(operations.get_floor_tenant(building_id, floor_index))
	var is_busy: bool = tenant != null and operations.get_active_project(tenant) != null
	var key: String = _describe_seating(seating, is_open, is_busy)
	if key == _seating_key:
		return
	_seating_key = key
	# People only walk in and out when somebody watches them do it.
	var is_arriving: bool = is_open and not _was_open
	if _was_open and not is_open:
		_crew.send_home()
	_was_open = is_open
	_crew.clear()
	_crowd_count = 0
	for child: Node in _staff_root.get_children():
		_staff_root.remove_child(child)
		child.queue_free()
	var faces: Array[BaseActor3D] = []
	var face_limit: int = _get_face_limit(seating)
	for seat: Dictionary in seating:
		var desk: Transform3D = build_grid.get_item_transform(seat["item"])
		var position_seated: Vector3 = desk * SEAT_OFFSET
		# Screen right is +X and -Z for the fixed camera yaw of 45 degrees.
		var is_facing_left: bool = (desk.basis * Vector3.RIGHT).dot(Vector3(1.0, 0.0, -1.0)) < 0.0
		if seat["employee"] == null:
			_add_free_desk(position_seated, is_facing_left)
		elif is_open and faces.size() < face_limit:
			var actor: BaseActor3D = _add_employee(seat["employee"], position_seated, is_facing_left, is_busy)
			faces.append(actor)
			_crew.add_person(actor, seat["post"], position_seated, is_facing_left, is_arriving)
		elif is_open:
			_crowd_count += 1
			var double: Sprite3D = _add_double(faces[_crowd_count % faces.size()], position_seated, is_facing_left)
			_crew.add_person(double, seat["post"], position_seated, is_facing_left, is_arriving)


## Everybody has a face of their own until the floor is run by departments.
func _get_face_limit(seating: Array[Dictionary]) -> int:
	var rules: Dictionary = DataLoader.get_catalog("department_rules")
	var people: int = 0
	for seat: Dictionary in seating:
		people += 1 if seat["employee"] != null else 0
	return people if people <= int(rules["people_per_floor_limit"]) else int(rules["unique_actors_per_floor"])


func _describe_seating(seating: Array[Dictionary], is_open: bool, is_busy: bool) -> String:
	var revision: int = GameState.real_estate.get_floor(building_id, floor_index).get_revision()
	var parts: PackedStringArray = [str(is_open), str(is_busy), str(revision)]
	for seat: Dictionary in seating:
		var employee: EmployeeData = seat["employee"]
		parts.append("%s %s" % [seat["item"], employee.employee_id if employee != null else ""])
	return "|".join(parts)


func _add_free_desk(seat_position: Vector3, is_facing_left: bool) -> void:
	var interactable: InteractableComponent = InteractableComponent.new()
	interactable.interaction_type = InteractableComponent.TYPE_WORKSPACE
	interactable.payload_id = WORKSPACE_ID
	interactable.prompt = "Work at this desk"
	interactable.radius = SEAT_RADIUS
	interactable.use_facing_left = is_facing_left
	interactable.position = seat_position
	var use_point: Marker3D = Marker3D.new()
	use_point.name = InteractableComponent.USE_POINT_NODE
	interactable.add_child(use_point)
	_staff_root.add_child(interactable)


func _add_employee(employee: EmployeeData, seat_position: Vector3, is_facing_left: bool, is_busy: bool) -> BaseActor3D:
	var actor: BaseActor3D = ACTOR_SCENE.instantiate() as BaseActor3D
	actor.name = employee.employee_id
	actor.appearance = employee.appearance
	actor.resting_animation = &"typing" if is_busy else &"idle"
	actor.position = seat_position
	actor.collision_layer = 0
	_staff_root.add_child(actor)
	# They follow the paths of the floor plan, see OfficeCrew.
	actor.set_physics_process(false)
	actor.set_facing_left(is_facing_left)
	return actor


func _add_double(original: BaseActor3D, seat_position: Vector3, is_facing_left: bool) -> Sprite3D:
	var double: Sprite3D = original.create_double()
	double.flip_h = is_facing_left
	double.position = seat_position
	_staff_root.add_child(double)
	return double


func _build_room() -> void:
	var room: Node3D = Node3D.new()
	room.name = "Room"
	add_child(room)
	var width: float = _grid_size.x
	var depth: float = _grid_size.y
	var half: Vector2 = Vector2(width, depth) * 0.5
	FurnitureBuilder.add_box(room, Vector3(width, 0.2, depth), Vector3(0.0, -0.1, 0.0), FLOOR_COLOR).name = "Floor"
	for index: int in range(1, int(depth / PLANK_WIDTH)):
		FurnitureBuilder.add_box(
			room, Vector3(width, 0.004, 0.015), Vector3(0.0, 0.002, index * PLANK_WIDTH - half.y), SEAM_COLOR
		).name = "Seam%d" % index
	var wall_y: float = WALL_HEIGHT * 0.5
	FurnitureBuilder.add_box(
		room, Vector3(width + WALL_THICKNESS, WALL_HEIGHT, WALL_THICKNESS),
		Vector3(-WALL_THICKNESS * 0.5, wall_y, -half.y - WALL_THICKNESS * 0.5), BACK_WALL_COLOR
	).name = "WallBack"
	FurnitureBuilder.add_box(
		room, Vector3(WALL_THICKNESS, WALL_HEIGHT, depth),
		Vector3(-half.x - WALL_THICKNESS * 0.5, wall_y, 0.0), SIDE_WALL_COLOR
	).name = "WallLeft"
	_build_glazing(room, half)
	_build_elevator(room, Vector3(half.x - ELEVATOR_WIDTH, 0.0, -half.y))
	FurnitureBuilder.add_collider(room, Vector3(width + 4.0, 0.2, depth + 4.0), Vector3(0.0, -0.1, 0.0))
	for side: float in [-1.0, 1.0]:
		FurnitureBuilder.add_collider(
			room, Vector3(0.4, BODY_HEIGHT, depth + 1.0), Vector3(side * (half.x + 0.2), BODY_HEIGHT * 0.5, 0.0)
		)
		FurnitureBuilder.add_collider(
			room, Vector3(width + 1.0, BODY_HEIGHT, 0.4), Vector3(0.0, BODY_HEIGHT * 0.5, side * (half.y + 0.2))
		)


## The name of the company, or of the group at its headquarters, high on the back wall.
func _build_tenant_sign() -> void:
	_tenant_sign.name = "TenantSign"
	_tenant_sign.modulate = SIGN_COLOR
	_tenant_sign.outline_size = 0
	_tenant_sign.pixel_size = SIGN_PIXEL_SIZE
	_tenant_sign.position = Vector3(0.0, WALL_HEIGHT - 0.22, -_grid_size.y * 0.5 + 0.06)
	add_child(_tenant_sign)
	_update_tenant_sign()


## The screen on the back wall where the tenant is managed: a company, or the group at headquarters.
func _build_terminal() -> void:
	var base: Vector3 = Vector3(_grid_size.x * 0.5 - ELEVATOR_WIDTH - TERMINAL_OFFSET, 0.0, -_grid_size.y * 0.5)
	var model: Node3D = Node3D.new()
	model.name = "TerminalModel"
	add_child(model)
	FurnitureBuilder.add_box(model, Vector3(0.9, 0.6, 0.06), base + Vector3(0.0, 1.45, 0.05), TRIM_COLOR)
	FurnitureBuilder.add_box(model, Vector3(0.8, 0.5, 0.02), base + Vector3(0.0, 1.45, 0.09), LAMP_COLOR, 1.2).name = "Screen"
	FurnitureBuilder.add_box(model, Vector3(0.7, 0.05, 0.3), base + Vector3(0.0, 1.0, 0.17), METAL_COLOR)
	_terminal.name = "Terminal"
	_terminal.interaction_type = InteractableComponent.TYPE_STATION
	_terminal.radius = TERMINAL_RADIUS
	_terminal.position = base + Vector3(0.0, 0.0, 0.6)
	_elevator.get_parent().add_child(_terminal)
	_update_terminal()


## A floor without a tenant has nothing to manage, so its terminal cannot be used.
func _update_terminal() -> void:
	var tenant_id: String = GameSession.current.operations.get_floor_tenant(building_id, floor_index)
	_terminal.payload_id = AccessRules.get_floor_station_id(tenant_id)
	var is_headquarters: bool = _terminal.payload_id == AccessRules.STATION_HEADQUARTERS
	_terminal.prompt = "Use the boardroom terminal" if is_headquarters else "Use the office terminal"
	if _terminal.payload_id.is_empty():
		_terminal.remove_from_group(InteractableComponent.GROUP)
	else:
		_terminal.add_to_group(InteractableComponent.GROUP)


func _update_tenant_sign() -> void:
	var operations: CompanyOperations = GameSession.current.operations
	var tenant_id: String = operations.get_floor_tenant(building_id, floor_index)
	_tenant_sign.text = operations.get_entity_name(tenant_id)
	if tenant_id == GameState.HOLDING_ENTITY_ID:
		_tenant_sign.text += "  |  Headquarters"


func _build_glazing(room: Node3D, half: Vector2) -> void:
	var x: float = -half.x + WINDOW_SPACING * 0.6
	while x < half.x - ELEVATOR_WIDTH * 2.5:
		FurnitureBuilder.add_box(room, Vector3(1.9, 1.5, 0.05), Vector3(x, 1.6, -half.y + 0.02), Color.WHITE)
		var pane: MeshInstance3D = FurnitureBuilder.add_box(room, Vector3(1.76, 1.36, 0.05), Vector3(x, 1.6, -half.y + 0.035), GLASS_COLOR)
		pane.name = "PaneBack%d" % room.get_child_count()
		pane.material_override = _glass
		x += WINDOW_SPACING
	var z: float = -half.y + WINDOW_SPACING * 0.6
	while z < half.y - 0.8:
		FurnitureBuilder.add_box(room, Vector3(0.05, 1.5, 1.9), Vector3(-half.x + 0.02, 1.6, z), Color.WHITE)
		var pane: MeshInstance3D = FurnitureBuilder.add_box(room, Vector3(0.05, 1.36, 1.76), Vector3(-half.x + 0.035, 1.6, z), GLASS_COLOR)
		pane.name = "PaneLeft%d" % room.get_child_count()
		pane.material_override = _glass
		z += WINDOW_SPACING


func _apply_daylight(hour: int) -> void:
	var daylight: float = DayNightCycle.get_daylight(hour)
	var color: Color = NIGHT_GLASS_COLOR.lerp(GLASS_COLOR, daylight)
	_glass.albedo_color = color
	_glass.emission = color
	_glass.emission_energy_multiplier = GLASS_GLOW * daylight
	_sun.light_energy = _sun_energy * lerpf(NIGHT_SUN_SHARE, 1.0, daylight)


func _build_elevator(room: Node3D, base: Vector3) -> void:
	FurnitureBuilder.add_box(room, Vector3(1.9, 2.4, 0.08), base + Vector3(0.0, 1.2, 0.02), TRIM_COLOR)
	for side: float in [-1.0, 1.0]:
		FurnitureBuilder.add_box(room, Vector3(0.74, 2.15, 0.06), base + Vector3(side * 0.39, 1.08, 0.06), METAL_COLOR)
	FurnitureBuilder.add_box(room, Vector3(0.5, 0.12, 0.04), base + Vector3(0.0, 2.28, 0.07), LAMP_COLOR, 1.6)


func _on_hour_passed(hour: int, day: int) -> void:
	super(hour, day)
	_apply_daylight(hour)
	if not building_id.is_empty() and GameSession.current != null:
		refresh_staff()


## Walls, areas or furniture are different now.
func _on_layout_changed() -> void:
	refresh_staff()
	_area_view.rebuild(GameSession.current.operations.offices.get_office(building_id, floor_index))
	_crew.rebuild_rest_spots()


## The founder, who gets to read what the person next to them is doing.
func set_visitor(visitor: Node3D) -> void:
	_crew.visitor = visitor


## True when furniture or walls leave no way from the position to the elevator.
func is_stuck_at(world_position: Vector3) -> bool:
	var local: Vector3 = to_local(world_position) + Vector3(_grid_size.x, 0.0, _grid_size.y) * 0.5
	var plan: FloorPlan = GameSession.current.operations.offices.get_office(building_id, floor_index).plan
	return not plan.is_clear(Vector2i(floori(local.x), floori(local.z)))


func _on_project_started(_company_id: String, _project_id: String) -> void:
	refresh_staff()


## Executives can change the furniture while the founder is standing here.
func _on_real_estate_changed(changed_building_id: String, changed_floor_index: int, _ownership_mode: String) -> void:
	if changed_building_id == building_id and changed_floor_index == floor_index:
		_update_tenant_sign()
		_update_terminal()
		build_grid.refresh()
		_on_layout_changed()

