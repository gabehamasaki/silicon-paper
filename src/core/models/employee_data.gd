class_name EmployeeData
extends RefCounted
## One individually simulated employee, or a candidate who has not been hired yet.

var employee_id: String = ""
var employee_name: String = ""
var role_id: String = ""
var tier_id: String = ""
var department_id: String = ""
var monthly_salary: float = 0.0
var morale: float = 0.0
## Maps skill id to its level. Levels grow in fractions while working.
var skills: Dictionary = {}
## Same shape as FounderData.appearance, so every character shares one rig.
var appearance: Dictionary = {}
## Day number of the playthrough on which the contract started.
var hired_day: int = 0
## The area the player wants this person in, or empty to let them choose.
var area_id: String = ""
var routine: RoutineData = RoutineData.new()


func get_skill(skill_id: String) -> int:
	return floori(float(skills.get(skill_id, 0.0)))
