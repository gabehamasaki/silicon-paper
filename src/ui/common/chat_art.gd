class_name ChatArt
extends RefCounted
## Pictures of the chat: stretched bubbles and cards, stickers and the photo of a contact.

const FRAME_PREFIX: String = "chat_"
const STICKER_PREFIX: String = "chat_sticker_"
const DEFAULT_PICTURE: String = "contact_default"
## Edges that keep their size when a picture is stretched: left, top, right and bottom.
const MARGINS: Dictionary = {
	"bubble_in": [26, 22, 20, 26],
	"bubble_in_next": [26, 22, 20, 22],
	"bubble_out": [20, 22, 26, 26],
	"bubble_out_next": [20, 22, 26, 22],
	"reply_normal": [22, 22, 22, 22],
	"reply_hover": [22, 22, 22, 22],
	"reply_pressed": [22, 22, 22, 22],
	"reply_disabled": [22, 22, 22, 22],
	"mission_card": [28, 52, 22, 22],
	"mission_card_done": [28, 52, 22, 22],
	"mission_card_failed": [28, 52, 22, 22],
	"notice": [30, 30, 30, 34],
	"contact_row": [20, 20, 20, 20],
	"contact_row_unread": [20, 20, 20, 20],
	"day_chip": [13, 12, 13, 12],
	"unread_badge": [11, 11, 11, 11],
}


## A stretched picture. The padding is what the content keeps free: left, top, right and bottom.
static func style(art_id: String, padding: Vector4) -> StyleBoxTexture:
	var result: StyleBoxTexture = StyleBoxTexture.new()
	result.texture = GameArt.texture(GameArt.UI, FRAME_PREFIX + art_id)
	var margins: Array = MARGINS[art_id]
	var edges: Array[Side] = [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]
	for index: int in edges.size():
		result.set_texture_margin(edges[index], float(margins[index]))
		result.set_content_margin(edges[index], padding[index])
	return result


static func panel(art_id: String, padding: Vector4) -> PanelContainer:
	var result: PanelContainer = PanelContainer.new()
	result.add_theme_stylebox_override("panel", style(art_id, padding))
	return result


static func get_sticker_ids() -> Array[String]:
	var ids: Array[String] = []
	for file_name: String in ResourceLoader.list_directory("res://assets/art/%s" % GameArt.UI):
		if file_name.begins_with(STICKER_PREFIX) and file_name.get_extension() == "png":
			ids.append(file_name.get_basename().trim_prefix(STICKER_PREFIX))
	return ids


static func sticker(sticker_id: String, size: float) -> TextureRect:
	return GameArt.rect(GameArt.UI, STICKER_PREFIX + sticker_id, size)


## The round photo of a contact. Without a picture of their own everybody gets their initials on a color.
static func photo(contact: Dictionary, size: float) -> Control:
	var picture_id: String = str(contact.get("picture", ""))
	if not picture_id.is_empty() or not contact.has("color"):
		if not GameArt.has(GameArt.UI, FRAME_PREFIX + picture_id):
			picture_id = DEFAULT_PICTURE
		return GameArt.rect(GameArt.UI, FRAME_PREFIX + picture_id, size)
	var round_style: StyleBoxFlat = StyleBoxFlat.new()
	round_style.bg_color = Color(str(contact["color"])).darkened(0.25)
	round_style.set_corner_radius_all(ceili(size * 0.5))
	var disc: PanelContainer = PanelContainer.new()
	disc.add_theme_stylebox_override("panel", round_style)
	disc.custom_minimum_size = Vector2(size, size)
	disc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var letters: Label = UiFactory.label(_get_initials(str(contact["name"])), &"StrongLabel")
	letters.add_theme_font_size_override("font_size", roundi(size * 0.36))
	letters.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letters.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	disc.add_child(letters)
	return disc


static func _get_initials(contact_name: String) -> String:
	var initials: String = ""
	for word: String in contact_name.split(" ", false):
		initials += word.left(1).to_upper()
	return initials.left(2)
