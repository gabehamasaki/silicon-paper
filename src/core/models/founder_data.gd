class_name FounderData
extends RefCounted
## The player character. Belongs to the player, not to any company.

var founder_name: String = ""
var background_id: String = ""
## Maps an appearance slot (see data/character_parts.json) to a part id.
var appearance: Dictionary = {}
var personal_cash: float = 0.0
var energy: float = 0.0
var focus: float = 0.0
var stress: float = 0.0
## Maps skill id to its integer level.
var skills: Dictionary = {}
## Maps skill id to the experience collected towards its next level.
var skill_xp: Dictionary = {}
## Skill levels gained through play, which award perk points.
var skill_levels_gained: int = 0
var perk_points: int = 0
var unlocked_player_perks: Array[String] = []
## Standing among freelance clients.
var reputation: float = 0.0
## Minutes of burnout left. Zero means the founder is fine.
var burnout_minutes_left: int = 0
## Maps a hardware category to the item id installed in the home desk.
var installed_hardware: Dictionary = {}
## Counters that milestones are measured against.
var career_stats: Dictionary = {}
var completed_milestones: Array[String] = []
## Maps a story flag to the day number it was set on.
var story_flags: Dictionary = {}

var _skill_min: int = 0
var _skill_max: int = 0
var _vital_min: float = 0.0
var _vital_max: float = 0.0


static func from_catalog(
	name: String, background: Dictionary, founder_config: Dictionary, default_appearance: Dictionary
) -> FounderData:
	var founder: FounderData = FounderData.new()
	founder.founder_name = name
	founder.background_id = str(background["background_id"])
	founder.personal_cash = float(background["starting_cash"])
	founder.appearance = default_appearance.duplicate()
	founder.perk_points = int(founder_config["starting_perk_points"])
	founder._skill_min = int(founder_config["skill_min"])
	founder._skill_max = int(founder_config["skill_max"])
	founder._vital_min = float(founder_config["vital_min"])
	founder._vital_max = float(founder_config["vital_max"])
	var vitals: Dictionary = founder_config["starting_vitals"]
	founder.set_vitals(float(vitals["energy"]), float(vitals["focus"]), float(vitals["stress"]))
	var starting_skills: Dictionary = background["starting_skills"]
	for skill_id: String in founder_config["skill_ids"]:
		founder.set_skill(skill_id, int(starting_skills[skill_id]))
	return founder


func set_vitals(new_energy: float, new_focus: float, new_stress: float) -> void:
	energy = clampf(new_energy, _vital_min, _vital_max)
	focus = clampf(new_focus, _vital_min, _vital_max)
	stress = clampf(new_stress, _vital_min, _vital_max)


func set_skill(skill_id: String, level: int) -> void:
	skills[skill_id] = clampi(level, _skill_min, _skill_max)


func get_skill(skill_id: String) -> int:
	return int(skills.get(skill_id, _skill_min))


func is_skill_maxed(skill_id: String) -> bool:
	return get_skill(skill_id) >= _skill_max


func is_exhausted() -> bool:
	return energy <= _vital_min


func is_stress_maxed() -> bool:
	return stress >= _vital_max


func is_burned_out() -> bool:
	return burnout_minutes_left > 0


func get_stat(stat_id: String) -> float:
	return float(career_stats.get(stat_id, 0.0))


func add_stat(stat_id: String, amount: float) -> void:
	career_stats[stat_id] = get_stat(stat_id) + amount


func has_flag(flag_id: String) -> bool:
	return story_flags.has(flag_id)
