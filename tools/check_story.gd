extends SceneTree
## Checks data/chat and data/missions.json and lists every mistake in words. For writers.
## Usage: godot --headless --path . --script res://tools/check_story.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# Loaded here, because autoload names resolve only after startup.
	var loader: Node = root.get_node("DataLoader")
	var problems: Array[String] = []
	problems.assign(loader.call("get_load_errors"))
	if problems.is_empty():
		var art: GDScript = load("res://src/ui/common/chat_art.gd") as GDScript
		var validator: GDScript = load("res://src/core/engines/story_validator.gd") as GDScript
		problems.assign(validator.call("find_problems", art.call("get_sticker_ids")))
	for problem: String in problems:
		print("  - %s" % problem)
	print("%d problem(s) found." % problems.size() if not problems.is_empty() else "The story files are fine.")
	quit(0 if problems.is_empty() else 1)
