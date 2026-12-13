extends HeadlessTestCase
## Building and everyday life through the real game scene: the tools of build mode, people on their
## way through doors, name tags and the page about offices.

const LOFT: String = "bldg_starter_loft"
const TOWER: String = "bldg_apex_monolith"
const WALL: String = "wall_drywall"
const DOOR: String = "door_wood"
const FRAME: float = 0.1

var _root: GameRoot
var _ops: CompanyOperations
var _office: OfficeFloor


func test_build_tools() -> bool:
	_open_office(LOFT)
	var grid: BuildGrid3D = _office.build_grid
	var slot: FloorSlot = GameState.real_estate.get_floor(LOFT, 0)
	_root._set_build_mode(true)
	for category: Dictionary in DataLoader.get_entries("furniture", "categories"):
		_root._build_palette.select_category(str(category["category_id"]))
		check(_root._build_palette._items.get_child_count() > 0, "%s shows something" % category["label"])
	_press("Walls")
	_press("Drywall")
	_drag(grid, Vector2(0.1, 5.9), Vector2(4.1, 9.9), MOUSE_BUTTON_LEFT)
	check_equal(slot.walls.size(), 8, "Dragging across draws a room along the outer walls")
	_click(grid, Vector2(6.5, 7.05), MOUSE_BUTTON_LEFT)
	check_equal(slot.walls.size(), 9, "A click builds one piece")
	_click(grid, Vector2(6.5, 7.05), MOUSE_BUTTON_RIGHT)
	check_equal(slot.walls.size(), 8, "A right click sells it")
	_press("Doors")
	_press("Wooden Door")
	_click(grid, Vector2(3.95, 7.5), MOUSE_BUTTON_LEFT)
	check_equal(grid.get_walls().get_door_count(), 1, "The door swings")
	check(_office.get_node("Areas").get_child_count() == 0, "No areas yet")
	_press("Areas")
	_press("Development")
	_click(grid, Vector2(1.5, 7.5), MOUSE_BUTTON_LEFT)
	check_equal(slot.areas[0].cells.size(), 16, "One click fills a closed room")
	_press("Break Area")
	_drag(grid, Vector2(6.5, 6.5), Vector2(8.5, 8.5), MOUSE_BUTTON_LEFT)
	check_equal(slot.areas[1].cells.size(), 9, "Dragging marks a rectangle")
	_drag(grid, Vector2(6.5, 6.5), Vector2(8.5, 6.5), MOUSE_BUTTON_RIGHT)
	check_equal(slot.areas[1].cells.size(), 6, "The right button clears a part")
	_press("Desks")
	grid.select_item("desk_basic")
	_click(grid, Vector2(0.5, 7.5), MOUSE_BUTTON_LEFT)
	_root._build_palette._on_move_pressed()
	_click(grid, Vector2(0.5, 7.5), MOUSE_BUTTON_LEFT)
	_click(grid, Vector2(1.5, 7.5), MOUSE_BUTTON_LEFT)
	check_equal([slot.grid_items[0]["x"], slot.grid_items[0]["y"]], [1, 7], "Furniture moves with two clicks")
	check(not _root._build_palette._warning_label.text.is_empty(), "The bar says what is wrong")
	_root._set_build_mode(false)
	_end_game()
	return true


func test_the_founder_never_gets_trapped() -> bool:
	_open_office(LOFT)
	_root._player.teleport(_office.to_global(Vector3(-4.5, 0.0, 4.5)))
	_root._set_build_mode(true)
	_office.build_grid.select_item(WALL)
	_office.build_grid.build_edges(_ops.layout.get_outline(Vector2i(0, 8), Vector2i(2, 10)))
	_root._set_build_mode(false)
	check(_root._player.global_position.distance_to(_office.get_spawn_position("from_elevator")) < 0.1, "Walled in founders are freed")
	_root._player.teleport(_office.to_global(Vector3(2.5, 0.0, 3.5)))
	var place: Vector3 = _root._player.global_position
	_root._set_build_mode(true)
	_office.build_grid.select_item("plant_fern")
	_office.build_grid.place_at(Vector2i(4, 4))
	_root._set_build_mode(false)
	check_equal(_root._player.global_position, place, "Everybody else stays where they are")
	_end_game()
	return true


func test_people_walk_to_their_break_and_back() -> bool:
	_open_office(LOFT)
	_ops.place_item(LOFT, 0, "desk_basic", Vector2i(0, 7), 0)
	_ops.offices.build_walls(LOFT, 0, WALL, _ops.layout.get_outline(Vector2i(0, 6), Vector2i(4, 10)))
	_ops.offices.build_walls(LOFT, 0, DOOR, [Vector3i(4, 8, 1)])
	_ops.offices.build_break_area(LOFT, 0)
	_hire()
	_advance_to(8)
	_office.build_grid.refresh()
	_office._on_layout_changed()
	var crew: OfficeCrew = _office.get_node("Crew") as OfficeCrew
	check_equal(crew.get_walkers().size(), 0, "Nobody is there before the office opens")
	_advance_to(9)
	_office.refresh_staff()
	check_equal(crew.get_walkers().size(), 1, "Then people arrive")
	var walker: StaffWalker = crew.get_walkers()[0]
	check(walker.is_walking() and walker.body.position.distance_to(walker.seat) > 3.0, "Starting at the elevator")
	var walls: WallView3D = _office.build_grid.get_walls()
	var widest: float = _walk(crew, walls)
	check(walker.is_at_seat() and walker.body.position.distance_to(walker.seat) < 0.05, "They reach their desk")
	check(widest > 0.5, "Through a door that opens: %.2f" % widest)
	var employee: EmployeeData = _ops.company.employees[0]
	SimulationClock.advance_minutes(10)
	for need_id: String in employee.routine.needs:
		employee.routine.needs[need_id] = 20.0
	employee.routine.booked_minutes = 0.0
	SimulationClock.advance_minutes(10)
	check(employee.routine.is_on_break(), "Tired people take a break")
	crew.advance(FRAME, 1.0)
	check(walker.is_walking(), "And get up")
	_walk(crew, walls)
	check(walker.body.position.distance_to(walker.seat) > 1.0, "They stand in the break area")
	check(walker.bubble != null and walker.bubble.visible, "With an icon over their head")
	_root._player.teleport(walker.body.global_position)
	crew._update_tag()
	var tag: Label3D = crew.get_node("NameTag") as Label3D
	check(tag.visible and tag.text.contains(employee.employee_name), "Next to them you read who they are: %s" % tag.text.replace("\n", ", "))
	for _step: int in 12:
		SimulationClock.advance_minutes(10)
		crew.advance(FRAME, 1.0)
		_walk(crew, walls)
		if not employee.routine.is_on_break():
			break
	check(not employee.routine.is_on_break() and walker.is_at_seat(), "Then they go back to work")
	check_equal((walker.body as BaseActor3D).get_current_animation(), &"idle", "And sit down")
	_advance_to(17)
	check_equal(crew.get_walkers().size(), 0, "In the evening the desks are empty")
	check_equal(crew.get_leaving_count(), 1, "Because people leave")
	_walk(crew, walls)
	check_equal(crew.get_leaving_count(), 0, "By elevator")
	_end_game()
	return true


func test_a_crowd_takes_turns() -> bool:
	_open_office(TOWER)
	_ops.offices.build_break_area(TOWER, 0)
	_ops.fill_floor(TOWER, 0, "desk_basic")
	_ops.departments.reorganize(_ops.company)
	check(_ops.hire_batch("software_engineer", 25) and _ops.hire_batch("software_engineer", 25), "Fifty people")
	_advance_to(11)
	_office.build_grid.refresh()
	_office._on_layout_changed()
	var crew: OfficeCrew = _office.get_node("Crew") as OfficeCrew
	check_equal(crew.get_walkers().size(), 50, "Everybody is on the floor")
	_walk(crew, _office.build_grid.get_walls())
	SimulationClock.advance_minutes(120)
	crew.advance(FRAME, 1.0)
	var away: int = 0
	for walker: StaffWalker in crew.get_walkers():
		away += 1 if not walker.is_at_seat() else 0
	check(away > 0 and away < 25, "Some are on a break: %d" % away)
	_end_game()
	return true


func test_the_offices_page() -> bool:
	_open_office(LOFT)
	_ops.place_item(LOFT, 0, "desk_basic", Vector2i(0, 7), 0)
	_ops.offices.paint_area(LOFT, 0, "development", [Vector2i(0, 7), Vector2i(1, 7), Vector2i(0, 8), Vector2i(1, 8), Vector2i(2, 8)])
	_hire()
	var company_os: CompanyOs = _root._company_os
	_root._open_station("office")
	company_os._select_tab(CompanyOs.TAB_OFFICES)
	var pickers: Array[Node] = company_os.find_children("*", "OptionButton", true, false)
	check_equal(pickers.size(), 1, "One person can be sent somewhere")
	(pickers[0] as OptionButton).item_selected.emit(1)
	check_equal(_ops.company.employees[0].area_id, GameState.real_estate.get_floor(LOFT, 0).areas[0].area_id, "And is")
	check(_press_in(company_os, "Set up a break area"), "The page offers a break area")
	check(_ops.offices.get_office(LOFT, 0).has_complete_rest_area(), "And builds it")
	company_os.close()
	_root._toggle_company_os()
	company_os._select_tab(CompanyOs.TAB_OFFICES)
	check(company_os.find_children("*", "OptionButton", true, false).is_empty(), "The phone only reads")
	company_os.close()
	_end_game()
	return true


func test_debug_shortcuts() -> bool:
	_open_office(LOFT)
	_ops.place_item(LOFT, 0, "desk_basic", Vector2i(0, 7), 0)
	_hire()
	_advance_to(11)
	var commands: DebugCommands = DebugCommands.new()
	var routine: RoutineData = _ops.company.employees[0].routine
	commands.wear_staff_out()
	check(routine.strain > 50.0, "Worn out at once")
	commands.refresh_staff()
	check_equal(routine.strain, 0.0, "Fresh again")
	commands.tire_staff()
	check(_ops.offices.routine.get_lowest_need(routine) != "" and float(routine.needs["food"]) < 46.0, "Tired")
	commands.end_grace()
	check(not _ops.offices.has_grace(GameState.real_estate.get_floor(LOFT, 0)), "No more excuses")
	commands.build_break_areas()
	check(_ops.offices.get_office(LOFT, 0).has_complete_rest_area(), "A break area appears")
	_end_game()
	return true


func _open_office(building_id: String) -> void:
	SimulationClock.stop()
	_root = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(_root)
	_root.start_game("Test Founder", "garage_hacker", {})
	GameSession.current.founder.personal_cash = 10000000.0
	_ops = GameSession.current.operations
	_ops.found_company("Studio", "games", 9000000.0)
	_ops.rent_floor(building_id, 0)
	_root.enter_location(SceneManager.OFFICE_LOCATION, "from_elevator", building_id, 0)
	_office = _root._scene_manager.get_location() as OfficeFloor


func _end_game() -> void:
	SimulationClock.stop()
	_root.free()


func _hire() -> void:
	check(_ops.hire(_ops.staff.candidates[0].employee_id), "Somebody joins")


func _advance_to(hour: int) -> void:
	while GameState.world_clock.hour != hour:
		SimulationClock.advance_minutes(60 - GameState.world_clock.minute)


## Lets everybody finish their way and returns how far a door opened meanwhile.
func _walk(crew: OfficeCrew, walls: WallView3D) -> float:
	var widest: float = 0.0
	for _frame: int in 600:
		crew.advance(FRAME, 1.0)
		for index: int in walls.get_door_count():
			widest = maxf(widest, walls.get_door_opening(index))
	return widest


func _click(grid: BuildGrid3D, point: Vector2, button: MouseButton) -> void:
	_drag(grid, point, point, button)


func _drag(grid: BuildGrid3D, from: Vector2, to: Vector2, button: MouseButton) -> void:
	_point_at(grid, from)
	grid.press(button)
	_point_at(grid, to)
	grid._update_preview()
	grid.release(button)


func _point_at(grid: BuildGrid3D, point: Vector2) -> void:
	grid._point = point
	grid._hovered_cell = grid._to_cell(point)


## Presses a button of the build bar by the first line of its text.
func _press(text: String) -> void:
	_root._build_palette._rebuild()
	check(_press_in(_root._build_palette, text), "The bar has '%s'" % text)


func _press_in(parent: Node, text: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text.begins_with(text) and not button.disabled and not button.is_queued_for_deletion():
			button.pressed.emit()
			return true
	return false
