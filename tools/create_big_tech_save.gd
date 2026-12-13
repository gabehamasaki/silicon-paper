extends SceneTree
## Writes the playtest save with departments that ships with the project.
## Usage: godot --headless --path . --script res://tools/create_big_tech_save.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# Loaded here, because autoload names resolve only after startup.
	var save_manager: GDScript = load("res://src/core/save/save_manager.gd") as GDScript
	save_manager.set("directory", "user://test_saves")
	var builder: RefCounted = (load("res://tools/big_tech_save_builder.gd") as GDScript).new()
	var root_scene: Node = (load("res://src/world/main/game_root.tscn") as PackedScene).instantiate()
	root.add_child(root_scene)
	var is_ok: bool = builder.call("build")
	print("Problems: %s" % [builder.get("problems")])
	root_scene.call("_show_world", (load("res://src/core/game_session.gd") as GDScript).get("current"))
	root_scene.call("enter_location", "office_floor", "from_elevator", builder.get("SKYSCRAPER"), 0)
	for company: RefCounted in root.get_node("GameState").get("holding").companies:
		print("%s: %d people, %d departments, cash %d" % [
			company.get("company_name"), company.call("get_headcount"), (company.get("departments") as Array).size(),
			company.get("cash"),
		])
	is_ok = is_ok and bool(save_manager.call("write_file", builder.get("PATH"), root_scene.call("get_place")))
	print("Saved: %s" % is_ok)
	root_scene.free()
	quit(0 if is_ok else 1)
