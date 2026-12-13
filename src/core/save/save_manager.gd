class_name SaveManager
extends RefCounted
## Reads and writes save files. The first line of a file is a small header for the slot list, the
## second line holds the whole game.

const CONFIG: String = "save_config"
const REQUIRED_SECTIONS: Array[String] = ["founder", "holding", "world_clock", "buildings", "engines"]

## Folder of the save files. Tests replace it, so they never touch the saves of the player.
static var directory: String = ""
## Why the last call failed, ready to be shown.
static var last_error: String = ""


static func get_autosave_id() -> String:
	return str(DataLoader.get_section(CONFIG, "autosave")["slot_id"])


## Every slot in display order: prepared, autosave, manual. Keys: slot_id, label, description,
## can_save, can_delete and header, which is empty while the slot is.
static func get_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for entry: Dictionary in DataLoader.get_entries(CONFIG, "prepared"):
		slots.append(_describe_slot(entry, false, false))
	slots.append(_describe_slot(DataLoader.get_section(CONFIG, "autosave"), false, true))
	for entry: Dictionary in DataLoader.get_entries(CONFIG, "manual_slots"):
		slots.append(_describe_slot(entry, true, true))
	return slots


## The newest save of the player, in the form of get_slots. Empty when there is none.
static func get_latest_slot() -> Dictionary:
	var latest: Dictionary = {}
	for slot: Dictionary in get_slots():
		var header: Dictionary = slot["header"]
		if _is_prepared(str(slot["slot_id"])) or header.is_empty():
			continue
		if latest.is_empty() or str(header.get("saved_at", "")) > str(latest["header"].get("saved_at", "")):
			latest = slot
	return latest


## Saves the running game. The place says where the founder stands and is handed back on loading.
static func save_game(slot_id: String, place: Dictionary) -> bool:
	if _is_prepared(slot_id):
		return _fail("This slot is read only.")
	return write_file(get_slot_path(slot_id), place)


static func write_file(path: String, place: Dictionary) -> bool:
	last_error = ""
	if GameSession.current == null:
		return _fail("There is no game to save.")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	# A crash while writing must not destroy the previous save, so it is replaced at the very end.
	var temporary_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return _fail("The save file cannot be written.")
	var header: Dictionary = _create_header()
	file.store_line(JSON.stringify(header))
	var content: Dictionary = {"place": place, "state": GameSession.current.capture_state()}
	file.store_line(JSON.stringify(JSON.from_native(content), "", false, true))
	var is_written: bool = file.get_error() == OK
	file.close()
	if not is_written or DirAccess.rename_absolute(temporary_path, path) != OK:
		DirAccess.remove_absolute(temporary_path)
		return _fail("The save file cannot be written.")
	return true


## Reads and checks a slot without touching the running game. Returns an empty dictionary and sets
## last_error when the file is missing, damaged or too new.
static func read_slot(slot_id: String) -> Dictionary:
	last_error = ""
	var path: String = get_slot_path(slot_id)
	var header: Dictionary = _read_header(path)
	if header.is_empty():
		_fail("This save is missing or damaged.")
		return {}
	var version: int = int(header.get("save_version", 0))
	if version > _get_save_version():
		_fail("This save was made by a newer version of the game.")
		return {}
	if not SaveMigrations.can_migrate(version):
		_fail("This save is too old for this version of the game.")
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	file.get_line()
	var parser: JSON = JSON.new()
	var content: Variant = null
	if parser.parse(file.get_line()) == OK:
		content = JSON.to_native(parser.data)
	if content is Dictionary:
		SaveMigrations.migrate(content as Dictionary, version)
	if content is Dictionary and _is_complete(content as Dictionary):
		return content
	_fail("This save is missing or damaged.")
	return {}


## Replaces the running game with content from read_slot and returns where the founder stands.
static func apply(content: Dictionary) -> Dictionary:
	GameSession.restore_state(content["state"])
	return content["place"]


static func delete_slot(slot_id: String) -> bool:
	last_error = ""
	if _is_prepared(slot_id) or DirAccess.remove_absolute(get_slot_path(slot_id)) != OK:
		return _fail("This save cannot be deleted.")
	return true


static func get_slot_path(slot_id: String) -> String:
	for entry: Dictionary in DataLoader.get_entries(CONFIG, "prepared"):
		if entry["slot_id"] == slot_id:
			return entry["path"]
	var config: Dictionary = DataLoader.get_catalog(CONFIG)
	var folder: String = directory if not directory.is_empty() else str(config["directory"])
	return folder.path_join("%s.%s" % [slot_id, config["extension"]])


static func _is_prepared(slot_id: String) -> bool:
	for entry: Dictionary in DataLoader.get_entries(CONFIG, "prepared"):
		if entry["slot_id"] == slot_id:
			return true
	return false


static func _describe_slot(entry: Dictionary, can_save: bool, can_delete: bool) -> Dictionary:
	return {
		"slot_id": entry["slot_id"], "label": entry["label"], "description": entry.get("description", ""),
		"can_save": can_save, "can_delete": can_delete, "header": _read_header(get_slot_path(str(entry["slot_id"]))),
	}


static func _create_header() -> Dictionary:
	var clock: WorldClockState = GameState.world_clock
	return {
		"save_version": _get_save_version(),
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"founder_name": GameState.founder.founder_name,
		"group_name": GameState.holding.group_name,
		"company_count": GameState.holding.companies.size(),
		"personal_cash": GameState.founder.personal_cash,
		"day": clock.day, "month": clock.month, "year": clock.year,
	}


static func _read_header(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(file.get_line()) != OK or not parser.data is Dictionary:
		return {}
	var header: Dictionary = parser.data
	return header if header.has("save_version") else {}


static func _is_complete(content: Dictionary) -> bool:
	if not content.get("place") is Dictionary or not content.get("state") is Dictionary:
		return false
	for section: String in REQUIRED_SECTIONS:
		if not (content["state"] as Dictionary).get(section) is Dictionary:
			return false
	return true


static func _get_save_version() -> int:
	return int(DataLoader.get_catalog(CONFIG)["save_version"])


static func _fail(message: String) -> bool:
	last_error = message
	return false
