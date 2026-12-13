class_name SaveSlotsPage
extends VBoxContainer
## The slots of the save page or of the load page.

signal save_requested(slot_id: String)
signal load_requested(slot_id: String)
signal slot_deleted(message: String, is_error: bool)

var _is_saving: bool = false
## Button that was pressed once and waits for a second press, because it destroys something.
var _pending_action: String = ""


func build(is_saving: bool) -> void:
	_is_saving = is_saving
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_rebuild()


static func describe(header: Dictionary) -> String:
	var group_name: String = header.get("group_name", "")
	return "%s%s.  %d companies.  %s in private cash.  Day %d, month %d, %d.  Saved %s." % [
		header.get("founder_name", ""), "" if group_name.is_empty() else ", " + group_name,
		int(header.get("company_count", 0)), UiFactory.money(float(header.get("personal_cash", 0.0))),
		int(header.get("day", 1)), int(header.get("month", 1)), int(header.get("year", 1)), header.get("saved_at", "")
	]


func _rebuild() -> void:
	UiFactory.clear(self)
	for slot: Dictionary in _get_slots():
		_add_slot(slot)


## Saving offers every slot that can be written. Loading offers everything there is.
func _get_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for slot: Dictionary in SaveManager.get_slots():
		var is_offered: bool = bool(slot["can_save"]) if _is_saving else not (slot["header"] as Dictionary).is_empty()
		if is_offered:
			slots.append(slot)
	if not _is_saving:
		slots.sort_custom(_is_listed_before)
	return slots


## The newest saves of the player come first, and the prepared ones last.
func _is_listed_before(left: Dictionary, right: Dictionary) -> bool:
	if left["can_delete"] != right["can_delete"]:
		return bool(left["can_delete"])
	return str(left["header"].get("saved_at", "")) > str(right["header"].get("saved_at", ""))


func _add_slot(slot: Dictionary) -> void:
	var slot_id: String = slot["slot_id"]
	var header: Dictionary = slot["header"]
	var row: BoxContainer = UiFactory.box(false, 10)
	UiFactory.card(self).add_child(row)
	var texts: BoxContainer = UiFactory.box(true, 2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	texts.add_child(UiFactory.label(str(slot["label"]), UiFactory.HEADING))
	if not str(slot["description"]).is_empty():
		texts.add_child(UiFactory.label(str(slot["description"]), UiFactory.MUTED, true))
	texts.add_child(UiFactory.label("Empty" if header.is_empty() else describe(header), UiFactory.MUTED, true))
	if _is_saving:
		_add_action(row, "save", slot_id, "Save", "" if header.is_empty() else "Overwrite?", save_requested.emit, true)
		return
	var question: String = "Lose unsaved progress?" if GameSession.current != null else ""
	_add_action(row, "load", slot_id, "Load", question, load_requested.emit, true)
	if bool(slot["can_delete"]):
		_add_action(row, "delete", slot_id, "Delete", "Delete for good?", _delete, false)


## With a question, the first press only asks it and the second one acts.
func _add_action(
	row: BoxContainer, action_name: String, slot_id: String, text: String, question: String, action: Callable,
	is_primary: bool
) -> void:
	var action_id: String = "%s %s" % [action_name, slot_id]
	var is_asking: bool = not question.is_empty() and _pending_action == action_id
	var needs_confirmation: bool = not question.is_empty() and not is_asking
	var button: Button = UiFactory.button(
		question if is_asking else text, _on_pressed.bind(action_id, needs_confirmation, action.bind(slot_id)), is_primary
	)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(button)


func _on_pressed(action_id: String, needs_confirmation: bool, action: Callable) -> void:
	_pending_action = action_id if needs_confirmation else ""
	if not needs_confirmation:
		action.call()
	_rebuild.call_deferred()


func _delete(slot_id: String) -> void:
	var is_deleted: bool = SaveManager.delete_slot(slot_id)
	slot_deleted.emit("Save deleted." if is_deleted else SaveManager.last_error, not is_deleted)
