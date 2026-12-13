class_name BuildGrid3D
extends Node3D
## Shows the furniture of one floor and lets the player edit it in build mode.
## One cell is one square meter. The origin of this node is the center of the floor.

signal layout_changed

const VALID_COLOR: Color = Color("#10B981")
const INVALID_COLOR: Color = Color("#F43F5E")
const LINE_COLOR: Color = Color("#38BDF8")
const HIGHLIGHT_ALPHA: float = 0.45
const LINE_HEIGHT: float = 0.015
const NO_CELL: Vector2i = Vector2i(-1, -1)

var is_active: bool = false

var _building_id: String = ""
var _floor_index: int = 0
var _grid_size: Vector2i = Vector2i.ZERO
var _selected_item_id: String = ""
var _rotation: int = 0
var _hovered_cell: Vector2i = NO_CELL
var _furniture: Node3D = Node3D.new()
var _lines: MeshInstance3D = MeshInstance3D.new()
var _ghost: Node3D
var _highlight: MeshInstance3D = MeshInstance3D.new()
var _highlight_material: StandardMaterial3D = StandardMaterial3D.new()


func _init() -> void:
	_furniture.name = "Furniture"
	add_child(_furniture)
	add_child(_lines)
	_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight.mesh = BoxMesh.new()
	_highlight.material_override = _highlight_material
	_highlight.hide()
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
	for placed_item: Dictionary in GameState.real_estate.get_floor(_building_id, _floor_index).grid_items:
		var model: Node3D = FurnitureBuilder.build(layout.get_item(str(placed_item["item_id"])), true)
		model.transform = get_item_transform(placed_item)
		_furniture.add_child(model)


func set_active(active: bool) -> void:
	is_active = active
	_lines.visible = active
	if not active:
		select_item("")


## An empty id leaves only the hand that sells furniture.
func select_item(item_id: String) -> void:
	_selected_item_id = item_id
	_rebuild_ghost()


func rotate_item() -> void:
	_rotation = posmod(_rotation + 1, OfficeLayout.ROTATION_COUNT)
	_update_ghost()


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


## Transform of a placed item relative to this node.
func get_item_transform(placed_item: Dictionary) -> Transform3D:
	var area: Rect2i = GameSession.current.operations.layout.get_area(placed_item)
	var basis_rotated: Basis = Basis(Vector3.UP, -int(placed_item["rotation"]) * FurnitureBuilder.QUARTER_TURN)
	return Transform3D(basis_rotated, _get_area_center(area))


## Returns NO_CELL when the screen point is not above the floor.
func get_cell_at(screen_point: Vector2) -> Vector2i:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return NO_CELL
	var ground: Plane = Plane(Vector3.UP, global_position.y)
	var hit: Variant = ground.intersects_ray(camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point))
	if not hit is Vector3:
		return NO_CELL
	var local: Vector3 = to_local(hit) + Vector3(_grid_size.x, 0.0, _grid_size.y) * 0.5
	var cell: Vector2i = Vector2i(floori(local.x), floori(local.z))
	return cell if Rect2i(Vector2i.ZERO, _grid_size).has_point(cell) else NO_CELL


func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	if event is InputEventMouseMotion:
		_hovered_cell = get_cell_at((event as InputEventMouseMotion).position)
		_update_ghost()
	elif event is InputEventMouseButton and event.is_pressed():
		var click: InputEventMouseButton = event
		_hovered_cell = get_cell_at(click.position)
		if _hovered_cell != NO_CELL:
			if click.button_index == MOUSE_BUTTON_LEFT:
				place_at(_hovered_cell)
			elif click.button_index == MOUSE_BUTTON_RIGHT:
				remove_at(_hovered_cell)
		_update_ghost()
	elif event is InputEventKey and event.is_pressed() and (event as InputEventKey).physical_keycode == KEY_R:
		rotate_item()


func _on_layout_changed() -> void:
	refresh()
	_update_ghost()
	layout_changed.emit()


func _rebuild_ghost() -> void:
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	if not _selected_item_id.is_empty():
		_ghost = FurnitureBuilder.build(GameSession.current.operations.layout.get_item(_selected_item_id), false)
		add_child(_ghost)
	_update_ghost()


func _update_ghost() -> void:
	var is_shown: bool = _ghost != null and _hovered_cell != NO_CELL
	_highlight.visible = is_shown
	if _ghost == null:
		return
	_ghost.visible = is_shown
	if not is_shown:
		return
	var placed_item: Dictionary = {
		"item_id": _selected_item_id, "x": _hovered_cell.x, "y": _hovered_cell.y, "rotation": _rotation
	}
	_ghost.transform = get_item_transform(placed_item)
	var area: Rect2i = GameSession.current.operations.layout.get_area(placed_item)
	(_highlight.mesh as BoxMesh).size = Vector3(area.size.x, 0.02, area.size.y)
	_highlight.position = _get_area_center(area) + Vector3.UP * LINE_HEIGHT * 2.0
	var can_place: bool = GameSession.current.operations.can_place_item(
		_building_id, _floor_index, _selected_item_id, _hovered_cell, _rotation
	)
	_highlight_material.albedo_color = Color(VALID_COLOR if can_place else INVALID_COLOR, HIGHLIGHT_ALPHA)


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
