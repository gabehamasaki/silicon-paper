class_name ProjectsTab
extends CompanyOsTab
## The product in production, its marketing and everything already on the market.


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
		details = "Update in progress. Fixes bugs and raises the score."
	elif project.stage == ProjectData.Stage.POLISH:
		details += "  Ready to launch. Every extra hour fixes bugs and adds polish."
	var row: BoxContainer = _add_row_card(column, project.project_name, details)
	if project.stage == ProjectData.Stage.POLISH:
		_add_action(row, "Launch", _launch.bind(project.project_id), true, true)
	_add_action(row, "Cancel", operations.cancel_project, true)
	var bar: ProgressBar = UiFactory.progress_bar(&"EnergyBar")
	bar.value = project.progress_pct
	row.get_parent().add_child(bar)
	if project.is_launched:
		return
	var rivals: Array[Dictionary] = operations.get_current_collisions()
	if not rivals.is_empty():
		_add_hint(column, "Launching this month competes with %s by %s." % [rivals[0]["name"], rivals[0]["studio"]])
	column.add_child(UiFactory.label("Marketing", UiFactory.HEADING))
	for campaign: Dictionary in operations.projects.get_campaigns():
		var campaign_id: String = campaign["campaign_id"]
		var cost: float = operations.projects.get_campaign_cost(project, campaign_id)
		var campaign_row: BoxContainer = _add_row_card(column, str(campaign["label"]), "%s  (Hype +%d)" % [campaign["description"], int(campaign["hype"])])
		_add_action(campaign_row, "Run for %s" % UiFactory.money(cost), operations.run_campaign.bind(project.project_id, campaign_id), operations.can_company_afford(cost))


## The review panel replaces this window, so it must not be redrawn afterwards.
func _launch(project_id: String) -> void:
	_get_operations().launch_project(project_id)


func _build_launched(column: BoxContainer, operations: CompanyOperations, project: ProjectData) -> void:
	var details: String = "Critics %d.  %s earned, %s yesterday." % [
		roundi(project.launch_score), UiFactory.money(project.revenue_total), UiFactory.money(project.last_day_revenue)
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
