class_name RestSpot
extends RefCounted
## One piece of furniture in a break area. Derived from the layout, never saved.

var item_id: String = ""
var cell: Vector2i = Vector2i.ZERO
## Maps a need id to what one visit gives back.
var needs: Dictionary = {}
var places: int = 1
var taken: int = 0


func is_free() -> bool:
	return taken < places
