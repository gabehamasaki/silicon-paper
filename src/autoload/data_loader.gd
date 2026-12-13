extends Node
## Loads every JSON catalog under res://data and serves read-only lookups by catalog name.

const DATA_ROOT: String = "res://data"
const SUPPORTED_SCHEMA_VERSION: int = 1

var _catalogs: Dictionary = {}
var _load_errors: Array[String] = []


func _ready() -> void:
	reload_all()


## Reloads every catalog from disk. Returns true when all of them are valid.
func reload_all() -> bool:
	_catalogs.clear()
	_load_errors.clear()
	_load_directory(DATA_ROOT, "")
	if _catalogs.is_empty():
		_record_error("No JSON catalogs found in %s" % DATA_ROOT)
	return _load_errors.is_empty()


func has_catalog(catalog_name: String) -> bool:
	return _catalogs.has(catalog_name)


func get_catalog_names() -> Array[String]:
	var names: Array[String] = []
	names.assign(_catalogs.keys())
	names.sort()
	return names


func get_load_errors() -> Array[String]:
	return _load_errors.duplicate()


## Catalog names are paths relative to res://data without extension, e.g. "rivals" or "dialogues/intro".
## The returned dictionary is read-only; duplicate it before mutating.
func get_catalog(catalog_name: String) -> Dictionary:
	if not _catalogs.has(catalog_name):
		push_error("DataLoader: unknown catalog '%s'" % catalog_name)
		return {}
	return _catalogs[catalog_name]


func get_section(catalog_name: String, section_key: String) -> Dictionary:
	var section: Variant = get_catalog(catalog_name).get(section_key)
	if section is Dictionary:
		return section
	push_error("DataLoader: section '%s' missing in catalog '%s'" % [section_key, catalog_name])
	return {}


func get_entries(catalog_name: String, list_key: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var raw_entries: Variant = get_catalog(catalog_name).get(list_key)
	if not raw_entries is Array:
		push_error("DataLoader: list '%s' missing in catalog '%s'" % [list_key, catalog_name])
		return entries
	for raw_entry: Variant in raw_entries:
		if raw_entry is Dictionary:
			entries.append(raw_entry)
	return entries


## Finds one entry by id, e.g. find_entry("rivals", "rivals", "rival_id", "gvidia").
func find_entry(catalog_name: String, list_key: String, id_key: String, id_value: String) -> Dictionary:
	for entry: Dictionary in get_entries(catalog_name, list_key):
		if str(entry.get(id_key, "")) == id_value:
			return entry
	push_error("DataLoader: no entry with %s='%s' in catalog '%s'" % [id_key, id_value, catalog_name])
	return {}


func _load_directory(directory_path: String, name_prefix: String) -> void:
	for file_name: String in DirAccess.get_files_at(directory_path):
		if file_name.get_extension() == "json":
			_load_catalog(directory_path.path_join(file_name), name_prefix + file_name.get_basename())
	for directory_name: String in DirAccess.get_directories_at(directory_path):
		_load_directory(directory_path.path_join(directory_name), name_prefix + directory_name + "/")


func _load_catalog(file_path: String, catalog_name: String) -> void:
	var parser: JSON = JSON.new()
	var parse_result: Error = parser.parse(FileAccess.get_file_as_string(file_path))
	if parse_result != OK:
		_record_error("%s line %d: %s" % [file_path, parser.get_error_line(), parser.get_error_message()])
		return
	if not parser.data is Dictionary:
		_record_error("%s: root must be an object" % file_path)
		return
	var catalog: Dictionary = parser.data
	var schema_version: int = int(catalog.get("schema_version", 0))
	if schema_version != SUPPORTED_SCHEMA_VERSION:
		_record_error("%s: unsupported schema_version %d" % [file_path, schema_version])
		return
	_make_read_only_recursive(catalog)
	_catalogs[catalog_name] = catalog


func _make_read_only_recursive(container: Variant) -> void:
	if container is Dictionary:
		var dictionary: Dictionary = container
		for value: Variant in dictionary.values():
			_make_read_only_recursive(value)
		dictionary.make_read_only()
	elif container is Array:
		var array: Array = container
		for value: Variant in array:
			_make_read_only_recursive(value)
		array.make_read_only()


func _record_error(message: String) -> void:
	_load_errors.append(message)
	push_error("DataLoader: %s" % message)
