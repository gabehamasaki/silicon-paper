class_name LoopingMover
extends Node3D
## Moves along X and wraps around. Used for street traffic.

@export_range(-20.0, 20.0, 0.1, "suffix:m/s") var speed: float = 5.0
@export_range(1.0, 100.0, 0.5, "suffix:m") var half_range: float = 34.0


func _process(delta: float) -> void:
	position.x = wrapf(position.x + speed * delta, -half_range, half_range)
