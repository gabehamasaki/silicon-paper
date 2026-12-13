class_name CompanyOs
extends ModalPanel
## Every screen the founder reads pages on: the phone, a computer, an office terminal, the boardroom
## and the desk at the bank. AccessRules decides which pages a station shows and which only read.
## Personal pages are built here, business pages by CompanyOsTab classes.

signal new_project_requested
signal travel_requested(mode_id: String, destination_id: String)

const TAB_CONTRACTS: String = "Contracts"
const TAB_SKILLS: String = "Skills"
const TAB_PERKS: String = "Perks"
const TAB_WORKSTATION: String = "Workstation"
const TAB_COMPANY: String = "Company"
const TAB_PROJECTS: String = "Projects"
const TAB_STAFF: String = "Staff"
const TAB_RESEARCH: String = "Research"
const TAB_RELEASES: String = "Releases"
const TAB_GROUP: String = "Group"
const TAB_EXECUTIVES: String = "Executives"
const TAB_FINANCE: String = "Finance"
const TAB_MARKET: String = "Market"
const TAB_TRAVEL: String = "Travel"
const TABS: Array[String] = [
	TAB_CONTRACTS, TAB_SKILLS, TAB_PERKS, TAB_WORKSTATION, TAB_COMPANY, TAB_PROJECTS, TAB_STAFF,
	TAB_RESEARCH, TAB_RELEASES, TAB_GROUP, TAB_EXECUTIVES, TAB_FINANCE, TAB_MARKET, TAB_TRAVEL
]
const TAB_ICONS: Dictionary = {
	TAB_CONTRACTS: "briefcase",
	TAB_SKILLS: "brain",
	TAB_PERKS: "star",
	TAB_WORKSTATION: "desktop",
	TAB_COMPANY: "building",
	TAB_PROJECTS: "rocketship",
	TAB_STAFF: "people",
	TAB_RESEARCH: "flask",
	TAB_RELEASES: "calendar",
	TAB_GROUP: "node_graph",
	TAB_EXECUTIVES: "person",
	TAB_FINANCE: "coins",
	TAB_MARKET: "chart_line",
	TAB_TRAVEL: "metro",
}
const TAB_ICON_SIZE: int = 18

var _current_tab: String = TAB_CONTRACTS
var _access: AccessRules
var _access_session: GameSession
var _business_tabs: Dictionary = {
	TAB_COMPANY: CompanyTab.new(),
	TAB_PROJECTS: ProjectsTab.new(),
	TAB_STAFF: StaffTab.new(),
	TAB_RESEARCH: ResearchTab.new(),
	TAB_RELEASES: ReleasesTab.new(),
	TAB_GROUP: GroupTab.new(),
	TAB_EXECUTIVES: ExecutivesTab.new(),
	TAB_FINANCE: FinanceTab.new(),
	TAB_MARKET: MarketTab.new(),
	TAB_TRAVEL: TravelTab.new(),
}


func _ready() -> void:
	super()
	for tab: CompanyOsTab in _business_tabs.values():
		tab.refresh = _refresh_if_open
		tab.request_new_project = new_project_requested.emit
	(_business_tabs[TAB_TRAVEL] as TravelTab).request_travel = travel_requested.emit


## Opens the pages of one station. The entity is the company or group the station belongs to.
func open_station(station_id: String, entity_id: String = "") -> void:
	var access: AccessRules = get_access()
	if not access.enter(station_id, entity_id):
		push_error("CompanyOs: unknown station '%s'" % station_id)
		return
	if station_id == AccessRules.STATION_OFFICE:
		GameSession.current.operations.manage_company(entity_id)
	open()


## Takes out the phone on its travel page.
func open_travel() -> void:
	_current_tab = TAB_TRAVEL
	open_station(AccessRules.get_default_station_id())


## The rules follow the running session, so a loaded game starts on the phone again.
func get_access() -> AccessRules:
	if _access == null or _access_session != GameSession.current:
		_access_session = GameSession.current
		_access = AccessRules.new(_access_session)
	return _access


func _rebuild() -> void:
	UiFactory.clear(_body)
	var session: GameSession = GameSession.current
	var access: AccessRules = get_access()
	var pages: Array[String] = access.get_pages()
	if not pages.has(_current_tab):
		_current_tab = pages[0]
	_title_label.text = access.get_title()
	var intro: BoxContainer = UiFactory.box(false, 8)
	_body.add_child(intro)
	intro.add_child(UiFactory.label(access.get_intro(), UiFactory.MUTED, true))
	intro.add_child(UiFactory.label("%d perk points" % session.founder.perk_points, UiFactory.MUTED))
	# Wraps, because the tabs do not fit into one line on narrow screens.
	var tab_row: HFlowContainer = HFlowContainer.new()
	_body.add_child(tab_row)
	for tab_name: String in pages:
		var button: Button = UiFactory.button(tab_name, _select_tab.bind(tab_name))
		button.toggle_mode = true
		button.set_pressed_no_signal(tab_name == _current_tab)
		button.icon = UiIcons.texture(str(TAB_ICONS.get(tab_name, "info")))
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.add_theme_constant_override("icon_max_width", TAB_ICON_SIZE)
		tab_row.add_child(button)
	if access.shows_companies():
		_add_company_row(session)
	var column: BoxContainer = _add_scroll_column(_body)
	var hint: String = access.get_hint(_current_tab, session.operations.company)
	if not hint.is_empty():
		UiFactory.card(column).add_child(UiFactory.label(hint, &"", true))
	match _current_tab:
		TAB_CONTRACTS:
			_build_contracts(column, session)
		TAB_SKILLS:
			_build_skills(column, session)
		TAB_PERKS:
			_build_perks(column, session)
		TAB_WORKSTATION:
			_build_workstation(column, session)
		_:
			var tab: CompanyOsTab = _business_tabs[_current_tab] as CompanyOsTab
			tab.scope = access.get_tab_scope()
			tab.build(column)
	if not hint.is_empty():
		_lock(column)


## Leaves a page readable and takes every decision out of it.
func _lock(node: Node) -> void:
	for child: Node in node.get_children():
		if child is BaseButton:
			(child as BaseButton).disabled = true
		elif child is LineEdit:
			(child as LineEdit).editable = false
		elif child is Slider:
			(child as Slider).editable = false
		elif child is SpinBox:
			(child as SpinBox).editable = false
		_lock(child)


## Everything on the business pages belongs to the company selected here.
func _add_company_row(session: GameSession) -> void:
	var row: BoxContainer = UiFactory.box(false, 8)
	_body.add_child(row)
	var flow: HFlowContainer = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(flow)
	var managed: CompanyData = session.operations.company
	for company: CompanyData in GameState.holding.companies:
		var button: Button = UiFactory.button(
			"%s  %s" % [company.company_name, UiFactory.money(company.cash)], _select_company.bind(company.company_id)
		)
		button.toggle_mode = true
		button.set_pressed_no_signal(company == managed)
		flow.add_child(button)


func _select_company(company_id: String) -> void:
	GameSession.current.operations.manage_company(company_id)
	_rebuild.call_deferred()


## Acting on a page can close the window, for example when a product launches.
func _refresh_if_open() -> void:
	if visible:
		_rebuild.call_deferred()


func _select_tab(tab_name: String) -> void:
	_current_tab = tab_name
	_rebuild()


func _build_contracts(column: BoxContainer, session: GameSession) -> void:
	var active: FreelanceContract = session.freelance.active_contract
	column.add_child(UiFactory.label("Active Contract", UiFactory.HEADING))
	if active == null:
		column.add_child(UiFactory.label(
			"None. Accept an offer, then work at your desk or at Byte & Brew.", UiFactory.MUTED, true
		))
	else:
		var card: BoxContainer = _add_contract_card(column, active, session)
		var bar: ProgressBar = UiFactory.progress_bar(&"EnergyBar")
		bar.value = active.get_progress_pct()
		card.add_child(bar)
		var row: BoxContainer = UiFactory.box(false, 8)
		card.add_child(row)
		row.add_child(UiFactory.label("%d%% done, quality %d, due in %dh" % [
			floori(active.get_progress_pct()), roundi(active.get_quality()), floori(session.get_hours_until_deadline())
		]))
		row.add_child(UiFactory.spacer())
		row.add_child(UiFactory.button("Abandon", _on_abandon_pressed))
	column.add_child(UiFactory.label("Offers (new ones every morning)", UiFactory.HEADING))
	for offer: FreelanceContract in session.freelance.offers:
		var card: BoxContainer = _add_contract_card(column, offer, session)
		var row: BoxContainer = UiFactory.box(false, 8)
		card.add_child(row)
		row.add_child(UiFactory.label("Due %d days after accepting" % offer.deadline_days, UiFactory.MUTED))
		row.add_child(UiFactory.spacer())
		var button: Button = UiFactory.button("Accept", _on_accept_pressed.bind(offer.contract_id), true)
		button.disabled = active != null
		row.add_child(button)


func _add_contract_card(column: BoxContainer, contract: FreelanceContract, session: GameSession) -> BoxContainer:
	var card: BoxContainer = UiFactory.card(column)
	var header: BoxContainer = UiFactory.box(false, 8)
	card.add_child(header)
	header.add_child(UiFactory.label(contract.title, UiFactory.HEADING))
	header.add_child(UiFactory.label(contract.client, UiFactory.MUTED))
	header.add_child(UiFactory.spacer())
	header.add_child(UiFactory.label(UiFactory.money(contract.payout), &"CashLabel"))
	card.add_child(UiFactory.label(contract.description, UiFactory.MUTED, true))
	card.add_child(UiFactory.label("%s %d needed (you have %d), about %dh of work" % [
		UiFactory.skill_label(contract.skill_id), contract.difficulty,
		session.founder.get_skill(contract.skill_id), roundi(contract.effort_hours)
	]))
	return card


func _build_skills(column: BoxContainer, session: GameSession) -> void:
	var config: Dictionary = DataLoader.get_section("simulation_config", "founder")
	column.add_child(UiFactory.label(
		"Work and conversations build skills. Every %d levels earn a perk point." % int(config["skill_levels_per_perk_point"]),
		UiFactory.MUTED, true
	))
	for skill_id: String in config["skill_ids"]:
		var card: BoxContainer = UiFactory.card(column)
		var header: BoxContainer = UiFactory.box(false, 8)
		card.add_child(header)
		header.add_child(UiFactory.label(UiFactory.skill_label(skill_id), UiFactory.HEADING))
		header.add_child(UiFactory.spacer())
		header.add_child(UiFactory.label("Level %d" % session.founder.get_skill(skill_id)))
		var level_bar: ProgressBar = UiFactory.progress_bar(&"EnergyBar")
		level_bar.max_value = float(config["skill_max"])
		level_bar.value = session.founder.get_skill(skill_id)
		card.add_child(level_bar)
		var xp: float = float(session.founder.skill_xp.get(skill_id, 0.0))
		card.add_child(UiFactory.label(
			"%d / %d XP to next level" % [floori(xp), ceili(session.founder_engine.get_xp_to_next_level(skill_id))],
			UiFactory.MUTED
		))


func _build_perks(column: BoxContainer, session: GameSession) -> void:
	for node: Dictionary in session.research.get_player_nodes():
		var perk_id: String = node["id"]
		var status: ResearchEngine.UnlockStatus = session.research.get_player_perk_status(session.founder, perk_id)
		var card: BoxContainer = UiFactory.card(column)
		var header: BoxContainer = UiFactory.box(false, 8)
		card.add_child(header)
		header.add_child(UiFactory.label(str(node["name"]), UiFactory.HEADING))
		header.add_child(UiFactory.spacer())
		match status:
			ResearchEngine.UnlockStatus.UNLOCKED:
				header.add_child(UiFactory.label("Unlocked", &"CashLabel"))
			ResearchEngine.UnlockStatus.MISSING_PREREQUISITE:
				header.add_child(UiFactory.label("Requires: %s" % _get_perk_names(node["prereq"], session), UiFactory.MUTED))
			_:
				var button: Button = UiFactory.button(
					"Unlock (%d)" % int(node["cost"]), _on_unlock_pressed.bind(perk_id), true
				)
				button.disabled = status != ResearchEngine.UnlockStatus.AVAILABLE
				header.add_child(button)
		card.add_child(UiFactory.label(UiFactory.describe_effects(node["effect"]), UiFactory.MUTED, true))


func _get_perk_names(perk_ids: Array, session: GameSession) -> String:
	var names: PackedStringArray = []
	for node: Dictionary in session.research.get_player_nodes():
		if perk_ids.has(node["id"]):
			names.append(str(node["name"]))
	return ", ".join(names)


func _build_workstation(column: BoxContainer, session: GameSession) -> void:
	column.add_child(UiFactory.label(
		"Your computer at home. Parts bought at Techware are installed here and speed up work at your home desk.", UiFactory.MUTED, true
	))
	if not AccessRules.has_computer(session.founder):
		column.add_child(UiFactory.label(str(DataLoader.get_section(AccessRules.CATALOG, "computer")["missing_text"]), &"", true))
	for category: String in session.founder.installed_hardware:
		var item: Dictionary = DataLoader.find_entry(
			"parody_registry", "hardware_items", "item_id", str(session.founder.installed_hardware[category])
		)
		var card: BoxContainer = UiFactory.card(column)
		var header: BoxContainer = UiFactory.box(false, 10)
		card.add_child(header)
		header.add_child(UiFactory.label(str(item["name"]), UiFactory.HEADING))
		GameArt.lead(header, GameArt.ITEMS, str(item["item_id"]))
		card.add_child(UiFactory.label(UiFactory.describe_effects(item["effects"]), UiFactory.MUTED, true))


func _on_accept_pressed(contract_id: String) -> void:
	GameSession.current.accept_contract(contract_id)
	_rebuild()


func _on_abandon_pressed() -> void:
	GameSession.current.abandon_contract()
	_rebuild()


func _on_unlock_pressed(perk_id: String) -> void:
	GameSession.current.unlock_perk(perk_id)
	_rebuild()
