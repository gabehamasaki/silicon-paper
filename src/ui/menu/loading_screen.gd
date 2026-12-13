class_name LoadingScreen
extends Control
## Covers the screen while a place is loaded in the background and the world is put together.

const FADE_SECONDS: float = 0.25
## Share of the bar that belongs to loading. The rest fills once the world stands.
const LOADING_SHARE: float = 0.9
const LOGO_SIZE: float = 128.0
const COLUMN_WIDTH: float = 640.0
## Room for two lines, so the bar never jumps.
const TIP_HEIGHT: float = 56.0
const TINT: Color = Color(0.5, 0.54, 0.68)

var _config: Dictionary
var _bar: ProgressBar
var _destination: Label
var _tip: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_config = DataLoader.get_section("menu_config", "loading")
	add_child(MenuBackdrop.create(TINT))
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column: BoxContainer = UiFactory.box(true, 16)
	column.custom_minimum_size.x = COLUMN_WIDTH
	center.add_child(column)
	column.add_child(GameArt.rect(GameArt.BRANDING, "logo", LOGO_SIZE))
	_destination = HudKit.label("", 24, Color.WHITE)
	_destination.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_destination)
	_bar = UiFactory.progress_bar(&"FocusBar", 10.0)
	_bar.max_value = 1.0
	_bar.step = 0.001
	column.add_child(_bar)
	_tip = HudKit.label("", 17, HudKit.MUTED)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size.y = TIP_HEIGHT
	column.add_child(_tip)
	hide()


## Loads the scene in the background, calls change to build the world and uncovers it.
func run(scene_path: String, destination: String, change: Callable) -> void:
	_destination.text = destination
	_tip.text = (_config["tips"] as Array).pick_random()
	_bar.value = 0.0
	modulate.a = 0.0
	show()
	var fade_in: Tween = create_tween()
	fade_in.tween_property(self, "modulate:a", 1.0, FADE_SECONDS)
	await fade_in.finished
	# Holding on to the scene keeps it in the cache until the world has used it.
	var _scene: Resource = await _load_in_background(scene_path)
	change.call()
	_bar.value = 1.0
	# The first frames of a new place are slow, so they stay covered.
	for _frame: int in int(_config["settle_frames"]):
		await get_tree().process_frame
	var fade_out: Tween = create_tween()
	fade_out.tween_property(self, "modulate:a", 0.0, FADE_SECONDS)
	await fade_out.finished
	hide()


## The bar never runs ahead of the minimum time, so a fast disk does not make it jump.
func _load_in_background(scene_path: String) -> Resource:
	ResourceLoader.load_threaded_request(scene_path)
	var minimum: float = float(_config["min_seconds"])
	var elapsed: float = 0.0
	var progress: Array = [0.0]
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.THREAD_LOAD_IN_PROGRESS
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS or elapsed < minimum:
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		status = ResourceLoader.load_threaded_get_status(scene_path, progress)
		_bar.value = minf(float(progress[0]), elapsed / minimum) * LOADING_SHARE
	return ResourceLoader.load_threaded_get(scene_path)
