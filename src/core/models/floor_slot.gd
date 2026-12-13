class_name FloorSlot
extends RefCounted
## State of one independent floor inside a building.

## Who holds the floor. A floor the player owns can additionally be subleased to an NPC tenant.
enum Ownership { VACANT, RENTED, OWNED }

const NO_OCCUPANT: String = ""

var floor_index: int = 0
var ownership: Ownership = Ownership.VACANT
## Company id, or the holding id, that works on this floor, or NO_OCCUPANT.
var occupant_company_id: String = NO_OCCUPANT
## Company id, or the holding id, that bought this floor, or NO_OCCUPANT while it is vacant or rented.
var owner_id: String = NO_OCCUPANT
## NPC tenant id while subleased, or NO_OCCUPANT.
var sublease_tenant_id: String = NO_OCCUPANT
## Furniture placed through BuildGrid3D, persisted independently per floor.
var grid_items: Array[Dictionary] = []
## Walls and doors on the edges between cells: { "item_id", "x", "y", "axis" }. See FloorPlan.
var walls: Array[Dictionary] = []
## Painted parts of the floor with a function.
var areas: Array[AreaData] = []
var next_area_number: int = 1
## Until this day a missing break area has no consequences. 0 while nobody worked here yet.
var rest_grace_until_day: int = 0
## Everybody on this floor who is not known by name.
var crowd: RoutineData = RoutineData.new()
## Points everybody here earned in the last full hour of work, by type. Kept so that a loaded game
## can show them, see OrbDirector.
var last_output: Dictionary = {}

## Counts changes of the layout, so everything derived from it knows when to look again.
var _revision: int = 0


func is_subleased() -> bool:
	return sublease_tenant_id != NO_OCCUPANT


func is_idle() -> bool:
	return occupant_company_id == NO_OCCUPANT and not is_subleased()


func touch() -> void:
	_revision += 1


func get_revision() -> int:
	return _revision


func get_area(area_id: String) -> AreaData:
	for area: AreaData in areas:
		if area.area_id == area_id:
			return area
	return null


## Removes everything that was built here.
func clear_layout() -> void:
	grid_items.clear()
	walls.clear()
	areas.clear()
	rest_grace_until_day = 0
	crowd = RoutineData.new()
	last_output = {}
	touch()
