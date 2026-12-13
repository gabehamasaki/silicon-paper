class_name BuildingLobby
extends WorldLocation
## Ground floor shared by every office building. Shows the name of the one it stands for.

var building_id: String = ""

@onready var _name_sign: Label3D = $BuildingName


func _ready() -> void:
	super()
	var building: BuildingData = GameState.real_estate.get_building(building_id)
	if building != null:
		_name_sign.text = building.get_sign_text()
