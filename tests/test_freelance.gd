extends HeadlessTestCase
## Contract board, solo work, payouts and deadlines.

const MINUTES_PER_DAY: int = 1440

var _session: GameSession


func before_each() -> void:
	SimulationClock.stop()
	_session = GameSession.start_new("Test Founder", "garage_hacker", {}, 7)
	_session.founder.installed_hardware["computer"] = "pc_brickpad_refurbished"


func test_templates_are_valid() -> bool:
	var skill_ids: Array = DataLoader.get_section("simulation_config", "founder")["skill_ids"]
	var known_effects: Dictionary = {}
	for item: Dictionary in DataLoader.get_entries("parody_registry", "hardware_items"):
		known_effects.merge(item["effects"])
	for template: Dictionary in DataLoader.get_entries("freelance_contracts", "templates"):
		check(skill_ids.has(template["skill_id"]), "%s uses an unknown skill" % template["template_id"])
		for effect_id: String in template["speed_effects"]:
			check(known_effects.has(effect_id), "%s uses unknown effect %s" % [template["template_id"], effect_id])
		if template.has("required_npc_id"):
			check(
				not DataLoader.find_entry("npcs", "npcs", "npc_id", str(template["required_npc_id"])).is_empty(),
				"%s requires an unknown NPC" % template["template_id"]
			)
	return true


func test_board_respects_requirements() -> bool:
	check_equal(_session.freelance.offers.size(), 5, "A new founder sees a full board")
	for offer: FreelanceContract in _session.freelance.offers:
		check(offer.difficulty < 24, "Beginner board has no advanced contract: %s" % offer.template_id)
	GameState.world_clock.npc_trust["npc_priya_pitchford"] = 100
	var was_offered: bool = false
	for _day: int in range(30):
		_session.freelance.refresh_board(_session.founder, GameState.world_clock.npc_trust, _session.effects)
		for offer: FreelanceContract in _session.freelance.offers:
			was_offered = was_offered or offer.template_id == "pitchford_prototype"
	check(was_offered, "Trust unlocks the NPC's contract")
	return true


func test_contract_can_be_completed() -> bool:
	var offer: FreelanceContract = _session.freelance.offers[0]
	var cash_before: float = _session.founder.personal_cash
	check(not _session.start_work("home_desk", 60), "Work needs an accepted contract")
	check(_session.accept_contract(offer.contract_id), "Offer is accepted")
	check(not _session.accept_contract(_session.freelance.offers[0].contract_id), "Only one contract at a time")
	var skill_xp_before: int = _session.founder.get_skill(offer.skill_id)
	for _sitting: int in range(12):
		if _session.freelance.active_contract == null:
			break
		_session.founder.set_vitals(100.0, 100.0, 0.0)
		check(_session.start_work("home_desk", 240), "Work session starts")
		SimulationClock.advance_minutes(240)
	check(_session.freelance.active_contract == null, "Contract is finished")
	check(_session.founder.personal_cash > cash_before, "Client pays")
	check(_session.founder.reputation > 0.0, "Reputation grows")
	check(_session.founder.get_skill(offer.skill_id) > skill_xp_before, "The used skill improves")
	check(_session.founder.completed_milestones.has("first_contract"), "First contract milestone")
	return true


func test_missed_deadline_fails_contract() -> bool:
	_session.founder.reputation = 20.0
	var offer: FreelanceContract = _session.freelance.offers[0]
	_session.accept_contract(offer.contract_id)
	SimulationClock.advance_minutes(offer.deadline_days * MINUTES_PER_DAY)
	check(_session.freelance.active_contract == null, "Overdue contract is closed")
	check(_session.founder.reputation < 20.0, "Failing costs reputation")
	return true


func test_hardware_and_skill_speed_up_work() -> bool:
	var contract: FreelanceContract = FreelanceContract.new()
	contract.skill_id = "engineering"
	contract.difficulty = 30
	contract.speed_effects = ["compile_speed"]
	var plain: EffectSet = EffectSet.new()
	var boosted: EffectSet = EffectSet.new()
	boosted.add_source({"compile_speed": 1.5})
	var base_speed: float = _session.freelance.get_work_speed(contract, _session.founder, plain, 1.0)
	check_equal(base_speed, 1.0, "Matching skill and full focus work at normal speed")
	check_equal(_session.freelance.get_work_speed(contract, _session.founder, boosted, 1.0), 1.5, "Hardware speed")
	_session.founder.set_skill("engineering", 50)
	check(_session.freelance.get_work_speed(contract, _session.founder, plain, 1.0) > base_speed, "Skill speed")
	_session.founder.set_vitals(100.0, 10.0, 0.0)
	check(_session.freelance.get_work_speed(contract, _session.founder, plain, 1.0) < base_speed, "Low focus is slower")
	return true


func test_coworking_costs_money() -> bool:
	var cash_before: float = _session.founder.personal_cash
	_session.accept_contract(_session.freelance.offers[0].contract_id)
	check(_session.start_work("cafe_desk", 120), "Coworking starts")
	check_equal(_session.founder.personal_cash, cash_before - 12.0, "Two hours at six each")
	return true
