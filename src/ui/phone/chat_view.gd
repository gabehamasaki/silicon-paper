class_name ChatView
extends BoxContainer
## The chat app of the phone: the list of contacts, or the conversation with one of them.
## It follows ChatEngine.revision, so messages and missions appear while it is open.

signal contact_opened(contact_id: String)

const PHOTO_SIZE: float = 48.0
const ROW_PADDING: Vector4 = Vector4(12.0, 10.0, 12.0, 10.0)
const IN_PADDING: Vector4 = Vector4(18.0, 9.0, 14.0, 13.0)
const OUT_PADDING: Vector4 = Vector4(14.0, 9.0, 18.0, 13.0)
const REPLY_PADDING: Vector4 = Vector4(16.0, 10.0, 16.0, 12.0)
const CARD_PADDING: Vector4 = Vector4(18.0, 6.0, 14.0, 16.0)
const CHIP_PADDING: Vector4 = Vector4(14.0, 3.0, 14.0, 4.0)
const CARD_HEADER_HEIGHT: float = 34.0
const CARD_ICON_SIZE: float = 22.0
const STEP_ICON_SIZE: float = 18.0
## Share of the page a bubble may fill.
const BUBBLE_SHARE: float = 0.82
const STICKER_SIZE: float = 120.0
const BADGE_SIZE: float = 24.0
const MINUTES_PER_HOUR: int = 60
## Older messages wait behind a button, so a long history opens as fast as a short one.
const MESSAGES_SHOWN: int = 40
const MESSAGE_GAP: int = 6
const REPLY_GAP: int = 6
## Frames the layout needs until the end of the conversation is known.
const SETTLE_FRAMES: int = 3
const DONE_COLOR: Color = Color("#34D399")
const OPEN_COLOR: Color = Color("#94A3B8")
const REWARD_COLOR: Color = Color("#FBBF24")

var _session: GameSession
var _contact_id: String = ""
var _revision: int = -1
var _scroll: ScrollContainer
var _column: BoxContainer
var _replies: BoxContainer
var _frames_to_end: int = 0
var _shows_everything: bool = false
var _is_menu_open: bool = false


## Without a contact it shows the list of all of them.
func _init(session: GameSession, contact_id: String) -> void:
	_session = session
	_contact_id = contact_id
	vertical = true
	add_theme_constant_override("separation", 10)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)
	_column = UiFactory.box(true, MESSAGE_GAP)
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_column)
	_replies = UiFactory.box(true, REPLY_GAP)
	add_child(_replies)


func _ready() -> void:
	refresh()


func _process(_delta: float) -> void:
	if _revision != _session.story.chat.revision:
		refresh()
	if _frames_to_end > 0:
		_frames_to_end -= 1
		_scroll.scroll_vertical = ceili(_scroll.get_v_scroll_bar().max_value)


func refresh() -> void:
	UiFactory.clear(_column)
	UiFactory.clear(_replies)
	if _contact_id.is_empty():
		_build_contacts()
	else:
		_session.story.chat.mark_read(_contact_id)
		_build_messages()
		_build_replies()
		_frames_to_end = SETTLE_FRAMES
	_replies.visible = _replies.get_child_count() > 0
	_revision = _session.story.chat.revision


# --- Contacts ----------------------------------------------------------------------------------


func _build_contacts() -> void:
	var chat: ChatEngine = _session.story.chat
	for contact: Dictionary in chat.get_known_contacts():
		var contact_id: String = contact["contact_id"]
		var unread: int = chat.get_unread(contact_id)
		var panel: PanelContainer = ChatArt.panel("contact_row_unread" if unread > 0 else "contact_row", ROW_PADDING)
		_column.add_child(panel)
		var row: BoxContainer = UiFactory.box(false, 12)
		panel.add_child(row)
		row.add_child(ChatArt.photo(contact, PHOTO_SIZE))
		var texts: BoxContainer = UiFactory.box(true, 0)
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(texts)
		texts.add_child(_clipped(str(contact["name"]), &"StrongLabel"))
		texts.add_child(_clipped(_get_preview(contact_id), &"" if unread > 0 else UiFactory.MUTED))
		if unread > 0:
			row.add_child(create_badge(unread))
		var button: Button = UiFactory.button("", contact_opened.emit.bind(contact_id))
		button.flat = true
		button.tooltip_text = str(contact["role"])
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state: String in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		panel.add_child(button)


static func create_badge(count: int) -> PanelContainer:
	var badge: PanelContainer = ChatArt.panel("unread_badge", Vector4(6.0, 0.0, 6.0, 0.0))
	badge.custom_minimum_size = Vector2(BADGE_SIZE, BADGE_SIZE)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var number: Label = UiFactory.label(str(count), &"PhoneAppLabel")
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(number)
	return badge


## The last message in one line.
func _get_preview(contact_id: String) -> String:
	var messages: Array = _session.story.chat.get_messages(contact_id)
	if messages.is_empty():
		return ""
	var message: Dictionary = messages[-1]
	match str(message["kind"]):
		ChatEngine.KIND_OUT:
			return "You: %s" % message["text"]
		ChatEngine.KIND_STICKER:
			return "Sticker"
		ChatEngine.KIND_MISSION:
			return "Mission: %s" % _session.story.missions.get_mission(str(message["text"])).get("title", "")
	return str(message["text"])


static func _clipped(text: String, variation: StringName) -> Label:
	var result: Label = UiFactory.label(text, variation)
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return result


# --- Messages ----------------------------------------------------------------------------------


func _build_messages() -> void:
	var messages: Array = _session.story.chat.get_messages(_contact_id)
	var first: int = 0 if _shows_everything else maxi(messages.size() - MESSAGES_SHOWN, 0)
	if first > 0:
		_column.add_child(UiFactory.button("Show earlier messages", _on_show_everything_pressed))
	var day: int = -1
	for index: int in range(first, messages.size()):
		var message: Dictionary = messages[index]
		if int(message["day"]) != day:
			day = int(message["day"])
			_add_chip(_describe_day(day))
		var next: Dictionary = messages[index + 1] if index + 1 < messages.size() else {}
		_add_message(message, next.is_empty() or next["kind"] != message["kind"] or int(next["day"]) != day)


func _add_message(message: Dictionary, is_last: bool) -> void:
	var text: String = message["text"]
	var side: Control.SizeFlags = Control.SIZE_SHRINK_BEGIN
	match str(message["kind"]):
		ChatEngine.KIND_IN:
			_add_bubble(text, "bubble_in" if is_last else "bubble_in_next", IN_PADDING, side)
		ChatEngine.KIND_OUT:
			side = Control.SIZE_SHRINK_END
			_add_bubble(text, "bubble_out" if is_last else "bubble_out_next", OUT_PADDING, side)
		ChatEngine.KIND_STICKER:
			var sticker: TextureRect = ChatArt.sticker(text, STICKER_SIZE)
			sticker.size_flags_horizontal = side
			_column.add_child(sticker)
		ChatEngine.KIND_MISSION:
			_add_mission(text)
			return
		_:
			_add_chip(text)
			return
	if is_last:
		var minute: int = message["minute"]
		@warning_ignore("integer_division")
		var time: Label = UiFactory.label("%02d:%02d" % [minute / MINUTES_PER_HOUR, minute % MINUTES_PER_HOUR], UiFactory.MUTED)
		time.size_flags_horizontal = side
		_column.add_child(time)


## Short texts get a small bubble, long ones wrap at the widest one.
func _add_bubble(text: String, art_id: String, padding: Vector4, side: Control.SizeFlags) -> void:
	var bubble: PanelContainer = ChatArt.panel(art_id, padding)
	bubble.size_flags_horizontal = side
	_column.add_child(bubble)
	var label: Label = UiFactory.label(text)
	bubble.add_child(label)
	_limit_width(label, PhoneView.get_page_width() * BUBBLE_SHARE - padding.x - padding.z)


static func _limit_width(label: Label, max_width: float) -> void:
	if label.get_minimum_size().x > max_width:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = max_width


func _add_chip(text: String) -> void:
	var chip: PanelContainer = ChatArt.panel("day_chip", CHIP_PADDING)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_column.add_child(chip)
	var label: Label = UiFactory.label(text, UiFactory.MUTED)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_child(label)
	_limit_width(label, PhoneView.get_page_width() * BUBBLE_SHARE)


func _describe_day(day: int) -> String:
	match _session.get_day_number() - day:
		0:
			return "Today"
		1:
			return "Yesterday"
	return "Day %d" % day


# --- Missions ----------------------------------------------------------------------------------


func _add_mission(mission_id: String) -> void:
	var missions: MissionEngine = _session.story.missions
	var mission: Dictionary = missions.get_mission(mission_id)
	if mission.is_empty():
		return
	var result: String = str(missions.finished.get(mission_id, ""))
	var is_done: bool = result == MissionEngine.DONE
	var card: PanelContainer = ChatArt.panel("mission_card_done" if is_done else "mission_card", CARD_PADDING)
	_column.add_child(card)
	# The gap keeps the content below the dented line between the two halves of the picture.
	var column: BoxContainer = UiFactory.box(true, 12)
	card.add_child(column)
	var header: BoxContainer = UiFactory.box(false, 10)
	header.custom_minimum_size.y = CARD_HEADER_HEIGHT
	column.add_child(header)
	header.add_child(UiIcons.rect("mission_done" if is_done else "mission", CARD_ICON_SIZE, Color.WHITE))
	var title: Label = _clipped(str(mission["title"]), &"StrongLabel")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	if not missions.has_active() or missions.current_id != mission_id:
		column.add_child(UiFactory.label(_describe_result(result), UiFactory.MUTED))
		return
	for step: Dictionary in mission["steps"]:
		_add_step(column, step, missions.is_step_done(str(step["step_id"])))
	var reward: String = _session.story.get_reward_text(mission)
	if not reward.is_empty():
		var row: BoxContainer = UiFactory.box(false, 10)
		column.add_child(row)
		row.add_child(UiIcons.rect("mission_reward", STEP_ICON_SIZE, REWARD_COLOR))
		row.add_child(UiFactory.label(reward, UiFactory.MUTED, true))


static func _describe_result(result: String) -> String:
	match result:
		MissionEngine.DONE:
			return "Complete"
		MissionEngine.SKIPPED:
			return "Skipped"
	return "Paused"


func _add_step(column: BoxContainer, step: Dictionary, is_done: bool) -> void:
	var row: BoxContainer = UiFactory.box(false, 10)
	column.add_child(row)
	var icon: TextureRect = UiIcons.rect(
		"mission_done" if is_done else "mission", STEP_ICON_SIZE, DONE_COLOR if is_done else OPEN_COLOR
	)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	row.add_child(UiFactory.label(_session.story.fill(str(step["text"])), UiFactory.MUTED if is_done else &"", true))


# --- Replies -----------------------------------------------------------------------------------


## Questions that are always possible stay folded, so the conversation keeps its room.
func _build_replies() -> void:
	var replies: Array[Dictionary] = _session.story.get_replies(_contact_id)
	if replies.is_empty():
		return
	var is_menu: bool = _session.story.chat.get_open_conversation(_contact_id).is_empty()
	if is_menu and not _is_menu_open:
		_add_reply("Write a message", _on_menu_pressed)
		return
	for reply: Dictionary in replies:
		var text: String = reply["text"]
		if int(reply["required_value"]) > 0:
			var skill_id: String = reply["skill"]
			var check_name: String = "Trust" if skill_id.is_empty() else UiFactory.skill_label(skill_id)
			text = "[%s %d]  %s" % [check_name, reply["required_value"], text]
		var button: Button = _add_reply(text, _on_reply_pressed.bind(int(reply["index"])))
		button.disabled = not bool(reply["is_available"])


func _add_reply(text: String, on_pressed: Callable) -> Button:
	var button: Button = UiFactory.button(text, on_pressed)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.x = PhoneView.get_page_width()
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, ChatArt.style("reply_%s" % state, REPLY_PADDING))
	_replies.add_child(button)
	return button


func _on_menu_pressed() -> void:
	_is_menu_open = true
	refresh()


func _on_reply_pressed(index: int) -> void:
	_is_menu_open = false
	_session.story.reply(_contact_id, index)
	refresh()


func _on_show_everything_pressed() -> void:
	_shows_everything = true
	refresh()
	_frames_to_end = 0
