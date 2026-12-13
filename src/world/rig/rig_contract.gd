class_name RigContract
extends RefCounted
## Single source of truth for what a character rig scene must provide.
## Both placeholder_rig_2d.tscn and the human-made character_rig_2d.tscn have to satisfy it.
## Nodes are matched by name and type anywhere below the root, so the hierarchy stays free.

const ROOT_NAME: String = "CharacterRig2D"

## Rig used by UI portraits. Keep it in sync with the rig_scene of base_actor_3d.tscn.
const DEFAULT_RIG_PATH: String = "res://src/world/rig/placeholder_rig_2d.tscn"

## Canvas of the SubViewport each actor renders its rig into.
const CANVAS_SIZE: Vector2i = Vector2i(256, 384)
## Where the rig origin (the point between the feet) sits on that canvas.
const FEET_ORIGIN: Vector2 = Vector2(128.0, 368.0)
## Nominal standing height of the character in canvas pixels.
const STANDING_HEIGHT_PX: float = 336.0

const SKELETON_NODE: String = "Skeleton2D"
const ANIMATION_PLAYER_NODE: String = "AnimationPlayer"

## Meshes tinted by each color slot of data/character_parts.json.
const SKIN_MESHES: Array[String] = ["HeadPoly", "HandLPoly", "HandRPoly"]
const TOP_MESHES: Array[String] = ["TorsoPoly", "ArmLPoly", "ArmRPoly"]
const BOTTOM_MESHES: Array[String] = ["LegLPoly", "LegRPoly"]
const SHOE_MESHES: Array[String] = ["FootLPoly", "FootRPoly"]

## Sprite2D nodes whose texture is swapped at runtime.
const HAIR_SPRITE: String = "HairSprite"
const GLASSES_SPRITE: String = "GlassesSprite"
const PROP_SPRITE: String = "PropHandRSlot"
const SPRITE_SLOTS: Array[String] = [HAIR_SPRITE, GLASSES_SPRITE, PROP_SPRITE]

const REQUIRED_ANIMATIONS: Array[String] = ["idle", "walk", "typing", "coffee", "talk", "sleep", "burnout"]


static func get_mesh_names() -> Array[String]:
	return SKIN_MESHES + TOP_MESHES + BOTTOM_MESHES + SHOE_MESHES


## Returns one message per violation. An empty array means the rig is valid.
static func validate(rig: Node) -> Array[String]:
	var violations: Array[String] = []
	if not rig is Node2D or rig.name != ROOT_NAME:
		violations.append("Root must be a Node2D named '%s'" % ROOT_NAME)
	var skeleton: Skeleton2D = rig.find_child(SKELETON_NODE, true, false) as Skeleton2D
	if skeleton == null:
		violations.append("Missing Skeleton2D '%s'" % SKELETON_NODE)
	elif skeleton.find_children("*", "Bone2D", true, false).is_empty():
		violations.append("Skeleton2D has no bones")
	for mesh_name: String in get_mesh_names():
		var mesh: Polygon2D = rig.find_child(mesh_name, true, false) as Polygon2D
		if mesh == null:
			violations.append("Missing Polygon2D '%s'" % mesh_name)
		elif skeleton == null or mesh.get_node_or_null(mesh.skeleton) != skeleton or mesh.get_bone_count() == 0:
			violations.append("Polygon2D '%s' is not skinned to the skeleton" % mesh_name)
	for sprite_name: String in SPRITE_SLOTS:
		if not rig.find_child(sprite_name, true, false) is Sprite2D:
			violations.append("Missing Sprite2D '%s'" % sprite_name)
	var player: AnimationPlayer = rig.find_child(ANIMATION_PLAYER_NODE, true, false) as AnimationPlayer
	if player == null:
		violations.append("Missing AnimationPlayer '%s'" % ANIMATION_PLAYER_NODE)
		return violations
	for animation_name: String in REQUIRED_ANIMATIONS:
		if not player.has_animation(animation_name):
			violations.append("Missing animation '%s'" % animation_name)
	return violations
