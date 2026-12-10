class_name Gestures
extends RefCounted
## Эмоции (0.26), как в Rust: колесо на [B], жест видят все игроки рядом.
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
]

static func has(id: String) -> bool:
	return index_of(id) >= 0

static func index_of(id: String) -> int:
	for i in LIST.size():
		if String(LIST[i]["id"]) == id:
			return i
	return -1

static func dur(id: String) -> float:
	var i := index_of(id)
	return float(LIST[i]["dur"]) if i >= 0 else 0.0

static func title(id: String) -> String:
	var i := index_of(id)
	return String(LIST[i]["name"]) if i >= 0 else id

## Сила жеста: плавно входим (0.25 с) и выходим (0.3 с)
static func envelope(id: String, t: float) -> float:
	return clampf(minf(t / 0.25, (dur(id) - t) / 0.3), 0.0, 1.0)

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
			var w := 0.5 + 0.5 * sin(t * 14.0)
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
	d["al"] = al
	d["ar"] = ar
	return d

## Наложить жест на модель (после обычной позы). legs_free — ноги можно двигать (не сидит)
static func apply(h, id: String, t: float, legs_free: bool) -> void:
	var e := envelope(id, t)
	var d := target(id, t)
	h.arm_l.rotation = (h.arm_l.rotation as Vector3).lerp(d["al"], e)
	h.arm_r.rotation = (h.arm_r.rotation as Vector3).lerp(d["ar"], e)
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
