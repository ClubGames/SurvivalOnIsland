class_name Caves
extends RefCounted
## Пещеры (0.33, под землёй — 0.34): одна-две большие пещеры в горах и несколько гротов в других биомах.
## Вход — открытый спуск, прорезанный в склоне (клетки рельефа вынимаются: Terrain.punch), дальше — штольня
## под толщей породы и подземный зал-купол. Всё это — свои меши с коллизией ниже поверхности земли.
## Внутри темно (Sky.cave): светят только светящиеся грибы и друзы хрусталя — без факела, лампы или фонарика
## почти ничего не видно. Жилы руды богаче, чем снаружи, есть хрусталь; свисают сталактиты.
## В большой пещере — брошенный лагерь шахтёров (ящики, вагонетка, записки) и подземное озеро со слепой рыбой.
## Обитатели — стаи летучих мышей и пещерник (Animal «lurker»): нападают в темноте и боятся света.
## Всё ставится в самом конце сборки мира своим генератором: номера прежних объектов и отпечатки сохранений не меняются.

const BIG_N := 2
const SMALL_N := 5
const SINK := 1.6        # насколько основание купола уходит под пол зала
const LIGHT_R := 6.5     # ближе этого к свету звери пещер не подходят
const T_SLOPE := 0.36    # уклон открытого спуска
const TUN_SLOPE := 0.42  # наибольший уклон штольни
const ROOF := 2.4        # толща породы над сводом зала и штольни (не меньше)
const TUN_MIN := [26.0, 13.0]   # штольня не короче (большая пещера, грот)
const TUN_MAX := [60.0, 34.0]   # и не длиннее
const TUN_DESC := 0.17   # на сколько штольня уходит вниз на метр длины (если порода над залом позволяет — глубже)
const DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

static var _mats := {}
static var _meshes := {}

static func _mat(k: String) -> Material:
	if _mats.has(k):
		return _mats[k]
	var m: Material
	match k:
		"shell":
			m = Tex.mat("rock", Color(0.52, 0.49, 0.46), true, 0.28, {"double": true, "roughness": 0.96})
		"floor":
			m = Tex.mat("rock", Color(0.4, 0.38, 0.36), true, 0.45, {"roughness": 0.98})
		"spike":
			m = Tex.mat("rock", Color(0.62, 0.58, 0.52), true, 0.6, {"roughness": 0.8})
		"crystal":
			m = Tex.color_mat(Color(0.62, 0.9, 1.0), {"roughness": 0.08, "metallic": 0.1, "emission": Color(0.25, 0.75, 1.0), "emission_energy": 1.6})
		"crystal_v":
			m = Tex.color_mat(Color(0.8, 0.64, 1.0), {"roughness": 0.08, "metallic": 0.1, "emission": Color(0.6, 0.35, 1.0), "emission_energy": 1.6})
		"cap":
			m = Tex.color_mat(Color(0.35, 0.95, 0.75), {"roughness": 0.5, "emission": Color(0.2, 0.95, 0.65), "emission_energy": 2.2})
		"stem":
			m = Tex.color_mat(Color(0.82, 0.86, 0.78), {"roughness": 0.7, "emission": Color(0.12, 0.3, 0.22), "emission_energy": 0.6})
		"water":
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(0.03, 0.09, 0.11, 0.86)
			wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wm.roughness = 0.04
			wm.metallic = 0.35
			wm.emission_enabled = true
			wm.emission = Color(0.02, 0.07, 0.08)
			m = wm
		"fish":
			m = Tex.color_mat(Color(0.93, 0.9, 0.88), {"roughness": 0.35, "emission": Color(0.25, 0.25, 0.24), "emission_energy": 0.4})
		"bat":
			m = Tex.color_mat(Color(0.12, 0.09, 0.08), {"roughness": 0.9})
		"wing":
			m = Tex.color_mat(Color(0.18, 0.13, 0.12), {"roughness": 0.85, "double": true})
		"timber":
			m = Tex.mat("bark", Color(0.55, 0.42, 0.3), true, 0.6)
		"rail":
			m = Tex.color_mat(Color(0.3, 0.27, 0.25), {"metallic": 0.5, "roughness": 0.55})
		"paper":
			m = Tex.color_mat(Color(0.92, 0.88, 0.76), {"roughness": 0.95, "emission": Color(0.1, 0.09, 0.07), "emission_energy": 0.5})
		_:
			m = Tex.color_mat(Color.MAGENTA)
	_mats[k] = m
	return m


# ---------------- координаты пещеры ----------------
## Локальные координаты: px — вдоль длинной оси зала (штольня и спуск — дальше конца +px), pz — поперёк
static func to_world(c: Dictionary, px: float, pz: float) -> Vector2:
	var r: float = c["rot"]
	return Vector2(float(c["x"]) + px * cos(r) - pz * sin(r), float(c["z"]) + px * sin(r) + pz * cos(r))

static func to_local(c: Dictionary, x: float, z: float) -> Vector2:
	var r: float = c["rot"]
	var dx := x - float(c["x"])
	var dz := z - float(c["z"])
	return Vector2(dx * cos(r) + dz * sin(r), -dx * sin(r) + dz * cos(r))

## Доля радиуса эллипса (1 — у стены), в квадрате
static func q2_of(c: Dictionary, x: float, z: float) -> float:
	var l := to_local(c, x, z)
	var qa := l.x / float(c["a"])
	var qb := l.y / float(c["b"])
	return qa * qa + qb * qb

## Примерная высота свода зала над точкой (без шума поверхности)
static func ceiling(c: Dictionary, x: float, z: float) -> float:
	var l := to_local(c, x, z)
	var qa := l.x / float(c["a"])
	var qb := l.y / float(c["b"])
	var q2 := qa * qa + qb * qb
	if q2 >= 1.0:
		return -INF
	var na: int = c["na"]
	var base: PackedFloat32Array = c["base"]
	var f := fposmod(atan2(qb, qa) / TAU * float(na), float(na))
	var i0 := int(f) % na
	var bse := lerpf(base[i0], base[(i0 + 1) % na], f - floorf(f))
	return bse + (float(c["top"]) - bse) * sqrt(1.0 - q2)

## Часть пещеры над/под точкой (по плану): 0 — нет, 1 — зал, 2 — штольня, 3 — открытый спуск
static func part_at(c: Dictionary, x: float, z: float) -> int:
	var l := to_local(c, x, z)
	var a: float = c["a"]
	if absf(l.y) < float(c["W"]) * 0.5 + 0.2 and l.x > a * 0.9 and l.x < float(c["xE"]) + 0.2:
		return 2 if l.x < float(c["xT"]) else 3
	var qa := l.x / a
	var qb := l.y / float(c["b"])
	return 1 if qa * qa + qb * qb < 1.0 else 0

## Пол штольни и спуска по локальной координате px (px > a)
static func corr_floor(c: Dictionary, px: float) -> float:
	var a: float = c["a"]
	var xT: float = c["xT"]
	var F: PackedFloat32Array = c["F"]
	var L: int = c["L"]
	if px <= a:
		return float(c["fy"])
	if px <= xT:
		return lerpf(float(c["fy"]), F[L], (px - a) / maxf(0.01, xT - a))
	var mf := clampf((float(c["xE"]) - px) / Terrain.CELL, 0.0, float(L))
	var m0 := clampi(floori(mf), 0, L - 1)
	return lerpf(F[m0], F[m0 + 1], mf - float(m0))

## Пол зала в локальных координатах: неровный камень, у входа ровнее, под озером — чаша
static func _hall_floor(c: Dictionary, l: Vector2) -> float:
	var a: float = c["a"]
	var y := 0.24 * (0.5 + 0.5 * sin(l.x * 0.47 + 1.3) * cos(l.y * 0.41 + 0.7)) * (1.0 - smoothstep(a * 0.5, a * 0.9, l.x))
	var lk = c.get("lk")
	if lk is Vector3:
		var lz: float = lk.z
		var d := Vector2(l.x - lk.x, l.y - lk.y).length()
		y *= smoothstep(lz, lz + 2.0, d)
		if d < lz:
			var q := 1.0 - (d / lz) * (d / lz)
			y -= 1.3 * q * q
	return float(c["fy"]) + y

## Высота пола пещеры c в точке (зал, штольня или спуск)
static func floor_y(c: Dictionary, x: float, z: float) -> float:
	var l := to_local(c, x, z)
	if l.x > float(c["a"]) * 0.97 and absf(l.y) < float(c["W"]) * 0.5 + 0.5:
		return corr_floor(c, l.x)
	return _hall_floor(c, l)

## Пещера, в границах которой (по плану) лежит точка: зал, штольня или спуск
static func cave_at(w, p: Vector3) -> Dictionary:
	for c in w.caves:
		var R: float = c["R"]
		if absf(p.x - float(c["x"])) > R or absf(p.z - float(c["z"])) > R:
			continue
		if part_at(c, p.x, p.z) != 0:
			return c
	return {}

## Точка под сводом пещеры c (в зале или штольне, а не на земле над ними и не в открытом спуске)
static func inside_cave(c: Dictionary, p: Vector3) -> bool:
	if c.is_empty():
		return false
	match part_at(c, p.x, p.z):
		1:
			if q2_of(c, p.x, p.z) > 0.9:
				return false
			return p.y < ceiling(c, p.x, p.z) - 0.25 and p.y > float(c["fy"]) - 3.0
		2:
			var l := to_local(c, p.x, p.z)
			var fl := corr_floor(c, l.x)
			return absf(l.y) < float(c["hw"]) + 0.3 and p.y < fl + float(c["Hc"]) and p.y > fl - 1.5
	return false

## Пещера, под сводом которой стоит точка
static func cave_in(w, p: Vector3) -> Dictionary:
	var c := cave_at(w, p)
	if not c.is_empty() and inside_cave(c, p):
		return c
	return {}

## Насколько темно в точке: 0 — снаружи и в открытом спуске, дальше по штольне темнее, 1 — в глубине зала
static func darkness(w, p: Vector3) -> float:
	var c := cave_in(w, p)
	if c.is_empty():
		return 0.0
	var a: float = c["a"]
	var l := to_local(c, p.x, p.z)
	var k := 1.0 - smoothstep(a * 0.25, float(c["xT"]), l.x)
	return k * (1.0 if String(c["type"]) == "cave" else 0.88)

## Земля под точкой с учётом пещер: в спуске, штольне и зале (ниже поверхности) — их пол, иначе — рельеф
static func ground_y(w, p: Vector3) -> float:
	var hh: float = w.h(p.x, p.z)
	if w.caves.is_empty() or p.y > hh - 0.5:
		return hh
	var c := cave_at(w, p)
	if c.is_empty():
		return hh
	return floor_y(c, p.x, p.z)

## Точка над открытым спуском в пещеру (там нет рельефа — машины туда не едут)
static func in_hole(w, x: float, z: float) -> bool:
	var c := cave_at(w, Vector3(x, 0, z))
	return not c.is_empty() and part_at(c, x, z) == 3

## Рядом с пещерой (зал, штольня или спуск ближе margin) — сюда не ставим другое
static func near_cave(w, x: float, z: float, margin: float) -> bool:
	for c in w.caves:
		if Vector2(x - float(c["x"]), z - float(c["z"])).length() < float(c["a"]) + margin:
			return true
		var l := to_local(c, x, z)
		if l.x > float(c["a"]) - margin and l.x < float(c["xE"]) + margin and absf(l.y) < float(c["W"]) * 0.5 + margin:
			return true
	return false

## Подземное озеро под точкой (для удочки): {} — нет
static func lake_at(w, x: float, z: float) -> Dictionary:
	for c in w.caves:
		var lk: Dictionary = c.get("lake", {})
		if lk.is_empty():
			continue
		if Vector2(x - float(lk["x"]), z - float(lk["z"])).length() < float(lk["r"]) - 0.3:
			return lk
	return {}

## Ближайший свет к точке (огонь, факел, лампа, фонарик, хрустальный светильник) или Vector3.INF
static func light_near(g, p: Vector3, r: float = LIGHT_R) -> Vector3:
	for q in g.light_points():
		var v: Vector3 = q
		if v.distance_to(p) < r:
			return v
	for f in g.world.fires:
		var fv: Vector3 = f
		if fv.distance_to(p) < r + 1.5:
			return fv
	return Vector3.INF

## Куда побрести пещернику: случайная точка в зале его пещеры (null — пещеры нет)
static func wander_point(w, home: Vector3):
	var c := cave_at(w, home)
	if c.is_empty():
		return null
	var lk = c.get("lk")
	for t in 12:
		var th := randf() * TAU
		var q := sqrt(randf()) * 0.7
		var px := cos(th) * q * float(c["a"])
		if px > float(c["a"]) * 0.55:
			continue
		var pz := sin(th) * q * float(c["b"])
		if lk is Vector3 and Vector2(px - lk.x, pz - lk.y).length() < lk.z + 0.8:
			continue
		var wp := to_world(c, px, pz)
		return Vector3(wp.x, floor_y(c, wp.x, wp.y), wp.y)
	return null

# ---------------- генерация ----------------
static func scatter(w) -> void:
	var t0 := Time.get_ticks_msec()
	var r := RandomNumberGenerator.new()
	r.seed = int(w.seed_v) * 31 + 7
	w.caves = []
	var idx := _obstacles(w)
	var sizes := [[21.0, 13.0, 9.0], [17.0, 11.0, 8.0]]
	for k in BIG_N:
		var s: Array = sizes[k]
		var c := _find(w, r, idx, "cave", s[0], s[1], s[2], 3000)
		if c.is_empty():
			continue
		c["name"] = "Большая пещера" if k == 0 else "Пещера"
		c["idx"] = k
		w.caves.append(c)
	for k in SMALL_N:
		var c2 := _find(w, r, idx, "grotto", r.randf_range(7.5, 9.0), r.randf_range(5.5, 6.5), r.randf_range(4.3, 5.0), 1600)
		if c2.is_empty():
			continue
		c2["name"] = "Грот"
		c2["idx"] = BIG_N + k
		w.caves.append(c2)
	var cells: Array = []
	for c in w.caves:
		_build(w, c, r)
		cells.append_array(c["cells"])
	# все спуски — одной пересборкой рельефа
	w.terrain.punch(cells)
	print("  пещеры: %d за %d мс" % [w.caves.size(), Time.get_ticks_msec() - t0])

## Препятствия по клеткам 16 м: деревья, камни, кусты, руда, ящики, постройки — спуск на них не прорезаем
static func _obstacles(w) -> Dictionary:
	var idx := {}
	var put := func(p: Vector3) -> void:
		var key := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
		if not idx.has(key):
			idx[key] = []
		idx[key].append(p)
	for ch in w.root.get_children():
		if not (ch is MultiMeshInstance3D):
			continue
		var mmi := ch as MultiMeshInstance3D
		if mmi.multimesh == null or is_equal_approx(mmi.visibility_range_end, 85.0):
			continue     # трава — её просто спрячем
		var mm := mmi.multimesh
		for i in mm.instance_count:
			put.call(mmi.transform * mm.get_instance_transform(i).origin)
	for e in w.harvest_all:
		put.call(e["pos"])
	for it in w.interactables:
		if String(it["type"]) == "collect" and String(it.get("kind", "")) != "oil_seep":
			continue     # мелочь на земле — опустим на пол спуска
		var p = it.get("pos")
		if p is Vector3:
			put.call(p)
	return idx

## Мешает ли что-то открытому спуску (с запасом по краям)
static func _trench_blocked(idx: Dictionary, c: Dictionary) -> bool:
	var x0 := float(c["xT"]) - 2.0
	var x1 := float(c["xE"]) + 3.0
	var hz := float(c["W"]) * 0.5 + 2.5
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for px in [x0, x1]:
		for pz in [-hz, hz]:
			var q := to_world(c, px, pz)
			mn = Vector2(minf(mn.x, q.x), minf(mn.y, q.y))
			mx = Vector2(maxf(mx.x, q.x), maxf(mx.y, q.y))
	for kx in range(floori(mn.x / 16.0), floori(mx.x / 16.0) + 1):
		for kz in range(floori(mn.y / 16.0), floori(mx.y / 16.0) + 1):
			for p in idx.get(Vector2i(kx, kz), []):
				var l := to_local(c, p.x, p.z)
				if l.x > x0 and l.x < x1 and absf(l.y) < hz:
					return true
	return false

## Вершина сетки рельефа на спуске: m — ряд от входа вглубь, n — поперёк (0 — со стороны pz < 0)
static func _tv(c: Dictionary, m: int, n: int) -> Vector2i:
	var ds: Vector2i = c["ds"]
	var dt: Vector2i = c["dt"]
	return Vector2i(int(c["i0"]) + m * ds.x + n * dt.x, int(c["j0"]) + m * ds.y + n * dt.y)

static func _th(w, v: Vector2i) -> float:
	return w.terrain.h[v.y * Terrain.N + v.x]

static func _tp(c: Dictionary, m: int, n: int, y: float) -> Vector3:
	var v := _tv(c, m, n)
	var p := Terrain.vert_xz(v.x, v.y)
	return Vector3(p.x, y, p.y)

## Высота свода купола (без шума) на доле радиуса q — над полом зала
static func _dome_rel(c: Dictionary, q: float) -> float:
	return -SINK + (float(c["H"]) + SINK) * sqrt(maxf(0.0, 1.0 - q * q))

static func _find(w, r: RandomNumberGenerator, idx: Dictionary, type: String, a: float, b: float, H: float, tries: int) -> Dictionary:
	var big := type == "cave"
	var T: Terrain = w.terrain
	var R := Terrain.ISLAND_RADIUS
	var CELL := Terrain.CELL
	var Wc := 2 if big else 1
	var W := float(Wc) * CELL
	var na := 48 if big else 40
	var ne := 12 if big else 8
	var ew := 2
	var eh := 5 if big else 4
	var th0 := TAU * float(ew) / float(na)
	var dph := (PI / 2.0) / float(ne)
	var hw := minf(b * sin(th0), W * 0.5 - 0.2)
	var yeh := (H + SINK) * sin(float(eh) * dph) - SINK     # верх проёма купола над полом
	var Hs := yeh * 0.8
	var Hc := yeh + 0.3
	var best := {}
	var best_s := -INF
	for pass_i in 3:
		for t in tries:
			var ang := r.randf() * TAU
			var d := sqrt(r.randf()) * R * 0.85
			var ex := cos(ang) * d
			var ez := sin(ang) * d
			var bm: int = T.biome(ex, ez)
			if bm == Terrain.B_BEACH:
				continue
			if big:
				if pass_i == 0 and bm != Terrain.B_MOUNT:
					continue
				if pass_i == 1 and bm != Terrain.B_MOUNT and bm != Terrain.B_SNOW and bm != Terrain.B_FOREST:
					continue
			elif pass_i == 0 and bm == Terrain.B_MOUNT:
				continue
			var i0 := roundi((ex + Terrain.WORLD_SIZE / 2.0) / CELL)
			var j0 := roundi((ez + Terrain.WORLD_SIZE / 2.0) / CELL)
			if i0 < 12 or j0 < 12 or i0 > Terrain.GRID - 12 or j0 > Terrain.GRID - 12:
				continue
			var he: float = T.h[j0 * Terrain.N + i0]
			if he < 2.8:
				continue
			# спуск идёт в гору: из четырёх сторон — та, где склон поднимается сильнее
			var bd := -1
			var rise := -INF
			for k in 4:
				var dv: Vector2i = DIRS[k]
				var hv: float = T.h[(j0 + dv.y * 4) * Terrain.N + i0 + dv.x * 4]
				if hv - he > rise:
					rise = hv - he
					bd = k
			if rise < (1.5 if pass_i == 0 else 0.3):
				continue
			var ds: Vector2i = DIRS[bd]
			var c := {"type": type, "i0": i0, "j0": j0, "ds": ds, "dt": Vector2i(ds.y, -ds.x), "Wc": Wc, "W": W,
				"a": a, "b": b, "H": H, "na": na, "ne": ne, "ew": ew, "eh": eh, "hw": hw, "Hs": Hs, "Hc": Hc}
			# открытый спуск: ряды клеток, пол уходит вниз, пока над проёмом штольни не наберётся толща породы
			var h_avg := 0.0
			for n in Wc + 1:
				h_avg += _th(w, _tv(c, 0, n))
			h_avg /= float(Wc + 1)
			var F := PackedFloat32Array([h_avg])
			var L := 0
			for m in range(1, 8):
				var fm := h_avg - T_SLOPE * float(m) * CELL
				var mn := INF
				for n in Wc + 1:
					mn = minf(mn, _th(w, _tv(c, m, n)))
				if mn < fm + 0.4:
					break
				F.append(fm)
				if m >= 2 and mn - fm >= Hc + 1.4:
					L = m
					break
			if L == 0:
				continue
			c["L"] = L
			c["F"] = F
			var inward := Vector2(float(ds.x), float(ds.y))
			c["rot"] = atan2(-inward.y, -inward.x)
			var pe := (Terrain.vert_xz(_tv(c, L, 0).x, _tv(c, L, 0).y) + Terrain.vert_xz(_tv(c, L, Wc).x, _tv(c, L, Wc).y)) * 0.5
			# зал: насколько глубоко — по рельефу над ним; штольня — от конца спуска до зала
			var Lt: float = TUN_MIN[0 if big else 1]
			var fy := 0.0
			var good := false
			for it in 6:
				var cen := pe + inward * (Lt + a)
				c["x"] = cen.x
				c["z"] = cen.y
				var fmax := INF
				for gi in 9:
					for gj in 9:
						var px := lerpf(-1.08, 1.08, gi / 8.0)
						var pz := lerpf(-1.08, 1.08, gj / 8.0)
						var q := sqrt(px * px + pz * pz)
						if q > 1.08:
							continue
						var wp := to_world(c, px * a, pz * b)
						fmax = minf(fmax, float(w.h(wp.x, wp.y)) - ROOF - _dome_rel(c, minf(q, 1.0)))
				fy = minf(fmax, F[L] - TUN_DESC * Lt)
				var need := (F[L] - fy) / TUN_SLOPE
				if need <= Lt + 0.05:
					good = true
					break
				Lt = need
			if not good or fy < 1.6 or Lt > float(TUN_MAX[0 if big else 1]):
				continue
			c["fy"] = fy
			c["Lt"] = Lt
			c["xT"] = a + Lt
			c["xE"] = a + Lt + float(L) * CELL
			c["R"] = float(c["xE"]) + W + 2.0
			# над штольнёй — толща породы
			var bad := false
			var ns := maxi(9, ceili(Lt / 2.5) + 1)
			for s in ns:
				var px2 := lerpf(a, float(c["xT"]), float(s) / float(ns - 1))
				for pz2 in [-hw - 0.5, 0.0, hw + 0.5]:
					var wp2 := to_world(c, px2, pz2)
					if float(w.h(wp2.x, wp2.y)) < corr_floor(c, px2) + Hc + 1.2:
						bad = true
			if bad:
				continue
			if w._mon_gap(float(c["x"]), float(c["z"])) < a + 20.0 or w._mon_gap(ex, ez) < 22.0:
				continue
			var far := true
			for o in w.caves:
				if Vector2(float(o["x"]) - float(c["x"]), float(o["z"]) - float(c["z"])).length() < (120.0 if big else 75.0):
					far = false
					break
				if Vector2(float(o["ex"]) - ex, float(o["ez"]) - ez).length() < 50.0:
					far = false
					break
			if far:
				for o in w.islets:
					if Vector2(float(o["x"]) - float(c["x"]), float(o["z"]) - float(c["z"])).length() < 60.0:
						far = false
						break
			if not far:
				continue
			if _trench_blocked(idx, c):
				continue
			var sc := -float(L) * 0.5 - maxf(0.0, Lt - float(TUN_MIN[0 if big else 1]) * 1.4) * 0.12 + r.randf() * 1.5 + (2.0 if bm == Terrain.B_MOUNT else 0.0)
			if sc > best_s:
				best_s = sc
				var ent := to_world(c, float(c["xE"]), 0.0)
				c["ex"] = ent.x
				c["ez"] = ent.y
				best = c
		if not best.is_empty():
			break
	return best

## Вершина купола зала (у проёма — без шума, чтобы штольня сходилась с ним ровно)
static func _vert(c: Dictionary, nz: FastNoiseLite, i: int, j: int) -> Vector3:
	var na: int = c["na"]
	var ne: int = c["ne"]
	var ew: int = c["ew"]
	var eh: int = c["eh"]
	var ii := posmod(i, na)
	var th := TAU * float(ii) / float(na)
	var ph := (PI / 2.0) * float(j) / float(ne)
	var dir := Vector3(cos(ph) * cos(th), sin(ph), cos(ph) * sin(th))
	var dcol := ii if ii < na / 2 else ii - na
	var damp := maxf(clampf((absf(float(dcol)) - float(ew)) / 2.0, 0.0, 1.0), clampf(float(j - eh) / 2.0, 0.0, 1.0))
	var n := 1.0 + (0.04 if j == 0 else 0.11) * nz.get_noise_3dv(dir * 3.0) * damp
	var px := float(c["a"]) * cos(ph) * cos(th) * n
	var pz := float(c["b"]) * cos(ph) * sin(th) * n
	var bse := float(c["fy"]) - SINK
	var y := bse + (float(c["H"]) + SINK) * sin(ph) * (1.0 + (n - 1.0) * 0.6)
	var wp := to_world(c, px, pz)
	return Vector3(wp.x, y, wp.y)

static func _open(c: Dictionary, i: int, j: int) -> bool:
	var na: int = c["na"]
	var ii := posmod(i, na)
	var d := ii if ii < na / 2 else ii - na
	return j < int(c["eh"]) and d >= -int(c["ew"]) and d < int(c["ew"])

## Меш и коллизия из списка треугольников
static func _solid(node: Node3D, faces: PackedVector3Array, mat: Material, shadow: bool) -> void:
	if faces.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in faces:
		st.add_vertex(v)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)
	node.add_child(body)

static func _quad(f: PackedVector3Array, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	f.append(p0)
	f.append(p1)
	f.append(p2)
	f.append(p0)
	f.append(p2)
	f.append(p3)

static func _build(w, c: Dictionary, r: RandomNumberGenerator) -> void:
	var big := String(c["type"]) == "cave"
	var a: float = c["a"]
	var b: float = c["b"]
	var na: int = c["na"]
	var ne: int = c["ne"]
	var fy: float = c["fy"]
	var base := PackedFloat32Array()
	for i in na:
		base.append(fy - SINK)
	c["base"] = base
	c["top"] = fy + float(c["H"])
	var nz := FastNoiseLite.new()
	nz.seed = r.randi()
	nz.frequency = 0.8
	var node := Node3D.new()
	node.name = "Cave%d" % int(c["idx"])
	w.root.add_child(node)
	c["node"] = node
	c["used"] = []
	# логово пещерника и озеро занимают место заранее (пол зала знает про чашу озера)
	(c["used"] as Array).append(Vector3(-a * 0.55, 0.0, 2.5))
	if big and int(c["idx"]) == 0:
		_pick_lake(c, r)
	# --- купол зала: внутренняя оболочка с проёмом в сторону штольни ---
	var vin := PackedVector3Array()
	for j in ne + 1:
		for i in na:
			vin.append(_vert(c, nz, i, j))
	c["vin"] = vin
	var faces := PackedVector3Array()
	for j in ne:
		for i in na:
			if _open(c, i, j):
				continue
			var a0: Vector3 = vin[j * na + posmod(i, na)]
			var a1: Vector3 = vin[j * na + posmod(i + 1, na)]
			var a2: Vector3 = vin[(j + 1) * na + posmod(i + 1, na)]
			var a3: Vector3 = vin[(j + 1) * na + posmod(i, na)]
			faces.append(a0)
			faces.append(a2)
			faces.append(a1)
			faces.append(a0)
			faces.append(a3)
			faces.append(a2)
	_solid(node, faces, _mat("shell"), true)
	_tunnel(w, c, node)
	_floor(w, c, node)
	_hide_grass(w, c)
	_lower_collect(w, c)
	# точки для содержимого: внутренние вершины свода (на них висят сталактиты, сидят мыши)
	var roof_pts: Array = []
	var wall_pts: Array = []
	for j in range(1, ne):
		for i in na:
			var v: Vector3 = vin[j * na + i]
			var l := to_local(c, v.x, v.z)
			if j >= ne / 3:
				roof_pts.append(v)
			elif j <= 2 and not _open(c, i, j) and l.x < a * 0.7:
				wall_pts.append(v)
	_spikes(w, c, r, roof_pts, node)
	var mb := Monuments.new(w, {"type": "cave_" + String(c["type"]), "x": c["x"], "z": c["z"], "rot": -float(c["rot"]),
		"baseY": floor_y(c, float(c["x"]), float(c["z"])), "r": a, "name": c["name"]})
	c["mb"] = mb
	# --- содержимое ---
	var lights: Array = []
	var n_cr := 3 if big else 1
	for k in n_cr:
		if wall_pts.is_empty():
			break
		var wp: Vector3 = wall_pts[r.randi() % wall_pts.size()]
		lights.append(_crystal_cluster(w, c, r, wp, node, k % 2 == 1))
	var ores := [["crystal", 0.0]] if not big else [["crystal", 0.0], ["crystal", 0.0], ["metal", 0.0], ["metal", 0.0], ["sulfur", 0.0], ["crystal", 0.0], ["metal", 0.0]]
	if not big:
		ores.append([["metal", "sulfur", "crystal"][r.randi() % 3], 0.0])
	for o in ores:
		var lp := _spot(c, r, 0.3, 0.72, 2.2, 0.55)
		if lp == Vector2.INF:
			continue
		var wp2 := to_world(c, lp.x, lp.y)
		_ore(w, c, String(o[0]), wp2.x, wp2.y, r.randf_range(0.85, 1.15) * (1.0 if big else 0.9), r)
	for k in (7 if big else 3):
		var lp2 := _spot(c, r, 0.55, 0.85, 1.0, 0.75)
		if lp2 == Vector2.INF:
			continue
		var wp3 := to_world(c, lp2.x, lp2.y)
		_mushroom(w, c, wp3.x, wp3.y, r.randf() * TAU)
	if big:
		if int(c["idx"]) == 0:
			_lake(w, c, r, node)
			_camp(w, c, r, mb, true)
		else:
			_camp(w, c, r, mb, false)
		_supports(w, c, mb)
	elif r.randf() < 0.6:
		var lp3 := _spot(c, r, 0.2, 0.6, 1.5, 0.3)
		if lp3 != Vector2.INF:
			_mb_crate(w, c, mb, lp3, r.randf() * TAU, "barrel" if r.randf() < 0.5 else "wood", "cave", "Тайник в гроте")
	mb.finish()
	c["lights"] = lights
	# пещерник живёт в глубине зала
	var lair := to_world(c, -a * 0.55, 0.0)
	c["lair"] = Vector3(lair.x, floor_y(c, lair.x, lair.y) + 0.3, lair.y)
	var mouth := to_world(c, float(c["xE"]) + 3.5, 0.0)
	c["mouth"] = Vector3(mouth.x, w.h(mouth.x, mouth.y), mouth.y)
	var inner := to_world(c, a * 0.2, 0.0)
	c["inner"] = Vector3(inner.x, floor_y(c, inner.x, inner.y), inner.y)
	var tun := to_world(c, (a + float(c["xT"])) * 0.5, 0.0)
	c["tunnel"] = Vector3(tun.x, corr_floor(c, (a + float(c["xT"])) * 0.5), tun.y)
	c["lurk_cd"] = 0.0
	c["r"] = a

## Место для озера в глубине большого зала: Vector3(px, pz, радиус чаши) в c["lk"]
static func _pick_lake(c: Dictionary, r: RandomNumberGenerator) -> void:
	var a: float = c["a"]
	var b: float = c["b"]
	var Rb := 4.4
	for t in 40:
		var lp := Vector2(r.randf_range(-0.6, -0.15) * a, r.randf_range(-0.3, 0.3) * b)
		var qa := (absf(lp.x) + Rb + 1.5) / a
		var qb := (absf(lp.y) + Rb + 1.5) / b
		if qa * qa + qb * qb > 1.0:
			continue
		var ok := true
		for u in c["used"]:
			var uv: Vector3 = u
			if Vector2(uv.x, uv.y).distance_to(lp) < uv.z + Rb + 0.5:
				ok = false
				break
		if ok:
			c["lk"] = Vector3(lp.x, lp.y, Rb)
			(c["used"] as Array).append(Vector3(lp.x, lp.y, Rb + 0.8))
			return

## Профиль штольни (pz, высота над полом) для вершины (i, j) края проёма купола
static func _prof(c: Dictionary, i: int, j: int) -> Vector2:
	var ew: int = c["ew"]
	var eh: int = c["eh"]
	var hw: float = c["hw"]
	var Hs: float = c["Hs"]
	var Hc: float = c["Hc"]
	if j == 0:
		return Vector2(hw * clampf(float(i) / float(ew), -1.0, 1.0), -1.0)
	if absi(i) == ew and j < eh:
		return Vector2(signf(float(i)) * hw, Hs * float(j - 1) / float(maxi(1, eh - 1)))
	var t := float(i) / float(ew)
	return Vector2(hw * t, Hs + (Hc - Hs) * (1.0 - t * t))

## Штольня от проёма купола к концу открытого спуска, сам спуск (пол, стены, торец) и клетки рельефа под дыру
static func _tunnel(w, c: Dictionary, node: Node3D) -> void:
	var big := String(c["type"]) == "cave"
	var a: float = c["a"]
	var na: int = c["na"]
	var ew: int = c["ew"]
	var eh: int = c["eh"]
	var hw: float = c["hw"]
	var xT: float = c["xT"]
	var L: int = c["L"]
	var Wc: int = c["Wc"]
	var F: PackedFloat32Array = c["F"]
	var vin: PackedVector3Array = c["vin"]
	var CELL := Terrain.CELL
	# обход края проёма: левая сторона вверх, верх, правая вниз, низ обратно
	var loop: Array = []
	for j in range(0, eh + 1):
		loop.append(Vector2i(-ew, j))
	for i in range(-ew + 1, ew + 1):
		loop.append(Vector2i(i, eh))
	for j in range(eh - 1, -1, -1):
		loop.append(Vector2i(ew, j))
	for i in range(ew - 1, -ew, -1):
		loop.append(Vector2i(i, 0))
	var P := loop.size()
	var Hc0: float = c["Hc"]
	var seed_k := float(int(c["idx"]) * 17 + 3)
	var ring_at := func(px: float) -> PackedVector3Array:
		var fl := corr_floor(c, px)
		var taper := clampf((px - a - 0.5) / 2.5, 0.0, 1.0) * clampf((xT - px) / 2.5, 0.0, 1.0)
		var out := PackedVector3Array()
		for e in loop:
			var pr := _prof(c, e.x, e.y)
			if e.y >= 1 and taper > 0.0:
				# камень: стены и свод то выпирают, то уходят вглубь
				var hn := sin(px * 1.37 + float(e.x) * 2.1 + float(e.y) * 1.3 + seed_k) * 0.6 + sin(px * 0.53 - float(e.y) * 0.7 + seed_k * 0.3) * 0.4
				var outw := Vector2(signf(pr.x) if absi(e.x) == int(c["ew"]) else pr.x / maxf(0.01, hw), (pr.y / Hc0) if e.y >= int(c["eh"]) else 0.0)
				pr += outw * hn * 0.32 * taper
			var q := to_world(c, px, pr.x)
			out.append(Vector3(q.x, fl + pr.y, q.y))
		return out
	var rings: Array = []
	var edge := PackedVector3Array()
	for e in loop:
		edge.append(vin[e.y * na + posmod(e.x, na)])
	rings.append(edge)
	var xs: Array = [a + 0.5]
	var nseg := maxi(1, ceili((xT - a - 0.5) / 2.0))
	for s in range(1, nseg + 1):
		xs.append(lerpf(a + 0.5, xT, float(s) / float(nseg)))
	for px in xs:
		rings.append(ring_at.call(px))
	var tube := PackedVector3Array()
	for k in rings.size() - 1:
		var r0: PackedVector3Array = rings[k]
		var r1: PackedVector3Array = rings[k + 1]
		for q in P:
			var q1 := (q + 1) % P
			_quad(tube, r0[q], r0[q1], r1[q1], r1[q])
	_solid(node, tube, _mat("shell"), true)
	# пол штольни: от зала (чуть ниже его пола) до конца спуска
	var flo := PackedVector3Array()
	var fxs: Array = [a - 1.5]
	fxs.append_array(xs)
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for k in fxs.size():
		var px2: float = fxs[k]
		var fl2 := corr_floor(c, px2) - (0.03 if px2 <= a + 0.6 else 0.0)
		var ql := to_world(c, px2, -hw - 0.05)
		var qr := to_world(c, px2, hw + 0.05)
		var pl := Vector3(ql.x, fl2, ql.y)
		var pr := Vector3(qr.x, fl2, qr.y)
		if k > 0:
			_quad(flo, prev_l, pl, pr, prev_r)
		prev_l = pl
		prev_r = pr
	# --- открытый спуск: пол по вершинам сетки, стены по краям дыры, торец с проёмом штольни ---
	var fv := func(m: int, n: int) -> Vector3:
		if m == 0:
			return _tp(c, 0, n, _th(w, _tv(c, 0, n)))
		return _tp(c, m, n, F[m])
	for m in L:
		for n in Wc:
			_quad(flo, fv.call(m, n), fv.call(m, n + 1), fv.call(m + 1, n + 1), fv.call(m + 1, n))
	_solid(node, flo, _mat("floor"), false)
	var walls := PackedVector3Array()
	var dt: Vector2i = c["dt"]
	for side in [0, Wc]:
		var inw := Vector3(float(dt.x), 0, float(dt.y)) * (1.0 if side == 0 else -1.0)
		var cols: Array = []
		for m in L + 1:
			var top := _tp(c, m, side, _th(w, _tv(c, m, side)))
			var bot: Vector3 = fv.call(m, side)
			var col := PackedVector3Array()
			var hgt := top.y - bot.y
			for k in 4:
				var p := bot.lerp(top, float(k) / 3.0)
				if k == 1 or k == 2:
					var hsh := fposmod(sin(float(m * 7 + k * 13 + side * 3 + int(c["idx"]) * 5) * 43758.5453), 1.0)
					p += inw * hsh * 0.45 * clampf(hgt / 2.5, 0.0, 1.0)
				col.append(p)
			cols.append(col)
		for m in L:
			var c0: PackedVector3Array = cols[m]
			var c1: PackedVector3Array = cols[m + 1]
			for k in 3:
				_quad(walls, c0[k], c1[k], c1[k + 1], c0[k + 1])
	# торец: между краем дыры (низ — пол, верх — рельеф) и аркой штольни
	var A := PackedVector3Array()
	A.append(_tp(c, L, 0, F[L]))
	for n in Wc + 1:
		A.append(_tp(c, L, n, _th(w, _tv(c, L, n))))
	A.append(_tp(c, L, Wc, F[L]))
	var B := PackedVector3Array()
	var last: PackedVector3Array = rings[rings.size() - 1]
	for q in P:
		var e: Vector2i = loop[q]
		if e.y >= 1:
			B.append(last[q])
	_zip(walls, A, B)
	_solid(node, walls, _mat("shell"), true)
	# крепь в штольне большой пещеры: стойки и перекладины, у входа — рама потолще
	if big:
		var parts: Array = []
		var tim := _mat("timber")
		var bx := Models.box(Vector3.ONE)
		var Hs: float = c["Hs"]
		var px3 := xT - 0.4
		while px3 > a + 1.5:
			var fl3 := corr_floor(c, px3)
			var thick := 0.32 if px3 > xT - 1.0 else 0.22
			var yb := Basis(Vector3.UP, -float(c["rot"]))
			for sd in [-1.0, 1.0]:
				var q3 := to_world(c, px3, sd * (hw - 0.3))
				parts.append([bx, Transform3D(yb * Basis.from_scale(Vector3(thick, Hs + 0.1, thick)), Vector3(q3.x, fl3 + (Hs + 0.1) * 0.5, q3.y)), tim])
			var qm := to_world(c, px3, 0.0)
			parts.append([bx, Transform3D(yb * Basis.from_scale(Vector3(thick, thick, hw * 2.0 - 0.2)), Vector3(qm.x, fl3 + Hs, qm.y)), tim])
			px3 -= 3.2
		if not parts.is_empty():
			var mi := MeshInstance3D.new()
			mi.mesh = Models.merge(parts)
			node.add_child(mi)
	# клетки рельефа над открытым спуском
	var cells: Array = []
	for m in L:
		for n in Wc:
			var v0 := _tv(c, m, n)
			var v1 := _tv(c, m + 1, n + 1)
			cells.append(Vector2i(mini(v0.x, v1.x), mini(v0.y, v1.y)))
	c["cells"] = cells

## Полоса треугольников между двумя ломаными с общими концами по краям (обе идут слева направо)
static func _zip(f: PackedVector3Array, A: PackedVector3Array, B: PackedVector3Array) -> void:
	var la := PackedFloat32Array([0.0])
	for i in range(1, A.size()):
		la.append(la[i - 1] + A[i].distance_to(A[i - 1]))
	var lb := PackedFloat32Array([0.0])
	for i in range(1, B.size()):
		lb.append(lb[i - 1] + B[i].distance_to(B[i - 1]))
	var ta := maxf(0.001, la[la.size() - 1])
	var tb := maxf(0.001, lb[lb.size() - 1])
	var i := 0
	var j := 0
	while i < A.size() - 1 or j < B.size() - 1:
		if j >= B.size() - 1 or (i < A.size() - 1 and la[i + 1] / ta < lb[j + 1] / tb):
			f.append(A[i])
			f.append(A[i + 1])
			f.append(B[j])
			i += 1
		else:
			f.append(A[i])
			f.append(B[j + 1])
			f.append(B[j])
			j += 1
## Свободное место на полу (локально): q — доля радиуса, rad — радиус занятого места, front — не ближе ко входу, чем front·a
static func _spot(c: Dictionary, r: RandomNumberGenerator, qmin: float, qmax: float, rad: float, front: float) -> Vector2:
	var a: float = c["a"]
	var b: float = c["b"]
	var used: Array = c["used"]
	for t in 40:
		var th := r.randf() * TAU
		var q := sqrt(r.randf_range(qmin * qmin, qmax * qmax))
		var p := Vector2(cos(th) * q * a, sin(th) * q * b)
		if p.x > front * a:
			continue
		# дорожка от входа в глубину остаётся свободной
		if absf(p.y) < 1.4 and p.x > -a * 0.3 and rad > 1.2:
			continue
		var ok := true
		for u in used:
			var uv: Vector3 = u
			if Vector2(uv.x, uv.y).distance_to(p) < uv.z + rad:
				ok = false
				break
		if ok:
			used.append(Vector3(p.x, p.y, rad))
			return p
	return Vector2.INF


## Каменный пол зала (с коллизией): неровный, под озером — чаша
static func _floor(w, c: Dictionary, node: Node3D) -> void:
	var big := String(c["type"]) == "cave"
	var na := 56 if big else 32
	var nr := 16 if big else 7
	var pts := []
	for k in nr + 1:
		var q := float(k) / float(nr)
		var ring := []
		for i in na:
			var th := TAU * i / na
			var lp := Vector2(cos(th) * q * float(c["a"]), sin(th) * q * float(c["b"]))
			var wp := to_world(c, lp.x, lp.y)
			ring.append(Vector3(wp.x, _hall_floor(c, lp), wp.y))
			if k == 0:
				break
		pts.append(ring)
	var f := PackedVector3Array()
	for k in nr:
		for i in na:
			var i1 := (i + 1) % na
			# лицевая сторона в Godot — обход по часовой стрелке, если смотреть сверху
			if k == 0:
				f.append(pts[0][0])
				f.append(pts[1][i])
				f.append(pts[1][i1])
				continue
			var p0: Vector3 = pts[k][i]
			var p1: Vector3 = pts[k][i1]
			var p2: Vector3 = pts[k + 1][i1]
			var p3: Vector3 = pts[k + 1][i]
			f.append(p0)
			f.append(p3)
			f.append(p2)
			f.append(p0)
			f.append(p2)
			f.append(p1)
	_solid(node, f, _mat("floor"), false)

## Открытый спуск: трава в нём не растёт (в дыре рельефа её стебли висели бы в воздухе)
static func _in_trench(c: Dictionary, x: float, z: float, pad: float) -> bool:
	var l := to_local(c, x, z)
	return l.x > float(c["xT"]) - pad and l.x < float(c["xE"]) + pad and absf(l.y) < float(c["W"]) * 0.5 + pad

static func _hide_grass(w, c: Dictionary) -> void:
	var R: float = c["R"]
	var box := AABB(Vector3(float(c["x"]) - R, -100.0, float(c["z"]) - R), Vector3(R * 2.0, 400.0, R * 2.0))
	for ch in w.root.get_children():
		if not (ch is MultiMeshInstance3D):
			continue
		var mmi := ch as MultiMeshInstance3D
		if mmi.multimesh == null or not is_equal_approx(mmi.visibility_range_end, 85.0):
			continue
		var mm := mmi.multimesh
		if not mm.get_aabb().intersects(box):
			continue
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			var o := mmi.transform * t.origin
			if _in_trench(c, o.x, o.z, 0.8):
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), t.origin - Vector3(0, 2, 0)))

## Мелочь, что лежала на земле над спуском, опускается на его пол
static func _lower_collect(w, c: Dictionary) -> void:
	for it in w.interactables:
		var p = it.get("pos")
		if not (p is Vector3) or not _in_trench(c, p.x, p.z, 0.4):
			continue
		var l := to_local(c, p.x, p.z)
		var dy: float = corr_floor(c, l.x) - float(w.h(p.x, p.z))
		it["pos"] = p + Vector3(0, dy, 0)
		var nd = it.get("node")
		if nd is Node3D and is_instance_valid(nd):
			(nd as Node3D).position.y += dy

## Сталактиты со свода и сталагмиты на полу — одним мешем
static func _spikes(w, c: Dictionary, r: RandomNumberGenerator, roof_pts: Array, node: Node3D) -> void:
	var big := String(c["type"]) == "cave"
	var parts: Array = []
	var m := _mat("spike")
	var cones := []
	for k in 4:
		cones.append(Models.cyl(0.0, 0.12 + k * 0.07, 1.0, 7))
	for k in (34 if big else 10):
		if roof_pts.is_empty():
			break
		var v: Vector3 = roof_pts[r.randi() % roof_pts.size()]
		var len := r.randf_range(0.6, 2.4 if big else 1.4)
		var fly: float = floor_y(c, v.x, v.z)
		len = minf(len, (v.y - fly) * 0.4)
		if len < 0.3:
			continue
		var cone: Mesh = cones[r.randi() % cones.size()]
		var bs := Basis(Vector3.RIGHT, PI).scaled(Vector3(1.0, len, 1.0))
		parts.append([cone, Transform3D(bs, v + Vector3(0, 0.35 - len * 0.5, 0)), m])
		if r.randf() < 0.35:
			parts.append([cones[0], Transform3D(Basis(Vector3.RIGHT, PI).scaled(Vector3(0.6, len * 0.5, 0.6)), v + Vector3(r.randf_range(-0.3, 0.3), 0.3 - len * 0.25, r.randf_range(-0.3, 0.3))), m])
	for k in (16 if big else 5):
		var lp := Vector2(r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0))
		if lp.length() > 0.85 or lp.length() < 0.35:
			continue
		if absf(lp.y) < 0.2 and lp.x > -0.3:
			continue     # проход свободен
		var lkv = c.get("lk")
		if lkv is Vector3 and Vector2(lp.x * float(c["a"]) - lkv.x, lp.y * float(c["b"]) - lkv.y).length() < lkv.z + 1.0:
			continue
		var wp := to_world(c, lp.x * float(c["a"]), lp.y * float(c["b"]))
		var hh := r.randf_range(0.4, 1.3 if big else 0.8)
		var cone2: Mesh = cones[1 + r.randi() % 3]
		parts.append([cone2, Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, hh, 1.2)), Vector3(wp.x, floor_y(c, wp.x, wp.y) + hh * 0.5 - 0.1, wp.y)), m])
	if parts.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = Models.merge(parts)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 120.0
	node.add_child(mi)

## Друза светящегося хрусталя у стены и её свет
static func _crystal_cluster(w, c: Dictionary, r: RandomNumberGenerator, wp: Vector3, node: Node3D, violet: bool) -> OmniLight3D:
	var cen := Vector3(float(c["x"]), wp.y, float(c["z"]))
	var inward := (cen - wp)
	inward.y = 0
	inward = inward.normalized()
	var p := wp + inward * 0.9
	p.y = floor_y(c, p.x, p.z)
	var parts: Array = []
	var m := _mat("crystal_v" if violet else "crystal")
	var prism := Models.cyl(0.0, 0.1, 1.0, 6)
	for k in 9:
		var hgt := r.randf_range(0.35, 1.1)
		var tilt := Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, r.randf_range(0.0, 0.6))
		var off := Vector3(r.randf_range(-0.45, 0.45), 0, r.randf_range(-0.45, 0.45))
		parts.append([prism, Transform3D(tilt * Basis.from_scale(Vector3(1.0 + hgt, hgt, 1.0 + hgt)), p + off + tilt * Vector3(0, hgt * 0.5 - 0.1, 0)), m])
	var mi := MeshInstance3D.new()
	mi.mesh = Models.merge(parts)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	var lt := OmniLight3D.new()
	lt.position = p + Vector3(0, 1.1, 0) + inward * 0.8
	lt.light_color = Color(0.7, 0.55, 1.0) if violet else Color(0.45, 0.8, 1.0)
	lt.light_energy = 1.3
	lt.omni_range = 8.0 if String(c["type"]) == "cave" else 5.0
	lt.omni_attenuation = 1.4
	lt.shadow_enabled = false
	lt.distance_fade_enabled = true
	lt.distance_fade_begin = 45.0
	lt.distance_fade_length = 15.0
	node.add_child(lt)
	(c["used"] as Array).append(Vector3(to_local(c, p.x, p.z).x, to_local(c, p.x, p.z).y, 1.4))
	return lt

## Жила руды (как в World.scatter_resources), но богаче
static func _ore(w, c: Dictionary, kind: String, x: float, z: float, s: float, r: RandomNumberGenerator) -> void:
	var hh: float = floor_y(c, x, z)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3(x, hh - 0.15, z)
	w.root.add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = w._ore_mesh(kind)
	mi.rotation.y = r.randf() * TAU
	body.add_child(mi)
	mi.scale = Vector3.ONE * s
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.95 * s
	cs.shape = sh
	cs.position.y = 0.1
	body.add_child(cs)
	var amount: int = {"crystal": 300, "metal": 560, "sulfur": 480, "stone": 650}[kind]
	var e := {"kind": "ore", "ore": kind, "pos": body.position, "r": 1.05 * s, "left": amount, "max": amount, "node": body, "mesh": mi, "cs": cs, "timer": 0.0, "s": s, "cave": true}
	body.set_meta("harvest", e)
	w._grid_add(e)

## Светящиеся грибы (собираются руками, E)
static func _mushroom(w, c: Dictionary, x: float, z: float, rot: float) -> void:
	var cc: Dictionary = World.COLLECT["glow_mushroom"]
	var mi := MeshInstance3D.new()
	mi.mesh = collect_mesh()
	mi.position = Vector3(x, floor_y(c, x, z) + 0.03, z)
	mi.rotation.y = rot
	mi.visibility_range_end = 90.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.root.add_child(mi)
	w.interactables.append({"type": "collect", "kind": "glow_mushroom", "item": cc["item"], "name": cc["name"], "amount": cc["amount"], "respawn": cc["respawn"],
		"node": mi, "pos": mi.position + Vector3(0, 0.2, 0), "has": true, "timer": 0.0, "cave": true})

static func collect_mesh() -> Mesh:
	if _meshes.has("glow"):
		return _meshes["glow"]
	var parts: Array = []
	var cap := _mat("cap")
	var stem := _mat("stem")
	for k in 7:
		var a := k * 2.4
		var d := 0.06 + 0.07 * float(k % 3)
		var hgt := 0.08 + 0.06 * float((k * 5) % 3)
		var p := Vector3(cos(a) * d, 0, sin(a) * d)
		parts.append([Models.cyl(0.012, 0.018, hgt, 6), Transform3D(Basis.IDENTITY, p + Vector3(0, hgt * 0.5, 0)), stem])
		var cr := 0.035 + 0.015 * float(k % 3)
		parts.append([Models.sphere(cr, 10, 5), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.45, 1.0)), p + Vector3(0, hgt, 0)), cap])
	var m := Models.merge(parts)
	_meshes["glow"] = m
	return m

## Подземное озеро: тёмная вода в каменной чаше пола, в ней плавают белые слепые рыбы
static func _lake(w, c: Dictionary, r: RandomNumberGenerator, node: Node3D) -> void:
	var lk = c.get("lk")
	if not (lk is Vector3):
		return
	var Rb: float = lk.z
	var R := Rb - 0.6
	var wp2 := to_world(c, lk.x, lk.y)
	var level := float(c["fy"]) - 0.08
	var lake_n := Node3D.new()
	lake_n.position = Vector3(wp2.x, level, wp2.y)
	node.add_child(lake_n)
	var water := MeshInstance3D.new()
	water.mesh = Models.cyl(R + 1.0, R + 1.0, 0.02, 40)
	water.material_override = _mat("water")
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lake_n.add_child(water)
	# камни по берегу
	var parts: Array = []
	var rock := Models.deformed(Models.sphere(1.0, 9, 6), 0.3, int(c["idx"]) * 13 + 5, Vector3(1.0, 0.55, 0.8))
	for i in 11:
		if r.randf() < 0.3:
			continue
		var aa := TAU * i / 11.0 + r.randf_range(-0.12, 0.12)
		var rr := Rb * r.randf_range(0.9, 1.05)
		var p := Vector3(cos(aa) * rr, 0, sin(aa) * rr)
		var gy: float = floor_y(c, wp2.x + p.x, wp2.y + p.z) - level
		var s := r.randf_range(0.35, 0.6)
		parts.append([rock, Transform3D(Basis(Vector3.UP, -aa) * Basis.from_scale(Vector3(s * 1.3, s, s)), Vector3(p.x, gy, p.z)), _mat("shell")])
	if not parts.is_empty():
		var rim := MeshInstance3D.new()
		rim.mesh = Models.merge(parts)
		lake_n.add_child(rim)
	var fish: Array = []
	for k in 5:
		var f := Node3D.new()
		lake_n.add_child(f)
		var fb := MeshInstance3D.new()
		fb.mesh = Models.sphere(0.07, 8, 5)
		fb.scale = Vector3(0.6, 0.55, 1.9)
		fb.material_override = _mat("fish")
		f.add_child(fb)
		var tail := MeshInstance3D.new()
		tail.mesh = Models.box(Vector3(0.005, 0.07, 0.07))
		tail.position = Vector3(0, 0, -0.14)
		tail.rotation.x = PI / 4.0
		tail.material_override = _mat("fish")
		f.add_child(tail)
		fish.append({"n": f, "rad": r.randf_range(0.6, R - 1.2), "ph": r.randf() * TAU, "sp": r.randf_range(0.25, 0.6) * (1.0 if k % 2 == 0 else -1.0), "y": r.randf_range(-0.3, -0.14)})
	c["lake"] = {"x": wp2.x, "z": wp2.y, "y": level, "r": R, "node": lake_n, "fish": fish, "cave": c["name"]}

## Ящик с добычей в точке пола пещеры
static func _mb_crate(w, c: Dictionary, mb, lp: Vector2, ry: float, kind: String, loot: String, nm: String) -> Dictionary:
	var wp := to_world(c, lp.x, lp.y)
	var ly: float = floor_y(c, wp.x, wp.y) - float(mb.mon["baseY"]) - 0.04
	return mb.crate(kind, lp.x, lp.y, ly, ry, {"loot": loot, "name": nm})

static func _mb_push(w, c: Dictionary, mb, lp: Vector2, ry: float, sink: float = 0.12) -> void:
	var wp := to_world(c, lp.x, lp.y)
	mb.push(Vector3(lp.x, floor_y(c, wp.x, wp.y) - float(mb.mon["baseY"]) - sink, lp.y), ry)

## Записка, которую можно прочитать (E)
static func _note(w, c: Dictionary, mb, lp: Vector2, dy: float, title: String, text: String) -> void:
	var wp := to_world(c, lp.x, lp.y)
	var y: float = floor_y(c, wp.x, wp.y) + dy
	mb.push(Vector3(lp.x, y - float(mb.mon["baseY"]), lp.y), 0.4)
	mb.box(0.21, 0.004, 0.29, 0, 0, 0, _mat("paper"), {"collide": false, "sink": 0.0})
	mb.box(0.16, 0.003, 0.2, 0.04, 0.003, 0.03, _mat("paper"), {"collide": false, "sink": 0.0, "ry": 0.5})
	mb.pop()
	w.interactables.append({"type": "cave_note", "name": title, "title": title, "text": text, "pos": Vector3(wp.x, y + 0.08, wp.y), "node": null, "cave": true})

const NOTES := [
	["Журнал бригадира", "День 12. Сняли сорок пудов руды и два ящика хрусталя. Жила уходит глубже, чем думали.\n\nДень 14. Мыши бросаются на всех, кто ходит без огня. Факелы не гасить, лампы держать заправленными!\n\nДень 15. Пропал Сёмка: пошёл к озеру за рыбой без лампы. Рыба там белая, слепая — жареную есть можно.\n\nДень 16. Ночью в дальнем конце кто-то ходит. Глаз у него нет, зато слышит каждый шаг. Огня боится: пока горит костёр, сидит в темноте и шипит. Масло на исходе. Уходим."],
	["Записка шахтёра", "Кто найдёт — хрусталь бери смело. В печи он плавится в чистое стекло, а если отшлифовать на верстаке — выйдет линза: для прицелов и фонарей лучше не бывает.\n\nГрибы, что светятся, не трогают тварей: их свет холодный. Пугает их только живой огонь и лампы. Друзу хрусталя с горстью грибов можно поставить дома — светит сама, без масла."],
	["Нацарапано на ящике", "ЗДЕСЬ ТОЖЕ ХРУСТАЛЬ. БЕЗ ОГНЯ НЕ ХОДИ. МЫ УШЛИ К ГОРАМ НА ВОСХОД."],
]

## Брошенный лагерь шахтёров: палатка, ящики, вагонетка на рельсах, записки
static func _camp(w, c: Dictionary, r: RandomNumberGenerator, mb, main: bool) -> void:
	var a: float = c["a"]
	var b: float = c["b"]
	var side := 1.0 if r.randf() < 0.5 else -1.0
	var cp := Vector2(a * (0.02 if main else -0.15), side * b * 0.42)
	(c["used"] as Array).append(Vector3(cp.x, cp.y, 4.2))
	var ry := (PI / 2.0) if side > 0 else (-PI / 2.0)
	if main:
		_mb_push(w, c, mb, cp, 0.0, 0.25)
		mb.tent(0, -side * 0.6, 0.0, Color(0.72, 0.66, 0.5))
		mb.pop()
	var tp := cp + Vector2(2.6, -side * 1.2)
	_mb_crate(w, c, mb, tp, 0.3, "wood", "cave", "Ящик шахтёров")
	if main:
		_mb_crate(w, c, mb, cp + Vector2(-2.7, -side * 1.5), -0.2, "chest", "cave_chest", "Сундук бригадира")
	# стол из ящиков, на нём записка и погасшая лампа
	var tb := cp + Vector2(0.6, -side * 2.6)
	_mb_push(w, c, mb, tb, 0.2, 0.0)
	mb.crate_deco(0, 0, 0, 0)
	mb.cyl(0.05, 0.06, 0.18, 0.25, 0.7, 0.1, Tex.color_mat(Color(0.25, 0.22, 0.2), {"metallic": 0.5}), {"collide": false})
	mb.pop()
	_note(w, c, mb, tb + Vector2(-0.15, 0.05), 0.72, String(NOTES[0 if main else 2][0]), String(NOTES[0 if main else 2][1]))
	# бочка, верёвка, кирки у стены
	_mb_push(w, c, mb, cp + Vector2(-1.2, side * 1.4), 0.0, 0.0)
	mb.barrel_deco(0, 0)
	mb.rope_coil(0.8, 0.2)
	for k in 2:
		mb.push(Vector3(0.4 + k * 0.35, 0, -0.6), 0.3 * k, 0.35)
		mb.box(0.04, 0.9, 0.04, 0, 0, 0, _mat("timber"), {"collide": false, "sink": 0.0})
		mb.box(0.5, 0.06, 0.06, 0, 0.88, 0, Tex.color_mat(Color(0.3, 0.3, 0.32), {"metallic": 0.5}), {"collide": false, "sink": 0.0})
		mb.pop()
	mb.pop()
	# рельсы от входа вглубь и вагонетка с рудой
	var rail_m := _mat("rail")
	var tim := _mat("timber")
	var x0 := a * 0.7
	var x1 := -a * 0.2 if main else a * 0.1
	var n := int((x0 - x1) / 1.2)
	for k in n + 1:
		var lp := Vector2(lerpf(x0, x1, float(k) / float(maxi(1, n))), 0.0)
		_mb_push(w, c, mb, lp, 0.0, 0.06)
		mb.box(0.22, 0.08, 1.3, 0, 0, 0, tim, {"collide": false, "sink": 0.0})
		for s in [-0.5, 0.5]:
			mb.box(1.25, 0.07, 0.07, 0, 0.08, s, rail_m, {"collide": false, "sink": 0.0})
		mb.pop()
	var cart := Vector2(lerpf(x0, x1, 0.55), 0.0)
	_mb_push(w, c, mb, cart, 0.0, 0.0)
	var rust := Monuments.tinted("rust", Color(0.85, 0.7, 0.6), {"metallic": 0.35, "roughness": 0.7})
	mb.box(1.3, 0.12, 0.9, 0, 0.32, 0, rust, {"sink": 0.0})
	for s in [-1.0, 1.0]:
		mb.box(1.3, 0.55, 0.06, 0, 0.32, s * 0.45, rust, {"sink": 0.0, "collide": false})
		mb.box(0.06, 0.55, 0.9, s * 0.65, 0.32, 0, rust, {"sink": 0.0, "collide": false})
		for t in [-1.0, 1.0]:
			mb.cyl(0.16, 0.16, 0.06, 0, 0, 0, rail_m, {"collide": false, "rx": PI / 2.0, "center": Vector3(s * 0.42, 0.2, t * 0.5)})
	mb.collider_box(Vector3(1.3, 0.85, 0.95), Vector3(0, 0.45, 0))
	var ore_m := Tex.mat("rock", Color(0.62, 0.5, 0.42), true, 0.6)
	for k in 5:
		mb.box(0.32, 0.22, 0.3, -0.4 + k * 0.2, 0.75, (k % 2) * 0.2 - 0.1, ore_m, {"collide": false, "sink": 0.0, "ry": k * 0.7, "rx": 0.2})
	mb.pop()
	if main:
		var nb := cp + Vector2(-3.4, side * 0.3)
		_mb_push(w, c, mb, nb, 0.5, 0.0)
		mb.crate_deco(0, 0, 0, 0)
		mb.crate_deco(0.1, 0, 0.7, 0.3)
		mb.pop()
		_note(w, c, mb, nb + Vector2(0.05, 0.0), 1.42, String(NOTES[1][0]), String(NOTES[1][1]))

## Крепь у входа: стойки и перекладина, как в старой штольне
static func _supports(w, c: Dictionary, mb) -> void:
	var a: float = c["a"]
	var b: float = c["b"]
	var tim := _mat("timber")
	for fx in [0.82, 0.62, 0.42]:
		var px: float = a * fx
		var half := minf(2.6, b * 0.28)
		var tops: Array = []
		for s in [-1.0, 1.0]:
			var wp := to_world(c, px, s * half)
			tops.append(ceiling(c, wp.x, wp.y) - floor_y(c, wp.x, wp.y))
		var hh: float = minf(4.2, minf(float(tops[0]), float(tops[1])) - 0.9)
		if hh < 2.4:
			continue
		var gy: float = floor_y(c, to_world(c, px, 0).x, to_world(c, px, 0).y)
		for s in [-1.0, 1.0]:
			var lp := Vector2(px, s * half)
			_mb_push(w, c, mb, lp, 0.0, 0.3)
			var wp2 := to_world(c, px, s * half)
			var post_h: float = hh + gy - floor_y(c, wp2.x, wp2.y) + 0.3
			mb.box(0.24, post_h, 0.24, 0, 0, 0, tim, {"sink": 0.0})
			mb.pop()
		_mb_push(w, c, mb, Vector2(px, 0), 0.0, 0.0)
		mb.box(0.26, 0.26, half * 2.0 + 0.5, 0, hh, 0, tim, {"sink": 0.0, "collide": false})
		mb.pop()

# ---------------- жизнь пещер (у каждого игрока своя: мыши, рыбы, капель) ----------------
static func tick(g, dt: float) -> void:
	var w = g.world
	var pl = g.player
	if pl == null or w == null:
		return
	var pp: Vector3 = pl.position
	var here := cave_in(w, pp)
	for c in w.caves:
		var d := Vector2(pp.x - float(c["x"]), pp.z - float(c["z"])).length()
		var near := d < float(c["a"]) + 70.0
		var lk: Dictionary = c.get("lake", {})
		if not lk.is_empty() and near:
			for f in lk["fish"]:
				f["ph"] = float(f["ph"]) + float(f["sp"]) * dt
				var fn: Node3D = f["n"]
				var ph: float = f["ph"]
				var rad: float = f["rad"]
				fn.position = Vector3(cos(ph) * rad, float(f["y"]) + sin(ph * 2.3) * 0.04, sin(ph) * rad)
				fn.rotation.y = -ph + (0.0 if float(f["sp"]) > 0.0 else PI)
		_bats(g, c, dt, near, here)
	# капель и эхо внутри
	if not here.is_empty():
		g.cave_drip_t = float(g.cave_drip_t) - dt
		if float(g.cave_drip_t) <= 0.0:
			g.cave_drip_t = randf_range(2.5, 7.0)
			g.sfx.play("drip", randf_range(0.25, 0.5))

static func _bat_mesh() -> Array:
	if _meshes.has("bat_body"):
		return [_meshes["bat_body"], _meshes["bat_wing"]]
	var body := Models.merge([[Models.sphere(0.05, 8, 5), Transform3D(Basis.IDENTITY.scaled(Vector3(0.8, 0.8, 1.3)), Vector3.ZERO), _mat("bat")],
		[Models.sphere(0.03, 6, 4), Transform3D(Basis.IDENTITY, Vector3(0, 0.01, 0.06)), _mat("bat")],
		[Models.cyl(0.0, 0.012, 0.035, 4), Transform3D(Basis.IDENTITY, Vector3(-0.015, 0.045, 0.065)), _mat("bat")],
		[Models.cyl(0.0, 0.012, 0.035, 4), Transform3D(Basis.IDENTITY, Vector3(0.015, 0.045, 0.065)), _mat("bat")]])
	var wing := Models.merge([[Models.box(Vector3(0.2, 0.004, 0.1)), Transform3D(Basis.IDENTITY, Vector3(0.1, 0, -0.01)), _mat("wing")],
		[Models.box(Vector3(0.1, 0.004, 0.06)), Transform3D(Basis.IDENTITY, Vector3(0.17, 0, -0.06)), _mat("wing")]])
	_meshes["bat_body"] = body
	_meshes["bat_wing"] = wing
	return [body, wing]

## Стая летучих мышей: висят под сводом; кто войдёт без света — слетают и кусают, свет их разгоняет
static func _bats(g, c: Dictionary, dt: float, near: bool, here: Dictionary) -> void:
	var w = g.world
	var sw: Dictionary = c.get("sw", {})
	if sw.is_empty():
		if not near:
			return
		sw = _make_swarm(w, c)
		c["sw"] = sw
	var node: Node3D = sw["node"]
	node.visible = near
	if not near:
		sw["state"] = "roost"
		return
	var pl = g.player
	var pp: Vector3 = pl.position
	var head := pp + Vector3(0, 1.45, 0)
	var inside: bool = not here.is_empty() and is_same(here, c) and pl.alive
	var roost_c: Vector3 = sw["roost_c"]
	var lit := light_near(g, pp, LIGHT_R + 1.0) != Vector3.INF
	sw["t"] = float(sw["t"]) + dt
	sw["calm"] = maxf(0.0, float(sw["calm"]) - dt)
	sw["hit"] = maxf(0.0, float(sw["hit"]) - dt)
	var st: String = sw["state"]
	match st:
		"roost":
			if inside and not lit and float(sw["calm"]) <= 0.0 and pp.distance_to(roost_c) < float(sw["wake_r"]):
				sw["state"] = "swarm"
				sw["t"] = 0.0
				g.sfx.at("bats", pp.distance_to(roost_c), 0.05, 0.9)
		"swarm":
			if lit:
				sw["state"] = "flee"
				sw["t"] = 0.0
				sw["calm"] = 8.0
				g.sfx.at("bats", pp.distance_to(roost_c), 0.05, 0.7)
			elif not inside or float(sw["t"]) > 24.0:
				sw["state"] = "flee"
				sw["t"] = 0.0
				sw["calm"] = 22.0
		"flee":
			if float(sw["t"]) > 4.0:
				sw["state"] = "roost"
	st = sw["state"]
	var close := false
	for bt in sw["bats"]:
		var n: Node3D = bt["n"]
		bt["ph"] = float(bt["ph"]) + dt
		var ph: float = bt["ph"]
		var home: Vector3 = bt["home"]
		var tgt := home
		var spd := 6.5
		if st == "swarm":
			var ang := ph * float(bt["w"]) + float(bt["o"])
			var rad: float = bt["rad"]
			tgt = head + Vector3(cos(ang) * rad, 0.3 + sin(ph * 1.7 + float(bt["o"])) * 0.5, sin(ang) * rad)
			# по очереди пикируют к голове
			var dive := pow(maxf(0.0, sin(ph * 0.9 + float(bt["o"]) * 3.0)), 10.0)
			tgt = tgt.lerp(head, dive)
			spd = 8.5
		elif st == "flee":
			spd = 9.0
		var cur: Vector3 = bt["pos"]
		var to := tgt - cur
		var step := spd * dt
		if to.length() > step:
			cur += to.normalized() * step
		else:
			cur = tgt
		# не выше свода
		var cy := ceiling(c, cur.x, cur.z)
		if cy > -INF:
			cur.y = minf(cur.y, cy - 0.3)
		bt["pos"] = cur
		n.position = cur
		var roosting := st == "roost" and cur.distance_to(home) < 0.05
		var wl: Node3D = bt["wl"]
		var wr: Node3D = bt["wr"]
		if roosting:
			n.rotation = Vector3(PI, float(bt["o"]), 0)
			wl.rotation.z = 1.35
			wr.rotation.z = -1.35
		else:
			if to.length() > 0.05 and absf(to.normalized().y) < 0.97:
				n.look_at(cur + to.normalized(), Vector3.UP)
				n.rotate_object_local(Vector3.UP, PI)
			var fl := sin(ph * 30.0 + float(bt["o"])) * 0.9
			wl.rotation.z = fl
			wr.rotation.z = -fl
		if st == "swarm" and cur.distance_to(head) < 0.8:
			close = true
	if close and inside and float(sw["hit"]) <= 0.0:
		sw["hit"] = 0.9
		pl.last_attacker = "летучие мыши"
		pl.damage(2.5 if String(c["type"]) == "cave" else 1.8, Vector3.ZERO)
		if randf() < 0.4:
			g.sfx.at("bats", 2.0, 0.05, 0.6)
		if not bool(sw.get("warned", false)):
			sw["warned"] = true
			g.hud.message("Летучие мыши! Зажгите факел или лампу — свет их разгоняет", "warn")

static func _make_swarm(w, c: Dictionary) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = int(w.seed_v) + int(c["idx"]) * 101
	var big := String(c["type"]) == "cave"
	var node := Node3D.new()
	node.name = "Bats"
	w.root.add_child(node)
	var mesh := _bat_mesh()
	var bats: Array = []
	var a: float = c["a"]
	var b: float = c["b"]
	var cen := Vector3.ZERO
	var nb := 12 if big else 6
	for k in nb:
		var lp := Vector2(r.randf_range(-0.6, -0.1) * a, r.randf_range(-0.35, 0.35) * b)
		var wp := to_world(c, lp.x, lp.y)
		var home := Vector3(wp.x, ceiling(c, wp.x, wp.y) - 0.6, wp.y)
		cen += home
		var bn := Node3D.new()
		node.add_child(bn)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bn.add_child(mi)
		var wl := Node3D.new()
		wl.position = Vector3(0.03, 0.01, 0)
		bn.add_child(wl)
		var wli := MeshInstance3D.new()
		wli.mesh = mesh[1]
		wli.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wl.add_child(wli)
		var wr := Node3D.new()
		wr.position = Vector3(-0.03, 0.01, 0)
		wr.scale = Vector3(-1, 1, 1)
		bn.add_child(wr)
		var wri := MeshInstance3D.new()
		wri.mesh = mesh[1]
		wri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wr.add_child(wri)
		bn.position = home
		bats.append({"n": bn, "wl": wl, "wr": wr, "home": home, "pos": home, "ph": r.randf() * 10.0, "o": r.randf() * TAU,
			"w": r.randf_range(1.6, 2.8) * (1.0 if k % 2 == 0 else -1.0), "rad": r.randf_range(0.9, 2.2)})
	return {"node": node, "bats": bats, "state": "roost", "t": 0.0, "calm": 0.0, "hit": 0.0, "roost_c": cen / float(nb),
		"wake_r": 15.0 if big else 8.0}
