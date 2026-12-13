class_name RealEstatePortfolio
extends RefCounted
## Every building in the city, keyed by building id.

## Maps building id to BuildingData.
var buildings: Dictionary = {}


static func from_catalog(entries: Array[Dictionary]) -> RealEstatePortfolio:
	var portfolio: RealEstatePortfolio = RealEstatePortfolio.new()
	for entry: Dictionary in entries:
		var building: BuildingData = BuildingData.from_catalog(entry)
		portfolio.buildings[building.building_id] = building
	return portfolio


## Returns null when the building does not exist.
func get_building(building_id: String) -> BuildingData:
	return buildings.get(building_id) as BuildingData


## Returns null when the building or floor does not exist.
func get_floor(building_id: String, floor_index: int) -> FloorSlot:
	var building: BuildingData = get_building(building_id)
	return building.get_floor(floor_index) if building != null else null
