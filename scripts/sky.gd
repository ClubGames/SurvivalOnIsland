class_name DayNight
extends RefCounted
## Смена дня и ночи: небо (шейдер), солнце/луна, туман, окружающий свет

const SUNRISE := 5.5
const SUNSET := 20.0
const NIGHT_START := 20.3
const NIGHT_END := 5.6

var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var daylight := 1.0
var sun_dir := Vector3.UP
var horizon := Color.WHITE

func _init(parent: Node, quality: String) -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.2
	env.fog_sky_affect = 0.0
	env.glow_enabled = quality != "low"
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.ssao_enabled = quality == "high"
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.5
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = quality != "low"
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality == "high" else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 160.0 if quality == "high" else 100.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	parent.add_child(sun)

static func sstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func update(hour: float) -> void:
	var a: float
	if hour >= SUNRISE and hour <= SUNSET:
		a = (hour - SUNRISE) / (SUNSET - SUNRISE) * PI
	else:
		var nh := hour - SUNSET if hour > SUNSET else hour + 24.0 - SUNSET
		a = PI + nh / (24.0 - SUNSET + SUNRISE) * PI
	var elev := sin(a)
	sun_dir = Vector3(cos(a), elev, 0.35).normalized()
	var day := sstep(-0.08, 0.25, elev)
	var dusk := clampf(1.0 - absf(elev) / 0.3, 0.0, 1.0) * (1.0 - sstep(0.2, 0.45, elev))
	daylight = day
	var top := Color("05080f").lerp(Color("3a7bd5"), day)
	horizon = Color("0b1220").lerp(Color("b9dcf2"), day).lerp(Color("f08a4b"), dusk * 0.75)
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", horizon)
	sky_mat.set_shader_parameter("sun_dir", sun_dir)
	sky_mat.set_shader_parameter("sun_color", Color(1, lerpf(0.5, 0.92, day), lerpf(0.25, 0.75, day)))
	sky_mat.set_shader_parameter("stars", 1.0 - sstep(-0.15, 0.1, elev))
	env.fog_light_color = horizon
	env.fog_depth_begin = lerpf(15.0, 70.0, day)
	env.fog_depth_end = lerpf(170.0, 560.0, day)
	# свет: днём солнце, ночью луна
	var ld := sun_dir if elev > -0.05 else -sun_dir
	if ld.y < 0.15:
		ld.y = 0.15
	ld = ld.normalized()
	sun.look_at_from_position(Vector3.ZERO, -ld, Vector3.UP if absf(ld.y) < 0.99 else Vector3.FORWARD)
	if elev > -0.05:
		sun.light_energy = lerpf(0.15, 1.6, sstep(-0.05, 0.3, elev))
		sun.light_color = Color(1, lerpf(0.6, 0.95, day), lerpf(0.45, 0.85, day))
	else:
		sun.light_energy = 0.28
		sun.light_color = Color(0.55, 0.65, 0.95)
	env.ambient_light_color = Color(lerpf(0.3, 0.7, day), lerpf(0.36, 0.78, day), lerpf(0.6, 0.92, day))
	env.ambient_light_energy = lerpf(0.45, 0.85, day)
	env.ambient_light_sky_contribution = 0.0
