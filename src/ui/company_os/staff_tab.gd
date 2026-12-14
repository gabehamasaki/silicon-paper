class_name StaffTab
extends CompanyOsTab
## The team and this week's applicants. Large companies show departments instead of every face.


func build(column: BoxContainer) -> void:
	var operations: CompanyOperations = _get_operations()
	var company: CompanyData = operations.company
	if company == null:
		_add_hint(column, "Found a company first. Open the Company page.")
		return
	column.add_child(UiFactory.label("Team  (%d of %d workstations)" % [company.get_headcount(), operations.get_workstation_count()], UiFactory.HEADING))
	if company.get_headcount() == 0:
		_add_hint(column, "Just you. The meetings are short.")
	else:
		_add_hint(column, "Morale is drifting towards %d. Furniture and your leadership raise it." % roundi(operations.get_morale_target()))
	if operations.can_reorganize():
		var reorganize_row: BoxContainer = _add_row_card(column, "Departments", "More than %d people. The best of every role become its heads, everybody else joins a department you run as a whole. There is no way back to names." % operations.departments.get_floor_limit())
		_add_action(reorganize_row, "Reorganize", operations.reorganize, true, true)
	if company.is_departmental:
		_build_departments(column, operations, company)
	for employee: EmployeeData in company.employees:
		var row: BoxContainer = _add_row_card(column, employee.employee_name, "%s.  Morale %d.  %s a month." % [
			_describe(operations, employee), roundi(employee.morale), UiFactory.money(employee.monthly_salary)
		])
		_add_action(row, "Let go", operations.dismiss.bind(employee.employee_id), true)
	if company.get_headcount() > 0:
		_add_hint(column, "Researchers collect research points instead of working on products.")
	var blocker: String = operations.get_hiring_blocker()
	_build_network(column, operations, blocker)
	column.add_child(UiFactory.label("Applicants  (new ones every week)", UiFactory.HEADING))
	if not blocker.is_empty():
		_add_hint(column, blocker)
	for candidate: EmployeeData in operations.staff.candidates:
		var fee: float = operations.get_hiring_fee(candidate)
		var row: BoxContainer = _add_row_card(column, candidate.employee_name, "%s.  Wants %s a month." % [
			_describe(operations, candidate), UiFactory.money(candidate.monthly_salary)
		])
		_add_action(row, "Hire  (fee %s)" % UiFactory.money(fee), operations.hire.bind(candidate.employee_id), blocker.is_empty() and operations.can_company_afford(fee), true)


## Contacts who trust the founder enough to join. Nobody has to pay a recruiter for a friend.
func _build_network(column: BoxContainer, operations: CompanyOperations, blocker: String) -> void:
	var people: PeopleEngine = GameSession.current.people
	var willing: Array[Dictionary] = people.get_contacts().filter(func(person: Dictionary) -> bool:
		var person_id: String = person["person_id"]
		return people.get_employer(person_id) == null and GameSession.current.get_trust(person_id) >= people.get_trust_to_hire(person)
	)
	if willing.is_empty():
		return
	column.add_child(UiFactory.label("From your contacts", UiFactory.HEADING))
	for person: Dictionary in willing:
		var person_id: String = person["person_id"]
		var candidate: EmployeeData = people.create_candidate(person_id)
		var row: BoxContainer = _add_row_card(column, candidate.employee_name, "%s.  Wants %s a month." % [
			_describe(operations, candidate), UiFactory.money(candidate.monthly_salary)
		])
		_add_action(row, "Hire  (no fee)", people.hire.bind(person_id), blocker.is_empty(), true)


## One card per role: who leads it, what it can do, and buttons for whole groups of people.
func _build_departments(column: BoxContainer, operations: CompanyOperations, company: CompanyData) -> void:
	_add_hint(column, "People join and leave in groups. The agency finds them at once and charges for it.")
	for role: Dictionary in operations.staff.get_roles():
		var role_id: String = role["role_id"]
		var department: DepartmentData = company.get_department(role_id)
		var offer: Dictionary = operations.get_batch_offer(role_id, 1)
		var details: String = "Nobody yet."
		if department != null:
			details = "%d people.  %s.  Morale %d.  %s a month." % [
				department.headcount, _describe_skills(department.skills), roundi(department.morale),
				UiFactory.money(department.monthly_payroll)
			]
		details += "  New people: %s, %s a month each." % [
			_describe_skills(offer["skills"]), UiFactory.money(float(offer["monthly_salary"]))
		]
		var row: BoxContainer = _add_row_card(column, "%ss" % role["label"], details)
		var actions: HFlowContainer = HFlowContainer.new()
		row.get_parent().add_child(actions)
		for count: int in operations.departments.get_hire_batches():
			var blocker: String = operations.get_batch_blocker(role_id, count)
			var button: Button = _add_action(
				actions, "Hire %d  (fee %s)" % [count, UiFactory.money(float(operations.get_batch_offer(role_id, count)["fee"]))],
				operations.hire_batch.bind(role_id, count), blocker.is_empty(), true
			)
			button.tooltip_text = blocker
		for count: int in operations.departments.get_layoff_batches():
			_add_action(
				actions, "Let %d go" % count, operations.lay_off.bind(role_id, count),
				department != null and department.headcount >= count
			)
	if not company.employees.is_empty():
		column.add_child(UiFactory.label("Department heads", UiFactory.HEADING))


func _describe(operations: CompanyOperations, employee: EmployeeData) -> String:
	return "%s %s.  %s" % [
		operations.staff.get_tier(employee.tier_id)["label"], operations.staff.get_role(employee.role_id)["label"], _describe_skills(employee.skills)
	]


func _describe_skills(skills: Dictionary) -> String:
	var parts: PackedStringArray = []
	for skill_id: String in skills:
		parts.append("%s %d" % [UiFactory.skill_label(skill_id), floori(float(skills[skill_id]))])
	return ", ".join(parts)
