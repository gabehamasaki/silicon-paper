class_name CharacterPortrait
extends SubViewportContainer
## Shows the shared character rig inside the UI, either full body or cropped to the bust.

enum Framing { FULL_BODY, BUST }

## Visible rig height in pixels for each framing.
const VIEW_HEIGHT: Dictionary = {Framing.FULL_BODY: 372.0, Framing.BUST: 170.0}
## Rig Y coordinate shown at the bottom edge for each framing.
const VIEW_BOTTOM: Dictionary = {Framing.FULL_BODY: 12.0, Framing.BUST: -186.0}

var framing: Framing = Framing.FULL_BODY

var _viewport: SubViewport
var _rig: Node2D


static func create(portrait_framing: Framing, portrait_size: Vector2) -> CharacterPortrait:
	var portrait: CharacterPortrait = CharacterPortrait.new()
	portrait.framing = portrait_framing
	portrait.custom_minimum_size = portrait_size
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return portrait


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.msaa_2d = Viewport.MSAA_4X
	add_child(_viewport)
	_rig = (load(RigContract.DEFAULT_RIG_PATH) as PackedScene).instantiate() as Node2D
	_viewport.add_child(_rig)
	RigAnimations.attach(_rig, _rig.find_child(RigContract.ANIMATION_PLAYER_NODE, true, false) as AnimationPlayer)
	resized.connect(_update_framing)


func show_character(appearance: Dictionary, animation_name: String) -> void:
	AppearanceApplier.apply(_rig, appearance)
	var player: AnimationPlayer = _rig.find_child(RigContract.ANIMATION_PLAYER_NODE, true, false) as AnimationPlayer
	var target: StringName = RigAnimations.resolve(player, StringName(animation_name))
	if player.current_animation != target:
		player.play(target)
	_update_framing()


func _update_framing() -> void:
	var zoom: float = size.y / float(VIEW_HEIGHT[framing])
	_rig.scale = Vector2(zoom, zoom)
	_rig.position = Vector2(size.x * 0.5, size.y - float(VIEW_BOTTOM[framing]) * zoom)
