class_name HudTracker
extends PanelContainer
## A card that follows one running job: what it is, how far it is and what to watch out for.

const WIDTH: float = 320.0
const ACCENT_WIDTH: float = 4.0
const ICON_SIZE: float = 20.0
const BAR_HEIGHT: float = 8.0

var _title: Label
var _bar: ProgressBar
var _detail: Label


func _init(icon_name: String, accent: Color, bar_variation: StringName) -> void:
	theme_type_variation = &"HudCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0.0)
	var row: BoxContainer = _add_box(self, false, 10)
	var accent_line: ColorRect = ColorRect.new()
	accent_line.color = accent
	accent_line.custom_minimum_size = Vector2(ACCENT_WIDTH, 0.0)
	accent_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(accent_line)
	var column: BoxContainer = _add_box(row, true, 6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var header: BoxContainer = _add_box(column, false, 8)
	header.add_child(UiIcons.rect(icon_name, ICON_SIZE, accent))
	_title = _add_clipped_label(header, &"StrongLabel")
	var progress: BoxContainer = _add_box(column, false, 10)
	_bar = UiFactory.progress_bar(bar_variation, BAR_HEIGHT)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_child(_bar)
	_detail = UiFactory.label("", UiFactory.MUTED)
	progress.add_child(_detail)


func show_job(title: String, progress_pct: float, detail: String) -> void:
	_title.text = title
	_bar.value = progress_pct
	_detail.text = detail


func _add_box(parent: Node, is_vertical: bool, separation: int) -> BoxContainer:
	var result: BoxContainer = UiFactory.box(is_vertical, separation)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(result)
	return result


## Long names end in dots instead of making the card wider.
func _add_clipped_label(parent: Node, variation: StringName) -> Label:
	var result: Label = UiFactory.label("", variation)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(result)
	return result
