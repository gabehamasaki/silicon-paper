extends HeadlessTestCase
## Every id that has a picture on screen has a file, and the dresser finds the nodes it decorates.

const SCENE_PATH: String = "res://src/world/locations/%s.tscn"
const LOCATIONS: Array[String] = [
	"district_street", "district_pixel_quarter", "interior_apartment", "interior_byte_and_brew",
	"interior_techware", "interior_bank", "interior_awards_hall", "building_lobby"
]


func test_every_catalog_id_has_a_picture() -> bool:
	_check_art("shops", "consumables", "item_id", GameArt.ITEMS)
	_check_art("shops", "shops", "shop_id", GameArt.BRANDS)
	_check_art("parody_registry", "hardware_items", "item_id", GameArt.ITEMS)
	_check_art("parody_registry", "platforms", "platform_id", GameArt.BRANDS)
	_check_art("parody_registry", "press_outlets", "outlet_id", GameArt.BRANDS)
	_check_art("parody_registry", "third_party_engines", "engine_id", GameArt.BRANDS)
	_check_art("rivals", "rivals", "rival_id", GameArt.BRANDS)
	_check_art("verticals", "verticals", "vertical_id", GameArt.VERTICALS)
	_check_art("backgrounds", "backgrounds", "background_id", GameArt.BACKGROUNDS)
	_check_art("real_estate", "buildings", "building_id", GameArt.BUILDINGS)
	var provisional: PackedStringArray = []
	for item: Dictionary in DataLoader.get_entries("furniture", "items"):
		var category: String = GameArt.TROPHIES if bool(item.get("is_trophy", false)) else GameArt.FURNITURE
		if bool(item.get("provisional", false)):
			provisional.append(str(item["item_id"]))
			continue
		check(GameArt.has(category, str(item["item_id"])), "%s has a picture" % item["item_id"])
	print("  Furniture without final art: %s" % (", ".join(provisional) if not provisional.is_empty() else "none"))
	for category: Dictionary in DataLoader.get_entries("awards_config", "categories"):
		check(GameArt.has(GameArt.TROPHIES, str(category["winner_rewards"]["trophy_item_id"])), "%s has a trophy" % category["label"])
	return true


func test_every_way_to_travel_has_an_icon() -> bool:
	_check_art("travel_rules", "modes", "mode_id", GameArt.ICONS)
	return true


func test_every_tab_of_the_phone_has_an_icon() -> bool:
	for tab_name: String in CompanyOs.TABS:
		check(GameArt.has(GameArt.ICONS, str(CompanyOs.TAB_ICONS.get(tab_name, ""))), "Page %s has an icon" % tab_name)
	return true


func test_character_parts_load() -> bool:
	var slots: Dictionary = DataLoader.get_section("character_parts", "slots")
	for slot_id: String in slots:
		for part: Dictionary in slots[slot_id]:
			var path: String = str(part.get("texture", ""))
			check(path.is_empty() or load(path) is Texture2D, "%s has its texture" % part["part_id"])
	return true


func test_every_rule_decorates_something() -> bool:
	for location_id: String in LOCATIONS:
		var location: WorldLocation = (load(SCENE_PATH % location_id) as PackedScene).instantiate() as WorldLocation
		tree.root.add_child(location)
		await tree.process_frame
		await tree.process_frame
		var entry: Dictionary = DataLoader.get_section("world_art", "locations")[location_id]
		for rule: Dictionary in entry["surfaces"]:
			var textured: int = 0
			for mesh: MeshInstance3D in _find_meshes(location, str(rule["node"])):
				var material: StandardMaterial3D = mesh.material_override as StandardMaterial3D
				textured += 1 if material != null and material.albedo_texture != null else 0
			check(textured > 0, "%s: '%s' is textured" % [location_id, rule["node"]])
		for picture: Dictionary in entry["pictures"]:
			check(_count_pictures(location, picture) > 0, "%s shows %s" % [location_id, picture["art"]])
		location.free()
	return true


func _check_art(catalog: String, list_key: String, id_key: String, category: String) -> void:
	for entry: Dictionary in DataLoader.get_entries(catalog, list_key):
		check(GameArt.has(category, str(entry[id_key])), "%s has a picture" % entry[id_key])


func _find_meshes(location: Node, pattern: String) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node: Node in location.find_children("*", "MeshInstance3D", true, false):
		if str(location.get_path_to(node)).match(pattern):
			meshes.append(node as MeshInstance3D)
	return meshes


func _count_pictures(location: Node, picture: Dictionary) -> int:
	var picture_name: String = SurfaceDresser.PICTURE_PREFIX + str(picture["art"]).get_file()
	var base: String = str(picture.get("node", picture.get("parent", "")))
	return _find_meshes(location, "%s/%s" % [base, picture_name]).size()
