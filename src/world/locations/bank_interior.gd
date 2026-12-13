class_name BankInterior
extends WorldLocation
## Ledger Tower: one hall with the desk where funding rounds, listings and the group charter are signed.

const ROOM_SIZE: Vector2 = Vector2(10.0, 7.0)
const WALL_HEIGHT: float = 3.0
const WALL_THICKNESS: float = 0.2
const TILE_SIZE: float = 1.0
const FLOOR_COLOR: Color = Color("#CBD5E1")
const SEAM_COLOR: Color = Color("#94A3B8")
const BACK_WALL_COLOR: Color = Color("#1E293B")
const SIDE_WALL_COLOR: Color = Color("#273449")
const TRIM_COLOR: Color = Color("#F1F5F9")
const WOOD_COLOR: Color = Color("#5B3A29")
const MARBLE_COLOR: Color = Color("#F2E4D0")
const GOLD_COLOR: Color = Color("#F59E0B")
const SCREEN_COLOR: Color = Color("#10B981")
const DOOR_COLOR: Color = Color("#0EA5E9")
const SIGN_COLOR: Color = Color("#FBBF24")
const SIGN_TEXT: String = "LEDGER TOWER"
const TICKER_ROWS: int = 4

@onready var _desk: InteractableComponent = $Interactables/Desk
@onready var _exit_door: InteractableComponent = $Interactables/ExitDoor


func _ready() -> void:
	super()
	var room: Node3D = Node3D.new()
	room.name = "Room"
	add_child(room)
	_build_shell(room)
	_build_door(room, Vector3(_exit_door.position.x, 0.0, -ROOM_SIZE.y * 0.5))
	_build_desk(room, _desk.position + Vector3(0.0, 0.0, -0.9))
	_build_ticker_wall(room)


func _build_shell(room: Node3D) -> void:
	var half: Vector2 = ROOM_SIZE * 0.5
	FurnitureBuilder.add_box(room, Vector3(ROOM_SIZE.x, 0.2, ROOM_SIZE.y), Vector3(0.0, -0.1, 0.0), FLOOR_COLOR).name = "Floor"
	for index: int in range(1, int(ROOM_SIZE.y / TILE_SIZE)):
		FurnitureBuilder.add_box(
			room, Vector3(ROOM_SIZE.x, 0.004, 0.015), Vector3(0.0, 0.002, index * TILE_SIZE - half.y), SEAM_COLOR
		).name = "Seam%d" % index
	var wall_y: float = WALL_HEIGHT * 0.5
	FurnitureBuilder.add_box(
		room, Vector3(ROOM_SIZE.x + WALL_THICKNESS, WALL_HEIGHT, WALL_THICKNESS),
		Vector3(-WALL_THICKNESS * 0.5, wall_y, -half.y - WALL_THICKNESS * 0.5), BACK_WALL_COLOR
	).name = "WallBack"
	FurnitureBuilder.add_box(
		room, Vector3(WALL_THICKNESS, WALL_HEIGHT, ROOM_SIZE.y),
		Vector3(-half.x - WALL_THICKNESS * 0.5, wall_y, 0.0), SIDE_WALL_COLOR
	).name = "WallLeft"
	FurnitureBuilder.add_box(room, Vector3(ROOM_SIZE.x, 0.12, 0.04), Vector3(0.0, 0.06, -half.y + 0.02), TRIM_COLOR)
	FurnitureBuilder.add_box(room, Vector3(0.04, 0.12, ROOM_SIZE.y), Vector3(-half.x + 0.02, 0.06, 0.0), TRIM_COLOR)
	FurnitureBuilder.add_collider(room, Vector3(ROOM_SIZE.x + 4.0, 0.2, ROOM_SIZE.y + 4.0), Vector3(0.0, -0.1, 0.0))
	for side: float in [-1.0, 1.0]:
		FurnitureBuilder.add_collider(
			room, Vector3(0.4, WALL_HEIGHT, ROOM_SIZE.y + 1.0), Vector3(side * (half.x + 0.2), wall_y, 0.0)
		)
		FurnitureBuilder.add_collider(
			room, Vector3(ROOM_SIZE.x + 1.0, WALL_HEIGHT, 0.4), Vector3(0.0, wall_y, side * (half.y + 0.2))
		)
	var sign: Label3D = Label3D.new()
	sign.name = "Sign"
	sign.text = SIGN_TEXT
	sign.font_size = 96
	sign.outline_size = 14
	sign.modulate = SIGN_COLOR
	sign.double_sided = false
	sign.position = Vector3(-1.2, 2.45, -half.y + 0.04)
	room.add_child(sign)
	FurnitureBuilder.add_box(room, Vector3(6.4, 0.06, 0.06), Vector3(-1.2, 2.85, -half.y + 0.05), GOLD_COLOR, 2.0)


func _build_door(room: Node3D, base: Vector3) -> void:
	FurnitureBuilder.add_box(room, Vector3(1.16, 2.2, 0.06), base + Vector3(0.0, 1.1, 0.02), TRIM_COLOR)
	FurnitureBuilder.add_box(room, Vector3(0.96, 2.08, 0.06), base + Vector3(0.0, 1.04, 0.05), DOOR_COLOR)
	FurnitureBuilder.add_sphere(room, Vector3(0.1, 0.1, 0.1), base + Vector3(0.36, 1.0, 0.1), GOLD_COLOR)


## A long counter between the visitor and whoever works here, with a screen for the paperwork.
func _build_desk(room: Node3D, center: Vector3) -> void:
	FurnitureBuilder.add_box(room, Vector3(3.2, 1.0, 0.7), center + Vector3(0.0, 0.5, 0.0), WOOD_COLOR).name = "DeskBase"
	FurnitureBuilder.add_box(room, Vector3(3.4, 0.08, 0.85), center + Vector3(0.0, 1.04, 0.0), MARBLE_COLOR)
	FurnitureBuilder.add_box(room, Vector3(0.7, 0.45, 0.05), center + Vector3(0.0, 1.35, -0.1), BACK_WALL_COLOR)
	FurnitureBuilder.add_box(room, Vector3(0.62, 0.37, 0.02), center + Vector3(0.0, 1.35, -0.07), SCREEN_COLOR, 1.2).name = "Screen"
	FurnitureBuilder.add_box(room, Vector3(0.3, 0.12, 0.2), center + Vector3(1.1, 1.14, 0.0), GOLD_COLOR, 0.4)
	FurnitureBuilder.add_collider(room, Vector3(3.4, 1.2, 0.85), center + Vector3(0.0, 0.6, 0.0))


## Rows of light on the side wall, standing in for the prices of the exchange.
func _build_ticker_wall(room: Node3D) -> void:
	var wall_x: float = -ROOM_SIZE.x * 0.5 + 0.03
	for row: int in TICKER_ROWS:
		var color: Color = SCREEN_COLOR if row % 2 == 0 else GOLD_COLOR
		FurnitureBuilder.add_box(room, Vector3(0.03, 0.1, 4.6), Vector3(wall_x, 1.2 + row * 0.35, 0.0), color, 1.6)
