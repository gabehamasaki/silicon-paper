extends Node
## Global signal contract. Mirrors GDD.md section 10.2 exactly; locked after Phase 0.

# Time
signal minute_passed(total_minutes: int)
signal hour_passed(hour: int, day: int)
signal day_passed(day: int, month: int, year: int)
signal month_passed(month: int, year: int)
signal quarter_passed(quarter: int, year: int)
signal simulation_speed_changed(speed_multiplier: float)

# World & Real Estate
signal interaction_requested(interaction_type: String, payload_id: String, source_node: Node)
signal scene_transition_requested(target_scene_id: String, spawn_point_id: String)
signal floor_transition_requested(building_id: String, floor_index: int)
signal build_mode_toggled(is_active: bool)
signal real_estate_changed(building_id: String, floor_index: int, ownership_mode: String)

# Founder & RPG
signal founder_vitals_changed(energy: float, focus: float, stress: float)
signal founder_skill_leveled_up(skill_id: String, new_level: int)
signal npc_trust_changed(npc_id: String, new_trust: int)
signal dialogue_started(dialogue_id: String, npc_id: String)
signal dialogue_ended(dialogue_id: String)

# Holding, Companies & Research
signal company_founded(company_id: String, vertical_id: String)
signal holding_founded(holding_name: String)
signal autopilot_toggled(company_id: String, enabled: bool, policy: String)
signal cash_changed(entity_id: String, new_cash: float, delta: float, reason: String)
signal research_unlocked(layer: String, entity_id: String, tech_id: String, license_mode: String)

# Projects, Games, Awards & Market
signal project_started(company_id: String, project_id: String)
signal project_progress_updated(company_id: String, project_id: String, progress_pct: float, bugs: int)
signal project_launched(company_id: String, project_id: String, launch_score: float)
signal game_review_published(project_id: String, critic_score: float, review_quotes: Array[String])
signal rival_project_announced(rival_id: String, project_name: String, vertical: String, target_quarter: String, hype: float)
signal rival_project_launched(rival_id: String, project_name: String, vertical: String, score: float)
signal awards_nominees_announced(year: int, nominations: Dictionary)
signal awards_ceremony_completed(year: int, winners: Dictionary)
signal stock_price_updated(ticker: String, new_price: float, change_pct: float)
signal market_alert_posted(severity: String, title: String, description: String)
