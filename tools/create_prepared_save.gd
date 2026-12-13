extends SceneTree
## Writes the playtest save that ships with the project.
## Usage: godot --headless --path . --script res://tools/create_prepared_save.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# Loaded here, because autoload names resolve only after startup.
	var builder: RefCounted = (load("res://tools/prepared_save_builder.gd") as GDScript).new()
	var root_scene: Node = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate()
	root.add_child(root_scene)
	# The autosave of the player must stay untouched while the world is open.
	(load("res://src/core/save/save_manager.gd") as GDScript).set("directory", "user://test_saves")
	var is_ok: bool = builder.call("build")
	print("Problems: %s" % [builder.get("problems")])
	root_scene.call("_show_world", (load("res://src/core/game_session.gd") as GDScript).get("current"))
	root_scene.call("enter_location", "office_floor", "from_elevator", "bldg_creative_studios", 0)
	is_ok = is_ok and bool((load("res://src/core/save/save_manager.gd") as GDScript).call(
		"write_file", builder.get("PATH"), root_scene.call("get_place")
	))
	print("Saved: %s" % is_ok)
	root_scene.free()
	quit(0 if is_ok else 1)
