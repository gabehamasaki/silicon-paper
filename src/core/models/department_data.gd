class_name DepartmentData
extends RefCounted
## Everybody of one role in a large company except its head, simulated as one average person
## times the headcount.

var role_id: String = ""
var department_id: String = ""
var headcount: int = 0
## Average level per skill id.
var skills: Dictionary = {}
var morale: float = 0.0
## Salaries of everybody together, per month.
var monthly_payroll: float = 0.0
## Maps the day number somebody joined to the monthly salary that joined, so first months are paid
## in part. Entries older than a month are dropped.
var recent_joins: Dictionary = {}
## The kind of area the player wants this department in, or empty to let them choose.
var area_type_id: String = ""


func get_skill(skill_id: String) -> int:
	return floori(float(skills.get(skill_id, 0.0)))


func get_average_salary() -> float:
	return monthly_payroll / headcount if headcount > 0 else 0.0
