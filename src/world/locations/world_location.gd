class_name WorldLocation
extends Node3D
## Root of every street or interior scene. Offers spawn points and places NPCs by schedule.

const ACTOR_SCENE: PackedScene = preload("res://src/world/actors/base_actor_3d.tscn")
const SPAWN_POINTS_NODE: String = "SpawnPoints"
const NPC_SPOTS_NODE: String = "NpcSpots"
const NPC_TALK_RADIUS: float = 1.7

@export var location_id: String = ""
@export_range(2.0, 30.0, 0.1, "suffix:m") var camera_follow_size: float = 7.5
## 0 keeps the founder centered, 1 keeps the middle of this location centered.
@export_range(0.0, 1.0, 0.05) var camera_anchor_weight: float = 0.0

## Maps npc id to the BaseActor3D currently standing in this location.
var _npc_actors: Dictionary = {}


func _ready() -> void:
	EventBus.hour_passed.connect(_on_hour_passed)
	refresh_npcs(GameState.world_clock.hour)
	# Deferred, because some locations build their room after this.
	_dress.call_deferred()


func _dress() -> void:
	SurfaceDresser.dress(self, location_id)
	ModelDresser.dress(self, location_id)


func get_spawn_position(spawn_point_id: String) -> Vector3:
	var marker: Marker3D = get_node_or_null("%s/%s" % [SPAWN_POINTS_NODE, spawn_point_id]) as Marker3D
	if marker == null:
		push_error("WorldLocation: '%s' has no spawn point '%s'" % [location_id, spawn_point_id])
		return global_position
	return marker.global_position


func get_npc_actor(npc_id: String) -> BaseActor3D:
	return _npc_actors.get(npc_id) as BaseActor3D


## Everybody from data/npcs.json who is here right now, by id.
func get_npc_actors() -> Dictionary:
	return _npc_actors


## Adds and removes NPCs so that the scene matches data/npcs.json at the given hour.
func refresh_npcs(hour: int) -> void:
	for npc: Dictionary in DataLoader.get_entries("npcs", "npcs"):
		var npc_id: String = npc["npc_id"]
		var spot_id: String = _find_spot(npc, hour)
		var actor: BaseActor3D = get_npc_actor(npc_id)
		if spot_id.is_empty():
			if actor != null:
				_npc_actors.erase(npc_id)
				actor.queue_free()
			continue
		if actor == null:
			actor = _create_npc(npc)
			_npc_actors[npc_id] = actor
		var spot: Marker3D = get_node_or_null("%s/%s" % [NPC_SPOTS_NODE, spot_id]) as Marker3D
		if spot == null:
			push_error("WorldLocation: '%s' has no NPC spot '%s'" % [location_id, spot_id])
			continue
		actor.position = spot.position


func _find_spot(npc: Dictionary, hour: int) -> String:
	for entry: Dictionary in npc["schedule"]:
		if entry.has("event_id") and not _is_event_active(str(entry["event_id"])):
			continue
		if entry["location_id"] == location_id and hour >= int(entry["from_hour"]) and hour < int(entry["to_hour"]):
			return entry["spot_id"]
	return ""


func _is_event_active(event_id: String) -> bool:
	return GameSession.current != null and GameSession.current.operations.is_event_active(event_id)


func _create_npc(npc: Dictionary) -> BaseActor3D:
	var actor: BaseActor3D = ACTOR_SCENE.instantiate() as BaseActor3D
	actor.name = str(npc["npc_id"])
	actor.appearance = npc["appearance"]
	actor.resting_animation = StringName(str(npc["resting_animation"]))
	var interactable: InteractableComponent = InteractableComponent.new()
	interactable.name = "Interactable"
	interactable.interaction_type = InteractableComponent.TYPE_NPC
	interactable.payload_id = npc["npc_id"]
	interactable.prompt = "Talk to %s" % npc["name"]
	interactable.radius = NPC_TALK_RADIUS
	actor.add_child(interactable)
	add_child(actor)
	return actor


func _on_hour_passed(hour: int, _day: int) -> void:
	refresh_npcs(hour)
