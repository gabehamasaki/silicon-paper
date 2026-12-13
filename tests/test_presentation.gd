extends HeadlessTestCase
## Sound, confetti and preferences: every file exists and every rule reaches the engine.

const BUS_SFX: String = "Sfx"

var _director: SoundDirector


func before_each() -> void:
	SimulationClock.stop()
	DirAccess.make_dir_recursive_absolute(GameSettings.path.get_base_dir())
	if FileAccess.file_exists(GameSettings.path):
		DirAccess.remove_absolute(GameSettings.path)
	GameSettings.load_settings()


func test_every_sound_has_a_file() -> bool:
	var config: Dictionary = DataLoader.get_catalog("audio_config")
	for group: String in ["sounds", "tracks"]:
		for sound_id: String in config[group]:
			var stream: AudioStreamWAV = load(str(config[group][sound_id]["path"])) as AudioStreamWAV
			check(stream != null and stream.get_length() > 0.0, "%s plays something" % sound_id)
	for sound_id: String in (config["alert_sounds"] as Dictionary).values():
		check((config["sounds"] as Dictionary).has(sound_id), "Alerts know %s" % sound_id)
	var scenes: Array = (config["scenes"] as Dictionary).values()
	scenes.append(config["default_scene"])
	scenes.append(config["menu_scene"])
	for scene: Dictionary in scenes:
		check_equal(config["tracks"][scene["music"]]["bus"], "Music", "Music is music")
		check_equal(config["tracks"][scene["ambience"]]["bus"], "Ambience", "Surroundings are surroundings")
	for location_id: String in config["scenes"]:
		check(not SceneManager.find_location(location_id).is_empty(), "%s exists" % location_id)
	return true


func test_sounds_follow_the_game() -> bool:
	_add_director()
	_director.enter_location("district_street")
	var street: String = _director.get_track_id("Ambience")
	_director.enter_location("interior_byte_and_brew")
	check(_director.get_track_id("Ambience") != street, "The cafe sounds different from the street")
	check(_director.play("launch"), "The first launch is heard")
	check(not _director.play("launch"), "The second one right after is not")
	var button: Button = Button.new()
	tree.root.add_child(button)
	button.pressed.emit()
	check(_director._last_played.has("click"), "Buttons click on their own")
	EventBus.market_alert_posted.emit(GameSession.SEVERITY_DANGER, "Test", "Test")
	check(_director._last_played.has("danger"), "Bad news sounds bad")
	button.free()
	_director.free()
	return true


func test_settings_reach_the_buses_and_the_disk() -> bool:
	_add_director()
	var bus: int = AudioServer.get_bus_index(BUS_SFX)
	GameSettings.set_value("sfx_volume", 0.0)
	_director.apply_settings()
	check(AudioServer.is_bus_mute(bus), "Zero is silent")
	GameSettings.set_value("sfx_volume", 50.0)
	GameSettings.set_value("rich_effects", false)
	_director.apply_settings()
	check(not AudioServer.is_bus_mute(bus) and is_equal_approx(AudioServer.get_bus_volume_db(bus), linear_to_db(0.5)), "Half is half")
	check(GameSettings.save(), "The preferences are written")
	GameSettings.load_settings()
	check_equal(GameSettings.get_percent("sfx_volume"), 50.0, "And read again")
	check(not GameSettings.is_on("rich_effects"), "Toggles as well")
	_director.free()
	return true


func test_broken_settings_fall_back() -> bool:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(GameSettings.SECTION, "music_volume", "loud")
	file.set_value(GameSettings.SECTION, "sfx_volume", 900)
	file.set_value(GameSettings.SECTION, "fullscreen", "maybe")
	file.save(GameSettings.path)
	GameSettings.load_settings()
	check_equal(GameSettings.get_percent("music_volume"), 55.0, "Words are not a volume")
	check_equal(GameSettings.get_percent("sfx_volume"), 100.0, "Too loud becomes loud")
	check(not GameSettings.is_on("fullscreen"), "Maybe is no")
	return true


func test_confetti_is_only_for_own_hits() -> bool:
	var session: GameSession = GameSession.start_new("Test Founder", "garage_hacker", {}, 2)
	var company: CompanyData = session.operations.adopt_company("Confetti", "games", 100000.0, 5.0)
	var celebration: Celebration = Celebration.new()
	tree.root.add_child(celebration)
	EventBus.project_launched.emit(company.company_id, "project", 10.0)
	check_equal(celebration.get_child_count(), 0, "A flop stays quiet")
	EventBus.project_launched.emit("somebody_else", "project", 99.0)
	check_equal(celebration.get_child_count(), 0, "So do hits of others")
	EventBus.project_launched.emit(company.company_id, "project", 99.0)
	check_equal(celebration.get_child_count(), Celebration.COLORS.size(), "A hit gets confetti")
	celebration.free()
	return true


func test_the_menu_changes_settings() -> bool:
	var root: GameRoot = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate() as GameRoot
	tree.root.add_child(root)
	root.load_game(SaveManager.read_slot("prepared_group"))
	root._pause_menu.open()
	root._pause_menu.open_page(MenuScreen.PAGE_SETTINGS)
	var slider: HSlider = root._pause_menu.find_children("*", "HSlider", true, false)[0] as HSlider
	slider.value = 20.0
	check_equal(GameSettings.get_percent("music_volume"), 20.0, "The slider sets the music")
	root._pause_menu.close()
	GameSettings.load_settings()
	check_equal(GameSettings.get_percent("music_volume"), 20.0, "Closing the menu keeps it")
	GameSettings.set_value("rich_effects", false)
	root._apply_settings()
	var world: WorldEnvironment = root._scene_manager.get_location().get_node("WorldEnvironment") as WorldEnvironment
	check(not world.environment.glow_enabled, "Effects can be turned off")
	root.free()
	return true


func _add_director() -> void:
	_director = SoundDirector.new()
	tree.root.add_child(_director)
