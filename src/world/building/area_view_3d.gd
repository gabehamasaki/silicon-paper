class_name AreaView3D
extends Node3D
## Colors the floor of every area and says what it is and what is wrong with it.

const TINT_HEIGHT: float = 0.01
const TINT_ALPHA: float = 0.16
const TINT_ALPHA_BUILDING: float = 0.4
const LABEL_HEIGHT: float = 2.15
const LABEL_HEIGHT_BUILDING: float = 0.5
const PIXEL_SIZE: float = 0.0065
const ICON_SIZE: float = 0.5
const ICON_GAP: float = 0.6
const PROBLEM_COLOR: Color = Color("#FBBF24")
const URGENT_COLOR: Color = Color("#FB7185")

var _office: FloorOffice
var _is_building: bool = false
## Maps an area id to its Label3D.
var _labels: Dictionary = {}
## Maps an area id to the Sprite3D over its label, which shows what is wrong.
var _icons: Dictionary = {}
var _materials: Array[StandardMaterial3D] = []


## Call whenever the layout changed.
func rebuild(office: FloorOffice) -> void:
	_office = office
	_labels.clear()
	_icons.clear()
	_materials.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for report: AreaReport in office.reports:
		add_child(_create_tint(report))
		var label: Label3D = Label3D.new()
		label.name = "Label_%s" % report.area.area_id
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = PIXEL_SIZE
		label.no_depth_test = true
		label.position = _get_label_position(report.area)
		_labels[report.area.area_id] = label
		add_child(label)
		var icon: Sprite3D = Sprite3D.new()
		icon.name = "Icon_%s" % report.area.area_id
		icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		icon.no_depth_test = true
		icon.position = Vector3.UP * ICON_GAP
		_icons[report.area.area_id] = icon
		label.add_child(icon)
	_apply_mode()
	refresh_status()


func set_building(is_building: bool) -> void:
	_is_building = is_building
	_apply_mode()


## Call whenever the people or their work may have changed.
func refresh_status() -> void:
	if _office == null:
		return
	var offices: OfficeOperations = GameSession.current.operations.offices
	for report: AreaReport in _office.reports:
		var label: Label3D = _labels[report.area.area_id]
		var problem: String = offices.describe_problem(report)
		label.text = offices.get_area_label(_office.slot, report.area) + ("\n%s" % problem if not problem.is_empty() else "")
		label.modulate = Color(str(report.type["color"])).lightened(0.35)
		if not problem.is_empty():
			label.modulate = URGENT_COLOR if report.status == AreaReport.NO_ACCESS else PROBLEM_COLOR
		var icon: Sprite3D = _icons[report.area.area_id]
		icon.visible = not problem.is_empty()
		if icon.visible:
			icon.texture = UiIcons.texture(offices.areas.get_status_icon(report.status))
			icon.pixel_size = ICON_SIZE / maxf(icon.texture.get_height(), 1.0)
			icon.modulate = label.modulate


func _apply_mode() -> void:
	for material: StandardMaterial3D in _materials:
		material.albedo_color.a = TINT_ALPHA_BUILDING if _is_building else TINT_ALPHA
	for label: Label3D in _labels.values():
		label.position.y = LABEL_HEIGHT_BUILDING if _is_building else LABEL_HEIGHT


func _create_tint(report: AreaReport) -> MeshInstance3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(str(report.type["color"]))
	_materials.append(material)
	var mesh: ImmediateMesh = ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	for index: int in report.area.cells:
		var corner: Vector3 = _get_corner(_office.plan.get_cell(index))
		for offset: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3(1, 0, 1), Vector3.ZERO, Vector3(1, 0, 1), Vector3.BACK]:
			mesh.surface_add_vertex(corner + offset)
	mesh.surface_end()
	var tint: MeshInstance3D = MeshInstance3D.new()
	tint.name = "Tint_%s" % report.area.area_id
	tint.mesh = mesh
	tint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return tint


func _get_corner(cell: Vector2i) -> Vector3:
	return Vector3(cell.x - _office.plan.size.x * 0.5, TINT_HEIGHT, cell.y - _office.plan.size.y * 0.5)


## The middle of the area, moved to the nearest cell that really belongs to it.
func _get_label_position(area: AreaData) -> Vector3:
	var middle: Vector3 = Vector3.ZERO
	for index: int in area.cells:
		middle += _get_corner(_office.plan.get_cell(index)) + Vector3(0.5, 0.0, 0.5)
	middle /= area.cells.size()
	var best: Vector3 = Vector3.INF
	for index: int in area.cells:
		var center: Vector3 = _get_corner(_office.plan.get_cell(index)) + Vector3(0.5, 0.0, 0.5)
		if center.distance_squared_to(middle) < best.distance_squared_to(middle):
			best = center
	return best
