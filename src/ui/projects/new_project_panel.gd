class_name NewProjectPanel
extends ModalPanel
## Planning form for a product of any vertical.

const ORB_SIZE: float = 24.0

var _draft: Dictionary = {}
var _footer_label: Label
var _start_button: Button


func open() -> void:
	var session: GameSession = GameSession.current
	_draft = session.operations.projects.create_draft(session.operations.company.vertical_id)
	super()


func _rebuild() -> void:
	UiFactory.clear(_body)
	var projects: ProjectEngine = GameSession.current.operations.projects
	var company: CompanyData = GameSession.current.operations.company
	var vertical: Dictionary = projects.get_vertical_rules(company.vertical_id)
	var column: BoxContainer = _add_scroll_column(_body)
	var name_edit: LineEdit = LineEdit.new()
	name_edit.text = _draft["name"]
	name_edit.max_length = 40
	name_edit.text_changed.connect(_on_name_changed)
	column.add_child(name_edit)
	_add_choice(column, "Type", "sub_type", _list_entries(vertical["sub_type_ids"], projects.get_sub_type))
	_add_choice(column, "Scope", "scope", _list_entries(vertical["scope_ids"], projects.get_scope))
	var scope: Dictionary = projects.get_scope(str(_draft["scope"]))
	column.add_child(UiFactory.label("%s hours of work, team of %d+, sells for %s%s. Good work needs skill %d." % [
		UiFactory.money(projects.get_effort_hours(company.vertical_id, str(_draft["scope"]))).trim_prefix("$"), int(scope["min_staff"]),
		UiFactory.money(projects.get_price(company.vertical_id, str(_draft["scope"]))), "" if vertical["uses_platforms"] else " a month", int(scope["target_skill"])
	], UiFactory.MUTED, true))
	if vertical["uses_platforms"]:
		_add_choice(column, "Theme", "theme_id", _collect_options(projects.get_themes(), "theme_id", "label"))
		_add_choice(column, "Engine", "engine_id", _collect_options(projects.get_engine_options(), "engine_id", "name"))
		_add_platforms(column, projects, company)
	column.add_child(UiFactory.label("Focus", UiFactory.HEADING))
	for slider_id: String in projects.get_slider_ids(company.vertical_id):
		_add_slider(column, slider_id)
	var footer: BoxContainer = UiFactory.box(false, 12)
	_body.add_child(footer)
	_footer_label = UiFactory.label("", UiFactory.MUTED, true)
	footer.add_child(_footer_label)
	_start_button = UiFactory.button("Start Project", _on_start_pressed, true)
	footer.add_child(_start_button)
	_refresh_footer()


func _list_entries(ids: Array, get_entry: Callable) -> Array[Array]:
	var options: Array[Array] = []
	for id: String in ids:
		options.append([id, str(get_entry.call(id)["label"])])
	return options


func _collect_options(entries: Array, id_key: String, label_key: String) -> Array[Array]:
	var options: Array[Array] = []
	for entry: Dictionary in entries:
		options.append([str(entry[id_key]), str(entry[label_key])])
	return options


func _add_choice(column: BoxContainer, label_text: String, key: String, options: Array[Array]) -> void:
	var flow: HFlowContainer = _add_row(column, label_text)
	for option: Array in options:
		var button: Button = UiFactory.button(str(option[1]), _on_choice_pressed.bind(key, str(option[0])))
		button.toggle_mode = true
		button.set_pressed_no_signal(_draft[key] == option[0])
		if key == "engine_id":
			GameArt.decorate(button, GameArt.BRANDS, str(option[0]))
		if key == "sub_type":
			var operations: CompanyOperations = GameSession.current.operations
			button.disabled = not operations.projects.is_sub_type_available(operations.company, str(option[0]))
			button.tooltip_text = "Needs more research." if button.disabled else ""
		flow.add_child(button)


func _add_platforms(column: BoxContainer, projects: ProjectEngine, company: CompanyData) -> void:
	var flow: HFlowContainer = _add_row(column, "Platforms")
	for platform: Dictionary in projects.get_platforms():
		var platform_id: String = platform["platform_id"]
		var kit: String = "owned" if company.owned_platform_ids.has(platform_id) else UiFactory.money(float(platform["devkit_cost"]))
		var button: Button = UiFactory.button("%s (%s)" % [platform["name"], kit], _on_platform_pressed.bind(platform_id))
		button.toggle_mode = true
		button.set_pressed_no_signal(_draft["platform_ids"].has(platform_id))
		GameArt.decorate(button, GameArt.BRANDS, platform_id)
		flow.add_child(button)


func _add_row(column: BoxContainer, label_text: String) -> HFlowContainer:
	var row: BoxContainer = UiFactory.box(false, 10)
	column.add_child(row)
	var label: Label = UiFactory.label(label_text, UiFactory.MUTED)
	label.custom_minimum_size = Vector2(90.0, 0.0)
	row.add_child(label)
	var flow: HFlowContainer = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(flow)
	return flow


func _add_slider(column: BoxContainer, slider_id: String) -> void:
	var row: BoxContainer = UiFactory.box(false, 10)
	column.add_child(row)
	var engine: PointEngine = GameSession.current.operations.projects.points
	var type_id: String = engine.get_part_type(slider_id)
	var icon: OrbIcon = OrbIcon.new(type_id, ORB_SIZE)
	row.add_child(icon)
	row.tooltip_text = "Work on this earns %s points." % engine.get_type(type_id)["label"]
	var label: Label = UiFactory.label(slider_id.capitalize().replace("Ai ", "AI ").replace("Ux ", "UX "))
	label.custom_minimum_size = Vector2(150.0, 0.0)
	row.add_child(label)
	var slider: HSlider = HSlider.new()
	slider.max_value = 100.0
	slider.step = 5.0
	slider.value = float(_draft["sliders"][slider_id])
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value_label: Label = UiFactory.label("%d" % int(slider.value))
	value_label.custom_minimum_size = Vector2(40.0, 0.0)
	row.add_child(value_label)
	slider.value_changed.connect(_on_slider_changed.bind(slider_id, value_label))


func _refresh_footer() -> void:
	var operations: CompanyOperations = GameSession.current.operations
	var blocker: String = operations.get_draft_blocker(_draft)
	var cost: float = operations.get_upfront_cost(_draft)
	_footer_label.text = blocker if not blocker.is_empty() else "Upfront cost: %s" % UiFactory.money(cost)
	_start_button.disabled = not blocker.is_empty()


func _on_name_changed(text: String) -> void:
	_draft["name"] = text
	_refresh_footer()


func _on_choice_pressed(key: String, value: String) -> void:
	_draft[key] = value
	_rebuild.call_deferred()


func _on_platform_pressed(platform_id: String) -> void:
	var platform_ids: Array = _draft["platform_ids"]
	if platform_ids.has(platform_id):
		platform_ids.erase(platform_id)
	else:
		platform_ids.append(platform_id)
	_refresh_footer()


func _on_slider_changed(value: float, slider_id: String, value_label: Label) -> void:
	_draft["sliders"][slider_id] = value
	value_label.text = "%d" % int(value)
	_refresh_footer()


func _on_start_pressed() -> void:
	if GameSession.current.operations.start_project(_draft):
		close()
