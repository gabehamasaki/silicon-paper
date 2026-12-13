class_name SynergyEngine
extends RefCounted
## Bonuses companies of one group give each other. A provider counts once it has a live product.

var _synergies: Array[Dictionary] = []
var _people_per_subscriber: float = 0.0


func _init(synergies: Array[Dictionary], rules: Dictionary) -> void:
	_synergies = synergies
	_people_per_subscriber = float(rules["people_per_subscriber"])


func get_synergies() -> Array[Dictionary]:
	return _synergies


## Verticals whose products have to be live somewhere in the group.
func get_provider_verticals(synergy: Dictionary) -> Array:
	return synergy.get("provider_verticals_all", [synergy.get("provider_vertical", "")])


func is_active(synergy: Dictionary, holding: HoldingData) -> bool:
	if not holding.is_chartered():
		return false
	for vertical_id: String in get_provider_verticals(synergy):
		if not _has_live_product(holding, vertical_id):
			return false
	return true


## Effect dictionaries that currently apply to the company.
func get_effects(company: CompanyData, holding: HoldingData) -> Array[Dictionary]:
	var effects: Array[Dictionary] = []
	for synergy: Dictionary in _synergies:
		if not synergy["beneficiary_verticals"].has(company.vertical_id) or not is_active(synergy, holding):
			continue
		var effect: Dictionary = synergy["effect"]
		if effect.has("revenue_bonus_per_million_users_pct"):
			effect = {"revenue_bonus_pct": get_telemetry_bonus_pct(synergy, holding)}
		effects.append(effect)
	return effects


func get_telemetry_bonus_pct(synergy: Dictionary, holding: HoldingData) -> float:
	var people: float = 0.0
	for company: CompanyData in holding.companies:
		if company.vertical_id != synergy["provider_vertical"]:
			continue
		for project: ProjectData in company.launched_products:
			people += project.subscribers * _people_per_subscriber
	var effect: Dictionary = synergy["effect"]
	return minf(
		people / 1000000.0 * float(effect["revenue_bonus_per_million_users_pct"]), float(effect["max_bonus_pct"])
	)


func _has_live_product(holding: HoldingData, vertical_id: String) -> bool:
	for company: CompanyData in holding.companies:
		if company.vertical_id != vertical_id:
			continue
		for project: ProjectData in company.launched_products:
			if project.stage != ProjectData.Stage.RETIRED:
				return true
	return false
