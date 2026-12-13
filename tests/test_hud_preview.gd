extends HeadlessTestCase
## The HUD preview gallery builds every candidate frame without errors.

const SCENE_PATH: String = "res://src/ui/preview/hud_preview.tscn"


func test_every_frame_builds_inside_the_screen() -> bool:
	var preview: HudPreview = (load(SCENE_PATH) as PackedScene).instantiate() as HudPreview
	tree.root.add_child(preview)
	check_equal(preview.get_layout_count(), (DataLoader.get_catalog("hud_preview")["layouts"] as Array).size(), "Every frame has a name")
	for index: int in preview.get_layout_count():
		preview.show_layout(index)
		await tree.process_frame
		await tree.process_frame
		var screen: Rect2 = preview.get_global_rect().grow(1.0)
		var pieces: Array[Node] = preview.get_layout_root().get_children()
		check(pieces.size() >= 3, "Frame %d has its pieces" % index)
		for piece: Control in pieces:
			var rect: Rect2 = piece.get_global_rect()
			check(screen.encloses(rect), "Frame %d keeps %s on screen: %s in %s" % [index, piece.get_class(), rect, screen])
	preview.toggle_font()
	check(preview.theme.default_font is SystemFont, "The font toggle swaps the theme font")
	preview.free()
	return true


func test_icons_render_as_textures() -> bool:
	for icon_name: String in ["coins", "pause", "play", "bell", "lightning_bolt", "bullseye", "fire", "hammer", "laptop"]:
		var texture: Texture2D = UiIcons.texture(icon_name)
		check(texture is ImageTexture and texture.get_width() > 0, "Icon %s renders" % icon_name)
	return true


func test_every_panel_and_page_builds() -> bool:
	var preview: HudPreview = (load(SCENE_PATH) as PackedScene).instantiate() as HudPreview
	tree.root.add_child(preview)
	var screens: ScreenPreview = preview.get_screens()
	for screen_id: String in ScreenPreview.SCREEN_IDS:
		preview.show_screen(screen_id)
		await tree.process_frame
		await tree.process_frame
		check_equal(preview.get_screen_root().get_child_count(), 1, "Panel %s is open" % screen_id)
		_check_on_screen(preview, screen_id)
		preview.show_screen(screen_id)
		check_equal(preview.get_screen_root().get_child_count(), 0, "Asking for %s again closes it" % screen_id)
	preview.show_screen(ScreenPreview.COMPANY_OS)
	for uses_side_navigation: bool in [false, true]:
		if screens.use_side_navigation != uses_side_navigation:
			screens.toggle_navigation()
		for tab_id: String in screens.get_tab_ids():
			screens.select_tab(tab_id)
			await tree.process_frame
			await tree.process_frame
			_check_on_screen(preview, "%s page %s" % [ScreenPreview.COMPANY_OS, tab_id])
	check_equal(screens.get_tab_ids().size(), 8, "Company OS has its eight pages")
	preview.free()
	return true


## Every panel must fit the screen, whatever its content.
func _check_on_screen(preview: HudPreview, what: String) -> void:
	var screen: Rect2 = preview.get_global_rect().grow(1.0)
	for panel: Node in preview.get_screen_root().find_children("*", "PanelContainer", true, false):
		var rect: Rect2 = (panel as Control).get_global_rect()
		check(screen.encloses(rect), "%s stays on screen: %s in %s" % [what, rect, screen])
