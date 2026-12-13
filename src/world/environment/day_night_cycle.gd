class_name DayNightCycle
extends Node
## Drives sun, sky and street lights of an outdoor scene from the world clock.

const SUNRISE_START: float = 5.0
const SUNRISE_END: float = 8.0
const SUNSET_START: float = 17.0
const SUNSET_END: float = 20.5

@export var sun: DirectionalLight3D
@export var world_environment: WorldEnvironment
## Parent of the lights that turn on after dark.
@export var night_lights: Node3D
## Emissive material shared by every building pane.
@export var window_material: StandardMaterial3D

@export_group("Look")
@export var day_sun_color: Color = Color("#fff4e2")
@export var dusk_sun_color: Color = Color("#ff9d5c")
@export var day_sky_color: Color = Color("#9cc9ea")
@export var night_sky_color: Color = Color("#0b1120")
@export var day_ambient_color: Color = Color("#c3d4ea")
@export var night_ambient_color: Color = Color("#4a5c94")
@export_range(0.0, 3.0, 0.05) var day_sun_energy: float = 1.15
@export_range(0.0, 3.0, 0.05) var day_ambient_energy: float = 0.6
@export_range(0.0, 3.0, 0.05) var night_ambient_energy: float = 0.5
@export_range(0.0, 5.0, 0.05) var window_glow: float = 1.1


func _process(_delta: float) -> void:
	var clock: WorldClockState = GameState.world_clock
	apply_time(clock.hour + clock.minute / 60.0)


func apply_time(hour: float) -> void:
	var daylight: float = get_daylight(hour)
	sun.light_energy = day_sun_energy * daylight
	sun.light_color = dusk_sun_color.lerp(day_sun_color, daylight)
	sun.visible = daylight > 0.01
	var environment: Environment = world_environment.environment
	environment.background_color = night_sky_color.lerp(day_sky_color, daylight)
	environment.ambient_light_color = night_ambient_color.lerp(day_ambient_color, daylight)
	environment.ambient_light_energy = lerpf(night_ambient_energy, day_ambient_energy, daylight)
	night_lights.visible = daylight < 0.5
	window_material.emission_energy_multiplier = window_glow * (1.0 - daylight)


## 0.0 at night, 1.0 during the day, blending around sunrise and sunset.
static func get_daylight(hour: float) -> float:
	return smoothstep(SUNRISE_START, SUNRISE_END, hour) * (1.0 - smoothstep(SUNSET_START, SUNSET_END, hour))
