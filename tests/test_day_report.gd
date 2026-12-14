extends HeadlessTestCase
## Products sell by the hour, the chart follows, and every midnight closes the books of a day. The 24
## hours, the chart, the report and the cash always tell the same story.

const LOFT: String = "bldg_starter_loft"
const MINUTES_PER_HOUR: int = 60
const MINUTES_PER_DAY: int = 1440
const HOURS_PER_DAY: int = 24

var _session: GameSession
var _ops: CompanyOperations


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 1)
	_session.founder.personal_cash = 1000000.0
	_ops = _session.operations


func test_the_hours_of_a_day_add_up_to_the_old_day() -> bool:
	var weights: Array = DataLoader.get_section("project_rules", "sales_day")["hour_weights"]
	check_equal(weights.size(), HOURS_PER_DAY, "Every hour has a weight")
	for from_hour: int in [0, 15, 23]:
		var game: ProjectData = _launch("games")
		var rules: Dictionary = _ops.projects.get_vertical_rules("games")
		var units: float = game.remaining_units * (1.0 - float(rules["daily_sales_decay"])) * 1.5
		for hour: int in range(from_hour, HOURS_PER_DAY):
			_ops.projects.sell_hour(game, hour, 1.5, 1.2)
		check(is_equal_approx(game.units_sold, units), "From %d:00 a game sells %s, not %s" % [from_hour, units, game.units_sold])
		check(is_equal_approx(game.sales_today, game.revenue_total), "And today is all of it")
		var service: ProjectData = _launch("saas")
		for hour: int in range(from_hour, HOURS_PER_DAY):
			_ops.projects.sell_hour(service, hour, 1.5, 1.2)
		check(service.subscribers > 0.0, "The service has customers")
		check(
			is_equal_approx(service.revenue_total, service.subscribers * service.price / 30.0 * 1.2),
			"From %d:00 a service earns a day of its price" % from_hour
		)
	return true


func test_the_first_hour_already_shows_money() -> bool:
	var project: ProjectData = _launch_in_company("games")
	var company: CompanyData = _ops.company
	check_equal(_get_scale(project), SalesHistory.SCALE_HOUR, "A new product shows hours")
	var cash: float = company.cash
	SimulationClock.advance_minutes(MINUTES_PER_HOUR)
	check(project.sales_today > 0.0, "One hour later it sold something")
	check(is_equal_approx(company.cash - cash, project.sales_today), "And the company has the money")
	check_equal(project.hourly_sales, [project.sales_today] as Array[float], "And the chart a column")
	SimulationClock.advance_minutes(MINUTES_PER_HOUR)
	check_equal(project.hourly_sales.size(), 2, "The next hour is the next column")
	return true


func test_the_chart_moves_on_to_days_and_weeks() -> bool:
	var project: ProjectData = _launch_in_company("saas")
	var expected: Dictionary = {1: "hour", 2: "hour", 3: "day", 27: "day", 28: "week", 40: "week"}
	var to_midnight: int = MINUTES_PER_DAY - GameState.world_clock.hour * MINUTES_PER_HOUR - GameState.world_clock.minute
	SimulationClock.advance_minutes(to_midnight)
	for day: int in range(1, 41):
		if expected.has(day):
			check_equal(_get_scale(project), expected[day], "After %d days" % day)
			SimulationClock.advance_minutes(5 * MINUTES_PER_HOUR)
			check_equal(_get_scale(project), expected[day], "And in the morning after %d days" % day)
			SimulationClock.advance_minutes(MINUTES_PER_DAY - 5 * MINUTES_PER_HOUR)
		else:
			SimulationClock.advance_minutes(MINUTES_PER_DAY)
		if day == 2:
			check(project.hourly_sales.size() <= HOURS_PER_DAY, "A day of hours is kept")
			check(is_equal_approx(_sum(project.daily_sales), project.revenue_total), "The days add up to everything")
			check(is_equal_approx(_sum(project.daily_costs), _sum(project.cost_history)), "So do the costs")
		check(is_equal_approx(_sum(project.sales_history), project.revenue_total), "The weeks add up to everything")
	check(project.hourly_sales.is_empty(), "Old products forget their hours")
	return true


func test_old_histories_stay_in_weeks() -> bool:
	var project: ProjectData = _launch_in_company("games")
	project.sales_history = [700.0, 300.0]
	project.sales_period_days = 3
	project.revenue_total = 1000.0
	SimulationClock.advance_minutes(MINUTES_PER_HOUR)
	check_equal(_get_scale(project), SalesHistory.SCALE_WEEK, "Days nobody wrote down are not hidden")
	check_equal(project.sales_history.slice(0, 1), [700.0] as Array[float], "The old weeks stay")
	check_equal(_ops.projects.sales.get_costs(project, SalesHistory.SCALE_WEEK).size(), 2, "Costs line up")
	var chart: SalesChart = SalesChart.new(Vector2(150.0, 30.0))
	chart.show_project(project)
	check_equal(chart._values.size(), 2, "And the chart shows them")
	chart.free()
	return true


func test_report_chart_and_cash_agree() -> bool:
	var project: ProjectData = _launch_in_company("saas")
	var company: CompanyData = _ops.company
	_advance_to_midnight()
	var cash: float = company.cash
	var personal_cash: float = _session.founder.personal_cash
	SimulationClock.advance_minutes(MINUTES_PER_DAY - MINUTES_PER_HOUR)
	var running: Dictionary = _session.reports.get_running()
	check(is_equal_approx(_get_product(running, project)["sales"], project.sales_today), "Today can be read before it ends")
	SimulationClock.advance_minutes(MINUTES_PER_HOUR)
	var report: Dictionary = _session.reports.reports[-1]
	check_equal(report["day_number"], _session.get_day_number() - 1, "The report of the day that ended")
	check_equal(int((report["date"] as Dictionary)["day"]), GameState.world_clock.day - 1, "With its date")
	var entity: Dictionary = _get_entity(report, company.company_id)
	var product: Dictionary = _get_product(report, project)
	check(is_equal_approx(product["sales"], _sum(project.hourly_sales)), "24 columns are the sales of the report")
	check(is_equal_approx(product["cost"], _sum(project.hourly_costs)), "And its costs")
	check(is_equal_approx(product["sales"], project.daily_sales[-1]), "And the column of the day")
	check(is_equal_approx(product["sales"], float(entity["movements"]["product_income"])), "And the income of the company")
	check(is_equal_approx(_session.reports.get_cash_change(entity), company.cash - cash), "The cash is complete")
	check(is_equal_approx(entity["cash"], company.cash), "And current")
	var own: Dictionary = _get_entity(report, GameSession.FOUNDER_ENTITY_ID)
	check(is_equal_approx(_session.reports.get_cash_change(own), _session.founder.personal_cash - personal_cash), "Personal money is apart")
	check_equal(project.sales_today, 0.0, "A new day begins")
	check(is_equal_approx(project.last_day_revenue, product["sales"]), "The old one is yesterday")
	return true


func test_every_day_carries_its_part_of_the_bills() -> bool:
	_ops.found_company("Studio", "games", 100000.0)
	_ops.rent_floor(LOFT, 0)
	var company: CompanyData = _ops.company
	var rent: float = _ops.real_estate.get_monthly_rent(LOFT)
	_advance_to_midnight()
	var first: Dictionary = _get_entity(_session.reports.reports[-1], company.company_id)
	check(is_equal_approx(_session.reports.get_transfers(first), 100000.0), "The investment is no profit")
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	var common: Dictionary = _get_entity(_session.reports.reports[-1], company.company_id)
	check(is_zero_approx(_session.reports.get_cash_change(common)), "Nothing is paid on a common day")
	check(is_equal_approx(_session.reports.get_result(common), -_ops.get_monthly_costs() / 30.0), "But it still costs something")
	check(_session.reports.get_business_result(_session.reports.reports[-1]) < 0.0, "So the day is a loss")
	var total: float = 0.0
	while GameState.world_clock.month == 1:
		SimulationClock.advance_minutes(MINUTES_PER_DAY)
	var last: Dictionary = _get_entity(_session.reports.reports[-1], company.company_id)
	check_equal(int(_session.reports.reports[-1]["date"]["day"]), 30, "The bills belong to the last day of the month")
	check(is_equal_approx(_session.reports.get_monthly_paid(last), -_ops.get_monthly_costs()), "Which really pays them")
	check(is_equal_approx(_session.reports.get_result(last), _session.reports.get_result(common)), "Without looking worse than the others")
	for report: Dictionary in _session.reports.reports.slice(1):
		total += float(_get_entity(report, company.company_id)["bills"]["rent"])
	check(is_equal_approx(total, -rent * 29.0 / 30.0), "The parts add up")
	return true


func test_thirty_days_become_one_report() -> bool:
	_launch_in_company("saas")
	_advance_to_midnight()
	_session.reports.mark_seen()
	var company: CompanyData = _ops.company
	var cash: float = company.cash
	var revenue: float = company.launched_products[0].revenue_total
	SimulationClock.advance_minutes(30 * MINUTES_PER_DAY)
	var days: Array[Dictionary] = _session.reports.get_unseen()
	check_equal(days.size(), 30, "Every day was written down")
	var merged: Dictionary = DayReportEngine.merge(days)
	check_equal(DayReportEngine.get_day_count(merged), 30, "As one report")
	var entity: Dictionary = _get_entity(merged, company.company_id)
	check(is_equal_approx(_session.reports.get_cash_change(entity), company.cash - cash), "With all the cash")
	check(is_equal_approx(entity["products"][0]["sales"], company.launched_products[0].revenue_total - revenue), "And all the sales")
	check_equal(float(days[0]["entities"][0]["movements"]["living_costs"]), -45.0, "The single days are untouched")
	SimulationClock.advance_minutes(10 * MINUTES_PER_DAY)
	check_equal(_session.reports.reports.size(), int(DataLoader.get_catalog("day_report")["days_kept"]), "Old days are forgotten")
	return true


func test_the_books_survive_a_save() -> bool:
	_launch_in_company("saas")
	SimulationClock.advance_minutes(2 * MINUTES_PER_DAY + 7 * MINUTES_PER_HOUR)
	var state: Dictionary = _session.capture_state()
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	var expected: String = str(_session.reports.reports[-1])
	GameSession.restore_state(state)
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	check_equal(str(GameSession.current.reports.reports[-1]), expected, "The loaded day ends the same")
	SaveManager.apply(SaveManager.read_slot("prepared_group"))
	var reports: DayReportEngine = GameSession.current.reports
	check(not reports.has_unseen(), "Old saves have nothing to tell yet")
	_advance_to_midnight()
	check(reports.reports[-1]["is_partial"], "Their first day is not complete")
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	check(not reports.reports[-1]["is_partial"], "The second one is")
	return true


func test_a_closed_company_still_has_a_last_day() -> bool:
	_ops.found_company("Short Story", "games", 1000.0)
	_ops.close_company(_ops.company)
	_advance_to_midnight()
	var names: Array = (_session.reports.reports[-1]["entities"] as Array).map(func(entity: Dictionary) -> String: return entity["name"])
	check(names.has("Short Story"), "It is in the report: %s" % [names])
	return true


func test_the_report_opens_at_midnight() -> bool:
	var root: GameRoot = _open_game()
	SimulationClock.set_speed(1.0)
	_advance_to_midnight()
	root._process(0.0)
	check(root._report_panel.visible, "Midnight opens the report")
	check(not SimulationClock.is_running, "And time waits")
	check(not GameSession.current.reports.has_unseen(), "It is read")
	var title: String = root._report_panel._title_label.text
	root._report_panel._show_day(int(root._report_panel._days[-1]["day_number"]) - 1)
	root._report_panel.close()
	root._process(0.0)
	check(not root._report_panel.visible and SimulationClock.is_running, "Life goes on: %s" % title)
	GameSettings.set_value(DayReportPanel.SETTING, false)
	SimulationClock.advance_minutes(MINUTES_PER_DAY)
	root._process(0.0)
	check(not root._report_panel.visible, "It can be turned off")
	GameSettings.set_value(DayReportPanel.SETTING, true)
	root._process(0.0)
	check(not root._report_panel.visible, "Without catching up later")
	_close_game(root)
	return true


func test_sleep_is_interrupted_but_a_routine_is_not() -> bool:
	var root: GameRoot = _open_game()
	var session: GameSession = GameSession.current
	SimulationClock.set_speed(1.0)
	_advance_to_midnight()
	root._process(0.0)
	root._report_panel.close()
	session.activity = ActivityData.create(ActivityData.SLEEP, 26 * MINUTES_PER_HOUR)
	root._process(1000.0)
	check_equal(GameState.world_clock.hour * MINUTES_PER_HOUR + GameState.world_clock.minute, 0, "Sleep stops at midnight")
	root._process(0.0)
	check(root._report_panel.visible and session.activity != null, "For the report")
	root._report_panel.close()
	session.stop_activity()
	# Nobody to decide about, so nothing ends the routine early.
	root.start_game("Solo", "garage_hacker", {})
	session = GameSession.current
	session.founder.personal_cash = 100000.0
	session.activity = ActivityData.create(ActivityData.ROUTINE, 30 * MINUTES_PER_DAY)
	session.activity.workspace = DataLoader.find_entry("locations", "workspaces", "workspace_id", "home_desk")
	var frames: int = 0
	while session.activity != null and frames < 60:
		root._process(1.0)
		frames += 1
		if session.activity != null:
			check(not root._report_panel.visible, "A routine is left alone")
	check(session.activity == null, "Thirty days passed in %d frames" % frames)
	root._process(0.0)
	check(root._report_panel.visible, "Then the report opens")
	check_equal(root._report_panel._days.size(), 30, "With all of them together")
	root._report_panel.close()
	root._process(0.0)
	check(not root._report_panel.visible, "Only once")
	_close_game(root)
	return true


func test_the_phone_shows_today() -> bool:
	_launch_in_company("saas")
	SimulationClock.advance_minutes(MINUTES_PER_DAY + 3 * MINUTES_PER_HOUR)
	var asked: Array[int] = []
	var tab: ReportsTab = ReportsTab.new()
	tab.request_report = func(day_number: int) -> void: asked.append(day_number)
	var column: BoxContainer = UiFactory.box(true, 4)
	tab.build(column)
	var buttons: Array[Node] = column.find_children("*", "Button", true, false)
	check_equal(buttons.size(), _session.reports.reports.size(), "One button per day")
	(buttons[0] as Button).pressed.emit()
	check_equal(asked, [_session.get_day_number() - 1] as Array[int], "The latest comes first")
	column.free()
	return true


func _open_game() -> GameRoot:
	var root: GameRoot = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(root)
	root.load_game(SaveManager.read_slot("prepared_group"))
	root.set_process(false)
	GameSession.current.stop_activity()
	return root


func _close_game(root: GameRoot) -> void:
	GameSession.current.stop_activity()
	SimulationClock.stop()
	root.free()


func _advance_to_midnight() -> void:
	var clock: WorldClockState = GameState.world_clock
	SimulationClock.advance_minutes(MINUTES_PER_DAY - clock.hour * MINUTES_PER_HOUR - clock.minute)


func _launch_in_company(vertical_id: String) -> ProjectData:
	_ops.found_company("Studio", vertical_id, 100000.0)
	return _launch(vertical_id, _ops.company)


func _launch(vertical_id: String, target: CompanyData = null) -> ProjectData:
	var company: CompanyData = target if target != null else CompanyData.create("shop", "Shop", vertical_id, 0.0)
	var project: ProjectData = _ops.projects.start_project(company, _ops.projects.create_draft(vertical_id))
	_ops.projects.launch(company, project, 80.0, 0)
	project.stage = ProjectData.Stage.LIVE
	return project


func _get_scale(project: ProjectData) -> String:
	return _ops.projects.sales.get_scale([project] as Array[ProjectData])["scale_id"]


func _get_entity(report: Dictionary, entity_id: String) -> Dictionary:
	return DayReportEngine._find(report["entities"], "entity_id", entity_id)


func _get_product(report: Dictionary, project: ProjectData) -> Dictionary:
	return DayReportEngine._find(_get_entity(report, _ops.company.company_id)["products"], "project_id", project.project_id)


func _sum(values: Array[float]) -> float:
	var total: float = 0.0
	for value: float in values:
		total += value
	return total
