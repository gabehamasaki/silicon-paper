class_name TravelEngine
extends RefCounted
## Fast travel: where the founder can go from here, what it costs and how long it takes.

const MINUTES_PER_HOUR: int = 60
const HOURS_PER_DAY: int = 24
const KIND_STATION: String = "station"
const KIND_PLACE: String = "place"
const KIND_OFFICE: String = "office"

## Where the founder is right now. Set by the world on every arrival.
var location_id: String = ""
var building_id: String = ""
var floor_index: int = -1
## Part of the city the founder walks in. Only means something outdoors.
var area_id: String = ""
## Where the founder walks on the plan of the city. Infinite before the first walk. Use get_map_place to
## include interiors.
var map_place: Vector2 = Vector2.INF

var _rules: Dictionary
var _session: GameSession


func _init(session: GameSession) -> void:
	_session = session
	_rules = DataLoader.get_catalog("travel_rules")


func arrive(new_location_id: String, new_building_id: String, new_floor_index: int) -> void:
	location_id = new_location_id
	building_id = new_building_id
	floor_index = new_floor_index


## Position of the founder on the plan of the city. Indoors it is the door to the street.
func get_map_place() -> Vector2:
	if location_id == CityMap.get_location_id():
		return map_place
	return CityMap.find_door(location_id, building_id)


func get_modes() -> Array[Dictionary]:
	return DataLoader.get_entries("travel_rules", "modes")


func get_mode(mode_id: String) -> Dictionary:
	return DataLoader.find_entry("travel_rules", "modes", "mode_id", mode_id)


## Every stop of one mode. Keys: destination_id, kind, label, area_id, location_id, spawn_point_id,
## building_id and floor_index.
func get_destinations(mode_id: String) -> Array[Dictionary]:
	var destinations: Array[Dictionary] = []
	if not bool(get_mode(mode_id)["is_door_to_door"]):
		for station: Dictionary in DataLoader.get_entries(CityMap.CATALOG_NAME, "stations"):
			destinations.append(_create_station(station))
		return destinations
	for place: Dictionary in _rules["places"]:
		var location: Dictionary = DataLoader.find_entry("locations", "locations", "location_id", str(place["location_id"]))
		destinations.append(_create_place(str(location["name"]), place))
	for building: BuildingData in GameState.real_estate.buildings.values():
		for slot: FloorSlot in building.floors:
			if slot.occupant_company_id != FloorSlot.NO_OCCUPANT:
				destinations.append(_create_office(building, slot))
	return destinations


## Returns an empty dictionary when the mode does not go there.
func get_destination(mode_id: String, destination_id: String) -> Dictionary:
	for destination: Dictionary in get_destinations(mode_id):
		if destination["destination_id"] == destination_id:
			return destination
	return {}


func get_cost(mode_id: String, destination: Dictionary) -> float:
	var mode: Dictionary = get_mode(mode_id)
	return float(mode["base_cost"]) + _count_zones(destination) * float(mode["cost_per_zone"])


func get_minutes(mode_id: String, destination: Dictionary) -> int:
	var mode: Dictionary = get_mode(mode_id)
	return int(mode["base_minutes"]) + _count_zones(destination) * int(mode["minutes_per_zone"])


## Returns why the trip cannot start, or an empty string when it can.
func get_blocker(mode_id: String, destination: Dictionary) -> String:
	if destination.is_empty():
		return "Nobody drives there."
	if _is_here(destination):
		return "You are here."
	if _session.activity != null or _session.dialogue != null:
		return "Finish what you are doing first."
	var mode: Dictionary = get_mode(mode_id)
	var clock: WorldClockState = GameState.world_clock
	if clock.hour < int(mode["from_hour"]) or clock.hour >= int(mode["to_hour"]):
		return "Runs from %02d:00." % int(mode["from_hour"])
	if not _session.can_afford(get_cost(mode_id, destination)):
		return "You cannot afford the fare."
	var arrival: int = clock.hour * MINUTES_PER_HOUR + clock.minute + get_minutes(mode_id, destination)
	@warning_ignore("integer_division")
	var arrival_hour: int = arrival / MINUTES_PER_HOUR % HOURS_PER_DAY
	if not is_open(str(destination["location_id"]), arrival_hour):
		return "Closed by the time you get there."
	return ""


## Opening hours of a location, and whether its event takes place today.
static func is_open(target_location_id: String, hour: int) -> bool:
	var entry: Dictionary = DataLoader.find_entry("locations", "locations", "location_id", target_location_id)
	if entry.is_empty() or hour < int(entry["open_hour"]) or hour >= int(entry["close_hour"]):
		return false
	return not entry.has("event_id") or GameSession.current.operations.is_event_active(str(entry["event_id"]))


func _create_station(station: Dictionary) -> Dictionary:
	return {
		"destination_id": "%s/%s" % [KIND_STATION, station["area_id"]], "kind": KIND_STATION, "label": station["label"],
		"area_id": station["area_id"], "location_id": CityMap.get_location_id(),
		"spawn_point_id": CityMap.get_station_spawn_id(str(station["area_id"])), "building_id": "", "floor_index": -1,
	}


func _create_place(label: String, entry: Dictionary) -> Dictionary:
	return {
		"destination_id": "%s/%s" % [KIND_PLACE, entry["location_id"]], "kind": KIND_PLACE, "label": label,
		"area_id": entry["area_id"], "location_id": entry["location_id"], "spawn_point_id": entry["spawn_point_id"], "building_id": "", "floor_index": -1,
	}


func _create_office(building: BuildingData, slot: FloorSlot) -> Dictionary:
	return {
		"destination_id": "%s/%s/%d" % [KIND_OFFICE, building.building_id, slot.floor_index], "kind": KIND_OFFICE,
		"label": "%s  (%s, floor %d)" % [
			_session.operations.get_entity_name(slot.occupant_company_id), building.building_name, slot.floor_index + 1
		],
		"area_id": _get_building_area(building.building_id),
		"location_id": _rules["office_location_id"], "spawn_point_id": _rules["office_spawn_point_id"],
		"building_id": building.building_id, "floor_index": slot.floor_index,
	}


func _get_building_area(target_building_id: String) -> String:
	return str(DataLoader.find_entry("locations", "building_entrances", "building_id", target_building_id)["area_id"])


## The part of the city outside of where the founder is.
func get_current_area() -> String:
	if not building_id.is_empty():
		return _get_building_area(building_id)
	for place: Dictionary in _rules["places"]:
		if place["location_id"] == location_id:
			return place["area_id"]
	return area_id


## Ways to other parts of the city cost extra.
func _count_zones(destination: Dictionary) -> int:
	return 0 if destination["area_id"] == get_current_area() else 1


func _is_here(destination: Dictionary) -> bool:
	if destination["kind"] == KIND_STATION:
		return location_id == destination["location_id"] and area_id == destination["area_id"]
	return (
		destination["location_id"] == location_id and destination["building_id"] == building_id
		and (building_id.is_empty() or int(destination["floor_index"]) == floor_index)
	)
