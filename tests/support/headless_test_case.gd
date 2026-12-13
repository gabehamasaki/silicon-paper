class_name HeadlessTestCase
extends RefCounted
## Base class for suites discovered by run_headless_tests.gd.
##
## Every method named test_* is one test. It may await, and it MUST end with `return true`:
## GDScript aborts a function on a runtime error without failing the process, so a missing
## return value is how the runner detects a test that crashed halfway.

var tree: SceneTree
var failures: Array[String] = []
var assertion_count: int = 0


## Runs before each test. Override to prepare state.
func before_each() -> void:
	pass


func check(condition: bool, message: String) -> void:
	assertion_count += 1
	if not condition:
		failures.append(message)


func check_equal(actual: Variant, expected: Variant, message: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [message, expected, actual])


func check_empty(items: Array[String], message: String) -> void:
	check(items.is_empty(), "%s: %s" % [message, "; ".join(items)])


## Recursively lists files below a res:// directory with the given extension.
static func list_files(directory_path: String, extension: String) -> Array[String]:
	var files: Array[String] = []
	for file_name: String in DirAccess.get_files_at(directory_path):
		if file_name.get_extension() == extension:
			files.append(directory_path.path_join(file_name))
	for directory_name: String in DirAccess.get_directories_at(directory_path):
		files.append_array(list_files(directory_path.path_join(directory_name), extension))
	return files
