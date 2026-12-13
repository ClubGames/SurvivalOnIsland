class_name Caves
extends RefCounted
## Пещеры (0.33): одна-две большие пещеры в горах и несколько гротов в других биомах.
## Рельеф острова — карта высот, нависаний в ней не бывает, поэтому пещера — каменный свод поверх рельефа:
## двойная оболочка (внутренняя и внешняя) с проёмом входа, пол — сам рельеф под каменной «плиткой».
## Внутри темно (Sky.cave): светят только светящиеся грибы и друзы хрусталя — без факела, лампы или фонарика
## почти ничего не видно. Жилы руды богаче, чем снаружи, есть хрусталь; свисают сталактиты.
## В большой пещере — брошенный лагерь шахтёров (ящики, вагонетка, записки) и подземное озеро со слепой рыбой.
## Обитатели — стаи летучих мышей и пещерник (Animal «lurker»): нападают в темноте и боятся света.
## Всё ставится в самом конце сборки мира своим генератором: номера прежних объектов и отпечатки сохранений не меняются.

const BIG_N := 2
const SMALL_N := 5
const SINK := 1.6        # насколько основание свода уходит под землю
const THICK := 1.4       # толщина свода
const LIGHT_R := 6.5     # ближе этого к свету звери пещер не подходят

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
## Локальные координаты: px — вдоль длинной оси (вход — с конца +px), pz — поперёк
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

## Примерная высота свода над точкой (без шума поверхности)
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

## Пещера, в границах которой (по плану) лежит точка
static func cave_at(w, p: Vector3) -> Dictionary:
	for c in w.caves:
		if absf(p.x - float(c["x"])) > float(c["a"]) + 2.0 or absf(p.z - float(c["z"])) > float(c["a"]) + 2.0:
			continue
		if q2_of(c, p.x, p.z) < 1.0:
			return c
	return {}

## Точка под сводом пещеры c (а не на её крыше)
static func inside_cave(c: Dictionary, p: Vector3) -> bool:
	if c.is_empty() or q2_of(c, p.x, p.z) > 0.9:
		return false
	return p.y < ceiling(c, p.x, p.z) - 0.25

## Пещера, под сводом которой стоит точка
static func cave_in(w, p: Vector3) -> Dictionary:
	var c := cave_at(w, p)
	if not c.is_empty() and inside_cave(c, p):
		return c
	return {}

## Насколько темно в точке: 0 — снаружи или у входа, 1 — в глубине большой пещеры
static func darkness(w, p: Vector3) -> float:
	var c := cave_in(w, p)
	if c.is_empty():
		return 0.0
	var a: float = c["a"]
	var l := to_local(c, p.x, p.z)
	var k := 1.0 - smoothstep(a * 0.25, a * 0.9, l.x)
	return k * (1.0 if String(c["type"]) == "cave" else 0.88)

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

## Куда побрести пещернику: случайная точка внутри его пещеры (null — пещеры нет)
static func wander_point(w, home: Vector3):
	var c := cave_at(w, home)
	if c.is_empty():
		return null
	for t in 8:
		var th := randf() * TAU
		var q := sqrt(randf()) * 0.7
		var px := cos(th) * q * float(c["a"])
		if px > float(c["a"]) * 0.55:
			continue
		var wp := to_world(c, px, sin(th) * q * float(c["b"]))
		return Vector3(wp.x, w.h(wp.x, wp.y), wp.y)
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
	for c in w.caves:
		_build(w, c, r)
	print("  пещеры: %d за %d мс" % [w.caves.size(), Time.get_ticks_msec() - t0])

## Препятствия по клеткам 16 м: деревья, камни, кусты, ящики, постройки — пещеру на них не ставим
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
		if String(e["kind"]) != "ore":
			put.call(e["pos"])
	for it in w.interactables:
		if String(it["type"]) == "collect" and String(it.get("kind", "")) != "oil_seep":
			continue
		var p = it.get("pos")
		if p is Vector3:
			put.call(p)
	return idx

static func _blocked(idx: Dictionary, c: Dictionary, a: float, b: float) -> bool:
	var x: float = c["x"]
	var z: float = c["z"]
	var R := a + 4.0
	for kx in range(floori((x - R) / 16.0), floori((x + R) / 16.0) + 1):
		for kz in range(floori((z - R) / 16.0), floori((z + R) / 16.0) + 1):
			for p in idx.get(Vector2i(kx, kz), []):
				var l := to_local(c, p.x, p.z)
				var qa := l.x / (a + 3.0)
				var qb := l.y / (b + 3.0)
				if qa * qa + qb * qb < 1.0:
					return true
	return false

static func _find(w, r: RandomNumberGenerator, idx: Dictionary, type: String, a: float, b: float, H: float, tries: int) -> Dictionary:
	var big := type == "cave"
	var R := Terrain.ISLAND_RADIUS
	var best := {}
	var best_s := -INF
	for pass_i in 2:
		for t in tries:
			var ang := r.randf() * TAU
			var d := sqrt(r.randf()) * R * 0.9
			var x := cos(ang) * d
			var z := sin(ang) * d
			var bm: int = w.terrain.biome(x, z)
			if big:
				if bm != Terrain.B_MOUNT and (pass_i == 0 or (bm != Terrain.B_SNOW and bm != Terrain.B_FOREST)):
					continue
			elif bm == Terrain.B_MOUNT or bm == Terrain.B_BEACH:
				continue
			var h0: float = w.h(x, z)
			if h0 < 3.5:
				continue
			if w._mon_gap(x, z) < a + 30.0:
				continue
			var far := true
			for o in w.caves:
				if Vector2(float(o["x"]) - x, float(o["z"]) - z).length() < (130.0 if big else 85.0):
					far = false
					break
			if far:
				for o in w.islets:
					if Vector2(float(o["x"]) - x, float(o["z"]) - z).length() < 60.0:
						far = false
						break
			if not far:
				continue
			# вход — в сторону самого низкого края: пещера уходит вглубь склона
			var lo := INF
			var rot := 0.0
			for i in 16:
				var aa := TAU * i / 16.0
				var hh: float = w.h(x + cos(aa) * a, z + sin(aa) * a)
				if hh < lo:
					lo = hh
					rot = aa
			if lo < 2.8:
				continue
			var c := {"type": type, "x": x, "z": z, "rot": rot, "a": a, "b": b, "H": H}
			var mn := INF
			var mx := -INF
			var bad := false
			for gi in 7:
				for gj in 7:
					var px := lerpf(-1.0, 1.0, gi / 6.0)
					var pz := lerpf(-1.0, 1.0, gj / 6.0)
					var q2 := px * px + pz * pz
					if q2 > 1.0:
						continue
					var wp := to_world(c, px * a * (1.1 if q2 > 0.8 else 1.0), pz * b * (1.1 if q2 > 0.8 else 1.0))
					var hh2: float = w.h(wp.x, wp.y)
					if hh2 < 2.6:
						bad = true
					mn = minf(mn, hh2)
					mx = maxf(mx, hh2)
			if bad:
				continue
			var rng_h := mx - mn
			if rng_h > (6.0 if big else 2.4) * (1.0 + pass_i * 0.5):
				continue
			if _blocked(idx, c, a, b):
				continue
			var sc := -rng_h + r.randf() * 0.5 + (2.0 if bm == Terrain.B_MOUNT else 0.0)
			if sc > best_s:
				best_s = sc
				c["floor_max"] = mx
				c["floor_min"] = mn
				best = c
		if not best.is_empty():
			break
	return best

static func _vert(c: Dictionary, nz: FastNoiseLite, i: int, j: int, outer: bool) -> Vector3:
	var na: int = c["na"]
	var ne: int = c["ne"]
	var ii := posmod(i, na)
	var th := TAU * float(ii) / float(na)
	var ph := (PI / 2.0) * float(j) / float(ne)
	var dir := Vector3(cos(ph) * cos(th), sin(ph), cos(ph) * sin(th))
	var n := 1.0 + (0.04 if j == 0 else 0.11) * nz.get_noise_3dv(dir * 3.0)
	var t := THICK if outer else 0.0
	if outer:
		n += 0.05 * nz.get_noise_3dv(dir * 7.0 + Vector3(9, 9, 9))
	var px := (float(c["a"]) + t) * cos(ph) * cos(th) * n
	var pz := (float(c["b"]) + t) * cos(ph) * sin(th) * n
	var bse: float = (c["base_o"] if outer else c["base"])[ii]
	var top: float = float(c["top"]) + t * 1.2
	var y := bse + (top - bse) * sin(ph) * (1.0 + (n - 1.0) * 0.6)
	var wp := to_world(c, px, pz)
	return Vector3(wp.x, y, wp.y)

static func _open(c: Dictionary, i: int, j: int) -> bool:
	var na: int = c["na"]
	var ii := posmod(i, na)
	var d := ii if ii < na / 2 else ii - na
	return j < int(c["eh"]) and d >= -int(c["ew"]) and d < int(c["ew"])

static func _build(w, c: Dictionary, r: RandomNumberGenerator) -> void:
	var big := String(c["type"]) == "cave"
	var a: float = c["a"]
	var b: float = c["b"]
	var na := 48 if big else 32
	var ne := 12 if big else 8
	c["na"] = na
	c["ne"] = ne
	c["ew"] = 2
	c["eh"] = 4 if big else 3
	var base := PackedFloat32Array()
	var base_o := PackedFloat32Array()
	for i in na:
		var th := TAU * i / na
		var p := to_world(c, a * cos(th), b * sin(th))
		var po := to_world(c, (a + THICK) * cos(th) * 1.05, (b + THICK) * sin(th) * 1.05)
		base.append(w.h(p.x, p.y) - SINK)
		base_o.append(minf(w.h(po.x, po.y), w.h(p.x, p.y)) - SINK)
	c["base"] = base
	c["base_o"] = base_o
	c["top"] = float(c["floor_max"]) + float(c["H"])
	var nz := FastNoiseLite.new()
	nz.seed = r.randi()
	nz.frequency = 0.8
	var node := Node3D.new()
	node.name = "Cave%d" % int(c["idx"])
	w.root.add_child(node)
	c["node"] = node
	# --- свод: внутренняя и внешняя оболочки, у проёма — торец толщиной THICK ---
	var vin := PackedVector3Array()
	var vout := PackedVector3Array()
	for j in ne + 1:
		for i in na:
			vin.append(_vert(c, nz, i, j, false))
			vout.append(_vert(c, nz, i, j, true))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces: Array = []     # обычный массив: лямбда меняет его по ссылке
	var tri := func(p0: Vector3, p1: Vector3, p2: Vector3) -> void:
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(p2)
		faces.append(p0)
		faces.append(p1)
		faces.append(p2)
	var V := func(arr: PackedVector3Array, i: int, j: int) -> Vector3:
		return arr[j * na + posmod(i, na)]
	for j in ne:
		for i in na:
			if _open(c, i, j):
				continue
			var a0: Vector3 = V.call(vin, i, j)
			var a1: Vector3 = V.call(vin, i + 1, j)
			var a2: Vector3 = V.call(vin, i + 1, j + 1)
			var a3: Vector3 = V.call(vin, i, j + 1)
			tri.call(a0, a2, a1)
			tri.call(a0, a3, a2)
			var b0: Vector3 = V.call(vout, i, j)
			var b1: Vector3 = V.call(vout, i + 1, j)
			var b2: Vector3 = V.call(vout, i + 1, j + 1)
			var b3: Vector3 = V.call(vout, i, j + 1)
			tri.call(b0, b1, b2)
			tri.call(b0, b2, b3)
			# торцы у проёма
			var edges: Array = []
			if _open(c, i - 1, j):
				edges.append([i, j, i, j + 1])
			if _open(c, i + 1, j):
				edges.append([i + 1, j, i + 1, j + 1])
			if j + 1 < ne and _open(c, i, j + 1):
				edges.append([i, j + 1, i + 1, j + 1])
			for e in edges:
				var p0: Vector3 = V.call(vin, e[0], e[1])
				var p1: Vector3 = V.call(vin, e[2], e[3])
				var q0: Vector3 = V.call(vout, e[0], e[1])
				var q1: Vector3 = V.call(vout, e[2], e[3])
				tri.call(p0, p1, q1)
				tri.call(p0, q1, q0)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat("shell")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	node.add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(PackedVector3Array(faces))
	cs.shape = sh
	body.add_child(cs)
	node.add_child(body)
	c["body"] = body
	_floor(w, c, node)
	_hide_grass(w, c)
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
	c["used"] = []
	_spikes(w, c, r, roof_pts, node)
	var mb := Monuments.new(w, {"type": "cave_" + String(c["type"]), "x": c["x"], "z": c["z"], "rot": -float(c["rot"]),
		"baseY": w.h(float(c["x"]), float(c["z"])), "r": a, "name": c["name"]})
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
		_ore(w, String(o[0]), wp2.x, wp2.y, r.randf_range(0.85, 1.15) * (1.0 if big else 0.9), r)
	for k in (7 if big else 3):
		var lp2 := _spot(c, r, 0.55, 0.85, 1.0, 0.75)
		if lp2 == Vector2.INF:
			continue
		var wp3 := to_world(c, lp2.x, lp2.y)
		_mushroom(w, wp3.x, wp3.y, r.randf() * TAU)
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
	# пещерник живёт в глубине большой пещеры
	var lair := to_world(c, -a * 0.55, 0.0)
	c["lair"] = Vector3(lair.x, w.h(lair.x, lair.y) + 0.3, lair.y)
	var mouth := to_world(c, a + 3.5, 0.0)
	c["mouth"] = Vector3(mouth.x, w.h(mouth.x, mouth.y), mouth.y)
	var inner := to_world(c, a * 0.2, 0.0)
	c["inner"] = Vector3(inner.x, w.h(inner.x, inner.y), inner.y)
	c["lurk_cd"] = 0.0
	c["r"] = a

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

## Каменный пол поверх рельефа (прячет траву и землю)
static func _floor(w, c: Dictionary, node: Node3D) -> void:
	var na := 36
	var nr := 9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for k in nr + 1:
		var q := 1.02 * float(k) / float(nr)
		var ring := []
		for i in na:
			var th := TAU * i / na
			var wp := to_world(c, cos(th) * q * float(c["a"]), sin(th) * q * float(c["b"]))
			ring.append(Vector3(wp.x, w.h(wp.x, wp.y) + 0.05, wp.y))
			if k == 0:
				break
		pts.append(ring)
	for k in nr:
		for i in na:
			var i1 := (i + 1) % na
			if k == 0:
				st.add_vertex(pts[0][0])
				st.add_vertex(pts[1][i1])
				st.add_vertex(pts[1][i])
				continue
			var p0: Vector3 = pts[k][i]
			var p1: Vector3 = pts[k][i1]
			var p2: Vector3 = pts[k + 1][i1]
			var p3: Vector3 = pts[k + 1][i]
			st.add_vertex(p0)
			st.add_vertex(p2)
			st.add_vertex(p3)
			st.add_vertex(p0)
			st.add_vertex(p1)
			st.add_vertex(p2)
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat("floor")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)

## Трава под сводом не растёт: прячем её стебли
static func _hide_grass(w, c: Dictionary) -> void:
	var R: float = float(c["a"]) + 3.0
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
			if q2_of(c, t.origin.x, t.origin.z) < 1.15:
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), t.origin - Vector3(0, 2, 0)))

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
		var floor_y: float = w.h(v.x, v.z)
		len = minf(len, (v.y - floor_y) * 0.4)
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
		var wp := to_world(c, lp.x * float(c["a"]), lp.y * float(c["b"]))
		var hh := r.randf_range(0.4, 1.3 if big else 0.8)
		var cone2: Mesh = cones[1 + r.randi() % 3]
		parts.append([cone2, Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, hh, 1.2)), Vector3(wp.x, w.h(wp.x, wp.y) + hh * 0.5 - 0.1, wp.y)), m])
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
	p.y = w.h(p.x, p.z)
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
static func _ore(w, kind: String, x: float, z: float, s: float, r: RandomNumberGenerator) -> void:
	var hh: float = w.h(x, z)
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
static func _mushroom(w, x: float, z: float, rot: float) -> void:
	var c: Dictionary = World.COLLECT["glow_mushroom"]
	var mi := MeshInstance3D.new()
	mi.mesh = collect_mesh()
	mi.position = Vector3(x, w.h(x, z) + 0.03, z)
	mi.rotation.y = rot
	mi.visibility_range_end = 90.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.root.add_child(mi)
	w.interactables.append({"type": "collect", "kind": "glow_mushroom", "item": c["item"], "name": c["name"], "amount": c["amount"], "respawn": c["respawn"],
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

## Подземное озеро: тёмная вода в каменной чаше, в ней плавают белые слепые рыбы
static func _lake(w, c: Dictionary, r: RandomNumberGenerator, node: Node3D) -> void:
	var a: float = c["a"]
	var b: float = c["b"]
	var best := Vector2.INF
	var best_s := INF
	var R := 3.8
	for t in 14:
		var lp := Vector2(r.randf_range(-0.62, -0.25) * a, r.randf_range(-0.35, 0.35) * b)
		var wp := to_world(c, lp.x, lp.y)
		var mn := INF
		var mx := -INF
		for i in 10:
			var aa := TAU * i / 10.0
			var hh: float = w.h(wp.x + cos(aa) * R, wp.y + sin(aa) * R)
			mn = minf(mn, hh)
			mx = maxf(mx, hh)
		var sc: float = (mx - mn) + (w.h(wp.x, wp.y) - mn) * 0.5
		if sc < best_s:
			best_s = sc
			best = lp
	if best == Vector2.INF:
		return
	(c["used"] as Array).append(Vector3(best.x, best.y, R + 1.2))
	var wp2 := to_world(c, best.x, best.y)
	var hc: float = w.h(wp2.x, wp2.y)
	var level := hc + 0.45
	for i in 12:
		var aa := TAU * i / 12.0
		level = maxf(level, w.h(wp2.x + cos(aa) * (R - 0.4), wp2.y + sin(aa) * (R - 0.4)) + 0.1)
	level = minf(level, hc + 1.0)
	var lake_n := Node3D.new()
	lake_n.position = Vector3(wp2.x, level, wp2.y)
	node.add_child(lake_n)
	var water := MeshInstance3D.new()
	water.mesh = Models.cyl(R, R, 0.02, 32)
	water.material_override = _mat("water")
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lake_n.add_child(water)
	# каменный бортик — прячет край воды на неровном дне
	var parts: Array = []
	var rock := Models.deformed(Models.sphere(1.0, 9, 6), 0.3, int(c["idx"]) * 13 + 5, Vector3(1.0, 0.55, 0.8))
	for i in 16:
		var aa := TAU * i / 16.0 + r.randf_range(-0.08, 0.08)
		var p := Vector3(cos(aa) * (R + 0.05), 0, sin(aa) * (R + 0.05))
		var gy: float = w.h(wp2.x + p.x, wp2.y + p.z) - level
		var s := r.randf_range(0.45, 0.7)
		parts.append([rock, Transform3D(Basis(Vector3.UP, -aa).scaled(Vector3(s * 1.3, maxf(s, (0.25 - gy) * 0.9), s)), Vector3(p.x, minf(gy, 0.0) + 0.05, p.z)), _mat("shell")])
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
		fish.append({"n": f, "rad": r.randf_range(0.8, R - 0.9), "ph": r.randf() * TAU, "sp": r.randf_range(0.25, 0.6) * (1.0 if k % 2 == 0 else -1.0), "y": r.randf_range(-0.35, -0.15)})
	c["lake"] = {"x": wp2.x, "z": wp2.y, "y": level, "r": R, "node": lake_n, "fish": fish, "cave": c["name"]}

## Ящик с добычей в точке пола пещеры
static func _mb_crate(w, c: Dictionary, mb, lp: Vector2, ry: float, kind: String, loot: String, nm: String) -> Dictionary:
	var wp := to_world(c, lp.x, lp.y)
	var ly: float = w.h(wp.x, wp.y) - float(mb.mon["baseY"]) - 0.04
	return mb.crate(kind, lp.x, lp.y, ly, ry, {"loot": loot, "name": nm})

static func _mb_push(w, c: Dictionary, mb, lp: Vector2, ry: float, sink: float = 0.12) -> void:
	var wp := to_world(c, lp.x, lp.y)
	mb.push(Vector3(lp.x, w.h(wp.x, wp.y) - float(mb.mon["baseY"]) - sink, lp.y), ry)

## Записка, которую можно прочитать (E)
static func _note(w, c: Dictionary, mb, lp: Vector2, dy: float, title: String, text: String) -> void:
	var wp := to_world(c, lp.x, lp.y)
	var y: float = w.h(wp.x, wp.y) + dy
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
			tops.append(ceiling(c, wp.x, wp.y) - w.h(wp.x, wp.y))
		var hh: float = minf(4.2, minf(float(tops[0]), float(tops[1])) - 0.9)
		if hh < 2.4:
			continue
		var gy: float = w.h(to_world(c, px, 0).x, to_world(c, px, 0).y)
		for s in [-1.0, 1.0]:
			var lp := Vector2(px, s * half)
			_mb_push(w, c, mb, lp, 0.0, 0.3)
			var wp2 := to_world(c, px, s * half)
			var post_h: float = hh + gy - w.h(wp2.x, wp2.y) + 0.3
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
