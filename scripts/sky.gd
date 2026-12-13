class_name DayNight
extends RefCounted
## Смена дня и ночи: небо (шейдер), солнце/луна, туман, окружающий свет

const SUNRISE := 5.5
const SUNSET := 20.0
const NIGHT_START := 20.3
const NIGHT_END := 5.6
## Длина дня и ночи в секундах (0.16: день — 15 минут, ночь — 5 минут; в 0.15.2 было 10 и 3).
## День — 14,7 игровых часа (5:36–20:18), ночь — 9,3 часа
const DAY_SEC := 900.0
const NIGHT_SEC := 300.0

var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var daylight := 1.0
var sun_dir := Vector3.UP
var horizon := Color.WHITE
var blood := 0.0          # кровавая луна (0..1): красная луна, багровое небо и свет
# погода (0.20, задаёт Weather): тучи, туман, вспышка молнии, песчаная мгла, снежная пелена
var overcast := 0.0
var fog_k := 0.0
var flash := 0.0
var haze := 0.0
var snow := 0.0
# 0.31: камера под водой (0..1) и прозрачность воды (маска — видно дальше)
var under := 0.0
var under_clear := 0.0
# 0.33: камера в пещере (0..1): солнце и свет неба туда почти не доходят
var cave := 0.0

func _init(parent: Node, quality: String) -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	# небо меняется каждый кадр (облака, время суток) — отражения и окружающий свет обновляются постепенно
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128 if quality == "high" else Sky.RADIANCE_SIZE_64
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# окружающий свет — частично от неба (тени голубоватые, на закате тёплые), отражения неба на гладких поверхностях
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if quality != "low" else Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if quality != "low" else Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_curve = 1.2
	env.fog_sky_affect = 0.0
	# воздушная перспектива: дальние горы растворяются в цвете неба, а не в сером тумане
	env.fog_aerial_perspective = 0.55
	env.fog_sun_scatter = 0.25
	env.glow_enabled = quality != "low"
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.ssao_enabled = quality != "low"
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.6 if quality == "high" else 1.2
	env.ssao_light_affect = 0.15
	# отражённый свет между поверхностями (SSIL) — только на высоком качестве
	env.ssil_enabled = quality == "high"
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.06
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
	# мягкие тени (полутень растёт с расстоянием до предмета)
	sun.light_angular_distance = 0.6 if quality == "high" else 0.0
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
	if blood > 0.0:
		var bk := blood * (1.0 - day * 0.7)
		top = top.lerp(Color("1a0306"), bk * 0.8)
		horizon = horizon.lerp(Color("4a0a08"), bk * 0.75)
	# тучи: небо серее и темнее, в песчаную бурю — рыжая мгла, в метель — белёсая
	if overcast > 0.0:
		var grey := Color("8d969f").lerp(Color("0a0d12"), 1.0 - day) * lerpf(1.0, 0.7, overcast)
		top = top.lerp(grey * 0.85, overcast * 0.85)
		horizon = horizon.lerp(grey, overcast * 0.75)
	if haze > 0.0:
		var dust := Color("c48a52").lerp(Color("2a1a10"), 1.0 - day)
		top = top.lerp(dust, haze * 0.8)
		horizon = horizon.lerp(dust, haze * 0.9)
	if snow > 0.0:
		var wh := Color("d9e0e8").lerp(Color("1a1e26"), 1.0 - day)
		top = top.lerp(wh, snow * 0.6)
		horizon = horizon.lerp(wh, snow * 0.8)
	if flash > 0.0:
		top = top.lerp(Color("c9d4ff"), flash * 0.7)
		horizon = horizon.lerp(Color("dfe6ff"), flash * 0.6)
	sky_mat.set_shader_parameter("cloud_cover", lerpf(0.45, 0.97, overcast))
	sky_mat.set_shader_parameter("moon_color", Color(0.85, 0.9, 1.0).lerp(Color(1.0, 0.22, 0.12), blood))
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", horizon)
	sky_mat.set_shader_parameter("sun_dir", sun_dir)
	sky_mat.set_shader_parameter("sun_color", Color(1, lerpf(0.5, 0.92, day), lerpf(0.25, 0.75, day)))
	sky_mat.set_shader_parameter("stars", 1.0 - sstep(-0.15, 0.1, elev))
	env.fog_light_color = horizon
	env.fog_depth_begin = lerpf(lerpf(15.0, 70.0, day), 1.0, fog_k)
	env.fog_depth_end = lerpf(lerpf(170.0, 560.0, day), 38.0 if haze > 0.5 or snow > 0.5 else 55.0, fog_k)
	# под водой: густая сине-зелёная толща — без маски видно метров на 12, в маске — на 30
	if under > 0.0:
		var deep := Color(0.05, 0.3, 0.36).lerp(Color(0.01, 0.04, 0.07), 1.0 - day)
		env.fog_light_color = env.fog_light_color.lerp(deep, under)
		env.fog_depth_begin = lerpf(env.fog_depth_begin, lerpf(0.0, 4.0, under_clear), under)
		env.fog_depth_end = lerpf(env.fog_depth_end, lerpf(12.0, 30.0, under_clear), under)
	env.fog_aerial_perspective = lerpf(0.55, 0.0, under)
	env.fog_sky_affect = under
	# у глубинного тумана плотность — его предел вдали: над водой прежняя (по умолчанию 0.01), под водой — почти сплошная толща
	env.fog_density = lerpf(0.01, 0.96, under)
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
		sun.light_energy = 0.28 + blood * 0.08
		sun.light_color = Color(0.55, 0.65, 0.95).lerp(Color(0.95, 0.35, 0.28), blood)
	# за тучами солнце слабее; молния на миг заливает всё холодным светом
	sun.light_energy *= 1.0 - 0.7 * overcast - 0.3 * fog_k * (1.0 - overcast)
	if flash > 0.0:
		sun.light_energy += flash * 2.2
		sun.light_color = sun.light_color.lerp(Color(0.8, 0.86, 1.0), flash)
	env.ambient_light_color = Color(lerpf(0.3, 0.7, day), lerpf(0.36, 0.78, day), lerpf(0.6, 0.92, day))
	# свет неба ярче ровного цвета — при нём окружающий свет слабее, чтобы трава не «выгорала»
	var sky_amb := env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = lerpf(0.42, 0.7, day) if sky_amb else lerpf(0.45, 0.85, day)
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_energy *= 1.0 - 0.25 * overcast
	env.ambient_light_energy += flash * 0.8
	# облака: днём белые с серо-голубой тенью, на закате розово-оранжевые, ночью тёмные
	var cl := Color(0.09, 0.1, 0.14).lerp(Color(1.0, 0.98, 0.95), day).lerp(Color(1.0, 0.62, 0.4), dusk * 0.7)
	var cs := Color(0.03, 0.035, 0.05).lerp(Color(0.55, 0.6, 0.68), day).lerp(Color(0.42, 0.3, 0.36), dusk * 0.6)
	# грозовые тучи — тяжёлые, серо-свинцовые
	cl = cl.lerp(Color(0.32, 0.34, 0.38) * lerpf(0.25, 1.0, day), overcast * 0.8).lerp(Color(0.9, 0.92, 1.0), flash * 0.8)
	cs = cs.lerp(Color(0.1, 0.11, 0.13) * lerpf(0.3, 1.0, day), overcast * 0.85)
	sky_mat.set_shader_parameter("cloud_light", cl)
	sky_mat.set_shader_parameter("cloud_shade", cs)
	# 0.33: в пещере темно — солнце не светит, свет неба едва пробивается от входа; туман густеет к глубине
	if cave > 0.0:
		sun.light_energy *= 1.0 - cave
		env.ambient_light_energy = lerpf(env.ambient_light_energy, 0.035, cave)
		env.ambient_light_color = env.ambient_light_color.lerp(Color(0.4, 0.45, 0.6), cave)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.01, 0.012, 0.016), cave * 0.85)
		env.fog_depth_begin = lerpf(env.fog_depth_begin, 8.0, cave * 0.7)
		env.fog_depth_end = lerpf(env.fog_depth_end, 70.0, cave * 0.7)
