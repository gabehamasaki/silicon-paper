extends HeadlessTestCase
## The chat on the phone, the mission on every screen and the notices about new messages.

const SCREEN: Vector2 = Vector2(1600.0, 900.0)
const TUTOR: String = "uncle_sam"
const LONG_WORDS: String = "A message that somebody wrote on a long train ride, without a signal and without any mercy, about everything that happened since breakfast."
const FRAMES_TO_SETTLE: int = 6

var _session: GameSession
var _os: CompanyOs


func before_each() -> void:
	SimulationClock.stop()
	GameSession.end_current()
	_session = GameSession.start_new("Test Founder With A Long Name", "garage_hacker", {}, 7)


func test_the_chat_app_shows_contacts_and_unread_messages() -> bool:
	_open_phone()
	_meet_everybody()
	await _settle()
	var app: OsAppButton = _find_app(CompanyOs.TAB_CHAT)
	check(_has_text(app, str(_session.story.chat.get_total_unread())), "The app counts unread messages")
	_session.story.chat.post("bea_brewster", ChatEngine.KIND_IN, LONG_WORDS, 1)
	await tree.process_frame
	app = _find_app(CompanyOs.TAB_CHAT)
	check(_has_text(app, str(_session.story.chat.get_total_unread())), "And follows while the phone is out")
	app.pressed.emit()
	await _settle()
	var view: ChatView = _find_view()
	check_equal(view._column.get_child_count(), _session.story.chat.get_all_contacts().size(), "One row per contact")
	check(_has_text(view, "Bea Brewster") and _has_text(view, "Uncle Sam"), "With their names")
	_check_fits(view, "contacts")
	_os.cancel()
	check(_os._is_home, "Escape goes to the home screen")
	_close()
	return true


func test_a_conversation_can_be_read_and_answered() -> bool:
	_open_phone()
	_os.open_chat(TUTOR)
	await _settle()
	var view: ChatView = _find_view()
	check_equal(_session.story.chat.get_unread(TUTOR), 0, "Opening it means reading it")
	check_equal(view._replies.get_child_count(), 2, "Both answers are there")
	_check_fits(view, "first conversation")
	check(_is_at_end(view), "It opens at the newest message")
	(view._replies.get_child(0) as Button).pressed.emit()
	await _settle()
	view = _find_view()
	check(_has_text(view, "Please do."), "The answer is in the conversation")
	check_equal(view._replies.get_child_count(), 1, "The menu is folded")
	(view._replies.get_child(0) as Button).pressed.emit()
	await _settle()
	check(view._replies.get_child_count() > 3, "And opens with a click")
	_check_fits(view, "menu")
	_os.cancel()
	check(_os.visible and not _os._is_home and _os._contact_id.is_empty(), "Escape goes back to the contacts")
	_os.cancel()
	_os.cancel()
	check(not _os.visible, "And then out")
	_close()
	return true


func test_every_text_of_the_writer_fits() -> bool:
	_open_phone()
	_meet_everybody()
	var chat: ChatEngine = _session.story.chat
	for contact: Dictionary in chat.get_all_contacts():
		var contact_id: String = contact["contact_id"]
		for conversation: Dictionary in chat.get_conversations(contact_id):
			_session.story._start_conversation(contact_id, str(conversation["conversation_id"]))
			for node_id: String in conversation["nodes"]:
				_session.story._post_messages(contact_id, conversation["nodes"][node_id].get("messages", []))
				for choice: Dictionary in conversation["nodes"][node_id].get("choices", []):
					chat.post(contact_id, ChatEngine.KIND_OUT, str(choice["text"]), 2)
		chat.post(contact_id, ChatEngine.KIND_IN, "W".repeat(120), 3)
		_os.open_chat(contact_id)
		await _settle()
		_check_fits(_find_view(), contact_id)
	for mission: Dictionary in _session.story.missions.get_missions():
		_session.story.missions.current_id = mission["mission_id"]
		chat.threads[TUTOR]["messages"] = []
		chat.post(TUTOR, ChatEngine.KIND_MISSION, str(mission["mission_id"]), 3)
		_os.open_chat(TUTOR)
		await _settle()
		_check_fits(_find_view(), str(mission["mission_id"]))
		var card: Control = _find_view()._column.get_child(1) as Control
		check(card.size.y < PhoneView.SCREEN_SIZE.y * 0.7, "%s: the card is %d px high" % [mission["mission_id"], card.size.y])
	_close()
	return true


func test_new_messages_show_up_in_an_open_conversation() -> bool:
	_open_phone()
	_os.open_chat(TUTOR)
	await _settle()
	_session.accept_contract(_session.freelance.offers[0].contract_id)
	_session.story.update()
	await tree.process_frame
	check(_has_text(_find_view(), "Complete"), "The card of the mission turns green at once")
	check_equal(_session.story.chat.get_unread(TUTOR), 0, "What is on the screen is read")
	check(_session.story.chat.take_news().is_empty(), "And needs no notice")
	for index: int in ChatView.MESSAGES_SHOWN + 5:
		_session.story.chat.post(TUTOR, ChatEngine.KIND_IN, "Message %d" % index, 1)
	await _settle()
	var view: ChatView = _find_view()
	check(_is_at_end(view), "The newest message is in view")
	var earlier: Button = view._column.get_child(0) as Button
	check(earlier != null, "Older ones wait behind a button")
	var shown: int = view._column.get_child_count()
	earlier.pressed.emit()
	await _settle()
	check(view._column.get_child_count() > shown, "Which shows them")
	_close()
	return true


func test_no_picture_is_missing() -> bool:
	for art_id: String in ChatArt.MARGINS:
		var style: StyleBoxTexture = ChatArt.style(art_id, Vector4.ZERO)
		check(style.texture != null, "%s has a picture" % art_id)
		if style.texture != null:
			var size: Vector2 = style.texture.get_size()
			check(style.get_texture_margin(SIDE_LEFT) + style.get_texture_margin(SIDE_RIGHT) < size.x, "%s can be stretched sideways" % art_id)
			check(style.get_texture_margin(SIDE_TOP) + style.get_texture_margin(SIDE_BOTTOM) < size.y, "%s can be stretched upwards" % art_id)
	check(GameArt.has(GameArt.UI, PhoneView.CHAT_PATTERN_ID), "So has the background")
	for contact: Dictionary in _session.story.chat.get_all_contacts():
		var photo: Control = ChatArt.photo(contact, 48.0)
		check(not photo is TextureRect or (photo as TextureRect).texture != null, "And the photo of %s" % contact["name"])
		photo.free()
	GameSession.end_current()
	return true


func test_the_mission_is_on_every_screen() -> bool:
	var root: GameRoot = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(root)
	root.start_game("Test Founder", "garage_hacker", {})
	_session = GameSession.current
	root._is_transitioning = false
	await _wait(0.3)
	var hud: ExplorationHud = root._hud
	var title: String = _session.story.missions.get_current()["title"]
	check(hud._mission_card.is_visible_in_tree() and _has_text(hud._mission_card, title), "In the world, with the phone away")
	check(hud._toasts.get_child_count() >= 1, "The first message is announced")
	check(hud._phone_dock._badge_place.get_child_count() == 1, "The phone counts it")
	hud._mission_card.pressed.emit()
	check(root._company_os.visible and root._company_os._contact_id == TUTOR, "A click opens the conversation")
	await _wait(0.2)
	check(_has_text(root._company_os._phone._mission, title), "The phone shows the mission beside it")
	check_equal(hud._phone_dock._badge_place.get_child_count(), 0, "And nothing is unread anymore")
	root._company_os.close()
	root._company_os.open_station(AccessRules.STATION_COMPUTER)
	await _wait(0.2)
	var strip: MissionCard = root._company_os._computer._mission
	check(strip.is_visible_in_tree() and _has_text(strip, title), "A computer shows it too")
	check(not SimulationClock.is_running, "The clock rests")
	_session.accept_contract(_session.freelance.offers[0].contract_id)
	await _wait(0.3)
	var next_title: String = _session.story.missions.get_current()["title"]
	check(next_title != title and _has_text(strip, next_title), "A step done at the computer counts at once")
	root._company_os.close()
	_session.story.set_help(false)
	await _wait(0.3)
	check(not hud._mission_card.visible, "Without help there is no mission")
	root.free()
	return true


func test_the_mission_strip_fits_below_the_monitor() -> bool:
	_open_phone()
	_os.open_station(AccessRules.STATION_COMPUTER)
	var computer: ComputerView = _os._computer
	for mission: Dictionary in _session.story.missions.get_missions():
		_session.story.missions.current_id = mission["mission_id"]
		for step: Dictionary in mission["steps"]:
			await _settle()
			var strip: Rect2 = computer._mission.get_global_rect()
			check(Rect2(Vector2.ZERO, SCREEN).encloses(strip), "%s: the strip is on the screen: %s" % [step["step_id"], strip])
			check(strip.position.y > ComputerView.SCREEN_RECT.end.y, "Below the monitor")
			check(strip.end.x <= (ComputerView.CUPS["espresso"] as Vector2).x, "And left of the cup")
			var label: Label = computer._mission._step
			check(
				label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x,
				"%s, %s: the whole step fits in one line" % [mission["mission_id"], step["step_id"]]
			)
			_session.story.missions.done_steps.append(str(step["step_id"]))
		_session.story.missions.done_steps.clear()
	_close()
	return true


func test_notices_stay_small_and_open_the_chat() -> bool:
	var hud: ExplorationHud = (load("res://src/ui/hud/exploration_hud.tscn") as PackedScene).instantiate() as ExplorationHud
	tree.root.add_child(hud)
	hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hud.size = SCREEN
	hud.refresh()
	var opened: Array[String] = []
	hud.chat_requested.connect(opened.append)
	var contacts: Array[Dictionary] = _session.story.chat.get_all_contacts()
	hud.show_message(contacts[0], "One")
	hud.show_message(contacts[0], LONG_WORDS)
	check_equal(hud._toasts.get_child_count(), 1, "A contact never has two notices")
	for contact: Dictionary in contacts:
		hud.show_message(contact, LONG_WORDS)
	await tree.process_frame
	await tree.process_frame
	check_equal(hud._toasts.get_child_count(), ExplorationHud.MAX_TOASTS, "Old ones make room")
	var area: Rect2 = hud._toasts.get_global_rect()
	check(Rect2(Vector2.ZERO, SCREEN).encloses(area), "They are on the screen: %s" % area)
	check(not area.intersects(hud._travel_dock.get_global_rect()), "And clear of the travel key")
	var notice: Node = hud._toasts.get_child(-1)
	(notice.get_child(-1) as Button).pressed.emit()
	check_equal(opened, [str(contacts[-1]["contact_id"])] as Array[String], "A click opens the conversation")
	hud.free()
	GameSession.end_current()
	return true


# --- Helpers -----------------------------------------------------------------------------------


func _open_phone() -> void:
	_os = (load("res://src/ui/company_os/company_os.tscn") as PackedScene).instantiate() as CompanyOs
	tree.root.add_child(_os)
	_os.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_os.size = SCREEN
	_os.open_station(AccessRules.get_default_station_id())


func _meet_everybody() -> void:
	for contact: Dictionary in _session.story.chat.get_all_contacts():
		_session.story.chat.add_contact(str(contact["contact_id"]), 1)


func _settle() -> void:
	for frame: int in FRAMES_TO_SETTLE:
		_os._phone._screen.position = Vector2.ZERO
		await tree.process_frame


func _wait(seconds: float) -> void:
	await tree.create_timer(seconds).timeout


func _find_app(page_id: String) -> OsAppButton:
	for node: Node in _os._phone._content.find_children("*", "BoxContainer", true, false):
		if node is OsAppButton and _has_text(node, CompanyOs.get_caption(page_id)):
			return node as OsAppButton
	return null


func _find_view() -> ChatView:
	for node: Node in _os._phone._content.get_children():
		if node is ChatView:
			return node as ChatView
	return null


func _is_at_end(view: ChatView) -> bool:
	var bar: VScrollBar = view._scroll.get_v_scroll_bar()
	return bar.value + bar.page >= bar.max_value - 1.0


func _check_fits(view: ChatView, place: String) -> void:
	var screen: Rect2 = _os._phone._screen.get_global_rect()
	check(screen.encloses(view.get_global_rect()), "%s: inside the phone: %s" % [place, view.get_global_rect()])
	check(
		view._column.get_combined_minimum_size().x <= PhoneView.get_page_width() + 0.5,
		"%s: %d px wide" % [place, roundi(view._column.get_combined_minimum_size().x)]
	)
	check(view._scroll.size.y > screen.size.y * 0.4, "%s: room to read, %d px" % [place, roundi(view._scroll.size.y)])
	if view._replies.visible:
		check(screen.encloses(view._replies.get_global_rect()), "%s: every reply can be pressed" % place)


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
