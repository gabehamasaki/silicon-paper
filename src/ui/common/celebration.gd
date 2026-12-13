class_name Celebration
extends Control
## Confetti over the whole screen for launches the critics love and for won awards.

const COLORS: Array[Color] = [Color("#38BDF8"), Color("#10B981"), Color("#F59E0B"), Color("#F43F5E")]
const PIECE_SIZE: Vector2i = Vector2i(9, 5)
const FALL_SPEED: float = 260.0
const FALL_GRAVITY: float = 220.0

var _config: Dictionary


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_config = DataLoader.get_section("audio_config", "celebration")
	EventBus.project_launched.connect(_on_project_launched)
	EventBus.awards_ceremony_completed.connect(_on_ceremony_completed)


func celebrate() -> void:
	for color: Color in COLORS:
		_add_burst(color)


func _add_burst(color: Color) -> void:
	var burst: CPUParticles2D = CPUParticles2D.new()
	var image: Image = Image.create_empty(PIECE_SIZE.x, PIECE_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	burst.texture = ImageTexture.create_from_image(image)
	burst.color = color
	burst.amount = ceili(float(_config["pieces"]) / COLORS.size())
	burst.lifetime = float(_config["seconds"])
	burst.one_shot = true
	burst.explosiveness = 0.75
	burst.position = Vector2(size.x * 0.5, -20.0)
	burst.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	burst.emission_rect_extents = Vector2(size.x * 0.5, 10.0)
	burst.direction = Vector2.DOWN
	burst.spread = 35.0
	burst.gravity = Vector2(0.0, FALL_GRAVITY)
	burst.initial_velocity_min = FALL_SPEED * 0.4
	burst.initial_velocity_max = FALL_SPEED
	burst.angular_velocity_min = -360.0
	burst.angular_velocity_max = 360.0
	burst.scale_amount_min = 0.6
	burst.scale_amount_max = 1.4
	burst.finished.connect(burst.queue_free)
	add_child(burst)
	burst.emitting = true


## Contracts of the founder use the same signal, and a CEO on autopilot celebrates alone.
func _on_project_launched(company_id: String, _project_id: String, score: float) -> void:
	var company: CompanyData = GameState.holding.get_company(company_id)
	if company != null and not company.autopilot_enabled and score >= float(_config["min_launch_score"]):
		celebrate()


func _on_ceremony_completed(_year: int, winners: Dictionary) -> void:
	for winner: Dictionary in winners.values():
		if GameSession.current.operations.find_project_owner(str(winner.get("project_id", ""))) != null:
			celebrate()
			return
