class_name PauseMenu
extends MenuScreen
## Opened with escape. The world stands still and stays visible, blurred, behind it.

signal main_menu_requested

const ENTRY_RESUME: String = "resume"
const PAGE_LEAVE: String = "main_menu"
const PAGE_QUIT: String = "quit"
const TITLE_FONT_SIZE: int = 46
const BLUR_SHADER: Shader = preload("res://src/ui/menu/pause_blur.gdshader")


func _build_background() -> void:
	var blur: ColorRect = ColorRect.new()
	var blur_material: ShaderMaterial = ShaderMaterial.new()
	blur_material.shader = BLUR_SHADER
	blur.material = blur_material
	blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(blur)
	add_child(MenuBackdrop.create_shade())


func _add_header(column: BoxContainer) -> void:
	column.add_child(HudKit.label("Paused", TITLE_FONT_SIZE, Color.WHITE))
	var clock: WorldClockState = GameState.world_clock
	var status: Label = HudKit.label("%s.  Day %d, month %d, %d.  %02d:%02d" % [
		GameState.founder.founder_name, clock.day, clock.month, clock.year, clock.hour, clock.minute
	], 16, HudKit.MUTED)
	status.custom_minimum_size.y = 46.0
	column.add_child(status)


func _get_entries() -> Array[Dictionary]:
	return [
		{"entry_id": ENTRY_RESUME, "label": "Resume", "icon": "play", "action": close},
		{"entry_id": PAGE_SAVE, "label": "Save Game", "icon": "save", "action": open_page.bind(PAGE_SAVE)},
		{"entry_id": PAGE_LOAD, "label": "Load Game", "icon": "folder", "action": open_page.bind(PAGE_LOAD)},
		{"entry_id": PAGE_SETTINGS, "label": "Settings", "icon": "gear", "action": open_page.bind(PAGE_SETTINGS)},
		{"entry_id": PAGE_LEAVE, "label": "Main Menu", "icon": "arrow_right_to_line", "action": open_page.bind(PAGE_LEAVE)},
		{"entry_id": PAGE_QUIT, "label": "Quit Game", "icon": "arrow_right_from_line", "action": open_page.bind(PAGE_QUIT)},
	]


func _get_page_title() -> String:
	match _page_id:
		PAGE_LEAVE:
			return "Back to the main menu?"
		PAGE_QUIT:
			return "Quit the game?"
	return super()


## Both ways out ask first, because nothing is saved on the way.
func _build_page(column: BoxContainer) -> void:
	column.add_child(UiFactory.label("Everything since your last save will be lost.", UiFactory.MUTED, true))
	var row: BoxContainer = UiFactory.box(false, 10)
	column.add_child(row)
	row.add_child(UiFactory.button("Save first", open_page.bind(PAGE_SAVE), true))
	if _page_id == PAGE_QUIT:
		row.add_child(UiFactory.button("Quit without saving", quit_requested.emit))
	else:
		row.add_child(UiFactory.button("Leave without saving", main_menu_requested.emit))


func _leave() -> void:
	close()
