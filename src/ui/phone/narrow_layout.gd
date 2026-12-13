class_name NarrowLayout
extends RefCounted
## Makes a page that was built for a wide window fit into a narrow column: long texts wrap, and
## rows that are still too wide become columns. Call it once the page is inside the tree.

const MIN_TEXT_WIDTH: float = 130.0


static func fit(control: Control, width: float) -> void:
	var inner_width: float = width - _get_padding(control)
	for child: Node in control.get_children():
		if child is Control and (child as Control).visible:
			fit(child as Control, inner_width)
	if _fits(control, width):
		return
	if control is Label:
		_wrap(control as Label, 0.0)
	elif control is Button:
		(control as Button).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	elif control is GridContainer:
		(control as GridContainer).columns = 1
	elif control is BoxContainer and not (control as BoxContainer).vertical:
		_fit_row(control as BoxContainer, width)
	if not _fits(control, width):
		control.custom_minimum_size.x = minf(control.custom_minimum_size.x, width)


static func _fits(control: Control, width: float) -> bool:
	return control.get_combined_minimum_size().x <= width


## The longest text gives way first. Short ones, such as prices, stay in one piece.
static func _fit_row(row: BoxContainer, width: float) -> void:
	var labels: Array[Label] = []
	for child: Node in row.get_children():
		if child is Label and (child as Label).autowrap_mode == TextServer.AUTOWRAP_OFF:
			labels.append(child as Label)
	labels.sort_custom(func(first: Label, second: Label) -> bool:
		return first.get_combined_minimum_size().x > second.get_combined_minimum_size().x)
	for label: Label in labels:
		if _fits(row, width):
			break
		if label.get_combined_minimum_size().x > MIN_TEXT_WIDTH:
			_wrap(label, MIN_TEXT_WIDTH)
			_hide_spacers(row)
	if not _fits(row, width):
		_hide_spacers(row)
		row.vertical = true


static func _wrap(label: Label, min_width: float) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = min_width


## A wrapping text already takes all the free space, and an empty line in a column is only a gap.
static func _hide_spacers(row: BoxContainer) -> void:
	for child: Node in row.get_children():
		if child.get_class() == "Control" and child.get_script() == null and child.get_child_count() == 0:
			(child as Control).hide()


static func _get_padding(control: Control) -> float:
	if control is PanelContainer:
		return control.get_theme_stylebox("panel").get_minimum_size().x
	if control is MarginContainer:
		return float(control.get_theme_constant("margin_left") + control.get_theme_constant("margin_right"))
	return 0.0
