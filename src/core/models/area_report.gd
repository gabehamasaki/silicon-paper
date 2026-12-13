class_name AreaReport
extends RefCounted
## How one painted area is doing. Derived from the layout and the staff, never saved.

const OK: String = "ok"
const NO_ACCESS: String = "no_access"
const INCOMPLETE: String = "incomplete"
const EMPTY: String = "empty"
const CROWDED: String = "crowded"
const DELAYING: String = "delaying"

var area: AreaData
var type: Dictionary = {}
var status: String = OK
## What the area still needs, in words.
var missing: Array[String] = []
var is_enclosed: bool = false
var has_access: bool = true
var seats: int = 0
## Who works here, or who may rest here for a break area.
var people: int = 0
## People of a fitting role.
var fitting_people: int = 0
## Extra work speed of fitting people, where 0.1 means 10% faster.
var speed_bonus: float = 0.0
## Bonus of the equipment inside, part of speed_bonus.
var equipment_bonus: float = 0.0
## Places per need id. Only used by break areas.
var rest_spots: Dictionary = {}


func is_complete() -> bool:
	return missing.is_empty() and has_access


func get_job() -> String:
	return str(type["job"])


func get_label() -> String:
	return str(type["label"])
