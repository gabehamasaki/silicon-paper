class_name MenuBackdrop
extends Control
## The night skyline behind the main menu and the loading screen. It drifts slowly, so the picture
## feels alive.

const MARGIN_SHARE: float = 0.04
const DRIFT_SECONDS: float = 48.0
const SHADE_WIDTH: float = 0.75

var _skyline: TextureRect
var _elapsed: float = 0.0


static func create(tint: Color) -> MenuBackdrop:
	var result: MenuBackdrop = MenuBackdrop.new()
	result.set_anchors_preset(Control.PRESET_FULL_RECT)
	result.clip_contents = true
	var sky: ColorRect = ColorRect.new()
	sky.color = HudKit.DEEP
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	result.add_child(sky)
	result._skyline = GameArt.rect(GameArt.BRANDING, "backdrop_city", 0.0)
	result._skyline.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	result._skyline.modulate = tint
	result.add_child(result._skyline)
	return result


## Darkens the left side, where the text is.
static func create_shade() -> TextureRect:
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(HudKit.DEEP, 0.94))
	gradient.set_color(1, Color(HudKit.DEEP, 0.0))
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	var result: TextureRect = TextureRect.new()
	result.texture = texture
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.set_anchors_preset(Control.PRESET_FULL_RECT)
	result.anchor_right = SHADE_WIDTH
	return result


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_elapsed += delta
	var margin: Vector2 = size * MARGIN_SHARE
	_skyline.size = size + margin * 2.0
	_skyline.position = -margin + Vector2(sin(_elapsed * TAU / DRIFT_SECONDS) * margin.x, 0.0)
