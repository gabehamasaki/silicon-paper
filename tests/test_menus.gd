extends HeadlessTestCase
## The way into the game and out of it: main menu, founder creator, loading screen and pause menu.

const SLOT: String = "slot_1"
const OTHER_SLOT: String = "slot_2"
const MAX_LOADING_FRAMES: int = 100000

var _root: GameRoot


func before_each() -> void:
	SimulationClock.stop()
	GameSession.end_current()
	for slot: Dictionary in SaveManager.get_slots():
		if slot["can_delete"] and not (slot["header"] as Dictionary).is_empty():
			SaveManager.delete_slot(str(slot["slot_id"]))


func test_continue_needs_a_save() -> bool:
	check(SaveManager.get_latest_slot().is_empty(), "Prepared saves are nothing to continue")
	_open_game()
	check(_root._main_menu.visible and not _root._founder_creator.visible, "The main menu comes first")
	check(not _has_entry(_root._main_menu, MainMenu.ENTRY_CONTINUE), "Nothing to continue")
	check(_has_entry(_root._main_menu, MainMenu.ENTRY_NEW_GAME), "But a game to start")
	_root.free()
	return true


func test_continue_loads_the_newest_save() -> bool:
	_write_save(SLOT, "Old Founder", "2020-01-01 10:00:00")
	_write_save(OTHER_SLOT, "New Founder", "2021-01-01 10:00:00")
	check_equal(SaveManager.get_latest_slot()["slot_id"], OTHER_SLOT, "The newest save wins")
	_open_game()
	_press(_root._main_menu, MainMenu.ENTRY_CONTINUE)
	check(_root._loading_screen.visible, "The loading screen covers the menu")
	check(not _root._loading_screen._tip.text.is_empty(), "With a tip")
	check(GameSession.current == null, "The world is not there yet")
	_send_escape()
	check(_root._loading_screen.visible and not _root._pause_menu.visible, "Keys do nothing while loading")
	await _wait_for_loading()
	check_equal(GameState.founder.founder_name, "New Founder", "The right game runs")
	check(not _root._main_menu.visible and _root._hud.visible, "The menu is gone")
	check(not _root._is_transitioning, "And the game goes on")
	_root.free()
	return true


func test_new_game_goes_through_the_founder() -> bool:
	_open_game()
	_press(_root._main_menu, MainMenu.ENTRY_NEW_GAME)
	check(_root._founder_creator.visible and not _root._main_menu.visible, "First the founder")
	_send_escape()
	check(_root._main_menu.visible and not _root._founder_creator.visible, "Escape goes back")
	_press(_root._main_menu, MainMenu.ENTRY_NEW_GAME)
	_root._founder_creator._on_start_pressed()
	check(_root._loading_screen.visible, "Then the loading screen")
	await _wait_for_loading()
	check(GameSession.current != null and not _root._founder_creator.visible, "Then the game")
	check_equal(_root.get_place()["location_id"], DataLoader.get_section("locations", "start")["location_id"], "At the start")
	_root.free()
	return true


func test_a_broken_save_is_explained() -> bool:
	_write_save(SLOT, "Broken", "2020-01-01 10:00:00")
	var path: String = SaveManager.get_slot_path(SLOT)
	var header: String = FileAccess.get_file_as_string(path).get_slice("\n", 0)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(header)
	file.close()
	_open_game()
	_press(_root._main_menu, MainMenu.ENTRY_CONTINUE)
	await tree.process_frame
	check(not _root._loading_screen.visible and _root._main_menu.visible, "The menu stays")
	check(not _root._main_menu._message.is_empty() and _root._main_menu._is_error, "And says why")
	_root.free()
	return true


func test_escape_pauses_and_resumes() -> bool:
	_open_game()
	_root.load_game(SaveManager.read_slot("prepared_group"))
	var pause: PauseMenu = _root._pause_menu
	_send_escape()
	check(pause.visible, "Escape pauses")
	_root._process(0.0)
	check(not SimulationClock.is_running, "Time stands still")
	_press(pause, MenuScreen.PAGE_SETTINGS)
	check_equal(pause.get_page_id(), MenuScreen.PAGE_SETTINGS, "Settings open next to the menu")
	_send_escape()
	check(pause.visible and pause.get_page_id() == MenuScreen.PAGE_NONE, "Escape closes the page first")
	_send_escape()
	check(not pause.visible, "And then the menu")
	_send_escape()
	_press(pause, PauseMenu.ENTRY_RESUME)
	check(not pause.visible, "Resume does the same")
	_root.free()
	return true


func test_leaving_asks_first() -> bool:
	_open_game()
	_root.load_game(SaveManager.read_slot("prepared_group"))
	var pause: PauseMenu = _root._pause_menu
	_root._pause_menu.main_menu_requested.disconnect(_root._on_main_menu_requested)
	var requests: Array[bool] = []
	pause.main_menu_requested.connect(func() -> void: requests.append(true))
	pause.open()
	_press(pause, PauseMenu.PAGE_LEAVE)
	check(requests.is_empty(), "The entry only asks")
	_press_button(pause, "Save first")
	check_equal(pause.get_page_id(), MenuScreen.PAGE_SAVE, "Saving is one click away")
	_press_button(pause, "Save")
	await tree.process_frame
	check(not SaveManager.read_slot(SLOT).is_empty(), "The first slot is written")
	_press(pause, PauseMenu.PAGE_LEAVE)
	_press_button(pause, "Leave without saving")
	check_equal(requests.size(), 1, "The second step leaves")
	_root.free()
	return true


func test_pages_fit_the_screen() -> bool:
	_write_save(SLOT, "Somebody With A Long Name", "2020-01-01 10:00:00")
	_open_game()
	for page_id: String in [MenuScreen.PAGE_NONE, MenuScreen.PAGE_LOAD, MenuScreen.PAGE_SETTINGS]:
		await _check_layout(_root._main_menu, page_id)
	_root.load_game(SaveManager.read_slot("prepared_big_tech"))
	_root._pause_menu.open()
	for page_id: String in [
		MenuScreen.PAGE_NONE, MenuScreen.PAGE_SAVE, MenuScreen.PAGE_LOAD, MenuScreen.PAGE_SETTINGS, PauseMenu.PAGE_LEAVE,
		PauseMenu.PAGE_QUIT
	]:
		await _check_layout(_root._pause_menu, page_id)
	_root.free()
	return true


func _check_layout(menu: MenuScreen, page_id: String) -> void:
	menu.open_page(page_id)
	await tree.process_frame
	await tree.process_frame
	var screen: Rect2 = menu.get_global_rect().grow(1.0)
	check(screen.size.x > 100.0, "The menu covers the screen")
	for part: Control in [menu._navigation, menu._page_panel] as Array[Control]:
		check(not part.visible or screen.encloses(part.get_global_rect()), "%s '%s': %s in %s" % [menu.name, page_id, part.get_global_rect(), screen])
	var content: Vector2 = menu._navigation.get_combined_minimum_size()
	check(content.y <= menu._navigation.size.y + 1.0, "%s '%s': all entries fit" % [menu.name, page_id])
	check(menu.get_viewport().gui_get_focus_owner() in menu._entry_buttons.values(), "%s '%s': the keyboard has an entry" % [menu.name, page_id])


func _open_game() -> void:
	_root = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(_root)


func _has_entry(menu: MenuScreen, entry_id: String) -> bool:
	return menu._entry_buttons.has(entry_id)


func _press(menu: MenuScreen, entry_id: String) -> void:
	(menu._entry_buttons[entry_id] as Button).pressed.emit()


func _press_button(menu: MenuScreen, text: String) -> void:
	for button: Node in menu._body.find_children("*", "Button", true, false):
		if (button as Button).text == text:
			(button as Button).pressed.emit()
			return
	check(false, "There is a button '%s'" % text)


func _send_escape() -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	_root._input(event)


func _wait_for_loading() -> void:
	for _frame: int in MAX_LOADING_FRAMES:
		if not _root._loading_screen.visible:
			break
		await tree.process_frame
	await tree.process_frame
	check(not _root._loading_screen.visible, "Loading ends")


## Writes a small game and dates it by hand, because the clock of a test only knows today.
func _write_save(slot_id: String, founder_name: String, saved_at: String) -> void:
	GameSession.start_new(founder_name, "garage_hacker", {}, 1)
	SaveManager.save_game(slot_id, {
		"location_id": "interior_apartment", "building_id": "", "floor_index": -1, "position": Vector3.ZERO
	})
	GameSession.end_current()
	var path: String = SaveManager.get_slot_path(slot_id)
	var content: String = FileAccess.get_file_as_string(path)
	var header: Dictionary = JSON.parse_string(content.get_slice("\n", 0))
	header["saved_at"] = saved_at
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(header) + "\n" + content.get_slice("\n", 1))
	file.close()
