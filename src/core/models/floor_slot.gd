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


func is_subleased() -> bool:
	return sublease_tenant_id != NO_OCCUPANT


func is_idle() -> bool:
	return occupant_company_id == NO_OCCUPANT and not is_subleased()
