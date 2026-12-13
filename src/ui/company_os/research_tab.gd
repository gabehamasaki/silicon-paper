class_name ResearchTab
extends CompanyOsTab
## Technology of the managed company, and the projects of the group headquarters.

const MODE_LABELS: Dictionary = {
	ResearchEngine.LICENSE_PRIVATE: "Keep secret",
	ResearchEngine.LICENSE_PATENT: "Patent",
	ResearchEngine.LICENSE_OPEN_SOURCE: "Open source",
}
const OWNED_LABELS: Dictionary = {
	ResearchEngine.LICENSE_PRIVATE: "Trade secret",
	ResearchEngine.LICENSE_PATENT: "Patented",
	ResearchEngine.LICENSE_OPEN_SOURCE: "Open source",
	ResearchEngine.LICENSE_RIVAL: "Licensed",
}


func build(column: BoxContainer) -> void:
	var company: CompanyData = _get_operations().company
	if scope != AccessRules.TAB_SCOPE_HOLDING:
		if company == null:
			_add_hint(column, "Found a company first. Open the Company page.")
		else:
			_build_company_tree(column, company)
	if GameState.holding.is_chartered() and scope != AccessRules.TAB_SCOPE_COMPANY:
		_build_hq_tree(column)
	elif scope == AccessRules.TAB_SCOPE_HOLDING:
		_add_hint(column, "Corporate research starts once the group is chartered.")


func _build_company_tree(column: BoxContainer, company: CompanyData) -> void:
	var research: ResearchEngine = GameSession.current.research
	column.add_child(UiFactory.label(
		"%s  (%s research points)" % [company.company_name, _count(company.research_points)], UiFactory.HEADING
	))
	_add_hint(column, "Researchers and work on projects earn points. Patents pay royalties, open source earns reputation and makes hiring cheaper. Wait too long and a rival files first.")
	var royalties: float = _get_operations().group.get_monthly_royalties(company)
	if royalties > 0.0:
		_add_hint(column, "Royalties from rivals: %s a month." % UiFactory.money(royalties))
	for node: Dictionary in research.get_company_nodes(company.vertical_id):
		var tech_id: String = node["id"]
		var row: BoxContainer = _add_row_card(column, str(node["name"]), _describe_tech(company, node))
		var status: ResearchEngine.UnlockStatus = research.get_company_tech_status(company, tech_id)
		if status == ResearchEngine.UnlockStatus.UNLOCKED:
			var license: Dictionary = company.tech_licenses.get(tech_id, {})
			row.add_child(UiFactory.label(str(OWNED_LABELS.get(license.get("mode", ""), "Unlocked")), &"CashLabel"))
			continue
		if status == ResearchEngine.UnlockStatus.MISSING_PREREQUISITE:
			row.add_child(UiFactory.label("Needs: %s" % _get_names(node["prereq"], research.get_company_nodes(company.vertical_id)), UiFactory.MUTED))
			continue
		row.add_child(UiFactory.label("%s RP" % _count(float(node["rp_cost"]))))
		for mode: String in research.get_license_modes(company, tech_id, GameState.rivals):
			var text: String = str(MODE_LABELS.get(mode, ""))
			var can_pay: bool = true
			if mode == ResearchEngine.LICENSE_RIVAL:
				var cost: float = research.get_rival_license_cost(company, tech_id)
				text = "License for %s" % UiFactory.money(cost)
				can_pay = company.cash >= cost
			_add_action(
				row, text, _get_operations().group.unlock_company_tech.bind(tech_id, mode),
				can_pay and status == ResearchEngine.UnlockStatus.AVAILABLE, true
			)


func _describe_tech(company: CompanyData, node: Dictionary) -> String:
	var parts: PackedStringArray = [UiFactory.describe_effects(GameSession.current.research.get_tech_effects(str(node["id"])))]
	var projects: ProjectEngine = _get_operations().projects
	for sub_type_id: String in projects.get_vertical_rules(company.vertical_id)["sub_type_ids"]:
		var sub_type: Dictionary = projects.get_sub_type(sub_type_id)
		if str(sub_type.get("requires_tech", "")) == node["id"]:
			parts.append("Allows %s" % sub_type["label"])
	if GameState.rivals.patents.has(node["id"]):
		parts.append("Patented by %s" % GameState.rivals.rivals[GameState.rivals.patents[node["id"]]]["name"])
	return ".  ".join(parts)


func _build_hq_tree(column: BoxContainer) -> void:
	var group: GroupOperations = _get_operations().group
	var holding: HoldingData = GameState.holding
	var research: ResearchEngine = GameSession.current.research
	column.add_child(UiFactory.label("Headquarters  (%s research points)" % _count(holding.research_points), UiFactory.HEADING))
	if not holding.has_hq():
		_add_hint(column, "Open a headquarters first. Use the elevator of a fitting building.")
		return
	var rules: Dictionary = DataLoader.get_section("group_rules", "holding")
	var row: BoxContainer = _add_row_card(column, "Monthly budget", "%d labs at the headquarters can use %s a month and earn %s points. Press B there to place labs." % [
		group.get_lab_count(), UiFactory.money(group.get_rnd_spending()), _count(group.get_monthly_rnd_points())
	])
	for amount: int in rules["rnd_budget_options"]:
		var button: Button = _add_action(row, UiFactory.money(amount), group.set_rnd_budget.bind(float(amount)), true)
		button.toggle_mode = true
		button.set_pressed_no_signal(is_equal_approx(holding.rnd_budget, amount))
	for node: Dictionary in research.get_holding_nodes():
		var tech_id: String = node["id"]
		var node_row: BoxContainer = _add_row_card(column, str(node["name"]), UiFactory.describe_effects(node["effect"]))
		var status: ResearchEngine.UnlockStatus = research.get_holding_tech_status(holding, tech_id)
		match status:
			ResearchEngine.UnlockStatus.UNLOCKED:
				node_row.add_child(UiFactory.label("Active in every company", &"CashLabel"))
			ResearchEngine.UnlockStatus.MISSING_PREREQUISITE:
				node_row.add_child(UiFactory.label("Needs: %s" % _get_names(node["prereq"], research.get_holding_nodes()), UiFactory.MUTED))
			_:
				_add_action(
					node_row, "Finish for %s RP" % _count(float(node["rp_cost"])), group.unlock_hq_tech.bind(tech_id),
					status == ResearchEngine.UnlockStatus.AVAILABLE, true
				)


func _get_names(tech_ids: Array, nodes: Array[Dictionary]) -> String:
	var names: PackedStringArray = []
	for node: Dictionary in nodes:
		if tech_ids.has(node["id"]):
			names.append(str(node["name"]))
	return ", ".join(names)


func _count(amount: float) -> String:
	return UiFactory.money(floorf(amount)).trim_prefix("$")
