class_name World
extends RefCounted
## Сборка мира: рельеф, монументы, растительность, интерактивные объекты

const VILLAGE_NAMES := ["Деревня Рыбаков", "Пальмовый Посёлок", "Лесной Хутор", "Степной Хутор"]
const CHUNK := 137.5

var root: Node3D
var seed_v: int
var rng := RandomNumberGenerator.new()
var terrain: Terrain
var water_mat: ShaderMaterial
var interactables: Array = []
var fires: Array = []
var beams: Array = []
var blinkers: Array = []
var lamps: Array = []        # OmniLight3D фонарей монументов (горят ночью)
var climbs: Array = []       # лестницы и сходни монументов: по ним лазают игроки и NPC (Monuments.ladder/stair)
var monuments: Array = []
var map_image: Image
var veg_body: StaticBody3D
var berry_mm: MultiMesh
var veg_counts := {}
var n_uid := 0
var uid_sig := 0       # отпечаток набора объектов мира: сохранение применяет их состояние, только если он совпал
var uid_sig_legacy := 0   # тот же отпечаток без находок 0.18 — совпадает с сохранениями 0.17
var harvest_sig := 0
## Отложенные ящики монументов (0.23), см. Monuments.crate
var late_spawns: Array = []
# ресурсы для добычи: деревья (из MultiMesh) и рудные глыбы
const HCELL := 8.0
var harvest_grid := {}       # Vector2i -> Array[Dictionary]
var harvest_all: Array = []
var depleted: Array = []
var chunk_mm := {}           # тип -> {ключ чанка: [MultiMesh, ...]}
var ore_meshes := {}
# восстановление ресурсов
const RESPAWN_CLEAR := 30.0  # деревья и глыбы не вырастают ближе этого к игроку
const SMALL_CLEAR := 18.0    # мелочь, кусты и сундуки — ближе этого
const REGEN_IDLE := 240.0    # недобитый ресурс восстанавливается, если его не трогать 4 минуты
var player_pos := Vector3(1e9, 0, 1e9)
var other_pos: Array = []    # позиции остальных игроков в сетевой игре (у хозяина)
# сетевая игра: хозяин отмечает изменённые объекты, Net рассылает их состояние клиентам
var net_track := false
var net_dirty: Array = []     # интерактивные объекты (словари)
var net_dirty_h := {}         # индекс ресурса в harvest_all -> true
var anims: Array = []        # тряска от удара, падение дерева, рост
var touched: Array = []      # частично добытые ресурсы
var events: Array = []       # {"t": "thud", "pos": Vector3} — main проигрывает звук и пыль
var stump_mesh: Mesh
var collect_meshes := {}
const COLLECT := {
	"stones": {"name": "Камни", "item": "stones", "amount": [35, 60], "respawn": 300.0},
	"wood": {"name": "Хворост", "item": "wood", "amount": [45, 75], "respawn": 300.0},
	"metal_ore": {"name": "Металлическая руда", "item": "metal_ore", "amount": [18, 30], "respawn": 450.0},
	"sulfur_ore": {"name": "Серная руда", "item": "sulfur_ore", "amount": [18, 30], "respawn": 450.0},
	"mushroom": {"name": "Грибы", "item": "mushroom", "amount": [1, 3], "respawn": 360.0},
	"coconut": {"name": "Кокос", "item": "coconut", "amount": [1, 2], "respawn": 480.0},
	# наполнение биомов (0.18): у каждого биома своя еда и находки
	"banana": {"name": "Гроздь бананов", "item": "banana", "amount": [3, 5], "respawn": 600.0},
	"cactus_fruit": {"name": "Плоды кактуса", "item": "cactus_fruit", "amount": [2, 3], "respawn": 540.0},
	"pine_nuts": {"name": "Кедровые шишки", "item": "pine_nuts", "amount": [2, 4], "respawn": 480.0},
	"herbs": {"name": "Целебные травы", "item": "herbs", "amount": [1, 2], "respawn": 420.0},
	"resin": {"name": "Потёки смолы", "item": "resin", "amount": [2, 4], "respawn": 420.0},
	"resin_drip": {"name": "Смола на стволе", "item": "resin", "amount": [1, 3], "respawn": 600.0},
	"driftwood": {"name": "Плавник", "item": "wood", "amount": [30, 50], "respawn": 360.0},
	# 0.28: нефтяной выход — чёрная лужа, где нефть сочится из земли (пустыня, пляжи, равнины)
	"oil_seep": {"name": "Нефтяной выход", "item": "crude_oil", "amount": [3, 6], "respawn": 300.0},
	# 0.31: дары моря — на дне у берега (Sea)
	"seaweed": {"name": "Водоросли", "item": "seaweed", "amount": [3, 5], "respawn": 360.0},
	"coral": {"name": "Коралл", "item": "coral", "amount": [1, 3], "respawn": 600.0},
	"pearl_clam": {"name": "Жемчужница", "item": "pearl", "amount": [1, 1], "respawn": 1500.0},
	# 0.33: пещеры (Caves)
	"glow_mushroom": {"name": "Светящиеся грибы", "item": "glow_mushroom", "amount": [2, 4], "respawn": 540.0},
	# 0.35: редкие находки в дальних залах и тупиках
	"fossil": {"name": "Окаменелость", "item": "fossil", "amount": [1, 1], "respawn": 2400.0},
	"metal_nugget": {"name": "Самородок", "item": "metal_nugget", "amount": [1, 2], "respawn": 1800.0},
}
## Находки, появившиеся в 0.18: в отпечатке мира старых сохранений их не было (uid_sig_legacy)
const COLLECT_018 := ["banana", "cactus_fruit", "pine_nuts", "herbs", "resin", "driftwood", "resin_drip"]
var n_uid_legacy := 0     # сколько объектов мира было до находок 0.18 (у них те же номера, что в 0.17)
## Островки (0.20): {x, z, r, baseY, name, idx}. Не монументы (список монументов старых сохранений не меняется)
var islets: Array = []
## Сюжет (0.20): точки, которые монументы отметили для вещей сюжета (журнал, передатчик, лампы, генератор)
var story_spots := {}
var seats: Array = []          # 0.25: места, где можно сесть (стулья, скамьи, кресла) — {type, pos, yaw, both, name}
var oil_spots: Array = []     # 0.28: нефтяные выходы (записи из interactables)
var caves: Array = []         # 0.33: пещеры и гроты {type: "cave"/"grotto", x, z, rot, a, b, name, …} (см. Caves)
var sunken: Array = []        # 0.31: затонувшие корабли {type: "sunken", x, z, r, baseY, name, idx}
var fish_schools: Array = []  # 0.31: стайки рыб над рифами (Sea.tick)
var sea_life := 0             # 0.34: сколько мелочи на дне (Sea.scatter_life)
var sea_life_chunks := 0
var kelp_forests: Array = []  # Vector3(x, дно, z)
var cave_rooms: Array = []    # 0.35: дальние залы и тупики пещер (как пещеры, но без своего входа: ход — из зала)
var n_uid_019 := 0        # сколько объектов мира было в 0.19: объекты островков и сюжета идут после них

func _init(parent: Node3D, s: int, tgen: int = Terrain.GEN) -> void:
	seed_v = s
	rng.seed = s
	seed(s)
	root = Node3D.new()
	root.name = "World"
	parent.add_child(root)
	var t0 := Time.get_ticks_msec()
	terrain = Terrain.new(s, tgen)
	print("  рельеф: %d мс" % (Time.get_ticks_msec() - t0))
	plan_monuments()
	print("  план монументов: %d мс" % (Time.get_ticks_msec() - t0))
	for m in monuments:
		terrain.flatten(m["x"], m["z"], m["r"], m["target"], m.get("blend", 14.0))
	terrain.build(root)
	print("  меш и коллизия рельефа: %d мс" % (Time.get_ticks_msec() - t0))
	water_mat = terrain.build_water(root)
	veg_body = StaticBody3D.new()
	veg_body.name = "Vegetation"
	veg_body.collision_layer = 1
	veg_body.collision_mask = 0
	for m in monuments:
		m["baseY"] = terrain.height(m["x"], m["z"])
		Monuments.new(self, m).build()
	print("  монументы: %d мс" % (Time.get_ticks_msec() - t0))
	scatter_vegetation()
	# тело растительности входит в мир уже со всеми коллизиями: так физика собирает их один раз, а не на каждый ствол
	root.add_child(veg_body)
	print("  растительность: %d мс" % (Time.get_ticks_msec() - t0))
	scatter_loose()
	scatter_resources()
	scatter_collectibles()
	scatter_biome_finds()
	map_image = terrain.build_map_image(512)
	print("  карта: %d мс" % (Time.get_ticks_msec() - t0))
	# стабильные номера объектов мира — по ним сохранение находит сундуки, кусты и подбираемое
	for i in interactables.size():
		interactables[i]["uid"] = i
	n_uid = interactables.size()
	uid_sig = _sig(interactables, "type")
	var legacy: Array = interactables.filter(func(e): return not COLLECT_018.has(String(e.get("kind", ""))))
	uid_sig_legacy = _sig(legacy, "type")
	n_uid_legacy = legacy.size()
	harvest_sig = _sig(harvest_all, "kind")
	# 0.20: островки и записки сюжета — после всех старых номеров (отпечатки мира те же, что в 0.19)
	n_uid_019 = interactables.size()
	scatter_islets()
	# 0.23: новые ящики монументов — тоже в конце (старым сохранениям номера прежних объектов не сбиваются)
	for ls in late_spawns:
		var lsa: Array = ls
		lsa[0].crate_at(lsa[1], lsa[2], lsa[3])
	late_spawns.clear()
	# 0.28: нефтяные выходы — тоже в самом конце и своим генератором случайных чисел
	scatter_oil()
	# 0.31: подводный мир — тоже в конце и своим генератором
	Sea.scatter(self)
	# 0.33: пещеры — тоже в конце и своим генератором
	Caves.scatter(self)
	# 0.34: живое дно — заросли, камни, ракушки, кораллы вдоль всех мелководий, ещё рифы и стайки рыб
	Sea.scatter_life(self)
	# 0.35: глубина пещер — вход, тайники, второй зал, алтарь и находки (после всех прежних объектов: их номера не сдвигаются)
	Caves.scatter_deep(self)
	for i in range(n_uid_019, interactables.size()):
		interactables[i]["uid"] = i
	n_uid = interactables.size()
	randomize()

## Островки: тайник, пальмы, плавник
func scatter_islets() -> void:
	var palm := _palm_meshes()
	var r2 := RandomNumberGenerator.new()
	r2.seed = seed_v * 17 + 3
	for i in terrain.islets.size():
		var e: Vector3 = terrain.islets[i]
		var x := e.x
		var z := e.y
		var m := {"type": "islet", "x": x, "z": z, "rot": r2.randf() * TAU, "baseY": h(x, z) - 0.05, "r": e.z, "idx": i}
		Monuments.new(self, m).build()
		m["name"] = String(m.get("name", "Островок"))
		islets.append(m)
		# пальмы по краю и плавник на берегу
		for k in 5:
			var a := r2.randf() * TAU
			var rr := r2.randf_range(0.35, 0.7) * e.z
			var px := x + cos(a) * rr
			var pz := z + sin(a) * rr
			var ph := h(px, pz)
			if ph < 1.2:
				continue
			var tf := Transform3D(Basis(Vector3.UP, r2.randf() * TAU).scaled(Vector3.ONE * r2.randf_range(0.85, 1.15)), Vector3(px, ph - 0.1, pz))
			for mesh in palm:
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				mi.transform = tf
				mi.visibility_range_end = 900.0
				root.add_child(mi)
			_add_collider(px, pz, 0.28, ph - 0.5, ph + 6.0)
		for k2 in 2:
			var a2 := r2.randf() * TAU
			var rr2 := e.z * 0.8
			add_collect("driftwood", x + cos(a2) * rr2, z + sin(a2) * rr2)

## Ближайший островок в радиусе r ({} — нет)
func islet_near(p: Vector3, r: float) -> Dictionary:
	for m in islets:
		if Vector2(float(m["x"]) - p.x, float(m["z"]) - p.z).length() < r + float(m["r"]):
			return m
	return {}

static func _sig(arr: Array, key: String) -> int:
	var parts := PackedStringArray()
	for e in arr:
		var p: Vector3 = e.get("pos", Vector3.ZERO)
		var k := String(e.get(key, ""))
		if k == "cactus":
			k = "tree"    # до 0.18.1 кактус считался деревом — отпечаток ресурсов прежний, срубленное в сохранениях на месте
		parts.append("%s:%d:%d" % [k, roundi(p.x), roundi(p.z)])
	return hash("|".join(parts))

func h(x: float, z: float) -> float:
	return terrain.height(x, z)

func flatness(x: float, z: float, r: float) -> float:
	var h0 := h(x, z)
	var m := 0.0
	for a in 8:
		for rr in [r * 0.5, r]:
			m = maxf(m, absf(h(x + cos(a * 0.785) * rr, z + sin(a * 0.785) * rr) - h0))
	return m

func _far(x: float, z: float, r: float, gap: float) -> bool:
	for m in monuments:
		if Vector2(m["x"] - x, m["z"] - z).length() <= float(m["r"]) + r + gap:
			return false
	return true

func _dist_to(m: Dictionary, x: float, z: float) -> float:
	return Vector2(float(m["x"]) - x, float(m["z"]) - z).length()

## cond: (x, z, h, d, relax) -> bool ; score: (x, z, h) -> float
func _place(type: String, r: float, cond: Callable, opts: Dictionary = {}) -> Dictionary:
	var R := Terrain.ISLAND_RADIUS
	var best := {}
	var best_score := -INF
	var tries: int = opts.get("tries", 2500)
	for t in tries:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * R
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := h(x, z)
		var relax := 2.0 if t > 1800 else 1.0
		if not cond.call(x, z, hh, d, relax):
			continue
		if not _far(x, z, r, float(opts.get("gap", 50.0)) / relax):
			continue
		if opts.has("flat") and flatness(x, z, r) > float(opts["flat"]) * relax:
			continue
		if not opts.has("score"):
			best = {"x": x, "z": z, "h": hh}
			break
		var sc: float = (opts["score"] as Callable).call(x, z, hh)
		if sc > best_score:
			best_score = sc
			best = {"x": x, "z": z, "h": hh}
	if best.is_empty():
		push_warning("Не удалось разместить " + type)
		return {}
	var rot: float = (opts["rot"] as Callable).call(best["x"], best["z"]) if opts.has("rot") else rng.randf() * TAU
	var m := {"type": type, "r": r, "x": best["x"], "z": best["z"], "rot": rot, "target": maxf(float(opts.get("min_h", 1.8)), best["h"]), "name": type}
	if opts.has("target"):
		m["target"] = opts["target"]
	if opts.has("extra"):
		m.merge(opts["extra"], true)
	monuments.append(m)
	return m

func plan_monuments() -> void:
	var R := Terrain.ISLAND_RADIUS
	var inland := func(x: float, z: float) -> float: return atan2(-x, -z)
	_place("wreck", 18, func(x, z, hh, d, rl): return hh > 0.4 and hh < 1.6 and d > R * 0.55, {"target": 0.45, "rot": inland, "gap": 0.0})
	if monuments.is_empty():
		# запасной вариант — у любого берега
		_place("wreck", 18, func(x, z, hh, d, rl): return hh > 0.2 and hh < 3.0, {"target": 0.45, "rot": inland, "gap": 0.0})
	var wreck: Dictionary = monuments[0]
	var wx: float = wreck["x"]
	var wz: float = wreck["z"]
	# деревня рыбаков — на берегу: в сторону от центра острова через 40–60 м уже море
	var outward := func(x: float, z: float) -> float: return atan2(x, z)
	var T := terrain
	var fish_cond := func(x: float, z: float, hh: float, d: float, rl: float) -> bool:
		if hh < 1.3 or hh > 6.5 * rl or d < R * 0.4:
			return false
		var fb := T.biome_dom(x, z)
		if fb == Terrain.B_SNOW or fb == Terrain.B_MOUNT:
			return false
		var dw := Vector2(x - wx, z - wz).length()
		if dw < 110.0 / rl:
			return false
		var dir := Vector2(x, z).normalized()
		return h(x + dir.x * 44.0, z + dir.y * 44.0) < -0.8 and h(x + dir.x * 62.0, z + dir.y * 62.0) < -1.2 \
			and h(x + dir.x * 30.0, z + dir.y * 30.0) < 2.5 and h(x - dir.x * 22.0, z - dir.y * 22.0) > 1.0 \
			and h(x + dir.y * 22.0, z - dir.x * 22.0) > 0.6 and h(x - dir.y * 22.0, z + dir.x * 22.0) > 0.6
	var shore_score := func(x: float, z: float, hh: float) -> float:
		var dir := Vector2(x, z).normalized()
		return -absf(h(x + dir.x * 36.0, z + dir.y * 36.0) + 0.3) - absf(hh - 2.5) * 0.5 + rng.randf() * 0.5
	var n0 := monuments.size()
	_place("village", 26, fish_cond, {"flat": 4.0, "rot": outward, "min_h": 2.0, "tries": 4000, "score": shore_score, "gap": 40.0,
		"extra": {"villageName": VILLAGE_NAMES[0], "fishing": true, "clear": 40.0}})
	if monuments.size() == n0:
		var v1_cond := func(x: float, z: float, hh: float, d: float, rl: float) -> bool:
			var dw := Vector2(x - wx, z - wz).length()
			return hh > 3.0 and hh < 16.0 * rl and d < R * 0.75 and dw > 140.0 / rl and dw < 330.0 * rl
		_place("village", 26, v1_cond, {"flat": 5.0, "extra": {"villageName": VILLAGE_NAMES[0]}})
	# посёлки — в зелёных биомах: пальмовый в джунглях, хутор в лесу или на равнинах
	var green := func(b: int) -> bool: return b == Terrain.B_JUNGLE or b == Terrain.B_FOREST or b == Terrain.B_PLAINS
	_place("village", 26, func(x, z, hh, d, rl): return hh > 3 and hh < 18 * rl and d < R * 0.9 and (T.biome_dom(x, z) == Terrain.B_JUNGLE or (rl > 1.0 and green.call(T.biome_dom(x, z)))),
		{"flat": 5.0, "gap": 220.0, "extra": {"villageName": VILLAGE_NAMES[1]}})
	var n3 := monuments.size()
	_place("village", 26, func(x, z, hh, d, rl): return hh > 3 and hh < 20 * rl and d < R * 0.9 and (T.biome_dom(x, z) == Terrain.B_FOREST or T.biome_dom(x, z) == Terrain.B_PLAINS or (rl > 1.0 and green.call(T.biome_dom(x, z)))),
		{"flat": 5.0, "gap": 220.0, "extra": {"villageName": VILLAGE_NAMES[2]}})
	if monuments.size() > n3 and T.biome_dom(monuments[n3]["x"], monuments[n3]["z"]) == Terrain.B_PLAINS:
		monuments[n3]["villageName"] = VILLAGE_NAMES[3]
	var anchors := monuments.duplicate()
	var far_score := func(x: float, z: float, hh: float) -> float:
		var mn := INF
		for a in anchors:
			mn = minf(mn, Vector2(float(a["x"]) - x, float(a["z"]) - z).length())
		return mn
	_place("bandit_base", 30, func(x, z, hh, d, rl): return hh > 3 and hh < 26 and d < R * 0.8, {"flat": 7.0, "tries": 1500, "gap": 60.0, "score": far_score})
	_place("lighthouse", 14, func(x, z, hh, d, rl): return hh > 1.5 and hh < 9 and d > R * 0.5, {"flat": 6.0, "gap": 80.0, "rot": inland})
	_place("radio", 18, func(x, z, hh, d, rl): return hh > 8, {"flat": 7.0, "gap": 80.0, "tries": 400, "score": func(x, z, hh): return hh - rng.randf() * 10.0})
	_place("military", 20, func(x, z, hh, d, rl): return hh > 3 and hh < 25, {"flat": 6.0, "gap": 70.0})
	_place("ruins", 20, func(x, z, hh, d, rl): return hh > 2.5 and hh < 25, {"flat": 6.0, "gap": 70.0})
	_place("plane", 18, func(x, z, hh, d, rl): return hh > 2.5 and hh < 25, {"flat": 6.0, "gap": 70.0})
	# большой остров: вторые руины — в пустыне, второй самолёт — в снегах
	_place("ruins", 20, func(x, z, hh, d, rl): return hh > 2.5 and hh < 25 and (T.biome_dom(x, z) == Terrain.B_DESERT or rl > 1.0), {"flat": 6.0, "gap": 120.0,
		"extra": {"title": "Руины в песках"}})
	_place("plane", 18, func(x, z, hh, d, rl): return hh > 2.5 and hh < 32 and (T.biome_dom(x, z) == Terrain.B_SNOW or rl > 1.0), {"flat": 6.0, "gap": 120.0,
		"extra": {"title": "Самолёт во льдах"}})
	for m in monuments:
		if m["type"] == "radio":
			m["target"] = h(m["x"], m["z"])

## Быстрая проверка при расстановке растительности: насколько точка дальше границы ближайшего монумента (м).
## Массивы собираются один раз после планирования монументов
var _mx := PackedFloat32Array()
var _mz := PackedFloat32Array()
var _mr := PackedFloat32Array()
func _mon_gap(x: float, z: float) -> float:
	if _mx.size() != monuments.size():
		_mx.clear()
		_mz.clear()
		_mr.clear()
		for m in monuments:
			_mx.append(float(m["x"]))
			_mz.append(float(m["z"]))
			_mr.append(float(m.get("clear", m["r"])))
	var g := INF
	for i in _mx.size():
		var dx := _mx[i] - x
		var dz := _mz[i] - z
		g = minf(g, sqrt(dx * dx + dz * dz) - _mr[i])
	return g

func near_monument(x: float, z: float, pad: float = 0.0) -> Dictionary:
	for m in monuments:
		if _dist_to(m, x, z) < float(m.get("clear", m["r"])) + pad:
			return m
	return {}

func monuments_of(type: String) -> Array:
	return monuments.filter(func(m): return m["type"] == type)

# ---------------- Растительность ----------------
func _palm_meshes() -> Array:
	var bark := Tex.mat("bark", Color.WHITE, false, 1.0)
	var parts := []
	var cx := 0.0
	var cy := 0.0
	for i in 6:
		var c := Models.cyl(0.18 - i * 0.012, 0.24 - i * 0.012, 1.25, 7)
		parts.append([c, Transform3D(Basis.from_euler(Vector3(0, 0, -0.05 - i * 0.03)), Vector3(cx, cy + 0.62, 0)), bark])
		cy += 1.2
		cx += 0.08 + i * 0.05
	var top := Vector3(cx, cy, 0)
	var nut := Tex.mat("bark", Color(0.5, 0.35, 0.2), false, 1.0)
	for i in 4:
		parts.append([Models.sphere(0.16, 6, 4), Transform3D(Basis.IDENTITY, Vector3(cx + cos(i * 1.6) * 0.22, cy - 0.15, sin(i * 1.6) * 0.22)), nut])
	var trunk := Models.merge(parts)
	# листья — изогнутые полосы
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var yaw := i / 8.0 * TAU + (i % 2) * 0.2
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI / 2.0 + 0.35)
		var segs := 6
		for sgi in segs:
			var y0 := 3.6 * sgi / segs
			var y1 := 3.6 * (sgi + 1) / segs
			var p := [Vector3(-0.6, y0, -y0 * y0 * 0.12), Vector3(0.6, y0, -y0 * y0 * 0.12), Vector3(-0.6, y1, -y1 * y1 * 0.12), Vector3(0.6, y1, -y1 * y1 * 0.12)]
			var uv := [Vector2(0, float(sgi) / segs), Vector2(1, float(sgi) / segs), Vector2(0, float(sgi + 1) / segs), Vector2(1, float(sgi + 1) / segs)]
			var nrm := (b * Vector3(0, 0.3, 1)).normalized()
			for k in [0, 1, 2, 1, 3, 2]:
				st.set_normal(nrm)
				st.set_uv(uv[k])
				st.add_vertex(b * p[k] + top)
	var leaves := st.commit()
	leaves.surface_set_material(0, Tex.mat("palmleaf", Color.WHITE, false, 1.0, {"alpha_scissor": true}))
	return [trunk, leaves]

func _tree_mesh() -> ArrayMesh:
	var bark := Tex.mat("bark", Color.WHITE, false, 1.0)
	var leaf := Tex.mat("leaves", Color.WHITE, true, 0.6)
	var parts := [[Models.cyl(0.22, 0.35, 4.0, 7), Transform3D(Basis.IDENTITY, Vector3(0, 2, 0)), bark]]
	var blobs := [Vector4(0, 4.6, 0, 2.0), Vector4(1.1, 4.0, 0.4, 1.4), Vector4(-0.9, 4.2, -0.6, 1.5), Vector4(0.2, 5.6, -0.3, 1.3)]
	for i in blobs.size():
		var bl: Vector4 = blobs[i]
		var sm := Models.deformed(Models.sphere(1.0, 10, 6), 0.25, 100 + i, Vector3(1, 0.8, 1))
		parts.append([sm, Transform3D(Basis.IDENTITY.scaled(Vector3(bl.w, bl.w, bl.w)), Vector3(bl.x, bl.y, bl.z)), leaf])
	return Models.merge(parts)

func _pine_mesh(snow: bool = false) -> ArrayMesh:
	var bark := Tex.mat("bark", Color.WHITE, false, 1.0)
	var leaf := Tex.mat("leaves", Color(0.5, 0.66, 0.6) if snow else Color(0.65, 0.8, 0.6), true, 0.6)
	var white := Tex.color_mat(Color(0.94, 0.96, 1.0), {"roughness": 0.85})
	var parts := [[Models.cyl(0.15, 0.25, 2.5, 6), Transform3D(Basis.IDENTITY, Vector3(0, 1.25, 0)), bark]]
	for i in 3:
		var rr := 2.2 - i * 0.55
		var y := 2.4 + i * 1.6
		parts.append([Models.cyl(0.0, rr, 2.6, 8), Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), leaf])
		if snow:
			# снежные шапки на ярусах
			parts.append([Models.cyl(0.0, rr * 0.46, 1.1, 8), Transform3D(Basis.IDENTITY, Vector3(0, y + 0.78, 0)), white])
	return Models.merge(parts)

## Дерево джунглей: высокий ствол с корнями-подпорками и широкая плоская крона
func _jungle_tree_mesh() -> ArrayMesh:
	var bark := Tex.mat("bark", Color(0.85, 0.8, 0.7), false, 1.0)
	var leaf := Tex.mat("leaves", Color(0.6, 0.85, 0.5), true, 0.6)
	var parts := [[Models.cyl(0.26, 0.42, 7.6, 8), Transform3D(Basis.IDENTITY, Vector3(0, 3.8, 0)), bark]]
	for i in 4:
		var a := i * TAU / 4.0 + 0.4
		var b := Basis(Vector3.UP, a) * Basis(Vector3.FORWARD, 0.5)
		parts.append([Models.box(Vector3(0.12, 1.6, 0.9)), Transform3D(b, Vector3(cos(a) * 0.45, 0.6, -sin(a) * 0.45)), bark])
	var blobs := [Vector4(0, 8.2, 0, 2.6), Vector4(1.8, 7.6, 0.6, 1.9), Vector4(-1.6, 7.8, -0.9, 2.0), Vector4(0.4, 7.4, 1.8, 1.8), Vector4(-0.5, 7.5, -1.9, 1.7)]
	for i in blobs.size():
		var bl: Vector4 = blobs[i]
		var sm := Models.deformed(Models.sphere(1.0, 10, 6), 0.25, 300 + i, Vector3(1, 0.55, 1))
		parts.append([sm, Transform3D(Basis.IDENTITY.scaled(Vector3(bl.w, bl.w, bl.w)), Vector3(bl.x, bl.y, bl.z)), leaf])
	return Models.merge(parts)

## Кактус: колонна с двумя «руками»
func _cactus_mesh() -> ArrayMesh:
	# кожица кактуса (рёбра с колючками) — текстура обходит цилиндр один раз по кругу, по высоте повторяется,
	# чтобы колючки не растянулись: ствол 3.2 м — 2 раза, «руки» — по своей длине
	var green := Tex.mat("cactus", Color.WHITE, false, 1.0, {"roughness": 0.8})
	var trunk_m := green.duplicate() as StandardMaterial3D
	trunk_m.uv1_scale = Vector3(1.0, 2.2, 1.0)
	var arm_m := green.duplicate() as StandardMaterial3D
	arm_m.uv1_scale = Vector3(1.0, 0.8, 1.0)
	var parts := [[Models.cyl(0.26, 0.3, 3.2, 10), Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)), trunk_m],
		[Models.sphere(0.26, 10, 6), Transform3D(Basis.IDENTITY, Vector3(0, 3.2, 0)), green]]
	for side in [[1.0, 1.3, 1.0], [-1.0, 1.9, 0.75]]:
		var sx: float = side[0]
		var y: float = side[1]
		var up: float = side[2]
		parts.append([Models.cyl(0.13, 0.15, 0.7, 8), Transform3D(Basis(Vector3.FORWARD, PI / 2.0), Vector3(sx * 0.5, y, 0)), arm_m])
		parts.append([Models.cyl(0.13, 0.14, up, 8), Transform3D(Basis.IDENTITY, Vector3(sx * 0.82, y + up / 2.0, 0)), arm_m])
		parts.append([Models.sphere(0.13, 8, 5), Transform3D(Basis.IDENTITY, Vector3(sx * 0.82, y + up, 0)), green])
	return Models.merge(parts)

func _grass_mesh(base: Color = Color(0.2, 0.34, 0.1), tip: Color = Color(0.5, 0.68, 0.26)) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := i * 1.26
		var r := 0.12
		var hh := 0.35 + (i % 3) * 0.12
		var x := cos(a) * r
		var z := sin(a) * r
		var shade := float(i % 2)
		for v in [[Vector3(x - 0.04, 0, z), 0.0], [Vector3(x + 0.04, 0, z), 0.0], [Vector3(x * 2.5, hh, z * 2.5), 1.0]]:
			st.set_color(Color(shade, 0, 0))
			st.set_uv(Vector2(0.5, v[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	var m := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/grass.gdshader")
	mat.set_shader_parameter("base_color", base)
	mat.set_shader_parameter("tip_color", tip)
	m.surface_set_material(0, mat)
	return m

func _add_collider(x: float, z: float, r: float, y0: float, y1: float) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = y1 - y0
	cs.shape = sh
	cs.position = Vector3(x, (y0 + y1) / 2.0, z)
	veg_body.add_child(cs)
	return cs

func _chunk_key(x: float, z: float, size: float) -> Vector2i:
	return Vector2i(floori((x + Terrain.WORLD_SIZE / 2.0) / size), floori((z + Terrain.WORLD_SIZE / 2.0) / size))

func _emit_multimesh(mesh: Mesh, xforms: Array, vis_end: float, shadow: bool, nm: String) -> MultiMesh:
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 10.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if vis_end < 200.0 else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	return mm

## Деревья, добываемые топором: тип -> [запас древесины, радиус ствола, высота коллизии]
const TREE_KINDS := {"palm": [220, 0.3, 8.0], "tree": [320, 0.35, 9.0], "pine": [300, 0.3, 8.0],
	"jtree": [420, 0.45, 12.0], "spine": [300, 0.3, 8.0], "cactus": [90, 0.32, 4.0]}
const GRASS_KINDS := ["grass", "grass_lush", "grass_dry", "grass_sand"]

## Растительность по биомам: пальмы на пляжах, густые джунгли, лиственный лес, луга на равнинах,
## ели и камни в горах, кактусы в пустыне, заснеженные ели в снегах
func scatter_vegetation() -> void:
	var R := Terrain.ISLAND_RADIUS
	var T := terrain
	var palm := _palm_meshes()
	var meshes := {
		"palm_t": palm[0], "palm_l": palm[1], "tree": _tree_mesh(), "pine": _pine_mesh(), "jtree": _jungle_tree_mesh(),
		"spine": _pine_mesh(true), "cactus": _cactus_mesh(),
		"rock": Models.deformed(Models.sphere(1.0, 10, 6), 0.3, seed_v, Vector3(1, 0.7, 1)),
		"bush": Models.deformed(Models.sphere(0.8, 9, 6), 0.25, seed_v + 5, Vector3(1, 0.7, 1)),
		"dbush": Models.deformed(Models.sphere(0.6, 8, 5), 0.35, seed_v + 9, Vector3(1, 0.6, 1)),
		"grass": _grass_mesh(),
		"grass_lush": _grass_mesh(Color(0.1, 0.26, 0.06), Color(0.3, 0.56, 0.16)),
		"grass_dry": _grass_mesh(Color(0.3, 0.37, 0.12), Color(0.66, 0.7, 0.3)),
		"grass_sand": _grass_mesh(Color(0.42, 0.38, 0.2), Color(0.8, 0.7, 0.44)),
	}
	(meshes["rock"] as ArrayMesh).surface_set_material(0, Tex.mat("rock", Color.WHITE, true, 0.5))
	(meshes["bush"] as ArrayMesh).surface_set_material(0, Tex.mat("leaves", Color(0.6, 0.75, 0.45), true, 0.8))
	(meshes["dbush"] as ArrayMesh).surface_set_material(0, Tex.mat("leaves", Color(0.72, 0.56, 0.34), true, 0.8))
	var chunks := {}   # type -> {Vector2i: Array[Transform3D]}
	for k in ["rock", "bush", "dbush"] + TREE_KINDS.keys() + GRASS_KINDS:
		chunks[k] = {}
	var add := func(type: String, t: Transform3D, size: float) -> int:
		var key := _chunk_key(t.origin.x, t.origin.z, size)
		var d: Dictionary = chunks[type]
		if not d.has(key):
			d[key] = []
		d[key].append(t)
		return d[key].size() - 1
	var counts := {"rock": 0, "bush": 0, "dbush": 0, "berry": 0, "grass": 0}
	for k in TREE_KINDS:
		counts[k] = 0
	var berry_xf := []
	var limits := {"palm": 700, "tree": 1300, "pine": 600, "jtree": 900, "spine": 650, "cactus": 300,
		"rock": 750, "bush": 1500, "dbush": 300, "berry": 320, "grass": 70000}
	var plant_tree := func(type: String, x: float, z: float, hh: float, s: float, sy: float) -> void:
		var tf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * sy, s)), Vector3(x, hh - (0.1 if type == "palm" else 0.2), z))
		var idx: int = add.call(type, tf, 275.0)
		counts[type] += 1
		var tk: Array = TREE_KINDS[type]
		_add_tree(type, tf, idx, _add_collider(x, z, float(tk[1]) * s, hh - 1.0, hh + float(tk[2]) * sy), int(tk[0]))
	for t in 120000:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * R * 1.12
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := T.height(x, z)
		if hh < 0.4:
			continue
		var sl := T.slope(x, z)
		var b := T.biome(x, z)
		var r := rng.randf()
		var gap := _mon_gap(x, z)
		var free5 := gap >= 5.0
		var grass_kind := "grass"
		var grass_n := 3
		if b == Terrain.B_BEACH:
			grass_n = 0
			if hh > 0.9 and r < 0.08 and counts["palm"] < limits["palm"] and free5 and T.biome_dom(x, z) != Terrain.B_SNOW:
				plant_tree.call("palm", x, z, hh, rng.randf_range(0.8, 1.25), 1.0)
				if rng.randf() < 0.25:
					add_collect("coconut", x + rng.randf_range(-1.5, 1.5), z + rng.randf_range(-1.5, 1.5))
				continue
		elif b == Terrain.B_JUNGLE:
			grass_kind = "grass_lush"
			if sl < 0.4 and free5:
				if r < 0.05 and counts["palm"] < limits["palm"]:
					plant_tree.call("palm", x, z, hh, rng.randf_range(0.9, 1.35), 1.0)
					if rng.randf() < 0.3:
						add_collect("coconut", x + rng.randf_range(-1.5, 1.5), z + rng.randf_range(-1.5, 1.5))
					continue
				if r < 0.2 and counts["jtree"] < limits["jtree"]:
					plant_tree.call("jtree", x, z, hh, rng.randf_range(0.8, 1.3), rng.randf_range(0.9, 1.2))
					continue
		elif b == Terrain.B_FOREST:
			if sl < 0.35 and free5:
				if r < 0.06 + T.forest(x, z) * 0.3 and counts["tree"] < limits["tree"]:
					plant_tree.call("tree", x, z, hh, rng.randf_range(0.75, 1.35), rng.randf_range(0.85, 1.2))
					continue
				if hh > 16.0 and r < 0.4 and counts["pine"] < limits["pine"]:
					plant_tree.call("pine", x, z, hh, rng.randf_range(0.8, 1.4), 1.0)
					continue
		elif b == Terrain.B_PLAINS:
			grass_kind = "grass_dry"
			grass_n = 5
			if sl < 0.35 and free5 and r < 0.012 and counts["tree"] < limits["tree"]:
				plant_tree.call("tree", x, z, hh, rng.randf_range(0.9, 1.5), rng.randf_range(0.85, 1.1))
				continue
		elif b == Terrain.B_MOUNT:
			grass_n = 2 if hh < 22.0 else 0
			if hh < 48.0 and sl < 0.45 and r < 0.07 and counts["pine"] < limits["pine"] and gap >= 4.0:
				plant_tree.call("pine" if hh < 40.0 else "spine", x, z, hh, rng.randf_range(0.7, 1.3), 1.0)
				continue
		elif b == Terrain.B_DESERT:
			grass_kind = "grass_sand"
			grass_n = 1 if rng.randf() < 0.25 else 0
			if sl < 0.3 and free5 and r < 0.035 and counts["cactus"] < limits["cactus"]:
				plant_tree.call("cactus", x, z, hh, rng.randf_range(0.7, 1.3), rng.randf_range(0.8, 1.25))
				continue
			if r < 0.06 and counts["dbush"] < limits["dbush"] and gap >= 2.0:
				var s := rng.randf_range(0.5, 1.1)
				add.call("dbush", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, hh + 0.2 * s, z)), 275.0)
				counts["dbush"] += 1
				continue
		elif b == Terrain.B_SNOW:
			grass_n = 0
			if sl < 0.5 and free5 and r < 0.1 and counts["spine"] < limits["spine"]:
				plant_tree.call("spine", x, z, hh, rng.randf_range(0.75, 1.4), 1.0)
				continue
		# камни — везде, больше на склонах и в горах
		var rock_p := 0.02 + sl * 0.1 + (0.04 if b == Terrain.B_MOUNT or b == Terrain.B_SNOW else 0.0)
		if counts["rock"] < limits["rock"] and rng.randf() < rock_p and gap >= 3.0:
			var s := rng.randf_range(0.4, 2.2)
			var bb := Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)).scaled(Vector3(s * rng.randf_range(0.8, 1.4), s, s * rng.randf_range(0.8, 1.4)))
			add.call("rock", Transform3D(bb, Vector3(x, hh - s * 0.2, z)), 275.0)
			counts["rock"] += 1
			if s > 0.7:
				_add_collider(x, z, s * 0.8, hh - 1.0, hh + s * 0.5)
		# кусты (часть с ягодами) — в зелёных биомах
		elif hh > 2.5 and (b == Terrain.B_JUNGLE or b == Terrain.B_FOREST or b == Terrain.B_PLAINS) and counts["bush"] < limits["bush"] \
				and rng.randf() < (0.12 if b == Terrain.B_JUNGLE else 0.06) and gap >= 2.0:
			var s := rng.randf_range(0.6, 1.3)
			var tf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, hh + 0.35 * s, z))
			add.call("bush", tf, 275.0)
			counts["bush"] += 1
			if counts["berry"] < limits["berry"] and rng.randf() < (0.3 if b == Terrain.B_JUNGLE else 0.22):
				var bt := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, hh - 0.1, z))
				interactables.append({"type": "bush", "index": berry_xf.size(), "xf": bt, "pos": Vector3(x, hh + 0.5, z), "has": true, "timer": 0.0, "name": "Ягодный куст"})
				berry_xf.append(bt)
				counts["berry"] += 1
		if grass_n > 0 and hh > 2.6 and sl < 0.3 and counts["grass"] < limits["grass"] and gap >= 0.0:
			for k in grass_n:
				var gx := x + rng.randf_range(-3, 3)
				var gz := z + rng.randf_range(-3, 3)
				var gh := T.height(gx, gz)
				if gh < 2.6:
					continue
				var s := rng.randf_range(0.7, 1.5) * (1.25 if grass_kind == "grass_lush" else 1.0)
				add.call(grass_kind, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(gx, gh - 0.02, gz)), CHUNK)
				counts["grass"] += 1
	chunk_mm = {}
	for type in TREE_KINDS:
		chunk_mm[type] = {}
		for key in chunks[type]:
			if type == "palm":
				chunk_mm[type][key] = [_emit_multimesh(meshes["palm_t"], chunks[type][key], 900.0, true, "PalmT"),
					_emit_multimesh(meshes["palm_l"], chunks[type][key], 900.0, true, "PalmL")]
			else:
				chunk_mm[type][key] = [_emit_multimesh(meshes[type], chunks[type][key], 900.0, true, str(type).capitalize())]
	for key in chunks["rock"]:
		_emit_multimesh(meshes["rock"], chunks["rock"][key], 500.0, true, "Rocks")
	for type in ["bush", "dbush"]:
		for key in chunks[type]:
			_emit_multimesh(meshes[type], chunks[type][key], 260.0, true, "Bushes")
	for type in GRASS_KINDS:
		for key in chunks[type]:
			_emit_multimesh(meshes[type], chunks[type][key], 85.0, false, "Grass")
	# ягоды — общий MultiMesh, сорванные прячутся
	var parts := []
	var berry_m := Tex.color_mat(Color(0.82, 0.09, 0.16), {"emission": Color(0.2, 0, 0), "roughness": 0.4})
	for i in 9:
		parts.append([Models.sphere(0.07, 6, 4), Transform3D(Basis.IDENTITY, Vector3(cos(i * 2.4) * 0.6, 0.55 + sin(i * 1.7) * 0.25, sin(i * 2.4) * 0.6)), berry_m])
	berry_mm = MultiMesh.new()
	berry_mm.transform_format = MultiMesh.TRANSFORM_3D
	berry_mm.mesh = Models.merge(parts)
	berry_mm.instance_count = berry_xf.size()
	for i in berry_xf.size():
		berry_mm.set_instance_transform(i, berry_xf[i])
	var bmi := MultiMeshInstance3D.new()
	bmi.multimesh = berry_mm
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bmi)
	veg_counts = counts

# ---------------- добыча ресурсов ----------------
func _grid_add(e: Dictionary) -> void:
	var p: Vector3 = e["pos"]
	var key := Vector2i(floori(p.x / HCELL), floori(p.z / HCELL))
	if not harvest_grid.has(key):
		harvest_grid[key] = []
	harvest_grid[key].append(e)
	e["hi"] = harvest_all.size()
	harvest_all.append(e)

func _add_tree(type: String, tf: Transform3D, idx: int, cs: CollisionShape3D, amount: int) -> void:
	var s := tf.basis.get_scale().x
	if type == "cactus":
		# кактус (0.18.1) — не дерево: не рубится и не падает, на нём растут плоды (см. scatter_biome_finds).
		# Запись в списке ресурсов остаётся пустой (left = max = 0), чтобы номера остальных ресурсов не сдвинулись
		_grid_add({"kind": "cactus", "type": type, "pos": tf.origin, "r": 0.32 * s + 0.1, "left": 0, "max": 0,
			"key": _chunk_key(tf.origin.x, tf.origin.z, 275.0), "idx": idx, "xf": tf, "cs": cs, "timer": 0.0})
		return
	_grid_add({"kind": "tree", "type": type, "pos": tf.origin, "r": 0.45 * s + 0.2, "left": int(amount * s), "max": int(amount * s),
		"key": _chunk_key(tf.origin.x, tf.origin.z, 275.0), "idx": idx, "xf": tf, "cs": cs, "timer": 0.0})

## Ближайший ресурс к точке удара (по горизонтали)
func harvest_near(p: Vector3, extra: float = 0.6) -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	var cx := floori(p.x / HCELL)
	var cz := floori(p.z / HCELL)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for e in harvest_grid.get(Vector2i(cx + dx, cz + dz), []):
				if int(e["left"]) <= 0:
					continue
				var ep: Vector3 = e["pos"]
				var d := Vector2(ep.x - p.x, ep.z - p.z).length() - float(e["r"])
				if d < extra and d < bd and p.y > ep.y - 1.5 and p.y < ep.y + 10.0:
					bd = d
					best = e
	return best

## Кактус рядом с точкой (по горизонтали): {} — нет
func cactus_near(p: Vector3, extra: float = 0.5) -> Dictionary:
	var cx := floori(p.x / HCELL)
	var cz := floori(p.z / HCELL)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for e in harvest_grid.get(Vector2i(cx + dx, cz + dz), []):
				if String(e["kind"]) != "cactus":
					continue
				var ep: Vector3 = e["pos"]
				if Vector2(ep.x - p.x, ep.z - p.z).length() - float(e["r"]) < extra and p.y > ep.y - 1.0 and p.y < ep.y + 5.0:
					return e
	return {}

## Удар инструментом по ресурсу: возвращает {id: количество}.
## from — откуда бьют (дерево падает от игрока)
func hit_harvest(e: Dictionary, gather: Dictionary, from: Vector3 = Vector3.INF) -> Dictionary:
	var out := {}
	var is_tree: bool = e["kind"] == "tree"
	var a := mini(int(gather.get("wood" if is_tree else "ore", 0)), int(e["left"]))
	if a <= 0:
		return out
	e["left"] = int(e["left"]) - a
	var last := int(e["left"]) <= 0
	# бонус за последний удар
	if last:
		a += maxi(1, int(e["max"]) / 8)
	if is_tree:
		out["wood"] = a
		# хвойные иногда «плачут» смолой (0.18)
		var tt := String(e.get("type", ""))
		if (tt == "pine" or tt == "spine") and randf() < 0.15:
			out["resin"] = 1
	else:
		match String(e["ore"]):
			"stone":
				out["stones"] = a
			"metal":
				out["metal_ore"] = a
				out["stones"] = maxi(1, a / 2)
			"sulfur":
				out["sulfur_ore"] = a
				out["stones"] = maxi(1, a / 3)
			"crystal":
				# 0.33: хрусталь в пещерах — по кристаллу на каждые 12 единиц удара
				out["crystal"] = maxi(1, a / 12)
				out["stones"] = maxi(1, a / 3)
		# глыба уменьшается по мере добычи
		(e["mesh"] as Node3D).scale = Vector3.ONE * _ore_k(e) * float(e["s"])
	e["idle"] = 0.0
	e["from"] = from
	mark_h(e)
	if last:
		touched.erase(e)
		_deplete(e, true, from)
	else:
		if not touched.has(e):
			touched.append(e)
		var ax := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		_play(e, "shake", ax)
	return out

func _ore_k(e: Dictionary) -> float:
	return 0.45 + 0.55 * float(e["left"]) / float(e["max"])

## Трансформ дерева во всех MultiMesh его чанка
func _tree_set(e: Dictionary, tf: Transform3D) -> void:
	var lists: Dictionary = chunk_mm.get(e["type"], {})
	for mm in lists.get(e["key"], []):
		if mm != null:
			(mm as MultiMesh).set_instance_transform(int(e["idx"]), tf)

func _tree_hidden(e: Dictionary) -> Transform3D:
	var tf: Transform3D = e["xf"]
	return Transform3D(Basis.IDENTITY.scaled(Vector3(0.001, 0.001, 0.001)), tf.origin - Vector3(0, 50, 0))

func _play(e: Dictionary, mode: String, axis: Vector3 = Vector3.RIGHT) -> void:
	for i in range(anims.size() - 1, -1, -1):
		if is_same(anims[i]["e"], e):
			if mode == "shake" and String(anims[i]["m"]) != "shake":
				return   # падающее или растущее дерево не трясём
			anims.remove_at(i)
	anims.append({"e": e, "m": mode, "t": 0.0, "axis": axis, "thud": false})

func _stump(e: Dictionary, on: bool) -> void:
	if not on:
		if e.has("stump") and is_instance_valid(e["stump"]):
			(e["stump"] as Node3D).queue_free()
		e.erase("stump")
		return
	if e.has("stump"):
		return
	if stump_mesh == null:
		var bark := Tex.mat("bark", Color(0.55, 0.42, 0.3), false, 1.0)
		var top := Tex.color_mat(Color(0.82, 0.66, 0.44), {"roughness": 0.9})
		stump_mesh = Models.merge([[Models.cyl(0.26, 0.32, 0.5, 10), Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 0)), bark],
			[Models.cyl(0.25, 0.25, 0.02, 10), Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)), top]])
	var tf: Transform3D = e["xf"]
	var mi := MeshInstance3D.new()
	mi.mesh = stump_mesh
	var s := tf.basis.get_scale().x
	var w := 0.85 if e["type"] == "palm" else 1.0
	mi.scale = Vector3(s * w, s * 0.8, s * w)
	mi.position = tf.origin
	mi.rotation.y = randf() * TAU
	mi.visibility_range_end = 220.0
	root.add_child(mi)
	e["stump"] = mi

## gone=true — ресурс исчерпан (с анимацией падения, если не instant); false — вырос снова
func _deplete(e: Dictionary, gone: bool, from: Vector3 = Vector3.INF, instant: bool = false) -> void:
	e["gone"] = gone
	mark_h(e)
	(e["cs"] as CollisionShape3D).set_deferred("disabled", gone)
	if e["kind"] == "tree":
		_stump(e, gone)
		# потёки смолы на стволе пропадают вместе с деревом и снова появляются, когда оно вырастет
		var drip = e.get("drip")
		if gone and drip is Dictionary and bool(drip["has"]):
			set_plant(drip, false)
			drip["timer"] = float(drip["respawn"]) * randf_range(0.8, 1.2)
			mark(drip)
		if gone:
			if instant:
				_tree_set(e, _tree_hidden(e))
			else:
				var p: Vector3 = e["pos"]
				var dir := Vector3(p.x - from.x, 0, p.z - from.z) if from.is_finite() else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
				if dir.length() < 0.01:
					dir = Vector3.FORWARD
				_play(e, "fall", Vector3.UP.cross(dir.normalized()).normalized())
		else:
			_play(e, "grow")
	else:
		(e["node"] as Node3D).visible = not gone
		if not gone:
			(e["mesh"] as Node3D).scale = Vector3.ONE * float(e["s"]) * 0.15
			_play(e, "grow")
		elif not instant:
			events.append({"t": "rubble", "pos": e["pos"]})
	if gone:
		e["left"] = 0
		e["timer"] = (600.0 if e["kind"] == "tree" else 420.0) * randf_range(0.85, 1.15)
		if not depleted.has(e):
			depleted.append(e)
	else:
		e["left"] = e["max"]
		e["timer"] = 0.0

func _clear_of_player(p: Vector3, r: float) -> bool:
	if Vector2(p.x - player_pos.x, p.z - player_pos.z).length() <= r:
		return false
	for op in other_pos:
		var o: Vector3 = op
		if Vector2(p.x - o.x, p.z - o.z).length() <= r:
			return false
	return true

## Сетевая игра: объект изменился — разослать его состояние
func mark(it: Dictionary) -> void:
	if net_track:
		net_dirty.append(it)

func mark_h(e: Dictionary) -> void:
	if net_track and e.has("hi"):
		net_dirty_h[int(e["hi"])] = true

## Клиент: применить состояние ресурса от хозяина [индекс, осталось, исчерпан, откуда]
func net_apply_harvest(v: Array) -> void:
	var i := int(v[0])
	if i < 0 or i >= harvest_all.size():
		return
	var e: Dictionary = harvest_all[i]
	var left := int(v[1])
	var gone := bool(v[2])
	var from: Vector3 = v[3]
	var was_gone: bool = e.get("gone", false)
	if gone and not was_gone:
		touched.erase(e)
		_deplete(e, true, from)
	elif not gone and was_gone:
		depleted.erase(e)
		_deplete(e, false)
	elif not gone:
		if left < int(e["left"]):
			_play(e, "shake", Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized())
		e["left"] = left
		if e["kind"] == "ore":
			(e["mesh"] as Node3D).scale = Vector3.ONE * _ore_k(e) * float(e["s"])

func _tick_anims(dt: float) -> void:
	for i in range(anims.size() - 1, -1, -1):
		var a: Dictionary = anims[i]
		a["t"] = float(a["t"]) + dt
		var t: float = a["t"]
		var e: Dictionary = a["e"]
		var tree: bool = e["kind"] == "tree"
		var tf: Transform3D = e["xf"] if tree else Transform3D.IDENTITY
		var done := false
		match String(a["m"]):
			"shake":
				done = t >= 0.35
				var sax: Vector3 = a["axis"]
				var ang := 0.0 if done else sin(t * 40.0) * 0.03 * (1.0 - t / 0.35)
				if tree:
					_tree_set(e, Transform3D(Basis(sax, ang) * tf.basis, tf.origin))
				else:
					(e["mesh"] as Node3D).position = sax * ang * 2.0
			"fall":
				var axis: Vector3 = a["axis"]
				var ang := minf(1.42, 1.1 * t * t + 0.1 * t)
				if ang >= 1.42 and not a["thud"]:
					a["thud"] = true
					var top := tf.origin + Basis(axis, ang) * Vector3(0, 5.0 * tf.basis.get_scale().y, 0)
					events.append({"t": "thud", "pos": top, "base": tf.origin, "type": String(e.get("type", "")),
						"crown": tf.origin + Basis(axis, ang) * Vector3(0, 7.0 * tf.basis.get_scale().y, 0)})
				var sc := 1.0
				if t > 2.4:
					sc = maxf(0.001, 1.0 - (t - 2.4) / 0.7)
				done = t >= 3.1
				if done:
					_tree_set(e, _tree_hidden(e))
				else:
					_tree_set(e, Transform3D((Basis(axis, ang) * tf.basis).scaled(Vector3(sc, sc, sc)), tf.origin - Vector3(0, (1.0 - sc) * 0.6, 0)))
			"grow":
				var k := smoothstep(0.0, 1.0, minf(1.0, t / 6.0))
				var sc := lerpf(0.15, 1.0, k)
				done = t >= 6.0
				if tree:
					_tree_set(e, Transform3D(tf.basis.scaled(Vector3(sc, sc, sc)), tf.origin))
				else:
					(e["mesh"] as Node3D).scale = Vector3.ONE * float(e["s"]) * sc
		if done:
			anims.remove_at(i)

## Сохранение: [индекс, осталось, таймер, исчерпан] для тронутых ресурсов
func harvest_state() -> Array:
	var out: Array = []
	for i in harvest_all.size():
		var e: Dictionary = harvest_all[i]
		var gone: bool = e.get("gone", false)
		if gone or int(e["left"]) < int(e["max"]):
			out.append([i, int(e["left"]), snappedf(float(e["timer"]), 0.01), gone])
	return out

func apply_harvest_state(list: Array) -> void:
	for v in list:
		var i := int(v[0])
		if i < 0 or i >= harvest_all.size():
			continue
		var e: Dictionary = harvest_all[i]
		if int(e["max"]) <= 0:
			continue     # кактус из старого сохранения (тогда он рубился)
		if bool(v[3]):
			_deplete(e, true, Vector3.INF, true)
			e["timer"] = float(v[2])
		else:
			e["left"] = clampi(int(v[1]), 1, int(e["max"]))
			e["idle"] = 0.0
			touched.append(e)
			if e["kind"] == "ore":
				(e["mesh"] as Node3D).scale = Vector3.ONE * _ore_k(e) * float(e["s"])

func _ore_mesh(kind: String) -> Mesh:
	if ore_meshes.has(kind):
		return ore_meshes[kind]
	var tint: Color = {"stone": Color(0.82, 0.82, 0.8), "metal": Color(0.78, 0.6, 0.5), "sulfur": Color(0.95, 0.88, 0.55), "crystal": Color(0.62, 0.62, 0.68)}[kind]
	var base := Models.deformed(Models.sphere(1.0, 12, 8), 0.28, seed_v + kind.length() * 7, Vector3(1.1, 0.75, 1.0))
	var parts: Array = [[base, Transform3D.IDENTITY, Tex.mat("rock", tint, true, 0.6)]]
	if kind == "crystal":
		# 0.33: хрустальная жила — светящиеся призмы, торчащие из глыбы
		var cm := Tex.color_mat(Color(0.62, 0.9, 1.0), {"roughness": 0.08, "metallic": 0.1, "emission": Color(0.25, 0.75, 1.0), "emission_energy": 1.4})
		var cr := RandomNumberGenerator.new()
		cr.seed = 77
		for i in 9:
			var d := Vector3(cr.randf_range(-1, 1), cr.randf_range(0.3, 1.0), cr.randf_range(-1, 1)).normalized()
			var hg := cr.randf_range(0.35, 0.7)
			var bs := Basis.looking_at(-d, Vector3.UP if absf(d.y) < 0.95 else Vector3.FORWARD) * Basis(Vector3.RIGHT, PI / 2.0)
			parts.append([Models.cyl(0.0, 0.11, hg, 6), Transform3D(bs, Vector3(d.x * 0.85, d.y * 0.6, d.z * 0.8) + d * hg * 0.4), cm])
	elif kind != "stone":
		var nug_c := Color(0.85, 0.5, 0.25) if kind == "metal" else Color(1.0, 0.85, 0.15)
		var nug := Tex.color_mat(nug_c, {"metallic": 0.6 if kind == "metal" else 0.0, "roughness": 0.4})
		var r := RandomNumberGenerator.new()
		r.seed = kind.hash()
		for i in 10:
			var d := Vector3(r.randf_range(-1, 1), r.randf_range(0.1, 0.9), r.randf_range(-1, 1)).normalized()
			var pos := Vector3(d.x * 1.0, d.y * 0.7, d.z * 0.95)
			parts.append([Models.box(Vector3(0.22, 0.16, 0.2)), Transform3D(Basis.from_euler(Vector3(r.randf(), r.randf() * 3.0, r.randf())), pos), nug])
	var m := Models.merge(parts)
	ore_meshes[kind] = m
	return m

func _cotton_mesh() -> Mesh:
	var leaf := Tex.color_mat(Color(0.3, 0.55, 0.22), {"roughness": 0.9})
	var stem := Tex.color_mat(Color(0.4, 0.35, 0.2))
	var boll := Tex.color_mat(Color(0.97, 0.96, 0.93), {"roughness": 1.0})
	var parts: Array = []
	for i in 7:
		var a := i * TAU / 7.0
		var hgt := 0.7 + fmod(i * 0.37, 0.4)
		parts.append([Models.cyl(0.015, 0.02, hgt, 5), Transform3D(Basis.from_euler(Vector3(cos(a) * 0.25, 0, sin(a) * 0.25)), Vector3(cos(a) * 0.08, hgt / 2.0, sin(a) * 0.08)), stem])
		parts.append([Models.box(Vector3(0.22, 0.02, 0.1)), Transform3D(Basis.from_euler(Vector3(0.3, a, 0.4)), Vector3(cos(a) * 0.18, hgt * 0.55, sin(a) * 0.18)), leaf])
		parts.append([Models.sphere(0.07, 6, 4), Transform3D(Basis.IDENTITY, Vector3(cos(a) * (0.08 + hgt * 0.25), hgt, sin(a) * (0.08 + hgt * 0.25))), boll])
	return Models.merge(parts)

func scatter_resources() -> void:
	var counts := {"stone": 0, "metal": 0, "sulfur": 0, "cotton": 0}
	var limits := {"stone": 160, "metal": 120, "sulfur": 90, "cotton": 360}
	var cotton := _cotton_mesh()
	for t in 22000:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * Terrain.ISLAND_RADIUS * 1.05
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := h(x, z)
		if hh < 1.2 or _mon_gap(x, z) < 6.0:
			continue
		var sl := terrain.slope(x, z)
		var b := terrain.biome(x, z)
		var r := rng.randf()
		if r < 0.45:
			# хлопок растёт на равнинах и в лесу, реже в джунглях; в пустыне, горах и снегах его нет
			if counts["cotton"] >= limits["cotton"] or hh > 22.0 or sl > 0.35:
				continue
			if b != Terrain.B_PLAINS and b != Terrain.B_FOREST and (b != Terrain.B_JUNGLE or rng.randf() < 0.5):
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = cotton
			mi.position = Vector3(x, hh - 0.05, z)
			mi.rotation.y = rng.randf() * TAU
			mi.scale = Vector3.ONE * rng.randf_range(0.85, 1.2)
			mi.visibility_range_end = 180.0
			root.add_child(mi)
			interactables.append({"type": "plant", "item": "cloth", "name": "Дикий хлопок", "node": mi, "pos": mi.position + Vector3(0, 0.6, 0), "has": true, "timer": 0.0})
			counts["cotton"] += 1
		else:
			if sl > 0.55:
				continue
			# руды больше в горах, снегах и пустыне; в зелёных биомах — реже
			var rich := b == Terrain.B_MOUNT or b == Terrain.B_SNOW or b == Terrain.B_DESERT
			if not rich and rng.randf() < 0.55:
				continue
			var kind := "stone"
			var q := rng.randf()
			var pm := 0.3
			var ps := 0.2
			if b == Terrain.B_MOUNT or b == Terrain.B_SNOW:
				pm = 0.45
				ps = 0.15
			elif b == Terrain.B_DESERT:
				pm = 0.15
				ps = 0.45
			if q < pm:
				kind = "metal"
			elif q < pm + ps:
				kind = "sulfur"
			if counts[kind] >= limits[kind]:
				continue
			var s := rng.randf_range(0.85, 1.25)
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			body.position = Vector3(x, hh - 0.15, z)
			root.add_child(body)
			var mi := MeshInstance3D.new()
			mi.mesh = _ore_mesh(kind)
			mi.rotation.y = rng.randf() * TAU
			body.add_child(mi)
			mi.scale = Vector3.ONE * s
			var cs := CollisionShape3D.new()
			var sh := SphereShape3D.new()
			sh.radius = 0.95 * s
			cs.shape = sh
			cs.position.y = 0.1
			body.add_child(cs)
			var amount: int = {"stone": 650, "metal": 420, "sulfur": 360}[kind]
			var e := {"kind": "ore", "ore": kind, "pos": body.position, "r": 1.05 * s, "left": amount, "max": amount, "node": body, "mesh": mi, "cs": cs, "timer": 0.0, "s": s}
			body.set_meta("harvest", e)
			_grid_add(e)
			counts[kind] += 1
	veg_counts["ore"] = counts["stone"] + counts["metal"] + counts["sulfur"]
	veg_counts["cotton"] = counts["cotton"]

func set_plant(it: Dictionary, has: bool) -> void:
	it["has"] = has
	(it["node"] as Node3D).visible = has

func _collect_mesh(kind: String) -> Mesh:
	if collect_meshes.has(kind):
		return collect_meshes[kind]
	var parts: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = kind.hash()
	var rock := Tex.mat("rock", Color(0.78, 0.77, 0.74), true, 0.8)
	match kind:
		"stones", "metal_ore", "sulfur_ore":
			var nug: Material = null
			if kind == "metal_ore":
				nug = Tex.color_mat(Color(0.85, 0.5, 0.25), {"metallic": 0.5, "roughness": 0.4})
			elif kind == "sulfur_ore":
				nug = Tex.color_mat(Color(1.0, 0.86, 0.2), {"roughness": 0.5})
			for i in 5:
				var a := i * TAU / 5.0 + r.randf() * 0.5
				var rr := r.randf_range(0.1, 0.19)
				var pos := Vector3(cos(a) * 0.2 * (i % 3), rr * 0.5, sin(a) * 0.2 * (i % 3))
				var b := Basis.from_euler(Vector3(r.randf(), r.randf() * TAU, r.randf())).scaled(Vector3(rr * 1.2, rr * 0.8, rr))
				parts.append([Models.deformed(Models.sphere(1.0, 8, 6), 0.25, i * 13 + kind.length(), Vector3.ONE), Transform3D(b, pos), rock])
				if nug != null:
					parts.append([Models.box(Vector3(0.06, 0.05, 0.06)), Transform3D(Basis.from_euler(Vector3(a, a, 0.3)), pos + Vector3(0, rr * 0.7, 0)), nug])
		"wood":
			var bark := Tex.mat("bark", Color(0.62, 0.48, 0.32), false, 1.0)
			for i in 7:
				var a := r.randf() * TAU
				var ln := r.randf_range(0.6, 1.0)
				var rad := r.randf_range(0.025, 0.045)
				var b := Basis(Vector3.UP, a) * Basis(Vector3.FORWARD, PI / 2.0 + r.randf_range(-0.25, 0.25))
				parts.append([Models.cyl(rad, rad * 1.2, ln, 6), Transform3D(b, Vector3(r.randf_range(-0.12, 0.12), rad + (i / 3) * 0.05, r.randf_range(-0.12, 0.12))), bark])
		"mushroom":
			var cap := Tex.color_mat(Color(0.6, 0.33, 0.15), {"roughness": 0.6})
			var stem := Tex.color_mat(Color(0.93, 0.9, 0.82), {"roughness": 0.8})
			for i in 4:
				var a := i * 1.9
				var k := r.randf_range(0.7, 1.15)
				var pos := Vector3(cos(a) * 0.12 * (i % 3), 0, sin(a) * 0.12 * (i % 3))
				parts.append([Models.cyl(0.025 * k, 0.03 * k, 0.16 * k, 7), Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.08 * k, 0)), stem])
				parts.append([Models.sphere(0.08 * k, 10, 6), Transform3D(Basis.IDENTITY.scaled(Vector3(1, 0.5, 1)), pos + Vector3(0, 0.16 * k, 0)), cap])
		"banana":
			# гроздь бананов на срезанном стебле
			var peel := Tex.color_mat(Color(0.95, 0.82, 0.25), {"roughness": 0.6})
			parts.append([Models.cyl(0.025, 0.03, 0.3, 6), Transform3D(Basis(Vector3.FORWARD, PI / 2.0), Vector3(0, 0.05, 0)), Tex.color_mat(Color(0.35, 0.45, 0.2))])
			for i in 6:
				var a := i * TAU / 6.0
				var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.9)
				parts.append([Models.cyl(0.018, 0.025, 0.2, 6), Transform3D(b, Vector3(cos(a) * 0.05 + (i % 2) * 0.08 - 0.04, 0.09, sin(a) * 0.05)), peel])
		"cactus_fruit":
			var fruit := Tex.color_mat(Color(0.78, 0.18, 0.35), {"roughness": 0.5})
			var pad := Tex.color_mat(Color(0.3, 0.5, 0.25), {"roughness": 0.7})
			parts.append([Models.sphere(0.18, 8, 5), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.35, 0.7)), Vector3(0, 0.06, 0)), pad])
			for i in 4:
				var a := i * 1.6 + 0.3
				parts.append([Models.sphere(0.045, 8, 5), Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1.3, 1)), Vector3(cos(a) * 0.1, 0.1, sin(a) * 0.07)), fruit])
		"pine_nuts":
			var cone := Tex.mat("bark", Color(0.5, 0.33, 0.18), false, 1.0)
			for i in 4:
				var a := i * 1.7
				parts.append([Models.cyl(0.0, 0.04, 0.11, 7), Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.FORWARD, PI / 2.0 + 0.2), Vector3(cos(a) * 0.1, 0.04, sin(a) * 0.1)), cone])
		"herbs":
			var leaf := Tex.color_mat(Color(0.35, 0.62, 0.3), {"roughness": 0.8})
			var bloom := Tex.color_mat(Color(0.75, 0.6, 0.95), {"roughness": 0.6})
			for i in 7:
				var a := i * TAU / 7.0
				parts.append([Models.box(Vector3(0.03, 0.26, 0.008)), Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.35), Vector3(cos(a) * 0.04, 0.12, sin(a) * 0.04)), leaf])
				if i % 2 == 0:
					parts.append([Models.sphere(0.022, 6, 4), Transform3D(Basis.IDENTITY, Vector3(cos(a) * 0.09, 0.25, sin(a) * 0.09)), bloom])
		"resin":
			# пень с янтарными потёками живицы
			var bark2 := Tex.mat("bark", Color(0.5, 0.38, 0.26), false, 1.0)
			var amber := Tex.color_mat(Color(0.95, 0.6, 0.12), {"roughness": 0.15, "metallic": 0.1})
			parts.append([Models.cyl(0.2, 0.24, 0.4, 9), Transform3D(Basis.IDENTITY, Vector3(0, 0.2, 0)), bark2])
			for i in 4:
				var a := i * 1.55 + 0.4
				parts.append([Models.sphere(0.045, 7, 5), Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1.8, 1)), Vector3(cos(a) * 0.215, 0.24 - i * 0.03, sin(a) * 0.215)), amber])
		"driftwood":
			var drift := Tex.mat("bark", Color(0.78, 0.74, 0.66), false, 1.0)
			parts.append([Models.cyl(0.07, 0.1, 1.5, 7), Transform3D(Basis(Vector3.UP, 0.4) * Basis(Vector3.FORWARD, PI / 2.0), Vector3(0, 0.08, 0)), drift])
			parts.append([Models.cyl(0.03, 0.05, 0.6, 6), Transform3D(Basis(Vector3.UP, 1.4) * Basis(Vector3.FORWARD, PI / 2.0 - 0.3), Vector3(0.2, 0.12, 0.15)), drift])
		"oil_seep":
			# блестящая чёрная лужа из нескольких пятен и измазанные нефтью камни
			var oil := Tex.color_mat(Color(0.015, 0.015, 0.02), {"roughness": 0.03, "metallic": 0.35})
			parts.append([Models.sphere(1.0, 18, 6), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.035, 0.8)), Vector3(0, 0.02, 0)), oil])
			for i in 4:
				var a := i * TAU / 4.0 + r.randf() * 0.8
				var rr := r.randf_range(0.35, 0.6)
				parts.append([Models.sphere(rr, 12, 5), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.05, 0.85)), Vector3(cos(a) * 0.95, 0.025, sin(a) * 0.75)), oil])
			var tar := Tex.mat("rock", Color(0.2, 0.18, 0.17), false, 1.0, {"roughness": 0.35, "metallic": 0.2})
			for i in 3:
				var a2 := i * 2.1 + 0.5
				var sz := r.randf_range(0.14, 0.24)
				parts.append([Models.sphere(sz, 8, 5), Transform3D(Basis.from_euler(Vector3(r.randf(), r.randf() * TAU, 0)).scaled(Vector3(1.3, 0.7, 1.0)), Vector3(cos(a2) * 1.25, sz * 0.3, sin(a2) * 1.0)), tar])
		_:
			parts.append([Models.sphere(0.16, 10, 7), Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1.1, 1)), Vector3(0, 0.15, 0)), Tex.mat("bark", Color(0.45, 0.3, 0.15), false, 1.0)])
	var m := Models.merge(parts)
	collect_meshes[kind] = m
	return m

## 0.28: нефтяные выходы. Свой генератор (не трогает rng мира): прежние объекты и отпечатки сохранений те же
const OIL_N := 26
func scatter_oil() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v * 7919 + 280
	var placed: Array = []
	for t in 8000:
		if placed.size() >= OIL_N:
			break
		var a := r.randf() * TAU
		var d := sqrt(r.randf()) * Terrain.ISLAND_RADIUS * 0.97
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := h(x, z)
		if hh < 0.8 or terrain.slope(x, z) > 0.12 or _mon_gap(x, z) < 16.0:
			continue
		var b := terrain.biome(x, z)
		if b != Terrain.B_DESERT and b != Terrain.B_PLAINS and b != Terrain.B_BEACH:
			continue
		# в пустыне выходов больше: на пляжах и равнинах половину мест пропускаем
		if b != Terrain.B_DESERT and r.randf() < 0.5:
			continue
		var far := true
		for q in placed:
			if (q as Vector2).distance_to(Vector2(x, z)) < 70.0:
				far = false
				break
		if not far:
			continue
		placed.append(Vector2(x, z))
		add_oil(x, z, r.randf() * TAU)

## Нефтяной выход: тёмное пятно на земле остаётся всегда (по нему место видно и после сбора), лужа — подбирается
func add_oil(x: float, z: float, rot: float) -> void:
	var hh := h(x, z)
	var n := terrain.normal(x, z)
	var bas := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, rot)
	var stain := MeshInstance3D.new()
	stain.mesh = Models.cyl(1.9, 2.1, 0.02, 18)
	stain.material_override = Tex.mat("sand", Color(0.22, 0.18, 0.14), true, 0.5, {"roughness": 1.0})
	stain.position = Vector3(x, hh + 0.005, z)
	stain.basis = bas.scaled(Vector3(1.0, 1.0, 0.8))
	stain.visibility_range_end = 220.0
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(stain)
	var mi := MeshInstance3D.new()
	mi.mesh = _collect_mesh("oil_seep")
	mi.position = Vector3(x, hh, z)
	mi.basis = bas
	mi.visibility_range_end = 220.0
	root.add_child(mi)
	var c: Dictionary = COLLECT["oil_seep"]
	interactables.append({"type": "collect", "kind": "oil_seep", "item": c["item"], "name": c["name"], "amount": c["amount"], "respawn": c["respawn"],
		"node": mi, "pos": mi.position + Vector3(0, 0.25, 0), "has": true, "timer": 0.0})
	oil_spots.append(interactables[interactables.size() - 1])

## Ближайший нефтяной выход в радиусе r ({} — нет). Собранная лужа тоже считается: нефть там есть
func oil_near(p: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r
	for o in oil_spots:
		var op: Vector3 = o["pos"]
		var dd := Vector2(op.x - p.x, op.z - p.z).length()
		if dd <= bd:
			bd = dd
			best = o
	return best

## Мелкий ресурс на земле: подбирается без инструмента и появляется снова
func add_collect(kind: String, x: float, z: float) -> void:
	var hh := h(x, z)
	if hh < 0.2:
		return
	var c: Dictionary = COLLECT[kind]
	var mi := MeshInstance3D.new()
	mi.mesh = _collect_mesh(kind)
	mi.position = Vector3(x, hh - 0.03, z)
	mi.rotation.y = rng.randf() * TAU
	mi.visibility_range_end = 120.0
	root.add_child(mi)
	interactables.append({"type": "collect", "kind": kind, "item": c["item"], "name": c["name"], "amount": c["amount"], "respawn": c["respawn"],
		"node": mi, "pos": mi.position + Vector3(0, 0.25, 0), "has": true, "timer": 0.0})

func scatter_collectibles() -> void:
	var counts := {"stones": 0, "wood": 0, "metal_ore": 0, "sulfur_ore": 0, "mushroom": 0}
	var limits := {"stones": 200, "wood": 200, "metal_ore": 90, "sulfur_ore": 80, "mushroom": 130}
	for t in 70000:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * Terrain.ISLAND_RADIUS * 1.05
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := h(x, z)
		if hh < 1.0 or terrain.slope(x, z) > 0.45 or _mon_gap(x, z) < 5.0:
			continue
		var fo := terrain.forest(x, z)
		var b := terrain.biome(x, z)
		var green := b == Terrain.B_JUNGLE or b == Terrain.B_FOREST
		var r := rng.randf()
		var kind := ""
		if r < 0.3:
			kind = "stones"
		elif r < 0.6:
			kind = "wood" if (b != Terrain.B_DESERT and b != Terrain.B_MOUNT and (fo > 0.2 or hh < 6.0 or green)) else ""
		elif r < 0.75:
			kind = "metal_ore" if (hh > 7.0 or b == Terrain.B_MOUNT or b == Terrain.B_SNOW) else ""
		elif r < 0.88:
			kind = "sulfur_ore" if (hh > 9.0 or b == Terrain.B_DESERT) else ""
		else:
			# грибы — в лесу и джунглях
			kind = "mushroom" if (green and hh > 3.0 and (fo > 0.25 or b == Terrain.B_JUNGLE)) else ""
		if kind == "" or counts[kind] >= limits[kind]:
			continue
		add_collect(kind, x, z)
		counts[kind] += 1
	veg_counts["collect"] = counts

## Находки биомов (0.18) — отдельным проходом после остальной генерации, чтобы прежние объекты острова
## остались на своих местах и с теми же номерами (сохранения 0.17 подходят):
##  джунгли — банановые растения с гроздьями, пустыня — плоды на кактусах, снега — кедровые шишки,
##  горы и равнины — целебные травы, хвойные леса, горы и снега — смола на пнях и потёки на стволах елей, пляж — плавник
func scatter_biome_finds() -> void:
	var counts := {}
	var limits := {"banana": 110, "cactus_fruit": 150, "pine_nuts": 90, "herbs": 120, "resin": 120, "driftwood": 80, "resin_drip": 170}
	for k in limits:
		counts[k] = 0
	for t in 60000:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * Terrain.ISLAND_RADIUS * 1.08
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := h(x, z)
		if hh < 0.6 or terrain.slope(x, z) > 0.45 or _mon_gap(x, z) < 6.0:
			continue
		var b := terrain.biome(x, z)
		var r := rng.randf()
		var kind := ""
		if b == Terrain.B_BEACH:
			kind = "driftwood" if r < 0.5 and hh < 2.5 else ""
		elif b == Terrain.B_JUNGLE:
			kind = "banana" if r < 0.6 else "herbs"
		elif b == Terrain.B_SNOW:
			kind = "pine_nuts" if r < 0.55 else "resin"
		elif b == Terrain.B_MOUNT:
			kind = "herbs" if r < 0.45 else ("resin" if r < 0.8 else "")
		elif b == Terrain.B_PLAINS:
			kind = "herbs" if r < 0.35 else ""
		elif b == Terrain.B_FOREST:
			kind = "resin" if r < 0.4 and (hh > 12.0 or terrain.forest(x, z) > 0.3) else ""
		if kind == "" or int(counts[kind]) >= int(limits[kind]):
			continue
		if kind == "banana":
			# банан — высокое растение: не впритык к деревьям и не на склоне
			if terrain.slope(x, z) > 0.3 or not harvest_near(Vector3(x, hh, z), 1.4).is_empty():
				continue
			add_banana(x, z)
		else:
			add_collect(kind, x, z)
		counts[kind] = int(counts[kind]) + 1
	# плоды растут на самих кактусах, смола выступает на стволах хвойных
	for e in harvest_all:
		var tp := String(e.get("type", ""))
		if tp == "cactus" and rng.randf() < 0.55 and int(counts["cactus_fruit"]) < int(limits["cactus_fruit"]):
			add_cactus_fruit(e)
			counts["cactus_fruit"] = int(counts["cactus_fruit"]) + 1
		elif (tp == "pine" or tp == "spine") and rng.randf() < 0.3 and int(counts["resin_drip"]) < int(limits["resin_drip"]):
			add_resin_drip(e, rng.randf() * TAU)
			counts["resin_drip"] = int(counts["resin_drip"]) + 1
	veg_counts["finds"] = counts

## Растущая находка: растение (plant_node) стоит всегда, а собирается только плод (fruit) — он и прячется до нового урожая
func _add_grown(kind: String, fruit: Node3D, pos: Vector3) -> Dictionary:
	var c: Dictionary = COLLECT[kind]
	var it := {"type": "collect", "kind": kind, "item": c["item"], "name": c["name"], "amount": c["amount"], "respawn": c["respawn"],
		"node": fruit, "pos": pos, "has": true, "timer": 0.0, "grown": true}
	interactables.append(it)
	return it

## Банановое растение (джунгли): ложный ствол из листовых влагалищ, широкие листья и свисающая гроздь с «сердцем»
func add_banana(x: float, z: float) -> void:
	var hh := h(x, z)
	var sc := rng.randf_range(0.85, 1.2)
	var plant := MeshInstance3D.new()
	plant.mesh = _banana_meshes()[0]
	plant.position = Vector3(x, hh - 0.05, z)
	plant.rotation.y = rng.randf() * TAU
	plant.scale = Vector3.ONE * sc
	plant.visibility_range_end = 200.0
	root.add_child(plant)
	var fruit := MeshInstance3D.new()
	fruit.mesh = _banana_meshes()[1]
	plant.add_child(fruit)
	_add_collider(x, z, 0.15 * sc, hh - 0.5, hh + 2.3 * sc)
	_add_grown("banana", fruit, plant.transform * Vector3(0.42, 1.45, 0))

## Плоды опунции на макушке и «руках» кактуса
func add_cactus_fruit(e: Dictionary) -> void:
	var tf: Transform3D = e["xf"]
	var fruit := MeshInstance3D.new()
	fruit.mesh = _cactus_fruit_mesh()
	fruit.transform = tf
	fruit.visibility_range_end = 160.0
	root.add_child(fruit)
	var it := _add_grown("cactus_fruit", fruit, tf * Vector3(0, 1.9, 0))
	it["cactus"] = true

## Потёки смолы на стволе ели или пихты (собираются руками; пропадают, пока дерево срублено)
func add_resin_drip(e: Dictionary, a: float) -> void:
	var tf: Transform3D = e["xf"]
	var s := tf.basis.get_scale().x
	var y := 1.3
	var r := (0.42 - 0.16 * y / 7.6) * s
	var dir := Vector3(cos(a), 0, sin(a))
	var mi := MeshInstance3D.new()
	mi.mesh = _resin_drip_mesh()
	mi.position = tf.origin + dir * r + Vector3(0, y * tf.basis.get_scale().y, 0)
	mi.rotation.y = -a
	# крупнее, чтобы янтарный потёк было видно на тёмной коре издалека
	mi.scale = Vector3.ONE * 1.6
	mi.visibility_range_end = 90.0
	root.add_child(mi)
	var it := _add_grown("resin_drip", mi, mi.position + dir * 0.05)
	it["tree_hi"] = int(e["hi"])
	e["drip"] = it

var _banana_cache: Array = []
func _banana_meshes() -> Array:
	if not _banana_cache.is_empty():
		return _banana_cache
	var stem_m := Tex.mat("bark", Color(0.62, 0.72, 0.42), false, 1.0)
	var parts: Array = [[Models.cyl(0.1, 0.16, 2.3, 9), Transform3D(Basis.IDENTITY, Vector3(0, 1.15, 0)), stem_m]]
	# сухие нижние листья, прижатые к стволу
	var dry := Tex.color_mat(Color(0.55, 0.42, 0.24), {"roughness": 1.0, "double": true})
	for i in 3:
		var a := i * 2.1
		parts.append([Models.box(Vector3(0.22, 0.9, 0.01)), Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.25), Vector3(cos(a) * 0.16, 0.9, -sin(a) * 0.16)), dry])
	var plant := Models.merge(parts)
	# листья: широкие изогнутые лопасти от макушки, с более светлой средней жилкой
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, 2.25, 0)
	for i in 7:
		var yaw := i / 7.0 * TAU + (i % 2) * 0.35
		var lift := 0.55 + (i % 3) * 0.18
		var segs := 6
		var L := 1.9 - (i % 3) * 0.2
		var prev: Array = []
		for sgi in segs + 1:
			var t := float(sgi) / segs
			var w := 0.42 * sin(PI * minf(1.0, t * 1.05 + 0.04)) + 0.03
			# лист поднимается из макушки и свешивается к концу
			var along := Vector3(0, sin(lift) * t * L - t * t * L * 0.75, cos(lift) * t * L)
			var b := Basis(Vector3.UP, yaw)
			var droop := t * 0.25
			var lft := b * (along + Vector3(-w, -droop * w, 0)) + top
			var mid := b * (along + Vector3(0, 0.03, 0)) + top
			var rgt := b * (along + Vector3(w, -droop * w, 0)) + top
			var row := [lft, mid, rgt]
			if not prev.is_empty():
				for side in 2:
					var p0: Vector3 = prev[side]
					var p1: Vector3 = prev[side + 1]
					var q0: Vector3 = row[side]
					var q1: Vector3 = row[side + 1]
					var nrm := (p1 - p0).cross(q0 - p0).normalized()
					if nrm.y < 0:
						nrm = -nrm
					var shade := 0.85 + 0.15 * float(side)
					for v in [[p0, side == 1], [p1, side == 0], [q0, side == 1], [p1, side == 0], [q1, side == 0], [q0, side == 1]]:
						var is_mid: bool = v[1]
						st.set_color(Color(0.62, 0.78, 0.36) if is_mid else Color(0.24 * shade, 0.52 * shade, 0.16 * shade))
						st.set_normal(nrm)
						st.add_vertex(v[0])
			prev = row
	var leaves := st.commit()
	var lm := StandardMaterial3D.new()
	lm.vertex_color_use_as_albedo = true
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.roughness = 0.75
	leaves.surface_set_material(0, lm)
	# лист — отдельная поверхность растения
	var pm := plant as ArrayMesh
	var arr := leaves.surface_get_arrays(0)
	pm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	pm.surface_set_material(pm.get_surface_count() - 1, lm)
	# гроздь: изогнутая плодоножка, ярусы «рук» с пальцами, загнутыми вверх, и фиолетовое сердце внизу
	var fp: Array = []
	var stalk := Tex.color_mat(Color(0.36, 0.48, 0.2), {"roughness": 0.8})
	var peel := Tex.color_mat(Color(0.86, 0.8, 0.26), {"roughness": 0.55})
	var peel2 := Tex.color_mat(Color(0.62, 0.72, 0.22), {"roughness": 0.6})
	fp.append([Models.cyl(0.03, 0.035, 0.5, 6), Transform3D(Basis(Vector3.FORWARD, 2.0), Vector3(0.2, 2.05, 0)), stalk])
	fp.append([Models.cyl(0.03, 0.03, 0.85, 6), Transform3D(Basis.IDENTITY, Vector3(0.42, 1.5, 0)), stalk])
	for tier in 4:
		var y := 1.78 - tier * 0.17
		var n := 7 - tier
		for k in n:
			var a := k * TAU / n + tier * 0.4
			var ring := 0.11 - tier * 0.01
			# пальцы загибаются наружу и вверх, как у настоящей грозди
			var b := Basis(Vector3.UP, a) * Basis(Vector3.BACK, -0.55)
			fp.append([Models.cyl(0.016, 0.022, 0.17, 6), Transform3D(b, Vector3(0.42 + cos(a) * ring, y, -sin(a) * ring)), peel if (k + tier) % 3 != 0 else peel2])
	var heart := Tex.color_mat(Color(0.42, 0.1, 0.22), {"roughness": 0.5})
	fp.append([Models.cyl(0.0, 0.06, 0.2, 8), Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.42, 0.98, 0)), heart])
	fp.append([Models.sphere(0.06, 8, 5), Transform3D(Basis.IDENTITY, Vector3(0.42, 1.09, 0)), heart])
	_banana_cache = [plant, Models.merge(fp)]
	return _banana_cache

var _cactus_fruit_m: Mesh
func _cactus_fruit_mesh() -> Mesh:
	if _cactus_fruit_m != null:
		return _cactus_fruit_m
	var fruit := Tex.color_mat(Color(0.8, 0.16, 0.36), {"roughness": 0.5})
	var parts: Array = []
	# верх колонны и концы «рук» (как в _cactus_mesh)
	for tip in [[Vector3(0, 3.2, 0), 0.26, 4], [Vector3(0.82, 2.3, 0), 0.13, 3], [Vector3(-0.82, 2.65, 0), 0.13, 2]]:
		var c: Vector3 = tip[0]
		var rr: float = tip[1]
		for i in int(tip[2]):
			var a := i * TAU / float(tip[2]) + 0.5
			var p := c + Vector3(cos(a) * rr * 0.62, rr * 0.78, sin(a) * rr * 0.62)
			parts.append([Models.sphere(0.055, 8, 5), Transform3D(Basis(Vector3(cos(a), 0, sin(a)).cross(Vector3.UP).normalized(), -0.4).scaled(Vector3(1, 1.35, 1)), p), fruit])
	_cactus_fruit_m = Models.merge(parts)
	return _cactus_fruit_m

var _resin_drip_m: Mesh
func _resin_drip_mesh() -> Mesh:
	if _resin_drip_m != null:
		return _resin_drip_m
	var amber := Tex.color_mat(Color(1.0, 0.66, 0.14), {"roughness": 0.12, "metallic": 0.1, "emission": Color(0.6, 0.3, 0.03), "emission_energy": 0.5})
	var dark := Tex.color_mat(Color(0.7, 0.38, 0.08), {"roughness": 0.2})
	var parts: Array = [[Models.box(Vector3(0.025, 0.42, 0.07)), Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)), dark]]
	for i in 4:
		var y := 0.18 - i * 0.12
		var k := 1.0 - i * 0.12
		parts.append([Models.sphere(0.04 * k, 7, 5), Transform3D(Basis.IDENTITY.scaled(Vector3(0.8, 1.7, 1.0)), Vector3(0.012, y, (i % 2) * 0.03 - 0.015)), amber])
	parts.append([Models.sphere(0.03, 6, 4), Transform3D(Basis.IDENTITY.scaled(Vector3(0.8, 2.2, 0.8)), Vector3(0.01, -0.26, 0.0)), amber])
	_resin_drip_m = Models.merge(parts)
	return _resin_drip_m

## Одиночные контейнеры в глуши: в основном бочки и ящики, изредка сундук
static func _loose_kind(r: float) -> String:
	if r < 0.55:
		return "barrel"
	return "wood" if r < 0.92 else "chest"

func scatter_loose() -> void:
	var n := 0
	for t in 9000:
		if n >= 80:
			break
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * Terrain.ISLAND_RADIUS * 1.05
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := h(x, z)
		if hh < 1.0 or terrain.slope(x, z) > 0.25 or not near_monument(x, z, 8).is_empty():
			continue
		var m := {"type": "loose", "kind": _loose_kind(rng.randf()), "x": x, "z": z, "rot": rng.randf() * TAU, "baseY": hh - 0.05, "r": 1.0}
		Monuments.new(self, m).build()
		n += 1

## Опустошённый контейнер мира (монумента или в глуши) исчезает вместе с коллизией, пока не появится новый лут.
## Сумки (без uid) удаляются сами (remove_on_empty)
func apply_container(it: Dictionary) -> void:
	if not it.has("uid") or String(it.get("type", "")) != "container":
		return
	var gone := bool(it["empty"])
	var nd = it.get("node")
	if nd != null and is_instance_valid(nd):
		(nd as Node3D).visible = not gone
	var cs = it.get("cs")
	if cs != null and is_instance_valid(cs):
		(cs as CollisionShape3D).set_deferred("disabled", gone)

## Новое место для контейнера в глуши: ровная суша вдали от монументов, ресурсов и игроков. false — места не нашлось
func relocate_loose(it: Dictionary) -> bool:
	for t in 300:
		var a := randf() * TAU
		var d := sqrt(randf()) * Terrain.ISLAND_RADIUS * 1.05
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := h(x, z)
		if hh < 1.0 or terrain.slope(x, z) > 0.25:
			continue
		var near := near_monument(x, z, 8)
		if not near.is_empty() and not is_same(near, it.get("lmon")):
			continue
		if not harvest_near(Vector3(x, hh, z), 2.5).is_empty() or not _clear_of_player(Vector3(x, hh, z), SMALL_CLEAR + 12.0):
			continue
		place_loose(it, x, z, randf() * TAU, _loose_kind(randf()))
		return true
	return false

## Поставить контейнер в глуши в точку (x, z) с видом kind: двигается весь его «монумент» (модель и коллизия)
func place_loose(it: Dictionary, x: float, z: float, rot: float, kind: String) -> void:
	var root = it.get("mroot")
	if root == null or not is_instance_valid(root):
		return
	var r3 := root as Node3D
	r3.position = Vector3(x, h(x, z) - 0.05, z)
	r3.rotation.y = rot
	var old = it.get("node")
	var node := Models.crate(kind, absi(int(x * 7.0) + int(z * 13.0)) % 2)
	r3.add_child(node)
	if old != null and is_instance_valid(old):
		(old as Node).queue_free()
	it["node"] = node
	var size := Monuments.crate_size(kind)
	var cs = it.get("cs")
	if cs != null and is_instance_valid(cs):
		var bs := BoxShape3D.new()
		bs.size = size
		(cs as CollisionShape3D).shape = bs
		(cs as CollisionShape3D).position = Vector3(0, size.y / 2.0, 0)
	it["model"] = kind
	it["kind"] = kind
	it["name"] = String(Monuments.CRATE_NAMES.get(kind, "Ящик"))
	it["respawn"] = float(Monuments.CRATE_RESPAWN.get(kind, 420.0))
	it["pos"] = r3.transform * Vector3(0, size.y * 0.6, 0)
	it["at"] = [x, z, rot]
	var lm = it.get("lmon")
	if lm is Dictionary:
		lm["x"] = x
		lm["z"] = z
		lm["kind"] = kind
	apply_container(it)

func set_berries(it: Dictionary, visible: bool) -> void:
	berry_mm.set_instance_transform(it["index"], it["xf"] if visible else Transform3D(Basis.IDENTITY.scaled(Vector3(0.001, 0.001, 0.001)), it["pos"]))

func update(dt: float, elapsed: float, daylight: float, authority: bool = true) -> void:
	if authority:
		_update_regrowth(dt)
	_tick_anims(dt)
	Sea.tick(self, elapsed)
	var night := 1.0 - daylight
	for b in beams:
		var node: Node3D = b["node"]
		var on := bool(b.get("on", true))
		node.rotation.y += dt * 0.6
		node.visible = on and night > 0.3
		(b["glass"] as StandardMaterial3D).emission_energy_multiplier = (0.3 + night * 2.5) if on else 0.05
	var lamp_on := night > 0.35
	for l in lamps:
		(l as Node3D).visible = lamp_on
	for l in blinkers:
		(l as Node3D).visible = sin(elapsed * 3.0) > 0.0

## Возобновление лута, растений и ресурсов (только у хозяина партии)
func _update_regrowth(dt: float) -> void:
	for it in interactables:
		var tp: String = it["type"]
		if tp == "container":
			# лут обновляется через время после того, как сундук обыскали (даже не до конца)
			if float(it["respawn"]) > 0.0 and (it["empty"] or it.get("looted", false)):
				it["timer"] = maxf(0.0, float(it["timer"]) - dt)
				if it["timer"] <= 0.0 and _clear_of_player(it["pos"], SMALL_CLEAR):
					# опустошённый ящик в глуши появляется в новом месте и, может быть, другим (бочка, ящик, сундук)
					if it.get("loose", false) and bool(it["empty"]) and not relocate_loose(it):
						continue
					it["items"] = Inv.from_dict(Items.roll_loot(String(it.get("loot", it["kind"]))), 12)
					it["empty"] = false
					it["looted"] = false
					if it.has("hack"):
						it["hack_state"] = 0   # новый груз — снова под замком
						it["hack_t"] = 0.0
					apply_container(it)
					mark(it)
		elif (tp == "plant" or tp == "collect" or tp == "bush") and not it["has"]:
			it["timer"] = maxf(0.0, float(it["timer"]) - dt)
			if it.has("tree_hi") and bool(harvest_all[int(it["tree_hi"])].get("gone", false)):
				continue    # смола ждёт, пока дерево вырастет
			if it["timer"] <= 0.0 and _clear_of_player(it["pos"], SMALL_CLEAR):
				if tp == "bush":
					it["has"] = true
					set_berries(it, true)
				else:
					set_plant(it, true)
				mark(it)
	for i in range(depleted.size() - 1, -1, -1):
		var e: Dictionary = depleted[i]
		e["timer"] = maxf(0.0, float(e["timer"]) - dt)
		if float(e["timer"]) <= 0.0 and _clear_of_player(e["pos"], RESPAWN_CLEAR):
			depleted.remove_at(i)
			_deplete(e, false)
	# недобитые деревья и глыбы потихоньку восстанавливаются
	for i in range(touched.size() - 1, -1, -1):
		var e: Dictionary = touched[i]
		e["idle"] = float(e.get("idle", 0.0)) + dt
		if float(e["idle"]) > REGEN_IDLE:
			touched.remove_at(i)
			e["left"] = e["max"]
			mark_h(e)
			if e["kind"] == "ore":
				(e["mesh"] as Node3D).scale = Vector3.ONE * float(e["s"])
