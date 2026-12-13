class_name GameSettings
extends RefCounted
## Preferences of the player. They belong to this computer, not to a save.

const CONFIG: String = "settings_config"
const SECTION: String = "settings"
const KIND_TOGGLE: String = "toggle"

## Replaced by tests, so they never touch the preferences of the player.
static var path: String = ""

static var _values: Dictionary = {}


static func get_definitions() -> Array[Dictionary]:
	return DataLoader.get_entries(CONFIG, "settings")


## Reads the file. Missing or invalid values fall back to their default.
static func load_settings() -> void:
	_values.clear()
	var file: ConfigFile = ConfigFile.new()
	var is_readable: bool = FileAccess.file_exists(_get_path()) and file.load(_get_path()) == OK
	for definition: Dictionary in get_definitions():
		var setting_id: String = definition["setting_id"]
		var value: Variant = definition["default"]
		if is_readable:
			value = file.get_value(SECTION, setting_id, value)
		_values[setting_id] = _sanitize(definition, value)


static func get_percent(setting_id: String) -> float:
	return float(_get_value(setting_id))


static func is_on(setting_id: String) -> bool:
	return bool(_get_value(setting_id))


static func set_value(setting_id: String, value: Variant) -> void:
	if _values.is_empty():
		load_settings()
	_values[setting_id] = _sanitize(DataLoader.find_entry(CONFIG, "settings", "setting_id", setting_id), value)


static func save() -> bool:
	var file: ConfigFile = ConfigFile.new()
	for setting_id: String in _values:
		file.set_value(SECTION, setting_id, _values[setting_id])
	return file.save(_get_path()) == OK


static func _get_value(setting_id: String) -> Variant:
	if _values.is_empty():
		load_settings()
	return _values[setting_id]


static func _sanitize(definition: Dictionary, value: Variant) -> Variant:
	if definition["kind"] == KIND_TOGGLE:
		return value if value is bool else bool(definition["default"])
	var is_number: bool = value is float or value is int
	return clampf(float(value if is_number else definition["default"]), 0.0, 100.0)


static func _get_path() -> String:
	return path if not path.is_empty() else str(DataLoader.get_catalog(CONFIG)["path"])
