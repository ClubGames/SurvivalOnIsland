class_name Weather
extends Node3D
## Погода (0.20): ясно, облачно, дождь, гроза, туман. Решает хозяин партии (или одиночная игра),
## гости получают её по сети. У игрока погода смешивается с биомом: в пустыне дождь и гроза
## превращаются в песчаную бурю, в снегах — в снегопад и метель; в грозу на море — шторм
## (высокие волны, плот и лодку бьёт волнами).
## Дождь заливает костры под открытым небом и мочит игрока (мокрому холоднее — см. Player.env_temp),
## а бочка для дождя набирает воду. В тумане и в бурю враги видят хуже.

const KINDS := ["clear", "cloudy", "rain", "storm", "fog"]
const NAMES := {"clear": "Ясно", "cloudy": "Облачно", "rain": "Дождь", "storm": "Гроза", "fog": "Туман"}
## длительность погоды, секунд: [от, до] (сутки ≈ 1200 с)
const DUR := {"clear": [480.0, 900.0], "cloudy": [300.0, 600.0], "rain": [220.0, 420.0], "storm": [180.0, 320.0], "fog": [200.0, 360.0]}
## вес выбора следующей погоды (на «Новой игре+» грозы и туманы чаще)
const WEIGHTS := {"clear": 40.0, "cloudy": 26.0, "rain": 18.0, "storm": 9.0, "fog": 8.0}
const RAMP := 25.0              # секунд на смену погоды (дождь усиливается и стихает плавно)
const FIRE_OUT := 8.0           # столько секунд ливня под открытым небом выдерживает костёр (в грозу — меньше)
const BARREL_FILL := 30.0       # секунд сильного дождя на одну бутылку воды в бочке
const BARREL_MAX := 4
const OPEN_SKY := 30.0          # проверка «под открытым небом»: луч вверх на столько метров

var game
var enabled := true             # автотесты старых версий: всегда ясно
var kind := "clear"
var t_left := 600.0             # сколько ещё продлится текущая погода
var t_total := 600.0
var k := 0.0                    # сила погоды 0..1 (плавно растёт в начале и спадает к концу)
# погода у игрока (смесь с биомом), 0..1
var rain_k := 0.0
var snow_k := 0.0
var sand_k := 0.0
var fog_k := 0.0
var wind_k := 0.0
var overcast := 0.0
var sea_k := 0.0                # шторм на море
var local_name := "Ясно"
var flash := 0.0                # вспышка молнии (свет неба)
var bolt_t := 8.0
var _fire_t := 0.0
var _msg_t := 0.0
var _announced := ""
var rain_p: GPUParticles3D
var snow_p: GPUParticles3D
var sand_p: GPUParticles3D
var collider: GPUParticlesCollisionHeightField3D
var bolt: MeshInstance3D
var bolt_life := 0.0
var thunder_q: Array = []       # [через сколько секунд, громкость]

func setup(g) -> void:
	game = g
	name = "Weather"
	var q: String = String(g.settings.get("quality", "med"))
	var lots := 1.0 if q == "high" else (0.6 if q == "med" else 0.35)
	rain_p = _particles(int(2600 * lots), 0.95, Vector3(18, 1, 18), Vector3(0, -1, 0), 19.0, 24.0, 9.8,
		Color(0.72, 0.78, 0.86, 0.32), Vector3(0.012, 0.6, 0.012), true)
	snow_p = _particles(int(2400 * lots), 4.0, Vector3(20, 2, 20), Vector3(0, -1, 0), 1.5, 3.0, 0.4,
		Color(0.96, 0.97, 1.0, 0.85), Vector3(0.06, 0.06, 0.06), false)
	sand_p = _particles(int(1800 * lots), 2.2, Vector3(20, 5, 20), Vector3(1, 0.05, 0.3), 9.0, 15.0, 0.2,
		Color(0.84, 0.66, 0.42, 0.45), Vector3(0.05, 0.05, 0.05), false)
	# капли и снег не проходят сквозь крыши и кроны: столкновение частиц с рельефом и постройками вокруг камеры
	if q != "low":
		collider = GPUParticlesCollisionHeightField3D.new()
		collider.size = Vector3(44, 50, 44)
		collider.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
		collider.follow_camera_enabled = true
		collider.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
		add_child(collider)
	bolt = MeshInstance3D.new()
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.85, 0.9, 1.0)
	bm.emission_enabled = true
	bm.emission = Color(0.8, 0.86, 1.0)
	bm.emission_energy_multiplier = 6.0
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bolt.material_override = bm
	bolt.visible = false
	add_child(bolt)

func _particles(n: int, life: float, ext: Vector3, dir: Vector3, v0: float, v1: float, grav: float, c: Color, sz: Vector3, streak: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(64, n)
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emitting = true
	p.amount_ratio = 0.0
	p.visibility_aabb = AABB(Vector3(-26, -40, -26), Vector3(52, 56, 52))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = ext
	pm.direction = dir
	pm.spread = 4.0 if streak else 25.0
	pm.initial_velocity_min = v0
	pm.initial_velocity_max = v1
	pm.gravity = Vector3(0, -grav, 0)
	pm.particle_flag_align_y = streak
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	if not streak:
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.2
		pm.turbulence_influence_min = 0.05
		pm.turbulence_influence_max = 0.15
	p.process_material = pm
	var mesh := BoxMesh.new()
	mesh.size = sz
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = m
	p.draw_pass_1 = mesh
	add_child(p)
	return p

# ---------------- решения хозяина ----------------
## Хозяин (или одиночная игра): смена погоды по расписанию. true — погода сменилась (разослать гостям)
func tick_host(dt: float) -> bool:
	if not enabled:
		if kind != "clear":
			set_state("clear", 600.0, 600.0)
			return true
		return false
	t_left -= dt
	if t_left > 0.0:
		return false
	var ng: int = int(game.story.ng) if game.get("story") != null else 0     # «Новая игра+» — штормит чаще
	var w := WEIGHTS.duplicate()
	w["storm"] = float(w["storm"]) + ng * 5.0
	w["fog"] = float(w["fog"]) + ng * 3.0
	w[kind] = float(w[kind]) * 0.35      # та же погода два раза подряд — редко
	var total := 0.0
	for key in w:
		total += float(w[key])
	var r := randf() * total
	var pick := "clear"
	for key in KINDS:
		r -= float(w[key])
		if r <= 0.0:
			pick = key
			break
	var dur: Array = DUR[pick]
	var d := randf_range(float(dur[0]), float(dur[1]))
	set_state(pick, d, d)
	return true

## Поставить погоду (хозяин — по расписанию, гость — по сообщению хозяина)
func set_state(kd: String, left: float, total: float) -> void:
	if not NAMES.has(kd):
		kd = "clear"
	kind = kd
	t_left = left
	t_total = maxf(1.0, total)

## Сила текущей погоды: нарастает первые RAMP секунд и спадает последние RAMP
func strength() -> float:
	if kind == "clear":
		return 0.0
	var since := t_total - t_left
	return clampf(minf(since / RAMP, t_left / RAMP), 0.0, 1.0)

func is_wet_kind() -> bool:
	return kind == "rain" or kind == "storm"

## Сила дождя в точке (без учёта крыш): в пустыне и снегах дождя нет
func rain_at(p: Vector3) -> float:
	if not is_wet_kind():
		return 0.0
	var T: Terrain = game.world.terrain
	var dry := T.wt(p.x, p.z, Terrain.B_DESERT) + T.wt(p.x, p.z, Terrain.B_SNOW)
	return k * clampf(1.0 - dry, 0.0, 1.0) * (1.0 if kind == "storm" else 0.8)

## Под открытым небом: луч вверх ни во что не упёрся
func open_sky(p: Vector3) -> bool:
	var from := p + Vector3(0, 0.6, 0)
	return game._ray(from, from + Vector3(0, OPEN_SKY, 0), 1).is_empty()

## Насколько хуже видят враги (туман, бури): множитель дальности обзора
func sight_k() -> float:
	var s := strength()
	match kind:
		"fog":
			return 1.0 - 0.45 * s
		"storm":
			return 1.0 - 0.3 * s
		"rain":
			return 1.0 - 0.12 * s
	return 1.0

## Хозяин: костры под дождём гаснут, бочки набирают воду
func tick_world(dt: float) -> void:
	k = strength()
	_fire_t -= dt
	if _fire_t > 0.0:
		return
	var step := 1.0
	_fire_t = step
	for d in game.deploys:
		var kd := String(d["kind"])
		if kd == "campfire" and bool(d.get("lit", false)):
			var r := rain_at(d["base"])
			if r > 0.3 and open_sky(d["base"]):
				d["rain_t"] = float(d.get("rain_t", 0.0)) + step * r
				if float(d["rain_t"]) >= FIRE_OUT * (0.6 if kind == "storm" else 1.0):
					d["rain_t"] = 0.0
					Deploy.set_lit(game, d, false, true)
					game.world.mark(d)
					game.hud.container_changed(d)
					var bp: Vector3 = d["base"]
					if game.player != null and game.player.position.distance_to(bp) < 40.0:
						game.hud.message("Дождь залил костёр — разведите его под крышей или переждите ливень", "warn")
					game.net.announce_near(bp, 40.0, "Дождь залил костёр — разведите его под крышей или переждите ливень")
			else:
				d["rain_t"] = maxf(0.0, float(d.get("rain_t", 0.0)) - step)
		elif kd == "rain_barrel":
			var r2 := rain_at(d["base"])
			if kind == "fog":
				r2 = 0.12 * k        # роса и морось в тумане — понемногу
			if r2 > 0.05 and open_sky(d["base"]):
				d["t"] = float(d.get("t", 0.0)) + step * r2
				if float(d["t"]) >= BARREL_FILL:
					d["t"] = 0.0
					if Inv.count(d["items"], "water") < BARREL_MAX:
						Inv.add(d["items"], "water", 1)
						game.world.mark(d)
						game.hud.container_changed(d)

# ---------------- у каждого игрока ----------------
## Погода у игрока: смесь с биомом, частицы, небо, звук, молнии
func tick_local(dt: float, cam: Camera3D, p: Vector3) -> void:
	if game.net.mode == "client":
		t_left = maxf(0.0, t_left - dt)      # у гостя погода идёт сама, хозяин поправляет раз в 30 с
	k = strength()
	var T: Terrain = game.world.terrain
	var wd := T.wt(p.x, p.z, Terrain.B_DESERT)
	var ws := T.wt(p.x, p.z, Terrain.B_SNOW)
	var wet := is_wet_kind()
	var storm := kind == "storm"
	rain_k = k * clampf(1.0 - wd - ws, 0.0, 1.0) * (1.0 if storm else 0.75) if wet else 0.0
	snow_k = k * ws * (1.0 if storm else 0.6) if wet else (k * ws * 0.25 if kind == "cloudy" else 0.0)
	sand_k = k * wd * (1.0 if storm else 0.55) if wet else 0.0
	wind_k = k * (1.0 if storm else (0.35 if kind == "rain" else (0.15 if kind == "cloudy" else 0.0)))
	overcast = k * float({"cloudy": 0.55, "rain": 0.85, "storm": 1.0, "fog": 0.45}.get(kind, 0.0))
	fog_k = maxf(k if kind == "fog" else 0.0, maxf(rain_k * 0.3, maxf(snow_k * (0.85 if storm else 0.5), sand_k * 0.9)))
	sea_k = k if storm else (k * 0.3 if kind == "rain" else 0.0)
	# 0.33: под сводом пещеры не льёт, не метёт и почти не дует
	var roof: float = float(game.get("cave_roof")) if game.get("cave_roof") != null else 0.0
	if roof > 0.0:
		rain_k *= 1.0 - roof
		snow_k *= 1.0 - roof
		sand_k *= 1.0 - roof
		wind_k *= 1.0 - roof * 0.8
		fog_k *= 1.0 - roof * 0.8
	if storm and ws > 0.5:
		local_name = "Метель"
	elif wet and ws > 0.5:
		local_name = "Снегопад"
	elif storm and wd > 0.5:
		local_name = "Песчаная буря"
	elif wet and wd > 0.5:
		local_name = "Пыльный ветер"
	elif storm and float(game.world.h(p.x, p.z)) < -2.0:
		local_name = "Шторм"
	else:
		local_name = String(NAMES.get(kind, "Ясно"))
	# частицы — вокруг камеры, со сносом по ветру
	var wind := Vector3(1.0, 0.0, 0.35).normalized() * wind_k
	if cam != null:
		var c := cam.global_position
		rain_p.global_position = c + Vector3(-wind.x * 6.0, 13.0, -wind.z * 6.0)
		snow_p.global_position = c + Vector3(-wind.x * 10.0, 9.0, -wind.z * 10.0)
		sand_p.global_position = c + Vector3(-14.0, 2.0, -5.0)
	rain_p.amount_ratio = clampf(rain_k, 0.0, 1.0)
	snow_p.amount_ratio = clampf(snow_k, 0.0, 1.0)
	sand_p.amount_ratio = clampf(sand_k, 0.0, 1.0)
	(rain_p.process_material as ParticleProcessMaterial).direction = Vector3(wind.x * 0.5, -1.0, wind.z * 0.5)
	(snow_p.process_material as ParticleProcessMaterial).direction = Vector3(wind.x * 2.5, -1.0, wind.z * 2.5)
	# молнии: в грозу (не в песчаной буре)
	flash = maxf(0.0, flash - dt * 3.2)
	if bolt_life > 0.0:
		bolt_life -= dt
		if bolt_life <= 0.0:
			bolt.visible = false
	if storm and k > 0.4 and sand_k < 0.5:
		bolt_t -= dt
		if bolt_t <= 0.0:
			bolt_t = randf_range(6.0, 18.0) / (0.5 + k * 0.5)
			_lightning(p)
	for i in range(thunder_q.size() - 1, -1, -1):
		var e: Array = thunder_q[i]
		e[0] = float(e[0]) - dt
		if float(e[0]) <= 0.0:
			game.sfx.play("thunder", float(e[1]), 0.12)
			thunder_q.remove_at(i)
	# небо и звук
	var sky: DayNight = game.sky
	sky.overcast = overcast
	sky.fog_k = fog_k
	sky.flash = flash
	sky.haze = sand_k
	sky.snow = snow_k
	game.sfx.set_weather(rain_k, wind_k + sand_k * 0.6 + snow_k * 0.5 * (1.0 if storm else 0.4))
	_tell_player(dt)

func _lightning(p: Vector3) -> void:
	flash = 1.0
	var a := randf() * TAU
	var dist := randf_range(160.0, 900.0)
	var base := p + Vector3(cos(a), 0, sin(a)) * dist
	base.y = maxf(-1.0, float(game.world.h(base.x, base.z)))
	_draw_bolt(base, base + Vector3(randf_range(-30, 30), 180.0, randf_range(-30, 30)))
	bolt_life = 0.18
	thunder_q.append([dist / 343.0 * 0.6 + randf_range(0.2, 0.6), clampf(1.5 - dist / 900.0, 0.35, 1.3)])

## Ломаная молния из узких лент (повёрнуты к игроку)
func _draw_bolt(a: Vector3, b: Vector3) -> void:
	var im := ImmediateMesh.new()
	var cam_p: Vector3 = game.player.eye_pos() if game.player != null else Vector3.ZERO
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = [a]
	var n := 9
	for i in range(1, n):
		var t := float(i) / n
		pts.append(a.lerp(b, t) + Vector3(randf_range(-9, 9), randf_range(-4, 4), randf_range(-9, 9)))
	pts.append(b)
	for i in range(pts.size() - 1):
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var side := (p1 - p0).cross(cam_p - p0).normalized() * 1.1
		im.surface_add_vertex(p0 - side)
		im.surface_add_vertex(p0 + side)
		im.surface_add_vertex(p1 + side)
		im.surface_add_vertex(p0 - side)
		im.surface_add_vertex(p1 + side)
		im.surface_add_vertex(p1 - side)
	im.surface_end()
	bolt.mesh = im
	bolt.visible = true

## Сообщения о смене погоды
func _tell_player(dt: float) -> void:
	_msg_t -= dt
	if k < 0.3 or _msg_t > 0.0:
		return
	var key := kind + ":" + local_name
	if key == _announced:
		return
	_announced = key
	_msg_t = 20.0
	match local_name:
		"Дождь":
			game.hud.message("Пошёл дождь: под открытым небом вы промокнете и замёрзнете, костры гаснут. Бочка для дождя наполняется", "warn")
		"Гроза":
			game.hud.message("Гроза! Ливень заливает костры, ветер пронизывает до костей. Переждите под крышей", "warn")
		"Шторм":
			game.hud.message("Шторм на море: волны бьют лодку — держитесь ближе к берегу", "warn")
		"Туман":
			game.hud.message("Опустился туман: видно недалеко — и вас тоже видят хуже", "info")
		"Песчаная буря":
			game.hud.message("Песчаная буря: ничего не видно, жажда мучает сильнее", "warn")
		"Пыльный ветер":
			game.hud.message("Над пустыней поднялся пыльный ветер", "info")
		"Метель":
			game.hud.message("Метель! Мороз крепчает, снег мочит одежду — ищите огонь и крышу", "warn")
		"Снегопад":
			game.hud.message("Пошёл снег — холодает", "info")

# ---------------- сохранение и сеть ----------------
func save_state() -> Dictionary:
	return {"kind": kind, "left": t_left, "total": t_total}

func load_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	set_state(String(d.get("kind", "clear")), float(d.get("left", 600.0)), float(d.get("total", 600.0)))
