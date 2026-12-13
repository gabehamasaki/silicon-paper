class_name PhoneDock
extends Button
## The founder's phone, peeking in from the lower edge. It shows the last piece of news and opens with a click.

const PICTURE_ID: String = "phone_peek"
const DOCK_SIZE: Vector2 = Vector2(224.0, 120.0)
const KEY_NAME: String = "Tab"
const QUIET_TEXT: String = "Nothing new"
const CONTENT_MARGIN: Vector2 = Vector2(28.0, 44.0)
const ICON_SIZE: float = 18.0
## The phone rests a little lower and rises under the mouse.
const REST_OFFSET: float = 8.0
const RISE_SECONDS: float = 0.12
## Right of the key and the name of the phone.
const BADGE_POSITION: Vector2 = Vector2(170.0, 74.0)

var _picture: TextureRect
var _news_icon: TextureRect
var _news: Label
var _rise: Tween
var _unread: int = 0
var _badge_place: Control


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = DOCK_SIZE
	clip_contents = true
	_picture = GameArt.rect(GameArt.UI, PICTURE_ID, 0.0)
	_picture.size = DOCK_SIZE
	_picture.position.y = REST_OFFSET
	add_child(_picture)
	var column: BoxContainer = UiFactory.box(true, 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.position = CONTENT_MARGIN
	column.size = Vector2(DOCK_SIZE.x - CONTENT_MARGIN.x * 2.0, 0.0)
	_picture.add_child(column)
	var news_row: BoxContainer = UiFactory.box(false, 8)
	news_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(news_row)
	_news_icon = UiIcons.rect("bell", ICON_SIZE, Color.WHITE)
	news_row.add_child(_news_icon)
	_news = UiFactory.label("")
	_news.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_news.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	news_row.add_child(_news)
	var key_row: BoxContainer = UiFactory.box(false, 10)
	key_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(key_row)
	key_row.add_child(KeyCap.new(KEY_NAME))
	key_row.add_child(UiFactory.label("Phone", &"StrongLabel"))
	_badge_place = Control.new()
	_badge_place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_place.position = BADGE_POSITION
	_picture.add_child(_badge_place)
	mouse_entered.connect(_rise_to.bind(0.0))
	mouse_exited.connect(_rise_to.bind(REST_OFFSET))
	clear_news()


func show_news(title: String, color: Color) -> void:
	_news.text = title
	_news_icon.modulate = color


func clear_news() -> void:
	show_news(QUIET_TEXT, Color(1.0, 1.0, 1.0, 0.6))


## Counts the messages nobody has read yet.
func show_unread(count: int) -> void:
	if count == _unread:
		return
	_unread = count
	UiFactory.clear(_badge_place)
	if count > 0:
		_badge_place.add_child(ChatView.create_badge(count))


func _rise_to(height: float) -> void:
	if _rise != null:
		_rise.kill()
	_rise = create_tween()
	_rise.tween_property(_picture, "position:y", height, RISE_SECONDS)
