class_name FloorAssignment
extends RefCounted
## Reference from a company to one floor it occupies. The floor itself lives in BuildingData.

var building_id: String = ""
var floor_index: int = 0


static func create(target_building_id: String, target_floor_index: int) -> FloorAssignment:
	var assignment: FloorAssignment = FloorAssignment.new()
	assignment.building_id = target_building_id
	assignment.floor_index = target_floor_index
	return assignment
