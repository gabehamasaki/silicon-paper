class_name ExecutivesTab
extends CompanyOsTab
## CEOs with their autopilot, the directors of the headquarters, and who is looking for such a job.


func build(column: BoxContainer) -> void:
	var group: GroupOperations = _get_operations().group
	if not GameState.holding.has_hq():
		_add_hint(column, "CEOs and directors only work for a group with a headquarters. Found one on the Group page.")
		return
	column.add_child(UiFactory.label("Autopilot", UiFactory.HEADING))
	for company: CompanyData in GameState.holding.companies:
		_build_autopilot(column, group, company)
	column.add_child(UiFactory.label("Directors", UiFactory.HEADING))
	for role: Dictionary in group.executives.get_roles():
		var role_id: String = role["role_id"]
		if role_id == ExecutiveEngine.ROLE_CEO:
			continue
		var director: EmployeeData = GameState.holding.get_director(role_id)
		var row: BoxContainer = _add_row_card(column, str(role["label"]), str(role["description"]))
		row.add_child(UiFactory.label("Vacant" if director == null else _describe(director)))
		if director != null:
			_add_action(row, "Let go", group.dismiss_director.bind(role_id), true)
	column.add_child(UiFactory.label("Candidates  (new ones every %d days)" % group.executives.get_refresh_interval_days(), UiFactory.HEADING))
	for candidate: EmployeeData in group.executives.candidates:
		_build_candidate(column, group, candidate)


func _build_autopilot(column: BoxContainer, group: GroupOperations, company: CompanyData) -> void:
	var ceo: EmployeeData = group.get_ceo(company)
	var policy: Dictionary = group.autopilot.get_policies().get(company.autopilot_policy, {})
	var details: String = "Needs a CEO. Select the company above and hire one below."
	if ceo != null:
		details = "%s.  %s" % [_describe(ceo), policy.get("description", "Turn it on and choose a policy.")]
	var row: BoxContainer = _add_row_card(column, company.company_name, details)
	if ceo == null:
		return
	_add_action(row, "Let go", group.dismiss_ceo.bind(company), true)
	_add_action(
		row, "C-LEVEL AUTOPILOT  [%s]" % ("ON" if company.autopilot_enabled else "OFF"),
		group.set_autopilot.bind(company, not company.autopilot_enabled), true, true
	)
	var choices: HFlowContainer = HFlowContainer.new()
	row.get_parent().add_child(choices)
	for policy_id: String in group.autopilot.get_policies():
		var entry: Dictionary = group.autopilot.get_policies()[policy_id]
		var button: Button = _add_action(choices, str(entry["label"]), group.set_policy.bind(company, policy_id), company.autopilot_enabled)
		button.toggle_mode = true
		button.set_pressed_no_signal(policy_id == company.autopilot_policy)
		button.tooltip_text = entry["description"]


func _build_candidate(column: BoxContainer, group: GroupOperations, candidate: EmployeeData) -> void:
	var company: CompanyData = _get_operations().company
	var is_ceo: bool = candidate.role_id == ExecutiveEngine.ROLE_CEO
	var role: Dictionary = group.executives.get_role(candidate.role_id)
	var blocker: String = group.get_executive_blocker(candidate, company)
	var row: BoxContainer = _add_row_card(column, "%s, %s" % [candidate.employee_name, role["label"]], "%s.  %s%s" % [
		_describe(candidate), role["description"], "" if blocker.is_empty() else "  (%s)" % blocker
	])
	var text: String = "Hire  (fee %s)" % UiFactory.money(group.executives.get_signing_fee(candidate))
	if is_ceo and company != null:
		text = "Hire for %s  (fee %s)" % [company.company_name, UiFactory.money(group.executives.get_signing_fee(candidate))]
	_add_action(row, text, group.hire_executive.bind(candidate.employee_id, company), blocker.is_empty(), true)


func _describe(executive: EmployeeData) -> String:
	return "%s, %s, leadership %d, %s a month" % [
		executive.employee_name, _get_operations().group.executives.get_tier(executive.tier_id)["label"],
		executive.get_skill(ExecutiveEngine.SKILL), UiFactory.money(executive.monthly_salary)
	]
