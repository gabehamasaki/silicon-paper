extends HeadlessTestCase
## Every model named by the data exists, and every rule of data/world_models.json replaces something.

const SCENE_PATH: String = "res://src/world/locations/%s.tscn"
const OFFICE_ID: String = "office_floor"
const MESH_NAMES: Array[String] = ["solid", "glow", "glass", "window"]


func test_every_furniture_item_has_a_model() -> bool:
	var provisional: PackedStringArray = []
	for item: Dictionary in DataLoader.get_entries("furniture", "items"):
		var item_id: String = str(item["item_id"])
		if bool(item.get("provisional", false)):
			provisional.append(item_id)
			continue
		check(ModelLibrary.has_model(item_id), "%s has a model" % item_id)
		var furniture: Node3D = FurnitureBuilder.build(item, true)
		check(furniture.has_node("%s/solid" % item_id), "%s shows its model" % item_id)
		check(not furniture.find_children("*", "StaticBody3D", true, false).is_empty(), "%s still blocks the way" % item_id)
		var size: Vector2 = _get_ground_size(furniture.get_node(item_id) as Node3D)
		var cells: Array = item["footprint"]
		check(size.x <= float(cells[0]) + 0.1 and size.y <= float(cells[1]) + 0.1, "%s fits its cells: %s" % [item_id, size])
		furniture.free()
	for structure: Dictionary in DataLoader.get_entries("furniture", "structures"):
		if bool(structure.get("provisional", false)):
			provisional.append(str(structure["item_id"]))
			continue
		_check_structure(structure)
	print("  Provisional shapes: %s" % (", ".join(provisional) if not provisional.is_empty() else "none"))
	return true


func test_every_rule_finds_its_boxes() -> bool:
	var locations: Dictionary = DataLoader.get_section(ModelDresser.CATALOG_NAME, "locations")
	for location_id: String in locations:
		for rule: Dictionary in locations[location_id]:
			check(ModelLibrary.has_model(str(rule["model"])), "%s exists" % rule["model"])
		# The rooms of an office are built at runtime, see test_office_world.gd.
		if location_id == OFFICE_ID:
			continue
		var location: WorldLocation = (load(SCENE_PATH % location_id) as PackedScene).instantiate() as WorldLocation
		tree.root.add_child(location)
		await tree.process_frame
		await tree.process_frame
		for rule: Dictionary in locations[location_id]:
			_check_rule(location, location_id, rule)
		location.free()
	return true


func test_panes_follow_the_time_of_day() -> bool:
	var street: WorldLocation = (load(SCENE_PATH % "district_street") as PackedScene).instantiate() as WorldLocation
	tree.root.add_child(street)
	await tree.process_frame
	await tree.process_frame
	var cycle: DayNightCycle = street.find_children("*", "DayNightCycle", true, false)[0] as DayNightCycle
	var panes: Array[Node3D] = ModelDresser.find_nodes(street, "Buildings/*/Model_*/window")
	check(panes.size() == 7, "Every building of the street has lit panes")
	for pane: Node3D in panes:
		check((pane as MeshInstance3D).material_override == cycle.window_material, "%s glows at night" % pane.get_parent().name)
	street.free()
	return true


func test_nothing_is_modeled_twice() -> bool:
	for location_id: String in ["district_street", "district_pixel_quarter"]:
		var location: WorldLocation = (load(SCENE_PATH % location_id) as PackedScene).instantiate() as WorldLocation
		tree.root.add_child(location)
		await tree.process_frame
		await tree.process_frame
		var places: Dictionary = {}
		for node: Node in location.find_children("%s*" % ModelDresser.MODEL_PREFIX, "Node3D", true, false):
			var place: String = "%s %s" % [node.name.get_slice("_", 1), (node as Node3D).global_position.snapped(Vector3(0.5, 100.0, 0.5))]
			check(not places.has(place), "%s stands once in %s" % [node.name, location_id])
			places[place] = true
		location.free()
	return true


func test_parts_move() -> bool:
	var motions: Dictionary = DataLoader.get_section(ModelDresser.CATALOG_NAME, "motions")
	for motion: String in motions:
		check(ModelAnimator.AXES.has(str(motions[motion].get("axis", "y"))), "%s has a known axis" % motion)
	var car: LoopingMover = LoopingMover.new()
	var model: Node3D = ModelLibrary.create("car_coral")
	car.add_child(model)
	tree.root.add_child(car)
	var wheels: Array[Node] = model.find_children("wheel*", "MeshInstance3D", true, false)
	check(wheels.size() == 4, "A car has four wheels: %d" % wheels.size())
	(model.get_node("Animator") as ModelAnimator).advance(0.05)
	for wheel: Node in wheels:
		check(not (wheel as MeshInstance3D).basis.is_equal_approx(Basis.IDENTITY), "%s rolls" % wheel.name)
	car.free()
	var cooling_unit: Node3D = ModelLibrary.create("cooling_unit")
	var fan: MeshInstance3D = cooling_unit.get_node("spinz1_solid") as MeshInstance3D
	(cooling_unit.get_node("Animator") as ModelAnimator).advance(0.05)
	check(fan.basis.z.is_equal_approx(Vector3.BACK) and not fan.basis.x.is_equal_approx(Vector3.RIGHT), "The fan turns around its own axis")
	cooling_unit.free()
	for model_id: String in ["street_tree", "park_tree", "gpu_rack", "pixel_hall", "byte_and_brew"]:
		var moving: Node3D = ModelLibrary.create(model_id)
		check(moving.has_node("Animator"), "%s has moving parts" % model_id)
		moving.free()
	check(ModelAnimator.get_motion("wheel12_solid") == "wheel" and ModelAnimator.get_motion("solid").is_empty(), "Part names are understood")
	return true


## A wall covers the whole edge of its cell. The leaf of a door hangs on one side and swings as a whole.
func _check_structure(structure: Dictionary) -> void:
	var item_id: String = structure["item_id"]
	check(ModelLibrary.has_model(item_id), "%s has a model" % item_id)
	var built: Node3D = FurnitureBuilder.build(structure, false)
	check(built.has_node("%s/solid" % item_id), "%s shows its model" % item_id)
	var size: Vector2 = _get_ground_size(built.get_node(item_id) as Node3D)
	check(size.x >= 1.0 and size.x <= 1.2 and size.y <= 0.2, "%s fits its edge: %s" % [item_id, size])
	var leaf: Node3D = FurnitureBuilder.find_leaf(built)
	check_equal(leaf != null, structure["kind"] == "door", "%s has a leaf if it is a door" % item_id)
	if leaf != null:
		check(not leaf is MeshInstance3D, "%s turns around its hinge" % item_id)
		check(absf(leaf.position.x + 0.41) < 0.01, "The hinge of %s is at its side" % item_id)
		check(not leaf.find_children("*", "MeshInstance3D", true, false).is_empty(), "The leaf of %s is visible" % item_id)
	built.free()


func _check_rule(location: Node3D, location_id: String, rule: Dictionary) -> void:
	var label: String = "%s: %s" % [location_id, rule["node"]]
	var targets: Array[Node3D] = ModelDresser.find_nodes(location, str(rule["node"]))
	check(not targets.is_empty(), "%s is found" % label)
	for target: Node3D in targets:
		var prefix: String = "%s%s_%s" % [ModelDresser.MODEL_PREFIX, rule["model"], target.name]
		var parent: Node = target.get_parent() if target is GeometryInstance3D else target
		var models: Array[Node] = parent.get_children().filter(
			func(child: Node) -> bool: return str(child.name).begins_with(prefix)
		)
		check(not models.is_empty(), "%s shows %s" % [label, rule["model"]])
		for model: Node in models:
			for mesh: Node in model.get_children():
				var is_part: bool = not mesh is MeshInstance3D or MESH_NAMES.has(str(mesh.name).get_slice("_", str(mesh.name).count("_")))
				check(is_part, "%s has only known meshes: %s" % [rule["model"], mesh.name])
	for kept: String in rule.get("keep", []):
		check(targets[0].has_node(kept), "%s keeps %s" % [label, kept])
	for pattern: String in rule.get("hide", []):
		check(not ModelDresser.find_nodes(location, pattern).is_empty(), "%s hides %s" % [label, pattern])


func _get_ground_size(model: Node3D) -> Vector2:
	var bounds: AABB = AABB()
	for mesh: Node in model.get_children():
		if mesh is MeshInstance3D:
			bounds = bounds.merge((mesh as MeshInstance3D).transform * (mesh as MeshInstance3D).get_aabb())
	return Vector2(bounds.size.x, bounds.size.z)
