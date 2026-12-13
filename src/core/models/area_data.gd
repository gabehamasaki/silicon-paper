class_name AreaData
extends RefCounted
## A painted part of a floor with a function from data/areas.json.

var area_id: String = ""
var type_id: String = ""
## Cell indices of the floor, counted row by row from the back left corner.
var cells: Array[int] = []
