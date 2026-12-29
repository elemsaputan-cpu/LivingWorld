extends Node
## Weather, seasons and the day and night cycle.

const Calendar := preload("res://src/world/calendar.gd")
## effect on road speed, harvest, fire risk and daylight
const KINDS := {
	"clear": {"travel": 1.0, "harvest": 1.05, "fire": 1.5, "light": 1.0},
	"cloudy": {"travel": 1.0, "harvest": 1.0, "fire": 1.0, "light": 0.75},
	"rain": {"travel": 0.85, "harvest": 1.1, "fire": 0.4, "light": 0.6},
	"storm": {"travel": 0.7, "harvest": 0.8, "fire": 0.5, "light": 0.45},
	"typhoon": {"travel": 0.55, "harvest": 0.4, "fire": 0.6, "light": 0.35},
}
## chances per season, in the order of KINDS
const ODDS := [[45, 30, 20, 5, 0], [55, 25, 12, 6, 2], [30, 30, 25, 10, 5], [35, 40, 20, 5, 0]]
const WARMTH := [23.0, 30.0, 22.0, 15.0]
const CHANGE_EVERY := 360

var world: Node3D
var player: Node3D
var current := "clear"
var next_change := 0
## true holds the weather still, for tests
var frozen := false
var _rain := CPUParticles3D.new()
var _timer := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("persist")
	_rng.seed = world.data.world_seed + 1500
	var drop := BoxMesh.new()
	drop.size = Vector3(0.015, 0.45, 0.015)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.7, 0.8, 0.95, 0.5)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = material
	_rain.mesh = drop
	_rain.amount = 350
	_rain.lifetime = 0.7
	_rain.local_coords = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(16.0, 0.5, 16.0)
	_rain.direction = Vector3.DOWN
	_rain.spread = 3.0
	_rain.gravity = Vector3.ZERO
	_rain.initial_velocity_min = 18.0
	_rain.initial_velocity_max = 22.0
	_rain.emitting = false
	add_child(_rain)
	GameClock.minute_passed.connect(_on_minute)


func factor(key: String) -> float:
	return float(KINDS[current][key])


func temperature(now: int) -> float:
	@warning_ignore("integer_division")
	var day := now / 1440
	var swing := 5.0 * sin((now % 1440 - 540) / 1440.0 * TAU)
	return WARMTH[Calendar.season(day)] + swing - (1.0 - factor("light")) * 6.0


## 0 at night, 1 at midday.
func daylight(now: int) -> float:
	var hour := (now % 1440) / 60.0
	return clampf(minf(hour - 5.0, 19.5 - hour) / 2.0, 0.0, 1.0)


func _on_minute(now: int) -> void:
	if frozen or not NetSession.is_authority() or now < next_change:
		return
	next_change = now + CHANGE_EVERY
	@warning_ignore("integer_division")
	var odds: Array = ODDS[Calendar.season(now / 1440)]
	var roll := _rng.randi_range(1, 100)
	var names := KINDS.keys()
	for i in names.size():
		roll -= int(odds[i])
		if roll <= 0:
			current = names[i]
			return


func _process(delta: float) -> void:
	var wet := current in ["rain", "storm", "typhoon"]
	_rain.emitting = wet
	_rain.position = player.position + Vector3(0.0, 11.0, 0.0)
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.5
		apply_light()


## Sun, sky brightness and haze. The sky itself is not rebuilt, which is costly.
func apply_light() -> void:
	var day := daylight(GameClock.total_minutes)
	var dim := factor("light")
	var hour := (GameClock.total_minutes % 1440) / 60.0
	world.sun.light_energy = lerpf(0.05, 1.0, day) * dim
	world.sun.light_color = Color(1.0, 0.72, 0.5).lerp(Color(1.0, 0.97, 0.92), day)
	world.sun.rotation_degrees = Vector3(-15.0 - 55.0 * day, (hour - 12.0) * 12.0, 0.0)
	var settings: Environment = world.sky_settings
	settings.background_energy_multiplier = lerpf(0.12, 1.0, day) * lerpf(0.6, 1.0, dim)
	settings.fog_light_color = Color(0.04, 0.06, 0.12).lerp(Color(0.68, 0.76, 0.85) * lerpf(0.6, 1.0, dim), day)
	settings.fog_depth_end = 700.0 if dim > 0.7 else 420.0


func save_id() -> String:
	return "weather"


func get_save_data() -> Dictionary:
	return {"current": current, "next_change": next_change, "rng": str(_rng.state)}


func apply_save_data(data: Dictionary) -> void:
	var saved := str(data.get("current", "clear"))
	current = saved if KINDS.has(saved) else "clear"
	next_change = int(data.get("next_change", 0))
	_rng.state = str(data.get("rng", "0")).to_int()
