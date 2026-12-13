class_name SceneManager
extends Node3D
## Holds the one location that is currently loaded and swaps it for another.

const LOBBY_LOCATION: String = "building_lobby"
const OFFICE_LOCATION: String = "office_floor"
## Floor index that stands for the lobby.
const LOBBY_FLOOR: int = -1

var _location: WorldLocation


## Returns the new location, or null when the id is unknown. Lobbies and office floors are shared
## scenes, so they also need to know which building and floor they represent.
func change_location(location_id: String, building_id: String = "", floor_index: int = LOBBY_FLOOR) -> WorldLocation:
	var entry: Dictionary = find_location(location_id)
	if entry.is_empty():
		return null
	if _location != null:
		remove_child(_location)
		# Freed at once, so the old place cannot react to the clock anymore.
		_location.free()
	_location = (load(str(entry["scene"])) as PackedScene).instantiate() as WorldLocation
	if _location is BuildingLobby:
		(_location as BuildingLobby).building_id = building_id
	elif _location is OfficeFloor:
		(_location as OfficeFloor).assign_floor(building_id, floor_index)
	add_child(_location)
	return _location


func get_location() -> WorldLocation:
	return _location


static func find_location(location_id: String) -> Dictionary:
	return DataLoader.find_entry("locations", "locations", "location_id", location_id)


static func is_open(location_id: String, hour: int) -> bool:
	return TravelEngine.is_open(location_id, hour)
