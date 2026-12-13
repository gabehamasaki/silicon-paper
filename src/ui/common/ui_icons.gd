class_name UiIcons
extends RefCounted
## Serves the generated icons, or the bundled open source set where none was drawn, as white textures that widgets tint with modulate.

const ICON_PATH: String = "res://addons/at-icons/control/%s.svg"
const ART_PATH: String = "res://assets/art/icons/%s.png"
const RENDER_SCALE: float = 4.0
const WHITE_FILL: String = "fill=\"#ffffff\""
const FILL_PATTERN: String = "fill=\"#[0-9a-fA-F]+\""

static var _cache: Dictionary = {}
static var _fill_pattern: RegEx


static func texture(icon_name: String) -> Texture2D:
	if _cache.has(icon_name):
		return _cache[icon_name]
	var result: Texture2D = _render(icon_name)
	_cache[icon_name] = result
	return result


## A square icon of the given size, tinted with the given color.
static func rect(icon_name: String, icon_size: float, color: Color) -> TextureRect:
	var result: TextureRect = TextureRect.new()
	result.texture = texture(icon_name)
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	result.custom_minimum_size = Vector2(icon_size, icon_size)
	result.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.modulate = color
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func _render(icon_name: String) -> Texture2D:
	var art_path: String = ART_PATH % icon_name
	if ResourceLoader.exists(art_path):
		var art: Image = (load(art_path) as Texture2D).get_image()
		art.generate_mipmaps()
		return ImageTexture.create_from_image(art)
	var path: String = ICON_PATH % icon_name
	var source: String = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	if not source.is_empty():
		if _fill_pattern == null:
			_fill_pattern = RegEx.create_from_string(FILL_PATTERN)
		var image: Image = Image.new()
		if image.load_svg_from_string(_fill_pattern.sub(source, WHITE_FILL, true), RENDER_SCALE) == OK:
			image.generate_mipmaps()
			return ImageTexture.create_from_image(image)
	# Exported builds ship only the imported texture, which keeps the icon set's own color.
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	push_warning("UiIcons: unknown icon '%s'" % icon_name)
	return PlaceholderTexture2D.new()
