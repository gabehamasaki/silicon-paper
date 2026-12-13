class_name GameArt
extends RefCounted
## Serves the generated pictures in assets/art. The file name is the id the data catalogs use, so a
## new item only needs a picture with its id. Widgets without a picture simply stay text only.

const ART_PATH: String = "res://assets/art/%s/%s.png"
const ICONS: String = "icons"
const ITEMS: String = "items"
const FURNITURE: String = "furniture"
const TROPHIES: String = "trophies"
const BUILDINGS: String = "buildings"
const BRANDS: String = "brands"
const VERTICALS: String = "verticals"
const BACKGROUNDS: String = "backgrounds"
const BRANDING: String = "branding"
const UI: String = "ui"
const ORBS: String = "orbs"
const ROW_SIZE: float = 44.0
const BUTTON_SIZE: int = 22


static func has(category: String, art_id: String) -> bool:
	return not art_id.is_empty() and ResourceLoader.exists(ART_PATH % [category, art_id])


## Returns null when nobody drew this id yet.
static func texture(category: String, art_id: String) -> Texture2D:
	return load(ART_PATH % [category, art_id]) as Texture2D if has(category, art_id) else null


static func rect(category: String, art_id: String, size: float) -> TextureRect:
	var result: TextureRect = TextureRect.new()
	result.texture = texture(category, art_id)
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	result.custom_minimum_size = Vector2(size, size)
	result.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


## Puts the picture in front of everything else in the row. Does nothing without a picture.
static func lead(row: Node, category: String, art_id: String, size: float = ROW_SIZE) -> void:
	if has(category, art_id):
		var picture: TextureRect = rect(category, art_id, size)
		row.add_child(picture)
		row.move_child(picture, 0)


static func decorate(button: Button, category: String, art_id: String, size: int = BUTTON_SIZE) -> void:
	if has(category, art_id):
		button.icon = texture(category, art_id)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.add_theme_constant_override("icon_max_width", size)
