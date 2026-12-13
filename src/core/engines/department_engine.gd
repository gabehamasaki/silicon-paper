class_name DepartmentEngine
extends RefCounted
## Runs companies that are too large to know everybody by name. The best person of every role stays
## as its head, everybody else is merged into a department.

var _rules: Dictionary
var _staff: StaffEngine
var _days_per_month: int = 0


func _init(rules: Dictionary, staff: StaffEngine, days_per_month: int) -> void:
	_rules = rules
	_staff = staff
	_days_per_month = days_per_month


func get_floor_limit() -> int:
	return int(_rules["people_per_floor_limit"])


func get_hire_batches() -> Array:
	return _rules["hire_batches"]


func get_layoff_batches() -> Array:
	return _rules["layoff_batches"]


## Merges everybody but the best of each role. Safe to call again at any time.
func reorganize(company: CompanyData) -> void:
	company.is_departmental = true
	var heads: Dictionary = {}
	for employee: EmployeeData in company.employees:
		var head: EmployeeData = heads.get(employee.role_id)
		if head == null or _get_primary_level(employee) > _get_primary_level(head):
			heads[employee.role_id] = employee
	for employee: EmployeeData in company.employees.duplicate():
		if heads[employee.role_id] != employee:
			company.employees.erase(employee)
			_join(company, employee.role_id, 1, employee.skills, employee.morale, employee.monthly_salary, employee.hired_day)
	_staff.count_departments(company)


## What a number of average people of this role cost. Keys: skills, monthly_salary (per person), fee.
func get_offer(role_id: String, count: int, reputation: float, fee_mult: float) -> Dictionary:
	var profile: Dictionary = _staff.get_average_candidate(role_id, reputation)
	var fee: float = _staff.get_fee_for_salary(float(profile["monthly_salary"])) * float(_rules["agency_fee_mult"])
	return {
		"skills": profile["skills"], "monthly_salary": profile["monthly_salary"], "fee": roundf(fee * fee_mult * count),
	}


func hire(company: CompanyData, role_id: String, count: int, offer: Dictionary, day_number: int) -> void:
	_join(
		company, role_id, count, offer["skills"], _staff.get_starting_morale(),
		float(offer["monthly_salary"]) * count, day_number
	)
	_staff.count_departments(company)


## Removes average people. A department without people disappears.
func shrink(company: CompanyData, department: DepartmentData, count: int) -> void:
	var leaving: int = mini(count, department.headcount)
	var staying_share: float = 1.0 - float(leaving) / department.headcount
	department.headcount -= leaving
	department.monthly_payroll *= staying_share
	for day: int in department.recent_joins:
		department.recent_joins[day] = float(department.recent_joins[day]) * staying_share
	if department.headcount <= 0:
		company.departments.erase(department)
	if company.departments.is_empty():
		company.is_departmental = false
	_staff.count_departments(company)


## Salaries earned in the last days_elapsed days, without the days before people joined.
func get_salary_due(department: DepartmentData, days_elapsed: int, day_number: int) -> float:
	var total: float = department.monthly_payroll * days_elapsed
	for joined_day: int in department.recent_joins:
		var missed_days: int = maxi(days_elapsed - (day_number - joined_day), 0)
		total -= float(department.recent_joins[joined_day]) * missed_days
	return maxf(roundf(total / _days_per_month), 0.0)


## Moves the mood of every department for one day and returns how many people left. morale_losses maps
## a role id to what strain takes from the target.
func tick_day(company: CompanyData, morale_target: float, day_number: int, morale_losses: Dictionary = {}) -> int:
	var left: int = 0
	for department: DepartmentData in company.departments.duplicate():
		var own_target: float = maxf(morale_target - float(morale_losses.get(department.role_id, 0.0)), 0.0)
		department.morale = _staff.drift_morale(department.morale, own_target)
		for joined_day: int in department.recent_joins.keys():
			if day_number - joined_day > _days_per_month:
				department.recent_joins.erase(joined_day)
		if _staff.is_quitting(department.morale):
			var leaving: int = mini(
				ceili(department.headcount * float(_rules["attrition_pct_per_day"]) / 100.0), department.headcount
			)
			shrink(company, department, leaving)
			left += leaving
	return left


## A face for somebody without a name. The same seat always gets the same person.
func create_member(company: CompanyData, member_index: int) -> EmployeeData:
	var member: EmployeeData = EmployeeData.new()
	member.employee_id = "%s_member_%d" % [company.company_id, member_index]
	member.appearance = _staff.create_appearance(member.employee_id.hash())
	return member


func _join(
	company: CompanyData, role_id: String, count: int, skills: Dictionary, morale: float, payroll: float, joined_day: int
) -> void:
	var department: DepartmentData = company.get_department(role_id)
	if department == null:
		department = DepartmentData.new()
		department.role_id = role_id
		department.department_id = _staff.get_role(role_id)["department_id"]
		company.departments.append(department)
	var new_share: float = float(count) / (department.headcount + count)
	for skill_id: String in skills:
		department.skills[skill_id] = lerpf(float(department.skills.get(skill_id, 0.0)), float(skills[skill_id]), new_share)
	department.morale = lerpf(department.morale, morale, new_share)
	department.headcount += count
	department.monthly_payroll += payroll
	department.recent_joins[joined_day] = float(department.recent_joins.get(joined_day, 0.0)) + payroll


func _get_primary_level(employee: EmployeeData) -> float:
	return float(employee.skills.get(_staff.get_role(employee.role_id)["primary_skill"], 0.0))
