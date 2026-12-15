class_name Sea
extends RefCounted
## Подводный мир (0.31): затонувшие корабли, рифы с кораллами, заросли водорослей, жемчужницы и стайки рыб у берега.
## Всё ставится в самом конце сборки мира своим генератором случайных чисел: номера прежних объектов
## и отпечатки сохранений не меняются. Места — не дальше SHORE_MAX от берега (дальше течение и акулы).

const WRECK_N := 5
const REEF_N := 16
const WEED_N := 36
const SHORE_MAX := 32.0
const CORAL_COLORS := [Color(0.95, 0.38, 0.32), Color(0.98, 0.58, 0.24), Color(0.92, 0.45, 0.68), Color(0.62, 0.4, 0.85),
	Color(0.96, 0.84, 0.34), Color(0.36, 0.76, 0.7)]

static var _meshes := {}

## Расстояние до берега шагами по 6 м (INF — ближе mx берега нет)
static func shore_dist(w, x: float, z: float, mx: float = SHORE_MAX) -> float:
	var r := 6.0
	while r <= mx:
		for i in 12:
			var a := TAU * i / 12.0
			if w.h(x + cos(a) * r, z + sin(a) * r) > Player.WATER_Y + 0.2:
				return r
		r += 6.0
	return INF

## Места на дне у берегов острова и островков: Vector4(x, z, высота дна, до берега)
static func _candidates(w, r: RandomNumberGenerator, n: int) -> Array:
	var out: Array = []
	var R := Terrain.ISLAND_RADIUS
	var isl: Array = w.terrain.islets
	for t in n:
		var x := 0.0
		var z := 0.0
		if not isl.is_empty() and r.randf() < 0.2:
			var e: Vector3 = isl[r.randi() % isl.size()]
			var a := r.randf() * TAU
			var d := e.z + r.randf_range(4.0, 34.0)
			x = e.x + cos(a) * d
			z = e.y + sin(a) * d
		else:
			var a2 := r.randf() * TAU
			var d2 := R * r.randf_range(0.6, 1.2)
			x = cos(a2) * d2
			z = sin(a2) * d2
		var hh: float = w.h(x, z)
		if hh > -2.4 or hh < -11.0:
			continue
		if w._mon_gap(x, z) < 24.0:
			continue
		var sd := shore_dist(w, x, z)
		if sd == INF:
			continue
		out.append(Vector4(x, z, hh, sd))
	return out

static func _far(used: Array, x: float, z: float, gap: float) -> bool:
	for u in used:
		if (u as Vector2).distance_to(Vector2(x, z)) < gap:
			return false
	return true

static func scatter(w) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = w.seed_v * 7919 + 310
	var t0 := Time.get_ticks_msec()
	var cand := _candidates(w, r, 6000)
	var used: Array = []
	# затонувшие корабли — на ровном дне глубиной 5–8 м (донырнуть можно и без маски), далеко друг от друга
	var deep: Array = cand.filter(func(c: Vector4) -> bool: return c.z <= -3.4 and c.z >= -9.0 and w.terrain.slope(c.x, c.y) < 0.2)
	deep.sort_custom(func(a: Vector4, b: Vector4) -> bool: return absf(a.z + 6.5) < absf(b.z + 6.5))
	for c: Vector4 in deep:
		if w.sunken.size() >= WRECK_N:
			break
		if not _far(used, c.x, c.y, 150.0):
			continue
		used.append(Vector2(c.x, c.y))
		var m := {"type": "sunken", "x": c.x, "z": c.y, "rot": r.randf() * TAU, "baseY": c.z - 0.15, "r": 9.0, "idx": w.sunken.size()}
		Monuments.new(w, m).build()
		m["name"] = String(m.get("name", "Затонувший корабль"))
		w.sunken.append(m)
	# рифы: кораллы, водоросли, иногда жемчужница и стайка рыб
	var reefs := 0
	for c: Vector4 in cand:
		if reefs >= REEF_N:
			break
		if c.z < -7.5 or not _far(used, c.x, c.y, 45.0):
			continue
		used.append(Vector2(c.x, c.y))
		reefs += 1
		_reef(w, r, c.x, c.y)
	# заросли водорослей вдоль берега
	var weeds := 0
	var wused: Array = []
	for c: Vector4 in cand:
		if weeds >= WEED_N:
			break
		if c.z < -6.0 or not _far(used, c.x, c.y, 18.0) or not _far(wused, c.x, c.y, 25.0):
			continue
		wused.append(Vector2(c.x, c.y))
		weeds += 1
		var mi := MeshInstance3D.new()
		mi.mesh = _kelp_mesh(w, r, c.x, c.y, 2.5, 7)
		mi.position = Vector3(c.x, c.z, c.y)
		mi.visibility_range_end = 90.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.root.add_child(mi)
		add_collect(w, "seaweed", c.x + r.randf_range(-1.0, 1.0), c.y + r.randf_range(-1.0, 1.0), r.randf() * TAU)
	print("  подводный мир: мест %d, кораблей %d, рифов %d, зарослей %d — %d мс" % [cand.size(), w.sunken.size(), reefs, weeds, Time.get_ticks_msec() - t0])

## Риф: россыпь кораллов и камней (один меш), что можно собрать, и стайка рыб над ним
static func _reef(w, r: RandomNumberGenerator, x: float, z: float) -> void:
	var base: float = w.h(x, z)
	var parts: Array = []
	var rock := Tex.mat("rock", Color(0.55, 0.56, 0.52), true, 0.7)
	var n := r.randi_range(12, 18)
	for i in n:
		var a := r.randf() * TAU
		var d := sqrt(r.randf()) * 6.0
		var px := cos(a) * d
		var pz := sin(a) * d
		var py: float = w.h(x + px, z + pz) - base - 0.05
		var room: float = Player.WATER_Y - (base + py) - 0.5      # до поверхности: кораллы не торчат из воды
		if room < 0.4:
			continue
		var col: Color = CORAL_COLORS[r.randi() % CORAL_COLORS.size()]
		var cm := Tex.color_mat(col, {"roughness": 0.75})
		var k := r.randi() % 5
		var s := minf(r.randf_range(0.7, 1.4), room / 1.2)
		var at := Vector3(px, py, pz)
		match k:
			0:
				# ветвистый коралл: ствол и ветки веером
				parts.append([Models.cyl(0.05, 0.08, 0.5 * s, 6), Transform3D(Basis.IDENTITY, at + Vector3(0, 0.25 * s, 0)), cm])
				for b in r.randi_range(3, 5):
					var ba := r.randf() * TAU
					var tilt := r.randf_range(0.4, 0.9)
					var bl := r.randf_range(0.35, 0.6) * s
					var bas := Basis(Vector3.UP, ba) * Basis(Vector3.RIGHT, tilt)
					parts.append([Models.cyl(0.025, 0.045, bl, 5), Transform3D(bas, at + Vector3(0, 0.45 * s, 0) + bas * Vector3(0, bl * 0.5, 0)), cm])
			1:
				# коралл-«мозг»: приплюснутый шар
				parts.append([Models.sphere(0.45 * s, 12, 7), Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(1.0, 0.6, 0.85)), at + Vector3(0, 0.12 * s, 0)), cm])
			2:
				# горгонария — плоский веер
				parts.append([Models.box(Vector3(0.9 * s, 0.9 * s, 0.03)), Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.FORWARD, r.randf_range(-0.2, 0.2)), at + Vector3(0, 0.45 * s, 0)), cm])
			3:
				# трубчатые кораллы пучком
				for tq in 5:
					var ta := tq * TAU / 5.0 + r.randf()
					var th := r.randf_range(0.25, 0.6) * s
					parts.append([Models.cyl(0.06, 0.05, th, 6), Transform3D(Basis.IDENTITY, at + Vector3(cos(ta) * 0.12, th * 0.5, sin(ta) * 0.12)), cm])
			_:
				# камень, обросший кораллом
				parts.append([Models.sphere(0.55 * s, 9, 6), Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(1.2, 0.55, 0.9)), at), rock])
				parts.append([Models.sphere(0.22 * s, 8, 5), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.6, 1.0)), at + Vector3(0.15, 0.28 * s, 0.05)), cm])
	if not parts.is_empty():
		var mi := MeshInstance3D.new()
		mi.mesh = Models.merge(parts)
		mi.position = Vector3(x, base, z)
		mi.visibility_range_end = 110.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.root.add_child(mi)
	var kelp := MeshInstance3D.new()
	kelp.mesh = _kelp_mesh(w, r, x + 4.0, z - 3.0, 2.0, 5)
	kelp.position = Vector3(x + 4.0, w.h(x + 4.0, z - 3.0), z - 3.0)
	kelp.visibility_range_end = 90.0
	kelp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.root.add_child(kelp)
	# то, что можно собрать
	for i in 2:
		var a2 := r.randf() * TAU
		add_collect(w, "coral", x + cos(a2) * 3.0, z + sin(a2) * 3.0, r.randf() * TAU)
	add_collect(w, "seaweed", x + 4.0, z - 3.0, r.randf() * TAU)
	if r.randf() < 0.55:
		var a3 := r.randf() * TAU
		add_collect(w, "pearl_clam", x + cos(a3) * 2.0, z + sin(a3) * 2.0, r.randf() * TAU)
	if r.randf() < 0.75 and Player.WATER_Y - base > 1.8:
		add_school(w, r, Vector3(x, (base + Player.WATER_Y) * 0.5, z), minf(1.0, (Player.WATER_Y - base) * 0.25))

## Пучок ламинарии: длинные ленты разной высоты, не выше поверхности воды
static func _kelp_mesh(w, r: RandomNumberGenerator, x: float, z: float, rad: float, n: int) -> Mesh:
	var parts: Array = []
	var base: float = w.h(x, z)
	var room: float = Player.WATER_Y - base - 0.4
	var kc := Tex.mat("leaves", Color(0.42, 0.55, 0.22), false, 1.0, {"double": true, "roughness": 0.8})
	var kd := Tex.color_mat(Color(0.32, 0.36, 0.14), {"roughness": 0.8, "double": true})
	for i in n:
		var a := r.randf() * TAU
		var d := r.randf() * rad
		var lx := cos(a) * d
		var lz := sin(a) * d
		var ly: float = w.h(x + lx, z + lz) - base - 0.05
		var hl := minf(r.randf_range(1.0, 2.6), room - ly)
		if hl < 0.35:
			continue
		var ry := r.randf() * TAU
		# лента из двух звеньев с изгибом — как будто колышется в течении
		var lean := r.randf_range(-0.25, 0.25)
		var b1 := Basis(Vector3.UP, ry) * Basis(Vector3.FORWARD, lean)
		parts.append([Models.box(Vector3(0.14, hl * 0.55, 0.012)), Transform3D(b1, Vector3(lx, ly, lz) + b1 * Vector3(0, hl * 0.275, 0)), kc if i % 3 else kd])
		var top := Vector3(lx, ly, lz) + b1 * Vector3(0, hl * 0.55, 0)
		var b2 := Basis(Vector3.UP, ry) * Basis(Vector3.FORWARD, lean * 2.2 + 0.15)
		parts.append([Models.box(Vector3(0.12, hl * 0.48, 0.012)), Transform3D(b2, top + b2 * Vector3(0, hl * 0.24, 0)), kc if i % 3 else kd])
	if parts.is_empty():
		parts.append([Models.box(Vector3(0.1, 0.3, 0.012)), Transform3D(Basis.IDENTITY, Vector3(0, 0.15, 0)), kc])
	return Models.merge(parts)

## Подбираемое на дне (World.add_collect не ставит ниже уровня суши)
static func add_collect(w, kind: String, x: float, z: float, rot: float) -> void:
	var hh: float = w.h(x, z)
	if hh > Player.WATER_Y - 0.6:
		return
	var c: Dictionary = World.COLLECT[kind]
	var mi := MeshInstance3D.new()
	mi.mesh = collect_mesh(kind)
	mi.position = Vector3(x, hh - 0.02, z)
	mi.rotation.y = rot
	mi.visibility_range_end = 80.0
	w.root.add_child(mi)
	w.interactables.append({"type": "collect", "kind": kind, "item": c["item"], "name": c["name"], "amount": c["amount"], "respawn": c["respawn"],
		"node": mi, "pos": mi.position + Vector3(0, 0.25, 0), "has": true, "timer": 0.0, "sea": true})

static func collect_mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var parts: Array = []
	match kind:
		"seaweed":
			# заметный пучок: ярко-зелёные ленты и бурые листья вокруг
			var g1 := Tex.color_mat(Color(0.35, 0.62, 0.2), {"roughness": 0.7, "double": true})
			var g2 := Tex.color_mat(Color(0.48, 0.42, 0.16), {"roughness": 0.7, "double": true})
			for i in 7:
				var a := i * TAU / 7.0
				var hl := 0.5 + (i % 3) * 0.18
				var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.25)
				parts.append([Models.box(Vector3(0.1, hl, 0.012)), Transform3D(b, Vector3(cos(a) * 0.08, 0, sin(a) * 0.08) + b * Vector3(0, hl * 0.5, 0)), g1 if i % 2 else g2])
		"coral":
			# ветка ярко-красного коралла, которую можно отломить
			var cm := Tex.color_mat(Color(0.96, 0.32, 0.26), {"roughness": 0.6})
			parts.append([Models.cyl(0.04, 0.06, 0.32, 6), Transform3D(Basis.IDENTITY, Vector3(0, 0.16, 0)), cm])
			for i in 5:
				var a2 := i * TAU / 5.0
				var bas := Basis(Vector3.UP, a2) * Basis(Vector3.RIGHT, 0.6)
				parts.append([Models.cyl(0.018, 0.03, 0.3, 5), Transform3D(bas, Vector3(0, 0.3, 0) + bas * Vector3(0, 0.15, 0)), cm])
				parts.append([Models.sphere(0.03, 5, 4), Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 0) + bas * Vector3(0, 0.3, 0)), cm])
		"pearl_clam":
			# жемчужница: две створки, приоткрыта, внутри блестит жемчуг
			var shell := Tex.color_mat(Color(0.62, 0.55, 0.62), {"roughness": 0.5})
			var nacre := Tex.color_mat(Color(0.92, 0.9, 0.95), {"roughness": 0.15, "metallic": 0.3})
			var pearl := Tex.color_mat(Color(1.0, 0.98, 0.95), {"roughness": 0.08, "metallic": 0.2, "emission": Color(0.6, 0.6, 0.65), "emission_energy": 0.4})
			parts.append([Models.sphere(0.24, 12, 6), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.22, 0.85)), Vector3(0, 0.04, 0)), shell])
			parts.append([Models.sphere(0.2, 12, 6), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.12, 0.8)), Vector3(0, 0.075, 0)), nacre])
			parts.append([Models.sphere(0.24, 12, 6), Transform3D(Basis(Vector3.RIGHT, -0.55).scaled(Vector3(1.0, 0.2, 0.85)), Vector3(0, 0.13, -0.08)), shell])
			parts.append([Models.sphere(0.055, 10, 7), Transform3D(Basis.IDENTITY, Vector3(0, 0.11, 0.04)), pearl])
		_:
			parts.append([Models.sphere(0.15, 8, 5), Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0)), Tex.color_mat(Color(0.7, 0.6, 0.5))])
	var m := Models.merge(parts)
	_meshes[kind] = m
	return m

## Рыбка для стаек: тело, хвост, спинной плавник (нос — к −Z)
static func fish_mesh(col: Color) -> Mesh:
	var key := "fish_" + col.to_html()
	if _meshes.has(key):
		return _meshes[key]
	var body := Tex.color_mat(col, {"roughness": 0.35, "metallic": 0.25})
	var fin := Tex.color_mat(col.darkened(0.3), {"roughness": 0.5, "double": true})
	var parts: Array = []
	parts.append([Models.sphere(0.1, 10, 6), Transform3D(Basis.IDENTITY.scaled(Vector3(0.38, 0.62, 1.0)), Vector3.ZERO), body])
	parts.append([Models.box(Vector3(0.008, 0.1, 0.07)), Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.12)), fin])
	parts.append([Models.box(Vector3(0.006, 0.04, 0.06)), Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 0.0)), fin])
	var m := Models.merge(parts)
	_meshes[key] = m
	return m

## Стайка рыб: кружит над рифом (анимируется в tick, только рядом с игроком)
static func add_school(w, r: RandomNumberGenerator, c: Vector3, ry: float) -> void:
	var cols := [Color(0.95, 0.75, 0.2), Color(0.35, 0.6, 0.95), Color(0.9, 0.45, 0.25), Color(0.75, 0.8, 0.85)]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = fish_mesh(cols[r.randi() % cols.size()])
	var n := r.randi_range(8, 14)
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = c
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 70.0
	mi.custom_aabb = AABB(Vector3(-5, -2, -5), Vector3(10, 4, 10))
	w.root.add_child(mi)
	var offs: Array = []
	for i in n:
		offs.append(Vector3(r.randf_range(1.5, 3.5), r.randf_range(-0.6, 0.6) * ry, r.randf() * 0.6))
	var sc := {"node": mi, "mm": mm, "c": c, "offs": offs, "sp": r.randf_range(0.35, 0.6) * (1.0 if r.randf() < 0.5 else -1.0), "ph": r.randf() * TAU}
	w.fish_schools.append(sc)
	_place_school(sc, 0.0)

static func _place_school(sc: Dictionary, t: float) -> void:
	var mm: MultiMesh = sc["mm"]
	var offs: Array = sc["offs"]
	var sp: float = sc["sp"]
	var n := offs.size()
	for i in n:
		var o: Vector3 = offs[i]
		var a := t * sp + float(sc["ph"]) + float(i) / n * TAU * 0.35 + o.z
		var p := Vector3(cos(a) * o.x, o.y + sin(t * 1.3 + i) * 0.15, sin(a) * o.x)
		# направление — по касательной к кругу
		var dir := Vector3(-sin(a), 0, cos(a)) * signf(sp)
		var b := Basis.looking_at(dir, Vector3.UP)
		b = b * Basis(Vector3.UP, sin(t * 9.0 + i) * 0.15)     # хвостом виляют
		mm.set_instance_transform(i, Transform3D(b, p))

## Анимация стаек рядом с игроком
static func tick(w, t: float) -> void:
	for sc in w.fish_schools:
		var c: Vector3 = sc["c"]
		var near: bool = Vector2(c.x - w.player_pos.x, c.z - w.player_pos.z).length() < 75.0
		(sc["node"] as Node3D).visible = near
		if near:
			_place_school(sc, t)

# ---------------- 0.34: живое дно ----------------
## Вдоль всех мелководий (по вершинам сетки рельефа): трава-взморник, камни, ракушки и морские звёзды,
## кустики кораллов, леса ламинарии; плюс ещё рифы со стайками рыб. Мелочь — MultiMesh кусками по 96 м
## (рисуется только вблизи). Ставится после пещер своим генератором: прежние номера объектов не сдвигаются.
const LIFE_CHUNK := 96.0
const REEF2_N := 48
const KELP_FOREST_N := 70

static func _inst_mat(rough: float, double: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color.WHITE
	m.roughness = rough
	if double:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## Меши мелочи дна (нормализованы: высота ~1 м, масштаб — в экземпляре)
static func _life_mesh(kind: String) -> Mesh:
	var key := "life_" + kind
	if _meshes.has(key):
		return _meshes[key]
	var parts: Array = []
	match kind:
		"grass":
			# пучок узких лент взморника
			var gm := _inst_mat(0.8, true)
			for i in 9:
				var a := i * 2.4
				var hl := 0.55 + float((i * 7) % 5) * 0.11
				var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.12 + float(i % 3) * 0.1)
				parts.append([Models.box(Vector3(0.035, hl, 0.006)), Transform3D(b, Vector3(cos(a) * 0.07, 0, sin(a) * 0.07) + b * Vector3(0, hl * 0.5, 0)), gm])
		"rock":
			var rm := Tex.mat("rock", Color(0.5, 0.52, 0.5), true, 0.6, {"roughness": 0.95})
			parts.append([Models.deformed(Models.sphere(0.5, 9, 6), 0.35, 77, Vector3(1.0, 0.6, 0.85)), Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0)), rm])
		"star":
			# морская звезда: пять лучей
			var sm := _inst_mat(0.6)
			parts.append([Models.cyl(0.035, 0.04, 0.025, 8), Transform3D(Basis.IDENTITY, Vector3(0, 0.012, 0)), sm])
			for i in 5:
				var a2 := i * TAU / 5.0
				var bs := Basis(Vector3.UP, a2)
				parts.append([Models.box(Vector3(0.16, 0.02, 0.045)), Transform3D(bs * Basis(Vector3.FORWARD, 0.0), bs * Vector3(0.08, 0.01, 0)), sm])
		"shell":
			# ракушки и галька горсткой
			var shm := _inst_mat(0.45)
			for i in 4:
				var a3 := i * 1.7
				parts.append([Models.sphere(0.05 + 0.015 * float(i % 2), 8, 5), Transform3D(Basis(Vector3.UP, a3).scaled(Vector3(1.0, 0.45, 0.75)), Vector3(cos(a3) * 0.12, 0.012, sin(a3) * 0.1)), shm])
		"coral":
			# кустик коралла: веточки и «мозг»
			var cm := _inst_mat(0.7)
			parts.append([Models.sphere(0.22, 10, 6), Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.55, 0.9)), Vector3(0.18, 0.06, 0.05)), cm])
			parts.append([Models.cyl(0.035, 0.05, 0.35, 6), Transform3D(Basis.IDENTITY, Vector3(-0.1, 0.17, 0)), cm])
			for i in 4:
				var a4 := i * TAU / 4.0 + 0.4
				var bb := Basis(Vector3.UP, a4) * Basis(Vector3.RIGHT, 0.65)
				parts.append([Models.cyl(0.018, 0.03, 0.3, 5), Transform3D(bb, Vector3(-0.1, 0.32, 0) + bb * Vector3(0, 0.15, 0)), cm])
		"kelp":
			# лента ламинарии из двух звеньев, высота 1
			var kc := Tex.mat("leaves", Color(0.42, 0.55, 0.22), false, 1.0, {"double": true, "roughness": 0.8})
			var b1 := Basis(Vector3.FORWARD, 0.12)
			parts.append([Models.box(Vector3(0.15, 0.55, 0.012)), Transform3D(b1, b1 * Vector3(0, 0.275, 0)), kc])
			var top := b1 * Vector3(0, 0.55, 0)
			var b2 := Basis(Vector3.FORWARD, 0.38)
			parts.append([Models.box(Vector3(0.12, 0.48, 0.012)), Transform3D(b2, top + b2 * Vector3(0, 0.24, 0)), kc])
	var m := Models.merge(parts)
	_meshes[key] = m
	return m

static func scatter_life(w) -> void:
	var t0 := Time.get_ticks_msec()
	var r := RandomNumberGenerator.new()
	r.seed = int(w.seed_v) * 7919 + 977
	var T: Terrain = w.terrain
	var CELL := Terrain.CELL
	var bins := {}      # [вид, кусок] -> [Transform3D…], [Color…]
	var add := func(kind: String, tf: Transform3D, col: Color) -> void:
		var key := "%s|%d|%d" % [kind, floori(tf.origin.x / LIFE_CHUNK), floori(tf.origin.z / LIFE_CHUNK)]
		if not bins.has(key):
			bins[key] = [kind, [], []]
		bins[key][1].append(tf)
		bins[key][2].append(col)
	var grass_cols := [Color(0.3, 0.5, 0.18), Color(0.38, 0.55, 0.2), Color(0.45, 0.5, 0.2), Color(0.25, 0.42, 0.2)]
	var star_cols := [Color(0.95, 0.45, 0.2), Color(0.9, 0.3, 0.35), Color(0.95, 0.75, 0.3), Color(0.55, 0.35, 0.8)]
	var shell_cols := [Color(0.92, 0.88, 0.8), Color(0.85, 0.7, 0.62), Color(0.75, 0.72, 0.7), Color(0.95, 0.82, 0.75)]
	var n_inst := 0
	var mon_ok := {}
	for j in range(1, Terrain.GRID):
		for i in range(1, Terrain.GRID):
			var hv: float = T.h[j * Terrain.N + i]
			if hv > -1.8 or hv < -12.5:
				continue
			var cx := -Terrain.WORLD_SIZE / 2.0 + i * CELL
			var cz := -Terrain.WORLD_SIZE / 2.0 + j * CELL
			# не на монументах (корабли, причалы): проверка кусками по 32 м
			var mk := Vector2i(floori(cx / 32.0), floori(cz / 32.0))
			if not mon_ok.has(mk):
				mon_ok[mk] = w._mon_gap(cx, cz) > 14.0
			if not mon_ok[mk]:
				continue
			var by_wreck := false
			for sm in w.sunken:
				if Vector2(float(sm["x"]) - cx, float(sm["z"]) - cz).length() < 15.0:
					by_wreck = true
			if by_wreck:
				continue
			var snow := T.biome(cx, cz) == Terrain.B_SNOW
			var tries := 3 if hv > -7.0 else 2
			for k in tries:
				var x := cx + r.randf_range(-0.5, 0.5) * CELL
				var z := cz + r.randf_range(-0.5, 0.5) * CELL
				var y: float = w.h(x, z)
				var room := Player.WATER_Y - y - 0.3
				if room < 0.35:
					continue
				var roll := r.randf()
				var yaw := Basis(Vector3.UP, r.randf() * TAU)
				if roll < 0.55:
					var s := minf(r.randf_range(0.6, 1.3), room / 1.2)
					add.call("grass", Transform3D(yaw * Basis.from_scale(Vector3(s, s, s)), Vector3(x, y - 0.03, z)), grass_cols[r.randi() % 4])
					if r.randf() < 0.5:
						var x2 := x + r.randf_range(-0.6, 0.6)
						var z2 := z + r.randf_range(-0.6, 0.6)
						add.call("grass", Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3.ONE * s * 0.8), Vector3(x2, w.h(x2, z2) - 0.03, z2)), grass_cols[r.randi() % 4])
				elif roll < 0.7:
					var s2 := r.randf_range(0.5, 1.6)
					add.call("rock", Transform3D(yaw * Basis.from_scale(Vector3(s2, s2 * r.randf_range(0.6, 1.1), s2)), Vector3(x, y - 0.12 * s2, z)), Color.WHITE)
				elif roll < 0.8 and hv > -7.0:
					add.call("shell", Transform3D(yaw, Vector3(x, y, z)), shell_cols[r.randi() % 4])
				elif roll < 0.86:
					add.call("star", Transform3D(yaw * Basis.from_scale(Vector3.ONE * r.randf_range(0.8, 1.4)), Vector3(x, y + 0.005, z)), star_cols[r.randi() % 4])
				elif not snow and hv < -2.2:
					var s3 := minf(r.randf_range(0.7, 1.5), room / 0.7)
					add.call("coral", Transform3D(yaw * Basis.from_scale(Vector3.ONE * s3), Vector3(x, y - 0.04, z)), CORAL_COLORS[r.randi() % CORAL_COLORS.size()])
				n_inst += 1
	# леса ламинарии и ещё рифы — по местам у берегов
	var cand := _candidates(w, r, 9000)
	w.kelp_forests = []
	var used: Array = []
	for m in w.sunken:
		used.append(Vector2(float(m["x"]), float(m["z"])))
	var forests := 0
	for c: Vector4 in cand:
		if forests >= KELP_FOREST_N:
			break
		if c.z > -2.8 or c.z < -10.0 or not _far(used, c.x, c.y, 34.0):
			continue
		used.append(Vector2(c.x, c.y))
		forests += 1
		w.kelp_forests.append(Vector3(c.x, c.z, c.y))
		var rad := r.randf_range(3.5, 6.5)
		for b in r.randi_range(26, 44):
			var a := r.randf() * TAU
			var dd := sqrt(r.randf()) * rad
			var x3 := c.x + cos(a) * dd
			var z3 := c.y + sin(a) * dd
			var y3: float = w.h(x3, z3)
			var hl := minf(r.randf_range(1.2, 3.4), Player.WATER_Y - y3 - 0.45)
			if hl < 0.5:
				continue
			add.call("kelp", Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.FORWARD, r.randf_range(-0.2, 0.2)) * Basis.from_scale(Vector3(1.0, hl, 1.0)), Vector3(x3, y3 - 0.05, z3)), Color.WHITE)
			n_inst += 1
		add_collect(w, "seaweed", c.x + r.randf_range(-1.5, 1.5), c.y + r.randf_range(-1.5, 1.5), r.randf() * TAU)
		if r.randf() < 0.5 and Player.WATER_Y - c.z > 2.0:
			add_school(w, r, Vector3(c.x, (c.z + Player.WATER_Y) * 0.5, c.y), minf(1.0, (Player.WATER_Y - c.z) * 0.25))
	var reefs := 0
	for c: Vector4 in cand:
		if reefs >= REEF2_N:
			break
		if c.z < -8.0 or c.z > -2.4 or not _far(used, c.x, c.y, 30.0):
			continue
		used.append(Vector2(c.x, c.y))
		reefs += 1
		_reef(w, r, c.x, c.y)
	# мелочь — MultiMesh по кускам
	for key in bins:
		var bin: Array = bins[key]
		var kind: String = bin[0]
		var tfs: Array = bin[1]
		var cols: Array = bin[2]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _life_mesh(kind)
		mm.instance_count = tfs.size()
		for q in tfs.size():
			mm.set_instance_transform(q, tfs[q])
			mm.set_instance_color(q, cols[q])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.name = "SeaLife_" + kind
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = {"grass": 60.0, "rock": 110.0, "star": 40.0, "shell": 40.0, "coral": 75.0, "kelp": 90.0}[kind]
		mi.visibility_range_end_margin = 8.0
		w.root.add_child(mi)
	w.sea_life = n_inst
	w.sea_life_chunks = bins.size()
	print("  живое дно: %d штук в %d кусках, лесов ламинарии %d, рифов ещё %d — %d мс" % [n_inst, bins.size(), forests, reefs, Time.get_ticks_msec() - t0])
