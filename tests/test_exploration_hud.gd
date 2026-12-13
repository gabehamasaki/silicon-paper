extends HeadlessTestCase
## The overlay of the world: what it shows, where it sits and what its buttons do.

const SCREEN: Vector2 = Vector2(1600.0, 900.0)
const LONG_TEXT: String = "A contract with a title that nobody at the naming meeting had the heart to shorten"

var _hud: ExplorationHud


func before_each() -> void:
	SimulationClock.stop()
	GameSession.end_current()
	GameSession.start_new("Test Founder", "garage_hacker", {}, 7)
	_hud = (load("res://src/ui/hud/exploration_hud.tscn") as PackedScene).instantiate() as ExplorationHud
	tree.root.add_child(_hud)
	_hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_hud.size = SCREEN
	_hud.set_location_name("Silicon Row")
	_hud.refresh()


func test_the_strip_tells_the_state_of_the_founder() -> bool:
	var founder: FounderData = GameSession.current.founder
	var bar: HudTopBar = _hud._top_bar
	founder.energy = 42.0
	founder.personal_cash = 1234.0
	_hud.refresh()
	check_equal(bar._bars[0].value, 42.0, "Energy")
	check_equal(bar._cash_label.text, "$1,234", "Cash")
	check_equal(bar._location_label.text, "Silicon Row", "Place")
	check(bar._status_label.text.begins_with("Reputation"), "Reputation on good days")
	founder.burnout_minutes_left = 90
	_hud.refresh()
	check_equal(bar._status_label.text, "BURNOUT 2h", "Burnout on bad ones")
	_close()
	return true


func test_everything_fits_on_the_screen() -> bool:
	# There is no real contract, so the next look at the game would hide the tracker again.
	_hud.set_process(false)
	_hud._contract_tracker.show()
	_hud._contract_tracker.show_job(LONG_TEXT, 50.0, "50%, 120h left")
	_found_group(5, 4)
	_hud.refresh()
	_hud._contract_tracker.show()
	_hud._fit_jobs()
	GameSession.current.founder.personal_cash = 999999999.0
	GameState.world_clock.day = 28
	GameState.world_clock.month = 12
	_hud._top_bar.show_founder(GameSession.current.founder)
	_hud._top_bar.show_time(GameState.world_clock)
	for index: int in ExplorationHud.MAX_TOASTS + 2:
		EventBus.market_alert_posted.emit(GameSession.SEVERITY_INFO, LONG_TEXT, LONG_TEXT)
	await tree.process_frame
	await tree.process_frame
	check_equal(_hud._toasts.get_child_count(), ExplorationHud.MAX_TOASTS, "Old news makes room")
	var screen: Rect2 = Rect2(Vector2.ZERO, SCREEN)
	var strip: Rect2 = _hud._top_bar.get_global_rect()
	check_equal(strip.size, Vector2(SCREEN.x, HudTopBar.HEIGHT), "The strip stays thin and as wide as the screen")
	var middle: Control = _hud._top_bar._location_label.get_parent() as Control
	check(absf(middle.get_global_rect().get_center().x - SCREEN.x * 0.5) < 20.0, "The place is in the middle")
	var others: Array[Control] = [_hud._mission_card, _hud._contract_tracker, _hud._company_list, _hud._toasts, _hud._travel_dock, _hud._phone_dock]
	for control: Control in others:
		var area: Rect2 = control.get_global_rect()
		check(screen.encloses(area), "%s is on the screen: %s" % [control.name, area])
		check(not strip.intersects(area), "%s is clear of the strip" % control.name)
	check_equal(_hud._contract_tracker.size.x, HudTracker.WIDTH, "Long names do not stretch the card")
	check_equal(_hud._company_list.size.x, HudTracker.WIDTH, "Nor the list of companies")
	check(_hud._company_list.get_global_rect().position.x > SCREEN.x * 0.5, "Projects are on the right")
	for first: int in others.size():
		for second: int in range(first + 1, others.size()):
			check(not others[first].get_global_rect().intersects(others[second].get_global_rect()), "Parts %d and %d do not overlap" % [first, second])
	_close()
	return true


func test_the_prompt_follows_the_founder_and_stays_visible() -> bool:
	_hud.get_prompt_anchor = func() -> Vector2: return Vector2(800.0, 500.0)
	_hud.set_prompt("Enter Byte & Brew")
	await tree.process_frame
	await tree.process_frame
	var bubble: Rect2 = _hud._prompt.get_global_rect()
	check(_hud._prompt.visible, "It is there")
	check(absf(bubble.get_center().x - 800.0) <= 1.0 and bubble.end.y < 500.0, "Right above the founder")
	_hud.get_prompt_anchor = func() -> Vector2: return Vector2(-300.0, -300.0)
	await tree.process_frame
	check(Rect2(0.0, HudTopBar.HEIGHT, SCREEN.x, SCREEN.y).encloses(_hud._prompt.get_global_rect()), "Never outside or under the strip")
	_hud.set_prompt("")
	check(not _hud._prompt.visible, "No text, no bubble")
	_close()
	return true


func test_the_docks_and_the_news_work() -> bool:
	var requests: Array[String] = []
	_hud.company_os_requested.connect(func() -> void: requests.append("phone"))
	_hud.travel_requested.connect(func() -> void: requests.append("travel"))
	_hud._phone_dock.pressed.emit()
	(_hud._travel_dock.get_child(0) as Button).pressed.emit()
	check_equal(requests, ["phone", "travel"] as Array[String], "Both docks ask for their window")
	check(_hud._phone_dock._picture.texture != null, "The phone has its picture")
	EventBus.market_alert_posted.emit(GameSession.SEVERITY_INFO, "Big news", "Really")
	check_equal(_hud._phone_dock._news.text, "Big news", "The phone shows the last news")
	GameSession.end_current()
	GameSession.start_new("Other Founder", "garage_hacker", {}, 8)
	_hud.refresh()
	check_equal(_hud._phone_dock._news.text, PhoneDock.QUIET_TEXT, "But not in another game")
	check_equal(_hud._toasts.get_child_count(), 0, "Nothing is left of the old one")
	_hud.set_dock_visible(false)
	check(not _hud._phone_dock.visible and not _hud._travel_dock.visible, "Docks step aside for windows")
	_close()
	return true


func test_the_prompt_finds_the_founder_in_the_real_game() -> bool:
	_close()
	var root: GameRoot = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(root)
	root.start_game("Test Founder", "garage_hacker", {})
	for frame: int in 10:
		await tree.process_frame
	var screen: Rect2 = root._hud.get_viewport_rect()
	var head: Vector2 = root._get_prompt_anchor()
	var feet: Vector2 = root._camera_controller.get_camera().unproject_position(root._player.global_position)
	check(screen.has_point(head) and head.y < feet.y, "The head is on the screen, above the feet")
	root._hud.set_prompt("Sleep")
	await tree.process_frame
	var bubble: Rect2 = root._hud._prompt.get_global_rect()
	check(absf(bubble.get_center().x - head.x) < 3.0 and bubble.end.y < head.y + 1.0, "And the bubble is above the head")
	root.free()
	return true


func test_projects_are_grouped_by_company() -> bool:
	check(not _hud._company_list.visible, "Nothing to see without a company")
	_found_group(2, 2)
	_hud.refresh()
	var first: CompanyData = GameState.holding.companies[0]
	var second: CompanyData = GameState.holding.companies[1]
	var open_card: HudCompanyCard = _hud._company_list._cards[first.company_id]
	var closed_card: HudCompanyCard = _hud._company_list._cards[second.company_id]
	check(open_card._rows_box.visible and not open_card._total_chart.visible, "The managed company shows its projects")
	check_equal(open_card._rows.size(), 2, "All of them")
	check(not closed_card._rows_box.visible and closed_card._total_chart.visible, "The others show one chart for everything")
	closed_card._header.pressed.emit()
	check(closed_card._rows_box.visible and open_card._rows_box.visible, "A click opens a second one")
	open_card._header.pressed.emit()
	_hud.refresh()
	check(not open_card._rows_box.visible, "And closes the first, which stays closed")
	first.launched_products[0].stage = ProjectData.Stage.RETIRED
	check_equal(HudCompanyCard.get_shown_projects(first).size(), 1, "What no longer sells leaves the list")
	GameState.holding.companies.erase(second)
	_hud.refresh()
	check_equal(_hud._company_list._cards.size(), 1, "So does a company that is gone")
	_close()
	return true


func test_the_chart_turns_green_when_the_project_pays_off() -> bool:
	_found_group(1, 1)
	var project: ProjectData = GameState.holding.companies[0].launched_products[0]
	project.sales_history = [100.0, 300.0, 200.0]
	project.revenue_total = 600.0
	project.spent_total = 350.0
	_hud.refresh()
	var card: HudCompanyCard = _hud._company_list._cards.values()[0]
	var row: HudProjectRow = card._rows[project.project_id]
	check_equal(
		row._chart._colors, [SalesChart.COST_COLOR, SalesChart.PROFIT_COLOR, SalesChart.PROFIT_COLOR] as Array[Color],
		"The second week pays off the costs"
	)
	check_equal(row._result.text, "+$250", "Profit")
	project.spent_total = 900.0
	_hud.refresh()
	check_equal(row._result.text, "-$300", "Loss")
	var late: ProjectData = ProjectData.new()
	late.sales_history = [50.0]
	row._chart.show_total([project, late] as Array[ProjectData])
	check_equal(row._chart._values, [100.0, 300.0, 250.0] as Array[float], "Two histories end on the same day")
	_close()
	return true


func test_the_playtest_saves_have_charts() -> bool:
	for slot_id: String in ["prepared_group", "prepared_big_tech"]:
		SaveManager.apply(SaveManager.read_slot(slot_id))
		_hud.refresh()
		await tree.process_frame
		for company: CompanyData in GameState.holding.companies:
			var card: HudCompanyCard = _hud._company_list._cards[company.company_id]
			var font: Font = card._name.get_theme_font("font")
			var text_width: float = font.get_string_size(company.company_name, HORIZONTAL_ALIGNMENT_LEFT, -1, card._name.get_theme_font_size("font_size")).x
			check(card._name.size.x >= text_width, "%s: %d px for a name of %d" % [company.company_name, card._name.size.x, text_width])
			for product: ProjectData in company.launched_products:
				check(product.sales_history.size() > 1 and product.spent_total > 0.0, "%s has a chart and costs" % product.project_name)
	_close()
	return true


func _found_group(company_count: int, products_each: int) -> void:
	for index: int in company_count:
		var company: CompanyData = CompanyData.create("test_%d" % index, LONG_TEXT, "games", 999999999.0)
		for number: int in products_each:
			var project: ProjectData = ProjectData.new()
			project.project_id = "product_%d_%d" % [index, number]
			project.project_name = LONG_TEXT
			project.stage = ProjectData.Stage.LIVE
			project.is_launched = true
			project.sales_history = [5.0, 9.0, 4.0]
			project.revenue_total = 999999999.0
			project.last_day_revenue = 99999999.0
			company.launched_products.append(project)
		GameState.holding.companies.append(company)
	GameSession.current.operations.manage_company("test_0")


func _close() -> void:
	_hud.free()
	GameSession.end_current()
