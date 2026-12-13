class_name BuildGrid3D
extends Node3D
## Shows the furniture and the walls of one floor and lets the player edit both in build mode, along
## with the areas. One cell is one square meter. The origin of this node is the center of the floor.

signal layout_changed
signal active_changed(is_active: bool)
## What a click would do right now, for example its price.
signal preview_changed(text: String, is_possible: bool)

enum Tool { ITEM, WALL, DOOR, AREA, MOVE }

const VALID_COLOR: Color = Color("#10B981")
const INVALID_COLOR: Color = Color("#F43F5E")
const LINE_COLOR: Color = Color("#38BDF8")
const HIGHLIGHT_ALPHA: float = 0.45
const LINE_HEIGHT: float = 0.015
const EDGE_HEIGHT: float = 1.05
const EDGE_THICKNESS: float = 0.16
## How close to an edge a right click has to be to mean the wall instead of the cell.
const EDGE_REACH: float = 0.25
const NO_CELL: Vector2i = Vector2i(-1, -1)

var is_active: bool = false

var _building_id: String = ""
var _floor_index: int = 0
var _grid_size: Vector2i = Vector2i.ZERO
var _tool: Tool = Tool.ITEM
var _selected_item_id: String = ""
var _area_type_id: String = ""
## The furniture the move tool holds, by its first cell.
var _held_cell: Vector2i = NO_CELL
var _rotation: int = 0
var _hovered_cell: Vector2i = NO_CELL
## Mouse position in cells, or Vector2.INF when it is not above the floor.
var _point: Vector2 = Vector2.INF
var _drag_start: Vector2 = Vector2.INF
var _drag_button: MouseButton = MOUSE_BUTTON_NONE
var _furniture: Node3D = Node3D.new()
var _walls: WallView3D = WallView3D.new()
var _lines: MeshInstance3D = MeshInstance3D.new()
var _ghost: Node3D
var _highlight: MultiMeshInstance3D = MultiMeshInstance3D.new()
var _highlight_material: StandardMaterial3D = StandardMaterial3D.new()


func _init() -> void:
	_furniture.name = "Furniture"
	add_child(_furniture)
	_walls.name = "Walls"
	add_child(_walls)
	add_child(_lines)
	_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var boxes: MultiMesh = MultiMesh.new()
	boxes.transform_format = MultiMesh.TRANSFORM_3D
	boxes.mesh = BoxMesh.new()
	_highlight.multimesh = boxes
	_highlight.material_override = _highlight_material
	_highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_highlight)


func setup(building_id: String, floor_index: int) -> void:
	_building_id = building_id
	_floor_index = floor_index
	_grid_size = GameState.real_estate.get_building(building_id).grid_size_per_floor
	_lines.mesh = _create_line_mesh()
	_lines.hide()
	refresh()


func refresh() -> void:
	for child: Node in _furniture.get_children():
		_furniture.remove_child(child)
		child.queue_free()
	var layout: OfficeLayout = GameSession.current.operations.layout
	var slot: FloorSlot = GameState.real_estate.get_floor(_building_id, _floor_index)
	for placed_item: Dictionary in slot.grid_items:
		var model: Node3D = FurnitureBuilder.build(layout.get_item(str(placed_item["item_id"])), true)
		model.transform = get_item_transform(placed_item)
		_furniture.add_child(model)
	_walls.rebuild(slot, _grid_size, layout)


func get_walls() -> WallView3D:
	return _walls


func set_active(active: bool) -> void:
	is_active = active
	_lines.visible = active
	if not active:
		select_item("")
	active_changed.emit(active)


# --- Tools -------------------------------------------------------------------------------------


## Furniture, a wall or a door. An empty id leaves only the hand that sells furniture.
func select_item(item_id: String) -> void:
	var structure: Dictionary = GameSession.current.operations.layout.get_structure(item_id)
	_tool = Tool.ITEM
	if not structure.is_empty():
		_tool = Tool.DOOR if structure["kind"] == OfficeLayout.KIND_DOOR else Tool.WALL
	_selected_item_id = item_id
	_start_tool()


## Draws areas of the given type.
func select_area(type_id: String) -> void:
	_tool = Tool.AREA
	_area_type_id = type_id
	_selected_item_id = ""
	_start_tool()


## Takes furniture from one place to another.
func select_move() -> void:
	_tool = Tool.MOVE
	_selected_item_id = ""
	_start_tool()


func _start_tool() -> void:
	_held_cell = NO_CELL
	_drag_button = MOUSE_BUTTON_NONE
	_rebuild_ghost()


func rotate_item() -> void:
	_rotation = posmod(_rotation + 1, OfficeLayout.ROTATION_COUNT)
	_update_preview()


func place_at(cell: Vector2i) -> bool:
	var operations: CompanyOperations = GameSession.current.operations
	if _selected_item_id.is_empty():
		return false
	if not operations.place_item(_building_id, _floor_index, _selected_item_id, cell, _rotation):
		return false
	_on_layout_changed()
	return true


## Fills the floor with rows of one item.
func fill(item_id: String) -> void:
	if GameSession.current.operations.fill_floor(_building_id, _floor_index, item_id) > 0:
		_on_layout_changed()


func remove_at(cell: Vector2i) -> bool:
	if not GameSession.current.operations.remove_item(_building_id, _floor_index, cell):
		return false
	_on_layout_changed()
	return true


## Builds the selected wall or door on the edges.
func build_edges(edges: Array[Vector3i]) -> bool:
	if GameSession.current.operations.offices.build_walls(_building_id, _floor_index, _selected_item_id, edges) == 0:
		return false
	_on_layout_changed()
	return true


func remove_edges(edges: Array[Vector3i]) -> bool:
	if GameSession.current.operations.offices.remove_walls(_building_id, _floor_index, edges) == 0:
		return false
	_on_layout_changed()
	return true


func paint_cells(cells: Array[Vector2i]) -> bool:
	if GameSession.current.operations.offices.paint_area(_building_id, _floor_index, _area_type_id, cells) == null:
		return false
	_on_layout_changed()
	return true


func erase_cells(cells: Array[Vector2i]) -> bool:
	if not GameSession.current.operations.offices.erase_area(_building_id, _floor_index, cells):
		return false
	_on_layout_changed()
	return true


## The first call picks up the furniture on the cell, the second one puts it down.
func move_at(cell: Vector2i) -> bool:
	var operations: CompanyOperations = GameSession.current.operations
	if _held_cell == NO_CELL:
		var slot: FloorSlot = GameState.real_estate.get_floor(_building_id, _floor_index)
		var index: int = operations.layout.find_item_at(slot, cell)
		if index < 0:
			return false
		_held_cell = cell
		_selected_item_id = str(slot.grid_items[index]["item_id"])
		_rotation = int(slot.grid_items[index]["rotation"])
		_rebuild_ghost()
		return true
	if not operations.move_item(_building_id, _floor_index, _held_cell, cell, _rotation):
		return false
	select_move()
	_on_layout_changed()
	return true


## Sets up a complete break area wherever there is room.
func build_break_area() -> bool:
	if not GameSession.current.operations.offices.build_break_area(_building_id, _floor_index):
		return false
	_on_layout_changed()
	return true


## Transform of a placed item relative to this node.
func get_item_transform(placed_item: Dictionary) -> Transform3D:
	var area: Rect2i = GameSession.current.operations.layout.get_area(placed_item)
	var basis_rotated: Basis = Basis(Vector3.UP, -int(placed_item["rotation"]) * FurnitureBuilder.QUARTER_TURN)
	return Transform3D(basis_rotated, _get_area_center(area))


# --- Mouse -------------------------------------------------------------------------------------


## Returns NO_CELL when the screen point is not above the floor.
func get_cell_at(screen_point: Vector2) -> Vector2i:
	return _to_cell(get_point_at(screen_point))


## Position on the floor measured in cells, or Vector2.INF without one.
func get_point_at(screen_point: Vector2) -> Vector2:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return Vector2.INF
	var ground: Plane = Plane(Vector3.UP, global_position.y)
	var hit: Variant = ground.intersects_ray(camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point))
	if not hit is Vector3:
		return Vector2.INF
	var local: Vector3 = to_local(hit) + Vector3(_grid_size.x, 0.0, _grid_size.y) * 0.5
	return Vector2(local.x, local.z)


## The edge of a cell that is closest to the point.
static func get_nearest_edge(point: Vector2) -> Vector3i:
	var cell: Vector2i = Vector2i(point.floor())
	var inside: Vector2 = point - point.floor()
	var distances: Array[float] = [inside.y, inside.x, 1.0 - inside.y, 1.0 - inside.x]
	match distances.find(distances.min()):
		0:
			return Vector3i(cell.x, cell.y, FloorPlan.AXIS_BACK)
		1:
			return Vector3i(cell.x, cell.y, FloorPlan.AXIS_LEFT)
		2:
			return Vector3i(cell.x, cell.y + 1, FloorPlan.AXIS_BACK)
	return Vector3i(cell.x + 1, cell.y, FloorPlan.AXIS_LEFT)


## What dragging from one point to another covers: a line or the outline of a room. Without any
## distance it is the edge under the mouse.
func get_dragged_edges(from: Vector2, to: Vector2) -> Array[Vector3i]:
	var start: Vector2i = Vector2i(from.round()).clamp(Vector2i.ZERO, _grid_size)
	var end: Vector2i = Vector2i(to.round()).clamp(Vector2i.ZERO, _grid_size)
	if start == end:
		return [get_nearest_edge(to)]
	return GameSession.current.operations.layout.get_outline(start, end)


## The cells between two points. A click inside a closed room takes all of it.
func get_dragged_cells(from: Vector2, to: Vector2) -> Array[Vector2i]:
	var start: Vector2i = Vector2i(from.floor()).clamp(Vector2i.ZERO, _grid_size - Vector2i.ONE)
	var end: Vector2i = Vector2i(to.floor()).clamp(Vector2i.ZERO, _grid_size - Vector2i.ONE)
	if start == end:
		var plan: FloorPlan = GameSession.current.operations.offices.get_office(_building_id, _floor_index).plan
		if plan.get_room(start) != plan.get_main_room():
			return plan.get_room_cells(plan.get_room(start))
	var cells: Array[Vector2i] = []
	for y: int in range(mini(start.y, end.y), maxi(start.y, end.y) + 1):
		for x: int in range(mini(start.x, end.x), maxi(start.x, end.x) + 1):
			cells.append(Vector2i(x, y))
	return cells


func _to_cell(point: Vector2) -> Vector2i:
	if not point.is_finite():
		return NO_CELL
	var cell: Vector2i = Vector2i(point.floor())
	return cell if Rect2i(Vector2i.ZERO, _grid_size).has_point(cell) else NO_CELL


func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	if event is InputEventMouseMotion:
		_point_at((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton:
		var click: InputEventMouseButton = event
		_point_at(click.position)
		if click.pressed:
			press(click.button_index)
		else:
			release(click.button_index)
		_update_preview()
	elif event is InputEventKey and event.is_pressed() and (event as InputEventKey).physical_keycode == KEY_R:
		rotate_item()


func _point_at(screen_point: Vector2) -> void:
	_point = get_point_at(screen_point)
	_hovered_cell = _to_cell(_point)
	_update_preview()


func press(button: MouseButton) -> void:
	if _hovered_cell == NO_CELL or button not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	var is_left: bool = button == MOUSE_BUTTON_LEFT
	match _tool:
		Tool.WALL, Tool.AREA:
			_drag_start = _point
			_drag_button = button
		Tool.DOOR:
			var edges: Array[Vector3i] = [get_nearest_edge(_point)]
			if is_left:
				build_edges(edges)
			else:
				remove_edges(edges)
		Tool.MOVE:
			if is_left:
				move_at(_hovered_cell)
			else:
				select_move()
		_:
			if is_left:
				place_at(_hovered_cell)
			elif not remove_at(_hovered_cell) and _is_near_edge():
				remove_edges([get_nearest_edge(_point)])


func release(button: MouseButton) -> void:
	if button != _drag_button or _drag_button == MOUSE_BUTTON_NONE:
		return
	var is_left: bool = _drag_button == MOUSE_BUTTON_LEFT
	_drag_button = MOUSE_BUTTON_NONE
	if not _point.is_finite():
		return
	if _tool == Tool.WALL:
		var edges: Array[Vector3i] = get_dragged_edges(_drag_start, _point)
		if is_left:
			build_edges(edges)
		else:
			remove_edges(edges)
	elif _tool == Tool.AREA:
		var cells: Array[Vector2i] = get_dragged_cells(_drag_start, _point)
		if is_left:
			paint_cells(cells)
		else:
			erase_cells(cells)


func _is_near_edge() -> bool:
	var inside: Vector2 = (_point - _point.floor() - Vector2(0.5, 0.5)).abs()
	return maxf(inside.x, inside.y) > 0.5 - EDGE_REACH


func _on_layout_changed() -> void:
	refresh()
	layout_changed.emit()
	_update_preview()


# --- Preview -----------------------------------------------------------------------------------


func _rebuild_ghost() -> void:
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	if _tool in [Tool.ITEM, Tool.MOVE] and not _selected_item_id.is_empty():
		_ghost = FurnitureBuilder.build(GameSession.current.operations.layout.get_item(_selected_item_id), false)
		add_child(_ghost)
	_update_preview()


func _update_preview() -> void:
	var is_over_floor: bool = _hovered_cell != NO_CELL or (_drag_button != MOUSE_BUTTON_NONE and _point.is_finite())
	_highlight.multimesh.instance_count = 0
	if _ghost != null:
		_ghost.visible = is_over_floor
	if not is_active or not is_over_floor:
		return
	match _tool:
		Tool.WALL, Tool.DOOR:
			_preview_edges()
		Tool.AREA:
			_preview_area()
		_:
			if _ghost != null:
				_preview_item()


func _preview_item() -> void:
	var operations: CompanyOperations = GameSession.current.operations
	var placed_item: Dictionary = {
		"item_id": _selected_item_id, "x": _hovered_cell.x, "y": _hovered_cell.y, "rotation": _rotation
	}
	_ghost.transform = get_item_transform(placed_item)
	var is_possible: bool = false
	if _tool == Tool.MOVE:
		is_possible = operations.can_move_item(_building_id, _floor_index, _held_cell, _hovered_cell, _rotation)
	else:
		is_possible = operations.can_place_item(_building_id, _floor_index, _selected_item_id, _hovered_cell, _rotation)
	var area: Rect2i = operations.layout.get_area(placed_item)
	var size: Vector3 = Vector3(area.size.x, 0.02, area.size.y)
	_show_boxes([Transform3D(Basis.from_scale(size), _get_area_center(area) + Vector3.UP * LINE_HEIGHT * 2.0)], is_possible)


func _preview_edges() -> void:
	var offices: OfficeOperations = GameSession.current.operations.offices
	var is_dragging: bool = _drag_button != MOUSE_BUTTON_NONE
	var edges: Array[Vector3i] = get_dragged_edges(_drag_start if is_dragging else _point, _point)
	if _tool == Tool.DOOR or not is_dragging:
		edges = [get_nearest_edge(_point)]
	var is_removing: bool = _drag_button == MOUSE_BUTTON_RIGHT
	var offer: Dictionary = offices.get_wall_offer(_building_id, _floor_index, _selected_item_id, edges)
	var blocker: String = str(offer["blocker"])
	var boxes: Array[Transform3D] = []
	for edge: Vector3i in edges:
		var frame: Transform3D = WallView3D.get_edge_transform(edge, _grid_size)
		frame.origin.y = EDGE_HEIGHT * 0.5
		boxes.append(frame * Transform3D(Basis.from_scale(Vector3(1.0, EDGE_HEIGHT, EDGE_THICKNESS)), Vector3.ZERO))
	_show_boxes(boxes, blocker.is_empty() and not is_removing)
	if is_removing:
		preview_changed.emit("Release to sell what stands here for half the price.", true)
	elif blocker.is_empty():
		var count: int = (offer["edges"] as Array).size()
		preview_changed.emit("%d piece%s for %s" % [count, "" if count == 1 else "s", UiFactory.money(float(offer["price"]))], true)
	else:
		preview_changed.emit(blocker, false)


func _preview_area() -> void:
	var is_dragging: bool = _drag_button != MOUSE_BUTTON_NONE
	var cells: Array[Vector2i] = get_dragged_cells(_drag_start if is_dragging else _point, _point)
	var boxes: Array[Transform3D] = []
	for cell: Vector2i in cells:
		var center: Vector3 = _get_area_center(Rect2i(cell, Vector2i.ONE)) + Vector3.UP * LINE_HEIGHT * 2.0
		boxes.append(Transform3D(Basis.from_scale(Vector3(0.94, 0.02, 0.94)), center))
	_show_boxes(boxes, _drag_button != MOUSE_BUTTON_RIGHT)
	var action: String = "Release to clear" if _drag_button == MOUSE_BUTTON_RIGHT else "Area of"
	preview_changed.emit("%s %d square meters" % [action, cells.size()], true)


## Colored boxes over everything the next click changes.
func _show_boxes(boxes: Array[Transform3D], is_possible: bool) -> void:
	_highlight.multimesh.instance_count = boxes.size()
	for index: int in boxes.size():
		_highlight.multimesh.set_instance_transform(index, boxes[index])
	_highlight_material.albedo_color = Color(VALID_COLOR if is_possible else INVALID_COLOR, HIGHLIGHT_ALPHA)


func _get_area_center(area: Rect2i) -> Vector3:
	var center: Vector2 = Vector2(area.position) + Vector2(area.size) * 0.5 - Vector2(_grid_size) * 0.5
	return Vector3(center.x, 0.0, center.y)


func _create_line_mesh() -> ImmediateMesh:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(LINE_COLOR, 0.35)
	var mesh: ImmediateMesh = ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	var half: Vector2 = Vector2(_grid_size) * 0.5
	for x: int in range(_grid_size.x + 1):
		mesh.surface_add_vertex(Vector3(x - half.x, LINE_HEIGHT, -half.y))
		mesh.surface_add_vertex(Vector3(x - half.x, LINE_HEIGHT, half.y))
	for y: int in range(_grid_size.y + 1):
		mesh.surface_add_vertex(Vector3(-half.x, LINE_HEIGHT, y - half.y))
		mesh.surface_add_vertex(Vector3(half.x, LINE_HEIGHT, y - half.y))
	mesh.surface_end()
	return mesh
