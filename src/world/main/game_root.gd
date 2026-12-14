class_name GameRoot
extends Node3D
## Entry point of the playable game. Routes interactions between the world, the UI and the
## session, and decides when time runs and when the founder may move.

const FADE_SECONDS: float = 0.25
const SLEEP_SHADE_ALPHA: float = 0.72
## Meters between the head of the founder and the prompt.
const PROMPT_GAP: float = 0.15
## Pause between two looks at the missions. Also runs while the clock rests, so a step is ticked off at once.
const STORY_SECONDS: float = 0.1
## Read directly, because the input map belongs to the locked project file.
const DEBUG_KEY: Key = KEY_F1
const TRAVEL_KEY: Key = KEY_M

var _accumulated_activity_minutes: float = 0.0
var _activity_minutes_per_second: float = 0.0
var _routine_minutes_per_second: float = 0.0
var _is_transitioning: bool = false
var _base_move_speed: float = 0.0
## Building the founder is in. Empty outside of office buildings.
var _building_id: String = ""
var _location_id: String = ""
## A new month started, so the next quiet frame writes the autosave.
var _is_autosave_due: bool = false
## Layout of the floor when build mode started.
var _build_revision: int = 0
var _seconds_since_story: float = 0.0
var _sound: SoundDirector = SoundDirector.new()
var _celebration: Celebration = Celebration.new()
var _orb_layer: OrbLayer = OrbLayer.new()
var _orbs: OrbDirector = OrbDirector.new()
var _social: SocialDirector = SocialDirector.new()
var _community_panel: CommunityPanel = CommunityPanel.new()
var _report_panel: DayReportPanel = DayReportPanel.new()

@onready var _scene_manager: SceneManager = $SceneManager
@onready var _player: PlayerActor3D = $Player
@onready var _camera_controller: CameraController3D = $CameraController3D
@onready var _hud: ExplorationHud = %ExplorationHud
@onready var _company_os: CompanyOs = %CompanyOs
@onready var _shop_panel: ShopPanel = %ShopPanel
@onready var _activity_menu: ActivityMenu = %ActivityMenu
@onready var _building_panel: BuildingPanel = %BuildingPanel
@onready var _new_project_panel: NewProjectPanel = %NewProjectPanel
@onready var _review_panel: ReviewPanel = %ReviewPanel
@onready var _awards_panel: AwardsPanel = %AwardsPanel
@onready var _build_palette: BuildPalette = %BuildPalette
@onready var _debug_panel: DebugPanel = %DebugPanel
@onready var _founder_creator: FounderCreator = %FounderCreator
@onready var _main_menu: MainMenu = %MainMenu
@onready var _pause_menu: PauseMenu = %PauseMenu
@onready var _loading_screen: LoadingScreen = %LoadingScreen
@onready var _sleep_shade: ColorRect = %SleepShade
@onready var _fade: ColorRect = %Fade


func _ready() -> void:
	_activity_minutes_per_second = float(
		DataLoader.get_section("simulation_config", "clock")["activity_minutes_per_real_second"]
	)
	_routine_minutes_per_second = float(
		DataLoader.get_section("company_rules", "routine")["minutes_per_real_second"]
	)
	_base_move_speed = _player.move_speed
	_player.set_camera_controller(_camera_controller)
	_player.nearest_interactable_changed.connect(_on_nearest_interactable_changed)
	_player.hide()
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_hud.hide()
	_setup_presentation()
	_setup_orbs()
	_setup_social()
	_report_panel.name = "DayReportPanel"
	_report_panel.theme = _shop_panel.theme
	$Ui.add_child(_report_panel)
	$Ui.move_child(_report_panel, _shop_panel.get_index())
	_hud.company_os_requested.connect(_toggle_company_os)
	_hud.travel_requested.connect(_open_travel)
	_hud.chat_requested.connect(_open_chat)
	_hud.get_prompt_anchor = _get_prompt_anchor
	_company_os.travel_requested.connect(_on_travel_requested)
	_company_os.report_requested.connect(_on_report_requested)
	_founder_creator.founder_confirmed.connect(_on_founder_confirmed)
	EventBus.interaction_requested.connect(_on_interaction_requested)
	EventBus.scene_transition_requested.connect(_on_scene_transition_requested)
	EventBus.floor_transition_requested.connect(_on_floor_transition_requested)
	EventBus.real_estate_changed.connect(_on_real_estate_changed)
	EventBus.game_review_published.connect(_on_game_review_published)
	_company_os.new_project_requested.connect(_on_new_project_requested)
	_activity_menu.station_requested.connect(_on_station_requested)
	_debug_panel.station_requested.connect(_on_station_requested)
	_new_project_panel.closed.connect(_on_new_project_closed)
	_build_palette.item_selected.connect(_on_build_item_selected)
	_build_palette.area_selected.connect(_on_build_area_selected)
	_build_palette.move_selected.connect(_on_build_move_selected)
	_build_palette.break_area_requested.connect(_on_build_break_area_requested)
	_build_palette.fill_requested.connect(_on_build_fill_requested)
	_build_palette.closed.connect(_set_build_mode.bind(false))
	_debug_panel.teleport_requested.connect(_on_debug_teleport_requested)
	_founder_creator.back_requested.connect(_show_main_menu)
	_main_menu.new_game_requested.connect(_on_new_game_requested)
	_main_menu.continue_requested.connect(_on_load_requested)
	_main_menu.load_requested.connect(_on_load_requested)
	_main_menu.quit_requested.connect(_on_quit_requested)
	_pause_menu.save_requested.connect(_on_save_requested)
	_pause_menu.load_requested.connect(_on_load_requested)
	_pause_menu.main_menu_requested.connect(_on_main_menu_requested)
	_pause_menu.quit_requested.connect(_on_quit_requested)
	EventBus.month_passed.connect(_on_month_passed)
	_show_main_menu()


func _exit_tree() -> void:
	SimulationClock.stop()
	GameSession.end_current()


func _process(delta: float) -> void:
	var session: GameSession = GameSession.current
	if session == null:
		return
	if _is_autosave_due and not _is_transitioning and session.dialogue == null:
		_write_autosave()
	if _is_report_due(session) and _can_open_panel():
		_report_panel.open_unseen()
	var is_interrupted: bool = _is_transitioning or _get_open_panel() != null or session.dialogue != null or is_building()
	var is_free: bool = not is_interrupted and session.activity == null
	if is_free != SimulationClock.is_running:
		if is_free:
			SimulationClock.start()
		else:
			SimulationClock.stop()
	if is_free != _player.is_input_enabled:
		_player.is_input_enabled = is_free
		_camera_controller.is_input_enabled = is_free
		_hud.set_dock_visible(is_free)
		_update_prompt()
	if session.activity != null and not is_interrupted:
		_advance_activity(delta, session)
	_update_player(session)
	_update_city(session)
	_seconds_since_story += delta
	if _seconds_since_story >= STORY_SECONDS and not _is_transitioning:
		_seconds_since_story = 0.0
		_update_story(session)


func _input(event: InputEvent) -> void:
	if _loading_screen.visible:
		get_viewport().set_input_as_handled()
		return
	if GameSession.current == null:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			if _founder_creator.visible:
				_show_main_menu()
			else:
				_main_menu.cancel()
		return
	if event.is_action_pressed("toggle_company_os"):
		get_viewport().set_input_as_handled()
		_toggle_company_os()
	elif event.is_action_pressed("toggle_build_mode") and _is_typing_free():
		get_viewport().set_input_as_handled()
		_set_build_mode(not is_building())
	elif _is_key(event, TRAVEL_KEY) and _is_typing_free() and (_can_open_panel() or _company_os.visible):
		get_viewport().set_input_as_handled()
		_open_travel()
	elif event is InputEventKey and _can_gesture() and _is_gesture(event as InputEventKey):
		get_viewport().set_input_as_handled()
	elif OS.is_debug_build() and _is_key(event, DEBUG_KEY):
		get_viewport().set_input_as_handled()
		_toggle_debug_panel()
	elif _report_panel.visible and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_report_panel.close()
	elif event.is_action_pressed("ui_cancel"):
		if _get_open_panel() != null:
			get_viewport().set_input_as_handled()
			_get_open_panel().cancel()
		elif is_building():
			get_viewport().set_input_as_handled()
			_set_build_mode(false)
		elif _can_open_panel():
			get_viewport().set_input_as_handled()
			_pause_menu.open()


func start_game(founder_name: String, background_id: String, appearance: Dictionary) -> void:
	var session: GameSession = GameSession.start_new(founder_name, background_id, appearance, randi())
	_show_world(session)
	var start: Dictionary = DataLoader.get_section("locations", "start")
	enter_location(str(start["location_id"]), str(start["spawn_point_id"]))


func _show_world(session: GameSession) -> void:
	_player.set_appearance(session.founder.appearance)
	_founder_creator.hide()
	_main_menu.close()
	_pause_menu.close()
	_player.show()
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_hud.show()


## Swaps the location at once. Without a spawn point the caller places the player. Doors go through EventBus.scene_transition_requested to get a fade.
func enter_location(
	location_id: String, spawn_point_id: String, building_id: String = "", floor_index: int = SceneManager.LOBBY_FLOOR
) -> void:
	var location: WorldLocation = _scene_manager.change_location(location_id, building_id, floor_index)
	if location == null:
		return
	_location_id = location_id
	_building_id = building_id
	GameSession.current.travel.arrive(location_id, building_id, floor_index)
	if not spawn_point_id.is_empty():
		_player.teleport(location.get_spawn_position(spawn_point_id))
	_sound.enter_location(location_id)
	_apply_effects_quality(location)
	_camera_controller.size_follow = location.camera_follow_size
	_camera_controller.follow_anchor = location.global_position
	_camera_controller.follow_anchor_weight = location.camera_anchor_weight
	_visit_city(location as CityLocation)
	_camera_controller.follow(_player)
	_camera_controller.snap_to_target()
	if location is OfficeFloor:
		_visit_office(building_id, floor_index)
		_prepare_building(location as OfficeFloor)
	_orbs.enter(location as OfficeFloor)
	_social.enter()
	_hud.set_location_name(_describe_location(location_id, building_id, floor_index))
	_hud.refresh()


func _get_open_panel() -> ModalPanel:
	for panel: ModalPanel in [
		_review_panel, _awards_panel, _company_os, _shop_panel, _activity_menu, _building_panel, _new_project_panel,
		_community_panel, _report_panel,
		_debug_panel, _pause_menu
	] as Array[ModalPanel]:
		if panel.visible:
			return panel
	return null


func _is_key(event: InputEvent, wanted: Key) -> bool:
	var key: InputEventKey = event as InputEventKey
	return key != null and key.pressed and not key.echo and key.physical_keycode == wanted


func _toggle_debug_panel() -> void:
	if _debug_panel.visible:
		_debug_panel.close()
	elif _can_open_panel():
		_debug_panel.open()


func _can_open_panel() -> bool:
	return (
		_get_open_panel() == null and not _is_transitioning and not is_building()
		and GameSession.current.dialogue == null
	)


## The key and the dock button take out the phone. Desks and terminals open their own pages.
func _toggle_company_os() -> void:
	if _company_os.visible:
		_company_os.close()
	elif _can_open_panel():
		_company_os.open_station(AccessRules.get_default_station_id())


## The travel key and its dock button. Pressing the key again puts the phone away.
func _open_travel() -> void:
	if _company_os.visible:
		_company_os.close()
	elif _can_open_panel():
		_company_os.open_travel()


## A click on a message or on the mission takes out the phone on that conversation.
func _open_chat(contact_id: String) -> void:
	if _can_open_panel():
		_company_os.open_chat(contact_id)


## Ticks off what the player did and tells about messages nobody has read yet.
func _update_story(session: GameSession) -> void:
	session.story.update()
	# A computer fills the screen, so its news waits until the founder stands up.
	if _company_os.visible and not _company_os.is_phone():
		return
	var chat: ChatEngine = session.story.chat
	for news: Dictionary in chat.take_news():
		_hud.show_message(chat.get_contact(str(news["contact_id"])), str(news["text"]))
		_sound.play("info")


## A routine of several days is not stopped every midnight. Its days are told together when it ends.
func _is_report_due(session: GameSession) -> bool:
	if not session.reports.has_unseen():
		return false
	if not GameSettings.is_on(DayReportPanel.SETTING):
		session.reports.mark_seen()
		return false
	return session.activity == null or session.activity.kind != ActivityData.ROUTINE


func _on_report_requested(day_number: int) -> void:
	_company_os.close()
	_report_panel.open_day(day_number)


func _on_travel_requested(mode_id: String, destination_id: String) -> void:
	_company_os.close()
	_sound.play("travel")
	_fade_to(_travel.bind(mode_id, destination_id))


func _travel(mode_id: String, destination_id: String) -> void:
	var session: GameSession = GameSession.current
	var destination: Dictionary = session.travel.get_destination(mode_id, destination_id)
	if not session.travel_to(mode_id, destination_id):
		return
	var building_id: String = destination["building_id"]
	# A company can go bankrupt while the founder is on the way to it.
	if not building_id.is_empty() and session.operations.get_floor_tenant(building_id, int(destination["floor_index"])).is_empty():
		enter_location(SceneManager.LOBBY_LOCATION, "from_street", building_id)
		return
	enter_location(
		str(destination["location_id"]), str(destination["spawn_point_id"]), building_id, int(destination["floor_index"])
	)


## Stations of an office floor belong to whoever works on it.
func _open_station(station_id: String) -> void:
	var entity_id: String = ""
	var office: OfficeFloor = _get_office()
	if office != null:
		entity_id = GameSession.current.operations.get_floor_tenant(office.building_id, office.floor_index)
	elif GameSession.current.operations.company != null:
		# Only the debug menu opens an office terminal away from its floor.
		entity_id = GameSession.current.operations.company.company_id
	_company_os.open_station(station_id, entity_id)


## Asked for from another window, which closes first.
func _on_station_requested(station_id: String) -> void:
	_activity_menu.close()
	_debug_panel.close()
	if _can_open_panel():
		_open_station(station_id)


func _advance_activity(delta: float, session: GameSession) -> void:
	if SimulationClock.speed_multiplier <= 0.0:
		return
	var is_routine: bool = session.activity.kind == ActivityData.ROUTINE
	_accumulated_activity_minutes += delta * (_routine_minutes_per_second if is_routine else _activity_minutes_per_second)
	while _accumulated_activity_minutes >= 1.0 and session.activity != null and not _is_report_due(session):
		_accumulated_activity_minutes -= 1.0
		SimulationClock.advance_minutes(1)
	if session.activity == null:
		_accumulated_activity_minutes = 0.0
		_hud.refresh()


func _update_player(session: GameSession) -> void:
	var is_burned_out: bool = session.founder.is_burned_out()
	var burnout_speed: float = float(
		DataLoader.get_section("simulation_config", "founder")["burnout"]["move_speed_mult"]
	)
	_player.move_speed = _base_move_speed * (burnout_speed if is_burned_out else 1.0)
	var can_run: bool = _scene_manager.get_location() is CityLocation and not is_burned_out
	_player.run_multiplier = (
		float(DataLoader.get_section(CityMap.CATALOG_NAME, "player")["run_multiplier"]) if can_run else 1.0
	)
	var animation: StringName = &"burnout" if is_burned_out else &"idle"
	var is_sleeping: bool = false
	if session.activity != null:
		is_sleeping = session.activity.kind == ActivityData.SLEEP
		if session.activity.kind == ActivityData.WORK:
			animation = &"typing"
	_player.visible = not is_sleeping
	_sleep_shade.color.a = SLEEP_SHADE_ALPHA if is_sleeping else 0.0
	_social.set_founder_idle(animation == &"idle" and _player.is_input_enabled)
	if _player.resting_animation != animation:
		_player.set_resting_animation(animation)


func _update_prompt() -> void:
	var interactable: InteractableComponent = _player.get_nearest_interactable()
	_hud.set_prompt(interactable.prompt if interactable != null and _player.is_input_enabled else "")


## Outdoors there is room to run, and the view can be turned. Null is every other place.
func _visit_city(city: CityLocation) -> void:
	var plan: Dictionary = DataLoader.get_catalog(CityMap.CATALOG_NAME)
	_camera_controller.set_free_view(plan["camera"] if city != null else {})
	_hud.set_outdoors(city != null)
	if city == null:
		return
	city.visitor = _player
	city.area_changed.connect(_on_area_changed)
	_update_city(GameSession.current)
	GameSession.current.travel.area_id = CityMap.get_area_id(city.get_visitor_place())


## The map of the travel page shows where the founder walks.
func _update_city(session: GameSession) -> void:
	var city: CityLocation = _scene_manager.get_location() as CityLocation
	if city != null and city.visitor != null:
		session.travel.map_place = city.get_visitor_place()


func _on_area_changed(area_id: String) -> void:
	GameSession.current.travel.area_id = area_id
	_hud.set_location_name(CityMap.get_area_name(area_id))


## Screen position right above the head of the founder.
func _get_prompt_anchor() -> Vector2:
	var head: Vector3 = _player.global_position + Vector3.UP * (_player.body_height + PROMPT_GAP)
	return _camera_controller.get_camera().unproject_position(head)


func _use(source: InteractableComponent) -> void:
	var use_point: Marker3D = source.get_use_point()
	if use_point != null:
		_player.teleport(use_point.global_position)
	_player.set_facing_left(source.use_facing_left)


func _open_door(payload_id: String) -> void:
	var location_id: String = payload_id.get_slice(InteractableComponent.DOOR_SEPARATOR, 0)
	var spawn_point_id: String = payload_id.get_slice(InteractableComponent.DOOR_SEPARATOR, 1)
	if SceneManager.is_open(location_id, GameState.world_clock.hour):
		EventBus.scene_transition_requested.emit(location_id, spawn_point_id)
		return
	var entry: Dictionary = SceneManager.find_location(location_id)
	EventBus.market_alert_posted.emit(
		GameSession.SEVERITY_WARNING, "%s is closed" % entry["name"],
		"Open from %02d:00 to %02d:00." % [int(entry["open_hour"]), int(entry["close_hour"])]
	)


func _talk_to(npc_id: String) -> void:
	if not GameSession.current.start_dialogue(npc_id):
		return
	var actor: BaseActor3D = _scene_manager.get_location().get_npc_actor(npc_id)
	if actor == null:
		return
	_player.face_towards(actor.global_position)
	actor.face_towards(_player.global_position)
	_camera_controller.focus_dialogue(actor)


func _on_founder_confirmed(founder_name: String, background_id: String, appearance: Dictionary) -> void:
	_run_loading(
		str(DataLoader.get_section("locations", "start")["location_id"]),
		start_game.bind(founder_name, background_id, appearance)
	)


func _on_nearest_interactable_changed(_interactable: InteractableComponent) -> void:
	_update_prompt()


func _on_interaction_requested(interaction_type: String, payload_id: String, source_node: Node) -> void:
	match interaction_type:
		InteractableComponent.TYPE_DOOR:
			_open_door(payload_id)
		InteractableComponent.TYPE_NPC:
			_talk_to(payload_id)
		InteractableComponent.TYPE_WORKSPACE:
			_use(source_node as InteractableComponent)
			_activity_menu.open_work(payload_id)
		InteractableComponent.TYPE_BED:
			_activity_menu.open_rest(ActivityData.SLEEP)
		InteractableComponent.TYPE_RELAX:
			_use(source_node as InteractableComponent)
			_activity_menu.open_rest(ActivityData.RELAX)
		InteractableComponent.TYPE_SHOP:
			_shop_panel.open_shop(payload_id)
		InteractableComponent.TYPE_BUILDING:
			_sound.play("door")
			_fade_to(enter_location.bind(SceneManager.LOBBY_LOCATION, "from_street", payload_id))
		InteractableComponent.TYPE_ELEVATOR:
			_building_panel.open_building(_building_id, _get_current_floor())
		InteractableComponent.TYPE_LOBBY_EXIT:
			_leave_building()
		InteractableComponent.TYPE_STATION:
			_use(source_node as InteractableComponent)
			_open_station(payload_id)
		InteractableComponent.TYPE_CEREMONY:
			_awards_panel.open_ceremony()
		InteractableComponent.TYPE_TRAVEL:
			_open_travel()
		InteractableComponent.TYPE_COMMUNITY:
			_community_panel.open_event(payload_id)
		InteractableComponent.TYPE_NOTICE:
			var notice: Dictionary = DataLoader.find_entry("locations", "notices", "notice_id", payload_id)
			EventBus.market_alert_posted.emit(GameSession.SEVERITY_INFO, str(notice["title"]), str(notice["text"]))
		_:
			push_error("GameRoot: unknown interaction type '%s'" % interaction_type)


func _on_scene_transition_requested(target_scene_id: String, spawn_point_id: String) -> void:
	_fade_to(enter_location.bind(target_scene_id, spawn_point_id))


func _on_floor_transition_requested(building_id: String, floor_index: int) -> void:
	var location_id: String = SceneManager.OFFICE_LOCATION
	if floor_index == SceneManager.LOBBY_FLOOR:
		location_id = SceneManager.LOBBY_LOCATION
	_fade_to(enter_location.bind(location_id, "from_elevator", building_id, floor_index))


func _fade_to(change: Callable) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	var fade_out: Tween = create_tween()
	fade_out.tween_property(_fade, "color:a", 1.0, FADE_SECONDS)
	await fade_out.finished
	change.call()
	var fade_in: Tween = create_tween()
	fade_in.tween_property(_fade, "color:a", 0.0, FADE_SECONDS)
	await fade_in.finished
	_is_transitioning = false


# --- Office buildings --------------------------------------------------------------------------


## The laptop follows the founder to the company whose office they enter, and the team notices.
func _visit_office(building_id: String, floor_index: int) -> void:
	var operations: CompanyOperations = GameSession.current.operations
	var tenant: CompanyData = GameState.holding.get_company(operations.get_floor_tenant(building_id, floor_index))
	if tenant != null:
		operations.manage_company(tenant.company_id)
		operations.walk_floor(tenant)


func _prepare_building(office: OfficeFloor) -> void:
	office.set_visitor(_player)
	office.build_grid.preview_changed.connect(_build_palette.show_preview)
	office.build_grid.layout_changed.connect(_build_palette.refresh)


func is_building() -> bool:
	return _build_palette.visible


func _get_office() -> OfficeFloor:
	return _scene_manager.get_location() as OfficeFloor


func _get_current_floor() -> int:
	return _get_office().floor_index if _get_office() != null else SceneManager.LOBBY_FLOOR


func _describe_location(location_id: String, building_id: String, floor_index: int) -> String:
	if location_id == CityMap.get_location_id():
		return CityMap.get_area_name(GameSession.current.travel.area_id)
	if building_id.is_empty():
		return str(SceneManager.find_location(location_id)["name"])
	var building_name: String = GameState.real_estate.get_building(building_id).building_name
	return building_name if floor_index == SceneManager.LOBBY_FLOOR else "%s, Floor %d" % [building_name, floor_index + 1]


func _leave_building() -> void:
	var entrance: Dictionary = DataLoader.find_entry("locations", "building_entrances", "building_id", _building_id)
	EventBus.scene_transition_requested.emit(str(entrance["location_id"]), "from_%s" % _building_id)


func _is_typing_free() -> bool:
	return not get_viewport().gui_get_focus_owner() is LineEdit


func _set_build_mode(is_active: bool) -> void:
	var office: OfficeFloor = _get_office()
	var session: GameSession = GameSession.current
	if is_active:
		if office == null or _get_open_panel() != null or session.activity != null or _is_transitioning:
			return
		if session.operations.get_floor_tenant(office.building_id, office.floor_index).is_empty():
			return
		_build_palette.assign_floor(office.building_id, office.floor_index)
		_build_revision = GameState.real_estate.get_floor(office.building_id, office.floor_index).get_revision()
	if office != null and office.build_grid != null:
		office.build_grid.set_active(is_active)
		_camera_controller.size_overview = office.get_overview_size()
		_camera_controller.overview_center = office.get_overview_center()
		if not is_active:
			_free_player(office)
	_build_palette.set_open(is_active)
	EventBus.build_mode_toggled.emit(is_active)


## Whoever walls the founder in finds them back at the elevator.
func _free_player(office: OfficeFloor) -> void:
	var revision: int = GameState.real_estate.get_floor(office.building_id, office.floor_index).get_revision()
	if revision != _build_revision and office.is_stuck_at(_player.global_position):
		_player.teleport(office.get_spawn_position("from_elevator"))


func _on_build_item_selected(item_id: String) -> void:
	if _get_office() != null:
		_get_office().build_grid.select_item(item_id)


func _on_build_area_selected(type_id: String) -> void:
	if _get_office() != null:
		_get_office().build_grid.select_area(type_id)


func _on_build_move_selected() -> void:
	if _get_office() != null:
		_get_office().build_grid.select_move()


func _on_build_break_area_requested() -> void:
	if _get_office() != null:
		_get_office().build_grid.build_break_area()


func _on_build_fill_requested(item_id: String) -> void:
	if _get_office() != null:
		_get_office().build_grid.fill(item_id)


## Nobody can stay on a floor that was just sold, vacated or seized.
func _on_real_estate_changed(building_id: String, floor_index: int, ownership_mode: String) -> void:
	var office: OfficeFloor = _get_office()
	if office == null or ownership_mode not in [
		CompanyOperations.OWNERSHIP_VACANT, CompanyOperations.OWNERSHIP_IDLE, CompanyOperations.OWNERSHIP_SUBLEASED
	]:
		return
	if office.building_id == building_id and office.floor_index == floor_index:
		_set_build_mode(false)
		_building_panel.close()
		_on_floor_transition_requested.call_deferred(building_id, SceneManager.LOBBY_FLOOR)


# --- Company panels ----------------------------------------------------------------------------


func _on_new_project_requested() -> void:
	_company_os.close()
	_new_project_panel.open()


func _on_new_project_closed() -> void:
	_company_os.open()


## Launches by a CEO on autopilot only leave a notification.
func _on_game_review_published(project_id: String, _critic_score: float, _quotes: Array[String]) -> void:
	var studio: CompanyData = GameSession.current.operations.find_project_owner(project_id)
	if studio == null or studio.autopilot_enabled:
		return
	_company_os.close()
	_sound.play("launch")
	_review_panel.open_project(project_id)


# --- Debug -------------------------------------------------------------------------------------


## Arrives at the first spawn point of the place. A running activity belongs to the old place.
func _on_debug_teleport_requested(location_id: String, building_id: String) -> void:
	GameSession.current.stop_activity()
	var scene: PackedScene = load(str(SceneManager.find_location(location_id)["scene"])) as PackedScene
	var preview: Node = scene.instantiate()
	var spawn_point_id: String = preview.get_node(WorldLocation.SPAWN_POINTS_NODE).get_child(0).name
	preview.free()
	_fade_to(enter_location.bind(location_id, spawn_point_id, building_id))


# --- Sound, effects and preferences ------------------------------------------------------------


func _setup_presentation() -> void:
	GameSettings.load_settings()
	_sound.name = "SoundDirector"
	add_child(_sound)
	_sound.set_player(_player)
	_sound.adopt_buttons($Ui)
	_celebration.name = "Celebration"
	$Ui.add_child(_celebration)
	_main_menu.settings_changed.connect(_apply_settings)
	_pause_menu.settings_changed.connect(_apply_settings)
	_apply_settings()


## Orbs fly over the world and the HUD, but below every window.
func _setup_orbs() -> void:
	_orb_layer.name = "OrbLayer"
	$Ui.add_child(_orb_layer)
	$Ui.move_child(_orb_layer, _hud.get_index() + 1)
	_orb_layer.project = func(place: Vector3) -> Vector2: return _camera_controller.get_camera().unproject_position(place)
	_orb_layer.get_target = _hud.get_orb_target
	add_child(_orbs)
	_orbs.setup(_orb_layer)
	_orbs.get_founder_place = func() -> Vector3: return _player.global_position + Vector3.UP * _player.body_height
	_orbs.play_sound = _sound.play
	_hud.set_points_in_flight(_orbs.get_waiting)
	_orb_layer.arrived.connect(func(_type_id: String) -> void: _hud.mark_outdated())


## Gestures of the founder and the window of a community meeting.
func _setup_social() -> void:
	_social.name = "SocialDirector"
	add_child(_social)
	_social.get_location = _scene_manager.get_location
	_social.setup(_player)
	_community_panel.name = "CommunityPanel"
	_community_panel.theme = _shop_panel.theme
	$Ui.add_child(_community_panel)
	$Ui.move_child(_community_panel, _shop_panel.get_index())
	_community_panel.took_part.connect(
		func(animation: StringName) -> void: _player.express(animation, CommunityPanel.GESTURE_SECONDS)
	)


func _can_gesture() -> bool:
	return _can_open_panel() and _player.is_input_enabled and _is_typing_free()


func _is_gesture(key: InputEventKey) -> bool:
	return key.pressed and not key.echo and _social.handle_key(key.physical_keycode)


func _apply_settings() -> void:
	_sound.apply_settings()
	if _scene_manager.get_location() != null:
		_apply_effects_quality(_scene_manager.get_location())
	var wants_fullscreen: bool = GameSettings.is_on("fullscreen")
	# Only touched when it differs, so a maximized window stays maximized.
	if (get_window().mode == Window.MODE_FULLSCREEN) != wants_fullscreen:
		get_window().mode = Window.MODE_FULLSCREEN if wants_fullscreen else Window.MODE_WINDOWED


## Switches the expensive effects of the location, so the game also runs on slow computers.
func _apply_effects_quality(location: WorldLocation) -> void:
	var world: WorldEnvironment = location.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world != null:
		world.environment.ssao_enabled = GameSettings.is_on("rich_effects")
		world.environment.glow_enabled = GameSettings.is_on("rich_effects")


# --- Saving ------------------------------------------------------------------------------------


func get_place() -> Dictionary:
	return {
		"location_id": _location_id, "building_id": _building_id, "floor_index": _get_current_floor(),
		"position": _player.global_position,
	}


## Continues a game read by SaveManager.read_slot.
func load_game(content: Dictionary) -> void:
	var place: Dictionary = SaveManager.apply(content)
	_accumulated_activity_minutes = 0.0
	_is_autosave_due = false
	_show_world(GameSession.current)
	enter_location(str(place["location_id"]), "", str(place["building_id"]), int(place["floor_index"]))
	_player.teleport(place["position"])
	_camera_controller.snap_to_target()


func _on_save_requested(slot_id: String) -> void:
	var is_saved: bool = SaveManager.save_game(slot_id, get_place())
	_pause_menu.show_message("Game saved." if is_saved else SaveManager.last_error, not is_saved)


## Asked for by the main menu without a running game, and by the pause menu with one.
func _on_load_requested(slot_id: String) -> void:
	var content: Dictionary = SaveManager.read_slot(slot_id)
	if content.is_empty():
		var menu: MenuScreen = _main_menu if GameSession.current == null else _pause_menu
		menu.show_message(SaveManager.last_error, true)
		return
	_run_loading(str(content["place"]["location_id"]), load_game.bind(content))


# --- Main menu and loading ---------------------------------------------------------------------


func _show_main_menu() -> void:
	_founder_creator.hide()
	_main_menu.open()
	_sound.enter_menu()


func _on_new_game_requested() -> void:
	_main_menu.close()
	_founder_creator.show()


## Covers the screen, loads the location in the background and then calls change to build the world.
func _run_loading(location_id: String, change: Callable) -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	var entry: Dictionary = SceneManager.find_location(location_id)
	await _loading_screen.run(str(entry["scene"]), str(entry["name"]), change)
	_is_transitioning = false


## Starts the scene over, which also ends the session.
func _on_main_menu_requested() -> void:
	_pause_menu.close()
	_fade_to(get_tree().reload_current_scene)


func _on_quit_requested() -> void:
	get_tree().quit()


func _on_month_passed(_month: int, _year: int) -> void:
	_is_autosave_due = true


func _write_autosave() -> void:
	_is_autosave_due = false
	if not SaveManager.save_game(SaveManager.get_autosave_id(), get_place()):
		EventBus.market_alert_posted.emit(GameSession.SEVERITY_WARNING, "Autosave failed", SaveManager.last_error)
