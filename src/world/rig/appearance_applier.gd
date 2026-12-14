class_name AppearanceApplier
extends RefCounted
## Dresses a rig by swapping colors and textures according to data/character_parts.json.

const CATALOG_NAME: String = "character_parts"


## Slots missing from the appearance fall back to the catalog's default appearance.
static func apply(rig: Node2D, appearance: Dictionary) -> void:
	var resolved: Dictionary = DataLoader.get_section(CATALOG_NAME, "default_appearance").duplicate()
	resolved.merge(appearance, true)
	_tint_meshes(rig, RigContract.SKIN_MESHES, _find_part(resolved, "skin_tone"))
	_tint_meshes(rig, RigContract.TOP_MESHES, _find_part(resolved, "top"))
	_tint_meshes(rig, RigContract.BOTTOM_MESHES, _find_part(resolved, "bottom"))
	_tint_meshes(rig, RigContract.SHOE_MESHES, _find_part(resolved, "shoes"))
	_swap_texture(rig, RigContract.HAIR_SPRITE, _find_part(resolved, "hair_style"))
	_swap_texture(rig, RigContract.GLASSES_SPRITE, _find_part(resolved, "glasses"))
	_swap_texture(rig, RigContract.PROP_SPRITE, _find_part(resolved, "prop"))
	var hair: Sprite2D = rig.find_child(RigContract.HAIR_SPRITE, true, false) as Sprite2D
	if hair != null:
		hair.modulate = _get_color(_find_part(resolved, "hair_color"))


## Puts something else into the hand. Without an id the appearance decides.
static func set_prop(rig: Node2D, appearance: Dictionary, prop_id: String = "") -> void:
	var resolved: Dictionary = DataLoader.get_section(CATALOG_NAME, "default_appearance").duplicate()
	resolved.merge(appearance, true)
	if not prop_id.is_empty():
		resolved["prop"] = prop_id
	_swap_texture(rig, RigContract.PROP_SPRITE, _find_part(resolved, "prop"))


static func _find_part(appearance: Dictionary, slot_id: String) -> Dictionary:
	var part_id: String = str(appearance.get(slot_id, ""))
	var parts: Array = DataLoader.get_section(CATALOG_NAME, "slots").get(slot_id, [])
	for part: Dictionary in parts:
		if part["part_id"] == part_id:
			return part
	push_error("AppearanceApplier: unknown part '%s' for slot '%s'" % [part_id, slot_id])
	return {}


static func _get_color(part: Dictionary) -> Color:
	return Color.from_string(str(part.get("color", "")), Color.MAGENTA)


static func _tint_meshes(rig: Node2D, mesh_names: Array[String], part: Dictionary) -> void:
	for mesh_name: String in mesh_names:
		var mesh: Polygon2D = rig.find_child(mesh_name, true, false) as Polygon2D
		if mesh != null:
			mesh.color = _get_color(part)


static func _swap_texture(rig: Node2D, sprite_name: String, part: Dictionary) -> void:
	var sprite: Sprite2D = rig.find_child(sprite_name, true, false) as Sprite2D
	if sprite == null:
		return
	var texture_path: String = str(part.get("texture", ""))
	sprite.texture = null if texture_path.is_empty() else load(texture_path) as Texture2D
	# Generated parts are drawn larger than the rig shows them, so they stay sharp.
	sprite.scale = Vector2.ONE * float(part.get("texture_scale", 1.0))
	sprite.visible = sprite.texture != null
