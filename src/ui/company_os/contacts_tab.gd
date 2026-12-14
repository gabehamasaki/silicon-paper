class_name ContactsTab
extends CompanyOsTab
## The phone book: everybody whose number the founder has, what they can do and where to find them.

const PHOTO_SIZE: float = 46.0
const PORTRAIT_SIZE: Vector2 = Vector2(104.0, 116.0)
const ICON_SIZE: float = 18.0
const BAR_HEIGHT: float = 8.0
const NOBODY_TEXT: String = "Nobody here yet. People with a speech bubble over their head are up for a chat. Talk to them on the street, then ask for their number."
const EVERYBODY: String = ""

## Set by CompanyOs. Opens the conversation with one of the friends from the story.
var request_chat: Callable

## Whose card is unfolded.
var _open_id: String = ""
## Only people of this community are listed.
var _community_id: String = EVERYBODY
## What the open contact wrote back last.
var _answer: String = ""


func build(column: BoxContainer) -> void:
	var session: GameSession = GameSession.current
	var people: PeopleEngine = session.people
	_build_network(column, people)
	var contacts: Array[Dictionary] = people.get_contacts()
	if contacts.is_empty():
		_add_hint(column, NOBODY_TEXT)
	else:
		_build_filter(column, contacts)
	for person: Dictionary in contacts:
		if _community_id in [EVERYBODY, str(person["community_id"])]:
			_build_contact(column, session, person)
	_build_friends(column, session)
	var acquaintances: Array[Dictionary] = people.get_acquaintances()
	if not acquaintances.is_empty():
		column.add_child(UiFactory.label("Met, but no number yet", UiFactory.HEADING))
		for person: Dictionary in acquaintances:
			_add_row(
				column, person, "Usually around %s" % people.get_usual_area_name(person), session.get_trust(str(person["person_id"]))
			)


func _build_network(column: BoxContainer, people: PeopleEngine) -> void:
	var level: Dictionary = people.get_network_level()
	var next: Dictionary = people.get_next_network_level()
	var count: int = people.get_contacts().size()
	var card: BoxContainer = UiFactory.card(column)
	var row: BoxContainer = UiFactory.box(false, 10)
	card.add_child(row)
	row.add_child(UiFactory.label(str(level["label"]), UiFactory.HEADING))
	row.add_child(UiFactory.spacer())
	row.add_child(UiFactory.label("%d contacts" % count))
	if not next.is_empty():
		var bar: ProgressBar = UiFactory.progress_bar(&"EnergyBar", BAR_HEIGHT)
		bar.max_value = float(next["contacts"])
		bar.value = count
		card.add_child(bar)
	var effects: Dictionary = level["effects"]
	var details: String = "A bigger network brings better paid contracts."
	if not effects.is_empty():
		details = UiFactory.describe_effects(effects)
	if not next.is_empty():
		details += "  Next level at %d contacts." % int(next["contacts"])
	card.add_child(UiFactory.label(details, UiFactory.MUTED, true))


func _build_filter(column: BoxContainer, contacts: Array[Dictionary]) -> void:
	var picker: OptionButton = OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.add_item("All communities")
	var ids: Array[String] = [EVERYBODY]
	for community: Dictionary in DataLoader.get_entries(CommunityEngine.CATALOG, "communities"):
		var community_id: String = community["community_id"]
		if contacts.any(func(person: Dictionary) -> bool: return person["community_id"] == community_id):
			picker.add_item(str(community["name"]))
			ids.append(community_id)
			if community_id == _community_id:
				picker.select(picker.item_count - 1)
	picker.item_selected.connect(func(index: int) -> void: _run(_set_community.bind(ids[index])))
	column.add_child(picker)


func _build_contact(column: BoxContainer, session: GameSession, person: Dictionary) -> void:
	var person_id: String = person["person_id"]
	var people: PeopleEngine = session.people
	var employer: CompanyData = people.get_employer(person_id)
	var role: String = "%s %s" % [people.get_tier_label(person), people.get_role_label(person)]
	var card: BoxContainer = _add_row(
		column, person, role if employer == null else "%s at %s" % [role, employer.company_name], session.get_trust(person_id), _toggle.bind(person_id)
	)
	if _open_id != person_id:
		return
	var candidate: EmployeeData = people.create_candidate(person_id)
	var row: BoxContainer = UiFactory.box(false, 12)
	card.add_child(row)
	var portrait: CharacterPortrait = CharacterPortrait.create(CharacterPortrait.Framing.BUST, PORTRAIT_SIZE)
	row.add_child(portrait)
	portrait.show_character(person["appearance"], "idle" if _answer.is_empty() else "wave")
	var facts: BoxContainer = UiFactory.box(true, 2)
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(facts)
	var skills: PackedStringArray = []
	for skill_id: String in candidate.skills:
		skills.append("%s %d" % [UiFactory.skill_label(skill_id), candidate.get_skill(skill_id)])
	facts.add_child(UiFactory.label(", ".join(skills), &"", true))
	facts.add_child(UiFactory.label(str(CommunityEngine.get_community(str(person["community_id"]))["name"]), UiFactory.MUTED, true))
	facts.add_child(UiFactory.label("Usually around %s" % people.get_usual_area_name(person), UiFactory.MUTED, true))
	card.add_child(UiFactory.label(_describe_job(session, person, candidate, employer), UiFactory.MUTED, true))
	if not _answer.is_empty():
		card.add_child(UiFactory.label("\"%s\"" % _answer, &"", true))
	var actions: HFlowContainer = HFlowContainer.new()
	card.add_child(actions)
	_add_action(actions, "Say hello", _say_hello.bind(person_id), people.can_say_hello(person_id), true)
	var blocker: String = people.get_meeting_blocker(person_id)
	_add_action(actions, "Ask to meet", _ask_to_meet.bind(person_id), blocker.is_empty())
	_add_action(actions, "Remove", people.remove_contact.bind(person_id), true)
	if not blocker.is_empty():
		card.add_child(UiFactory.label(blocker, UiFactory.MUTED, true))


func _describe_job(session: GameSession, person: Dictionary, candidate: EmployeeData, employer: CompanyData) -> String:
	if employer != null:
		return "Works for you."
	var status: String = DataLoader.get_section(PeopleEngine.CATALOG, "statuses")[person["status"]]
	var text: String = "%s. Wants %s a month." % [status, UiFactory.money(candidate.monthly_salary)]
	var needed: int = session.people.get_trust_to_hire(person)
	if session.get_trust(str(person["person_id"])) < needed:
		return "%s Would join you at trust %d." % [text, needed]
	return "%s Would join you. Make the offer in person, or on the Staff page at a desk." % text


## Friends from the story live in the chat, so their cards lead there.
func _build_friends(column: BoxContainer, session: GameSession) -> void:
	var chat: ChatEngine = session.story.chat
	var known: Array[Dictionary] = chat.get_known_contacts()
	if known.is_empty() or _community_id != EVERYBODY:
		return
	column.add_child(UiFactory.label("Friends and family", UiFactory.HEADING))
	for contact: Dictionary in known:
		var card: BoxContainer = UiFactory.card(column)
		var row: BoxContainer = UiFactory.box(false, 12)
		card.add_child(row)
		row.add_child(ChatArt.photo(contact, PHOTO_SIZE))
		_add_names(row, str(contact["name"]), str(contact["role"]))
		row.add_child(UiFactory.button("Message", request_chat.bind(str(contact["contact_id"])), true))


## A card with a round photo, a name and how much this person trusts the founder.
func _add_row(
	column: BoxContainer, person: Dictionary, details: String, trust: int, action: Callable = Callable()
) -> BoxContainer:
	var card: BoxContainer = UiFactory.card(column)
	var row: BoxContainer = UiFactory.box(false, 12)
	card.add_child(row)
	var color: String = CommunityEngine.get_community(str(person["community_id"]))["color"]
	row.add_child(ChatArt.photo({"name": person["name"], "color": color}, PHOTO_SIZE))
	_add_names(row, str(person["name"]), details)
	row.add_child(UiIcons.rect("heart", ICON_SIZE, Color(color)))
	row.add_child(UiFactory.label(str(trust)))
	if action.is_valid():
		var is_open: bool = _open_id == str(person["person_id"])
		_add_action(row, "Close" if is_open else "Open", action, true)
	return card


func _add_names(row: BoxContainer, title: String, details: String) -> void:
	var texts: BoxContainer = UiFactory.box(true, 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(texts)
	for part: Array in [[title, &"StrongLabel"], [details, UiFactory.MUTED]]:
		var label: Label = UiFactory.label(str(part[0]), StringName(str(part[1])))
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.tooltip_text = str(part[0])
		texts.add_child(label)


func _toggle(person_id: String) -> void:
	_open_id = "" if _open_id == person_id else person_id
	_answer = ""


func _set_community(community_id: String) -> void:
	_community_id = community_id


func _say_hello(person_id: String) -> void:
	_answer = GameSession.current.people.say_hello(person_id)


func _ask_to_meet(person_id: String) -> void:
	var people: PeopleEngine = GameSession.current.people
	if people.ask_to_meet(person_id):
		var lines: Dictionary = DataLoader.get_section(PeopleEngine.TALK_CATALOG, "phone")
		_answer = str(lines["meet_ok"]).format({
			"place": people.get_rules()["meeting_place"]["label"], "hour": int(people.get_rules()["meeting_until_hour"]),
		})
