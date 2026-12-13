extends HeadlessTestCase
## The phone on the Tab key: its home screen, its apps and whether every page fits on its screen.

const SCREEN: Vector2 = Vector2(1600.0, 900.0)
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


func test_the_phone_opens_on_its_home_screen() -> bool:
	_open_phone()
	await _settle()
	check(_os._phone.visible and not _os._frame.visible, "A phone, not a window")
	var apps: Array[OsAppButton] = _find_apps()
	check_equal(apps.size(), CompanyOs.TABS.size(), "One app per page")
	var screen: Rect2 = _os._phone._screen.get_global_rect()
	check(Rect2(Vector2.ZERO, SCREEN).encloses(screen), "All of it is visible: %s" % screen)
	var home: Control = _find_home()
	check(screen.encloses(home.get_global_rect()), "The home screen fits: %s" % home.get_global_rect())
	for app: OsAppButton in apps:
		check(screen.encloses(app.get_global_rect()), "So does every app")
	apps[1].pressed.emit()
	check_equal(_os._current_tab, CompanyOs.TAB_SKILLS, "An app opens its page")
	check(_find_apps().is_empty(), "In place of the home screen")
	_os.cancel()
	check(_os.visible and _find_apps().size() == apps.size(), "Escape goes back to the home screen")
	_os.cancel()
	check(not _os.visible, "And then puts the phone away")
	_os.open_travel()
	check(_os._current_tab == CompanyOs.TAB_TRAVEL and _find_apps().is_empty(), "The travel key opens the travel app")
	_close()
	return true


func test_the_home_screen_shows_what_matters_now() -> bool:
	var session: GameSession = GameSession.current
	session.founder.perk_points = 3
	_open_phone()
	check(_has_text(_os._phone, "No contract"), "Nothing to do yet")
	check(_has_text(_os._phone, "3"), "Perk points wait to be spent")
	session.accept_contract(session.freelance.offers[0].contract_id)
	_os._show_home()
	check(_has_text(_os._phone, session.freelance.active_contract.title), "The running contract")
	_os._select_tab(CompanyOs.TAB_CONTRACTS)
	check(not _has_text(_os._phone, "Abandon"), "Contracts are only read here")
	_close()
	return true


func test_every_page_fits_on_the_phone() -> bool:
	await _check_pages("new game")
	for slot_id: String in PREPARED_SLOTS:
		SaveManager.apply(SaveManager.read_slot(slot_id))
		await _check_pages(slot_id)
	_close()
	return true


func _check_pages(game: String) -> void:
	for page_id: String in CompanyOs.TABS:
		_open_phone()
		_os._select_tab(page_id)
		await _settle()
		var screen: Rect2 = _os._phone._screen.get_global_rect()
		var scroll: ScrollContainer = _find_scroll(_os._phone)
		var column: Control = scroll.get_child(0) as Control
		check(screen.encloses(scroll.get_global_rect()), "%s, %s: the page is inside the screen" % [game, page_id])
		check(scroll.size.y > screen.size.y * 0.5, "%s, %s: most of the screen is content" % [game, page_id])
		check(
			column.get_combined_minimum_size().x <= PhoneView.get_page_width() + 0.5,
			"%s, %s: %d px wide instead of %d" % [game, page_id, roundi(column.get_combined_minimum_size().x), roundi(PhoneView.get_page_width())]
		)


func _open_phone() -> void:
	_os.open_station(AccessRules.get_default_station_id())


## The phone rises into place.
func _settle() -> void:
	_os._phone._screen.position = Vector2.ZERO
	for frame: int in 2:
		await tree.process_frame
	_os._phone._screen.position = Vector2.ZERO


func _find_apps() -> Array[OsAppButton]:
	var result: Array[OsAppButton] = []
	for node: Node in _os._phone._content.find_children("*", "BoxContainer", true, false):
		if node is OsAppButton:
			result.append(node as OsAppButton)
	return result


func _find_home() -> Control:
	for node: Node in _os._phone._content.get_children():
		if node is PhoneHome:
			return node as Control
	return null


func _find_scroll(root: Node) -> ScrollContainer:
	return root.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer


func _has_text(root: Node, text: String) -> bool:
	if (root is Label and (root as Label).text == text) or (root is Button and (root as Button).text == text):
		return true
	for child: Node in root.get_children():
		if _has_text(child, text):
			return true
	return false


func _close() -> void:
	_os.free()
	GameSession.end_current()
