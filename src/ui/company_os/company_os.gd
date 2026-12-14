class_name CompanyOs
extends ModalPanel
## Every screen the founder reads pages on: the phone, a computer, an office terminal, the boardroom
## and the desk at the bank. AccessRules decides which pages a station shows and which only read.
## Personal pages are built here, business pages by CompanyOsTab classes.

signal new_project_requested
signal travel_requested(mode_id: String, destination_id: String)
signal report_requested(day_number: int)

const TAB_CONTRACTS: String = "Contracts"
const TAB_SKILLS: String = "Skills"
const TAB_PERKS: String = "Perks"
const TAB_WORKSTATION: String = "Workstation"
const TAB_COMPANY: String = "Company"
const TAB_PROJECTS: String = "Projects"
const TAB_STAFF: String = "Staff"
const TAB_OFFICES: String = "Offices"
const TAB_RESEARCH: String = "Research"
const TAB_RELEASES: String = "Releases"
const TAB_GROUP: String = "Group"
const TAB_EXECUTIVES: String = "Executives"
const TAB_FINANCE: String = "Finance"
const TAB_MARKET: String = "Market"
const TAB_TRAVEL: String = "Travel"
const TAB_CHAT: String = "Messages"
const TAB_CONTACTS: String = "Contacts"
const TAB_EVENTS: String = "Events"
const TAB_REPORTS: String = "Reports"
const TABS: Array[String] = [
	TAB_CONTRACTS, TAB_SKILLS, TAB_PERKS, TAB_WORKSTATION, TAB_COMPANY, TAB_PROJECTS, TAB_STAFF,
	TAB_OFFICES, TAB_RESEARCH, TAB_RELEASES, TAB_GROUP, TAB_EXECUTIVES, TAB_FINANCE, TAB_MARKET, TAB_TRAVEL, TAB_CHAT,
	TAB_CONTACTS, TAB_EVENTS, TAB_REPORTS
]
const TAB_ICONS: Dictionary = {
	TAB_CONTRACTS: "briefcase",
	TAB_SKILLS: "brain",
	TAB_PERKS: "star",
	TAB_WORKSTATION: "desktop",
	TAB_COMPANY: "building",
	TAB_PROJECTS: "rocketship",
	TAB_STAFF: "people",
	TAB_OFFICES: "area_unassigned",
	TAB_RESEARCH: "flask",
	TAB_RELEASES: "calendar",
	TAB_GROUP: "node_graph",
	TAB_EXECUTIVES: "person",
	TAB_FINANCE: "coins",
	TAB_MARKET: "chart_line",
	TAB_TRAVEL: "metro",
	TAB_CHAT: "chat",
	TAB_CONTACTS: "person_plus",
	TAB_EVENTS: "megaphone",
	TAB_REPORTS: "pie_chart",
}
const TAB_CAPTIONS: Dictionary = {TAB_WORKSTATION: "My PC"}
const TAB_COLORS: Dictionary = {
	TAB_CONTRACTS: "#10B981",
	TAB_SKILLS: "#A78BFA",
	TAB_PERKS: "#F59E0B",
	TAB_WORKSTATION: "#94A3B8",
	TAB_COMPANY: "#8B5CF6",
	TAB_PROJECTS: "#F43F5E",
	TAB_STAFF: "#38BDF8",
	TAB_OFFICES: "#14B8A6",
	TAB_RESEARCH: "#2F9E5B",
	TAB_RELEASES: "#FB7B35",
	TAB_GROUP: "#4F46C8",
	TAB_EXECUTIVES: "#64748B",
	TAB_FINANCE: "#2563EB",
	TAB_MARKET: "#D97757",
	TAB_TRAVEL: "#3F9A63",
	TAB_CHAT: "#D946EF",
	TAB_CONTACTS: "#0EA5A0",
	TAB_EVENTS: "#EF5B5B",
	TAB_REPORTS: "#16A34A",
}
## Pages outside of the company pages that also depend on the chosen company.
const EXTRA_COMPANY_TABS: Array[String] = [TAB_FINANCE, TAB_EXECUTIVES]
const PICKER_WIDTH: float = 320.0
const PHONE_BACKDROP_COLOR: Color = Color(0.02, 0.03, 0.07, 0.28)

var _current_tab: String = TAB_CONTRACTS
## True without an open app: the home screen of the phone, or the bare desktop of a computer.
var _is_home: bool = false
## Whose conversation is open in the chat. Empty for the list of contacts.
var _contact_id: String = ""
## State of the chat when the home screen was drawn.
var _chat_revision: int = -1
var _phone: PhoneView
var _computer: ComputerView
var _access: AccessRules
var _access_session: GameSession
var _business_tabs: Dictionary = {
	TAB_CONTRACTS: ContractsTab.new(),
	TAB_COMPANY: CompanyTab.new(),
	TAB_PROJECTS: ProjectsTab.new(),
	TAB_STAFF: StaffTab.new(),
	TAB_OFFICES: OfficesTab.new(),
	TAB_RESEARCH: ResearchTab.new(),
	TAB_RELEASES: ReleasesTab.new(),
	TAB_GROUP: GroupTab.new(),
	TAB_EXECUTIVES: ExecutivesTab.new(),
	TAB_FINANCE: FinanceTab.new(),
	TAB_MARKET: MarketTab.new(),
	TAB_TRAVEL: TravelTab.new(),
	TAB_CONTACTS: ContactsTab.new(),
	TAB_EVENTS: EventsTab.new(),
	TAB_REPORTS: ReportsTab.new(),
}


func _ready() -> void:
	super()
	for tab: CompanyOsTab in _business_tabs.values():
		tab.refresh = _refresh_if_open
		tab.request_new_project = new_project_requested.emit
	(_business_tabs[TAB_TRAVEL] as TravelTab).request_travel = travel_requested.emit
	(_business_tabs[TAB_EVENTS] as EventsTab).request_travel = travel_requested.emit
	(_business_tabs[TAB_REPORTS] as ReportsTab).request_report = report_requested.emit
	(_business_tabs[TAB_CONTACTS] as ContactsTab).request_chat = _show_contact
	_phone = PhoneView.new()
	add_child(_phone)
	_phone.app_opened.connect(_select_tab)
	_phone.home_requested.connect(_show_home)
	_phone.back_requested.connect(_go_back)
	_phone.contact_opened.connect(_show_contact)
	_phone.put_away_requested.connect(close)
	_backdrop.gui_input.connect(_on_backdrop_input)
	_computer = ComputerView.new()
	add_child(_computer)
	_computer.app_opened.connect(_select_tab)
	_computer.window_closed.connect(_show_home)
	_computer.stand_up_requested.connect(close)
	# Phone and computer replace the plain window of the other panels.
	_frame.hide()


## The number on the chat app follows messages that arrive while the home screen is open.
func _process(_delta: float) -> void:
	if not visible or not _is_home or GameSession.current == null or not is_phone():
		return
	if _chat_revision != GameSession.current.story.chat.revision:
		_rebuild()


func open() -> void:
	var was_visible: bool = visible
	super()
	if is_phone() and not was_visible and is_inside_tree():
		_phone.rise()


## Leaves an app of the phone first. A computer is left at once.
func cancel() -> void:
	if is_phone() and not _is_home:
		_go_back()
	else:
		close()


func is_phone() -> bool:
	return get_access().get_station_id() == AccessRules.get_default_station_id()


static func get_caption(page_id: String) -> String:
	return str(TAB_CAPTIONS.get(page_id, page_id))


static func get_color(page_id: String) -> Color:
	return Color(str(TAB_COLORS[page_id]))


## Opens the pages of one station. The entity is the company or group the station belongs to.
func open_station(station_id: String, entity_id: String = "") -> void:
	var access: AccessRules = get_access()
	if not access.enter(station_id, entity_id):
		push_error("CompanyOs: unknown station '%s'" % station_id)
		return
	if station_id == AccessRules.STATION_OFFICE:
		GameSession.current.operations.manage_company(entity_id)
	_is_home = is_phone()
	_contact_id = ""
	open()


## Takes out the phone on its travel page.
func open_travel() -> void:
	get_access().enter(AccessRules.get_default_station_id())
	_current_tab = TAB_TRAVEL
	_is_home = false
	open()


## Takes out the phone on the conversation with a contact.
func open_chat(contact_id: String) -> void:
	get_access().enter(AccessRules.get_default_station_id())
	_contact_id = contact_id
	_current_tab = TAB_CHAT
	_is_home = false
	open()


## The rules follow the running session, so a loaded game starts on the phone again.
func get_access() -> AccessRules:
	if _access == null or _access_session != GameSession.current:
		_access_session = GameSession.current
		_access = AccessRules.new(_access_session)
	return _access


func _rebuild() -> void:
	_phone.clear()
	_computer.clear()
	var session: GameSession = GameSession.current
	var access: AccessRules = get_access()
	var pages: Array[String] = access.get_pages()
	if not pages.has(_current_tab):
		_current_tab = pages[0]
	_phone.visible = is_phone()
	_computer.visible = not is_phone()
	_backdrop.color = PHONE_BACKDROP_COLOR
	if is_phone():
		_rebuild_phone(session, access)
	else:
		_rebuild_computer(session, access)


func _rebuild_phone(session: GameSession, access: AccessRules) -> void:
	if _is_home:
		_chat_revision = session.story.chat.revision
		_phone.show_home(access, session)
		return
	if _current_tab == TAB_CHAT:
		_phone.show_chat(_contact_id, session)
		return
	var note: String = "%d points" % session.founder.perk_points if _current_tab in [TAB_SKILLS, TAB_PERKS] else ""
	var hint: String = access.get_hint(_current_tab, session.operations.company)
	var column: BoxContainer = _phone.show_app(_current_tab, note, hint, session)
	var picker: OptionButton = _create_company_picker(session, access)
	if picker != null:
		column.add_child(picker)
	var page: BoxContainer = UiFactory.box(true, 10)
	column.add_child(page)
	_build_page(page, session, access)
	NarrowLayout.fit(column, PhoneView.get_page_width())
	if not hint.is_empty():
		_lock(page)


func _rebuild_computer(session: GameSession, access: AccessRules) -> void:
	_computer.show_desktop(access, session, "" if _is_home else _current_tab)
	if _is_home:
		return
	var column: BoxContainer = _computer.add_window(_current_tab, _create_company_picker(session, access))
	var hint: String = access.get_hint(_current_tab, session.operations.company)
	if not hint.is_empty():
		UiFactory.card(column).add_child(UiFactory.label(hint, &"", true))
	_build_page(column, session, access)
	if not hint.is_empty():
		_lock(column)


func _build_page(column: BoxContainer, session: GameSession, access: AccessRules) -> void:
	match _current_tab:
		TAB_SKILLS:
			_build_skills(column, session)
		TAB_PERKS:
			_build_perks(column, session)
		TAB_WORKSTATION:
			_build_workstation(column, session)
		_:
			var tab: CompanyOsTab = _business_tabs[_current_tab] as CompanyOsTab
			tab.scope = access.get_tab_scope()
			tab.is_compact = is_phone()
			tab.build(column)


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


## Business pages belong to the company chosen here. Returns null where there is nothing to choose.
func _create_company_picker(session: GameSession, access: AccessRules) -> OptionButton:
	var depends: bool = access.is_company_page(_current_tab) or _current_tab in EXTRA_COMPANY_TABS
	if not depends or not access.shows_companies() or GameState.holding.companies.size() < 2:
		return null
	var picker: OptionButton = OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.fit_to_longest_item = false
	picker.custom_minimum_size = Vector2(PICKER_WIDTH, 0.0)
	picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for company: CompanyData in GameState.holding.companies:
		picker.add_item("%s  %s" % [company.company_name, UiFactory.money(company.cash)])
		if company == session.operations.company:
			picker.select(picker.item_count - 1)
	picker.item_selected.connect(_on_company_picked)
	return picker


func _on_company_picked(index: int) -> void:
	_select_company(GameState.holding.companies[index].company_id)


func _select_company(company_id: String) -> void:
	GameSession.current.operations.manage_company(company_id)
	_rebuild.call_deferred()


## Acting on a page can close the window, for example when a product launches.
func _refresh_if_open() -> void:
	if visible:
		_rebuild.call_deferred()


func _select_tab(tab_name: String) -> void:
	_current_tab = tab_name
	_contact_id = ""
	_is_home = false
	_rebuild()


func _show_contact(contact_id: String) -> void:
	_current_tab = TAB_CHAT
	_contact_id = contact_id
	_is_home = false
	_rebuild()


## One step back: from a conversation to the contacts, from an app to the home screen.
func _go_back() -> void:
	if _current_tab == TAB_CHAT and not _contact_id.is_empty():
		_contact_id = ""
		_rebuild()
	else:
		_show_home()


func _show_home() -> void:
	_is_home = true
	_rebuild()


## A click next to the phone puts it away.
func _on_backdrop_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and is_phone():
		close()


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


func _on_unlock_pressed(perk_id: String) -> void:
	GameSession.current.unlock_perk(perk_id)
	_rebuild()
