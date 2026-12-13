extends HeadlessTestCase
## The desktop on every screen the founder sits at: its window, its apps and whether every page fits.

const SCREEN: Vector2 = Vector2(1600.0, 900.0)
const WIDE_SCREEN: Vector2 = Vector2(2100.0, 900.0)
const PREPARED_SLOTS: Array[String] = ["prepared_group", "prepared_big_tech"]

var _os: CompanyOs


func before_each() -> void:
	SimulationClock.stop()
	GameSession.end_current()
	GameSession.start_new("Test Founder", "garage_hacker", {}, 7)
	_os = (load("res://src/ui/company_os/company_os.tscn") as PackedScene).instantiate() as CompanyOs
	tree.root.add_child(_os)
	_os.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_os.size = SCREEN


func test_the_monitor_covers_the_world() -> bool:
	for size: Vector2 in [SCREEN, WIDE_SCREEN]:
		_os.size = size
		_os.open_station(AccessRules.STATION_COMPUTER)
		await tree.process_frame
		var screen: Rect2 = Rect2(Vector2.ZERO, size)
		check(_os._computer.visible and not _os._phone.visible and not _os._frame.visible, "A computer, not a phone")
		check(_os._computer.get_global_rect().is_equal_approx(screen), "The room fills the screen")
		check(screen.encloses(_os._computer._screen.get_global_rect()), "The monitor is fully visible")
		var room: Control = _os._computer._monitor.get_child(0) as Control
		check(room.get_global_rect().encloses(screen), "Nothing of the world shows around the room")
	_os.open_station(AccessRules.get_default_station_id())
	check(_os._phone.visible and not _os._computer.visible, "And the phone comes back")
	_close()
	return true


func test_apps_open_and_close_windows() -> bool:
	_os.open_station(AccessRules.STATION_COMPUTER)
	var apps: Array[OsAppButton] = _find_apps()
	check_equal(apps.size(), _os.get_access().get_pages().size(), "One app per page of the station")
	check(not _find_scrolls().is_empty(), "A computer starts with an open window")
	apps[1].pressed.emit()
	check_equal(_os._current_tab, _os.get_access().get_pages()[1], "An app opens its page")
	_os._computer.window_closed.emit()
	check(_os.visible and _find_scrolls().is_empty(), "Closing the window leaves the desktop")
	_find_apps()[0].pressed.emit()
	check(not _find_scrolls().is_empty(), "From where an app opens again")
	_os.cancel()
	check(not _os.visible, "Escape stands up")
	_close()
	return true


func test_contracts_are_chosen_in_the_table() -> bool:
	var session: GameSession = GameSession.current
	_os.open_station(AccessRules.STATION_COMPUTER)
	_os._select_tab(CompanyOs.TAB_CONTRACTS)
	var offers: Array[FreelanceContract] = session.freelance.offers
	check_equal(_find_rows().size(), offers.size(), "One row per offer")
	check(_has_text(_os._computer, offers[0].description), "The first offer is open")
	check(not _has_text(_os._computer, offers[1].description), "Only one is")
	var wanted: FreelanceContract = offers[1]
	_find_rows()[1].pressed.emit()
	await tree.process_frame
	check(_has_text(_os._computer, wanted.description), "A click on a row opens its offer")
	_find_button("Accept").pressed.emit()
	await tree.process_frame
	check_equal(session.freelance.active_contract, wanted, "Accept takes the offer on the card")
	check(_find_button("Accept").disabled, "One contract at a time")
	_find_button("Abandon").pressed.emit()
	await tree.process_frame
	check(session.freelance.active_contract == null, "It can be given back")
	offers.clear()
	_os._rebuild()
	check(_find_rows().is_empty() and _find_button("Accept") == null, "An empty board still opens")
	_close()
	return true


func test_every_page_fits_into_the_window() -> bool:
	await _check_pages("new game")
	for slot_id: String in PREPARED_SLOTS:
		SaveManager.apply(SaveManager.read_slot(slot_id))
		await _check_pages(slot_id)
	_close()
	return true


func test_the_company_is_chosen_in_the_title_bar() -> bool:
	SaveManager.apply(SaveManager.read_slot(PREPARED_SLOTS[0]))
	var companies: Array[CompanyData] = GameState.holding.companies
	_os.open_station(AccessRules.STATION_COMPUTER)
	_os._select_tab(CompanyOs.TAB_STAFF)
	var pickers: Array[Node] = _os._computer.find_children("*", "OptionButton", true, false)
	check(not pickers.is_empty(), "Staff belongs to one company")
	(pickers[0] as OptionButton).item_selected.emit(1)
	await tree.process_frame
	check_equal(GameSession.current.operations.company, companies[1], "The choice changes the company")
	_os._select_tab(CompanyOs.TAB_CONTRACTS)
	check(_os._computer.find_children("*", "OptionButton", true, false).is_empty(), "Contracts are personal")
	_close()
	return true


func _check_pages(game: String) -> void:
	for station_id: String in AccessRules.get_station_ids():
		if station_id == AccessRules.get_default_station_id():
			continue
		_os.open_station(station_id, _get_entity_id(station_id))
		for page_id: String in _os.get_access().get_pages():
			_os._select_tab(page_id)
			for frame: int in 2:
				await tree.process_frame
			var text: String = "%s, %s, %s" % [game, station_id, page_id]
			var screen: Rect2 = _os._computer._screen.get_global_rect()
			var scroll: ScrollContainer = _find_scrolls()[0]
			var area: Rect2 = scroll.get_global_rect()
			check(screen.encloses(area), "%s: the page is inside the screen: %s" % [text, area])
			check(area.size.y > ComputerView.WINDOW_RECT.size.y * 0.8, "%s: the window is mostly content" % text)
			var width: float = (scroll.get_child(0) as Control).get_combined_minimum_size().x
			check(width <= area.size.x + 0.5, "%s: %d px wide instead of %d" % [text, roundi(width), roundi(area.size.x)])
			for app: OsAppButton in _find_apps():
				check(screen.encloses(app.get_global_rect()), "%s: every app is visible" % text)
				check(app.get_global_rect().end.y < area.position.y, "%s: above the window" % text)


func _get_entity_id(station_id: String) -> String:
	var companies: Array[CompanyData] = GameState.holding.companies
	return companies[0].company_id if station_id == AccessRules.STATION_OFFICE and not companies.is_empty() else ""


func _find_apps() -> Array[OsAppButton]:
	var result: Array[OsAppButton] = []
	for node: Node in _os._computer.find_children("*", "BoxContainer", true, false):
		if node is OsAppButton:
			result.append(node as OsAppButton)
	return result


## Lists of drop-down fields also scroll, but live in their own viewport.
func _find_scrolls() -> Array[ScrollContainer]:
	var result: Array[ScrollContainer] = []
	for node: Node in _os._computer.find_children("*", "ScrollContainer", true, false):
		if node.get_viewport() == _os.get_viewport():
			result.append(node as ScrollContainer)
	return result


func _find_rows() -> Array[Button]:
	var result: Array[Button] = []
	for node: Node in _os._computer.find_children("*", "Button", true, false):
		if (node as Button).theme_type_variation == &"DeskRowButton":
			result.append(node as Button)
	return result


func _find_button(text: String) -> Button:
	for node: Node in _os._computer.find_children("*", "Button", true, false):
		if (node as Button).text == text:
			return node as Button
	return null


func _has_text(root: Node, text: String) -> bool:
	for node: Node in root.find_children("*", "Label", true, false):
		if (node as Label).text == text:
			return true
	return false


func _close() -> void:
	_os.free()
	GameSession.end_current()
