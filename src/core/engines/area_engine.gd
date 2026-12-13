class_name AreaEngine
extends RefCounted
## Reads the painted areas of a floor and decides who works in which one. Both only depend on the
## layout and the staff, so the result is the same whether anybody is looking or not.

const JOB_BUILD: String = "build"
const JOB_TEST: String = "test"
const JOB_RESEARCH: String = "research"
const JOB_PROMOTE: String = "promote"
const JOB_OPERATE: String = "operate"
const JOB_REST: String = "rest"
const TYPE_REST: String = "rest"
## People outside of any working area do what their role does anywhere.
const JOB_GENERAL: String = "general"

var _rules: Dictionary
var _types: Dictionary = {}
var _status_labels: Dictionary
var _status_icons: Dictionary
var _layout: OfficeLayout


func _init(catalog: Dictionary, layout: OfficeLayout) -> void:
	_rules = catalog["rules"]
	_status_labels = catalog["status_labels"]
	_status_icons = catalog["status_icons"]
	_layout = layout
	for type: Dictionary in catalog["types"]:
		_types[type["type_id"]] = type


func get_rules(section: String) -> Dictionary:
	return _rules[section]


func get_types() -> Array[Dictionary]:
	var types: Array[Dictionary] = []
	types.assign(_types.values())
	return types


## Returns an empty dictionary when the type does not exist.
func get_type(type_id: String) -> Dictionary:
	return _types.get(type_id, {})


func get_status_label(status: String) -> String:
	return str(_status_labels[status])


## Empty for an area without a problem.
func get_status_icon(status: String) -> String:
	return str(_status_icons.get(status, ""))


func get_min_cells() -> int:
	return int(_rules["min_cells"])


func get_people_per_rest_spot() -> float:
	return float(_rules["people_per_rest_spot"])


func fits(type: Dictionary, role_id: String) -> bool:
	return (type["role_ids"] as Array).has(role_id)


# --- Reading a floor ---------------------------------------------------------------------------


## Everything that only depends on the layout. The posts are still empty afterwards.
func survey(building: BuildingData, slot: FloorSlot) -> FloorOffice:
	var office: FloorOffice = FloorOffice.new()
	office.building = building
	office.slot = slot
	office.revision = slot.get_revision()
	office.plan = FloorPlan.new(slot, building.grid_size_per_floor, _layout)
	var area_of_cell: Dictionary = {}
	for area: AreaData in slot.areas:
		for index: int in area.cells:
			area_of_cell[index] = area
		office.reports.append(_create_report(area, office.plan))
	for placed_item: Dictionary in slot.grid_items:
		var item: Dictionary = _layout.get_item(str(placed_item["item_id"]))
		var rect: Rect2i = _layout.get_area(placed_item)
		var area: AreaData = _get_area_of(rect, area_of_cell, office.plan)
		var report: AreaReport = office.get_report(area) if area != null else null
		var can_use: bool = office.plan.can_use(rect)
		var is_crammed: bool = office.plan.is_crammed(rect)
		if int(item["workstations"]) > 0:
			office.crammed_count += 1 if is_crammed else 0
			_add_post(office, placed_item, rect, area, can_use)
			if report != null:
				report.seats += int(item["workstations"])
		if report != null and can_use:
			_count_item(office, report, item, rect)
	for report: AreaReport in office.reports:
		report.missing = _find_missing(office, report)
		report.status = _get_static_status(report)
	return office


func _create_report(area: AreaData, plan: FloorPlan) -> AreaReport:
	var report: AreaReport = AreaReport.new()
	report.area = area
	report.type = get_type(area.type_id)
	report.has_access = false
	report.is_enclosed = not area.cells.is_empty()
	for index: int in area.cells:
		var cell: Vector2i = plan.get_cell(index)
		report.has_access = report.has_access or plan.is_reachable(cell)
		report.is_enclosed = report.is_enclosed and plan.get_room(cell) != plan.get_main_room()
	return report


## Furniture belongs to the area that covers its middle.
func _get_area_of(rect: Rect2i, area_of_cell: Dictionary, plan: FloorPlan) -> AreaData:
	var counts: Dictionary = {}
	var best: AreaData = null
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var area: AreaData = area_of_cell.get(plan.get_index(Vector2i(x, y)))
			if area != null:
				counts[area] = int(counts.get(area, 0)) + 1
				if best == null or int(counts[area]) > int(counts[best]):
					best = area
	return best if best != null and int(counts[best]) * 2 >= rect.get_area() else null


func _add_post(office: FloorOffice, placed_item: Dictionary, rect: Rect2i, area: AreaData, can_use: bool) -> void:
	var post: StaffPost = StaffPost.new()
	post.slot = office.slot
	post.item = placed_item
	post.area = area
	post.is_reachable = can_use
	post.cell = _get_seat_cell(placed_item, rect)
	office.posts.append(post)


## The chair stands on the left half of an unrotated workstation and turns with it.
func _get_seat_cell(placed_item: Dictionary, rect: Rect2i) -> Vector2i:
	match int(placed_item["rotation"]):
		0:
			return rect.position + Vector2i(0, rect.size.y >> 1)
		1:
			return rect.position + Vector2i(rect.size.x >> 1, 0)
		2:
			return Vector2i(rect.end.x - 1, rect.position.y)
	return Vector2i(rect.position.x, rect.end.y - 1)


func _count_item(office: FloorOffice, report: AreaReport, item: Dictionary, rect: Rect2i) -> void:
	var boosts: Dictionary = item.get("boosts", {})
	report.equipment_bonus += float(boosts.get(report.area.type_id, 0.0))
	# Furniture that helps everybody helps the people right next to it once more.
	report.equipment_bonus += maxf(float(item["productivity"]), 0.0) if not item.has("compute") else 0.0
	if report.get_job() != JOB_REST or not item.has("needs"):
		return
	var spot: RestSpot = RestSpot.new()
	spot.item_id = str(item["item_id"])
	spot.cell = rect.position
	spot.needs = item["needs"]
	spot.places = int(item["spots"])
	office.rest_spots.append(spot)
	for need_id: String in spot.needs:
		report.rest_spots[need_id] = int(report.rest_spots.get(need_id, 0)) + spot.places


func _find_missing(office: FloorOffice, report: AreaReport) -> Array[String]:
	var missing: Array[String] = []
	for requirement: Dictionary in report.type["requires"]:
		var amount: int = 0
		if requirement.has("need_id"):
			amount = int(report.rest_spots.get(requirement["need_id"], 0))
		else:
			amount = _count_required(office, report.area, requirement)
		if amount < int(requirement["amount"]):
			missing.append(str(requirement["label"]))
	return missing


func _count_required(office: FloorOffice, area: AreaData, requirement: Dictionary) -> int:
	var area_of_cell: Dictionary = {}
	for index: int in area.cells:
		area_of_cell[index] = area
	var amount: int = 0
	for placed_item: Dictionary in office.slot.grid_items:
		if _get_area_of(_layout.get_area(placed_item), area_of_cell, office.plan) != area:
			continue
		if requirement.has("key"):
			amount += 1 if float(_layout.get_item(str(placed_item["item_id"])).get(requirement["key"], 0.0)) > 0.0 else 0
		else:
			amount += 1 if (requirement["item_ids"] as Array).has(placed_item["item_id"]) else 0
	return amount


func _get_static_status(report: AreaReport) -> String:
	if not report.has_access:
		return AreaReport.NO_ACCESS
	return AreaReport.OK if report.missing.is_empty() else AreaReport.INCOMPLETE


# --- Who works where ---------------------------------------------------------------------------


## Gives everybody a seat. The player's wishes come first, then one fitting person for every area
## in turn, then the open office, and whoever is left takes any free seat.
func assign_posts(offices: Array[FloorOffice], company: CompanyData) -> void:
	var waiting: Array[StaffPost] = _list_people(company)
	var headcount: int = waiting.size()
	var working: Array[AreaReport] = []
	var seats_of: Dictionary = {}
	var open_seats: Array[StaffPost] = []
	var other_seats: Array[StaffPost] = []
	var locked_seats: Array[StaffPost] = []
	for office: FloorOffice in offices:
		for post: StaffPost in office.posts:
			_clear_post(post)
			var report: AreaReport = office.get_report(post.area) if post.area != null else null
			if not post.is_reachable:
				locked_seats.append(post)
			elif report == null or report.get_job() == JOB_REST:
				open_seats.append(post)
			else:
				if not seats_of.has(report):
					seats_of[report] = [] as Array[StaffPost]
					working.append(report)
				(seats_of[report] as Array[StaffPost]).append(post)
	waiting = _seat_pinned(waiting, company, working, seats_of)
	_seat_fitting(waiting, headcount, working, seats_of)
	for report: AreaReport in working:
		other_seats.append_array(seats_of[report] as Array[StaffPost])
	open_seats.append_array(other_seats)
	open_seats.append_array(locked_seats)
	for index: int in mini(open_seats.size(), waiting.size()):
		_take_seat(open_seats[index], waiting[index], false)
	for office: FloorOffice in offices:
		_count_people(office)


## Directors sit down in the order they were hired.
func assign_directors(office: FloorOffice, directors: Array[EmployeeData]) -> void:
	for post: StaffPost in office.posts:
		_clear_post(post)
	for needs_access: bool in [true, false]:
		for post: StaffPost in office.posts:
			if not directors.is_empty() and post.is_reachable == needs_access:
				post.employee = directors.pop_front()
				post.role_id = post.employee.role_id
	_count_people(office)


## Placeholders that carry everybody of a company: first the names, then the departments.
func _list_people(company: CompanyData) -> Array[StaffPost]:
	var people: Array[StaffPost] = []
	for employee: EmployeeData in company.employees:
		var person: StaffPost = StaffPost.new()
		person.employee = employee
		person.role_id = employee.role_id
		people.append(person)
	var member_index: int = 0
	for department: DepartmentData in company.departments:
		for _number: int in department.headcount:
			var person: StaffPost = StaffPost.new()
			person.role_id = department.role_id
			person.member_index = member_index
			member_index += 1
			people.append(person)
	return people


func _seat_pinned(
	people: Array[StaffPost], company: CompanyData, working: Array[AreaReport], seats_of: Dictionary
) -> Array[StaffPost]:
	var area_types: Dictionary = {}
	for department: DepartmentData in company.departments:
		area_types[department.role_id] = department.area_type_id
	var left: Array[StaffPost] = []
	for person: StaffPost in people:
		var found: StaffPost = null
		var wanted: String = person.employee.area_id if person.employee != null else str(area_types[person.role_id])
		if not wanted.is_empty():
			for report: AreaReport in working:
				var key: String = report.area.area_id if person.employee != null else report.area.type_id
				var seats: Array[StaffPost] = seats_of[report]
				if key == wanted and not seats.is_empty():
					found = seats.pop_front()
					break
		if found == null:
			left.append(person)
		else:
			_take_seat(found, person, true)
	return left


func _seat_fitting(people: Array[StaffPost], headcount: int, working: Array[AreaReport], seats_of: Dictionary) -> void:
	var limits: Dictionary = {}
	var is_placing: bool = true
	while is_placing and not people.is_empty():
		is_placing = false
		for report: AreaReport in working:
			var seats: Array[StaffPost] = seats_of[report]
			if seats.is_empty() or not report.is_complete():
				continue
			var type_id: String = report.area.type_id
			if not limits.has(type_id):
				limits[type_id] = maxi(ceili(float(report.type["auto_share"]) * headcount), 1)
			if int(limits[type_id]) <= 0:
				continue
			var index: int = _find_fitting(people, report.type)
			if index < 0:
				continue
			limits[type_id] = int(limits[type_id]) - 1
			_take_seat(seats.pop_front(), people.pop_at(index), false)
			is_placing = true


func _find_fitting(people: Array[StaffPost], type: Dictionary) -> int:
	for role_id: String in type.get("auto_role_ids", type["role_ids"]):
		for index: int in people.size():
			if people[index].role_id == role_id:
				return index
	return -1


func _take_seat(post: StaffPost, person: StaffPost, is_pinned: bool) -> void:
	post.employee = person.employee
	post.seek_level = -1.0
	post.role_id = person.role_id
	post.member_index = person.member_index
	post.is_pinned = is_pinned


func _clear_post(post: StaffPost) -> void:
	post.employee = null
	post.role_id = ""
	post.member_index = -1
	post.is_pinned = false


func _count_people(office: FloorOffice) -> void:
	office.count_staff()
	for report: AreaReport in office.reports:
		report.people = office.people if report.get_job() == JOB_REST else 0
		report.fitting_people = 0
	for post: StaffPost in office.posts:
		var report: AreaReport = office.get_report(post.area) if post.area != null and post.is_taken() else null
		if report != null and report.get_job() != JOB_REST:
			report.people += 1
			report.fitting_people += 1 if fits(report.type, post.role_id) else 0
	for report: AreaReport in office.reports:
		rate(report)


## Status and speed of an area with its people in it.
func rate(report: AreaReport) -> void:
	report.speed_bonus = 0.0
	report.status = _get_static_status(report)
	if report.status != AreaReport.OK:
		return
	if report.people == 0 and report.seats > 0:
		report.status = AreaReport.EMPTY
	elif _is_crowded(report):
		report.status = AreaReport.CROWDED
	if report.get_job() == JOB_REST:
		return
	var bonus: float = float(report.type["speed_bonus"]) + report.equipment_bonus
	bonus += float(_rules["enclosed_bonus"]) if report.is_enclosed else 0.0
	report.speed_bonus = minf(bonus, float(_rules["max_speed_bonus"]))
	if report.status == AreaReport.CROWDED:
		report.speed_bonus *= float(_rules["crowded_bonus_mult"])


func _is_crowded(report: AreaReport) -> bool:
	if report.get_job() != JOB_REST:
		return report.people > 0 and report.area.cells.size() < report.people * float(_rules["cells_per_person"])
	for need_id: String in report.rest_spots:
		if int(report.rest_spots[need_id]) * get_people_per_rest_spot() < report.people:
			return true
	return false


# --- What an area does to the work -------------------------------------------------------------


## What the person on this seat does all day.
func get_job(post: StaffPost, report: AreaReport) -> String:
	if report == null or not report.is_complete() or report.get_job() == JOB_REST:
		return JOB_GENERAL
	return report.get_job() if post.is_pinned or fits(report.type, post.role_id) else JOB_GENERAL


## The skills somebody works with in an area made for them.
func get_focused_skills(skills: Dictionary, type: Dictionary, skill_max: float) -> Dictionary:
	var focused: Dictionary = skills.duplicate()
	for skill_id: String in type["skills"]:
		if focused.has(skill_id):
			focused[skill_id] = minf(float(focused[skill_id]) * (1.0 + float(type["skill_bonus"])), skill_max)
	return focused


## Compares what a project needs with who works on it in areas made for it. Every needed kind of work
## with its own well staffed area makes the whole project faster. Returns the extra speed and marks
## areas that hold the project back.
func balance_project(offices: Array[FloorOffice], weights: Dictionary) -> float:
	var config: Dictionary = _rules["balance"]
	var people: Dictionary = {}
	var reports: Dictionary = {}
	var total: int = 0
	for office: FloorOffice in offices:
		for report: AreaReport in office.reports:
			if report.get_job() == JOB_BUILD:
				var type_id: String = report.area.type_id
				var count: int = report.fitting_people if report.is_complete() else 0
				people[type_id] = int(people.get(type_id, 0)) + count
				total += count
				if not reports.has(type_id):
					reports[type_id] = [] as Array[AreaReport]
				(reports[type_id] as Array[AreaReport]).append(report)
	var lowest: float = 1.0
	for type: Dictionary in _types.values():
		if str(type["job"]) != JOB_BUILD:
			continue
		var need: float = 0.0
		for skill_id: String in type["skills"]:
			need += float(weights.get(skill_id, 0.0))
		if need < float(config["min_need_share"]):
			continue
		var share: float = float(people.get(type["type_id"], 0)) / total if total > 0 else 0.0
		var coverage: float = clampf(share / need / float(config["full_coverage_share"]), 0.0, 1.0)
		lowest = minf(lowest, coverage)
		if coverage < 1.0 and total > 0:
			for report: AreaReport in reports.get(type["type_id"], [] as Array[AreaReport]):
				report.status = AreaReport.DELAYING if report.is_complete() else report.status
	return lowest * float(config["max_speed_bonus"])


## Capacity multiplier for the racks of one server room.
func get_compute_mult(report: AreaReport) -> float:
	if not report.is_complete():
		return 1.0
	var config: Dictionary = _rules["servers"]
	var bonus: float = float(config["compute_bonus"]) + report.equipment_bonus
	bonus += float(config["enclosed_bonus"]) if report.is_enclosed else 0.0
	bonus += minf(report.fitting_people * float(config["operator_bonus"]), float(config["operator_bonus_max"]))
	return 1.0 + bonus


## Compute units of a floor. Racks outside of a server room give what their label says.
func get_compute(office: FloorOffice) -> float:
	var total: float = _layout.sum_floor(office.slot, "compute")
	for report: AreaReport in office.reports:
		if report.get_job() != JOB_OPERATE:
			continue
		var inside: float = 0.0
		var area_of_cell: Dictionary = {}
		for index: int in report.area.cells:
			area_of_cell[index] = report.area
		for placed_item: Dictionary in office.slot.grid_items:
			var compute: float = float(_layout.get_item(str(placed_item["item_id"])).get("compute", 0.0))
			if compute > 0.0 and _get_area_of(_layout.get_area(placed_item), area_of_cell, office.plan) != null:
				inside += compute
		total += inside * (get_compute_mult(report) - 1.0)
	return total
