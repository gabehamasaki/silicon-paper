extends SceneTree
## Mandatory verification gate. Exits with 0 only if every suite and the brand audit pass.
## Usage: godot --headless --path . --script res://tests/run_headless_tests.gd

const TESTS_DIRECTORY: String = "res://tests"
const BRAND_AUDIT_PATH: String = "res://tests/test_no_real_brands.gd"
const ERROR_LOGGER_PATH: String = "res://tests/support/script_error_logger.gd"
const TIMEOUT_SECONDS: float = 480.0

var _passed_count: int = 0
var _failed_count: int = 0
var _error_logger: Logger


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	create_timer(TIMEOUT_SECONDS).timeout.connect(_on_timeout)
	# Suites are loaded here instead of preloaded, because autoload names resolve only after startup.
	await process_frame
	_error_logger = (load(ERROR_LOGGER_PATH) as GDScript).new()
	OS.add_logger(_error_logger)
	# Keeps the saves and settings of the player out of reach.
	(load("res://src/core/save/save_manager.gd") as GDScript).set("directory", "user://test_saves")
	(load("res://src/core/settings/game_settings.gd") as GDScript).set("path", "user://test_saves/settings.cfg")
	for file_name: String in DirAccess.get_files_at(TESTS_DIRECTORY):
		var script_path: String = TESTS_DIRECTORY.path_join(file_name)
		if file_name.begins_with("test_") and file_name.get_extension() == "gd" and script_path != BRAND_AUDIT_PATH:
			await _run_suite(script_path)
	_run_brand_audit()
	print("\nResult: %d passed, %d failed" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 and _passed_count > 0 else 1)


func _run_suite(script_path: String) -> void:
	print("\n%s" % script_path.get_file())
	var script: GDScript = load(script_path) as GDScript
	if script == null or not script.can_instantiate():
		_report("load", ["Suite does not compile. On a fresh checkout run: godot --headless --path . --import"])
		return
	var suite: Object = script.new()
	if not suite is RefCounted or not suite.has_method("before_each"):
		_report("load", ["Suite must extend HeadlessTestCase"])
		return
	suite.set("tree", self)
	var test_count: int = 0
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		if not method_name.begins_with("test_"):
			continue
		test_count += 1
		suite.set("failures", [] as Array[String])
		suite.set("assertion_count", 0)
		suite.call("before_each")
		var completed: Variant = await suite.call(method_name)
		var failures: Array[String] = suite.get("failures")
		if not completed is bool or completed != true:
			failures.append("Test aborted before its final `return true`")
		elif int(suite.get("assertion_count")) == 0:
			failures.append("Test made no assertions")
		failures.append_array(_error_logger.call("take_errors"))
		_report(method_name, failures)
	if test_count == 0:
		_report("load", ["Suite contains no test_* methods"])


func _run_brand_audit() -> void:
	print("\n%s" % BRAND_AUDIT_PATH.get_file())
	var script: GDScript = load(BRAND_AUDIT_PATH) as GDScript
	if script == null or not script.can_instantiate():
		_report("load", ["Brand audit does not compile"])
		return
	var violations: Variant = script.call("run_audit")
	if violations is Array:
		_report("run_audit", violations)
	else:
		_report("run_audit", ["Brand audit aborted"])


func _report(test_name: String, failures: Array) -> void:
	if failures.is_empty():
		_passed_count += 1
		print("  PASS %s" % test_name)
		return
	_failed_count += 1
	print("  FAIL %s" % test_name)
	for failure: Variant in failures:
		print("       - %s" % failure)


func _on_timeout() -> void:
	print("\nResult: timed out after %s seconds" % TIMEOUT_SECONDS)
	quit(1)
