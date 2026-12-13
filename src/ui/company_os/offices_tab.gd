class_name OfficesTab
extends CompanyOsTab
## Every floor of the company: what its areas are missing, and what everybody there is doing and
## needs. At the office terminal people can be sent to an area.

const ANYWHERE: String = "Any seat"
const AREA_PICKER_WIDTH: float = 230.0


func build(column: BoxContainer) -> void:
	var operations: CompanyOperations = _get_operations()
	var company: CompanyData = operations.company
	if company == null:
		_add_hint(column, "Found a company first. Open the Company page.")
		return
	if company.assigned_floors.is_empty():
		_add_hint(column, "%s has no office yet. Rent a floor at the elevator of an office building." % company.company_name)
		return
	_add_hint(column, "Press B on the floor to build walls, doors and areas. People in an area made for their work are faster.")
	for office: FloorOffice in operations.offices.get_company_offices(company):
		_add_floor(column, operations, office)
	_add_departments(column, operations, company)
	_add_people(column, operations, company)


func _add_floor(column: BoxContainer, operations: CompanyOperations, office: FloorOffice) -> void:
	var offices: OfficeOperations = operations.offices
	column.add_child(UiFactory.label(offices.get_floor_label(office), UiFactory.HEADING))
	var row: BoxContainer = _add_row_card(column, "%d people, %d seats" % [office.people, office.posts.size()], _describe_rest(offices, office))
	if not offices.has_enough_rest(office):
		var offer: Dictionary = offices.get_break_area_offer(office.building.building_id, office.slot.floor_index)
		var text: String = "No room or money for a break area"
		if not offer.is_empty():
			text = "Set up a break area  (%s)" % UiFactory.money(offices.planner.get_price(offer["module"]))
		_add_action(
			row, text, offices.order_break_area.bind(office.building.building_id, office.slot.floor_index),
			not offer.is_empty(), true
		)
	var warnings: Array[String] = offices.get_floor_warnings(office)
	if not warnings.is_empty():
		_add_hint(column, "To fix: %s." % "; ".join(PackedStringArray(warnings)))
	for report: AreaReport in office.reports:
		_add_row_card(column, offices.get_area_label(office.slot, report.area), _describe_area(offices, office, report))


func _describe_rest(offices: OfficeOperations, office: FloorOffice) -> String:
	if office.people == 0:
		return "Nobody works here yet."
	var problem: String = office.get_rest_problem()
	var strain: int = roundi(offices.get_floor_strain(office))
	if problem.is_empty():
		return "Breaks are taken care of.  Strain %d%%." % strain
	var days: int = offices.get_grace_days_left(office.slot)
	if days > 0:
		return "There is %s. People will wear out in %d days.  Strain %d%%." % [problem, days, strain]
	return "There is %s. People wear out, work slower and lose morale.  Strain %d%%." % [problem, strain]


func _describe_area(offices: OfficeOperations, office: FloorOffice, report: AreaReport) -> String:
	var parts: PackedStringArray = []
	var problem: String = offices.describe_problem(report)
	parts.append(problem if not problem.is_empty() else offices.areas.get_status_label(report.status))
	if report.get_job() == AreaEngine.JOB_REST:
		for need_id: String in offices.routine.get_need_ids():
			parts.append("%s %d" % [offices.routine.get_need(need_id)["label"], office.get_rest_places(need_id)])
	elif report.get_job() == AreaEngine.JOB_OPERATE:
		parts.append("Compute %+d%%" % roundi((offices.areas.get_compute_mult(report) - 1.0) * 100.0))
	else:
		parts.append("%d of %d seats taken, %d fitting" % [report.people, report.seats, report.fitting_people])
		parts.append("Work speed %+d%%" % roundi(report.speed_bonus * 100.0))
	if report.is_enclosed:
		parts.append("Quiet room")
	return ".  ".join(parts) + "."


func _add_departments(column: BoxContainer, operations: CompanyOperations, company: CompanyData) -> void:
	if company.departments.is_empty():
		return
	column.add_child(UiFactory.label("Departments", UiFactory.HEADING))
	for department: DepartmentData in company.departments:
		var role: Dictionary = operations.staff.get_role(department.role_id)
		var row: BoxContainer = _add_row_card(
			column, "%ss" % role["label"], "%d people.  %s" % [department.headcount, _describe_crowds(operations, company)]
		)
		var ids: Array[String] = [""]
		var labels: Array[String] = [ANYWHERE]
		for type: Dictionary in operations.offices.areas.get_types():
			if type["job"] != AreaEngine.JOB_REST:
				ids.append(str(type["type_id"]))
				labels.append(str(type["label"]))
		_add_picker(row, ids, labels, department.area_type_id, func(area_type_id: String) -> void:
			department.area_type_id = area_type_id)


## People without a name share their needs with the rest of their floor.
func _describe_crowds(operations: CompanyOperations, company: CompanyData) -> String:
	var parts: PackedStringArray = []
	for office: FloorOffice in operations.offices.get_company_offices(company):
		if office.members > 0:
			parts.append("Floor %d: %s" % [office.slot.floor_index + 1, _describe_needs(operations.offices, office.slot.crowd)])
	return "  ".join(parts)


func _add_people(column: BoxContainer, operations: CompanyOperations, company: CompanyData) -> void:
	if company.employees.is_empty():
		return
	column.add_child(UiFactory.label("People", UiFactory.HEADING))
	var ids: Array[String] = [""]
	var labels: Array[String] = [ANYWHERE]
	for option: Dictionary in operations.offices.get_area_options(company):
		ids.append((option["area"] as AreaData).area_id)
		labels.append("%s  (%s)" % [option["label"], option["floor"]])
	var has_project: bool = operations.get_active_project(company) != null
	for office: FloorOffice in operations.offices.get_company_offices(company):
		for post: StaffPost in office.named_posts:
			var employee: EmployeeData = post.employee
			var activity: String = operations.offices.describe_activity(post, employee.routine, has_project)
			var wish: String = operations.offices.describe_wish(employee.routine)
			var details: PackedStringArray = [activity if wish.is_empty() else "%s.  %s" % [activity, wish]]
			details.append(_describe_needs(operations.offices, employee.routine))
			if not employee.area_id.is_empty() and not post.is_pinned:
				details.append("No seat is free in the chosen area")
			var row: BoxContainer = _add_row_card(
				column, "%s, %s" % [employee.employee_name, operations.staff.get_role(employee.role_id)["label"]],
				".  ".join(details) + "."
			)
			_add_picker(row, ids, labels, employee.area_id, func(area_id: String) -> void: employee.area_id = area_id)


func _describe_needs(offices: OfficeOperations, routine: RoutineData) -> String:
	var parts: PackedStringArray = []
	for need_id: String in routine.needs:
		parts.append("%s %d" % [offices.routine.get_need(need_id)["label"], roundi(float(routine.needs[need_id]))])
	parts.append("Strain %d%%" % roundi(routine.strain))
	return ", ".join(parts)


## A list of areas. On the phone it only shows the choice.
func _add_picker(row: BoxContainer, ids: Array[String], labels: Array[String], chosen_id: String, choose: Callable) -> void:
	var chosen: int = maxi(ids.find(chosen_id), 0)
	if is_compact:
		row.add_child(UiFactory.label(labels[chosen], UiFactory.MUTED))
		return
	var picker: OptionButton = OptionButton.new()
	picker.custom_minimum_size = Vector2(AREA_PICKER_WIDTH, 0.0)
	picker.clip_text = true
	for label: String in labels:
		picker.add_item(label)
	picker.select(chosen)
	picker.item_selected.connect(func(index: int) -> void: _run(choose.bind(ids[index])))
	row.add_child(picker)
