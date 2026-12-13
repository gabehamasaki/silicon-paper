class_name StaffPost
extends RefCounted
## One seat on a floor and who sits there today. Derived from the layout and the staff, never saved.

var slot: FloorSlot
## The placed workstation, see OfficeLayout.
var item: Dictionary = {}
## Where the person sits.
var cell: Vector2i = Vector2i.ZERO
## The painted area around the seat, or null in the open office.
var area: AreaData
## False when walls lock the seat away.
var is_reachable: bool = true
## Somebody known by name, or null.
var employee: EmployeeData
## Set for named people and for members of a department. Empty while the seat is free.
var role_id: String = ""
## Number of the person among everybody without a name, or -1.
var member_index: int = -1
## The player asked for exactly this area.
var is_pinned: bool = false
## Kept by RoutineEngine: below this level the person looks for a break. Negative until asked for.
var seek_level: float = -1.0
## Points the person earned in the last full hour, by type. The first member of a crew holds what the
## whole crew did, see FloorOffice.member_groups.
var output: Dictionary = {}


func is_taken() -> bool:
	return employee != null or not role_id.is_empty()
