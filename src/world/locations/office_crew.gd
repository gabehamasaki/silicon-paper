class_name OfficeCrew
extends Node3D
## Brings the people of an office to life: they arrive by elevator, walk to their break and back, show
## what they need and go home. It only shows what the simulation decided, see RoutineEngine.

const MINIMUM_PACE: float = 1.0
## Faster clocks make people hurry, but not more than this.
const MAXIMUM_PACE: float = 3.0
const WALK_SPEED: float = 2.4
const START_DELAY: float = 0.3
const DELAY_STEPS: int = 12
const REST_SCATTER: float = 0.24
const REST_PROMPT: String = "Take a break"
const REST_RADIUS: float = 1.2
const TALK_DISTANCE: float = 1.8
const TAG_HEIGHT: float = 2.45
const BUBBLE_HEIGHT: float = 2.0
const BUBBLE_SIZE: float = 0.3
const TAG_PIXEL_SIZE: float = 0.005
const WARNING_COLOR: Color = Color("#FB7185")
## How long the same members of a department stay away before others take their turn.
const CROWD_TURN_MINUTES: int = 30
const CROWD_REST_ANIMATION: StringName = &"coffee"

## Whoever reads the name tags, usually the founder.
var visitor: Node3D

var _building_id: String = ""
var _floor_index: int = 0
var _walls: WallView3D
var _walkers: Array[StaffWalker] = []
var _leaving: Array[StaffWalker] = []
var _leaving_root: Node3D = Node3D.new()
var _rest_root: Node3D = Node3D.new()
var _tag: Label3D = Label3D.new()
## Rigs whose pictures the doubles of a crowd borrow while they are not at their desk.
var _walking_look: BaseActor3D
var _resting_look: BaseActor3D
## The simulation moved on, so people may want to be somewhere else.
var _is_stale: bool = true


func _init() -> void:
	_leaving_root.name = "Leaving"
	add_child(_leaving_root)
	_rest_root.name = "RestSpots"
	add_child(_rest_root)
	_tag.name = "NameTag"
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.pixel_size = TAG_PIXEL_SIZE
	_tag.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_tag.hide()
	add_child(_tag)


func setup(building_id: String, floor_index: int, walls: WallView3D) -> void:
	_building_id = building_id
	_floor_index = floor_index
	_walls = walls
	GameSession.current.operations.offices.routine_stepped.connect(_on_routine_stepped)


## Forgets everybody. Their bodies belong to the office.
func clear() -> void:
	_walkers.clear()
	_tag.hide()


## Call for everybody whose body was just put on their seat.
func add_person(body: Node3D, post: StaffPost, seat: Vector3, sits_facing_left: bool, is_arriving: bool) -> void:
	var walker: StaffWalker = StaffWalker.new()
	walker.body = body
	walker.post = post
	walker.seat = seat
	walker.sits_facing_left = sits_facing_left
	if body is Sprite3D:
		walker.seated_texture = (body as Sprite3D).texture
	_walkers.append(walker)
	if is_arriving:
		body.position = _to_position(_get_plan().get_start_cell())
		walker.delay = START_DELAY * (_walkers.size() % DELAY_STEPS)
		walker.follow(_find_path(_get_plan().get_start_cell(), post.cell, seat))
		_show_walk(walker)
	else:
		_update_goal(walker, _walkers.size() - 1)
		walker.finish()
		_show_arrival(walker)
	_update_bubble(walker)


## The bodies walk to the elevator and disappear there. The office gets new ones in the morning.
func send_home() -> void:
	for walker: StaffWalker in _walkers:
		walker.body.reparent(_leaving_root)
		var from: Vector2i = _to_cell(walker.body.position)
		var exit: Vector2i = _get_plan().get_start_cell()
		walker.follow(_find_path(from, exit, _to_position(exit)))
		walker.delay = START_DELAY * (_leaving.size() % DELAY_STEPS)
		_show_walk(walker)
		if walker.bubble != null:
			walker.bubble.hide()
		_leaving.append(walker)
	_walkers.clear()


## The founder may use the break area as well.
func rebuild_rest_spots() -> void:
	for child: Node in _rest_root.get_children():
		_rest_root.remove_child(child)
		child.queue_free()
	for spot: RestSpot in _get_office().rest_spots:
		var interactable: InteractableComponent = InteractableComponent.new()
		interactable.interaction_type = InteractableComponent.TYPE_RELAX
		interactable.prompt = REST_PROMPT
		interactable.radius = REST_RADIUS
		interactable.position = _to_position(spot.cell)
		_rest_root.add_child(interactable)


func get_walkers() -> Array[StaffWalker]:
	return _walkers


func get_leaving_count() -> int:
	return _leaving.size()


func _process(delta: float) -> void:
	if GameSession.current == null or _building_id.is_empty():
		return
	var pace: float = _get_pace()
	if pace > 0.0:
		advance(delta, pace)
	_update_tag()


## Moves everybody. Nobody walks while the clock stands still.
func advance(delta: float, pace: float) -> void:
	var distance: float = WALK_SPEED * pace * delta
	var people: PackedVector3Array = []
	for index: int in _walkers.size():
		var walker: StaffWalker = _walkers[index]
		if _is_stale:
			_update_goal(walker, index)
			_update_bubble(walker)
		if walker.advance(distance, delta * pace):
			_show_arrival(walker)
		if walker.is_walking():
			people.append(walker.body.position)
	_is_stale = false
	for walker: StaffWalker in _leaving.duplicate():
		if walker.advance(distance, delta * pace) or not walker.is_walking():
			_leaving.erase(walker)
			walker.body.queue_free()
		else:
			people.append(walker.body.position)
	if visitor != null and is_instance_valid(visitor):
		people.append(to_local(visitor.global_position))
	_walls.swing_doors(people, delta * pace)


func _on_routine_stepped() -> void:
	_is_stale = true


func _get_pace() -> float:
	if GameSession.current.activity != null:
		return MAXIMUM_PACE
	if not SimulationClock.is_running or SimulationClock.speed_multiplier <= 0.0:
		return 0.0
	return clampf(SimulationClock.speed_multiplier, MINIMUM_PACE, MAXIMUM_PACE)


# --- Where people want to be -------------------------------------------------------------------


func _update_goal(walker: StaffWalker, index: int) -> void:
	var goal: Vector2i = RoutineData.NO_SPOT
	if walker.post.employee != null:
		var routine: RoutineData = walker.post.employee.routine
		if routine.state == RoutineData.GOING or routine.state == RoutineData.RESTING:
			goal = routine.spot
			walker.need_id = routine.need_id
	else:
		goal = _get_crowd_goal(walker)
	if goal == walker.goal:
		return
	walker.goal = goal
	var from: Vector2i = _to_cell(walker.body.position)
	if goal == RoutineData.NO_SPOT:
		walker.need_id = ""
		walker.follow(_find_path(from, walker.post.cell, walker.seat))
	else:
		walker.follow(_find_rest_path(from, goal, index))
	_show_walk(walker)


## The people without a name take turns. How many are away at once is up to the simulation.
func _get_crowd_goal(walker: StaffWalker) -> Vector2i:
	var office: FloorOffice = _get_office()
	var away: int = mini(roundi(office.slot.crowd.on_break), office.members)
	if away <= 0 or office.rest_spots.is_empty():
		return RoutineData.NO_SPOT
	var first: int = floori(GameState.world_clock.total_minutes / float(CROWD_TURN_MINUTES)) * away
	var turn: int = posmod(walker.post.member_index - first, office.members)
	if turn >= away:
		return RoutineData.NO_SPOT
	var places: int = 0
	for spot: RestSpot in office.rest_spots:
		places += spot.places
	turn = turn % places
	for spot: RestSpot in office.rest_spots:
		if turn < spot.places:
			return spot.cell
		turn -= spot.places
	return RoutineData.NO_SPOT


## People stand next to the furniture they use.
func _find_rest_path(from: Vector2i, spot: Vector2i, index: int) -> PackedVector3Array:
	var plan: FloorPlan = _get_plan()
	var cells: PackedVector2Array = plan.get_path(from, spot)
	while cells.size() > 1 and plan.is_furnished(Vector2i(cells[cells.size() - 1])):
		cells.remove_at(cells.size() - 1)
	var path: PackedVector3Array = []
	for cell: Vector2 in cells:
		path.append(_to_position(Vector2i(cell)))
	if path.is_empty():
		path.append(_to_position(spot))
	var angle: float = index * 2.4
	path[path.size() - 1] += Vector3(cos(angle), 0.0, sin(angle)) * REST_SCATTER
	return path


## Walls without a door leave no path. Whoever is on the wrong side then simply appears at the end.
func _find_path(from: Vector2i, to: Vector2i, end: Vector3) -> PackedVector3Array:
	var path: PackedVector3Array = []
	var cells: PackedVector2Array = _get_plan().get_path(from, to)
	for index: int in range(1, cells.size() - 1):
		path.append(_to_position(Vector2i(cells[index])))
	path.append(end)
	return path


# --- What it looks like ------------------------------------------------------------------------


func _show_walk(walker: StaffWalker) -> void:
	if walker.body is Sprite3D:
		_ensure_looks()
		(walker.body as Sprite3D).texture = _walking_look.get_picture()


func _show_arrival(walker: StaffWalker) -> void:
	var is_seated: bool = walker.goal == RoutineData.NO_SPOT
	if walker.body is BaseActor3D:
		var actor: BaseActor3D = walker.body as BaseActor3D
		if not actor.has_meta(&"seated_animation"):
			actor.set_meta(&"seated_animation", actor.resting_animation)
		var need: Dictionary = GameSession.current.operations.offices.routine.get_need(walker.need_id)
		actor.resting_animation = (
			StringName(str(actor.get_meta(&"seated_animation"))) if is_seated or need.is_empty()
			else StringName(str(need["animation"]))
		)
		walker.stand_still()
	elif is_seated:
		(walker.body as Sprite3D).texture = walker.seated_texture
	else:
		_ensure_looks()
		(walker.body as Sprite3D).texture = _resting_look.get_picture()
	if is_seated:
		walker.face_left(walker.sits_facing_left)


func _ensure_looks() -> void:
	if _walking_look != null:
		return
	_walking_look = _create_look(&"walk")
	_resting_look = _create_look(CROWD_REST_ANIMATION)


## Only its picture is used, so it stays out of sight.
func _create_look(animation: StringName) -> BaseActor3D:
	var look: BaseActor3D = WorldLocation.ACTOR_SCENE.instantiate() as BaseActor3D
	look.name = "Look_%s" % animation
	look.appearance = GameSession.current.operations.staff.create_appearance(_floor_index + 1)
	look.resting_animation = animation
	look.collision_layer = 0
	look.visible = false
	add_child(look)
	look.set_physics_process(false)
	return look


## An icon over everybody who is on a break or badly needs one.
func _update_bubble(walker: StaffWalker) -> void:
	var employee: EmployeeData = walker.post.employee
	if employee == null:
		return
	var engine: RoutineEngine = GameSession.current.operations.offices.routine
	var need_id: String = walker.need_id
	var is_urgent: bool = false
	if need_id.is_empty():
		need_id = engine.get_lowest_need(employee.routine)
		is_urgent = not need_id.is_empty() and engine.is_critical(float(employee.routine.needs[need_id]))
		if not is_urgent:
			if walker.bubble != null:
				walker.bubble.hide()
			return
	var need: Dictionary = engine.get_need(need_id)
	if walker.bubble == null:
		walker.bubble = Sprite3D.new()
		walker.bubble.name = "Bubble"
		walker.bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		walker.bubble.no_depth_test = true
		walker.bubble.position = Vector3.UP * BUBBLE_HEIGHT
		walker.body.add_child(walker.bubble)
	var texture: Texture2D = UiIcons.texture(str(need["icon"]))
	walker.bubble.texture = texture
	walker.bubble.pixel_size = BUBBLE_SIZE / maxf(texture.get_height(), 1.0)
	walker.bubble.modulate = WARNING_COLOR if is_urgent else Color(str(need["color"]))
	walker.bubble.show()


## Tells who the person next to the founder is and what they are up to.
func _update_tag() -> void:
	var nearest: StaffWalker = _find_nearest()
	_tag.visible = nearest != null
	if nearest == null:
		return
	_tag.text = describe(nearest)
	_tag.position = nearest.body.position + Vector3.UP * TAG_HEIGHT


func _find_nearest() -> StaffWalker:
	if visitor == null or not is_instance_valid(visitor) or not visitor.visible:
		return null
	var here: Vector3 = to_local(visitor.global_position)
	var nearest: StaffWalker = null
	var best: float = TALK_DISTANCE
	for walker: StaffWalker in _walkers:
		var distance: float = Vector2(walker.body.position.x - here.x, walker.body.position.z - here.z).length()
		if distance < best:
			best = distance
			nearest = walker
	return nearest


func describe(walker: StaffWalker) -> String:
	var operations: CompanyOperations = GameSession.current.operations
	var tenant: CompanyData = GameState.holding.get_company(walker.post.slot.occupant_company_id)
	var has_project: bool = tenant != null and operations.get_active_project(tenant) != null
	var role: Dictionary = operations.staff.get_role(walker.post.role_id)
	var title: String = str(role.get("label", "Director"))
	var employee: EmployeeData = walker.post.employee
	if employee == null:
		var is_away: bool = walker.goal != RoutineData.NO_SPOT
		return "%s\n%s" % [title, "Taking a break" if is_away else operations.offices.describe_job(walker.post, has_project)]
	var lines: PackedStringArray = [employee.employee_name, title]
	lines.append(operations.offices.describe_activity(walker.post, employee.routine, has_project))
	var wish: String = operations.offices.describe_wish(employee.routine)
	if not wish.is_empty():
		lines.append(wish)
	return "\n".join(lines)


# --- Places ------------------------------------------------------------------------------------


func _get_office() -> FloorOffice:
	return GameSession.current.operations.offices.get_office(_building_id, _floor_index)


func _get_plan() -> FloorPlan:
	return _get_office().plan


func _to_position(cell: Vector2i) -> Vector3:
	var size: Vector2i = _get_plan().size
	return Vector3(cell.x + 0.5 - size.x * 0.5, 0.0, cell.y + 0.5 - size.y * 0.5)


func _to_cell(place: Vector3) -> Vector2i:
	var size: Vector2i = _get_plan().size
	var cell: Vector2i = Vector2i(floori(place.x + size.x * 0.5), floori(place.z + size.y * 0.5))
	return cell.clamp(Vector2i.ZERO, size - Vector2i.ONE)
