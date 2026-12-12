class_name Gestures
extends RefCounted
## Эмоции (0.26): колесо на [B], жест видят все игроки рядом. 0.27: звуки (хлопки, свист, «эй!»),
## честь, позы «сесть на землю» и «лечь»; зашедший позже игрок видит жесты, которые уже идут.
## Жест — это положение рук, головы и корпуса во времени (поверх обычной позы человека).
## Одни и те же данные двигают модель (Humanoid) и рисуют значок на колесе (GestureWheel).

const LIST := [
	{"id": "wave", "name": "Привет", "dur": 2.6},
	{"id": "point", "name": "Туда!", "dur": 2.2},
	{"id": "thumbs_up", "name": "Класс", "dur": 2.0},
	{"id": "thumbs_down", "name": "Плохо", "dur": 2.0},
	{"id": "shrug", "name": "Не знаю", "dur": 2.2},
	{"id": "come", "name": "Сюда!", "dur": 2.4},
	{"id": "friendly", "name": "Я свой!", "dur": 3.0},
	{"id": "victory", "name": "Победа!", "dur": 2.6},
	{"id": "clap", "name": "Хлопать", "dur": 3.0},
	{"id": "dance", "name": "Танец", "dur": 5.0},
	# 0.27: со звуком, честь и позы «сесть на землю», «лечь» (держатся, пока не сдвинетесь)
	{"id": "hey", "name": "Эй!", "dur": 2.0, "snd": [[0.32, "hey"]]},
	{"id": "whistle", "name": "Свист", "dur": 2.2, "snd": [[0.45, "whistle"]]},
	{"id": "salute", "name": "Честь", "dur": 2.6},
	{"id": "sit_ground", "name": "Сесть", "loop": true},
	{"id": "lie", "name": "Лечь", "loop": true},
]
const LOOP_DUR := 3600.0     # поза «до первого шага»: час — практически бесконечно
const CLAP_W := 14.0         # частота хлопков (рад/с): ладони сходятся при sin(t·14) = 1

static func has(id: String) -> bool:
	return index_of(id) >= 0

static func index_of(id: String) -> int:
	for i in LIST.size():
		if String(LIST[i]["id"]) == id:
			return i
	return -1

static func dur(id: String) -> float:
	var i := index_of(id)
	if i < 0:
		return 0.0
	return LOOP_DUR if bool(LIST[i].get("loop", false)) else float(LIST[i]["dur"])

## Поза держится, пока игрок не сдвинется (сесть на землю, лечь)
static func is_loop(id: String) -> bool:
	var i := index_of(id)
	return i >= 0 and bool(LIST[i].get("loop", false))

## Жест двигает всё тело (ноги, высоту): на стуле его не показать
static func is_body(id: String) -> bool:
	return id == "sit_ground" or id == "lie"

## Звуки жеста, которые приходятся на время (t0, t1]: хлопки в ладоши, свист, «эй!»
static func sounds_between(id: String, t0: float, t1: float) -> Array:
	var out: Array = []
	if id == "" or t1 <= t0:
		return out
	if id == "clap":
		# ладони сходятся при sin(t·w) = 1; первые полсекунды руки только поднимаются
		var per := TAU / CLAP_W
		var first := PI / 2.0 / CLAP_W
		var n0 := int(ceil((maxf(t0, 0.45) - first) / per))
		var tt := first + n0 * per
		while tt <= t1 and tt < dur(id) - 0.3:
			if tt > t0:
				out.append("clap")
			tt += per
		return out
	var i := index_of(id)
	if i < 0:
		return out
	for e in LIST[i].get("snd", []):
		if float(e[0]) > t0 and float(e[0]) <= t1:
			out.append(String(e[1]))
	return out

static func title(id: String) -> String:
	var i := index_of(id)
	return String(LIST[i]["name"]) if i >= 0 else id

## Сила жеста: плавно входим (0.25 с, позы всем телом — 0.6 с) и выходим (0.3 с)
static func envelope(id: String, t: float) -> float:
	var a := 0.6 if is_body(id) else 0.25     # сесть и лечь — не рывком
	return clampf(minf(t / a, (dur(id) - t) / 0.3), 0.0, 1.0)

## Целевая поза в момент t: al/ar — повороты плеч (левое/правое), head — голова, hips_z — наклон корпуса вбок,
## bob — подскок тела, legs — махи ног (x — левая, y — правая), thumb — большой палец (1 вверх, −1 вниз)
static func target(id: String, t: float) -> Dictionary:
	var al := Vector3(0, 0, 0.05)
	var ar := Vector3(0, 0, -0.05)
	var d := {}
	match id:
		"wave":
			ar = Vector3(0.25, 0, -2.55 + sin(t * 10.0) * 0.35)
			d["head"] = Vector3(0, 0, 0.12)
		"point":
			ar = Vector3(-1.6, 0, -0.05)
			d["head"] = Vector3(0.05, 0, 0)
		"thumbs_up":
			ar = Vector3(-1.35, 0, -0.15)
			d["thumb"] = 1
			d["head"] = Vector3(0, 0, -0.1)
		"thumbs_down":
			ar = Vector3(-1.2, 0, -0.15)
			d["thumb"] = -1
			d["head"] = Vector3(0, 0.25 * sin(t * 6.0), 0)
		"shrug":
			var sh := 0.5 + 0.5 * sin(t * 4.0)
			al = Vector3(-0.75, 0, 0.75 + sh * 0.1)
			ar = Vector3(-0.75, 0, -0.75 - sh * 0.1)
			d["head"] = Vector3(0, 0, 0.22)
			d["bob"] = sh * 0.03
		"come":
			ar = Vector3(-1.1 - 0.5 * sin(t * 8.0), 0, -0.1)
			d["head"] = Vector3(0, 0, 0.15)
		"friendly":
			al = Vector3(0.15, 0, 2.6)
			ar = Vector3(0.15, 0, -2.6)
			d["head"] = Vector3(0, 0.3 * sin(t * 5.0), 0)
		"victory":
			var pump := sin(t * 9.0)
			al = Vector3(0.3, 0, 2.75 + pump * 0.12)
			ar = Vector3(0.3, 0, -2.75 - pump * 0.12)
			d["head"] = Vector3(-0.25, 0, 0)
			d["bob"] = absf(pump) * 0.08
		"clap":
			var w := 0.5 + 0.5 * sin(t * CLAP_W)
			al = Vector3(-1.3, -(0.22 + 0.25 * w), 0)
			ar = Vector3(-1.3, 0.22 + 0.25 * w, 0)
		"dance":
			var s := sin(t * 6.5)
			al = Vector3(-1.2 + s * 1.1, 0, 0.6)
			ar = Vector3(-1.2 - s * 1.1, 0, -0.6)
			d["hips_z"] = s * 0.18
			d["bob"] = absf(s) * 0.06
			d["legs"] = Vector2(s * 0.35, -s * 0.35)
			d["head"] = Vector3(0, 0, -s * 0.15)
		"hey":
			# правая рука вверх и машет, левая ладонью у рта — окликнуть издалека
			ar = Vector3(0.2, 0, -2.85 + sin(t * 9.0) * 0.18)
			al = Vector3(-2.0, -0.6, -0.1)
			d["head"] = Vector3(-0.2, 0, 0)
		"whistle":
			# два пальца у рта, голова чуть вверх
			ar = Vector3(-2.0, 0.6, 0.1)
			d["head"] = Vector3(-0.18, 0, 0)
		"salute":
			# ладонь у брови, корпус ровно, подбородок вверх
			ar = Vector3(-2.25, 0.6, 0.05)
			d["head"] = Vector3(-0.08, 0, 0)
		"sit_ground":
			# сидит на земле, колени вверх, руки на коленях; спокойно дышит
			d["body"] = true
			d["hip_y"] = 0.12
			d["legs"] = Vector2(-2.3, -2.2)
			d["knees"] = Vector2(2.0, 1.85)
			d["hips_x"] = -0.12 + sin(t * 1.6) * 0.015
			al = Vector3(-0.85, 0, 0.12)
			ar = Vector3(-0.8, 0, -0.12)
			d["head"] = Vector3(0.08, 0.25 * sin(t * 0.35), 0)
		"lie":
			# лёг на спину: руки за головой, одно колено согнуто
			d["body"] = true
			d["body_rx"] = -PI / 2.0
			d["body_y"] = 0.13
			d["body_z"] = 0.85
			d["legs"] = Vector2(0.0, -0.65)
			d["knees"] = Vector2(0.05, 1.25)
			al = Vector3(-2.75, 0, 0.55)
			ar = Vector3(-2.75, 0, -0.55)
			d["head"] = Vector3(0.3, 0, 0)
			d["hips_x"] = sin(t * 1.4) * 0.012
	d["al"] = al
	d["ar"] = ar
	return d

## Наложить жест на модель (после обычной позы). legs_free — ноги можно двигать (не сидит)
static func apply(h, id: String, t: float, legs_free: bool) -> void:
	var e := envelope(id, t)
	var d := target(id, t)
	if d.has("body") and legs_free:
		# поза всем телом: высота бёдер, наклон корпуса, ноги с коленями, лёжа — поворот тела целиком
		if d.has("hip_y"):
			var hy := lerpf(h.hips.position.y, float(d["hip_y"]), e)
			h.hips.position.y = hy
			h.leg_l.position.y = hy
			h.leg_r.position.y = hy
		if d.has("hips_x"):
			h.hips.rotation.x = lerpf(h.hips.rotation.x, float(d["hips_x"]), e)
		if d.has("body_rx"):
			h.body.rotation.x = float(d["body_rx"]) * e
			h.body.position.y = float(d.get("body_y", 0.0)) * e
			h.body.position.z = float(d.get("body_z", 0.0)) * e
		var kn: Vector2 = d.get("knees", Vector2.ZERO)
		if h.knee_l != null:
			h.knee_l.rotation.x = lerpf(h.knee_l.rotation.x, kn.x, e)
			h.knee_r.rotation.x = lerpf(h.knee_r.rotation.x, kn.y, e)
	var al: Vector3 = d["al"]
	var ar: Vector3 = d["ar"]
	if id == "clap":
		# 0.29: плечи у моделей уже (у каждого свои) — руки сводятся ровно до ладоней, не перекрещиваясь
		var k := clampf(absf(h.arm_r.position.x) / 0.33, 0.5, 1.0)
		al.y *= k
		ar.y *= k
	h.arm_l.rotation = (h.arm_l.rotation as Vector3).lerp(al, e)
	h.arm_r.rotation = (h.arm_r.rotation as Vector3).lerp(ar, e)
	if d.has("head"):
		h.head_pivot.rotation = (h.head_pivot.rotation as Vector3).lerp(d["head"], e)
	if d.has("hips_z"):
		h.hips.rotation.z = lerpf(h.hips.rotation.z, float(d["hips_z"]), e)
	if d.has("bob") and legs_free:
		h.body.position.y = float(d["bob"]) * e
	if d.has("legs") and legs_free:
		var lg: Vector2 = d["legs"]
		h.leg_l.rotation.x = lerpf(h.leg_l.rotation.x, lg.x, e)
		h.leg_r.rotation.x = lerpf(h.leg_r.rotation.x, lg.y, e)
	h.show_thumb(int(d.get("thumb", 0)) if e > 0.3 else 0)
