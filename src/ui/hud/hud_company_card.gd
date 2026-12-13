class_name HudCompanyCard
extends PanelContainer
## One company in the job list. Folded it is a single line with all its sales, unfolded it lists every product.

signal toggled(company_id: String)

const ICON_SIZE: float = 26.0
const ARROW_SIZE: float = 9.0
const ARROW_COLOR: Color = Color("#94A3B8")
const FOLDED_CHART_SIZE: Vector2 = Vector2(50.0, 22.0)
const IDLE_TEXT: String = "No project in production"
const AUTOPILOT_HINT: String = "Run by its CEO"

var company_id: String = ""

var _header: Button
var _header_row: BoxContainer
var _name: Label
var _total_chart: SalesChart
var _cash: Label
var _arrow: Control
var _rows_box: BoxContainer
var _idle_label: Label
## Maps a project id to its row, so that a refresh does not build everything again.
var _rows: Dictionary = {}
var _is_unfolded: bool = false


func _init(company: CompanyData) -> void:
	company_id = company.company_id
	theme_type_variation = &"HudCard"
	var column: BoxContainer = UiFactory.box(true, 10)
	add_child(column)
	_build_header(column, company)
	_rows_box = UiFactory.box(true, 10)
	column.add_child(_rows_box)
	_idle_label = UiFactory.label(IDLE_TEXT, UiFactory.MUTED)
	_rows_box.add_child(_idle_label)


func show_company(company: CompanyData, is_unfolded: bool, get_waiting: Callable = Callable()) -> void:
	_name.text = company.company_name
	_cash.text = UiFactory.short_money(company.cash)
	_cash.add_theme_color_override("font_color", HudProjectRow.GAIN_COLOR if company.cash >= 0.0 else HudProjectRow.LOSS_COLOR)
	_header.tooltip_text = "%s\n%s" % [company.company_name, UiFactory.money(company.cash)]
	if company.autopilot_enabled:
		_header.tooltip_text += "\n" + AUTOPILOT_HINT
	if _is_unfolded != is_unfolded:
		_is_unfolded = is_unfolded
		_arrow.queue_redraw()
	var shown: Array[ProjectData] = get_shown_projects(company)
	_rows_box.visible = is_unfolded
	_total_chart.visible = not is_unfolded and not shown.is_empty()
	if is_unfolded:
		_show_rows(shown, get_waiting)
	else:
		_total_chart.show_total(shown)


## Points fly to the product in production. Everything else ends at the name of the company.
func get_orb_target(type_id: String) -> Vector2:
	if _is_unfolded:
		for row: HudProjectRow in _rows.values():
			var chip: Control = row.get_orb_chip(type_id)
			if chip != null:
				return chip.get_global_rect().get_center()
	return _header.get_global_rect().position + Vector2(ICON_SIZE, ICON_SIZE) * 0.5


## What is being made comes first, then everything that still sells, newest first.
static func get_shown_projects(company: CompanyData) -> Array[ProjectData]:
	var result: Array[ProjectData] = company.active_projects.duplicate()
	for index: int in range(company.launched_products.size() - 1, -1, -1):
		var project: ProjectData = company.launched_products[index]
		if project.stage != ProjectData.Stage.RETIRED and not result.has(project):
			result.append(project)
	return result


func _show_rows(shown: Array[ProjectData], get_waiting: Callable) -> void:
	_idle_label.visible = shown.is_empty()
	var old_ids: Array = _rows.keys()
	for index: int in shown.size():
		var project: ProjectData = shown[index]
		old_ids.erase(project.project_id)
		if not _rows.has(project.project_id):
			var new_row: HudProjectRow = HudProjectRow.new()
			_rows_box.add_child(new_row)
			_rows[project.project_id] = new_row
		var row: HudProjectRow = _rows[project.project_id]
		# The first place belongs to the idle text.
		if row.get_index() != index + 1:
			_rows_box.move_child(row, index + 1)
		row.show_project(project, _ask_waiting.bind(get_waiting) if get_waiting.is_valid() else Callable())
	for project_id: String in old_ids:
		(_rows[project_id] as Node).queue_free()
		_rows.erase(project_id)


func _ask_waiting(type_id: String, get_waiting: Callable) -> float:
	return get_waiting.call(company_id, type_id)


func _build_header(column: BoxContainer, company: CompanyData) -> void:
	_header = UiFactory.button("", _on_header_pressed)
	_header.flat = true
	column.add_child(_header)
	_header_row = UiFactory.box(false, 8)
	_header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	_header.add_child(_header_row)
	GameArt.lead(_header_row, GameArt.VERTICALS, company.vertical_id, ICON_SIZE)
	_name = UiFactory.label("", &"StrongLabel")
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS_FORCE
	_header_row.add_child(_name)
	_total_chart = SalesChart.new(FOLDED_CHART_SIZE)
	_total_chart.size_flags_horizontal = Control.SIZE_SHRINK_END
	_header_row.add_child(_total_chart)
	_cash = UiFactory.label("", &"StrongLabel")
	_header_row.add_child(_cash)
	_arrow = Control.new()
	_arrow.custom_minimum_size = Vector2(ARROW_SIZE, ARROW_SIZE)
	_arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	_header_row.add_child(_arrow)
	_header.custom_minimum_size = Vector2(0.0, ICON_SIZE)


func _draw_arrow() -> void:
	var points: PackedVector2Array = [Vector2(0.0, 0.0), Vector2(ARROW_SIZE, ARROW_SIZE * 0.5), Vector2(0.0, ARROW_SIZE)]
	if _is_unfolded:
		points = [Vector2(0.0, 0.0), Vector2(ARROW_SIZE, 0.0), Vector2(ARROW_SIZE * 0.5, ARROW_SIZE)]
	_arrow.draw_colored_polygon(points, ARROW_COLOR)


func _on_header_pressed() -> void:
	toggled.emit(company_id)
