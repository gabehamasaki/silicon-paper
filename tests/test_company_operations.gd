extends HeadlessTestCase
## Phase 2 core: founding, offices, staff, products, launches and awards.

const LOFT: String = "bldg_starter_loft"

var _session: GameSession
var _ops: CompanyOperations


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 1)
	_ops = _session.operations
	_session.founder.personal_cash = 200000.0
	_session.founder.installed_hardware["computer"] = "pc_brickpad_refurbished"


func test_office_needs_lease_and_respects_layout() -> bool:
	check(not _ops.rent_floor(LOFT, 0), "No lease without a company")
	check(_ops.found_company("Studio", "games", 100000.0), "Company is founded")
	check(not _ops.found_company("Second", "games", 0.0), "One company in this phase")
	check(not _ops.place_item(LOFT, 0, "desk_basic", Vector2i(0, 0), 0), "No furniture on foreign floors")
	check(_ops.rent_floor(LOFT, 0), "Floor is leased")
	check(_ops.place_item(LOFT, 0, "desk_basic", Vector2i(0, 0), 0), "Desk is placed")
	check(not _ops.place_item(LOFT, 0, "plant_fern", Vector2i(1, 1), 0), "Items cannot overlap")
	check(not _ops.place_item(LOFT, 0, "plant_fern", Vector2i(9, 0), 0), "The elevator stays free")
	check(not _ops.place_item(LOFT, 0, "desk_basic", Vector2i(9, 9), 0), "Items stay inside")
	check(_ops.hire(_ops.staff.candidates[0].employee_id), "A free desk allows hiring")
	check(not _ops.hire(_ops.staff.candidates[0].employee_id), "No second hire without a desk")
	check(not _ops.remove_item(LOFT, 0, Vector2i(0, 0)), "An occupied desk stays")
	check(not _ops.release_floor(LOFT, 0), "An occupied floor stays")
	return true


func test_founder_covers_what_the_company_lacks() -> bool:
	_ops.found_company("Studio", "games", 2000.0)
	_session.founder.personal_cash = 300000.0
	var price: float = _ops.real_estate.get_buy_price(LOFT, _session.effects)
	check(_ops.buy_floor(LOFT, 0), "The floor is bought")
	check_equal(_ops.company.cash, 0.0, "The company pays what it has")
	check_equal(_session.founder.personal_cash, 302000.0 - price, "The founder pays the rest")
	check(not _ops.buy_floor(LOFT, 1), "Too expensive for both")
	check_equal(_session.founder.personal_cash, 302000.0 - price, "A refused purchase costs nothing")
	return true


func test_game_can_be_built_launched_and_sold() -> bool:
	_ops.found_company("Studio", "games", 50000.0)
	check(_ops.start_project(_ops.projects.create_draft("games")), "Project starts")
	for _week: int in range(20):
		if _ops.get_active_project().stage == ProjectData.Stage.POLISH:
			break
		_session.founder.set_vitals(100.0, 100.0, 0.0)
		_session.start_routine(7)
		SimulationClock.advance_minutes(7 * 1440)
		_session.stop_activity()
	var project: ProjectData = _ops.get_active_project()
	check_equal(project.stage, ProjectData.Stage.POLISH, "Routine work finishes the project")
	check(_ops.launch_project(project.project_id), "Game launches")
	check_equal(project.reviews.size(), 4, "Every outlet reviews it")
	SimulationClock.advance_minutes(5 * 1440)
	check(project.units_sold > 0.0 and project.revenue_total > 0.0, "Copies are sold")
	return true


func test_awards_reward_the_player() -> bool:
	_ops.found_company("Studio", "games", 50000.0)
	var project: ProjectData = _ops.projects.start_project(_ops.company, _ops.projects.create_draft("games"))
	project.launch_year = 2026
	_ops.projects.launch(_ops.company, project, 98.0, 0)
	_ops.awards.announce_nominees(2026, GameState.holding.companies, GameState.rivals)
	check(_ops.hold_ceremony(), "Ceremony happens")
	check(_ops.company.trophies.has("trophy_indie_silver"), "A great small game wins Best Indie")
	check(not _ops.hold_ceremony(), "Only once")
	return true


func test_bankruptcy_spares_the_founder() -> bool:
	_ops.found_company("Studio", "games", 10000.0)
	_ops.rent_floor(LOFT, 0)
	GameState.apply_cash_delta(_ops.company.company_id, -90000.0, "disaster")
	SimulationClock.advance_minutes(31 * 1440)
	check(_ops.company == null, "The company is liquidated")
	check(_session.founder.personal_cash > 100000.0, "Personal money is untouched")
	check_equal(GameState.real_estate.get_floor(LOFT, 0).ownership, FloorSlot.Ownership.VACANT, "Floor is free again")
	return true


func test_projects_remember_their_sales_and_costs() -> bool:
	_ops.found_company("Studio", "games", 100000.0)
	_ops.rent_floor(LOFT, 0)
	var draft: Dictionary = _ops.projects.create_draft("games")
	var setup_cost: float = _ops.get_upfront_cost(draft)
	_ops.start_project(draft)
	var project: ProjectData = _ops.get_active_project()
	check_equal(project.spent_total, setup_cost, "The setup is booked")
	SimulationClock.advance_minutes(1440)
	check(is_equal_approx(project.spent_total - setup_cost, _ops.get_monthly_costs() / 30.0), "A day of rent belongs to the project in production")
	var campaign_id: String = _ops.projects.get_campaigns()[0]["campaign_id"]
	var spent_before: float = project.spent_total
	check(_ops.run_campaign(project.project_id, campaign_id), "A campaign runs")
	check(is_equal_approx(project.spent_total - spent_before, _ops.projects.get_campaign_cost(project, campaign_id)), "And is booked")
	_ops.projects.launch(_ops.company, project, 80.0, 0)
	var spent_at_launch: float = project.spent_total
	SimulationClock.advance_minutes(10 * 1440)
	var chart: Dictionary = DataLoader.get_section("project_rules", "sales_chart")
	check_equal(project.sales_history.size(), 2, "Ten days are a full week and a running one")
	check_equal(project.sales_period_days, 10 - int(chart["days_per_week"]), "Days of the running week")
	check(is_equal_approx(project.sales_history[0] + project.sales_history[1], project.revenue_total), "The chart adds up to the income")
	check_equal(project.spent_total, spent_at_launch, "A finished game costs nothing more")
	var copy: ProjectData = ProjectData.new()
	SaveCodec.restore(copy, SaveCodec.capture(project))
	check_equal(copy.sales_history, project.sales_history, "A save keeps the chart")
	check_equal(copy.get_profit(), project.get_profit(), "And the profit")
	var weeks_kept: int = int((chart["scales"] as Array)[-1]["columns"])
	for _day: int in int(chart["days_per_week"]) * (weeks_kept + 2):
		_ops.projects.sell_hour(project, 12)
		_ops.projects.close_sales_day(project)
	check_equal(project.sales_history.size(), weeks_kept, "Old weeks leave the chart")
	check_equal(project.cost_history.size(), weeks_kept, "With their costs")
	return true


func test_products_share_the_hosting_bill() -> bool:
	var company: CompanyData = CompanyData.create("cloudy", "Cloudy", "saas", 0.0)
	for subscribers: float in [1000.0, 3000.0]:
		var project: ProjectData = ProjectData.new()
		project.vertical_id = "saas"
		project.scope = "mvp"
		project.subscribers = subscribers
		company.launched_products.append(project)
	var products: Array[ProjectData] = company.launched_products
	_ops._book_hosting(company, 400.0)
	check_equal(products[0].spent_total, 100.0, "The small one pays a quarter")
	check_equal(products[1].spent_total, 300.0, "The big one pays the rest")
	return true
