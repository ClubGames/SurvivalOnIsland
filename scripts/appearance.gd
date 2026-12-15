class_name Appearance
## 0.36: внешность выжившего — что выбирают в редакторе персонажа.
## Хранится как словарь из простых значений (индексы цветов, строки вариантов, булевы),
## поэтому одинаково ложится в настройки, сохранение и сетевое сообщение.

const SKINS := [Color(0.97, 0.84, 0.74), Color(0.94, 0.78, 0.66), Color(0.88, 0.68, 0.53), Color(0.8, 0.6, 0.43),
	Color(0.7, 0.5, 0.34), Color(0.58, 0.4, 0.26), Color(0.45, 0.31, 0.21), Color(0.34, 0.23, 0.16)]
const HAIR_C := [Color(0.09, 0.07, 0.05), Color(0.22, 0.14, 0.08), Color(0.42, 0.28, 0.15), Color(0.72, 0.57, 0.33),
	Color(0.9, 0.8, 0.55), Color(0.4, 0.15, 0.07), Color(0.62, 0.3, 0.12), Color(0.55, 0.53, 0.5), Color(0.86, 0.85, 0.82),
	Color(0.62, 0.12, 0.12), Color(0.16, 0.3, 0.6), Color(0.2, 0.48, 0.34), Color(0.82, 0.42, 0.6)]
const EYES := [Color(0.28, 0.17, 0.08), Color(0.12, 0.08, 0.05), Color(0.22, 0.38, 0.58), Color(0.27, 0.42, 0.26),
	Color(0.48, 0.53, 0.56), Color(0.6, 0.42, 0.12)]
const CLOTH := [Color(0.22, 0.42, 0.62), Color(0.62, 0.36, 0.16), Color(0.3, 0.5, 0.28), Color(0.55, 0.2, 0.42),
	Color(0.45, 0.45, 0.48), Color(0.16, 0.16, 0.17), Color(0.85, 0.84, 0.8), Color(0.72, 0.18, 0.15), Color(0.85, 0.65, 0.22),
	Color(0.36, 0.33, 0.22), Color(0.3, 0.3, 0.26), Color(0.2, 0.26, 0.4), Color(0.48, 0.36, 0.26), Color(0.18, 0.5, 0.52)]
const BOOTS := [Color(0.22, 0.22, 0.22), Color(0.36, 0.25, 0.17), Color(0.55, 0.4, 0.25), Color(0.34, 0.36, 0.25), Color(0.6, 0.58, 0.55)]
const PAINT_C := [Color(0.1, 0.1, 0.11), Color(0.92, 0.9, 0.84), Color(0.66, 0.2, 0.12), Color(0.18, 0.3, 0.62), Color(0.28, 0.5, 0.22), Color(0.85, 0.6, 0.15)]

## Цветовые параметры: ключ → палитра
const COLORS := {"skin": SKINS, "hair_c": HAIR_C, "eyes": EYES, "top_c": CLOTH, "pants_c": CLOTH, "hat_c": CLOTH,
	"boots_c": BOOTS, "paint_c": PAINT_C}

## Варианты: ключ → [[id, подпись], ...]
const OPTS := {
	"hair": [["short", "Короткая"], ["buzz", "Ёжик"], ["undercut", "Андеркат"], ["curly", "Кудри"], ["mohawk", "Ирокез"],
		["ponytail", "Хвост"], ["bun", "Пучок"], ["long", "Длинные"], ["bald", "Лысина"]],
	"beard": [["none", "Нет"], ["stubble", "Щетина"], ["mustache", "Усы"], ["goatee", "Бородка"], ["full", "Борода"]],
	"head": [["none", "Ничего"], ["cap", "Кепка"], ["bandana", "Бандана"], ["beanie", "Вязаная шапка"], ["band", "Повязка"]],
	"glasses": [["none", "Нет"], ["round", "Круглые"], ["square", "Прямоугольные"], ["sun", "Тёмные"]],
	"sleeves": [["long", "Длинные"], ["rolled", "Закатаны"], ["short", "Короткие"]],
	"scar": [["none", "Нет"], ["cheek", "На щеке"], ["brow", "Бровь"], ["eye", "Через глаз"], ["lip", "Над губой"]],
	"paint": [["none", "Нет"], ["stripes", "Полосы"], ["mask", "Маска"], ["dots", "Точки"], ["chin", "Подбородок"]],
	"tattoo": [["none", "Нет"], ["arm", "Предплечье"], ["hand", "Кисть"], ["neck", "Шея"], ["face", "Звезда у глаза"]],
}
## Ползунки: ключ → [мин, макс]
const RANGES := {"height": [-3, 3], "build": [-3, 3]}

static func defaults() -> Dictionary:
	return {"fem": false, "skin": 2, "hair": "short", "hair_c": 1, "beard": "none", "eyes": 0,
		"height": 0, "build": 0, "top_c": 0, "pants_c": 10, "boots_c": 0, "hat_c": 5, "sleeves": "long",
		"head": "cap", "glasses": "none", "scar": "none", "freckles": false, "paint": "none", "paint_c": 0, "tattoo": "none"}

static func ids(key: String) -> Array:
	var r: Array = []
	for o in OPTS.get(key, []):
		r.append(String(o[0]))
	return r

static func label_of(key: String, id: String) -> String:
	for o in OPTS.get(key, []):
		if String(o[0]) == id:
			return String(o[1])
	return id

## Любой словарь (из настроек, сохранения, сети) → правильная внешность: неизвестное заменяется значением по умолчанию
static func clean(src: Variant) -> Dictionary:
	var d := defaults()
	if not (src is Dictionary):
		return d
	var s: Dictionary = src
	for k in d.keys():
		if not s.has(k):
			continue
		var v = s[k]
		if COLORS.has(k):
			if v is int or v is float:
				d[k] = clampi(int(v), 0, (COLORS[k] as Array).size() - 1)
		elif OPTS.has(k):
			if ids(k).has(str(v)):
				d[k] = str(v)
		elif RANGES.has(k):
			if v is int or v is float:
				d[k] = clampi(int(v), int(RANGES[k][0]), int(RANGES[k][1]))
		elif v is bool:
			d[k] = v
	return d

## Случайный выживший (свой генератор — не сбивает общий randi игры)
static func random(rng: RandomNumberGenerator = null) -> Dictionary:
	var r := rng
	if r == null:
		r = RandomNumberGenerator.new()
		r.randomize()
	var d := defaults()
	var fem := r.randf() < 0.5
	d["fem"] = fem
	d["skin"] = r.randi() % SKINS.size()
	d["hair_c"] = r.randi() % (9 if r.randf() < 0.85 else HAIR_C.size())     # крашеные — реже
	d["hair"] = _one(r, ["long", "ponytail", "bun", "curly", "short", "undercut"] if fem else ["short", "buzz", "undercut", "curly", "mohawk", "bald", "short"])
	d["beard"] = "none" if fem else _one(r, ["none", "none", "stubble", "mustache", "goatee", "full"])
	d["eyes"] = r.randi() % EYES.size()
	d["height"] = r.randi_range(-2, 2)
	d["build"] = r.randi_range(-2, 2)
	d["top_c"] = r.randi() % CLOTH.size()
	d["pants_c"] = _one(r, [10, 9, 11, 5, 4, 12])
	d["boots_c"] = r.randi() % BOOTS.size()
	d["hat_c"] = r.randi() % CLOTH.size()
	d["sleeves"] = _one(r, ["long", "long", "rolled", "short"])
	d["head"] = _one(r, ["none", "none", "cap", "cap", "bandana", "beanie", "band"])
	d["glasses"] = _one(r, ["none", "none", "none", "round", "square", "sun"])
	d["scar"] = _one(r, ["none", "none", "none", "cheek", "brow", "eye", "lip"])
	d["freckles"] = r.randf() < 0.2
	d["paint"] = _one(r, ["none", "none", "none", "none", "stripes", "mask", "dots", "chin"])
	d["paint_c"] = r.randi() % PAINT_C.size()
	d["tattoo"] = _one(r, ["none", "none", "none", "arm", "hand", "neck", "face"])
	return d

static func _one(r: RandomNumberGenerator, a: Array) -> Variant:
	return a[r.randi() % a.size()]

static func color(d: Dictionary, key: String) -> Color:
	var pal: Array = COLORS[key]
	return pal[clampi(int(d.get(key, 0)), 0, pal.size() - 1)]

## Рост и ширина плеч от ползунков
static func body_scale(d: Dictionary) -> Vector3:
	var fem := bool(d.get("fem", false))
	var w := (0.96 if fem else 1.0) + 0.025 * float(d.get("build", 0))
	var h := (0.97 if fem else 1.0) + 0.022 * float(d.get("height", 0))
	return Vector3(w, h, w)
