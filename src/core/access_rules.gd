class_name AccessRules
extends RefCounted
## Decides what the founder may do from where they stand: the phone only reads, decisions
## need the right desk. Every rule comes from data/access_rules.json.

const CATALOG: String = "access_rules"
const SCOPE_PERSONAL: String = "personal"
const SCOPE_COMPANY: String = "company"
const COMPANY_REMOTE: String = "remote"
const COMPANY_WITHOUT_OFFICE: String = "without_office"
const COMPANY_TENANT: String = "tenant"
const TAB_SCOPE_ALL: String = "all"
const TAB_SCOPE_COMPANY: String = "company"
const TAB_SCOPE_HOLDING: String = "holding"
const STATION_OFFICE: String = "office"
const STATION_HEADQUARTERS: String = "headquarters"
const STATION_COMPUTER: String = "computer"
const PAGE_RESEARCH: String = "Research"

var _session: GameSession
var _station: Dictionary
## Company or holding the station belongs to. Empty for stations that belong to nobody.
var _entity_id: String = ""


func _init(session: GameSession) -> void:
	_session = session
	enter(get_default_station_id())


static func get_default_station_id() -> String:
	return str(DataLoader.get_catalog(CATALOG)["default_station_id"])


static func get_station_ids() -> Array[String]:
	var ids: Array[String] = []
	for station: Dictionary in DataLoader.get_entries(CATALOG, "stations"):
		ids.append(str(station["station_id"]))
	return ids


## The terminal of an office floor serves its tenant: a company, or the group at headquarters.
static func get_floor_station_id(tenant_id: String) -> String:
	if tenant_id == FloorSlot.NO_OCCUPANT:
		return ""
	return STATION_HEADQUARTERS if tenant_id == GameState.HOLDING_ENTITY_ID else STATION_OFFICE


static func has_computer(founder: FounderData) -> bool:
	return founder.installed_hardware.has(str(DataLoader.get_section(CATALOG, "computer")["hardware_category"]))


static func is_computer(item: Dictionary) -> bool:
	return str(item["category"]) == str(DataLoader.get_section(CATALOG, "computer")["hardware_category"])


## Returns why this hardware cannot be bought, or an empty string.
static func get_hardware_blocker(founder: FounderData, item: Dictionary) -> String:
	if is_computer(item) or has_computer(founder):
		return ""
	return str(DataLoader.get_section(CATALOG, "computer")["part_blocker"])


## Returns why this workspace cannot be used, or an empty string.
static func get_workspace_blocker(founder: FounderData, workspace: Dictionary) -> String:
	if bool(workspace.get("requires_computer", false)) and not has_computer(founder):
		return str(DataLoader.get_section(CATALOG, "computer")["missing_text"])
	return ""


static func has_office(company: CompanyData) -> bool:
	for building: BuildingData in GameState.real_estate.buildings.values():
		for slot: FloorSlot in building.floors:
			if slot.occupant_company_id == company.company_id:
				return true
	return false


## Sits down at a station. Returns false for stations that do not exist.
func enter(station_id: String, entity_id: String = "") -> bool:
	if not get_station_ids().has(station_id):
		return false
	_station = DataLoader.find_entry(CATALOG, "stations", "station_id", station_id)
	_entity_id = entity_id
	return true


func get_station_id() -> String:
	return str(_station["station_id"])


func get_entity_id() -> String:
	return _entity_id


func get_title() -> String:
	return str(_station["title"])


func get_intro() -> String:
	return str(_station["intro"])


func get_pages() -> Array[String]:
	var pages: Array[String] = []
	pages.assign(_station["pages"])
	return pages


func shows_companies() -> bool:
	return bool(_station["shows_companies"])


## Which half of a page with company and group content this station shows.
func get_tab_scope() -> String:
	return str(_station["tab_scope"])


## True when decisions on this page can be made here for the given company (null before the first one).
func can_act(page_id: String, company: CompanyData) -> bool:
	if not (_station["pages"] as Array).has(page_id):
		return false
	if (_station["free_pages"] as Array).has(page_id):
		return true
	var company_scope: String = str(_station["company_scope"])
	if company_scope == COMPANY_REMOTE:
		return _is_remote(page_id, company)
	if _get_page_scope(page_id) != SCOPE_COMPANY:
		return true
	match company_scope:
		COMPANY_WITHOUT_OFFICE:
			return company == null or not has_office(company)
		COMPANY_TENANT:
			return company != null and company.company_id == _entity_id
	return true


## Tells where to go instead. Empty when the page can be used here.
func get_hint(page_id: String, company: CompanyData) -> String:
	if can_act(page_id, company):
		return ""
	var hints: Dictionary = DataLoader.get_section(CATALOG, "hints")
	if _get_page_scope(page_id) != SCOPE_COMPANY:
		return str(hints[page_id])
	if company == null:
		return str(hints["no_company"])
	var hint_id: String = "company_with_office" if has_office(company) else "company_without_office"
	return str(hints[hint_id]) % company.company_name


## Pages about one company at a time.
func is_company_page(page_id: String) -> bool:
	return _get_page_scope(page_id) == SCOPE_COMPANY


func _get_page_scope(page_id: String) -> String:
	return str(DataLoader.find_entry(CATALOG, "pages", "page_id", page_id)["scope"])


## Executives answer the phone: a CEO for one company, a director for a whole page.
func _is_remote(page_id: String, company: CompanyData) -> bool:
	for entry: Dictionary in DataLoader.get_entries(CATALOG, "remote_access"):
		if not (entry["pages"] as Array).has(page_id):
			continue
		if bool(entry["per_company"]):
			if company != null and _session.operations.group.get_ceo(company) != null:
				return true
		elif GameState.holding.get_director(str(entry["role_id"])) != null:
			return true
	return false
