class_name MainMenu
extends MenuScreen
## The first screen of the game.

signal continue_requested(slot_id: String)
signal new_game_requested

const ENTRY_CONTINUE: String = "continue"
const ENTRY_NEW_GAME: String = "new_game"
const ENTRY_QUIT: String = "quit"
const LOGO_SIZE: float = 92.0
const TITLE_FONT_SIZE: int = 54
const TITLE_LINE_SPACING: int = -10
const TAGLINE: String = "Every empire starts with one tired person and a laptop."


func _build_background() -> void:
	add_child(MenuBackdrop.create(Color.WHITE))
	add_child(MenuBackdrop.create_shade())


func _add_header(column: BoxContainer) -> void:
	var logo: TextureRect = GameArt.rect(GameArt.BRANDING, "logo", LOGO_SIZE)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(logo)
	var title_label: Label = HudKit.label("SILICON\nPAPER", TITLE_FONT_SIZE, Color.WHITE)
	title_label.add_theme_constant_override("line_spacing", TITLE_LINE_SPACING)
	column.add_child(title_label)
	var tagline: Label = HudKit.label(TAGLINE, 15, HudKit.MUTED)
	tagline.custom_minimum_size.y = 48.0
	column.add_child(tagline)


## Without a save there is nothing to continue, so the entry is missing instead of disabled.
func _get_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var latest: Dictionary = SaveManager.get_latest_slot()
	if not latest.is_empty():
		var header: Dictionary = latest["header"]
		entries.append({
			"entry_id": ENTRY_CONTINUE, "label": "Continue", "icon": "play",
			"action": continue_requested.emit.bind(str(latest["slot_id"])),
			"note": "%s.  Day %d, month %d, %d.  %s." % [
				header.get("founder_name", ""), int(header.get("day", 1)), int(header.get("month", 1)),
				int(header.get("year", 1)), latest["label"]
			],
		})
	entries.append_array([
		{"entry_id": ENTRY_NEW_GAME, "label": "New Game", "icon": "plus", "action": new_game_requested.emit},
		{"entry_id": PAGE_LOAD, "label": "Load Game", "icon": "folder", "action": open_page.bind(PAGE_LOAD)},
		{"entry_id": PAGE_SETTINGS, "label": "Settings", "icon": "gear", "action": open_page.bind(PAGE_SETTINGS)},
		{"entry_id": ENTRY_QUIT, "label": "Quit", "icon": "arrow_right_from_line", "action": quit_requested.emit},
	] as Array[Dictionary])
	return entries
