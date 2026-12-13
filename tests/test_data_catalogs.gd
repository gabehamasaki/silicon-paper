extends HeadlessTestCase
## Validates that every catalog loads and that ids referenced across catalogs exist.


func test_all_catalogs_load() -> bool:
	check_empty(DataLoader.get_load_errors(), "Catalog load errors")
	check_equal(
		DataLoader.get_catalog_names().size(), list_files("res://data", "json").size(), "Every JSON file becomes a catalog"
	)
	check(DataLoader.get_catalog("rivals").is_read_only(), "Catalogs must be read-only")
	check(DataLoader.get_entries("rivals", "rivals")[0].is_read_only(), "Catalog entries must be read-only")
	return true


func test_vertical_references_exist() -> bool:
	var vertical_ids: Array[String] = _collect_ids("verticals", "verticals", "vertical_id")
	check(not vertical_ids.is_empty(), "No verticals found")
	for rival: Dictionary in DataLoader.get_entries("rivals", "rivals"):
		for vertical_id: String in rival["primary_verticals"]:
			check(vertical_ids.has(vertical_id), "Rival %s uses unknown vertical %s" % [rival["rival_id"], vertical_id])
	for category: Dictionary in DataLoader.get_entries("awards_config", "categories"):
		for vertical_id: String in category["eligible_verticals"]:
			check(vertical_ids.has(vertical_id), "Award %s uses unknown vertical %s" % [category["category_id"], vertical_id])
	for building: Dictionary in DataLoader.get_entries("real_estate", "buildings"):
		if building.has("bonus_vertical"):
			var bonus_vertical: String = building["bonus_vertical"]
			check(vertical_ids.has(bonus_vertical), "Building %s uses unknown vertical" % building["building_id"])
	return true


func test_buildings_reference_existing_districts() -> bool:
	var district_ids: Array[String] = _collect_ids("real_estate", "districts", "district_id")
	for building: Dictionary in DataLoader.get_entries("real_estate", "buildings"):
		check(district_ids.has(str(building["district_id"])), "Building %s uses unknown district" % building["building_id"])
	return true


func test_backgrounds_define_every_skill() -> bool:
	var skill_ids: Array = DataLoader.get_section("simulation_config", "founder")["skill_ids"]
	for background: Dictionary in DataLoader.get_entries("backgrounds", "backgrounds"):
		var starting_skills: Dictionary = background["starting_skills"]
		check_equal(starting_skills.size(), skill_ids.size(), "Skill count of %s" % background["background_id"])
		check(starting_skills.has_all(skill_ids), "Background %s misses a skill" % background["background_id"])
	return true


func test_research_prerequisites_exist() -> bool:
	var trees: Dictionary = DataLoader.get_catalog("research_trees")
	var node_lists: Array[Array] = [trees["layer_1_player_rpg_tree"]["nodes"], trees["layer_3_holding_hq_tree"]["nodes"]]
	var tracks: Dictionary = trees["layer_2_company_vertical_trees"]["tracks"]
	for vertical_id: String in tracks:
		node_lists.append(tracks[vertical_id])
	for nodes: Array in node_lists:
		# Nodes are listed after their prerequisites, which also rules out cycles.
		var known_ids: Array[String] = []
		for node: Dictionary in nodes:
			for prerequisite: String in node["prereq"]:
				check(known_ids.has(prerequisite), "Node %s has unknown prerequisite %s" % [node["id"], prerequisite])
			known_ids.append(str(node["id"]))
	return true


func test_character_parts_are_complete() -> bool:
	var defaults: Dictionary = DataLoader.get_section("character_parts", "default_appearance")
	var slots: Dictionary = DataLoader.get_section("character_parts", "slots")
	check_equal(defaults.size(), slots.size(), "Every slot needs a default part")
	for slot_id: String in slots:
		var part_ids: Array[String] = []
		for part: Dictionary in slots[slot_id]:
			part_ids.append(str(part["part_id"]))
			if part.has("color"):
				check(Color.html_is_valid(str(part["color"])), "Part %s has an invalid color" % part["part_id"])
			elif part["texture"] != "":
				check(ResourceLoader.exists(str(part["texture"])), "Part %s has a missing texture" % part["part_id"])
		check(part_ids.has(str(defaults.get(slot_id, ""))), "Default part of slot %s does not exist" % slot_id)
	return true


func test_awards_and_furniture_match() -> bool:
	var furniture_ids: Array[String] = _collect_ids("furniture", "items", "item_id")
	for category: Dictionary in DataLoader.get_entries("awards_config", "categories"):
		var trophy_id: String = category["winner_rewards"]["trophy_item_id"]
		check(furniture_ids.has(trophy_id), "Trophy %s has no furniture item" % trophy_id)
	for item: Dictionary in DataLoader.get_entries("furniture", "items"):
		check(not item["parts"].is_empty(), "Item %s has no 3D model" % item["item_id"])
	return true


func _collect_ids(catalog_name: String, list_key: String, id_key: String) -> Array[String]:
	var ids: Array[String] = []
	for entry: Dictionary in DataLoader.get_entries(catalog_name, list_key):
		ids.append(str(entry[id_key]))
	return ids
