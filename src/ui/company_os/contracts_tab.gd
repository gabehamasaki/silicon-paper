class_name ContractsTab
extends CompanyOsTab
## Freelance work. A computer shows a table with the whole story of one offer, the phone a short list.

const PRICE_COLOR: Color = Color("#FBBF24")
const GOOD_COLOR: Color = Color("#5EEAD4")
const SKILL_WIDTH: float = 170.0
const WORK_WIDTH: float = 80.0
const PAY_WIDTH: float = 84.0
const DETAIL_WIDTH: float = 360.0
const LEVEL_WIDTH: float = 48.0
const ROW_MARGIN: int = 14
const ROW_PADDING: int = 8
const PAPER_MARGIN: int = 18
const SKILL_TILE_SIZE: float = 74.0
const ACCEPT_SIZE: Vector2 = Vector2(150.0, 50.0)
## Icon and color of every skill on the card of an offer.
const SKILL_LOOKS: Dictionary = {
	"engineering": ["code", "#38BDF8"],
	"architecture": ["node_graph", "#8B5CF6"],
	"product_ux": ["palette", "#F43F5E"],
	"ai_data": ["brain", "#10B981"],
	"negotiation": ["speech_bubble", "#F59E0B"],
	"leadership": ["megaphone", "#2563EB"],
}

## The offer whose card is open.
var _chosen_id: String = ""


func build(column: BoxContainer) -> void:
	var session: GameSession = GameSession.current
	var active: FreelanceContract = session.freelance.active_contract
	if is_compact:
		column.add_child(UiFactory.label("Active Contract", UiFactory.HEADING))
	if active != null:
		_build_active(column, active, session)
	elif is_compact:
		_add_hint(column, "None. Accept an offer, then work at your desk or at Byte & Brew.")
	if is_compact:
		column.add_child(UiFactory.label("Offers (new ones every morning)", UiFactory.HEADING))
		for offer: FreelanceContract in session.freelance.offers:
			_add_short_offer(column, offer, session)
	else:
		_build_board(column, session)


func _build_active(column: BoxContainer, active: FreelanceContract, session: GameSession) -> void:
	var card: BoxContainer = UiFactory.card(column)
	var header: BoxContainer = UiFactory.box(false, 8)
	card.add_child(header)
	header.add_child(UiFactory.label(active.title, UiFactory.HEADING))
	header.add_child(UiFactory.label(active.client, UiFactory.MUTED))
	header.add_child(UiFactory.spacer())
	header.add_child(UiFactory.label(UiFactory.money(active.payout), &"CashLabel"))
	if is_compact:
		_add_hint(card, active.description)
	var bar: ProgressBar = UiFactory.progress_bar(&"EnergyBar")
	bar.value = active.get_progress_pct()
	card.add_child(bar)
	var row: BoxContainer = UiFactory.box(false, 14)
	card.add_child(row)
	row.add_child(UiFactory.label("%d%% done, quality %d" % [floori(active.get_progress_pct()), roundi(active.get_quality())]))
	row.add_child(UiFactory.spacer())
	var due: Label = UiFactory.label("due in %dh" % floori(session.get_hours_until_deadline()))
	due.add_theme_color_override("font_color", PRICE_COLOR)
	row.add_child(due)
	if not is_compact:
		_add_action(row, "Abandon", session.abandon_contract, true)


## The phone shows what an offer asks for and pays. The whole story is read at a computer.
func _add_short_offer(column: BoxContainer, offer: FreelanceContract, session: GameSession) -> void:
	var card: BoxContainer = UiFactory.card(column, 4)
	var header: BoxContainer = UiFactory.box(false, 10)
	card.add_child(header)
	header.add_child(UiFactory.label(offer.title, &"StrongLabel", true))
	var payout: Label = _add_price(header, offer)
	payout.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.add_child(UiFactory.label(offer.client, UiFactory.MUTED))
	var row: BoxContainer = UiFactory.box(false, 8)
	card.add_child(row)
	var level: int = session.founder.get_skill(offer.skill_id)
	var chip: PanelContainer = PanelContainer.new()
	chip.theme_type_variation = &"PhoneGoodChip" if level >= offer.difficulty else &"PhoneChip"
	chip.add_child(UiFactory.label("%s %d/%d" % [UiFactory.skill_label(offer.skill_id), level, offer.difficulty], &"PhoneAppLabel"))
	row.add_child(chip)
	row.add_child(UiFactory.spacer())
	row.add_child(UiFactory.label("%dh, due in %dd" % [roundi(offer.effort_hours), offer.deadline_days], UiFactory.MUTED))


func _build_board(column: BoxContainer, session: GameSession) -> void:
	var chosen: FreelanceContract = _get_chosen(session)
	if chosen == null:
		_add_hint(column, "No offers left. New ones arrive every morning.")
		return
	var board: BoxContainer = UiFactory.box(false, 20)
	column.add_child(board)
	var table: BoxContainer = UiFactory.box(true, 6)
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.add_child(table)
	var title: BoxContainer = UiFactory.box(false, 10)
	table.add_child(title)
	title.add_child(UiFactory.label("Offers for today", UiFactory.HEADING))
	title.add_child(UiFactory.spacer())
	title.add_child(UiFactory.label(
		"No active contract" if session.freelance.active_contract == null else "One contract at a time", UiFactory.MUTED
	))
	_add_table_head(table)
	for offer: FreelanceContract in session.freelance.offers:
		_add_table_row(table, offer, session, offer == chosen)
	_build_detail(board, chosen, session)


## Falls back to the first offer when the chosen one is gone.
func _get_chosen(session: GameSession) -> FreelanceContract:
	for offer: FreelanceContract in session.freelance.offers:
		if offer.contract_id == _chosen_id:
			return offer
	return session.freelance.offers[0] if not session.freelance.offers.is_empty() else null


func _choose(contract_id: String) -> void:
	_chosen_id = contract_id


func _add_table_head(table: BoxContainer) -> void:
	var head: PanelContainer = PanelContainer.new()
	head.theme_type_variation = &"DeskTableHead"
	table.add_child(head)
	var row: BoxContainer = UiFactory.box(false, 12)
	head.add_child(row)
	_add_cell(row, "Job", 0.0, UiFactory.MUTED)
	_add_cell(row, "Skill", SKILL_WIDTH, UiFactory.MUTED)
	_add_cell(row, "Work", WORK_WIDTH, UiFactory.MUTED)
	_add_cell(row, "Pays", PAY_WIDTH, UiFactory.MUTED)


func _add_table_row(table: BoxContainer, offer: FreelanceContract, session: GameSession, is_chosen: bool) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"DeskRowChosen" if is_chosen else &"DeskRow"
	table.add_child(panel)
	# Not a margin of the panel, because the button has to reach the edges.
	var padding: MarginContainer = MarginContainer.new()
	padding.add_theme_constant_override("margin_left", ROW_MARGIN)
	padding.add_theme_constant_override("margin_right", ROW_MARGIN)
	padding.add_theme_constant_override("margin_top", ROW_PADDING)
	padding.add_theme_constant_override("margin_bottom", ROW_PADDING)
	panel.add_child(padding)
	var row: BoxContainer = UiFactory.box(false, 12)
	padding.add_child(row)
	var job: BoxContainer = UiFactory.box(true, 0)
	job.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(job)
	_add_cell(job, offer.title, 0.0, &"StrongLabel")
	_add_cell(job, offer.client, 0.0, UiFactory.MUTED)
	var level: int = session.founder.get_skill(offer.skill_id)
	var is_able: bool = level >= offer.difficulty
	var skill: BoxContainer = UiFactory.box(true, 2)
	skill.custom_minimum_size = Vector2(SKILL_WIDTH, 0.0)
	skill.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(skill)
	skill.add_child(UiFactory.label(UiFactory.skill_label(offer.skill_id)))
	var level_row: BoxContainer = UiFactory.box(false, 10)
	skill.add_child(level_row)
	var bar: ProgressBar = UiFactory.progress_bar(&"HudEnergyBar" if is_able else &"HudAmberBar", 8.0)
	bar.max_value = maxf(offer.difficulty, 1.0)
	bar.value = level
	level_row.add_child(bar)
	var numbers: Label = UiFactory.label("%d/%d" % [level, offer.difficulty], &"StrongLabel")
	numbers.custom_minimum_size = Vector2(LEVEL_WIDTH, 0.0)
	numbers.add_theme_color_override("font_color", GOOD_COLOR if is_able else PRICE_COLOR)
	level_row.add_child(numbers)
	_add_cell(row, "%dh" % roundi(offer.effort_hours), WORK_WIDTH)
	_add_price(row, offer).custom_minimum_size = Vector2(PAY_WIDTH, 0.0)
	# Lies over the whole row, so a click anywhere chooses the offer.
	var button: Button = UiFactory.button("", _run.bind(_choose.bind(offer.contract_id)))
	button.theme_type_variation = &"DeskRowButton"
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.add_child(button)


## The chosen offer on paper: who asks, why, what it takes and the decision.
func _build_detail(board: BoxContainer, offer: FreelanceContract, session: GameSession) -> void:
	var paper: PanelContainer = PanelContainer.new()
	paper.theme_type_variation = &"PaperCard"
	paper.custom_minimum_size = Vector2(DETAIL_WIDTH, 0.0)
	board.add_child(paper)
	var column: BoxContainer = UiFactory.box(true, 0)
	paper.add_child(column)
	var look: Array = SKILL_LOOKS.get(offer.skill_id, ["briefcase", "#10B981"])
	var head: PanelContainer = PanelContainer.new()
	head.theme_type_variation = &"PaperHead"
	column.add_child(head)
	var tile: TextureRect = GameArt.rect(GameArt.UI, OsAppButton.TILE_ID, SKILL_TILE_SIZE)
	tile.self_modulate = Color(str(look[1]))
	head.add_child(tile)
	var icon: TextureRect = UiIcons.rect(str(look[0]), SKILL_TILE_SIZE * OsAppButton.ICON_SHARE, Color.WHITE)
	icon.position = Vector2.ONE * SKILL_TILE_SIZE * (1.0 - OsAppButton.ICON_SHARE) * 0.5
	tile.add_child(icon)
	var padding: MarginContainer = MarginContainer.new()
	padding.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		padding.add_theme_constant_override(side, PAPER_MARGIN)
	column.add_child(padding)
	var body: BoxContainer = UiFactory.box(true, 6)
	padding.add_child(body)
	body.add_child(UiFactory.label(offer.title, &"PaperTitle", true))
	body.add_child(UiFactory.label(offer.client, &"PaperText"))
	body.add_child(UiFactory.label(offer.description, &"PaperText", true))
	_add_fact(body, UiFactory.skill_label(offer.skill_id), "%d of %d needed" % [session.founder.get_skill(offer.skill_id), offer.difficulty])
	_add_fact(body, "Work", "about %dh" % roundi(offer.effort_hours))
	_add_fact(body, "Deadline", "%d days" % offer.deadline_days)
	var gap: Control = UiFactory.spacer()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(gap)
	var decision: BoxContainer = UiFactory.box(false, 10)
	body.add_child(decision)
	decision.add_child(UiFactory.label(UiFactory.money(offer.payout), &"PaperPrice"))
	decision.add_child(UiFactory.spacer())
	var accept: Button = _add_action(
		decision, "Accept", session.accept_contract.bind(offer.contract_id), session.freelance.active_contract == null, true
	)
	accept.custom_minimum_size = ACCEPT_SIZE


func _add_fact(body: BoxContainer, caption: String, value: String) -> void:
	var line: ColorRect = ColorRect.new()
	line.color = Color("#CBD5E1")
	line.custom_minimum_size = Vector2(0.0, 1.0)
	body.add_child(line)
	var row: BoxContainer = UiFactory.box(false, 8)
	body.add_child(row)
	row.add_child(UiFactory.label(caption, &"PaperText"))
	row.add_child(UiFactory.spacer())
	row.add_child(UiFactory.label(value, &"PaperStrong"))


func _add_price(row: BoxContainer, offer: FreelanceContract) -> Label:
	var result: Label = UiFactory.label(UiFactory.money(offer.payout), &"StrongLabel")
	result.add_theme_color_override("font_color", PRICE_COLOR)
	row.add_child(result)
	return result


## A cell without a width takes the space the others leave.
func _add_cell(row: BoxContainer, text: String, width: float, variation: StringName = &"") -> void:
	var label: Label = UiFactory.label(text, variation)
	label.custom_minimum_size = Vector2(width, 0.0)
	if width <= 0.0:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS_FORCE
	row.add_child(label)
