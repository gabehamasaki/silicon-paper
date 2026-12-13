extends HeadlessTestCase
## Guards the Phase 0 contracts every lane builds on.

const AUTOLOAD_NAMES: Array[String] = ["EventBus", "DataLoader", "GameState", "SimulationClock"]
const INPUT_ACTIONS: Array[String] = [
	"move_forward", "move_back", "move_left", "move_right", "interact", "toggle_company_os", "toggle_build_mode"
]
const WARNING_AS_ERROR: int = 2


func test_autoloads_and_input_actions_exist() -> bool:
	for autoload_name: String in AUTOLOAD_NAMES:
		check(tree.root.has_node(autoload_name), "Autoload %s is missing" % autoload_name)
	for action: String in INPUT_ACTIONS:
		check(InputMap.has_action(action), "Input action %s is missing" % action)
	return true


func test_strict_typing_is_enforced_by_project_settings() -> bool:
	for warning: String in ["untyped_declaration", "inferred_declaration"]:
		var level: int = ProjectSettings.get_setting("debug/gdscript/warnings/%s" % warning)
		check_equal(level, WARNING_AS_ERROR, "GDScript warning %s must be an error" % warning)
	return true


func test_every_script_and_scene_loads() -> bool:
	var scripts: Array[String] = list_files("res://src", "gd")
	check(not scripts.is_empty(), "No scripts found under res://src")
	for path: String in scripts:
		var script: GDScript = load(path) as GDScript
		check(script != null and script.can_instantiate(), "Script does not compile: %s" % path)
	for path: String in list_files("res://src", "tscn"):
		var scene: PackedScene = load(path) as PackedScene
		check(scene != null and scene.can_instantiate(), "Scene does not load: %s" % path)
	return true


func test_event_bus_matches_gdd() -> bool:
	var documented: Array[String] = _extract_signals(FileAccess.get_file_as_string("res://GDD.md"))
	var implemented: Array[String] = _extract_signals(FileAccess.get_file_as_string("res://src/autoload/event_bus.gd"))
	check(not documented.is_empty(), "GDD.md documents no signals")
	check_equal(implemented, documented, "EventBus signals must match GDD.md section 10.2")
	return true


func test_core_is_headless() -> bool:
	var scripts: Array[String] = list_files("res://src/core", "gd")
	check(not scripts.is_empty(), "No scripts found under res://src/core")
	var comment_pattern: RegEx = RegEx.create_from_string("#[^\\n]*")
	var string_pattern: RegEx = RegEx.create_from_string("\"[^\"\\n]*\"")
	var class_pattern: RegEx = RegEx.create_from_string("\\b[A-Z][A-Za-z0-9]+\\b")
	for path: String in scripts:
		var source: String = comment_pattern.sub(FileAccess.get_file_as_string(path), "", true)
		check(not source.contains(".tscn"), "%s references a scene file" % path)
		for result: RegExMatch in class_pattern.search_all(string_pattern.sub(source, "", true)):
			var identifier: String = result.get_string()
			var is_node: bool = ClassDB.class_exists(identifier) and ClassDB.is_parent_class(identifier, "Node")
			check(not is_node, "%s references the node class %s" % [path, identifier])
	check_empty(list_files("res://src/core", "tscn"), "src/core must not contain scenes")
	return true


func _extract_signals(text: String) -> Array[String]:
	var signals: Array[String] = []
	for result: RegExMatch in RegEx.create_from_string("(?m)^signal [^\\r\\n]+").search_all(text):
		signals.append(result.get_string().strip_edges())
	return signals
