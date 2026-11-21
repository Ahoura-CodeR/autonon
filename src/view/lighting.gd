class_name CityLighting
extends Node3D
## Environment, sun and street lights for the 3D city. Reads World time only; never changes the simulation.
## Renderer is GL Compatibility (weak GPU), so SSAO stays behind a forward_plus check.

const QUALITY_LOW := 0
const QUALITY_MEDIUM := 1
const QUALITY_HIGH := 2

# hour, sun colour/energy, ambient colour/energy, sky brightness, fog colour, lamp factor
const KEYS: Array = [
	{"h": 0.0, "sun": "#6f5f9c", "e": 0.10, "amb": "#3b3358", "ae": 0.34, "bg": 0.24, "fog": "#2a2340", "night": 1.0},
	{"h": 4.8, "sun": "#6f5f9c", "e": 0.10, "amb": "#3b3358", "ae": 0.34, "bg": 0.24, "fog": "#2a2340", "night": 1.0},
	{"h": 6.4, "sun": "#ffb07a", "e": 0.62, "amb": "#7a6f86", "ae": 0.5, "bg": 0.45, "fog": "#6b5350", "night": 0.5},
	{"h": 9.0, "sun": "#ffe7c4", "e": 0.9, "amb": "#d3e0d6", "ae": 0.42, "bg": 1.0, "fog": "#bfcdbe", "night": 0.0},
	{"h": 15.5, "sun": "#fff2dc", "e": 0.94, "amb": "#d3e0d6", "ae": 0.42, "bg": 1.0, "fog": "#bcc9b8", "night": 0.0},
	{"h": 18.2, "sun": "#ffb070", "e": 0.85, "amb": "#a8887a", "ae": 0.5, "bg": 0.62, "fog": "#a97e64", "night": 0.2},
	{"h": 19.6, "sun": "#a87a92", "e": 0.30, "amb": "#4f4b64", "ae": 0.30, "bg": 0.30, "fog": "#433f55", "night": 0.7},
	{"h": 21.0, "sun": "#6f5f9c", "e": 0.10, "amb": "#3b3358", "ae": 0.34, "bg": 0.24, "fog": "#2a2340", "night": 1.0},
	{"h": 24.0, "sun": "#6f5f9c", "e": 0.10, "amb": "#3b3358", "ae": 0.34, "bg": 0.24, "fog": "#2a2340", "night": 1.0},
]

signal quality_changed

var world: World
var env: Environment
var sun: DirectionalLight3D
var lamps: Array[OmniLight3D] = []
var glass: StandardMaterial3D = null      # lit windows at night, owned by CityView
var quality := QUALITY_HIGH
var night := 0.0
## --litnight (off by default): lifts only the ambient floor after dark, so a camera that cannot see
## a lit window or lamp still gets a readable frame. Nothing else about the light is touched.
const LITNIGHT_AMBIENT := 0.5
var litnight := false


func _ready() -> void:
	litnight = litnight_requested(OS.get_cmdline_user_args())


## True for `--litnight` or `--litnight=1` among the user args (after the `--`).
static func litnight_requested(args: PackedStringArray) -> bool:
	for a in args:
		if a == "--litnight" or a == "--litnight=1":
			return true
	return false


func setup(w: World) -> void:
	world = w
	if env == null:
		_build_environment()
		_build_sun()
	apply_quality()


## Street lamps are additive detail: at night only the nearest few are worth their draw cost.
const LAMPS_LOW := 0
const LAMPS_MEDIUM := 4
const LAMPS_FAR := 12

func add_lamp(pos: Vector3) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = Color("#ffd39a")
	l.omni_range = 6.5
	l.omni_attenuation = 1.3
	l.light_energy = 0.0
	l.shadow_enabled = false
	l.visible = false
	add_child(l)
	lamps.append(l)


func free_lamps() -> void:
	for l in lamps:
		l.queue_free()
	lamps.clear()


func cycle_quality() -> void:
	set_quality((quality + 1) % 3)


func set_quality(value: int) -> void:
	var next := clampi(value, QUALITY_LOW, QUALITY_HIGH)
	if quality == next:
		apply_quality()
		return
	quality = next
	apply_quality()
	quality_changed.emit()


func quality_name() -> String:
	return ["Low", "Medium", "High"][quality]


func apply_quality() -> void:
	if sun != null:
		sun.shadow_enabled = quality == QUALITY_HIGH
		# A 70 m shadow range at this zoom means most of the map is inside the shadow frustum,
		# so every building and citizen is drawn twice. 32 m covers the streets around the
		# camera, and dropping the map from 4096 to 2048 halves the shadow pass bandwidth:
		# together that is ~4 fps on a GT 710 with no visible difference at street level.
		sun.shadow_blur = 1.6
		sun.shadow_opacity = 0.7
		sun.directional_shadow_max_distance = 32.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.12
		sun.directional_shadow_split_2 = 0.32
		sun.directional_shadow_split_3 = 0.62
	if env != null:
		env.glow_enabled = quality == QUALITY_HIGH
		env.fog_enabled = quality != QUALITY_LOW
		if RenderingServer.get_current_rendering_method() != "gl_compatibility":
			env.ssao_enabled = quality == QUALITY_HIGH
	# lamp visibility is decided per frame in _sample() by distance, not by quality alone


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "Environment"
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#4f86b8")
	sm.sky_horizon_color = Color("#d2e4ea")
	sm.ground_bottom_color = Color("#2b3a2e")
	sm.ground_horizon_color = Color("#a3a184")
	sm.sky_curve = 0.2
	sm.sun_angle_max = 22.0
	sky.sky_material = sm
	env.sky = sky
	env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c9d8cc")
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.05
	env.glow_strength = 0.9
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.06
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color("#bfcdbe")
	env.fog_light_energy = 0.5
	env.fog_density = 0.0025
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.3
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		env.ssao_enabled = true
		env.ssao_intensity = 1.8
		env.ssao_radius = 1.2
	we.environment = env
	add_child(we)


func _build_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_color = Color("#ffe7c4")
	sun.light_energy = 1.3
	sun.light_angular_distance = 1.2
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# 32 m instead of 70: at this zoom a 70 m shadow range puts most of the map inside the
	# shadow frustum, so every building and citizen is drawn a second time. 32 m covers the
	# streets around the camera with no visible difference at street level.
	sun.directional_shadow_max_distance = 32.0
	add_child(sun)


func _sample(hour: float) -> Dictionary:
	for i in range(KEYS.size() - 1):
		var a: Dictionary = KEYS[i]
		var b: Dictionary = KEYS[i + 1]
		if hour >= float(a["h"]) and hour <= float(b["h"]):
			var span := maxf(0.001, float(b["h"]) - float(a["h"]))
			var t := (hour - float(a["h"])) / span
			return {
				"sun": (a["sun"] as Color).lerp(b["sun"] as Color, t),
				"e": lerpf(float(a["e"]), float(b["e"]), t),
				"amb": (a["amb"] as Color).lerp(b["amb"] as Color, t),
				"ae": lerpf(float(a["ae"]), float(b["ae"]), t),
				"bg": lerpf(float(a["bg"]), float(b["bg"]), t),
				"fog": (a["fog"] as Color).lerp(b["fog"] as Color, t),
				"night": lerpf(float(a["night"]), float(b["night"]), t),
			}
	return KEYS[0]


func _process(_delta: float) -> void:
	if world == null or env == null or sun == null:
		return
	var s: Dictionary = _sample(float(world.minute_of_day()) / 60.0)
	night = float(s["night"])
	var sun_col: Color = s["sun"]
	var sun_e := float(s["e"])
	var storm := world.weather() == "storm"
	if storm:
		sun_col = sun_col.darkened(0.3)
		sun_e *= 0.55
		night = maxf(night, 0.45)
	sun.light_color = sun_col
	sun.light_energy = sun_e
	env.ambient_light_color = s["amb"]
	env.ambient_light_energy = float(s["ae"])
	if litnight:
		# scaled by `night`, so it only ever raises the value, and only when it is dark
		env.ambient_light_energy = maxf(env.ambient_light_energy, LITNIGHT_AMBIENT * night)
	env.background_energy_multiplier = float(s["bg"])
	env.fog_light_color = s["fog"]
	env.fog_density = 0.0075 if storm else 0.0025
	# Only the lamps near the camera are lit; a whole city of omni lights costs several fps in
	# GL Compatibility and the far ones are invisible at this zoom anyway.
	var cam := get_viewport().get_camera_3d()
	var budget := LAMPS_FAR if quality == QUALITY_HIGH else (LAMPS_MEDIUM if quality == QUALITY_MEDIUM else 0)
	var lit := 0
	if cam != null and night > 0.02 and budget > 0:
		lamps.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
			return cam.position.distance_squared_to(a.position) < cam.position.distance_squared_to(b.position))
	for l in lamps:
		var on := lit < budget and night > 0.02
		l.visible = on
		l.light_energy = night * 2.2 if on else 0.0
		if on:
			lit += 1
	if glass != null:
		glass.emission_energy_multiplier = night * 1.7
