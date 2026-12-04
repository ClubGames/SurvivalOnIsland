class_name World
extends RefCounted
## Сборка мира: рельеф, монументы, растительность, интерактивные объекты

const VILLAGE_NAMES := ["Деревня Рыбаков", "Пальмовый Посёлок", "Тихая Гавань"]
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
var monuments: Array = []
var map_image: Image
var veg_body: StaticBody3D
var berry_mm: MultiMesh
var veg_counts := {}
var n_uid := 0
# ресурсы для добычи: деревья (из MultiMesh) и рудные глыбы
const HCELL := 8.0
var harvest_grid := {}       # Vector2i -> Array[Dictionary]
var harvest_all: Array = []
var depleted: Array = []
var chunk_mm := {}           # тип -> {ключ чанка: [MultiMesh, ...]}
var ore_meshes := {}

func _init(parent: Node3D, s: int) -> void:
	seed_v = s
	rng.seed = s
	seed(s)
	root = Node3D.new()
	root.name = "World"
	parent.add_child(root)
	var t0 := Time.get_ticks_msec()
	terrain = Terrain.new(s)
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
	root.add_child(veg_body)
	for m in monuments:
		m["baseY"] = terrain.height(m["x"], m["z"])
		Monuments.new(self, m).build()
	print("  монументы: %d мс" % (Time.get_ticks_msec() - t0))
	scatter_vegetation()
	print("  растительность: %d мс" % (Time.get_ticks_msec() - t0))
	scatter_loose()
	scatter_resources()
	map_image = terrain.build_map_image(512)
	print("  карта: %d мс" % (Time.get_ticks_msec() - t0))
	# стабильные номера объектов мира — по ним сохранение находит сундуки, кусты и подбираемое
	for i in interactables.size():
		interactables[i]["uid"] = i
	n_uid = interactables.size()
	randomize()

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
	var v1_cond := func(x: float, z: float, hh: float, d: float, rl: float) -> bool:
		var dw := Vector2(x - wx, z - wz).length()
		return hh > 3.0 and hh < 16.0 * rl and d < R * 0.75 and dw > 140.0 / rl and dw < 330.0 * rl
	_place("village", 26, v1_cond, {"flat": 5.0, "extra": {"villageName": VILLAGE_NAMES[0]}})
	_place("village", 26, func(x, z, hh, d, rl): return hh > 3 and hh < 18 * rl and d < R * 0.8, {"flat": 5.0, "gap": 220.0, "extra": {"villageName": VILLAGE_NAMES[1]}})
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
	for m in monuments:
		if m["type"] == "radio":
			m["target"] = h(m["x"], m["z"])

func near_monument(x: float, z: float, pad: float = 0.0) -> Dictionary:
	for m in monuments:
		if _dist_to(m, x, z) < float(m["r"]) + pad:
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

func _pine_mesh() -> ArrayMesh:
	var bark := Tex.mat("bark", Color.WHITE, false, 1.0)
	var leaf := Tex.mat("leaves", Color(0.65, 0.8, 0.6), true, 0.6)
	var parts := [[Models.cyl(0.15, 0.25, 2.5, 6), Transform3D(Basis.IDENTITY, Vector3(0, 1.25, 0)), bark]]
	for i in 3:
		parts.append([Models.cyl(0.0, 2.2 - i * 0.55, 2.6, 8), Transform3D(Basis.IDENTITY, Vector3(0, 2.4 + i * 1.6, 0)), leaf])
	return Models.merge(parts)

func _grass_mesh() -> ArrayMesh:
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
	return Vector2i(floori((x + 600.0) / size), floori((z + 600.0) / size))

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

func scatter_vegetation() -> void:
	var R := Terrain.ISLAND_RADIUS
	var T := terrain
	var palm := _palm_meshes()
	var meshes := {
		"palm_t": palm[0], "palm_l": palm[1], "tree": _tree_mesh(), "pine": _pine_mesh(),
		"rock": Models.deformed(Models.sphere(1.0, 10, 6), 0.3, seed_v, Vector3(1, 0.7, 1)),
		"bush": Models.deformed(Models.sphere(0.8, 9, 6), 0.25, seed_v + 5, Vector3(1, 0.7, 1)),
		"grass": _grass_mesh(),
	}
	(meshes["rock"] as ArrayMesh).surface_set_material(0, Tex.mat("rock", Color.WHITE, true, 0.5))
	(meshes["bush"] as ArrayMesh).surface_set_material(0, Tex.mat("leaves", Color(0.6, 0.75, 0.45), true, 0.8))
	var chunks := {}   # type -> {Vector2i: Array[Transform3D]}
	for k in ["palm", "tree", "pine", "rock", "bush", "grass"]:
		chunks[k] = {}
	var add := func(type: String, t: Transform3D, size: float) -> int:
		var key := _chunk_key(t.origin.x, t.origin.z, size)
		var d: Dictionary = chunks[type]
		if not d.has(key):
			d[key] = []
		d[key].append(t)
		return d[key].size() - 1
	var counts := {"palm": 0, "tree": 0, "pine": 0, "rock": 0, "bush": 0, "berry": 0, "grass": 0}
	var berry_xf := []
	var limits := {"palm": 420, "tree": 900, "pine": 300, "rock": 320, "bush": 700, "berry": 140, "grass": 30000}
	for t in 45000:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * R
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := T.height(x, z)
		if hh < 0.4:
			continue
		var sl := T.slope(x, z)
		var r := rng.randf()
		if hh < 5.5 and hh > 0.9 and counts["palm"] < limits["palm"] and r < 0.07 and near_monument(x, z, 5).is_empty():
			var s := rng.randf_range(0.8, 1.25)
			var tf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, hh - 0.1, z))
			var idx: int = add.call("palm", tf, 275.0)
			counts["palm"] += 1
			_add_tree("palm", tf, idx, _add_collider(x, z, 0.3 * s, hh - 1.0, hh + 8.0), 110)
			if rng.randf() < 0.25:
				add_pickup("coconut", x + rng.randf_range(-1.5, 1.5), z + rng.randf_range(-1.5, 1.5))
		elif hh > 3 and hh < 26 and sl < 0.35 and counts["tree"] < limits["tree"] and r < 0.05 + T.forest(x, z) * 0.25 and near_monument(x, z, 5).is_empty():
			var s := rng.randf_range(0.75, 1.35)
			var tf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.2), s)), Vector3(x, hh - 0.2, z))
			var idx: int = add.call("tree", tf, 275.0)
			counts["tree"] += 1
			_add_tree("tree", tf, idx, _add_collider(x, z, 0.35 * s, hh - 1.0, hh + 9.0), 150)
		elif hh > 18 and counts["pine"] < limits["pine"] and r < 0.25 and near_monument(x, z, 4).is_empty():
			var s := rng.randf_range(0.8, 1.4)
			var tf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, hh - 0.2, z))
			var idx: int = add.call("pine", tf, 275.0)
			counts["pine"] += 1
			_add_tree("pine", tf, idx, _add_collider(x, z, 0.3 * s, hh - 1.0, hh + 8.0), 150)
		elif counts["rock"] < limits["rock"] and r < 0.02 + sl * 0.1 and near_monument(x, z, 3).is_empty():
			var s := rng.randf_range(0.4, 2.2)
			var b := Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)).scaled(Vector3(s * rng.randf_range(0.8, 1.4), s, s * rng.randf_range(0.8, 1.4)))
			add.call("rock", Transform3D(b, Vector3(x, hh - s * 0.2, z)), 275.0)
			counts["rock"] += 1
			if s > 0.7:
				_add_collider(x, z, s * 0.8, hh - 1.0, hh + s * 0.5)
		elif hh > 2.5 and counts["bush"] < limits["bush"] and r < 0.06 and near_monument(x, z, 2).is_empty():
			var s := rng.randf_range(0.6, 1.3)
			var tf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, hh + 0.35 * s, z))
			add.call("bush", tf, 275.0)
			counts["bush"] += 1
			if counts["berry"] < limits["berry"] and rng.randf() < 0.25:
				var bt := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, hh - 0.1, z))
				interactables.append({"type": "bush", "index": berry_xf.size(), "xf": bt, "pos": Vector3(x, hh + 0.5, z), "has": true, "timer": 0.0, "name": "Ягодный куст"})
				berry_xf.append(bt)
				counts["berry"] += 1
		if hh > 2.6 and sl < 0.3 and counts["grass"] < limits["grass"] and near_monument(x, z, 0).is_empty():
			for k in 3:
				var gx := x + rng.randf_range(-3, 3)
				var gz := z + rng.randf_range(-3, 3)
				var gh := T.height(gx, gz)
				if gh < 2.6:
					continue
				var s := rng.randf_range(0.7, 1.5)
				add.call("grass", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(gx, gh - 0.02, gz)), CHUNK)
				counts["grass"] += 1
	chunk_mm = {"palm": {}, "tree": {}, "pine": {}}
	for key in chunks["palm"]:
		chunk_mm["palm"][key] = [_emit_multimesh(meshes["palm_t"], chunks["palm"][key], 900.0, true, "PalmT"),
			_emit_multimesh(meshes["palm_l"], chunks["palm"][key], 900.0, true, "PalmL")]
	for key in chunks["tree"]:
		chunk_mm["tree"][key] = [_emit_multimesh(meshes["tree"], chunks["tree"][key], 900.0, true, "Trees")]
	for key in chunks["pine"]:
		chunk_mm["pine"][key] = [_emit_multimesh(meshes["pine"], chunks["pine"][key], 900.0, true, "Pines")]
	for key in chunks["rock"]:
		_emit_multimesh(meshes["rock"], chunks["rock"][key], 500.0, true, "Rocks")
	for key in chunks["bush"]:
		_emit_multimesh(meshes["bush"], chunks["bush"][key], 260.0, true, "Bushes")
	for key in chunks["grass"]:
		_emit_multimesh(meshes["grass"], chunks["grass"][key], 85.0, false, "Grass")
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
	harvest_all.append(e)

func _add_tree(type: String, tf: Transform3D, idx: int, cs: CollisionShape3D, amount: int) -> void:
	var s := tf.basis.get_scale().x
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

## Удар инструментом по ресурсу: возвращает {id: количество}
func hit_harvest(e: Dictionary, gather: Dictionary) -> Dictionary:
	var out := {}
	if e["kind"] == "tree":
		var a := mini(int(gather.get("wood", 0)), int(e["left"]))
		if a <= 0:
			return out
		e["left"] = int(e["left"]) - a
		out["wood"] = a
	else:
		var a := mini(int(gather.get("ore", 0)), int(e["left"]))
		if a <= 0:
			return out
		e["left"] = int(e["left"]) - a
		match String(e["ore"]):
			"stone":
				out["stones"] = a
			"metal":
				out["metal_ore"] = a
				out["stones"] = maxi(1, a / 2)
			"sulfur":
				out["sulfur_ore"] = a
				out["stones"] = maxi(1, a / 3)
		# глыба уменьшается по мере добычи
		var k := 0.45 + 0.55 * float(e["left"]) / float(e["max"])
		(e["mesh"] as Node3D).scale = Vector3.ONE * k * float(e["s"])
	if int(e["left"]) <= 0:
		_deplete(e, true)
	return out

func _deplete(e: Dictionary, gone: bool) -> void:
	if e["kind"] == "tree":
		var lists: Dictionary = chunk_mm.get(e["type"], {})
		var tf: Transform3D = e["xf"]
		var hide := Transform3D(Basis.IDENTITY.scaled(Vector3(0.001, 0.001, 0.001)), tf.origin - Vector3(0, 50, 0))
		for mm in lists.get(e["key"], []):
			if mm != null:
				(mm as MultiMesh).set_instance_transform(int(e["idx"]), hide if gone else tf)
		(e["cs"] as CollisionShape3D).set_deferred("disabled", gone)
	else:
		(e["node"] as Node3D).visible = not gone
		(e["cs"] as CollisionShape3D).set_deferred("disabled", gone)
		if not gone:
			(e["mesh"] as Node3D).scale = Vector3.ONE * float(e["s"])
	if gone:
		e["timer"] = 600.0 if e["kind"] == "tree" else 420.0
		depleted.append(e)
	else:
		e["left"] = e["max"]

func _ore_mesh(kind: String) -> Mesh:
	if ore_meshes.has(kind):
		return ore_meshes[kind]
	var tint: Color = {"stone": Color(0.82, 0.82, 0.8), "metal": Color(0.78, 0.6, 0.5), "sulfur": Color(0.95, 0.88, 0.55)}[kind]
	var base := Models.deformed(Models.sphere(1.0, 12, 8), 0.28, seed_v + kind.length() * 7, Vector3(1.1, 0.75, 1.0))
	var parts: Array = [[base, Transform3D.IDENTITY, Tex.mat("rock", tint, true, 0.6)]]
	if kind != "stone":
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
	var limits := {"stone": 75, "metal": 55, "sulfur": 40, "cotton": 170}
	var cotton := _cotton_mesh()
	for t in 9000:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * Terrain.ISLAND_RADIUS * 0.93
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := h(x, z)
		if hh < 1.2 or not near_monument(x, z, 6).is_empty():
			continue
		var sl := terrain.slope(x, z)
		var r := rng.randf()
		if r < 0.45:
			if counts["cotton"] >= limits["cotton"] or hh > 22.0 or sl > 0.35:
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
			var kind := "stone"
			var q := rng.randf()
			if q < 0.3:
				kind = "metal"
			elif q < 0.5:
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
			var amount: int = {"stone": 260, "metal": 180, "sulfur": 160}[kind]
			var e := {"kind": "ore", "ore": kind, "pos": body.position, "r": 1.05 * s, "left": amount, "max": amount, "node": body, "mesh": mi, "cs": cs, "timer": 0.0, "s": s}
			body.set_meta("harvest", e)
			_grid_add(e)
			counts[kind] += 1
	veg_counts["ore"] = counts["stone"] + counts["metal"] + counts["sulfur"]
	veg_counts["cotton"] = counts["cotton"]

func set_plant(it: Dictionary, has: bool) -> void:
	it["has"] = has
	(it["node"] as Node3D).visible = has

func add_pickup(item: String, x: float, z: float, count: int = 1) -> void:
	var hh := h(x, z)
	if hh < 0.2:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = Models.sphere(0.16, 8, 6)
	mi.material_override = Tex.mat("bark", Color(0.45, 0.3, 0.15), false, 1.0)
	mi.position = Vector3(x, hh + 0.13, z)
	root.add_child(mi)
	interactables.append({"type": "pickup", "item": item, "count": count, "pos": mi.position, "node": mi, "name": Items.item_name(item)})

func scatter_loose() -> void:
	var n := 0
	for t in 4000:
		if n >= 36:
			break
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * Terrain.ISLAND_RADIUS * 0.95
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := h(x, z)
		if hh < 1.0 or terrain.slope(x, z) > 0.25 or not near_monument(x, z, 8).is_empty():
			continue
		var m := {"type": "loose", "kind": "barrel" if rng.randf() < 0.6 else "wood", "x": x, "z": z, "rot": rng.randf() * TAU, "baseY": hh - 0.05, "r": 1.0}
		Monuments.new(self, m).build()
		n += 1

func set_berries(it: Dictionary, visible: bool) -> void:
	berry_mm.set_instance_transform(it["index"], it["xf"] if visible else Transform3D(Basis.IDENTITY.scaled(Vector3(0.001, 0.001, 0.001)), it["pos"]))

func update(dt: float, elapsed: float, daylight: float) -> void:
	for it in interactables:
		if it["type"] == "container" and float(it["respawn"]) > 0.0 and it["empty"]:
			it["timer"] -= dt
			if it["timer"] <= 0.0:
				it["items"] = Inv.from_dict(Items.roll_loot(it["kind"]), 12)
				it["empty"] = false
		elif it["type"] == "plant" and not it["has"]:
			it["timer"] -= dt
			if it["timer"] <= 0.0:
				set_plant(it, true)
		elif it["type"] == "bush" and not it["has"]:
			it["timer"] -= dt
			if it["timer"] <= 0.0:
				it["has"] = true
				set_berries(it, true)
	for i in range(depleted.size() - 1, -1, -1):
		var e: Dictionary = depleted[i]
		e["timer"] = float(e["timer"]) - dt
		if float(e["timer"]) <= 0.0:
			depleted.remove_at(i)
			_deplete(e, false)
	var night := 1.0 - daylight
	for b in beams:
		var node: Node3D = b["node"]
		node.rotation.y += dt * 0.6
		node.visible = night > 0.3
		(b["glass"] as StandardMaterial3D).emission_energy_multiplier = 0.3 + night * 2.5
	for l in blinkers:
		(l as Node3D).visible = sin(elapsed * 3.0) > 0.0
