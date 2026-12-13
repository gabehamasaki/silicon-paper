class_name WallView3D
extends Node3D
## Shows the walls and doors the player built on one floor. Doors swing open for whoever comes near.

const SWING_DISTANCE: float = 0.95
const SWING_ANGLE: float = PI * 0.5
const SWING_SPEED: float = 9.0

## Entries: { "leaf": Node3D, "center": Vector3 }.
var _doors: Array[Dictionary] = []


func rebuild(slot: FloorSlot, grid_size: Vector2i, layout: OfficeLayout) -> void:
	_doors.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for wall: Dictionary in slot.walls:
		var item_id: String = str(wall["item_id"])
		# Only walls stop the founder, so nobody gets stuck in a door frame.
		var model: Node3D = FurnitureBuilder.build(layout.get_structure(item_id), not layout.is_door(item_id))
		model.transform = get_edge_transform(FloorPlan.get_edge(wall), grid_size)
		add_child(model)
		var leaf: Node3D = FurnitureBuilder.find_leaf(model)
		if leaf != null:
			_doors.append({"leaf": leaf, "center": model.position})


## Transform of a piece of wall relative to the center of the floor.
static func get_edge_transform(edge: Vector3i, grid_size: Vector2i) -> Transform3D:
	var corner: Vector3 = Vector3(edge.x - grid_size.x * 0.5, 0.0, edge.y - grid_size.y * 0.5)
	if edge.z == FloorPlan.AXIS_BACK:
		return Transform3D(Basis.IDENTITY, corner + Vector3(0.5, 0.0, 0.0))
	return Transform3D(Basis(Vector3.UP, FurnitureBuilder.QUARTER_TURN), corner + Vector3(0.0, 0.0, 0.5))


func get_door_count() -> int:
	return _doors.size()


## How far the door is open, from 0 to 1.
func get_door_opening(index: int) -> float:
	return (_doors[index]["leaf"] as Node3D).rotation.y / SWING_ANGLE


## people are positions relative to this node.
func swing_doors(people: PackedVector3Array, delta: float) -> void:
	for door: Dictionary in _doors:
		var center: Vector3 = door["center"]
		var leaf: Node3D = door["leaf"]
		var target: float = 0.0
		for person: Vector3 in people:
			if Vector2(person.x - center.x, person.z - center.z).length_squared() < SWING_DISTANCE * SWING_DISTANCE:
				target = SWING_ANGLE
				break
		leaf.rotation.y = lerpf(leaf.rotation.y, target, 1.0 - exp(-SWING_SPEED * delta))
