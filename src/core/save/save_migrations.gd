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
