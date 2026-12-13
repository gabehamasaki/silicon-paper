class_name EffectSet
extends RefCounted
## Combines effect dictionaries from backgrounds, perks and hardware into single values.

var _sources: Array[Dictionary] = []


func add_source(effects: Dictionary) -> void:
	_sources.append(effects)


## Product of every source that defines the key. 1.0 when none does.
func get_multiplier(effect_id: String) -> float:
	var result: float = 1.0
	for source: Dictionary in _sources:
		result *= float(source.get(effect_id, 1.0))
	return result


## Sum of every source that defines the key. 0.0 when none does.
func get_bonus(effect_id: String) -> float:
	var result: float = 0.0
	for source: Dictionary in _sources:
		result += float(source.get(effect_id, 0.0))
	return result


## Largest value any source defines, or the fallback when none does.
func get_max(effect_id: String, fallback: float) -> float:
	var result: float = fallback
	for source: Dictionary in _sources:
		result = maxf(result, float(source.get(effect_id, fallback)))
	return result


## True when a source switches the feature on.
func has_feature(effect_id: String) -> bool:
	return get_bonus(effect_id) > 0.0


## A new set with the sources of this one and the given ones.
func combined_with(sources: Array[Dictionary]) -> EffectSet:
	var result: EffectSet = EffectSet.new()
	result._sources = _sources + sources
	return result


## Product of several effect ids that mean the same thing in different catalogs.
func get_multiplier_of(effect_ids: Array) -> float:
	var result: float = 1.0
	for effect_id: String in effect_ids:
		result *= get_multiplier(effect_id)
	return result


func get_bonus_of(effect_ids: Array) -> float:
	var result: float = 0.0
	for effect_id: String in effect_ids:
		result += get_bonus(effect_id)
	return result
