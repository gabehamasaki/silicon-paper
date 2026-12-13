class_name SaveCodec
extends RefCounted
## Turns models and engines into plain dictionaries and back. Public variables of a script are saved
## by default. A script that declares SAVED_FIELDS saves exactly those instead.
## Fields missing in an old save keep their default, and unknown fields are ignored.

const SAVED_FIELDS_CONSTANT: String = "SAVED_FIELDS"
const TYPE_KEY: String = "@type"
const FIELDS_KEY: String = "fields"
const RANDOM_TYPE: String = "RandomNumberGenerator"
## Only these can be created while loading a file. See _create.
const CREATABLE: Array[String] = [
	"ActivityData", "AreaData", "CompanyData", "DepartmentData", "EmployeeData", "EquityData", "FloorAssignment", "FreelanceContract", "ProjectData",
	"RoutineData",
]


static func capture(source: Object) -> Dictionary:
	var fields: Dictionary = {}
	for field: String in _get_saved_fields(source):
		fields[field] = _encode(source.get(field))
	return fields


## Writes the captured fields into an object that already exists, so references to it stay valid.
static func restore(target: Object, fields: Dictionary) -> void:
	for field: String in _get_saved_fields(target):
		if not fields.has(field):
			continue
		var value: Variant = _decode(fields[field])
		var current: Variant = target.get(field)
		if current is Array and value is Array:
			# Keeps the element type of the variable, which plain data does not know.
			var typed: Array = (current as Array).duplicate()
			typed.assign(value as Array)
			value = typed
		target.set(field, value)


static func _get_saved_fields(source: Object) -> Array[String]:
	var script: Script = source.get_script() as Script
	var fields: Array[String] = []
	var constants: Dictionary = script.get_script_constant_map()
	if constants.has(SAVED_FIELDS_CONSTANT):
		fields.assign(constants[SAVED_FIELDS_CONSTANT] as Array)
		return fields
	for property: Dictionary in script.get_script_property_list():
		var field: String = property["name"]
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not field.begins_with("_"):
			fields.append(field)
	return fields


static func _encode(value: Variant) -> Variant:
	if value is Array:
		var items: Array = []
		for item: Variant in value as Array:
			items.append(_encode(item))
		return items
	if value is Dictionary:
		var entries: Dictionary = {}
		for key: Variant in value as Dictionary:
			entries[key] = _encode(value[key])
		return entries
	if value is RandomNumberGenerator:
		var generator: RandomNumberGenerator = value
		return {TYPE_KEY: RANDOM_TYPE, "seed": generator.seed, "state": generator.state}
	if value is Object:
		var type_name: String = ((value as Object).get_script() as Script).get_global_name()
		if not CREATABLE.has(type_name):
			push_error("SaveCodec: '%s' cannot be saved" % type_name)
			return null
		return {TYPE_KEY: type_name, FIELDS_KEY: capture(value as Object)}
	return value


static func _decode(value: Variant) -> Variant:
	if value is Array:
		var items: Array = []
		for item: Variant in value as Array:
			items.append(_decode(item))
		return items
	if not value is Dictionary:
		return value
	var entries: Dictionary = value
	if not entries.has(TYPE_KEY):
		var result: Dictionary = {}
		for key: Variant in entries:
			result[key] = _decode(entries[key])
		return result
	if entries[TYPE_KEY] == RANDOM_TYPE:
		var generator: RandomNumberGenerator = RandomNumberGenerator.new()
		generator.seed = int(entries["seed"])
		generator.state = int(entries["state"])
		return generator
	if not CREATABLE.has(entries[TYPE_KEY]):
		push_error("SaveCodec: unknown type '%s'" % entries[TYPE_KEY])
		return null
	var created: Object = _create(str(entries[TYPE_KEY]))
	restore(created, entries[FIELDS_KEY])
	return created


static func _create(type_name: String) -> Object:
	match type_name:
		"ActivityData":
			return ActivityData.new()
		"AreaData":
			return AreaData.new()
		"CompanyData":
			return CompanyData.new()
		"DepartmentData":
			return DepartmentData.new()
		"EmployeeData":
			return EmployeeData.new()
		"EquityData":
			return EquityData.new()
		"FloorAssignment":
			return FloorAssignment.new()
		"FreelanceContract":
			return FreelanceContract.new()
		"RoutineData":
			return RoutineData.new()
		_:
			return ProjectData.new()
