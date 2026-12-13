extends HeadlessTestCase
## Starts the project the way F5 does. The engine builds the main scene before the autoloads are
## ready, so mistakes in that order only show up in a real start.


func test_main_scene_starts_without_errors() -> bool:
	var arguments: PackedStringArray = [
		"--headless", "--path", ProjectSettings.globalize_path("res://"), "--quit-after", "10",
		"--log-file", ProjectSettings.globalize_path("user://startup_test.log"),
	]
	var output: Array = []
	check_equal(OS.execute(OS.get_executable_path(), arguments, output, true), 0, "Exit code of the game")
	check(not str(output[0]).contains("ERROR:"), "The game starts with errors:\n%s" % output[0])
	return true
