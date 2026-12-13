class_name BuildingSign
extends Label3D
## Name board on a facade. Shows the naming rights label once the group owns the whole building.

@export var building_id: String = ""


func _ready() -> void:
	var building: BuildingData = GameState.real_estate.get_building(building_id)
	if building == null or building.naming_rights_label.is_empty():
		return
	# The board keeps its width, so longer names are written smaller.
	pixel_size *= minf(float(text.length()) / building.naming_rights_label.length(), 1.0)
	text = building.naming_rights_label
