class_name ResearchEngine
extends RefCounted
## The three research trees: founder perks, company technology and headquarters projects.

## Everything that changes during a game. See SaveCodec.
const SAVED_FIELDS: Array[String] = ["_rival_patent_months", "_rng"]

enum UnlockStatus { AVAILABLE, UNLOCKED, MISSING_PREREQUISITE, NOT_ENOUGH_POINTS, UNKNOWN }

const LAYER_PLAYER: String = "player"
const LAYER_COMPANY: String = "company"
const LAYER_HOLDING: String = "holding"
const LICENSE_PRIVATE: String = "private"
const LICENSE_PATENT: String = "patent"
const LICENSE_OPEN_SOURCE: String = "open_source"
## Bought from the rival that patented the technology first.
const LICENSE_RIVAL: String = "rival_license"

var _player_nodes: Array[Dictionary] = []
var _company_tracks: Dictionary = {}
var _holding_nodes: Array[Dictionary] = []
var _rules: Dictionary
var _tech_effects: Dictionary
## Maps a patentable tech id to the month index in which a rival files for it.
var _rival_patent_months: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(research_catalog: Dictionary, group_rules: Dictionary, random_seed: int) -> void:
	_player_nodes.assign(research_catalog["layer_1_player_rpg_tree"]["nodes"])
	_company_tracks = research_catalog["layer_2_company_vertical_trees"]["tracks"]
	_holding_nodes.assign(research_catalog["layer_3_holding_hq_tree"]["nodes"])
	_rules = group_rules["research"]
	_tech_effects = group_rules["tech_effects"]
	_rng.seed = random_seed
	for vertical_id: String in _company_tracks:
		for node: Dictionary in _company_tracks[vertical_id]:
			if is_patentable(node):
				var noise: int = int(_rules["rival_patent_months_noise"])
				_rival_patent_months[node["id"]] = (
					int(node["tier"]) * int(_rules["rival_patent_months_per_tier"]) + _rng.randi_range(-noise, noise)
				)


# --- Layer 1: founder --------------------------------------------------------------------------


func get_player_nodes() -> Array[Dictionary]:
	return _player_nodes


func get_player_perk_status(founder: FounderData, perk_id: String) -> UnlockStatus:
	return _get_status(
		_find(_player_nodes, perk_id), founder.unlocked_player_perks, float(founder.perk_points), "cost"
	)


func unlock_player_perk(founder: FounderData, perk_id: String) -> bool:
	if get_player_perk_status(founder, perk_id) != UnlockStatus.AVAILABLE:
		return false
	founder.perk_points -= int(_find(_player_nodes, perk_id)["cost"])
	founder.unlocked_player_perks.append(perk_id)
	return true


func get_unlocked_effects(founder: FounderData) -> Array[Dictionary]:
	return _collect_effects(_player_nodes, founder.unlocked_player_perks)


# --- Layer 2: company --------------------------------------------------------------------------


func get_company_nodes(vertical_id: String) -> Array[Dictionary]:
	var nodes: Array[Dictionary] = []
	nodes.assign(_company_tracks.get(vertical_id, []))
	return nodes


func get_company_tech_status(company: CompanyData, tech_id: String) -> UnlockStatus:
	return _get_status(
		_find(get_company_nodes(company.vertical_id), tech_id), company.unlocked_company_techs,
		company.research_points, "rp_cost"
	)


## Every way the company may unlock the technology. A rival patent leaves only the paid license.
func get_license_modes(company: CompanyData, tech_id: String, rivals: RivalState) -> Array[String]:
	if rivals.patents.has(tech_id):
		return [LICENSE_RIVAL]
	var modes: Array[String] = [LICENSE_PRIVATE]
	var node: Dictionary = _find(get_company_nodes(company.vertical_id), tech_id)
	if is_patentable(node):
		modes.append(LICENSE_PATENT)
	if bool(node.get("open_sourceable", false)):
		modes.append(LICENSE_OPEN_SOURCE)
	return modes


func get_rival_license_cost(company: CompanyData, tech_id: String) -> float:
	var node: Dictionary = _find(get_company_nodes(company.vertical_id), tech_id)
	return float(node["rp_cost"]) * float(_rules["rival_license_cost_per_rp"])


## Money for a rival license is moved by the caller.
func unlock_company_tech(company: CompanyData, tech_id: String, mode: String, month_index: int, rivals: RivalState) -> bool:
	if get_company_tech_status(company, tech_id) != UnlockStatus.AVAILABLE:
		return false
	if not get_license_modes(company, tech_id, rivals).has(mode):
		return false
	company.research_points -= float(_find(get_company_nodes(company.vertical_id), tech_id)["rp_cost"])
	company.unlocked_company_techs.append(tech_id)
	company.tech_licenses[tech_id] = {"mode": mode, "month": month_index}
	return true


func get_tech_effects(tech_id: String) -> Dictionary:
	return _tech_effects.get(tech_id, {})


func get_company_effects(company: CompanyData) -> Array[Dictionary]:
	var effects: Array[Dictionary] = []
	for tech_id: String in company.unlocked_company_techs:
		effects.append(get_tech_effects(tech_id))
	return effects


## Royalties rivals pay for the running patents of a company, per month.
func get_monthly_royalties(company: CompanyData, month_index: int) -> float:
	var total: float = 0.0
	for tech_id: String in company.tech_licenses:
		var license: Dictionary = company.tech_licenses[tech_id]
		if license["mode"] != LICENSE_PATENT or month_index - int(license["month"]) > int(_rules["patent_months"]):
			continue
		var node: Dictionary = _find(get_company_nodes(company.vertical_id), tech_id)
		total += float(node["rp_cost"]) * float(_rules["patent_royalty_per_rp_monthly"])
	return total


func has_open_source(company: CompanyData) -> bool:
	for license: Dictionary in company.tech_licenses.values():
		if license["mode"] == LICENSE_OPEN_SOURCE:
			return true
	return false


func is_patentable(node: Dictionary) -> bool:
	return bool(node.get("patentable", false))


func get_company_node(vertical_id: String, tech_id: String) -> Dictionary:
	return _find(get_company_nodes(vertical_id), tech_id)


## Rivals file for whatever nobody owns yet. Returns { "tech_name", "rival_name" } of new patents.
func file_rival_patents(month_index: int, rivals: RivalState, companies: Array[CompanyData]) -> Array[Dictionary]:
	var filed: Array[Dictionary] = []
	for vertical_id: String in _company_tracks:
		for node: Dictionary in _company_tracks[vertical_id]:
			var tech_id: String = node["id"]
			if month_index < int(_rival_patent_months.get(tech_id, month_index + 1)) or rivals.patents.has(tech_id):
				continue
			_rival_patent_months.erase(tech_id)
			var candidates: Array[Dictionary] = []
			for rival: Dictionary in rivals.rivals.values():
				if rival["primary_verticals"].has(vertical_id) and not bool(rival.get("is_defunct", false)):
					candidates.append(rival)
			if candidates.is_empty() or _is_taken(tech_id, companies):
				continue
			var owner: Dictionary = candidates[_rng.randi_range(0, candidates.size() - 1)]
			rivals.patents[tech_id] = owner["rival_id"]
			filed.append({"tech_name": node["name"], "rival_name": owner["name"], "vertical": vertical_id})
	return filed


# --- Layer 3: headquarters ---------------------------------------------------------------------


func get_holding_nodes() -> Array[Dictionary]:
	return _holding_nodes


func get_holding_tech_status(holding: HoldingData, tech_id: String) -> UnlockStatus:
	return _get_status(_find(_holding_nodes, tech_id), holding.unlocked_hq_techs, holding.research_points, "rp_cost")


func unlock_holding_tech(holding: HoldingData, tech_id: String) -> bool:
	if get_holding_tech_status(holding, tech_id) != UnlockStatus.AVAILABLE:
		return false
	holding.research_points -= float(_find(_holding_nodes, tech_id)["rp_cost"])
	holding.unlocked_hq_techs.append(tech_id)
	return true


func get_holding_effects(holding: HoldingData) -> Array[Dictionary]:
	return _collect_effects(_holding_nodes, holding.unlocked_hq_techs)


# --- Internals ---------------------------------------------------------------------------------


func _get_status(node: Dictionary, unlocked: Array[String], points: float, cost_key: String) -> UnlockStatus:
	if node.is_empty():
		return UnlockStatus.UNKNOWN
	if unlocked.has(node["id"]):
		return UnlockStatus.UNLOCKED
	for prerequisite: String in node.get("prereq", []):
		if not unlocked.has(prerequisite):
			return UnlockStatus.MISSING_PREREQUISITE
	return UnlockStatus.AVAILABLE if points >= float(node[cost_key]) else UnlockStatus.NOT_ENOUGH_POINTS


func _collect_effects(nodes: Array[Dictionary], unlocked: Array[String]) -> Array[Dictionary]:
	var effects: Array[Dictionary] = []
	for node: Dictionary in nodes:
		if unlocked.has(str(node["id"])):
			effects.append(node["effect"])
	return effects


## A technology one of the companies already patented or published cannot be patented by rivals.
func _is_taken(tech_id: String, companies: Array[CompanyData]) -> bool:
	for company: CompanyData in companies:
		var mode: String = str(company.tech_licenses.get(tech_id, {}).get("mode", ""))
		if mode in [LICENSE_PATENT, LICENSE_OPEN_SOURCE]:
			return true
	return false


func _find(nodes: Array[Dictionary], node_id: String) -> Dictionary:
	for node: Dictionary in nodes:
		if node["id"] == node_id:
			return node
	return {}
