class_name ModelAnimator
extends Node
## Moves the loose parts of one generated model: wheels, fans, tree crowns, lamps, blinking lights.
## A part is a mesh called "<motion><number>_<material>", and data/world_models.json describes each motion.

const CATALOG_NAME: String = "world_models"
const AXES: Dictionary = {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}

var _parts: Array[MeshInstance3D] = []
var _rules: Array[Dictionary] = []
var _rest: Array[Transform3D] = []
## Gives neighbouring models a rhythm of their own.
var _phase: float = 0.0
var _time: float = 0.0
var _mover: LoopingMover


## Adds an animator to the model when one of its parts can move.
static func attach(model: Node3D) -> ModelAnimator:
	var motions: Dictionary = DataLoader.get_section(CATALOG_NAME, "motions")
	var animator: ModelAnimator = ModelAnimator.new()
	for child: Node in model.get_children():
		var part: MeshInstance3D = child as MeshInstance3D
		var motion: String = get_motion(str(child.name))
		if part != null and motions.has(motion):
			animator._parts.append(part)
			animator._rules.append(motions[motion])
			animator._rest.append(part.transform)
	if animator._parts.is_empty():
		animator.free()
		return null
	animator.name = "Animator"
	model.add_child(animator)
	return animator


## "wheel12_solid" is a "wheel". Parts that stand still have no motion.
static func get_motion(part_name: String) -> String:
	if not part_name.contains("_"):
		return ""
	return part_name.get_slice("_", 0).rstrip("0123456789")


func _ready() -> void:
	var model: Node3D = get_parent() as Node3D
	_mover = model.get_parent() as LoopingMover
	_phase = absf(model.global_position.x * 0.73 + model.global_position.z * 0.41)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_time += delta
	for index: int in range(_parts.size()):
		_animate(_parts[index], _rules[index], _rest[index], delta)


func _animate(part: MeshInstance3D, rule: Dictionary, rest: Transform3D, delta: float) -> void:
	var axis: Vector3 = AXES[rule.get("axis", "y")]
	var period: float = float(rule.get("period", 1.0))
	var wave: float = sin((_time / period + _phase) * TAU)
	match str(rule["type"]):
		"roll":
			# Rolling towards +x turns a wheel backwards around z.
			var speed: float = absf(_mover.speed) if _mover != null else 0.0
			part.rotate_object_local(axis, -speed / float(rule["radius"]) * delta)
		"spin":
			part.rotate_object_local(axis, deg_to_rad(float(rule["degrees_per_second"])) * delta)
		"sway":
			var angle: float = deg_to_rad(float(rule["degrees"]))
			var second_wave: float = sin((_time / period * 0.71 + _phase) * TAU)
			part.transform = rest * Transform3D(Basis.from_euler(Vector3(angle * second_wave, 0.0, angle * wave)), Vector3.ZERO)
		"hover":
			part.position = rest.origin + axis * float(rule["distance"]) * wave
		"rise":
			part.scale = Vector3(1.0, 1.0 + float(rule["stretch"]) * wave, 1.0)
		"blink":
			part.visible = fposmod(_time / period + float(rule.get("shift", 0.0)), 1.0) < 0.5
