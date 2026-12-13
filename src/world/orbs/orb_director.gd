class_name OrbDirector
extends Node
## Shows the work of everybody in sight as orbs: the people on the visited floor and the founder,
## wherever they work. It only reads what the simulation settled, see StaffPost.output and
## CompanyOperations.founder_output.

const SOUND_POINT: String = "orb"
const SOUND_BUG: String = "bug"
const FOUNDER: String = "founder"
## Meters above the feet where orbs leave a person.
const HEAD_HEIGHT: float = 1.9

var layer: OrbLayer
## Returns the place of the head of the founder.
var get_founder_place: Callable
## Called with a sound id.
var play_sound: Callable

var _config: Dictionary
var _staff_feed: OrbFeed
var _founder_feed: OrbFeed
var _session_id: int = 0
var _office: OfficeFloor
var _minutes: int = 0
var _cooldown: float = 0.0
## What the founder had earned at the last look.
var _founder_seen: Dictionary = {}


func _init() -> void:
	name = "OrbDirector"


func setup(new_layer: OrbLayer) -> void:
	layer = new_layer
	_config = DataLoader.get_section("project_points", "orbs")
	_staff_feed = OrbFeed.new(_config["units_per_orb"])
	_founder_feed = OrbFeed.new(_config["units_per_orb"])
	layer.arrived.connect(_on_arrived)


## The founder arrived somewhere. Pass null outside of offices.
func enter(office: OfficeFloor) -> void:
	layer.clear()
	_staff_feed.clear()
	_founder_feed.clear()
	_cooldown = 0.0
	_office = office if office != null and office.build_grid != null else null
	_minutes = GameState.world_clock.total_minutes
	_founder_seen = GameSession.current.operations.founder_output.duplicate()
	if GameSession.current.get_instance_id() != _session_id:
		_session_id = GameSession.current.get_instance_id()
		GameSession.current.operations.work_settled.connect(_on_work_settled)
	if _office != null and GameSession.current.operations.is_office_hour(GameState.world_clock.hour):
		# Part of the last work was already on its way before anybody looked.
		var interval: int = _get_interval()
		_collect(1.0 - float(GameState.world_clock.minute % interval) / interval)


## Points of a company that people see leaving their head, but not yet on the product.
func get_waiting(company_id: String, type_id: String) -> float:
	var total: float = layer.get_flying(company_id, type_id) * _staff_feed.get_unit(type_id)
	if _get_tenant_id() == company_id:
		total += _staff_feed.get_waiting(type_id)
	if _get_founder_company_id() == company_id:
		total += _founder_feed.get_waiting(type_id)
	return total


func _process(delta: float) -> void:
	if GameSession.current == null or GameSession.current.get_instance_id() != _session_id:
		return
	advance(delta)


func advance(delta: float) -> void:
	var now: int = GameState.world_clock.total_minutes
	_staff_feed.pass_time(float(now - _minutes) / _get_interval())
	_minutes = now
	_watch_founder()
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _cooldown > 0.0 or not layer.has_room():
		return
	var is_shown: bool = _release(_founder_feed.take(_can_founder_show), _get_founder_company_id())
	if not is_shown and _office != null and is_instance_valid(_office):
		is_shown = _release(_staff_feed.take(_can_show), _get_tenant_id())
	if is_shown:
		_cooldown = 1.0 / float(_config["max_per_second"])


func _release(orb: Dictionary, company_id: String) -> bool:
	if orb.is_empty():
		return false
	var place: Vector3 = get_founder_place.call() if orb["source"] is String else _get_place(orb["source"] as StaffPost)
	var bug_id: String = GameSession.current.operations.projects.points.get_bug_id()
	if orb["type_id"] == ProjectEngine.FIXED_KEY:
		layer.add_fix(bug_id, place)
		play_sound.call(SOUND_POINT)
		return true
	layer.add_orb(str(orb["type_id"]), int(orb["value"]), company_id, place)
	if orb["type_id"] == bug_id:
		play_sound.call(SOUND_BUG)
	return true


func _watch_founder() -> void:
	var output: Dictionary = GameSession.current.operations.founder_output
	var has_news: bool = false
	for type_id: String in output:
		var news: float = float(output[type_id]) - float(_founder_seen.get(type_id, 0.0))
		if news > 0.0:
			_founder_feed.receive(type_id, news, FOUNDER)
			_founder_seen[type_id] = output[type_id]
			has_news = true
	if has_news:
		_founder_feed.open()


func _on_work_settled(is_full_hour: bool) -> void:
	if not is_full_hour and _get_interval() == int(FounderEngine.MINUTES_PER_HOUR):
		return
	if GameState.world_clock.total_minutes - _minutes > FounderEngine.MINUTES_PER_HOUR:
		# Time was skipped, so nobody could have seen the hours before this one.
		_staff_feed.clear()
	if _office != null and is_instance_valid(_office) and GameSession.current.get_instance_id() == _session_id:
		_collect(1.0)


func _collect(share: float) -> void:
	_staff_feed.forget_sources()
	var office: FloorOffice = _get_floor()
	if office == null:
		return
	if not office.has_output():
		_collect_last_output(office, share)
		_staff_feed.start_hour()
		return
	for post: StaffPost in office.named_posts:
		for type_id: String in post.output:
			_staff_feed.receive(type_id, float(post.output[type_id]) * share, post)
	for crew: Dictionary in office.member_groups:
		var output: Dictionary = (crew["post"] as StaffPost).output
		if output.is_empty():
			continue
		var members: Array[StaffPost] = office.get_crew_posts(crew["post"] as StaffPost)
		for post: StaffPost in members:
			for type_id: String in output:
				_staff_feed.receive(type_id, float(output[type_id]) * share / members.size(), post)
	_staff_feed.start_hour()


## After loading only the total of the floor is known, so everybody at work shows an equal part of it.
func _collect_last_output(office: FloorOffice, share: float) -> void:
	var workers: Array[StaffPost] = office.posts.filter(
		func(post: StaffPost) -> bool: return post.is_taken() and post.is_reachable
	)
	for type_id: String in office.slot.last_output:
		for post: StaffPost in workers:
			_staff_feed.receive(type_id, float(office.slot.last_output[type_id]) * share / workers.size(), post)


func _can_founder_show(_source: Variant) -> bool:
	return true


## People on a break, on their way or at home have nothing to show.
func _can_show(source: Variant) -> bool:
	var walker: StaffWalker = _find_walker(source as StaffPost)
	return walker != null and walker.is_at_seat()


func _get_place(post: StaffPost) -> Vector3:
	var walker: StaffWalker = _find_walker(post)
	return _office.to_global(walker.body.position) + Vector3.UP * HEAD_HEIGHT


func _find_walker(post: StaffPost) -> StaffWalker:
	for walker: StaffWalker in _office.get_crew().get_walkers():
		# Seats are rebuilt with the layout, but nobody shares a cell.
		if walker.post.cell == post.cell:
			return walker
	return null


func _get_floor() -> FloorOffice:
	return GameSession.current.operations.offices.get_office(_office.building_id, _office.floor_index)


func _get_tenant_id() -> String:
	if _office == null or not is_instance_valid(_office):
		return ""
	return GameSession.current.operations.get_floor_tenant(_office.building_id, _office.floor_index)


## Minutes from one result of the people on this floor to the next.
func _get_interval() -> int:
	return GameSession.current.operations.get_settle_minutes(GameState.holding.get_company(_get_tenant_id()))


func _get_founder_company_id() -> String:
	var company: CompanyData = GameSession.current.operations.company
	return company.company_id if company != null else ""


func _on_arrived(_type_id: String) -> void:
	play_sound.call(SOUND_POINT)
