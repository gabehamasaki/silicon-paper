class_name CityMap
extends RefCounted
## The plan of the open city, read from data/city_map.json: areas, buildings, stations and everything that
## stands around. Positions on the plan are Vector2(east, south) in meters and become (x, z) in the world.

const CATALOG_NAME: String = "city_map"
const NO_AREA: String = ""
## Distance between a facade and the door handle, and between a facade and whoever just left the building.
const DOOR_GAP: float = 0.5
const SPAWN_GAP: float = 1.5
const STATION_SPAWN: Vector2 = Vector2(0.0, 1.6)
const STATION_SPAWN_PREFIX: String = "from_metro_"

## Everything that stands on the ground except for buildings and stations. Keys: model, place, yaw, scale,
## height and interaction, which is empty for most of them.
var placements: Array[Dictionary] = []

var _data: Dictionary


func _init() -> void:
	_data = DataLoader.get_catalog(CATALOG_NAME)
	_add_props()
	_add_rows()
	_add_verges()


static func get_location_id() -> String:
	return str(DataLoader.get_catalog(CATALOG_NAME)["location_id"])


static func get_area_id(place: Vector2) -> String:
	for area: Dictionary in DataLoader.get_entries(CATALOG_NAME, "areas"):
		if to_rect(area["bounds"]).has_point(place):
			return area["area_id"]
	return NO_AREA


static func get_area_name(area_id: String) -> String:
	for area: Dictionary in DataLoader.get_entries(CATALOG_NAME, "areas"):
		if area["area_id"] == area_id:
			return area["name"]
	return ""


## Corners [west, north, east, south].
static func to_rect(corners: Array) -> Rect2:
	var start: Vector2 = Vector2(float(corners[0]), float(corners[1]))
	return Rect2(start, Vector2(float(corners[2]), float(corners[3])) - start)


static func to_place(values: Array) -> Vector2:
	return Vector2(float(values[0]), float(values[1]))


## Third value of a list of position values.
static func to_yaw(values: Array) -> float:
	return float(values[2]) if values.size() > 2 else 0.0


## Turns a point next to an object into a point of the plan. Objects look south at yaw 0 and east at 90.
static func from_local(place: Vector2, yaw: float, local: Vector2) -> Vector2:
	return place + local.rotated(-deg_to_rad(yaw))


func get_data() -> Dictionary:
	return _data


static func get_buildings() -> Array[Dictionary]:
	return DataLoader.get_entries(CATALOG_NAME, "buildings")


static func get_stations() -> Array[Dictionary]:
	return DataLoader.get_entries(CATALOG_NAME, "stations")


static func get_station_spawn_id(area_id: String) -> String:
	return STATION_SPAWN_PREFIX + area_id


## Every point where somebody can arrive, by spawn point id.
func get_spawns() -> Dictionary:
	var spawns: Dictionary = {}
	for building: Dictionary in get_buildings():
		var door: Dictionary = building.get("door", {})
		if door.has("spawn"):
			spawns[door["spawn"]] = from_local(to_place(building["at"]), to_yaw(building["at"]), Vector2(0.0, SPAWN_GAP))
	for station: Dictionary in get_stations():
		spawns[get_station_spawn_id(str(station["area_id"]))] = from_local(
			to_place(station["at"]), to_yaw(station["at"]), STATION_SPAWN
		)
	return spawns


## Where the street door of an interior or of an office building is. Infinite when there is none.
static func find_door(location_id: String, building_id: String) -> Vector2:
	for building: Dictionary in get_buildings():
		var door: Dictionary = building.get("door", {})
		var payload: String = str(door.get("payload", ""))
		var is_match: bool = payload == building_id if not building_id.is_empty() else payload.begins_with(location_id + "/")
		if not door.is_empty() and is_match:
			return from_local(to_place(building["at"]), to_yaw(building["at"]), Vector2(0.0, SPAWN_GAP))
	return Vector2.INF


## Everything people bump into. Keys: model, place, yaw, size and fades.
func get_solids() -> Array[Dictionary]:
	var solids: Array[Dictionary] = []
	for building: Dictionary in get_buildings():
		_append_solid(solids, str(building["model"]), to_place(building["at"]), to_yaw(building["at"]), 1.0)
	for station: Dictionary in get_stations():
		_append_solid(solids, "metro_station", to_place(station["at"]), to_yaw(station["at"]), 1.0)
	for placement: Dictionary in placements:
		if is_zero_approx(float(placement["height"])):
			_append_solid(
				solids, str(placement["model"]), placement["place"], float(placement["yaw"]), float(placement["scale"])
			)
	return solids


## Colors of one model share an entry: "townhouse_mint" is a "townhouse". Empty for things to walk through.
func get_solid_rule(model_id: String) -> Dictionary:
	var rules: Dictionary = _data["solids"]
	if rules.has(model_id):
		return rules[model_id]
	return rules.get(model_id.left(model_id.rfind("_")), {})


func _append_solid(solids: Array[Dictionary], model_id: String, place: Vector2, yaw: float, size_factor: float) -> void:
	var rule: Dictionary = get_solid_rule(model_id)
	if rule.is_empty():
		return
	var size: Array = rule["size"]
	var center: Vector2 = to_place(rule["center"]) if rule.has("center") else Vector2.ZERO
	solids.append({
		"model": model_id, "place": from_local(place, yaw, center * size_factor), "yaw": yaw,
		"size": Vector3(float(size[0]), float(size[1]), float(size[2])) * size_factor, "fades": bool(rule.get("fades", false)),
	})


func _add_props() -> void:
	for prop: Dictionary in _data["props"]:
		for values: Array in prop["at"]:
			_add_placement(
				str(prop["model"]), to_place(values), to_yaw(values), float(values[3]) if values.size() > 3 else 1.0,
				float(prop.get("y", 0.0)), prop.get("interaction", {})
			)


func _add_rows() -> void:
	for row: Dictionary in _data["rows"]:
		var count: int = int(row["count"])
		var models: Array = row["models"]
		for index: int in range(count):
			var share: float = float(index) / maxi(count - 1, 1)
			_add_placement(
				str(models[index % models.size()]), to_place(row["from"]).lerp(to_place(row["to"]), share),
				float(row["yaw"]), 1.0, 0.0, {}
			)


## Lamps and trees along the sidewalks of every block. They look at the road.
func _add_verges() -> void:
	var rule: Dictionary = _data["verges"]
	var models: Array = rule["models"]
	for corners: Array in rule["rects"]:
		var ring: Rect2 = to_rect(corners).grow(-float(rule["inset"]))
		var west_south: Vector2 = Vector2(ring.position.x, ring.end.y)
		var east_north: Vector2 = Vector2(ring.end.x, ring.position.y)
		var sides: Array[Array] = [
			[west_south, ring.end, 0.0], [ring.end, east_north, 90.0],
			[east_north, ring.position, 180.0], [ring.position, west_south, 270.0],
		]
		var placed: int = 0
		for side: Array in sides:
			var from: Vector2 = side[0]
			var to: Vector2 = side[1]
			var gap: float = float(rule["corner_gap"])
			var length: float = from.distance_to(to) - gap * 2.0
			var count: int = maxi(roundi(length / float(rule["spacing"])), 1)
			for index: int in range(count + 1):
				var place: Vector2 = from + from.direction_to(to) * (gap + length * index / count)
				_add_placement(str(models[placed % models.size()]), place, float(side[2]), 1.0, 0.0, {})
				placed += 1


func _add_placement(
	model_id: String, place: Vector2, yaw: float, size_factor: float, height: float, interaction: Dictionary
) -> void:
	placements.append({
		"model": model_id, "place": place, "yaw": yaw, "scale": size_factor, "height": height, "interaction": interaction,
	})
