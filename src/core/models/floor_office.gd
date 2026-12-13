class_name FloorOffice
extends RefCounted
## Everything derived from the layout of one floor: its plan, seats, areas and break spots. Built
## again whenever the layout changes, never saved.

var building: BuildingData
var slot: FloorSlot
var revision: int = -1
var plan: FloorPlan
var posts: Array[StaffPost] = []
var reports: Array[AreaReport] = []
var rest_spots: Array[RestSpot] = []
var people: int = 0
var members: int = 0
## Seats of everybody known by name.
var named_posts: Array[StaffPost] = []
## People without a name who do the same in the same place: { "post": one of them, "people": how many }.
var member_groups: Array[Dictionary] = []
## Seats and furniture that can only be reached by climbing over something.
var crammed_count: int = 0


func get_report(area: AreaData) -> AreaReport:
	for report: AreaReport in reports:
		if report.area == area:
			return report
	return null


## Everybody who does the same in the same place as this person without a name, see member_groups.
func get_crew_posts(post: StaffPost) -> Array[StaffPost]:
	return posts.filter(func(other: StaffPost) -> bool:
		return (
			other.member_index >= 0 and other.role_id == post.role_id and other.area == post.area
			and other.is_pinned == post.is_pinned and other.is_reachable == post.is_reachable
		)
	)


func get_rest_reports() -> Array[AreaReport]:
	return reports.filter(func(report: AreaReport) -> bool: return report.get_job() == AreaEngine.JOB_REST)


## Sums up who sits here. Call after the seats were handed out.
func count_staff() -> void:
	people = 0
	members = 0
	named_posts.clear()
	member_groups.clear()
	var groups: Dictionary = {}
	for post: StaffPost in posts:
		post.output = {}
		if post.employee != null:
			named_posts.append(post)
		elif post.member_index >= 0:
			members += 1
			var key: Array = [post.role_id, post.area, post.is_pinned, post.is_reachable]
			if not groups.has(key):
				groups[key] = {"post": post, "people": 0}
				member_groups.append(groups[key])
			groups[key]["people"] = int(groups[key]["people"]) + 1
	people = named_posts.size() + members


## Sums up what everybody here earned in the hour that just ended, see StaffPost.output.
func record_output() -> void:
	var total: Dictionary = {}
	for post: StaffPost in named_posts:
		_add_output(total, post.output)
	for crew: Dictionary in member_groups:
		_add_output(total, (crew["post"] as StaffPost).output)
	for type_id: String in total:
		total[type_id] = PointEngine.round_points(float(total[type_id]))
	slot.last_output = total


## False right after loading or after a change of the layout, until the next hour ends.
func has_output() -> bool:
	for post: StaffPost in posts:
		if not post.output.is_empty():
			return true
	return false


static func _add_output(total: Dictionary, output: Dictionary) -> void:
	for type_id: String in output:
		total[type_id] = float(total.get(type_id, 0.0)) + float(output[type_id])


## Anything the break areas of this floor lack, in words.
func get_rest_problem() -> String:
	var rest: Array[AreaReport] = get_rest_reports()
	if rest.is_empty():
		return "no break area"
	for report: AreaReport in rest:
		if report.is_complete():
			return "too few places in the break area" if report.status == AreaReport.CROWDED else ""
	return "a break area without %s" % " or ".join(rest[0].missing) if rest[0].has_access else "a break area nobody can reach"


func has_complete_rest_area() -> bool:
	for report: AreaReport in get_rest_reports():
		if report.is_complete():
			return true
	return false


## Places on this floor that help with the need.
func get_rest_places(need_id: String) -> int:
	var places: int = 0
	for spot: RestSpot in rest_spots:
		places += spot.places if spot.needs.has(need_id) else 0
	return places
