class_name OfficeOperations
extends RefCounted
## Runs the life on every office floor of the group: walls, areas, who works in which one, and the
## breaks people need. The layout itself is saved in FloorSlot, people carry their own routine, and
## everything else is derived here and built again when something changed.

## Some minutes of office time passed for everybody.
signal routine_stepped

const WALL_REASON: String = "furniture"
const MINUTES_PER_HOUR: int = 60
const ALERT_INTERVAL_DAYS: int = 7

var areas: AreaEngine
var routine: RoutineEngine
var planner: OfficePlanner

var _session: GameSession
var _operations: CompanyOperations
var _open_minute: int = 0
var _close_minute: int = 0
## Maps a floor slot to its FloorOffice.
var _offices: Dictionary = {}
## Maps a company or group id to a hash of everybody who needs a seat.
var _staff_keys: Dictionary = {}
## Maps a company id to { "key": what the rating depends on, "bonus": extra speed }.
var _ratings: Dictionary = {}
## Maps a floor slot to the revision that had no room for another break area.
var _full_floors: Dictionary = {}


func _init(session: GameSession, operations: CompanyOperations) -> void:
	_session = session
	_operations = operations
	var catalog: Dictionary = DataLoader.get_catalog("areas")
	areas = AreaEngine.new(catalog, operations.layout)
	routine = RoutineEngine.new(DataLoader.get_catalog("staff_needs"))
	planner = OfficePlanner.new(catalog["rest_modules"], operations.layout, areas)
	var hours: Dictionary = DataLoader.get_section("company_rules", "office_hours")
	_open_minute = int(hours["from_hour"]) * MINUTES_PER_HOUR
	_close_minute = int(hours["to_hour"]) * MINUTES_PER_HOUR


## Forgets everything derived. Needed after a saved game replaced the models.
func reset() -> void:
	_offices.clear()
	_staff_keys.clear()
	_ratings.clear()
	_full_floors.clear()


# --- Reading offices ---------------------------------------------------------------------------


## The floor with everybody on their seats.
func get_office(building_id: String, floor_index: int) -> FloorOffice:
	var building: BuildingData = GameState.real_estate.get_building(building_id)
	var slot: FloorSlot = building.get_floor(floor_index) if building != null else null
	if slot == null:
		return null
	var tenant: CompanyData = GameState.holding.get_company(slot.occupant_company_id)
	if tenant != null:
		get_company_offices(tenant)
	elif slot.occupant_company_id == GameState.HOLDING_ENTITY_ID:
		return get_headquarters()
	return _survey(building, slot)


## Every floor of a company with everybody on their seats, in the order the floors were rented.
func get_company_offices(target: CompanyData) -> Array[FloorOffice]:
	var offices: Array[FloorOffice] = []
	var parts: Array = []
	for assignment: FloorAssignment in target.assigned_floors:
		var building: BuildingData = GameState.real_estate.get_building(assignment.building_id)
		var office: FloorOffice = _survey(building, building.get_floor(assignment.floor_index))
		offices.append(office)
		parts.append(office.get_instance_id())
	for employee: EmployeeData in target.employees:
		parts.append(employee.employee_id)
		parts.append(employee.area_id)
	for department: DepartmentData in target.departments:
		parts.append(department.role_id)
		parts.append(department.headcount)
		parts.append(department.area_type_id)
	var key: int = hash(parts)
	if int(_staff_keys.get(target.company_id, 0)) != key:
		_staff_keys[target.company_id] = key
		areas.assign_posts(offices, target)
	return offices


## The floor of the directors, or null without a headquarters.
func get_headquarters() -> FloorOffice:
	var building: BuildingData = GameState.real_estate.get_building(GameState.holding.hq_building_id)
	if building == null:
		return null
	var office: FloorOffice = _survey(building, building.get_floor(GameState.holding.hq_floor_index))
	var directors: Array[EmployeeData] = _operations.group.get_directors()
	var parts: Array = [office.get_instance_id()]
	for director: EmployeeData in directors:
		parts.append(director.employee_id)
	var key: int = hash(parts)
	if int(_staff_keys.get(GameState.HOLDING_ENTITY_ID, 0)) != key:
		_staff_keys[GameState.HOLDING_ENTITY_ID] = key
		areas.assign_directors(office, directors)
	return office


func _survey(building: BuildingData, slot: FloorSlot) -> FloorOffice:
	var office: FloorOffice = _offices.get(slot)
	if office == null or office.revision != slot.get_revision():
		office = areas.survey(building, slot)
		_offices[slot] = office
	return office


## Name of an area, numbered when the floor has several of the same kind.
func get_area_label(slot: FloorSlot, area: AreaData) -> String:
	var label: String = str(areas.get_type(area.type_id)["label"])
	var number: int = 0
	var total: int = 0
	for other: AreaData in slot.areas:
		if other.type_id == area.type_id:
			total += 1
			number = total if other == area else number
	return "%s %d" % [label, number] if total > 1 else label


## What is wrong with an area, in words. Empty when it runs well.
func describe_problem(report: AreaReport) -> String:
	if report.status == AreaReport.OK:
		return ""
	if report.status == AreaReport.INCOMPLETE:
		return "Needs %s" % " and ".join(report.missing)
	return areas.get_status_label(report.status)


## Everything on a floor that keeps people from working or resting well, in words.
func get_floor_warnings(office: FloorOffice) -> Array[String]:
	var warnings: Array[String] = []
	var sealed: int = office.plan.get_sealed_rooms().size()
	if sealed > 0:
		warnings.append("%d room%s without a door" % [sealed, "" if sealed == 1 else "s"])
	if office.crammed_count > 0:
		warnings.append("%d workstation%s blocked by furniture" % [office.crammed_count, "" if office.crammed_count == 1 else "s"])
	for report: AreaReport in office.reports:
		if report.status != AreaReport.OK:
			warnings.append("%s: %s" % [get_area_label(office.slot, report.area), describe_problem(report)])
	if office.people > 0 and office.get_rest_reports().is_empty():
		var days: int = get_grace_days_left(office.slot)
		warnings.append("No break area, %d days left" % days if days > 0 else "No break area, people wear out")
	return warnings


func get_floor_label(office: FloorOffice) -> String:
	return "%s, Floor %d" % [office.building.building_name, office.slot.floor_index + 1]


## Every working area of a company: { "area", "label", "floor" }. Used to choose one for a person.
func get_area_options(target: CompanyData) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for office: FloorOffice in get_company_offices(target):
		for report: AreaReport in office.reports:
			if report.get_job() != AreaEngine.JOB_REST:
				options.append({
					"area": report.area, "label": get_area_label(office.slot, report.area), "floor": get_floor_label(office),
				})
	return options


func find_post(target: CompanyData, employee: EmployeeData) -> StaffPost:
	for office: FloorOffice in get_company_offices(target):
		for post: StaffPost in office.named_posts:
			if post.employee == employee:
				return post
	return null


## What somebody is doing right now, in words.
func describe_activity(post: StaffPost, person: RoutineData, has_project: bool) -> String:
	match person.state:
		RoutineData.AWAY:
			return routine.get_activity_text("away")
		RoutineData.GOING:
			return routine.get_activity_text("going")
		RoutineData.RETURNING:
			return routine.get_activity_text("returning")
		RoutineData.RESTING:
			return str(routine.get_need(person.need_id)["break_text"])
	if person.is_waiting and post.is_reachable:
		return routine.get_activity_text("waiting")
	return describe_job(post, has_project)


## What the work at this seat is, in words.
func describe_job(post: StaffPost, has_project: bool) -> String:
	if not post.is_reachable:
		return routine.get_activity_text("blocked")
	match get_job(post):
		AreaEngine.JOB_TEST:
			return routine.get_activity_text("testing" if has_project else "idle")
		AreaEngine.JOB_PROMOTE:
			return routine.get_activity_text("promoting")
		AreaEngine.JOB_OPERATE:
			return routine.get_activity_text("operating")
		AreaEngine.JOB_RESEARCH:
			return routine.get_activity_text("researching")
		AreaEngine.JOB_GENERAL:
			if _operations.is_researcher(post.role_id):
				return routine.get_activity_text("researching")
	return routine.get_activity_text("working" if has_project else "idle")


func get_report(post: StaffPost) -> AreaReport:
	var office: FloorOffice = _offices.get(post.slot)
	return office.get_report(post.area) if office != null and post.area != null else null


## What the person on this seat does all day, see AreaEngine.
func get_job(post: StaffPost) -> String:
	return areas.get_job(post, get_report(post))


## What somebody would ask for right now. Empty while they are fine.
func describe_wish(person: RoutineData) -> String:
	var need_id: String = routine.get_lowest_need(person)
	if need_id.is_empty() or not routine.is_critical(float(person.needs[need_id])):
		return ""
	return str(routine.get_need(need_id)["wish_text"])


func has_grace(slot: FloorSlot) -> bool:
	return slot.rest_grace_until_day == 0 or _session.get_day_number() <= slot.rest_grace_until_day


func get_grace_days_left(slot: FloorSlot) -> int:
	# The last day still counts as one.
	return maxi(slot.rest_grace_until_day - _session.get_day_number(), 1) if has_grace(slot) else 0


## Average strain of everybody on a floor.
func get_floor_strain(office: FloorOffice) -> float:
	if office.people == 0:
		return 0.0
	var total: float = office.slot.crowd.strain * office.members
	for post: StaffPost in office.named_posts:
		total += post.employee.routine.strain
	return total / office.people


# --- What it does to the company ---------------------------------------------------------------


func get_condition_mult(post: StaffPost) -> float:
	var person: RoutineData = post.employee.routine if post.employee != null else post.slot.crowd
	return routine.get_condition_mult(person, has_grace(post.slot))


## Extra speed of the whole project because every kind of work has its own people and its own area.
## Also finds the areas that hold the project back.
func rate_project(target: CompanyData, project: ProjectData) -> float:
	var offices: Array[FloorOffice] = get_company_offices(target)
	var has_many_bugs: bool = (
		project != null
		and _operations.projects.get_bug_density(project) > float(areas.get_rules("testing")["delaying_bug_density"])
	)
	var key: Array = [
		_staff_keys[target.company_id], project.project_id if project != null else "",
		project.stage if project != null else -1, has_many_bugs
	]
	if not _ratings.has(target.company_id) or _ratings[target.company_id]["key"] != key:
		_ratings[target.company_id] = {"key": key, "bonus": _rate_areas(offices, project, has_many_bugs)}
	return float(_ratings[target.company_id]["bonus"])


func _rate_areas(offices: Array[FloorOffice], project: ProjectData, has_many_bugs: bool) -> float:
	var has_areas: bool = false
	for office: FloorOffice in offices:
		for report: AreaReport in office.reports:
			areas.rate(report)
			has_areas = true
	if project == null or not has_areas:
		return 0.0
	var bonus: float = 0.0
	if project.stage != ProjectData.Stage.POLISH:
		bonus = areas.balance_project(offices, _operations.projects.get_skill_weights(project))
	if has_many_bugs:
		for office: FloorOffice in offices:
			for report: AreaReport in office.reports:
				if report.get_job() == AreaEngine.JOB_TEST and report.status == AreaReport.EMPTY:
					report.status = AreaReport.DELAYING
	return bonus


## Compute units of one floor, server rooms included.
func get_compute(assignment: FloorAssignment) -> float:
	return areas.get_compute(get_office(assignment.building_id, assignment.floor_index))


## Morale points of a floor. A closed server room keeps the noise of its racks inside.
func get_comfort(office: FloorOffice) -> float:
	var noise: float = 0.0
	for report: AreaReport in office.reports:
		if report.get_job() == AreaEngine.JOB_OPERATE and report.is_complete() and report.is_enclosed:
			for placed_item: Dictionary in office.slot.grid_items:
				var item: Dictionary = _operations.layout.get_item(str(placed_item["item_id"]))
				var cell: Vector2i = _operations.layout.get_area(placed_item).position
				if item.has("compute") and report.area.cells.has(office.plan.get_index(cell)):
					noise += minf(float(item["comfort"]), 0.0)
	return _operations.layout.get_comfort(office.slot, noise)


## Maps every role with a department to the morale its strain costs.
func get_department_morale_losses(target: CompanyData) -> Dictionary:
	var totals: Dictionary = {}
	var people: Dictionary = {}
	for office: FloorOffice in get_company_offices(target):
		for group: Dictionary in office.member_groups:
			var role_id: String = (group["post"] as StaffPost).role_id
			totals[role_id] = float(totals.get(role_id, 0.0)) + office.slot.crowd.strain * int(group["people"])
			people[role_id] = int(people.get(role_id, 0)) + int(group["people"])
	for role_id: String in totals:
		totals[role_id] = routine.get_morale_loss(float(totals[role_id]) / int(people[role_id]))
	return totals


## Tired directors slow the corporate labs down. Happy ones do not make them faster.
func get_director_mult() -> float:
	var office: FloorOffice = get_headquarters()
	if office == null or office.named_posts.is_empty():
		return 1.0
	var total: float = 0.0
	for post: StaffPost in office.named_posts:
		total += minf(get_condition_mult(post), 1.0)
	return total / office.named_posts.size()


# --- Walls and doors ---------------------------------------------------------------------------


## What drawing these edges would do: { "edges", "price", "blocker" }. Edges that cannot be used or
## already look like this are left out.
func get_wall_offer(building_id: String, floor_index: int, item_id: String, edges: Array[Vector3i]) -> Dictionary:
	var building: BuildingData = GameState.real_estate.get_building(building_id)
	var slot: FloorSlot = building.get_floor(floor_index)
	var layout: OfficeLayout = _operations.layout
	var structure: Dictionary = layout.get_structure(item_id)
	var usable: Array[Vector3i] = []
	var offer: Dictionary = {"edges": usable, "price": 0.0, "blocker": ""}
	if structure.is_empty() or slot.occupant_company_id == FloorSlot.NO_OCCUPANT:
		offer["blocker"] = "Nobody works here."
		return offer
	var price: float = 0.0
	for edge: Vector3i in edges:
		if usable.has(edge) or not layout.can_place_wall(slot, building.grid_size_per_floor, edge):
			continue
		var index: int = layout.find_wall_at(slot, edge)
		if index >= 0:
			var old_id: String = str(slot.walls[index]["item_id"])
			var replaces_door: bool = layout.is_door(old_id) and not layout.is_door(item_id)
			# Drawing a wall over a door would lock rooms by accident.
			if old_id == item_id or replaces_door:
				continue
			price -= get_wall_resale(old_id)
		price += float(structure["price"])
		usable.append(edge)
	offer["price"] = price
	if usable.is_empty():
		offer["blocker"] = "Nothing fits here."
	elif price > _operations.get_entity_cash(slot.occupant_company_id):
		offer["blocker"] = "Not enough money."
	elif not _keeps_elevator_open(slot, building.grid_size_per_floor, item_id, usable):
		offer["blocker"] = "The elevator and its terminal must stay open."
	return offer


## Returns how many pieces were built.
func build_walls(building_id: String, floor_index: int, item_id: String, edges: Array[Vector3i]) -> int:
	var offer: Dictionary = get_wall_offer(building_id, floor_index, item_id, edges)
	if not str(offer["blocker"]).is_empty():
		return 0
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	var usable: Array[Vector3i] = offer["edges"]
	for edge: Vector3i in usable:
		_operations.layout.set_wall(slot, item_id, edge)
	if not is_zero_approx(float(offer["price"])):
		_operations.move_cash(slot.occupant_company_id, -float(offer["price"]), WALL_REASON)
	return usable.size()


## Sells walls and doors. Returns how many were there.
func remove_walls(building_id: String, floor_index: int, edges: Array[Vector3i]) -> int:
	var slot: FloorSlot = GameState.real_estate.get_floor(building_id, floor_index)
	if slot.occupant_company_id == FloorSlot.NO_OCCUPANT:
		return 0
	var count: int = 0
	var refund: float = 0.0
	for edge: Vector3i in edges:
		var index: int = _operations.layout.find_wall_at(slot, edge)
		if index >= 0:
			refund += get_wall_resale(str(slot.walls[index]["item_id"]))
			_operations.layout.remove_wall(slot, edge)
			count += 1
	if refund > 0.0:
		_operations.move_cash(slot.occupant_company_id, refund, "furniture_sale")
	return count


func get_wall_resale(item_id: String) -> float:
	return _operations.get_resale_value(float(_operations.layout.get_structure(item_id)["price"]))


func _keeps_elevator_open(slot: FloorSlot, grid_size: Vector2i, item_id: String, edges: Array[Vector3i]) -> bool:
	if _operations.layout.is_door(item_id):
		return true
	var probe: FloorSlot = FloorSlot.new()
	probe.walls = slot.walls.duplicate()
	for edge: Vector3i in edges:
		_operations.layout.set_wall(probe, item_id, edge)
	var plan: FloorPlan = FloorPlan.new(probe, grid_size, _operations.layout)
	return plan.is_reachable(_operations.layout.get_terminal_cell(grid_size))


# --- Areas -------------------------------------------------------------------------------------


## Gives the cells a function. Neighbouring cells of the same kind become one area, and other areas
## lose what is painted over. Returns the area, or null when there was nothing to paint.
func paint_area(building_id: String, floor_index: int, type_id: String, cells: Array[Vector2i]) -> AreaData:
	var building: BuildingData = GameState.real_estate.get_building(building_id)
	var slot: FloorSlot = building.get_floor(floor_index)
	var grid: Vector2i = building.grid_size_per_floor
	var elevator: Rect2i = _operations.layout.get_elevator_area(grid)
	var painted: Dictionary = {}
	for cell: Vector2i in cells:
		if Rect2i(Vector2i.ZERO, grid).has_point(cell) and not elevator.has_point(cell):
			painted[cell.y * grid.x + cell.x] = true
	if slot.occupant_company_id == FloorSlot.NO_OCCUPANT or painted.is_empty() or areas.get_type(type_id).is_empty():
		return null
	var target: AreaData = null
	for area: AreaData in slot.areas.duplicate():
		if area.type_id != type_id or not _touches(area, painted, grid):
			continue
		if target == null:
			target = area
		else:
			target.cells.append_array(area.cells)
			slot.areas.erase(area)
	if target == null:
		if painted.size() < areas.get_min_cells():
			return null
		target = AreaData.new()
		target.area_id = "%s_%d_area_%d" % [building_id, floor_index, slot.next_area_number]
		target.type_id = type_id
		slot.next_area_number += 1
		slot.areas.append(target)
	_erase(slot, painted, target)
	for index: int in painted:
		if not target.cells.has(index):
			target.cells.append(index)
	target.cells.sort()
	slot.touch()
	return target


## Takes the function away from the cells. Furniture and walls stay.
func erase_area(building_id: String, floor_index: int, cells: Array[Vector2i]) -> bool:
	var building: BuildingData = GameState.real_estate.get_building(building_id)
	var slot: FloorSlot = building.get_floor(floor_index)
	var erased: Dictionary = {}
	for cell: Vector2i in cells:
		erased[cell.y * building.grid_size_per_floor.x + cell.x] = true
	if not _erase(slot, erased, null):
		return false
	slot.touch()
	return true


func _touches(area: AreaData, painted: Dictionary, grid: Vector2i) -> bool:
	for index: int in area.cells:
		var x: int = index % grid.x
		if painted.has(index) or painted.has(index - grid.x) or painted.has(index + grid.x):
			return true
		if (x > 0 and painted.has(index - 1)) or (x < grid.x - 1 and painted.has(index + 1)):
			return true
	return false


func _erase(slot: FloorSlot, erased: Dictionary, kept: AreaData) -> bool:
	var has_changed: bool = false
	for area: AreaData in slot.areas.duplicate():
		if area == kept:
			continue
		var left: Array[int] = []
		for index: int in area.cells:
			if not erased.has(index):
				left.append(index)
		has_changed = has_changed or left.size() != area.cells.size()
		area.cells = left
		if left.is_empty():
			slot.areas.erase(area)
	return has_changed


# --- Break areas -------------------------------------------------------------------------------


## The ready-made break area for this floor: { "module", "cell" }, or an empty dictionary.
func get_break_area_offer(building_id: String, floor_index: int) -> Dictionary:
	var office: FloorOffice = get_office(building_id, floor_index)
	var cash: float = _operations.get_entity_cash(office.slot.occupant_company_id)
	return planner.find_break_area(office, maxi(office.people, 1), cash)


func build_break_area(building_id: String, floor_index: int) -> bool:
	var office: FloorOffice = get_office(building_id, floor_index)
	var offer: Dictionary = get_break_area_offer(building_id, floor_index)
	if offer.is_empty():
		return false
	var module: Dictionary = offer["module"]
	var corner: Vector2i = offer["cell"]
	for entry: Dictionary in module["items"]:
		var cell: Vector2i = corner + Vector2i(int(entry["x"]), int(entry["y"]))
		_operations.place_item(building_id, floor_index, str(entry["item_id"]), cell, 0)
	return paint_area(building_id, floor_index, AreaEngine.TYPE_REST, planner.get_cells(module, corner)) != null


## The same from far away, so the floor has to hear about it.
func order_break_area(building_id: String, floor_index: int) -> bool:
	if not build_break_area(building_id, floor_index):
		return false
	EventBus.real_estate_changed.emit(building_id, floor_index, CompanyOperations.OWNERSHIP_OWNED)
	return true


## True when the break areas of a floor can look after everybody on it.
func has_enough_rest(office: FloorOffice) -> bool:
	for need_id: String in routine.get_need_ids():
		if office.get_rest_places(need_id) * areas.get_people_per_rest_spot() < office.people:
			return false
	return true


## CEOs look after their people. Builds at most one break area per floor and day.
func ensure_break_areas(target: CompanyData) -> void:
	for assignment: FloorAssignment in target.assigned_floors:
		var office: FloorOffice = get_office(assignment.building_id, assignment.floor_index)
		if office.people == 0 or has_enough_rest(office) or int(_full_floors.get(office.slot, -1)) == office.revision:
			continue
		if not order_break_area(assignment.building_id, assignment.floor_index) and planner.find_break_area(office, office.people, INF).is_empty():
			_full_floors[office.slot] = office.revision


# --- Clock -------------------------------------------------------------------------------------


## Moves the routine of everybody once enough minutes passed. Call every minute.
func tick_minute(total_minutes: int) -> void:
	var step: int = routine.get_step_minutes()
	if total_minutes % step != 0:
		return
	var now: int = GameState.world_clock.hour * MINUTES_PER_HOUR + GameState.world_clock.minute
	if now <= _open_minute or now > _close_minute:
		return
	for target: CompanyData in GameState.holding.companies:
		if target.get_headcount() > 0:
			for office: FloorOffice in get_company_offices(target):
				_step(office, target, step, now)
	var headquarters: FloorOffice = get_headquarters()
	if headquarters != null:
		_step(headquarters, null, step, now)
	routine_stepped.emit()


func _step(office: FloorOffice, target: CompanyData, minutes: int, now: int) -> void:
	if office.people == 0:
		return
	if office.slot.rest_grace_until_day == 0:
		_start_grace(office, target)
	routine.step_floor(office, minutes, _close_minute - now, has_grace(office.slot))
	if now < _close_minute:
		return
	for post: StaffPost in office.named_posts:
		routine.end_day(post.employee.routine)
	if office.members > 0:
		routine.end_day(office.slot.crowd)


func _start_grace(office: FloorOffice, target: CompanyData) -> void:
	var days: int = routine.get_grace_days("new_office")
	office.slot.rest_grace_until_day = _session.get_day_number() + days
	if not office.has_complete_rest_area() and (target == null or not target.autopilot_enabled):
		_session.post_alert(
			GameSession.SEVERITY_INFO, "Your team needs a break area",
			"%s has none. Press B there and build one within %d days." % [get_floor_label(office), days]
		)


## The finished minutes were paid out. What people are booked for is still ahead of them.
func clear_worked_minutes(target: CompanyData) -> void:
	for employee: EmployeeData in target.employees:
		employee.routine.worked_minutes -= employee.routine.get_finished_minutes()
	for assignment: FloorAssignment in target.assigned_floors:
		var crowd: RoutineData = GameState.real_estate.get_floor(assignment.building_id, assignment.floor_index).crowd
		crowd.worked_minutes -= crowd.get_finished_minutes()


## Reminds the founder of floors without proper breaks: once a week after the grace period.
func tick_day(target: CompanyData) -> void:
	if target.get_headcount() == 0 or target.autopilot_enabled:
		return
	for office: FloorOffice in get_company_offices(target):
		var problem: String = office.get_rest_problem()
		var days_late: int = _session.get_day_number() - office.slot.rest_grace_until_day
		if office.people == 0 or problem.is_empty() or office.slot.rest_grace_until_day == 0 or days_late <= 0:
			continue
		if days_late % ALERT_INTERVAL_DAYS == 1:
			_session.post_alert(
				GameSession.SEVERITY_WARNING, "People cannot rest",
				"%s has %s. Strain is at %d%%." % [get_floor_label(office), problem, roundi(get_floor_strain(office))]
			)
