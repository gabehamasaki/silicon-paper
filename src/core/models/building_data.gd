class_name BuildingData
extends RefCounted
## One physical building. Prices and capacities are copied from data/real_estate.json.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["naming_rights_label", "power_upgrade_level"]

var building_id: String = ""
var building_name: String = ""
var district_id: String = ""
var grid_size_per_floor: Vector2i = Vector2i.ZERO
var max_workstations_per_floor: int = 0
var max_server_racks_per_floor: int = 0
var rent_per_floor_monthly: float = 0.0
var buy_floor_price: float = 0.0
var buy_whole_building_price: float = 0.0
var sublease_monthly_yield_per_floor: float = 0.0
var power_capacity_kw_per_floor: float = 0.0
var allows_holding_hq: bool = false
var bonus_vertical: String = ""
## Reputation every company of the group gains while the holding headquarters is here.
var hq_prestige_bonus: float = 0.0
## Custom facade name, available once the whole building is owned.
var naming_rights_label: String = ""
## How often the electrical installation was extended. Needs the whole building.
var power_upgrade_level: int = 0
var floors: Array[FloorSlot] = []


static func from_catalog(entry: Dictionary) -> BuildingData:
	var building: BuildingData = BuildingData.new()
	building.building_id = str(entry["building_id"])
	building.building_name = str(entry["name"])
	building.district_id = str(entry["district_id"])
	var grid_size: Array = entry["grid_size_per_floor"]
	building.grid_size_per_floor = Vector2i(int(grid_size[0]), int(grid_size[1]))
	building.max_workstations_per_floor = int(entry["max_workstations_per_floor"])
	building.max_server_racks_per_floor = int(entry.get("max_server_racks_per_floor", 0))
	building.rent_per_floor_monthly = float(entry["rent_per_floor_monthly"])
	building.buy_floor_price = float(entry["buy_floor_price"])
	building.buy_whole_building_price = float(entry["buy_whole_building_price"])
	building.sublease_monthly_yield_per_floor = float(entry["sublease_monthly_yield_per_floor"])
	building.power_capacity_kw_per_floor = float(entry["power_capacity_kw_per_floor"])
	building.allows_holding_hq = bool(entry["allows_holding_hq"])
	building.bonus_vertical = str(entry.get("bonus_vertical", ""))
	building.hq_prestige_bonus = float(entry.get("hq_prestige_bonus", 0.0))
	for index: int in range(int(entry["total_floors"])):
		var slot: FloorSlot = FloorSlot.new()
		slot.floor_index = index
		building.floors.append(slot)
	return building


## Returns null when the index is out of range.
func get_floor(floor_index: int) -> FloorSlot:
	if floor_index < 0 or floor_index >= floors.size():
		return null
	return floors[floor_index]


func is_wholly_owned() -> bool:
	if floors.is_empty():
		return false
	for slot: FloorSlot in floors:
		if slot.ownership != FloorSlot.Ownership.OWNED:
			return false
	return true


## Name on the facade. Owners of the whole building choose it themselves.
func get_sign_text() -> String:
	return naming_rights_label if not naming_rights_label.is_empty() else building_name

