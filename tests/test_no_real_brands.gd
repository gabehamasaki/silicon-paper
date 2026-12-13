extends SceneTree
## Fails when a brand from data/parody_registry.json's forbidden list appears in shipped content.
## Runs standalone and is also called by run_headless_tests.gd.
## Usage: godot --headless --path . --script res://tests/test_no_real_brands.gd

const REGISTRY_PATH: String = "res://data/parody_registry.json"
const FORBIDDEN_LIST_KEY: String = "forbidden_real_brands"
const SCANNED_DIRECTORIES: Array[String] = ["res://data", "res://src", "res://assets"]
const SCANNED_FILES: Array[String] = ["res://project.godot"]
const SCANNED_EXTENSIONS: Array[String] = [
	"json", "gd", "tscn", "tres", "godot", "svg", "gdshader", "cfg", "csv", "txt", "md", "po"
]


func _initialize() -> void:
	var violations: Array[String] = run_audit()
	for violation: String in violations:
		print("FAIL %s" % violation)
	print("Brand audit: %s" % ("PASS" if violations.is_empty() else "%d violation(s)" % violations.size()))
	quit(0 if violations.is_empty() else 1)


## Returns one message per violation. An empty array means the audit passed.
static func run_audit() -> Array[String]:
	var violations: Array[String] = []
	var registry: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
	if not registry is Dictionary or not registry.get(FORBIDDEN_LIST_KEY) is Array:
		violations.append("%s has no '%s' list" % [REGISTRY_PATH, FORBIDDEN_LIST_KEY])
		return violations
	var brands: Array[String] = []
	brands.assign(registry[FORBIDDEN_LIST_KEY])
	if brands.is_empty():
		violations.append("The '%s' list is empty" % FORBIDDEN_LIST_KEY)
		return violations
	var pattern: RegEx = _build_pattern(brands)
	violations.append_array(_check_scanner(pattern, brands))

	var file_paths: Array[String] = SCANNED_FILES.duplicate()
	for directory_path: String in SCANNED_DIRECTORIES:
		file_paths.append_array(_list_files(directory_path))
	for file_path: String in file_paths:
		for brand: String in _find_brands(file_path.trim_prefix("res://"), pattern):
			violations.append("%s: file name contains '%s'" % [file_path, brand])
		if not SCANNED_EXTENSIONS.has(file_path.get_extension().to_lower()):
			continue
		var content: String = FileAccess.get_file_as_string(file_path)
		if file_path == REGISTRY_PATH:
			# Only the forbidden list itself may name the brands; the rest of the registry is audited.
			var audited_registry: Dictionary = registry.duplicate()
			audited_registry.erase(FORBIDDEN_LIST_KEY)
			content = JSON.stringify(audited_registry, "\t")
		var line_number: int = 0
		for line: String in content.split("\n"):
			line_number += 1
			for brand: String in _find_brands(line, pattern):
				violations.append("%s:%d contains '%s'" % [file_path, line_number, brand])
	return violations


## Matches whole words, ignoring case. Underscores and punctuation count as word boundaries, and
## so do digits unless the brand itself has one, so identifiers such as "brand_gpu2" are caught.
static func _build_pattern(brands: Array[String]) -> RegEx:
	var alternatives: PackedStringArray = []
	for brand: String in brands:
		var has_digit: bool = false
		for character: String in brand:
			has_digit = has_digit or character.is_valid_int()
		var neighbor: String = "[A-Za-z0-9]" if has_digit else "[A-Za-z]"
		var words: String = brand.replace(" ", "[\\s_-]*")
		alternatives.append("(?<!%s)%s(?!%s)" % [neighbor, words, neighbor])
	return RegEx.create_from_string("(?i)(?:%s)" % "|".join(alternatives))


static func _find_brands(text: String, pattern: RegEx) -> Array[String]:
	# Engine-generated uids are random letters and digits, so they are not meaningful text.
	var cleaned: String = RegEx.create_from_string("uid://[a-z0-9]+").sub(text, "", true)
	# The second pass separates camelCase words.
	var separated: String = RegEx.create_from_string("([a-z0-9])([A-Z])").sub(cleaned, "$1 $2", true)
	var found: Array[String] = []
	for candidate: String in [cleaned, separated]:
		for result: RegExMatch in pattern.search_all(candidate):
			if not found.has(result.get_string()):
				found.append(result.get_string())
	return found


## Guards against a scanner that silently matches nothing.
static func _check_scanner(pattern: RegEx, brands: Array[String]) -> Array[String]:
	var problems: Array[String] = []
	for brand: String in brands:
		var identifier: String = brand.to_lower().replace(" ", "_")
		for sample: String in ["Buy the %s now" % brand, "item_%s_pro" % identifier, '"%s"' % brand.to_upper()]:
			if _find_brands(sample, pattern).is_empty():
				problems.append("Scanner self-check missed '%s'" % sample)
	return problems


static func _list_files(directory_path: String) -> Array[String]:
	var files: Array[String] = []
	if not DirAccess.dir_exists_absolute(directory_path):
		return files
	for file_name: String in DirAccess.get_files_at(directory_path):
		files.append(directory_path.path_join(file_name))
	for directory_name: String in DirAccess.get_directories_at(directory_path):
		files.append_array(_list_files(directory_path.path_join(directory_name)))
	return files
