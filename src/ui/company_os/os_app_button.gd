class_name OsAppButton
extends BoxContainer
## One app of Company OS, on the phone and on computers: a colored tile with its name and a badge in the corner.

signal pressed

const TILE_ID: String = "app_tile"
## Share of the tile that the icon fills.
const ICON_SHARE: float = 0.56
const BADGE_SIZE: float = 24.0
const BADGE_ICON_SIZE: float = 14.0
const BADGE_COLOR: Color = Color("#94A3B8")
const HOVER_LIGHT: float = 0.18
const OPEN_MARK_SIZE: Vector2 = Vector2(20.0, 4.0)

var _tile: TextureButton
var _label: Label
var _tile_size: float = 0.0


func _init(page_id: String, tile_size: float) -> void:
	_tile_size = tile_size
	var color: Color = CompanyOs.get_color(page_id)
	vertical = true
	alignment = BoxContainer.ALIGNMENT_CENTER
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 3)
	_tile = TextureButton.new()
	_tile.texture_normal = GameArt.texture(GameArt.UI, TILE_ID)
	_tile.ignore_texture_size = true
	_tile.stretch_mode = TextureButton.STRETCH_SCALE
	_tile.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_tile.focus_mode = Control.FOCUS_NONE
	_tile.custom_minimum_size = Vector2(tile_size, tile_size)
	_tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# Only the tile itself is tinted, not the icon and the badge on it.
	_tile.self_modulate = color
	_tile.mouse_entered.connect(_tile.set_self_modulate.bind(color.lightened(HOVER_LIGHT)))
	_tile.mouse_exited.connect(_tile.set_self_modulate.bind(color))
	_tile.pressed.connect(pressed.emit)
	add_child(_tile)
	var icon: TextureRect = UiIcons.rect(str(CompanyOs.TAB_ICONS[page_id]), tile_size * ICON_SHARE, Color.WHITE)
	icon.position = Vector2.ONE * tile_size * (1.0 - ICON_SHARE) * 0.5
	_tile.add_child(icon)
	_label = UiFactory.label(CompanyOs.get_caption(page_id), &"PhoneAppLabel")
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_label)


## The decisions of this app are made somewhere else.
func show_lock() -> void:
	_add_badge(&"PhoneBadge").add_child(UiIcons.rect("lock", BADGE_ICON_SIZE, BADGE_COLOR))


func show_count(count: int) -> void:
	var badge: PanelContainer = _add_badge(&"PhoneNewsBadge")
	var label: Label = UiFactory.label(str(count), &"PhoneAppLabel")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(label)


func _add_badge(variation: StringName) -> PanelContainer:
	var badge: PanelContainer = PanelContainer.new()
	badge.theme_type_variation = variation
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(BADGE_SIZE, BADGE_SIZE)
	badge.position = Vector2(_tile_size - BADGE_SIZE * 0.6, -BADGE_SIZE * 0.4)
	_tile.add_child(badge)
	return badge


## Adds the mark under the name that tells which app is open. Closed apps keep the space for it.
func show_open(is_open: bool) -> void:
	var mark: PanelContainer = PanelContainer.new()
	mark.theme_type_variation = &"PhoneBar"
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.custom_minimum_size = OPEN_MARK_SIZE
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mark.self_modulate.a = 1.0 if is_open else 0.0
	add_child(mark)
