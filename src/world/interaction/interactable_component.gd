class_name InteractableComponent
extends Node3D
## Makes the spot it is placed on usable with [E]. What happens is decided by whoever
## listens to EventBus.interaction_requested.

const GROUP: StringName = &"interactables"

const TYPE_DOOR: String = "door"
const TYPE_NPC: String = "npc"
const TYPE_WORKSPACE: String = "workspace"
const TYPE_BED: String = "bed"
const TYPE_RELAX: String = "relax"
const TYPE_SHOP: String = "shop"
const TYPE_NOTICE: String = "notice"
const TYPE_BUILDING: String = "building"
const TYPE_ELEVATOR: String = "elevator"
const TYPE_LOBBY_EXIT: String = "lobby_exit"
const TYPE_CEREMONY: String = "ceremony"
## A desk or terminal that opens the pages of one station of data/access_rules.json.
const TYPE_STATION: String = "station"
## A metro station. Opens the travel page of the phone.
const TYPE_TRAVEL: String = "travel"
## A meeting of a community. The payload is the id of the event.
const TYPE_COMMUNITY: String = "community"
const TYPES: Array[String] = [
	TYPE_DOOR, TYPE_NPC, TYPE_WORKSPACE, TYPE_BED, TYPE_RELAX, TYPE_SHOP, TYPE_NOTICE,
	TYPE_BUILDING, TYPE_ELEVATOR, TYPE_LOBBY_EXIT, TYPE_CEREMONY, TYPE_STATION, TYPE_TRAVEL, TYPE_COMMUNITY
]

const DOOR_SEPARATOR: String = "/"
const USE_POINT_NODE: String = "UsePoint"

@export_enum(
	"door", "npc", "workspace", "bed", "relax", "shop", "notice", "building", "elevator", "lobby_exit", "ceremony", "station",
	"travel", "community"
) var interaction_type: String = TYPE_NOTICE
## Id of the target. Doors use "location_id/spawn_point_id".
@export var payload_id: String = ""
@export var prompt: String = ""
@export_range(0.5, 5.0, 0.1, "suffix:m") var radius: float = 1.4
## Direction the founder looks at on screen while using this spot.
@export var use_facing_left: bool = false


func _ready() -> void:
	add_to_group(GROUP)


func interact() -> void:
	EventBus.interaction_requested.emit(interaction_type, payload_id, self)


func is_in_reach(world_position: Vector3) -> bool:
	return is_visible_in_tree() and get_ground_distance(world_position) <= radius


func get_ground_distance(world_position: Vector3) -> float:
	var offset: Vector3 = world_position - global_position
	return Vector2(offset.x, offset.z).length()


## Where the founder stands while using this spot. Falls back to null when it has no UsePoint child.
func get_use_point() -> Marker3D:
	return get_node_or_null(USE_POINT_NODE) as Marker3D
