class_name HudCompanyList
extends ScrollContainer
## Every company of the player with its projects. It is as high as its content until the space runs out, then it scrolls.

const CARD_GAP: int = 8

## Space below the top edge of the list. Set by the overlay.
var available_height: float = 0.0:
	set = set_available_height

var _column: BoxContainer
## Maps a company id to its card.
var _cards: Dictionary = {}
## Companies the player folded or unfolded by hand. Maps a company id to whether it is unfolded.
var _choices: Dictionary = {}


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	custom_minimum_size = Vector2(HudTracker.WIDTH, 0.0)
	_column = UiFactory.box(true, CARD_GAP)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.minimum_size_changed.connect(_fit)
	add_child(_column)


## Only the managed company starts unfolded, so that a whole group fits on the screen.
func show_companies(companies: Array[CompanyData], managed: CompanyData) -> void:
	visible = not companies.is_empty()
	var old_ids: Array = _cards.keys()
	for company: CompanyData in companies:
		old_ids.erase(company.company_id)
		if not _cards.has(company.company_id):
			var new_card: HudCompanyCard = HudCompanyCard.new(company)
			new_card.toggled.connect(_on_card_toggled)
			_column.add_child(new_card)
			_cards[company.company_id] = new_card
		(_cards[company.company_id] as HudCompanyCard).show_company(company, _is_unfolded(company, managed))
	for company_id: String in old_ids:
		(_cards[company_id] as Node).queue_free()
		_cards.erase(company_id)


## Another game was loaded.
func clear() -> void:
	UiFactory.clear(_column)
	_cards.clear()
	_choices.clear()


func set_available_height(height: float) -> void:
	available_height = height
	_fit()


func _is_unfolded(company: CompanyData, managed: CompanyData) -> bool:
	return bool(_choices.get(company.company_id, company == managed))


func _fit() -> void:
	custom_minimum_size.y = minf(_column.get_combined_minimum_size().y, maxf(available_height, 0.0))


func _on_card_toggled(company_id: String) -> void:
	var operations: CompanyOperations = GameSession.current.operations
	_choices[company_id] = not _is_unfolded(GameState.holding.get_company(company_id), operations.company)
	show_companies(GameState.holding.companies, operations.company)
