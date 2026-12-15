class_name Farm
extends RefCounted
## Фермерство (0.22): грядки на 4 лунки, семена, полив (бутылкой, ведром — пресной или морской водой,
## дождём и бочкой для дождя рядом), удобрения (компост и навоз), свет (солнце, крыша, лампы), сезоны
## и температура, здоровье и качество урожая, скрещивание соседей в гибриды и мутации.
## Поля жителей у деревень растут сами по часам игры (у всех одинаково, без сетевого трафика).
##
## Состояние грядки (запись постройки d): w — влажность почвы 0..1, f — плодородие 0..1, salt — засоленность 0..1,
## plants — 4 лунки: null или {c — культура, g — рост 0..1, hp — здоровье, qs/qw — накопленный уход,
## rt — сколько стоит спелым, x — гибрид от опыления, st — пережило грозу, fl — уже цвело, dead — засохло}.

const CELLS := 4
const TICK := 2.0                 # раз в столько секунд хозяин считает рост
const SYNC := 10.0                # раз в столько секунд состояние грядок уходит гостям (действия — сразу)
const CELL_POS := [Vector3(-0.45, 0.33, -0.45), Vector3(0.45, 0.33, -0.45), Vector3(-0.45, 0.33, 0.45), Vector3(0.45, 0.33, 0.45)]
const BARREL_R := 5.0             # бочка для дождя ближе — поливает грядку сама
const LAMP_R := 7.0               # светильник, костёр или печь ближе — растения растут и ночью
const RIPE_KEEP := 2700.0         # спелое стоит столько секунд, потом начинает гнить
const SEASON_DAYS := 5            # дней в сезоне (игровой день — 20 минут)
const SEASONS := ["spring", "summer", "autumn", "winter"]
const SEASON_NAMES := {"spring": "Весна", "summer": "Лето", "autumn": "Осень", "winter": "Зима"}
const SEASON_TEMP := {"spring": -1.0, "summer": 4.0, "autumn": -4.0, "winter": -11.0}
const STAGES := ["Росток", "Молодое растение", "Набирает силу", "Цветёт", "Созрело"]
const STAGE_AT := [0.0, 0.15, 0.45, 0.7, 1.0]
const GRADES := [[0.4, "плохой", 0.5, 0], [0.7, "обычный", 1.0, 0], [0.88, "хороший", 1.35, 1], [9.0, "отличный", 1.7, 2]]
## Удобрения: сколько плодородия даёт одна порция
const FERT := {"compost": 0.5, "manure": 0.35, "seaweed": 0.25, "coral": 0.3}
## Полив: [влага, соль, на сколько смывает соль]
const WATERS := {"bottle": [0.35, 0.0, 0.12], "fresh": [0.8, 0.0, 0.3], "salt": [0.8, 0.45, 0.0]}
## Что можно класть в компостер и сколько «органики» в одной штуке (4 органики — порция компоста)
const ORGANIC := {"berries": 1, "mushroom": 1, "banana": 1, "coconut": 1, "cactus_fruit": 1, "herbs": 1, "pine_nuts": 1,
	"potato": 1, "corn": 1, "pumpkin": 2, "sweet_corn": 1, "heal_berry": 1, "flax_fiber": 1, "raw_fish": 2, "fish_meat": 1, "raw_meat": 1, "fat": 1}
const COMPOST_T := 30.0           # секунд на порцию компоста
const COMPOST_NEED := 4

## Культуры. grow — секунд до созревания в идеальных условиях; out — урожай [мин, макс]; temp — удобный диапазон °C;
## drink — сколько пьёт; season — множитель роста по сезонам; parents — для гибридов
const CROPS := {
	"potato": {"name": "Картофель", "seed": "seed_potato", "grow": 1500.0, "out": {"potato": [3, 5]}, "temp": [5.0, 30.0], "drink": 1.0,
		"season": {"spring": 1.25, "summer": 1.0, "autumn": 0.9, "winter": 0.35}},
	"corn": {"name": "Кукуруза", "seed": "seed_corn", "grow": 2100.0, "out": {"corn": [2, 4]}, "temp": [12.0, 38.0], "drink": 1.3,
		"season": {"spring": 0.9, "summer": 1.3, "autumn": 0.8, "winter": 0.2}},
	"pumpkin": {"name": "Тыква", "seed": "seed_pumpkin", "grow": 2550.0, "out": {"pumpkin": [1, 3]}, "temp": [10.0, 34.0], "drink": 1.5,
		"season": {"spring": 0.8, "summer": 1.1, "autumn": 1.3, "winter": 0.25}},
	"berry": {"name": "Ягодный куст", "seed": "seed_berry", "grow": 1350.0, "out": {"berries": [4, 7]}, "temp": [3.0, 30.0], "drink": 0.9,
		"season": {"spring": 1.0, "summer": 1.25, "autumn": 1.0, "winter": 0.4}},
	"cotton": {"name": "Хлопок", "seed": "seed_cotton", "grow": 1800.0, "out": {"cloth": [6, 10]}, "temp": [14.0, 40.0], "drink": 0.8,
		"season": {"spring": 0.9, "summer": 1.3, "autumn": 0.9, "winter": 0.2}},
	"flax": {"name": "Лён", "seed": "seed_flax", "grow": 1650.0, "out": {"flax_fiber": [4, 7]}, "temp": [3.0, 28.0], "drink": 1.0,
		"season": {"spring": 1.3, "summer": 1.0, "autumn": 0.9, "winter": 0.3}},
	"herbs": {"name": "Целебные травы", "seed": "seed_herbs", "grow": 1200.0, "out": {"herbs": [3, 5]}, "temp": [1.0, 32.0], "drink": 0.7,
		"season": {"spring": 1.2, "summer": 1.1, "autumn": 1.0, "winter": 0.5}},
	# гибриды: получаются, когда соседние растения разных культур цветут рядом
	"healberry": {"name": "Целебная малина", "seed": "seed_healberry", "grow": 1800.0, "out": {"heal_berry": [3, 5]}, "temp": [2.0, 30.0], "drink": 1.0,
		"season": {"spring": 1.1, "summer": 1.2, "autumn": 1.0, "winter": 0.45}, "parents": ["berry", "herbs"]},
	"sweetcorn": {"name": "Сахарная кукуруза", "seed": "seed_sweetcorn", "grow": 2250.0, "out": {"sweet_corn": [3, 5]}, "temp": [10.0, 38.0], "drink": 1.4,
		"season": {"spring": 0.9, "summer": 1.3, "autumn": 1.1, "winter": 0.25}, "parents": ["corn", "pumpkin"]},
	"silkcotton": {"name": "Шёлковый хлопок", "seed": "seed_silkcotton", "grow": 2250.0, "out": {"cloth": [8, 13], "flax_fiber": [3, 5]}, "temp": [6.0, 36.0], "drink": 1.0,
		"season": {"spring": 1.15, "summer": 1.2, "autumn": 0.9, "winter": 0.3}, "parents": ["cotton", "flax"]},
}
const BASE_CROPS := ["potato", "corn", "pumpkin", "berry", "cotton", "flax", "herbs"]
const HYBRIDS := ["healberry", "sweetcorn", "silkcotton"]

static var speed := 1.0           # ускорение роста (только для автотестов)
static var force_cross := -1.0    # шанс скрещивания для тестов (−1 — обычный)
static var force_mut := -1.0      # шанс мутации для тестов
static var force_temp := INF      # температура у грядок для тестов (INF — настоящая)
static var force_season := ""     # сезон для тестов

static func is_planter(kind: String) -> bool:
	return kind == "planter"

static func crop_of_seed(id: String) -> String:
	return String(Items.ITEMS.get(id, {}).get("seed", ""))

static func crop_name(c: String) -> String:
	return String(CROPS[c]["name"]) if CROPS.has(c) else c

## Гибрид двух культур ("" — не скрещиваются)
static func hybrid_of(a: String, b: String) -> String:
	if a == b:
		return ""
	for h in HYBRIDS:
		var ps: Array = CROPS[h]["parents"]
		if (ps[0] == a and ps[1] == b) or (ps[0] == b and ps[1] == a):
			return h
	return ""

# ---------------- сезоны и условия ----------------
static func season_of(day: int) -> String:
	return SEASONS[(maxi(1, day) - 1) / SEASON_DAYS % SEASONS.size()]

static func season_name(day: int) -> String:
	return SEASON_NAMES[season_of(day)]

## Сколько дней до смены сезона
static func season_left(day: int) -> int:
	return SEASON_DAYS - (maxi(1, day) - 1) % SEASON_DAYS

static func init_state(d: Dictionary) -> void:
	d["w"] = 0.3
	d["f"] = 0.0
	d["salt"] = 0.0
	var pl: Array = []
	pl.resize(CELLS)
	d["plants"] = pl
	d["sky"] = true
	d["sky_t"] = 0.0
	d["sync_t"] = 0.0

static func has_plants(d: Dictionary) -> bool:
	for p in d.get("plants", []):
		if p != null:
			return true
	return false

static func stage_of(p: Dictionary) -> int:
	var g := float(p["g"])
	for i in range(STAGE_AT.size() - 1, -1, -1):
		if g >= float(STAGE_AT[i]) - 0.0001:
			return i
	return 0

static func ripe(p) -> bool:
	return p != null and not bool(p.get("dead", false)) and float(p["g"]) >= 1.0

static func quality(p: Dictionary) -> float:
	var q := float(p.get("qs", 0.0)) / maxf(0.0001, float(p.get("qw", 0.0)))
	if float(p.get("qw", 0.0)) < 0.0001:
		q = 0.6
	return clampf(q * (0.55 + 0.45 * float(p.get("hp", 1.0))), 0.0, 1.0)

static func grade_of(q: float) -> Array:
	for gr in GRADES:
		if q < float(gr[0]):
			return gr
	return GRADES[GRADES.size() - 1]

## Свет, температура, сезон, дождь, бочка рядом — общие для роста и окна грядки
static func conditions(game, d: Dictionary) -> Dictionary:
	var pos: Vector3 = d["base"]
	var sky_open := bool(d.get("sky", true))
	var dl := clampf(float(game.sky.daylight), 0.0, 1.0)
	var c := {"sky": sky_open, "season": season_of(int(game.day)) if force_season == "" else force_season}
	var light := 0.2 + 0.8 * dl
	if not sky_open:
		light *= 0.3
	var lamp := false
	for f in game.world.fires:
		if (f as Vector3).distance_to(pos) < LAMP_R:
			lamp = true
			break
	if not lamp:
		for o in game.deploys:
			if Deploy.is_lamp(String(o["kind"])) and bool(o.get("lit", false)) and (o["base"] as Vector3).distance_to(pos) < LAMP_R:
				lamp = true
				break
	if lamp:
		light = maxf(light, 0.75)
	c["lamp"] = lamp
	c["light"] = light
	var T: Terrain = game.world.terrain
	var bi := T.biome(pos.x, pos.z)
	var bt: Array = Player.BIOME_TEMP.get(bi, [20.0, 12.0])
	var t := lerpf(float(bt[1]), float(bt[0]), dl) - maxf(0.0, pos.y - 25.0) * 0.15 + float(SEASON_TEMP[c["season"]])
	if not sky_open:
		t += 6.0         # под крышей — как в теплице: заморозки не страшны
	if lamp:
		t += 3.0
	c["temp"] = t if force_temp == INF else force_temp
	c["desert"] = bi == Terrain.B_DESERT
	c["rain"] = float(game.weather.rain_at(pos)) if sky_open else 0.0
	c["storm"] = sky_open and String(game.weather.kind) == "storm"
	c["barrel"] = barrel_near(game, pos)
	return c

static func barrel_near(game, pos: Vector3) -> Dictionary:
	for o in game.deploys:
		if String(o["kind"]) == "rain_barrel" and (o["base"] as Vector3).distance_to(pos) < BARREL_R:
			return o
	return {}

static func temp_k(c: String, t: float) -> float:
	var r: Array = CROPS[c]["temp"]
	if t < float(r[0]):
		return maxf(0.1, 1.0 - (float(r[0]) - t) / 10.0)
	if t > float(r[1]):
		return maxf(0.15, 1.0 - (t - float(r[1])) / 10.0)
	return 1.0

static func water_k(w: float) -> float:
	if w < 0.08:
		return 0.1
	if w < 0.25:
		return 0.55
	if w <= 0.9:
		return 1.0
	return 0.7

static func fert_k(f: float) -> float:
	return 0.75 + 0.65 * clampf(f / 0.6, 0.0, 1.0)

# ---------------- рост (у хозяина) ----------------
static var _acc := 0.0
static func tick_all(game, dt: float) -> void:
	_acc += dt
	if _acc < TICK:
		return
	var step := _acc
	_acc = 0.0
	for d in game.deploys:
		if is_planter(String(d["kind"])):
			var ch := tick(game, d, step)
			d["sync_t"] = float(d.get("sync_t", 0.0)) + step
			if ch or float(d["sync_t"]) >= SYNC:
				d["sync_t"] = 0.0
				game.world.mark(d)
				refresh(d)
				game.hud.farm_changed(d)

## Рост одной грядки за step секунд. true — заметное изменение (стадия, полив из бочки, гибель)
static func tick(game, d: Dictionary, step: float) -> bool:
	d["sky_t"] = float(d.get("sky_t", 0.0)) - step
	if float(d["sky_t"]) <= 0.0:
		d["sky_t"] = 20.0
		d["sky"] = game.weather.open_sky(d["base"])
	var c := conditions(game, d)
	var changed := false
	var pl: Array = d["plants"]
	var n_alive := 0
	var drink := 0.0
	for p in pl:
		if p != null and not bool(p.get("dead", false)) and float(p["g"]) < 1.0:
			n_alive += 1
			drink += float(CROPS[String(p["c"])]["drink"])
	var t: float = c["temp"]
	var evap := (1.6 if bool(c["desert"]) and bool(c["sky"]) else 1.0) * (1.3 if t > 30.0 else 1.0)
	var w := float(d["w"])
	w -= step * (drink / 2400.0 + 1.0 / 9000.0) * evap
	var rain: float = c["rain"]
	if rain > 0.0:
		w += rain * 0.012 * step
		d["salt"] = maxf(0.0, float(d["salt"]) - rain * 0.004 * step)
	# бочка для дождя рядом: подливает, пока в ней есть вода
	var br: Dictionary = c["barrel"]
	if w < 0.35 and not br.is_empty() and n_alive > 0 and Inv.remove(br["items"], "water", 1) == 1:
		w += 0.35
		d["salt"] = maxf(0.0, float(d["salt"]) - 0.1)
		game.world.mark(br)
		game.hud.container_changed(br)
		changed = true
	w = clampf(w, 0.0, 1.0)
	d["w"] = w
	var wk := water_k(w)
	var f := float(d["f"])
	var salt := float(d["salt"])
	var sk := 1.0 - 0.85 * salt
	for i in pl.size():
		var p = pl[i]
		if p == null or bool(p.get("dead", false)):
			continue
		var crop := String(p["c"])
		var st0 := stage_of(p)
		var tk := temp_k(crop, t)
		var hp := float(p["hp"])
		# вред: засуха, соль, мороз, жара без воды
		if w < 0.08:
			hp -= 0.003 * step
		if salt > 0.25:
			hp -= salt * 0.003 * step
		if t < 0.0:
			hp -= 0.004 * step * minf(3.0, -t / 5.0)
		if t > float(CROPS[crop]["temp"][1]) + 6.0 and w < 0.3:
			hp -= 0.002 * step
		if bool(c["storm"]):
			p["st"] = true
		var g := float(p["g"])
		if g < 1.0:
			var rate := step / float(CROPS[crop]["grow"]) * float(c["light"]) * wk * fert_k(f) * sk * tk \
				* float(CROPS[crop]["season"][c["season"]]) * (0.4 + 0.6 * clampf(hp, 0.0, 1.0)) * speed
			var care := clampf(minf(wk, 1.0) * (0.7 + 0.3 * clampf(f / 0.4, 0.0, 1.0)) * minf(tk, 1.0) * (1.0 - salt) * (0.6 + 0.4 * float(c["light"])), 0.0, 1.0)
			p["qs"] = float(p.get("qs", 0.0)) + care * rate
			p["qw"] = float(p.get("qw", 0.0)) + rate
			g = minf(1.0, g + rate)
			f = maxf(0.0, f - step / 8000.0 * speed)
			if wk >= 1.0 and salt < 0.1 and tk >= 1.0:
				hp += 0.002 * step
		else:
			p["rt"] = float(p.get("rt", 0.0)) + step * speed
			if float(p["rt"]) > RIPE_KEEP:
				hp -= 0.0015 * step * speed     # перезрело и гниёт
		p["g"] = g
		p["hp"] = clampf(hp, 0.0, 1.0)
		if not bool(p.get("fl", false)) and g >= float(STAGE_AT[3]):
			p["fl"] = true
			pollinate(game, d, i)
		if float(p["hp"]) <= 0.0:
			p["dead"] = true
			changed = true
		if stage_of(p) != st0:
			changed = true
	d["f"] = f
	return changed

## Цветение: соседи другой культуры (в этой грядке и в грядках вплотную) могут дать гибрид
static func pollinate(game, d: Dictionary, i: int) -> void:
	var p: Dictionary = d["plants"][i]
	if String(p.get("x", "")) != "" or HYBRIDS.has(String(p["c"])):
		return
	var others: Array = []
	for j in CELLS:
		if j != i and d["plants"][j] != null:
			others.append(d["plants"][j])
	for o in game.deploys:
		if not is_same(o, d) and is_planter(String(o["kind"])) and (o["base"] as Vector3).distance_to(d["base"]) < 3.2:
			for q in o["plants"]:
				if q != null:
					others.append(q)
	for q in others:
		if bool(q.get("dead", false)) or float(q["g"]) < float(STAGE_AT[2]):
			continue
		var h := hybrid_of(String(p["c"]), String(q["c"]))
		if h == "":
			continue
		var ch := 0.45 * (0.6 + 0.4 * quality(p))
		if force_cross >= 0.0:
			ch = force_cross
		if randf() < ch:
			p["x"] = h
			return

# ---------------- действия ----------------
## Действие с грядкой (у хозяина). Предметы-«стоимость» уже списаны вызывающим.
## Возвращает {ok, msg, got} — got отдаётся тому, кто действовал
static func op(game, d: Dictionary, what: String, arg) -> Dictionary:
	var pl: Array = d["plants"]
	match what:
		"plant":
			var crop := String(arg[1])
			var i := int(arg[0])
			if not CROPS.has(crop):
				return {"ok": false, "msg": "Это не семена"}
			if i < 0 or i >= CELLS:
				i = pl.find(null)
			if i < 0 or pl[i] != null:
				return {"ok": false, "msg": "В грядке нет свободной лунки"}
			pl[i] = {"c": crop, "g": 0.0, "hp": 1.0, "qs": 0.0, "qw": 0.0, "rt": 0.0, "x": "", "st": false, "fl": false, "dead": false}
			return {"ok": true, "msg": "Посажено: %s" % crop_name(crop).to_lower()}
		"water":
			var kind := String(arg)
			if not WATERS.has(kind):
				return {"ok": false, "msg": ""}
			var wv: Array = WATERS[kind]
			d["w"] = minf(1.0, float(d["w"]) + float(wv[0]))
			d["salt"] = clampf(float(d["salt"]) + float(wv[1]) - float(wv[2]), 0.0, 1.0)
			if kind == "salt":
				return {"ok": true, "msg": "Полито морской водой — соль губит растения! Промойте грядку пресной водой или дождём"}
			return {"ok": true, "msg": "Грядка полита: влажность %d%%" % roundi(float(d["w"]) * 100.0)}
		"fert":
			var id := String(arg)
			if not FERT.has(id):
				return {"ok": false, "msg": ""}
			if float(d["f"]) >= 0.95:
				return {"ok": false, "msg": "Земля и так плодородна"}
			d["f"] = minf(1.0, float(d["f"]) + float(FERT[id]))
			return {"ok": true, "msg": "Удобрено: плодородие %d%%" % roundi(float(d["f"]) * 100.0)}
		"harvest", "dig":
			var i := int(arg)
			if i < 0 or i >= CELLS or pl[i] == null:
				return {"ok": false, "msg": "Лунка пуста"}
			var p: Dictionary = pl[i]
			if what == "harvest" and not ripe(p) and not bool(p.get("dead", false)):
				return {"ok": false, "msg": "Ещё не созрело"}
			var res := harvest_plant(p)
			pl[i] = null
			return res
		"harvest_all":
			var got := {}
			var msgs: Array = []
			for i in CELLS:
				if pl[i] != null and (ripe(pl[i]) or bool(pl[i].get("dead", false))):
					var r := harvest_plant(pl[i])
					pl[i] = null
					for k in r["got"]:
						got[k] = int(got.get(k, 0)) + int(r["got"][k])
					msgs.append(String(r["msg"]))
			if msgs.is_empty():
				return {"ok": false, "msg": "Собирать пока нечего"}
			return {"ok": true, "msg": " · ".join(msgs), "got": got}
	return {"ok": false, "msg": ""}

## Урожай с растения: культура, качество, семена, гибрид от опыления, мутация
static func harvest_plant(p: Dictionary) -> Dictionary:
	var crop := String(p["c"])
	var got := {}
	if bool(p.get("dead", false)):
		got["compost"] = 1
		return {"ok": true, "msg": "%s засохло — пойдёт в компост" % crop_name(crop), "got": got}
	if not ripe(p):
		# выкопали недозревшее: росток возвращается семенем, остальное — в компост
		if float(p["g"]) < float(STAGE_AT[1]):
			got[String(CROPS[crop]["seed"])] = 1
			return {"ok": true, "msg": "Росток выкопан — семя цело", "got": got}
		got["compost"] = 1
		return {"ok": true, "msg": "Недозревшее растение выкопано — пойдёт в компост", "got": got}
	var q := quality(p)
	var gr := grade_of(q)
	var mult := float(gr[2])
	var extra := ""
	var mut_ch := 0.03 + (0.06 if bool(p.get("st", false)) else 0.0) + 0.04 * q
	if force_mut >= 0.0:
		mut_ch = force_mut
	var giant := false
	var new_seed := ""
	if randf() < mut_ch:
		if randf() < 0.55 or HYBRIDS.has(crop):
			giant = true
			mult *= 2.0
			extra = ", мутация: гигантский урожай!"
		else:
			new_seed = String(CROPS[HYBRIDS[randi() % HYBRIDS.size()]]["seed"])
			extra = ", мутация: новый сорт — %s!" % Items.item_name(new_seed).to_lower()
	var out: Dictionary = CROPS[crop]["out"]
	for id in out:
		var rg: Array = out[id]
		got[id] = maxi(1, roundi(randi_range(int(rg[0]), int(rg[1])) * mult))
	var sd_id := String(CROPS[crop]["seed"])
	got[sd_id] = int(got.get(sd_id, 0)) + 1 + (1 if randf() < 0.5 else 0) + int(gr[3])
	var hx := String(p.get("x", ""))
	if hx != "":
		var hs := String(CROPS[hx]["seed"])
		got[hs] = int(got.get(hs, 0)) + 1 + (1 if q > 0.7 else 0)
		extra += ", скрещивание: %s!" % Items.item_name(hs).to_lower()
	if new_seed != "":
		got[new_seed] = int(got.get(new_seed, 0)) + 1
	var res := {"ok": true, "msg": "%s: урожай %s (качество %d%%)%s" % [crop_name(crop), String(gr[1]), roundi(q * 100.0), extra], "got": got}
	if giant:
		res["giant"] = true
	if hx != "" or new_seed != "":
		res["hybrid"] = true
	return res

## Действие игрока: списать стоимость, выполнить у хозяина (или попросить хозяина), выдать добычу
static func player_op(game, d: Dictionary, what: String, arg, cost: Dictionary, swap: Dictionary = {}) -> bool:
	var p = game.player
	for id in cost:
		if p.count(String(id)) < int(cost[id]):
			game.hud.message("Нужно: %s" % Items.item_name(String(id)), "warn")
			return false
	if what == "plant":
		var pl: Array = d["plants"]
		var i := int(arg[0])
		if i < 0 or i >= CELLS:
			i = pl.find(null)
		if i < 0 or pl[i] != null:
			game.hud.message("В грядке нет свободной лунки", "warn")
			return false
		arg = [i, arg[1]]
	for id in cost:
		p.take(String(id), int(cost[id]))
	if game.net.mode == "client":
		# гостю пустое ведро и урожай вернёт хозяин, при отказе — и потраченное
		game.net.send_farm(d, what, arg, cost, swap)
		game.sfx.play("pickup", 0.5)
		return true
	for id in swap:
		p.give(String(id), int(swap[id]), true)
	var res := op(game, d, what, arg)
	_after_op(game, d, what, res, cost, swap, p)
	return bool(res["ok"])

## Итог действия: вернуть стоимость при отказе, выдать урожай, сообщения, звук, обновить вид и гостей
static func _after_op(game, d: Dictionary, what: String, res: Dictionary, cost: Dictionary, swap: Dictionary, p) -> void:
	if not bool(res["ok"]):
		for id in swap:
			p.take(String(id), int(swap[id]))
		for id in cost:
			p.give(String(id), int(cost[id]), true)
		if String(res["msg"]) != "":
			game.hud.message(String(res["msg"]), "warn")
		return
	var got: Dictionary = res.get("got", {})
	if not got.is_empty():
		game.give_got(got, "pickup")
	game.hud.message(String(res["msg"]), "warn" if what == "water" and String(res["msg"]).contains("соль") else "good")
	if what == "water":
		game.sfx.play("splash", 0.5)
	elif what == "plant" or what == "fert" or what == "dig":
		game.sfx.play("place", 0.5)
	game.world.mark(d)
	refresh(d)
	game.hud.farm_changed(d)
	if bool(res.get("giant", false)) or bool(res.get("hybrid", false)):
		game.fx.impact((d["base"] as Vector3) + Vector3(0, 0.6, 0), Color(1.0, 0.85, 0.3), 14)

# ---------------- сеть и сохранение ----------------
static func pack(d: Dictionary) -> Dictionary:
	var pl: Array = []
	for p in d.get("plants", []):
		pl.append((p as Dictionary).duplicate() if p != null else null)
	return {"w": float(d.get("w", 0.3)), "f": float(d.get("f", 0.0)), "s": float(d.get("salt", 0.0)), "p": pl}

static func unpack(d: Dictionary, s: Dictionary) -> void:
	if s.is_empty():
		return
	d["w"] = float(s.get("w", 0.3))
	d["f"] = float(s.get("f", 0.0))
	d["salt"] = float(s.get("s", 0.0))
	var pl: Array = []
	pl.resize(CELLS)
	var src: Array = s.get("p", [])
	for i in mini(CELLS, src.size()):
		if src[i] != null:
			pl[i] = (src[i] as Dictionary).duplicate()
	d["plants"] = pl
	refresh(d)

# ---------------- модели ----------------
static var _mats := {}
static var _meshes := {}

static func mat(name: String) -> Material:
	if _mats.has(name):
		return _mats[name]
	var m: Material
	match name:
		"leaf": m = Tex.color_mat(Color(0.3, 0.55, 0.2), {"roughness": 0.8})
		"leaf_dark": m = Tex.color_mat(Color(0.2, 0.42, 0.16), {"roughness": 0.8})
		"leaf_old": m = Tex.color_mat(Color(0.52, 0.55, 0.22), {"roughness": 0.85})
		"leaf_blue": m = Tex.color_mat(Color(0.32, 0.5, 0.36), {"roughness": 0.8})
		"stalk": m = Tex.color_mat(Color(0.45, 0.6, 0.25), {"roughness": 0.85})
		"straw": m = Tex.color_mat(Color(0.78, 0.66, 0.36), {"roughness": 0.9})
		"dry": m = Tex.color_mat(Color(0.45, 0.33, 0.2), {"roughness": 1.0})
		"potato": m = Tex.color_mat(Color(0.7, 0.55, 0.35), {"roughness": 0.9})
		"cob": m = Tex.color_mat(Color(0.95, 0.8, 0.25), {"roughness": 0.6})
		"cob_sweet": m = Tex.color_mat(Color(1.0, 0.62, 0.18), {"roughness": 0.55})
		"husk": m = Tex.color_mat(Color(0.62, 0.72, 0.38), {"roughness": 0.85})
		"pumpkin": m = Tex.color_mat(Color(0.95, 0.5, 0.1), {"roughness": 0.6})
		"berry": m = Tex.color_mat(Color(0.8, 0.08, 0.12), {"roughness": 0.35})
		"healberry": m = Tex.color_mat(Color(0.55, 0.1, 0.45), {"roughness": 0.3, "emission": Color(0.35, 0.05, 0.3), "emission_energy": 0.4})
		"boll": m = Tex.color_mat(Color(0.97, 0.96, 0.92), {"roughness": 1.0})
		"boll_silk": m = Tex.color_mat(Color(1.0, 0.94, 0.8), {"roughness": 0.7})
		"flower_white": m = Tex.color_mat(Color(0.96, 0.95, 0.9), {"roughness": 0.8})
		"flower_blue": m = Tex.color_mat(Color(0.4, 0.55, 0.95), {"roughness": 0.8})
		"flower_yellow": m = Tex.color_mat(Color(1.0, 0.8, 0.2), {"roughness": 0.8})
		"flower_violet": m = Tex.color_mat(Color(0.75, 0.6, 0.9), {"roughness": 0.8})
		"flower_pink": m = Tex.color_mat(Color(0.95, 0.65, 0.75), {"roughness": 0.8})
		"tassel": m = Tex.color_mat(Color(0.75, 0.6, 0.35), {"roughness": 0.9})
		"tassel_red": m = Tex.color_mat(Color(0.7, 0.3, 0.2), {"roughness": 0.9})
		"capsule": m = Tex.color_mat(Color(0.6, 0.45, 0.25), {"roughness": 0.9})
		"soil": m = Tex.mat("soil", Color(1.1, 1.05, 1.0), false, 1.0)
		"soil_wet": m = Tex.mat("soil", Color(0.62, 0.58, 0.55), false, 1.0, {"roughness": 0.55})
		"soil_dry": m = Tex.mat("soil", Color(1.5, 1.4, 1.25), false, 1.0)
		"soil_salt": m = Tex.mat("soil", Color(1.9, 1.95, 2.0), false, 1.0)
		_: m = Tex.color_mat(Color.MAGENTA)
	_mats[name] = m
	return m

## Лист: плоская полоска от точки pos, повернута на yaw, поднята на pitch (кончик вверх при pitch > 0)
static func _leaf(parts: Array, pos: Vector3, yaw: float, pitch: float, length: float, width: float, m: String) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	parts.append([Models.box(Vector3(width, 0.012, length)), Transform3D(b, pos + b * Vector3(0, 0, -length * 0.5)), mat(m)])

static func _stem(parts: Array, pos: Vector3, h: float, r: float, m: String, tilt: Vector3 = Vector3.ZERO) -> void:
	var b := Basis.from_euler(tilt)
	parts.append([Models.cyl(r * 0.6, r, h, 5), Transform3D(b, pos + b * Vector3(0, h * 0.5, 0)), mat(m)])

static func _ball(parts: Array, pos: Vector3, r: float, m: String, sq: Vector3 = Vector3.ONE) -> void:
	parts.append([Models.sphere(r, 7, 4), Transform3D(Basis.from_scale(sq), pos), mat(m)])

## Меш растения: культура, стадия 0..4, засохло. Один общий меш на сочетание (кэш — ресурсы, не узлы)
static func plant_mesh(crop: String, stage: int, dead: bool) -> Mesh:
	var key := "dead_" + crop if dead else ("sprout" if stage == 0 else "%s_%d" % [crop, stage])
	if _meshes.has(key):
		return _meshes[key]
	var parts: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	if dead:
		var tall := 1.2 if crop == "corn" or crop == "sweetcorn" else 0.35
		_stem(parts, Vector3.ZERO, tall, 0.025, "dry", Vector3(0.15, 0, 0.1))
		for k in 4:
			_leaf(parts, Vector3(0, tall * (0.3 + 0.15 * k), 0), k * 1.7, -0.6, 0.22, 0.05, "dry")
	elif stage == 0:
		_stem(parts, Vector3.ZERO, 0.08, 0.008, "stalk")
		_leaf(parts, Vector3(0, 0.07, 0), 0.0, 0.5, 0.07, 0.045, "leaf")
		_leaf(parts, Vector3(0, 0.07, 0), PI, 0.5, 0.07, 0.045, "leaf")
	else:
		var sz: float = [0.0, 0.55, 0.8, 1.0, 1.0][stage]
		var ripe_ := stage == 4
		var flower := stage == 3
		match crop:
			"potato":
				for k in 9:
					var a := k * TAU / 9.0 + rng.randf() * 0.4
					_stem(parts, Vector3.ZERO, 0.32 * sz, 0.01, "stalk", Vector3(cos(a) * 0.35, 0, sin(a) * 0.35))
					_leaf(parts, Vector3(sin(a) * 0.1 * sz, 0.28 * sz, cos(a) * 0.1 * sz), a, 0.25, 0.2 * sz, 0.1 * sz, "leaf_old" if ripe_ else "leaf")
				if flower:
					for k in 5:
						_ball(parts, Vector3(rng.randf_range(-0.12, 0.12), 0.38, rng.randf_range(-0.12, 0.12)), 0.025, "flower_violet")
				if ripe_:
					for k in 3:
						var a2 := k * TAU / 3.0
						_ball(parts, Vector3(cos(a2) * 0.2, 0.02, sin(a2) * 0.2), 0.06, "potato", Vector3(1.2, 0.8, 1.0))
			"corn", "sweetcorn":
				var h := 1.7 * sz
				_stem(parts, Vector3.ZERO, h, 0.035, "straw" if ripe_ else "stalk")
				for k in 7:
					var a := k * 2.4
					_leaf(parts, Vector3(0, h * (0.15 + 0.11 * k), 0), a, 0.35 - k * 0.04, 0.5 * sz, 0.07, "leaf_old" if ripe_ else "leaf")
				if flower or ripe_:
					for k in 5:
						_leaf(parts, Vector3(0, h, 0), k * TAU / 5.0, 0.9, 0.18, 0.02, "tassel_red" if crop == "sweetcorn" else "tassel")
				if ripe_ or flower:
					for k in 2:
						var a := k * PI + 0.5
						var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.45)
						var cp := Vector3(0, h * 0.55 - k * 0.15, 0) + b * Vector3(0, 0.1, -0.06)
						var cl := 0.24 if ripe_ else 0.14
						parts.append([Models.cyl(0.035, 0.05, cl, 8), Transform3D(b, cp), mat(("cob_sweet" if crop == "sweetcorn" else "cob") if ripe_ else "husk")])
						_leaf(parts, cp + b * Vector3(0, -cl * 0.5, 0.03), a, 1.1, cl * 1.1, 0.07, "husk")
			"pumpkin":
				for k in 7:
					var a := k * TAU / 7.0 + rng.randf() * 0.5
					var r := (0.15 + rng.randf() * 0.25) * sz
					var lp := Vector3(cos(a) * r, 0.05 + rng.randf() * 0.15 * sz, sin(a) * r)
					_stem(parts, Vector3.ZERO, lp.length() + 0.05, 0.012, "stalk", Vector3(sin(a) * 1.2, 0, -cos(a) * 1.2))
					parts.append([Models.box(Vector3(0.3 * sz, 0.015, 0.3 * sz)), Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.25), lp + Vector3(0, 0.08, 0)), mat("leaf_old" if ripe_ else "leaf_dark")])
				if flower:
					for k in 3:
						var a3 := k * TAU / 3.0 + 0.3
						parts.append([Models.cyl(0.05, 0.005, 0.08, 6), Transform3D(Basis.IDENTITY, Vector3(cos(a3) * 0.25, 0.28, sin(a3) * 0.25)), mat("flower_yellow")])
				if ripe_:
					_ball(parts, Vector3(0.15, 0.17, 0.12), 0.24, "pumpkin", Vector3(1.0, 0.75, 1.0))
					_stem(parts, Vector3(0.15, 0.33, 0.12), 0.08, 0.02, "dry", Vector3(0.3, 0, 0))
					_ball(parts, Vector3(-0.28, 0.1, -0.2), 0.13, "pumpkin", Vector3(1.0, 0.75, 1.0))
			"berry", "healberry":
				for k in 4:
					var a := k * TAU / 4.0 + 0.4
					_stem(parts, Vector3.ZERO, 0.45 * sz, 0.015, "dry", Vector3(cos(a) * 0.3, 0, sin(a) * 0.3))
				for k in 6:
					var a := k * TAU / 6.0
					_ball(parts, Vector3(cos(a) * 0.17 * sz, (0.3 + 0.12 * (k % 2)) * sz, sin(a) * 0.17 * sz), 0.14 * sz, "leaf_dark", Vector3(1.0, 0.75, 1.0))
				_ball(parts, Vector3(0, 0.5 * sz, 0), 0.15 * sz, "leaf", Vector3(1.0, 0.8, 1.0))
				if flower:
					for k in 8:
						_ball(parts, Vector3(rng.randf_range(-0.27, 0.27), rng.randf_range(0.28, 0.6), rng.randf_range(-0.27, 0.27)), 0.022, "flower_white")
				if ripe_:
					for k in 16:
						var a := rng.randf() * TAU
						var r := rng.randf_range(0.2, 0.3)
						_ball(parts, Vector3(cos(a) * r, rng.randf_range(0.22, 0.62), sin(a) * r), 0.03, "berry" if crop == "berry" else "healberry")
			"cotton", "silkcotton":
				_stem(parts, Vector3.ZERO, 0.75 * sz, 0.02, "dry" if ripe_ else "stalk")
				for k in 6:
					var a := k * 2.1
					var hh := (0.2 + 0.09 * k) * sz
					_stem(parts, Vector3(0, hh, 0), 0.22 * sz, 0.01, "stalk", Vector3(cos(a) * 0.9, 0, sin(a) * 0.9))
					_leaf(parts, Vector3(0, hh, 0), a, 0.2, 0.18 * sz, 0.12 * sz, "leaf_old" if ripe_ else "leaf")
				if flower:
					for k in 5:
						_ball(parts, Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.4, 0.75), rng.randf_range(-0.2, 0.2)), 0.035, "flower_pink" if crop == "cotton" else "flower_blue")
				if ripe_:
					for k in 9:
						_ball(parts, Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0.3, 0.8), rng.randf_range(-0.22, 0.22)), 0.055, "boll" if crop == "cotton" else "boll_silk")
					if crop == "silkcotton":
						for k in 3:
							_ball(parts, Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.5, 0.8), rng.randf_range(-0.2, 0.2)), 0.03, "flower_blue")
			"flax":
				for k in 14:
					var off := Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
					var hh := (0.65 + rng.randf() * 0.25) * sz
					var tl := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))
					_stem(parts, off, hh, 0.007, "straw" if ripe_ else "stalk", tl)
					var top := off + Basis.from_euler(tl) * Vector3(0, hh, 0)
					if flower:
						_ball(parts, top, 0.028, "flower_blue", Vector3(1.0, 0.5, 1.0))
					elif ripe_:
						_ball(parts, top, 0.02, "capsule")
					else:
						_leaf(parts, off + Vector3(0, hh * 0.6, 0), rng.randf() * TAU, 0.9, 0.08, 0.015, "leaf_blue")
			"herbs":
				for k in 11:
					var a := k * TAU / 11.0 + rng.randf() * 0.3
					_leaf(parts, Vector3(0, 0.02, 0), a, 0.85, 0.3 * sz, 0.06, "leaf" if k % 2 == 0 else "leaf_dark")
				if flower or ripe_:
					for k in 4:
						var a := k * TAU / 4.0 + 0.6
						var top := Vector3(cos(a) * 0.08, 0.42, sin(a) * 0.08)
						_stem(parts, Vector3.ZERO, 0.42, 0.006, "stalk", Vector3(sin(a) * 0.2, 0, -cos(a) * 0.2))
						_ball(parts, top, 0.06 if ripe_ else 0.045, "flower_white", Vector3(1.0, 0.45, 1.0))
	var mesh := Models.merge(parts)
	_meshes[key] = mesh
	return mesh

## Обновить вид грядки: растения в лунках и цвет земли (сухая, влажная, засоленная)
static func refresh(d: Dictionary) -> void:
	var m = d.get("model")
	if m == null or not is_instance_valid(m):
		return
	var soil: MeshInstance3D = (m as Node3D).get_node_or_null("Soil")
	if soil != null:
		var w := float(d.get("w", 0.3))
		var sm := "soil"
		if float(d.get("salt", 0.0)) > 0.3:
			sm = "soil_salt"
		elif w > 0.6:
			sm = "soil_wet"
		elif w < 0.12:
			sm = "soil_dry"
		soil.material_override = mat(sm)
	var holder: Node3D = (m as Node3D).get_node_or_null("Plants")
	if holder == null:
		return
	var pl: Array = d.get("plants", [])
	for i in CELLS:
		var mi: MeshInstance3D = holder.get_node_or_null("C%d" % i)
		if mi == null:
			continue
		var p = pl[i] if i < pl.size() else null
		if p == null:
			mi.visible = false
			mi.set_meta("k", "")
			continue
		mi.visible = true
		var st := stage_of(p)
		var dead := bool(p.get("dead", false))
		var k := "%s_%d_%s" % [String(p["c"]), st, str(dead)]
		if String(mi.get_meta("k", "")) != k:
			mi.mesh = plant_mesh(String(p["c"]), st, dead)
			mi.set_meta("k", k)
		var g := float(p["g"])
		var s := 1.0 if st == 0 else lerpf(0.6, 1.0, clampf((g - 0.15) / 0.55, 0.0, 1.0))
		if st == 0:
			s = lerpf(0.6, 1.4, clampf(g / 0.15, 0.0, 1.0))
		mi.scale = Vector3.ONE * s

## Модель грядки: дощатый короб с землёй, 4 лунки (узлы Plants/C0..C3), начало координат — у земли
static func planter_model() -> Node3D:
	var g := Node3D.new()
	var planks := Tex.mat("planks", Color(0.7, 0.52, 0.34), false, 1.2)
	var dark := Tex.mat("planks", Color(0.5, 0.36, 0.24), false, 1.2)
	for sd: float in [-1.0, 1.0]:
		Models._mi(Models.box(Vector3(1.9, 0.32, 0.08)), planks, Vector3(0, 0.16, sd * 0.91), Vector3.ZERO, g)
		Models._mi(Models.box(Vector3(0.08, 0.32, 1.74)), planks, Vector3(sd * 0.91, 0.16, 0), Vector3.ZERO, g)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			Models._mi(Models.box(Vector3(0.11, 0.38, 0.11)), dark, Vector3(sx * 0.91, 0.19, sz * 0.91), Vector3.ZERO, g)
	var soil := Models._mi(Models.box(Vector3(1.74, 0.06, 1.74)), mat("soil"), Vector3(0, 0.29, 0), Vector3.ZERO, g)
	soil.name = "Soil"
	# бугорки земли у лунок
	for cp in CELL_POS:
		var hill := Models._mi(Models.sphere(0.2, 8, 4), mat("soil_wet"), (cp as Vector3) + Vector3(0, -0.02, 0), Vector3.ZERO, g)
		hill.scale = Vector3(1.0, 0.25, 1.0)
	var holder := Node3D.new()
	holder.name = "Plants"
	g.add_child(holder)
	for i in CELLS:
		var mi := MeshInstance3D.new()
		mi.name = "C%d" % i
		mi.position = CELL_POS[i]
		mi.rotation.y = float(i) * 1.9 + 0.4
		mi.visible = false
		holder.add_child(mi)
	return g

## Компостер: решётчатый ящик из досок с тёмной массой внутри
static func composter_model() -> Node3D:
	var g := Node3D.new()
	var planks := Tex.mat("planks", Color(0.62, 0.46, 0.3), false, 1.2)
	for k in 4:
		var y := 0.12 + k * 0.22
		for sd: float in [-1.0, 1.0]:
			Models._mi(Models.box(Vector3(1.0, 0.14, 0.05)), planks, Vector3(0, y, sd * 0.48), Vector3.ZERO, g)
			Models._mi(Models.box(Vector3(0.05, 0.14, 0.9)), planks, Vector3(sd * 0.48, y, 0), Vector3.ZERO, g)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			Models._mi(Models.box(Vector3(0.08, 0.95, 0.08)), planks, Vector3(sx * 0.48, 0.475, sz * 0.48), Vector3.ZERO, g)
	var heap := Models._mi(Models.sphere(0.45, 10, 5), Tex.mat("sand", Color(0.25, 0.18, 0.12), false, 1.0), Vector3(0, 0.45, 0), Vector3.ZERO, g)
	heap.scale = Vector3(1.0, 0.6, 1.0)
	heap.name = "Heap"
	for k in 5:
		Models._mi(Models.box(Vector3(0.12, 0.015, 0.05)), mat("leaf_old"), Vector3(-0.2 + k * 0.1, 0.72, 0.05 * (k % 3) - 0.05), Vector3(0, k * 0.9, 0.2), g)
	return g

## Компостер: из органики в слотах раз в COMPOST_T секунд получается порция компоста. true — содержимое изменилось
static func tick_composter(d: Dictionary, dt: float) -> bool:
	var items: Array = d["items"]
	var units := 0
	for s in items:
		if s != null and ORGANIC.has(String(s["id"])):
			units += int(ORGANIC[String(s["id"])]) * int(s["n"])
	if units < COMPOST_NEED:
		d["t"] = 0.0
		return false
	d["t"] = float(d.get("t", 0.0)) + dt * speed
	if float(d["t"]) < COMPOST_T:
		return false
	d["t"] = 0.0
	if Inv.count(items, "compost") >= Items.stack_of("compost") * 2 or (Inv.free_slots(items) == 0 and Inv.count(items, "compost") == 0):
		return false
	var need := COMPOST_NEED
	for i in items.size():
		var s = items[i]
		if need <= 0:
			break
		if s == null or not ORGANIC.has(String(s["id"])):
			continue
		var per := int(ORGANIC[String(s["id"])])
		while need > 0 and int(s["n"]) > 0:
			s["n"] = int(s["n"]) - 1
			need -= per
		if int(s["n"]) <= 0:
			items[i] = null
	Inv.add(items, "compost", 1)
	return true

# ---------------- ведро ----------------
## Ведро в руках по ЛКМ: наполнить (море — солёная, колодец и бочка — пресная), полить грядку, на которую смотрим
static func use_bucket(game, id: String) -> void:
	var p = game.player
	var it = game.find_interact()
	var target: Dictionary = it if it is Dictionary and String(it.get("type", "")) == "deploy" else {}
	var kind := String(Items.ITEMS[id].get("bucket", ""))
	if kind == "empty":
		if not target.is_empty() and String(target["kind"]) == "rain_barrel":
			if Inv.count(target["items"], "water") < 2:
				game.hud.message("В бочке мало воды: нужно хотя бы 2 бутылки", "warn")
				return
			if game.net.mode == "client":
				game.hud.message("Наберите воду из бочки бутылками (E) — ведро из чужой бочки наполняет хозяин мира", "info")
				return
			Inv.remove(target["items"], "water", 2)
			game.world.mark(target)
			game.hud.container_changed(target)
			_swap_held(game, id, "bucket_fresh")
			game.hud.message("Ведро наполнено дождевой водой", "good")
			game.sfx.play("splash", 0.5)
			return
		if near_well(game, p.position):
			_swap_held(game, id, "bucket_fresh")
			game.hud.message("Ведро наполнено пресной водой из колодца", "good")
			game.sfx.play("splash", 0.5)
			return
		if at_sea(game):
			_swap_held(game, id, "bucket_salt")
			game.hud.message("Ведро наполнено морской водой — она солёная: для грядок вредна", "warn")
			game.sfx.play("splash", 0.6)
			return
		game.hud.message("Наберите воду: колодец в деревне, бочка для дождя (2 бутылки) или море у берега", "warn")
		return
	if target.is_empty() or not is_planter(String(target["kind"])):
		game.hud.message("Наведите на грядку, чтобы полить", "info")
		return
	player_op(game, target, "water", "fresh" if kind == "fresh" else "salt", {id: 1}, {"bucket": 1})
	p.vm.play("use", 0.6)

static func _swap_held(game, id: String, to: String) -> void:
	var p = game.player
	p.take(id, 1)
	p.give(to, 1, true)
	p.changed()

## Колодец деревни рядом
static func near_well(game, pos: Vector3) -> bool:
	for v in game.world.monuments_of("village"):
		if v.has("well") and (v["well"] as Vector3).distance_to(Vector3(pos.x, (v["well"] as Vector3).y, pos.z)) < 2.6:
			return true
	return false

## Игрок стоит в море или смотрит на воду в паре метров
static func at_sea(game) -> bool:
	var p = game.player
	if p.swimming or game.world.h(p.position.x, p.position.z) < Fishing.SURF - 0.15:
		return true
	var eye: Vector3 = p.eye_pos()
	var fwd: Vector3 = p.forward()
	if fwd.y > -0.1:
		return false
	var k := (Fishing.SURF - eye.y) / fwd.y
	if k <= 0.0 or k > 5.0:
		return false
	var hit := eye + fwd * k
	return game.world.h(hit.x, hit.z) < Fishing.SURF - 0.1

## Семена или удобрение в руках по ЛКМ: посадить в свободную лунку / удобрить грядку, на которую смотрим
static func use_held(game, id: String) -> void:
	var it = game.find_interact()
	if not (it is Dictionary) or String(it.get("type", "")) != "deploy" or not is_planter(String(it["kind"])):
		game.hud.message("Наведите на грядку", "info")
		return
	var crop := crop_of_seed(id)
	if crop != "":
		player_op(game, it, "plant", [-1, crop], {id: 1})
	elif FERT.has(id):
		player_op(game, it, "fert", id, {id: 1})
	game.player.vm.play("use", 0.6)

# ---------------- поля жителей ----------------
const FIELD_CYCLE := 72.0         # игровых часов на цикл поля: рост, спелость, сбор
const FIELD_RIPE := 0.72          # доля цикла, после которой поле спелое
const FIELD_VIS_R := 140.0

static var _fld_t := 0.0
## Часы игры с начала (одинаковы у хозяина и гостей)
static func game_hours(game) -> float:
	return float(int(game.day) - 1) * 24.0 + float(game.hour)

## Рост грядки жителей 0..1 (1 — спелая) по часам игры
static func plot_g(game, plot: Array) -> float:
	var t := fposmod(game_hours(game) / FIELD_CYCLE + float(plot[2]), 1.0)
	return minf(1.0, t / FIELD_RIPE)

## Сколько ещё (в долях цикла) до сбора спелой грядки
static func plot_left(game, plot: Array) -> float:
	return 1.0 - fposmod(game_hours(game) / FIELD_CYCLE + float(plot[2]), 1.0)

static func ripe_plots(game, v: Dictionary) -> Array:
	var out: Array = []
	for pl in v.get("plots", []):
		if plot_g(game, pl) >= 1.0:
			out.append(pl)
	return out

## Поля деревень: растения появляются, когда игрок рядом, и растут по часам игры
static func tick_fields(game, dt: float) -> void:
	_fld_t -= dt
	if _fld_t > 0.0:
		return
	_fld_t = 1.0
	var pp: Vector3 = game.player.position
	for v in game.world.monuments_of("village"):
		if not v.has("plots"):
			continue
		var near := Vector2(float(v["x"]) - pp.x, float(v["z"]) - pp.z).length() < FIELD_VIS_R
		var holder = v.get("field_node")
		if holder != null and not is_instance_valid(holder):
			holder = null
		if not near:
			if holder != null:
				(holder as Node3D).queue_free()
				v.erase("field_node")
			continue
		if holder == null:
			holder = Node3D.new()
			holder.name = "VillageField"
			game.game3d.add_child(holder)
			v["field_node"] = holder
			for k in (v["plots"] as Array).size():
				var pl: Array = v["plots"][k]
				var mi := MeshInstance3D.new()
				var pos: Vector3 = pl[0]
				mi.position = Vector3(pos.x, game.world.h(pos.x, pos.z), pos.z)
				mi.rotation.y = float(k) * 2.3
				(holder as Node3D).add_child(mi)
		for k in (v["plots"] as Array).size():
			var pl2: Array = v["plots"][k]
			var mi2: MeshInstance3D = (holder as Node3D).get_child(k)
			var g := plot_g(game, pl2)
			var st := 0
			for i in range(STAGE_AT.size() - 1, -1, -1):
				if g >= float(STAGE_AT[i]) - 0.0001:
					st = i
					break
			var key := "%s_%d" % [String(pl2[1]), st]
			if String(mi2.get_meta("k", "")) != key:
				mi2.mesh = plant_mesh(String(pl2[1]), st, false)
				mi2.set_meta("k", key)
			mi2.scale = Vector3.ONE * (lerpf(0.6, 1.4, clampf(g / 0.15, 0.0, 1.0)) if st == 0 else lerpf(0.6, 1.0, clampf((g - 0.15) / 0.55, 0.0, 1.0)))

## Предмет в руке (семена, урожай, ведро, удобрения, блюда); null — не наш предмет
static func held_model(id: String) -> Node3D:
	var it: Dictionary = Items.ITEMS.get(id, {})
	var g := Node3D.new()
	if it.has("bucket"):
		var wood := Tex.mat("planks", Color(0.72, 0.54, 0.36), false, 3.0)
		var iron := Tex.color_mat(Color(0.25, 0.25, 0.26), {"metallic": 0.15, "roughness": 0.5})
		Models._mi(Models.cyl(0.075, 0.06, 0.13, 12), wood, Vector3(0, 0.0, 0), Vector3.ZERO, g)
		for y: float in [-0.04, 0.045]:
			Models._mi(Models.cyl(0.078 if y > 0 else 0.066, 0.078 if y > 0 else 0.066, 0.012, 12), iron, Vector3(0, y, 0), Vector3.ZERO, g)
		var tr := TorusMesh.new()
		tr.inner_radius = 0.07
		tr.outer_radius = 0.077
		tr.rings = 12
		tr.ring_segments = 4
		Models._mi(tr, iron, Vector3(0, 0.065, 0), Vector3(0, 0, PI / 2.0), g)
		if String(it["bucket"]) != "empty":
			var wc := Color(0.3, 0.5, 0.65) if String(it["bucket"]) == "fresh" else Color(0.35, 0.55, 0.5)
			Models._mi(Models.cyl(0.07, 0.07, 0.01, 12), Tex.color_mat(wc, {"roughness": 0.05}), Vector3(0, 0.05, 0), Vector3.ZERO, g)
		return g
	if it.has("seed"):
		var sack := Models._mi(Models.sphere(0.045, 8, 5), Tex.mat("canvas", Color(0.8, 0.7, 0.5), false, 4.0), Vector3.ZERO, Vector3.ZERO, g)
		sack.scale = Vector3(1.0, 1.15, 1.0)
		Models._mi(Models.cyl(0.015, 0.025, 0.03, 6), Tex.mat("canvas", Color(0.8, 0.7, 0.5), false, 4.0), Vector3(0, 0.055, 0), Vector3.ZERO, g)
		Models._mi(Models.cyl(0.018, 0.018, 0.006, 6), mat("dry"), Vector3(0, 0.05, 0), Vector3.ZERO, g)
		return g
	match id:
		"potato":
			var pt := Models._mi(Models.sphere(0.04, 8, 5), mat("potato"), Vector3.ZERO, Vector3.ZERO, g)
			pt.scale = Vector3(1.3, 0.9, 1.0)
		"corn", "sweet_corn":
			Models._mi(Models.cyl(0.025, 0.03, 0.16, 8), mat("cob_sweet" if id == "sweet_corn" else "cob"), Vector3.ZERO, Vector3(0.3, 0, 0.2), g)
			Models._mi(Models.box(Vector3(0.05, 0.01, 0.14)), mat("husk"), Vector3(0.02, -0.03, 0.02), Vector3(1.2, 0.3, 0), g)
		"pumpkin":
			var pk := Models._mi(Models.sphere(0.07, 10, 6), mat("pumpkin"), Vector3.ZERO, Vector3.ZERO, g)
			pk.scale = Vector3(1.0, 0.75, 1.0)
			Models._mi(Models.cyl(0.008, 0.012, 0.03, 5), mat("dry"), Vector3(0, 0.06, 0), Vector3.ZERO, g)
		"heal_berry":
			for k in 5:
				Models._mi(Models.sphere(0.018, 6, 4), mat("healberry"), Vector3(cos(k * 1.3) * 0.02, 0.01 * (k % 2), sin(k * 1.3) * 0.02), Vector3.ZERO, g)
		"flax_fiber":
			for k in 7:
				Models._mi(Models.cyl(0.004, 0.004, 0.18, 4), mat("straw"), Vector3((k - 3) * 0.006, 0, 0), Vector3(0.2, 0, (k - 3) * 0.05), g)
			Models._mi(Models.cyl(0.02, 0.02, 0.015, 8), mat("dry"), Vector3.ZERO, Vector3.ZERO, g)
		"compost", "manure":
			var sk := Models._mi(Models.sphere(0.06, 8, 5), Tex.mat("canvas", Color(0.55, 0.45, 0.3) if id == "compost" else Color(0.5, 0.4, 0.28), false, 4.0), Vector3.ZERO, Vector3.ZERO, g)
			sk.scale = Vector3(1.0, 1.2, 0.85)
			Models._mi(Models.sphere(0.035, 6, 4), Tex.mat("sand", Color(0.25, 0.18, 0.12), false, 1.0), Vector3(0, 0.065, 0), Vector3.ZERO, g)
		"baked_potato", "grilled_corn", "baked_pumpkin", "corn_bread":
			var food_m := mat("potato")
			if id == "grilled_corn":
				food_m = Tex.color_mat(Color(0.85, 0.62, 0.2))
			elif id == "baked_pumpkin":
				food_m = Tex.color_mat(Color(0.85, 0.42, 0.12))
			elif id == "corn_bread":
				food_m = Tex.color_mat(Color(0.88, 0.7, 0.35))
			if id == "grilled_corn":
				Models._mi(Models.cyl(0.025, 0.03, 0.16, 8), food_m, Vector3.ZERO, Vector3(0.3, 0, 0.2), g)
			elif id == "corn_bread":
				Models._mi(Models.cyl(0.06, 0.065, 0.02, 12), food_m, Vector3.ZERO, Vector3.ZERO, g)
			else:
				var fb := Models._mi(Models.sphere(0.045, 8, 5), food_m, Vector3.ZERO, Vector3.ZERO, g)
				fb.scale = Vector3(1.3, 0.8, 1.0)
		"veg_stew", "pumpkin_soup", "berry_mors":
			var wood2 := Tex.mat("planks", Color(0.6, 0.42, 0.26), false, 3.0)
			if id == "berry_mors":
				var glass := StandardMaterial3D.new()
				glass.albedo_color = Color(0.85, 0.2, 0.3, 0.75)
				glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				glass.roughness = 0.1
				Models._mi(Models.cyl(0.035, 0.03, 0.12, 10), glass, Vector3.ZERO, Vector3.ZERO, g)
				Models._mi(Models.cyl(0.012, 0.012, 0.03, 6), wood2, Vector3(0, 0.07, 0), Vector3.ZERO, g)
			else:
				Models._mi(Models.cyl(0.07, 0.045, 0.05, 12), wood2, Vector3.ZERO, Vector3.ZERO, g)
				Models._mi(Models.cyl(0.062, 0.062, 0.01, 12), Tex.color_mat(Color(0.65, 0.4, 0.18) if id == "veg_stew" else Color(0.95, 0.55, 0.15)), Vector3(0, 0.02, 0), Vector3.ZERO, g)
		_:
			g.free()
			return null
	return g

## Подсказка над прицелом
static func prompt(d: Dictionary) -> String:
	var n := 0
	var rp := 0
	var dead := 0
	for p in d.get("plants", []):
		if p != null:
			n += 1
			if bool(p.get("dead", false)):
				dead += 1
			elif ripe(p):
				rp += 1
	var t := "[E] Грядка — "
	if n == 0:
		t += "пусто, посадите семена"
	else:
		t += "растений %d/%d" % [n, CELLS]
		if rp > 0:
			t += ", созрело %d" % rp
		if dead > 0:
			t += ", засохло %d" % dead
	var w := float(d.get("w", 0.0))
	t += " · влажность %d%%" % roundi(w * 100.0)
	if w < 0.15 and n > 0:
		t += " — полейте!"
	if float(d.get("salt", 0.0)) > 0.25:
		t += " · соль!"
	return t
