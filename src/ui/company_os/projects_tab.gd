class_name ProjectsTab
extends CompanyOsTab
## The product in production with its points and decisions, its marketing and everything already on
## the market.

const POINT_ICON_SIZE: float = 26.0
const POINT_LABEL_WIDTH: float = 104.0
const POINT_VALUE_WIDTH: float = 96.0
const EFFECT_LABELS: Dictionary = {"speed": "Speed", "points": "Points", "bugs": "Bugs"}
const NEUTRAL_EFFECT: String = "Changes nothing"


func build(column: BoxContainer) -> void:
	var operations: CompanyOperations = _get_operations()
	if operations.company == null:
		_add_hint(column, "Found a company first. Open the Company page.")
		return
	var project: ProjectData = operations.get_active_project()
	column.add_child(UiFactory.label("In Production", UiFactory.HEADING))
	if project == null:
		_add_hint(column, "Nothing yet. Plan something people did not know they wanted.")
		var button: Button = UiFactory.button("New Project", request_new_project, true)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.add_child(button)
	else:
		_build_active(column, operations, project)
	column.add_child(UiFactory.label("On the Market", UiFactory.HEADING))
	if operations.company.launched_products.is_empty():
		_add_hint(column, "No launches yet.")
	for index: int in range(operations.company.launched_products.size() - 1, -1, -1):
		_build_launched(column, operations, operations.company.launched_products[index])


func _build_active(column: BoxContainer, operations: CompanyOperations, project: ProjectData) -> void:
	var details: String = "%s, %s.  %d known bugs.  Internal estimate %d.  Hype %d." % [
		operations.projects.get_sub_type(project.sub_type)["label"], operations.projects.get_scope(project.scope)["label"],
		project.bugs, roundi(operations.get_estimated_score(project)), roundi(project.hype)
	]
	if project.stage == ProjectData.Stage.UPDATE:
		details = "Update in progress, %s. Fixes bugs and raises the score." % operations.projects.points.describe_schedule(project)
	elif project.stage == ProjectData.Stage.POLISH:
		details += "  Ready to launch. Every extra hour fixes bugs and adds polish."
	var row: BoxContainer = _add_row_card(column, project.project_name, details)
	if project.stage == ProjectData.Stage.POLISH:
		_add_action(row, "Launch", _launch.bind(project.project_id), true, true)
	_add_action(row, "Cancel", operations.cancel_project, true)
	var bar: ProgressBar = UiFactory.progress_bar(&"EnergyBar")
	bar.value = project.progress_pct
	row.get_parent().add_child(bar)
	_build_points(column, operations, project)
	if project.is_launched:
		return
	_build_decision(column, operations, project)
	var rivals: Array[Dictionary] = operations.get_current_collisions()
	if not rivals.is_empty():
		_add_hint(column, "Launching this month competes with %s by %s." % [rivals[0]["name"], rivals[0]["studio"]])
	column.add_child(UiFactory.label("Marketing", UiFactory.HEADING))
	for campaign: Dictionary in operations.projects.get_campaigns():
		var campaign_id: String = campaign["campaign_id"]
		var cost: float = operations.projects.get_campaign_cost(project, campaign_id)
		var campaign_row: BoxContainer = _add_row_card(column, str(campaign["label"]), "%s  (Hype +%d)" % [campaign["description"], int(campaign["hype"])])
		_add_action(campaign_row, "Run for %s" % UiFactory.money(cost), operations.run_campaign.bind(project.project_id, campaign_id), operations.can_company_afford(cost))


## What the product is made of so far, next to what its plan asks for.
func _build_points(column: BoxContainer, operations: CompanyOperations, project: ProjectData) -> void:
	var engine: PointEngine = operations.projects.points
	var card: BoxContainer = UiFactory.card(column)
	var schedule: String = engine.describe_schedule(project)
	card.add_child(UiFactory.label(
		"Stage: %s%s" % [engine.get_phase_label(project), "" if schedule.is_empty() else ", " + schedule], UiFactory.HEADING, true
	))
	if not is_compact:
		card.add_child(UiFactory.label("Points come from the people who work. A full bar is what good work on this plan earns.", UiFactory.MUTED, true))
	var target_level: float = float(operations.projects.get_scope(project.scope)["target_skill"])
	var totals: Dictionary = engine.get_running_points(project)
	var planned: Dictionary = engine.get_planned_points(project, target_level)
	for type_id: String in engine.get_shown_types(project):
		var row: BoxContainer = UiFactory.box(false, 10)
		card.add_child(row)
		row.add_child(OrbIcon.new(type_id, POINT_ICON_SIZE))
		var label: Label = UiFactory.label(str(engine.get_type(type_id)["label"]))
		label.custom_minimum_size = Vector2(POINT_LABEL_WIDTH, 0.0)
		row.add_child(label)
		var earned: float = float(totals.get(type_id, 0.0))
		var goal: float = float(planned.get(type_id, 0.0))
		var value: String = OrbArt.format_points(earned)
		if goal > 0.0:
			var bar: ProgressBar = UiFactory.progress_bar(&"EnergyBar")
			bar.value = earned / goal * 100.0
			bar.self_modulate = Color(str(engine.get_type(type_id)["color"])).lightened(0.3)
			row.add_child(bar)
			value += " / %s" % OrbArt.format_points(goal)
		else:
			row.add_child(UiFactory.spacer())
		var value_label: Label = UiFactory.label(value, UiFactory.MUTED)
		value_label.custom_minimum_size = Vector2(POINT_VALUE_WIDTH, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value_label)


## One optional choice per stage. Once it is made, the page only tells what it was.
func _build_decision(column: BoxContainer, operations: CompanyOperations, project: ProjectData) -> void:
	var engine: PointEngine = operations.projects.points
	var phase: Dictionary = engine.get_phase(project)
	if phase.is_empty():
		return
	column.add_child(UiFactory.label("How to work on the %s" % str(phase["label"]).to_lower(), UiFactory.HEADING))
	if not engine.has_open_choice(project):
		var chosen: Dictionary = engine.get_option(project, engine.get_phase_index(project))
		_add_row_card(column, str(chosen["label"]), "%s  (%s)" % [chosen["description"], describe_option(chosen)])
		return
	_add_hint(column, "%s Choose once, or leave it as planned." % phase["description"])
	for option: Dictionary in phase["options"]:
		var row: BoxContainer = _add_row_card(column, str(option["label"]), "%s  (%s)" % [option["description"], describe_option(option)])
		_add_action(row, "Choose", operations.choose_stage_option.bind(str(option["option_id"])), true)


## For example "Speed +12%, Points -7%".
static func describe_option(option: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key: String in EFFECT_LABELS:
		var change: int = roundi((float(option.get(key, 1.0)) - 1.0) * 100.0)
		if change != 0:
			parts.append("%s %+d%%" % [EFFECT_LABELS[key], change])
	return ", ".join(parts) if not parts.is_empty() else NEUTRAL_EFFECT


## The review panel replaces this window, so it must not be redrawn afterwards.
func _launch(project_id: String) -> void:
	_get_operations().launch_project(project_id)


func _build_launched(column: BoxContainer, operations: CompanyOperations, project: ProjectData) -> void:
	var details: String = "Critics %d.  %s earned, %s today, %s yesterday." % [
		roundi(project.launch_score), UiFactory.money(project.revenue_total), UiFactory.money(project.sales_today),
		UiFactory.money(project.last_day_revenue)
	]
	if project.subscribers > 0.0:
		details += "  %d subscribers, score today %d." % [roundi(project.subscribers), roundi(project.current_score)]
	else:
		details += "  %d copies sold." % roundi(project.units_sold)
	if project.stage == ProjectData.Stage.RETIRED:
		details += "  No longer selling."
	var row: BoxContainer = _add_row_card(column, project.project_name, details)
	if project.stage == ProjectData.Stage.LIVE:
		_add_action(row, "Make an update", operations.start_update.bind(project.project_id), operations.get_active_project() == null)
