class_name SaveMigrations
extends RefCounted
## Brings the content of old save files up to the current format, one version at a time.
## Raise save_version in data/save_config.json and add a step here whenever a plain default for new
## fields is not enough, or an older game could not read the new files anymore.

const OLDEST_VERSION: int = 1


static func can_migrate(from_version: int) -> bool:
	return from_version >= OLDEST_VERSION


## Changes the content in place. Broken content is left alone, the caller checks it afterwards.
static func migrate(content: Dictionary, from_version: int) -> void:
	if from_version < 2:
		_to_version_2(content)
	if from_version < 3:
		_to_version_3(content)
	if from_version < 4:
		_to_version_4(content)
	if from_version < 5:
		_to_version_5(content)
	if from_version < 6:
		_to_version_6(content)
	if from_version < 7:
		_to_version_7(content)


## Version 2 knows departments. Companies from before have none, and everybody has a name.
static func _to_version_2(content: Dictionary) -> void:
	for company: Dictionary in _get_companies(content):
		company["is_departmental"] = false
		company["departments"] = []


## Version 3 knows walls, areas and the needs of people. Offices from before get extra time to set up
## a break area before anybody complains.
static func _to_version_3(content: Dictionary) -> void:
	var state: Variant = content.get("state")
	if not state is Dictionary or not (state as Dictionary).get("buildings") is Dictionary:
		return
	var engines: Variant = (state as Dictionary).get("engines")
	var session: Variant = (engines as Dictionary).get("session") if engines is Dictionary else null
	var today: int = int((session as Dictionary).get("_day_number", 1)) if session is Dictionary else 1
	var grace_days: int = int(DataLoader.get_section("staff_needs", "grace_days")["old_save"])
	for building: Variant in (state["buildings"] as Dictionary).values():
		var floors: Variant = (building as Dictionary).get("floors") if building is Dictionary else null
		if not floors is Array:
			continue
		for slot: Variant in floors as Array:
			if slot is Dictionary and not str((slot as Dictionary).get("occupant_company_id", "")).is_empty():
				slot["walls"] = []
				slot["areas"] = []
				slot["rest_grace_until_day"] = today + grace_days


## Version 4 knows points of different types instead of one average. What a project already has is
## spread over the types its plan asks for.
static func _to_version_4(content: Dictionary) -> void:
	for company: Dictionary in _get_companies(content):
		for list_name: String in ["active_projects", "launched_products"]:
			var entries: Variant = company.get(list_name)
			if not entries is Array:
				continue
			for entry: Variant in entries as Array:
				if entry is Dictionary and (entry as Dictionary).get(SaveCodec.FIELDS_KEY) is Dictionary:
					_add_points(entry[SaveCodec.FIELDS_KEY])


## Version 5 knows contacts and missions. Games from before never met the tutor, so what they already
## did is counted while loading. See StoryOperations.after_load.
static func _to_version_5(content: Dictionary) -> void:
	var state: Variant = content.get("state")
	var engines: Variant = (state as Dictionary).get("engines") if state is Dictionary else null
	if engines is Dictionary:
		engines["story"] = {"is_from_before_chat": true}


## Version 6 knows one open city instead of a street per district. Whoever was saved on one of the old
## streets continues at a place of the city that was there as well.
static func _to_version_6(content: Dictionary) -> void:
	var place: Variant = content.get("place")
	if not place is Dictionary:
		return
	for retired: Dictionary in DataLoader.get_entries(CityMap.CATALOG_NAME, "retired_locations"):
		if (place as Dictionary).get("location_id") == retired["location_id"]:
			var spot: Vector2 = CityMap.new().get_spawns()[retired["spawn_point_id"]]
			place["location_id"] = CityMap.get_location_id()
			place["position"] = Vector3(spot.x, 0.0, spot.y)
			return


## Version 7 sells by the hour and keeps the books of every day. Nobody wrote down what was paid
## earlier on the day of the save, so its first report says that it is not complete.
static func _to_version_7(content: Dictionary) -> void:
	var state: Variant = content.get("state")
	var engines: Variant = (state as Dictionary).get("engines") if state is Dictionary else null
	if engines is Dictionary:
		engines["reports"] = {"is_partial": true}


static func _add_points(project: Dictionary) -> void:
	var rules: Dictionary = DataLoader.get_catalog("project_points")
	var sliders: Variant = project.get("slider_values")
	var total: float = 0.0
	if sliders is Dictionary:
		for value: Variant in (sliders as Dictionary).values():
			total += float(value)
	var points: Dictionary = {}
	var built: float = float(project.get("weighted_quality", 0.0))
	if total > 0.0:
		for slider_id: Variant in sliders as Dictionary:
			if (rules["parts"] as Dictionary).has(slider_id):
				var type_id: String = rules["parts"][slider_id]["type"]
				points[type_id] = PointEngine.round_points(
					built * float(rules["points_per_skill_hour"]) * float(sliders[slider_id]) / total
				)
	var done_hours: float = float(project.get("done_hours", 0.0))
	if done_hours > 0.0:
		points[rules["polish_id"]] = PointEngine.round_points(
			float(project.get("polish_hours", 0.0)) * built / done_hours * float(rules["points_per_skill_hour"])
		)
	project["points"] = points


## Saved fields of every company. Empty when the content is damaged.
static func _get_companies(content: Dictionary) -> Array[Dictionary]:
	var companies: Array[Dictionary] = []
	var state: Variant = content.get("state")
	var holding: Variant = (state as Dictionary).get("holding") if state is Dictionary else null
	var entries: Variant = (holding as Dictionary).get("companies") if holding is Dictionary else null
	if entries is Array:
		for entry: Variant in entries as Array:
			if entry is Dictionary and (entry as Dictionary).get(SaveCodec.FIELDS_KEY) is Dictionary:
				companies.append(entry[SaveCodec.FIELDS_KEY])
	return companies
