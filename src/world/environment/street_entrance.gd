class_name StreetEntrance
extends Node3D
## A door with a sign above it, for places of the street that have no modeled front of their own.

const FRAME_COLOR: Color = Color("#F1F5F9")
const LEAF_COLOR: Color = Color("#0EA5E9")
const KNOB_COLOR: Color = Color("#F59E0B")
const PLATE_COLOR: Color = Color("#1E293B")

@export var sign_text: String = ""
@export var sign_color: Color = Color("#FBBF24")


func _ready() -> void:
	FurnitureBuilder.add_box(self, Vector3(1.3, 2.3, 0.08), Vector3(0.0, 1.15, 0.0), FRAME_COLOR)
	FurnitureBuilder.add_box(self, Vector3(1.06, 2.14, 0.08), Vector3(0.0, 1.07, 0.03), LEAF_COLOR)
	FurnitureBuilder.add_sphere(self, Vector3(0.1, 0.1, 0.1), Vector3(0.4, 1.05, 0.09), KNOB_COLOR)
	FurnitureBuilder.add_box(self, Vector3(2.6, 0.5, 0.08), Vector3(0.0, 2.7, 0.0), PLATE_COLOR)
	var label: Label3D = Label3D.new()
	label.name = "Sign"
	label.text = sign_text
	label.font_size = 64
	label.outline_size = 8
	label.modulate = sign_color
	label.double_sided = false
	label.position = Vector3(0.0, 2.7, 0.05)
	add_child(label)
