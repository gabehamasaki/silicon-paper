class_name FreelanceContract
extends RefCounted
## One offer on the contract board, or the contract the founder is working on.

var contract_id: String = ""
var template_id: String = ""
var title: String = ""
var client: String = ""
var description: String = ""
var skill_id: String = ""
var difficulty: int = 0
var effort_hours: float = 0.0
var payout: float = 0.0
var deadline_days: int = 0
var reputation_reward: float = 0.0
var speed_effects: Array[String] = []

## Total simulated minute by which the work must be delivered. Set on acceptance.
var deadline_minute: int = 0
var progress_hours: float = 0.0
## Sum of quality * progress, so quality is averaged over the work actually done.
var weighted_quality: float = 0.0


func get_progress_pct() -> float:
	return clampf(progress_hours / effort_hours, 0.0, 1.0) * 100.0 if effort_hours > 0.0 else 0.0


func get_quality() -> float:
	return weighted_quality / progress_hours if progress_hours > 0.0 else 0.0


func is_finished() -> bool:
	return progress_hours >= effort_hours
