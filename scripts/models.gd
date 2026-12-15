@tool
class_name Models
extends RefCounted
## Процедурные модели: оружие, ящики, растительность

static func _mi(mesh: Mesh, m: Material, pos: Vector3, rot: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func cyl(rt: float, rb: float, h: float, seg: int = 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func sphere(r: float, seg: int = 10, rings: int = 6) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = rings
	return s

## Холодное оружие и инструменты держатся вертикально: рукоять вдоль +Y, хват в начале координат
static func is_upright(id: String) -> bool:
	return Items.WEAPONS.has(id) and bool(Items.WEAPONS[id]["melee"]) and id != "fists" and id != "rock"

static func _marker(nm: String, pos: Vector3, parent: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n

## ---- детали для моделей в руках (0.21.1) ----

## Цилиндр от точки a до точки b (радиусы ra у a и rb у b)
static func _seg(parent: Node3D, m: Material, a: Vector3, b: Vector3, ra: float, rb: float, segs: int = 8) -> MeshInstance3D:
	var d := b - a
	var mi := MeshInstance3D.new()
	mi.mesh = cyl(rb, ra, maxf(d.length(), 0.0005), segs)
	mi.material_override = m
	var y := d.normalized()
	var q := Quaternion(Vector3.UP, y) if y.dot(Vector3.UP) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	mi.transform = Transform3D(Basis(q), (a + b) * 0.5)
	parent.add_child(mi)
	return mi

## Обмотка рукояти (верёвка, кожа, ткань): n чуть наклонённых витков от y0 до y1
static func _wrap(parent: Node3D, m: Material, y0: float, y1: float, r: float, n: int, off: Vector3 = Vector3.ZERO) -> void:
	var step := (y1 - y0) / float(n)
	for i in n:
		var y := y0 + (float(i) + 0.5) * step
		_mi(cyl(r, r, absf(step) * 0.86, 10), m, off + Vector3(0, y, 0), Vector3(0.2 if i % 2 == 0 else -0.2, 0, 0.12), parent)

## Перевязка крест-накрест (там, где голова инструмента сидит на рукояти)
static func _cross_tie(parent: Node3D, m: Material, c: Vector3, w: float, h: float, depth: float) -> void:
	var diag := sqrt(w * w + h * h)
	for sx: float in [-1.0, 1.0]:
		for s: float in [-1.0, 1.0]:
			_mi(box(Vector3(0.005, diag, 0.011)), m, c + Vector3(sx * depth * 0.5, 0, 0), Vector3(s * atan2(w, h), 0, 0), parent)
	_mi(box(Vector3(depth + 0.004, 0.011, w + 0.01)), m, c + Vector3(0, h * 0.42, 0), Vector3.ZERO, parent)
	_mi(box(Vector3(depth + 0.004, 0.011, w + 0.01)), m, c - Vector3(0, h * 0.42, 0), Vector3.ZERO, parent)

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, outward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.dot(outward) > 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
		n = -n
	var nn := (-n).normalized() if n.length() > 0.0 else outward.normalized()
	for p in [[a, ua], [b, ub], [c, uc]]:
		st.set_normal(nn)
		st.set_uv(p[1])
		st.add_vertex(p[0])

## Плоская деталь по контуру: клинок, топор, наконечник. Контур — в плоскости YZ (x точки — координата Z, y — Y),
## толщина — по X. К режущей кромке деталь тоньше: spine_u — где обух, span — ширина до кромки, edge_k — доля толщины у кромки
static func slab(poly: PackedVector2Array, thick: float, spine_u: float = 0.0, span: float = 1.0, edge_k: float = 1.0, uv_k: float = 4.0) -> ArrayMesh:
	var tris := Geometry2D.triangulate_polygon(poly)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := poly.size()
	var th := PackedFloat32Array()
	for p in poly:
		th.append(thick * 0.5 * lerpf(1.0, edge_k, clampf(absf(p.x - spine_u) / maxf(span, 0.0001), 0.0, 1.0)))
	for side: float in [1.0, -1.0]:
		for t in range(0, tris.size(), 3):
			var i0 := tris[t]
			var i1 := tris[t + 1]
			var i2 := tris[t + 2]
			_tri(st, Vector3(side * th[i0], poly[i0].y, poly[i0].x), Vector3(side * th[i1], poly[i1].y, poly[i1].x), Vector3(side * th[i2], poly[i2].y, poly[i2].x),
				poly[i0] * uv_k, poly[i1] * uv_k, poly[i2] * uv_k, Vector3(side, 0, 0))
	var area := 0.0
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	for i in n:
		var j := (i + 1) % n
		var a := poly[i]
		var b := poly[j]
		var e := b - a
		var o2 := Vector2(e.y, -e.x) if area > 0.0 else Vector2(-e.y, e.x)
		var out := Vector3(0, o2.y, o2.x)
		var p0 := Vector3(th[i], a.y, a.x)
		var p1 := Vector3(th[j], b.y, b.x)
		var p2 := Vector3(-th[j], b.y, b.x)
		var p3 := Vector3(-th[i], a.y, a.x)
		var l := e.length() * uv_k
		_tri(st, p0, p1, p2, Vector2(0, 0), Vector2(l, 0), Vector2(l, 0.05), out)
		_tri(st, p0, p2, p3, Vector2(0, 0), Vector2(l, 0.05), Vector2(0, 0.05), out)
	# с индексами: Models.merge (SurfaceTool.append_from) теряет неиндексированные меши, если в той же поверхности уже есть индексированные
	st.index()
	st.generate_tangents()
	return st.commit()

## Слить все простые детали модели в один меш (для оружия в руках NPC: меньше узлов и вызовов отрисовки).
## Пламя, свет, маркеры и полупрозрачное остаются отдельными узлами
static func flatten(g: Node3D) -> void:
	var parts := []
	for c in g.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.get_child_count() > 0:
			continue
		var mat := mi.material_override
		if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		if mat == null:
			continue
		parts.append([mi.mesh, mi.transform, mat, mi])
	if parts.size() < 2:
		return
	var plist := []
	for p in parts:
		var mi: MeshInstance3D = p[3]
		plist.append([p[0], mi.transform, p[2]])
		g.remove_child(mi)
		mi.free()
	var one := MeshInstance3D.new()
	one.name = "Merged"
	one.mesh = merge(plist)
	g.add_child(one)
	g.move_child(one, 0)

## Оружие для NPC: модель собирается и сливается в один меш один раз на вид оружия, дальше — экземпляры с общими мешами.
## Кэш — PackedScene (ресурс), а не узлы: узлы в статических переменных роняют игру при выходе
static var _npc_weapons := {}
static func npc_weapon(id: String) -> Node3D:
	if not _npc_weapons.has(id):
		var t := weapon(id)
		flatten(t)
		for c in t.find_children("*", "", true, false):
			c.owner = t
		var ps := PackedScene.new()
		if ps.pack(t) != OK:
			return t
		t.free()
		_npc_weapons[id] = ps
	return (_npc_weapons[id] as PackedScene).instantiate() as Node3D

## Модель оружия/инструмента. Хват — в (0,0,0).
## Холодное: рукоять вдоль +Y, лезвие/боёк смотрит в -Z. Огнестрел: ствол в -Z, рукоятка под хватом.
## У огнестрела есть узлы "Muzzle" (дуло) и "LeftGrip" (куда кладётся левая рука).
## 0.21.1: модели подробнее и похожи на свои иконки (киянка — деревянная, мачете — широкий изогнутый клинок,
## дубина с гвоздями, револьвер с барабаном, двустволка-вертикалка и т. д.)
static func weapon(id: String, att: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var wood := Tex.tint("wood", Color(0.42, 0.26, 0.13), 2.0)
	var light_wood := Tex.tint("wood", Color(0.55, 0.37, 0.2), 2.5)
	var dark_wood := Tex.mat("bark", Color(0.62, 0.47, 0.34), false, 3.0)
	var iron := Tex.mat("metal", Color(0.52, 0.53, 0.55), false, 3.0, {"metallic": 0.25, "roughness": 0.45})
	var steel := Tex.color_mat(Color(0.88, 0.88, 0.86), {"metallic": 0.15, "roughness": 0.35})
	var dark := Tex.color_mat(Color(0.2, 0.2, 0.21), {"roughness": 0.5, "metallic": 0.3})
	var rust := Tex.mat("rust", Color.WHITE, false, 2.5, {"metallic": 0.3, "roughness": 0.7})
	var stone := Tex.mat("rock", Color(0.8, 0.78, 0.74), false, 4.0)
	var rope := Tex.mat("canvas", Color(0.8, 0.66, 0.44), false, 5.0)
	var wrap := Tex.mat("cloth", Color(0.33, 0.25, 0.19), false, 4.0)
	var leather := Tex.mat("leather", Color.WHITE, false, 4.0, {"roughness": 0.75})
	var brass := Tex.color_mat(Color(0.8, 0.62, 0.3), {"metallic": 0.8, "roughness": 0.35})
	# лезвия — без текстуры и почти без металлического блеска, иначе отражают небо и выглядят синими
	var blade_m := Tex.color_mat(Color(0.5, 0.5, 0.49), {"metallic": 0.15, "roughness": 0.5})
	var dark_blade := Tex.color_mat(Color(0.36, 0.37, 0.39), {"metallic": 0.15, "roughness": 0.45})
	var r90 := Vector3(PI / 2.0, 0, 0)
	match id:
		"rock":
			# булыжник с кулак, неровный, с плоским сколом (как на иконке)
			var rk := MeshInstance3D.new()
			rk.mesh = deformed(sphere(0.088, 16, 10), 0.32, 41, Vector3(1.2, 0.82, 1.0))
			rk.material_override = stone
			rk.position = Vector3(0, 0.05, -0.02)
			rk.rotation = Vector3(0.3, 0.5, 0.2)
			g.add_child(rk)
			var chip := MeshInstance3D.new()
			chip.mesh = deformed(sphere(0.05, 10, 6), 0.25, 7, Vector3(1.1, 0.45, 1.0))
			chip.material_override = Tex.mat("rock", Color(0.92, 0.9, 0.86), false, 5.0)
			chip.position = Vector3(0.03, 0.105, -0.045)
			chip.rotation = Vector3(-0.3, 0.8, 0.25)
			g.add_child(chip)
		"hammer":
			# киянка, как на иконке: тёмная рукоять с обмоткой, крупная деревянная голова с железными обручами
			_seg(g, dark_wood, Vector3(0, -0.1, 0), Vector3(0, 0.44, 0.004), 0.022, 0.018, 8)
			_wrap(g, leather, -0.08, 0.07, 0.025, 6)
			_mi(cyl(0.027, 0.024, 0.02, 8), rope, Vector3(0, -0.095, 0), Vector3.ZERO, g)
			var hy := 0.42
			_mi(cyl(0.048, 0.048, 0.17, 12), light_wood, Vector3(0, hy, -0.01), r90, g)
			for zz: float in [-0.085, 0.065]:
				_mi(cyl(0.05, 0.05, 0.02, 12), rust, Vector3(0, hy, zz), r90, g)
			_mi(cyl(0.051, 0.051, 0.016, 12), iron, Vector3(0, hy, -0.01), r90, g)
			_mi(cyl(0.04, 0.04, 0.004, 12), dark_wood, Vector3(0, hy, -0.097), r90, g)
			_cross_tie(g, rope, Vector3(0, hy - 0.055, 0.0), 0.03, 0.05, 0.042)
			for s: float in [-1.0, 1.0]:
				_mi(cyl(0.004, 0.004, 0.01, 6), dark, Vector3(s * 0.05, hy + 0.012, -0.01), Vector3(0, 0, PI / 2.0), g)
		"torch":
			# факел: палка, спиральная обмотка тряпкой, пропитанный смолой ком сверху, пламя и свет "Light"
			_seg(g, dark_wood, Vector3(0, -0.1, 0), Vector3(0, 0.45, 0), 0.02, 0.017, 8)
			var rag := Tex.mat("cloth", Color(0.42, 0.33, 0.22), false, 4.0)
			var tar := Tex.mat("cloth", Color(0.18, 0.13, 0.09), false, 4.0)
			_wrap(g, rag, 0.22, 0.4, 0.024, 7)
			_mi(cyl(0.034, 0.028, 0.1, 10), tar, Vector3(0, 0.45, 0), Vector3.ZERO, g)
			_mi(sphere(0.034, 10, 6), tar, Vector3(0, 0.5, 0), Vector3.ZERO, g).scale = Vector3(1.0, 0.6, 1.0)
			for yy: float in [0.41, 0.48]:
				_mi(cyl(0.036, 0.036, 0.012, 10), rope, Vector3(0, yy, 0), Vector3(0.15, 0, 0), g)
			var flame := Node3D.new()
			flame.name = "Flame"
			flame.position = Vector3(0, 0.52, 0)
			g.add_child(flame)
			var fo := StandardMaterial3D.new()
			fo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fo.albedo_color = Color(1.0, 0.42, 0.06, 0.85)
			fo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var fm := StandardMaterial3D.new()
			fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fm.albedo_color = Color(1.0, 0.66, 0.15, 0.9)
			fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var fi := StandardMaterial3D.new()
			fi.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fi.albedo_color = Color(1.0, 0.9, 0.5)
			_mi(cyl(0.0, 0.045, 0.16, 8), fo, Vector3(0, 0.07, 0), Vector3.ZERO, flame)
			_mi(cyl(0.0, 0.03, 0.12, 7), fm, Vector3(0.008, 0.06, 0.004), Vector3(0, 0, -0.15), flame)
			_mi(cyl(0.0, 0.02, 0.08, 7), fi, Vector3(0, 0.035, 0), Vector3.ZERO, flame)
			_mi(sphere(0.04, 8, 5), fo, Vector3(0, 0.0, 0), Vector3.ZERO, flame)
			_mi(cyl(0.0, 0.016, 0.07, 6), fm, Vector3(-0.022, 0.06, 0.01), Vector3(0, 0, 0.35), flame)
			var lt := OmniLight3D.new()
			lt.name = "Light"
			lt.position = Vector3(0, 0.64, 0)
			lt.light_color = Color(1.0, 0.62, 0.3)
			lt.light_energy = 1.6
			lt.omni_range = 11.0
			lt.omni_attenuation = 1.3
			lt.shadow_enabled = false
			g.add_child(lt)
		"club":
			# дубина, как на иконке: толстая к концу, с округлым навершием, кривые гвозди торчат во все стороны, кожаная рукоять
			_seg(g, dark_wood, Vector3(0, -0.1, 0), Vector3(0, 0.2, 0), 0.024, 0.03, 10)
			_seg(g, dark_wood, Vector3(0, 0.2, 0), Vector3(0.004, 0.56, -0.006), 0.03, 0.052, 10)
			_mi(sphere(0.052, 12, 7), dark_wood, Vector3(0.004, 0.56, -0.006), Vector3.ZERO, g).scale = Vector3(1.0, 0.7, 1.0)
			_wrap(g, leather, -0.085, 0.09, 0.028, 7)
			_mi(cyl(0.03, 0.026, 0.022, 10), rope, Vector3(0, -0.098, 0), Vector3.ZERO, g)
			_mi(cyl(0.047, 0.045, 0.035, 10), rust, Vector3(0.002, 0.36, -0.003), Vector3.ZERO, g)
			var nails := [[0.3, 0.42], [2.3, 0.45], [4.2, 0.43], [1.2, 0.5], [3.3, 0.52], [5.3, 0.5], [0.4, 0.57], [2.5, 0.58], [4.4, 0.6]]
			for nl: Array in nails:
				var a: float = nl[0]
				var y: float = nl[1]
				var rr := 0.03 + (y - 0.2) / 0.36 * 0.022
				var dirv := Vector3(cos(a), 0.18, sin(a)).normalized()
				var base := Vector3(cos(a) * rr * 0.7, y, sin(a) * rr * 0.7)
				_seg(g, iron, base, base + dirv * 0.06, 0.0045, 0.0025, 5)
				_seg(g, rust, base + dirv * 0.056, base + dirv * 0.062, 0.008, 0.008, 6)
		"machete":
			# мачете, как на иконке: широкий клинок, расширяется к концу, со скошенным концом; ржавые пятна; рукоять в коже
			_mi(cyl(0.021, 0.024, 0.16, 10), leather, Vector3(0, 0, 0), Vector3.ZERO, g)
			_wrap(g, wrap, -0.06, 0.06, 0.0245, 5)
			_mi(cyl(0.026, 0.023, 0.022, 10), brass, Vector3(0, -0.09, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.028, 0.022, 0.07)), brass, Vector3(0, 0.088, -0.004), Vector3.ZERO, g)
			for yy: float in [-0.04, 0.035]:
				_mi(cyl(0.004, 0.004, 0.052, 6), brass, Vector3(0, yy, 0), Vector3(0, 0, PI / 2.0), g)
			var bp := PackedVector2Array([Vector2(0.016, 0.095), Vector2(0.018, 0.3), Vector2(0.014, 0.47), Vector2(-0.004, 0.55),
				Vector2(-0.05, 0.565), Vector2(-0.074, 0.53), Vector2(-0.072, 0.43), Vector2(-0.058, 0.26), Vector2(-0.038, 0.11), Vector2(-0.024, 0.095)])
			var blade := MeshInstance3D.new()
			blade.mesh = slab(bp, 0.007, 0.016, 0.085, 0.22)
			blade.material_override = blade_m
			g.add_child(blade)
			var rp := PackedVector2Array([Vector2(0.012, 0.16), Vector2(0.013, 0.3), Vector2(-0.01, 0.34), Vector2(-0.03, 0.27), Vector2(-0.02, 0.18)])
			var rpatch := MeshInstance3D.new()
			rpatch.mesh = slab(rp, 0.0074, 0.016, 0.085, 0.22)
			rpatch.material_override = rust
			g.add_child(rpatch)
			var rp2 := PackedVector2Array([Vector2(-0.02, 0.44), Vector2(-0.01, 0.5), Vector2(-0.035, 0.53), Vector2(-0.05, 0.48)])
			var rpatch2 := MeshInstance3D.new()
			rpatch2.mesh = slab(rp2, 0.0076, 0.016, 0.085, 0.22)
			rpatch2.material_override = rust
			g.add_child(rpatch2)
			_mi(box(Vector3(0.0078, 0.4, 0.004)), dark, Vector3(0, 0.3, 0.016), Vector3.ZERO, g)
		"sword":
			# меч, как на иконке: тёмный клинок с долом, крестовина с утолщениями на концах, обмотанная рукоять, круглое навершие
			_mi(cyl(0.019, 0.021, 0.17, 10), leather, Vector3(0, 0, 0), Vector3.ZERO, g)
			_wrap(g, wrap, -0.07, 0.07, 0.0215, 7)
			_mi(sphere(0.03, 10, 6), iron, Vector3(0, -0.105, 0), Vector3.ZERO, g)
			_mi(cyl(0.012, 0.012, 0.02, 8), iron, Vector3(0, -0.13, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.026, 0.026, 0.16)), iron, Vector3(0, 0.097, 0), Vector3.ZERO, g)
			for s: float in [-1.0, 1.0]:
				_mi(sphere(0.019, 8, 5), iron, Vector3(0, 0.097, s * 0.085), Vector3.ZERO, g)
			_mi(box(Vector3(0.03, 0.03, 0.04)), dark, Vector3(0, 0.097, 0), Vector3.ZERO, g)
			var sp := PackedVector2Array([Vector2(0.03, 0.11), Vector2(0.027, 0.6), Vector2(0.0, 0.76), Vector2(-0.027, 0.6), Vector2(-0.03, 0.11)])
			var sblade := MeshInstance3D.new()
			sblade.mesh = slab(sp, 0.01, 0.0, 0.03, 0.3)
			sblade.material_override = dark_blade
			g.add_child(sblade)
			var fp := PackedVector2Array([Vector2(0.0065, 0.13), Vector2(0.005, 0.55), Vector2(0.0, 0.59), Vector2(-0.005, 0.55), Vector2(-0.0065, 0.13)])
			var fuller := MeshInstance3D.new()
			fuller.mesh = slab(fp, 0.0104, 0.0, 0.03, 0.3)
			fuller.material_override = dark
			g.add_child(fuller)
			# светлые заточенные кромки с обеих сторон
			for es: float in [-1.0, 1.0]:
				var ep := PackedVector2Array([Vector2(es * 0.02, 0.14), Vector2(es * 0.018, 0.6), Vector2(0.0, 0.725), Vector2(0.0, 0.76), Vector2(es * 0.027, 0.6), Vector2(es * 0.03, 0.11)])
				if es > 0.0:
					ep.reverse()
				var edge := MeshInstance3D.new()
				edge.mesh = slab(ep, 0.0108, 0.0, 0.03, 0.3)
				edge.material_override = steel
				g.add_child(edge)
		"bow":
			# лук: древко вертикально (+Y), рукоять в 0, плечи изогнуты к стрелку (+Z), концы загнуты обратно; тетива сзади
			var L := 0.56
			var k := 0.11
			var n := 8
			for side: float in [-1.0, 1.0]:
				for i in n:
					var y0 := float(i) / n * L
					var y1 := float(i + 1) / n * L
					var z0 := k * pow(y0 / L, 2.0) - 0.03 * pow(maxf(0.0, y0 / L - 0.85) / 0.15, 2.0)
					var z1 := k * pow(y1 / L, 2.0) - 0.03 * pow(maxf(0.0, y1 / L - 0.85) / 0.15, 2.0)
					var r0 := 0.017 - 0.009 * float(i) / n
					var limb := _seg(g, wood, Vector3(0, side * y0, z0), Vector3(0, side * y1, z1), r0, r0 - 0.0011, 6)
					limb.scale = Vector3(1.6, 1.0, 1.0)
				_mi(cyl(0.011, 0.011, 0.03, 6), leather, Vector3(0, side * (L - 0.035), k * 0.92), Vector3.ZERO, g)
				_mi(cyl(0.0185, 0.0185, 0.012, 8), rope, Vector3(0, side * 0.075, 0.0), Vector3.ZERO, g)
			_mi(cyl(0.022, 0.022, 0.14, 8), leather, Vector3(0, 0, 0), Vector3.ZERO, g)
			_wrap(g, rope, -0.06, 0.06, 0.023, 4)
			_mi(box(Vector3(0.012, 0.03, 0.01)), leather, Vector3(0.022, 0.03, -0.005), Vector3.ZERO, g)
			# тетива
			_mi(cyl(0.0022, 0.0022, L * 2.0 - 0.02, 4), Tex.color_mat(Color(0.9, 0.86, 0.75)), Vector3(0, 0, k + 0.004), Vector3.ZERO, g)
			# стрела на тетиве: наконечник, оперение из трёх перьев
			_mi(cyl(0.0055, 0.0055, 0.68, 5), light_wood, Vector3(0.018, 0.02, k - 0.33), r90, g)
			_mi(cyl(0.0, 0.013, 0.05, 4), iron, Vector3(0.018, 0.02, k - 0.69), Vector3(-PI / 2.0, 0, 0), g)
			_mi(cyl(0.007, 0.007, 0.015, 5), rope, Vector3(0.018, 0.02, k - 0.66), r90, g)
			var feather := Tex.color_mat(Color(0.92, 0.9, 0.85))
			for fi in 3:
				var fa := float(fi) * TAU / 3.0
				_mi(box(Vector3(0.002, 0.02, 0.075)), feather if fi > 0 else Tex.color_mat(Color(0.75, 0.22, 0.15)),
					Vector3(0.018 + cos(fa) * 0.009, 0.02 + sin(fa) * 0.009, k - 0.055), Vector3(0, 0, fa + PI / 2.0), g)
			_marker("Muzzle", Vector3(0.018, 0.02, -0.6), g)
			_marker("LeftGrip", Vector3(0.0, 0.0, k + 0.03), g)
			_marker("Sight", Vector3(0.018, 0.045, 0.05), g)
		"stone_hatchet", "hatchet":
			# топор, как на иконке: тёмная рукоять с обмоткой, плоское лезвие-клин, примотанное верёвкой крест-накрест
			var is_stone := id == "stone_hatchet"
			var top := 0.45
			_seg(g, dark_wood, Vector3(0, -0.1, 0), Vector3(0, 0.25, 0.006), 0.023, 0.02, 8)
			_seg(g, dark_wood, Vector3(0, 0.25, 0.006), Vector3(0, 0.52, -0.004), 0.02, 0.021, 8)
			_wrap(g, leather if not is_stone else rope, -0.085, 0.06, 0.025, 6)
			var hp := PackedVector2Array([Vector2(0.03, top - 0.045), Vector2(0.03, top + 0.045), Vector2(-0.04, top + 0.06), Vector2(-0.11, top + 0.09),
				Vector2(-0.135, top + 0.06), Vector2(-0.142, top - 0.01), Vector2(-0.125, top - 0.07), Vector2(-0.1, top - 0.08), Vector2(-0.04, top - 0.05)])
			var head := MeshInstance3D.new()
			head.mesh = slab(hp, 0.04 if is_stone else 0.03, 0.03, 0.17, 0.25)
			head.material_override = stone if is_stone else blade_m
			g.add_child(head)
			if not is_stone:
				# светлая заточенная кромка
				var ep := PackedVector2Array([Vector2(-0.115, top + 0.085), Vector2(-0.135, top + 0.06), Vector2(-0.142, top - 0.01), Vector2(-0.125, top - 0.07),
					Vector2(-0.112, top - 0.075), Vector2(-0.122, top - 0.01), Vector2(-0.118, top + 0.05)])
				var em := MeshInstance3D.new()
				em.mesh = slab(ep, 0.033, 0.03, 0.17, 0.25)
				em.material_override = steel
				g.add_child(em)
				_mi(box(Vector3(0.036, 0.075, 0.04)), dark, Vector3(0, top, 0.02), Vector3.ZERO, g)
			_cross_tie(g, rope, Vector3(0, top, 0.012), 0.045, 0.1, 0.044 if is_stone else 0.036)
			for yy: float in [top - 0.075, top + 0.07]:
				_mi(cyl(0.026, 0.026, 0.018, 8), rope, Vector3(0, yy, 0), Vector3(0.15, 0, 0), g)
		"stone_pickaxe", "pickaxe":
			# кирка, как на иконке: длинная заострённая с двух сторон голова, примотанная к рукояти верёвкой
			var is_stone := id == "stone_pickaxe"
			var pt := 0.49
			_seg(g, dark_wood, Vector3(0, -0.1, 0), Vector3(0, 0.27, 0.006), 0.024, 0.021, 8)
			_seg(g, dark_wood, Vector3(0, 0.27, 0.006), Vector3(0, 0.55, 0), 0.021, 0.022, 8)
			_wrap(g, leather if not is_stone else rope, -0.085, 0.06, 0.026, 6)
			var hm: Material = stone if is_stone else blade_m
			var tipm: Material = stone if is_stone else steel
			for s: float in [-1.0, 1.0]:
				var a := Vector3(0, pt, 0)
				var b := Vector3(0, pt - 0.018, s * 0.12)
				var c := Vector3(0, pt - 0.06, s * 0.22)
				_seg(g, hm, a, b, 0.03, 0.019, 7).scale = Vector3(0.75, 1.0, 1.0)
				_seg(g, tipm, b, c, 0.019, 0.002, 7).scale = Vector3(0.75, 1.0, 1.0)
			_mi(box(Vector3(0.05, 0.07, 0.06)), hm, Vector3(0, pt, 0), Vector3.ZERO, g)
			_cross_tie(g, rope, Vector3(0, pt - 0.005, 0.0), 0.06, 0.09, 0.054)
			for yy: float in [pt - 0.07, pt + 0.045]:
				_mi(cyl(0.027, 0.027, 0.018, 8), rope, Vector3(0, yy, 0), Vector3(0.12, 0, 0), g)
		"pistol":
			# самодельный револьвер, как на иконке: ржавая рама, барабан с каморами, курок, спусковая скоба, рукоять в тряпке
			_mi(box(Vector3(0.032, 0.044, 0.11)), rust, Vector3(0, 0.07, -0.03), Vector3.ZERO, g)
			_mi(cyl(0.013, 0.013, 0.14, 10), iron, Vector3(0, 0.08, -0.15), r90, g)
			_mi(cyl(0.0065, 0.0065, 0.142, 6), dark, Vector3(0, 0.08, -0.15), r90, g)
			_mi(box(Vector3(0.01, 0.008, 0.14)), rust, Vector3(0, 0.094, -0.15), Vector3.ZERO, g)
			_mi(box(Vector3(0.018, 0.014, 0.12)), rust, Vector3(0, 0.06, -0.14), Vector3.ZERO, g)
			_mi(cyl(0.0155, 0.0155, 0.006, 10), iron, Vector3(0, 0.08, -0.217), r90, g)
			# барабан
			_mi(cyl(0.024, 0.024, 0.046, 12), iron, Vector3(0, 0.072, -0.058), r90, g)
			for ci in 6:
				var ca := float(ci) * TAU / 6.0
				_mi(cyl(0.0055, 0.0055, 0.047, 6), dark, Vector3(cos(ca) * 0.014, 0.072 + sin(ca) * 0.014, -0.058), r90, g)
				_mi(box(Vector3(0.004, 0.004, 0.034)), dark, Vector3(cos(ca + 0.52) * 0.024, 0.072 + sin(ca + 0.52) * 0.024, -0.058), Vector3(0, 0, ca + 0.52), g)
			# курок и прицелы
			_mi(box(Vector3(0.01, 0.026, 0.012)), iron, Vector3(0, 0.1, 0.022), Vector3(-0.5, 0, 0), g)
			_mi(box(Vector3(0.014, 0.008, 0.01)), iron, Vector3(0, 0.112, 0.03), Vector3.ZERO, g)
			_mi(box(Vector3(0.005, 0.012, 0.008)), iron, Vector3(0, 0.1, -0.215), Vector3.ZERO, g)
			_mi(box(Vector3(0.022, 0.012, 0.01)), dark, Vector3(0, 0.1, 0.02), Vector3.ZERO, g)
			# скоба и спуск
			_mi(box(Vector3(0.007, 0.006, 0.06)), iron, Vector3(0, 0.008, -0.03), Vector3.ZERO, g)
			_mi(box(Vector3(0.007, 0.042, 0.006)), iron, Vector3(0, 0.028, -0.06), Vector3.ZERO, g)
			_mi(box(Vector3(0.006, 0.024, 0.006)), dark, Vector3(0, 0.032, -0.028), Vector3(0.3, 0, 0), g)
			# рукоять: дерево, обмотанное тряпкой
			_mi(box(Vector3(0.03, 0.11, 0.04)), wood, Vector3(0, 0.0, 0.022), Vector3(-0.25, 0, 0), g)
			var cloth_m := Tex.mat("canvas", Color(0.85, 0.75, 0.52), false, 5.0)
			for wi in 4:
				_mi(box(Vector3(0.034, 0.016, 0.044)), cloth_m, Vector3(0, -0.035 + wi * 0.022, 0.03 - wi * 0.005), Vector3(-0.25 + (0.12 if wi % 2 == 0 else -0.08), 0, 0), g)
			_mi(box(Vector3(0.032, 0.012, 0.046)), rust, Vector3(0, -0.058, 0.04), Vector3(-0.25, 0, 0), g)
			_marker("Muzzle", Vector3(0, 0.08, -0.24), g)
			_marker("LeftGrip", Vector3(-0.04, -0.02, 0.02), g)
			_marker("Sight", Vector3(0, 0.106, 0.03), g)
			_marker("Top", Vector3(0, 0.098, -0.11), g)
			_marker("Under", Vector3(0, 0.052, -0.15), g)
			_marker("MagBase", Vector3(0, -0.05, 0.034), g)
		"shotgun":
			# двустволка-вертикалка, как на иконке: два воронёных ствола один над другим с планкой, деревянное цевьё и приклад
			for by: float in [0.08, 0.052]:
				_mi(cyl(0.0145, 0.0145, 0.6, 12), dark, Vector3(0, by, -0.41), r90, g)
				_mi(cyl(0.0085, 0.0085, 0.602, 8), Tex.color_mat(Color(0.04, 0.04, 0.04)), Vector3(0, by, -0.41), r90, g)
				_mi(cyl(0.016, 0.016, 0.02, 12), iron, Vector3(0, by, -0.7), r90, g)
			_mi(box(Vector3(0.008, 0.012, 0.56)), dark, Vector3(0, 0.066, -0.42), Vector3.ZERO, g)
			_mi(box(Vector3(0.01, 0.005, 0.56)), iron, Vector3(0, 0.097, -0.42), Vector3.ZERO, g)
			_mi(sphere(0.004, 6, 4), brass, Vector3(0, 0.102, -0.695), Vector3.ZERO, g)
			# колодка с боковинами и рычагом
			_mi(box(Vector3(0.05, 0.066, 0.14)), iron, Vector3(0, 0.058, -0.04), Vector3.ZERO, g)
			for s: float in [-1.0, 1.0]:
				_mi(box(Vector3(0.003, 0.05, 0.1)), steel, Vector3(s * 0.026, 0.056, -0.035), Vector3.ZERO, g)
			_mi(box(Vector3(0.012, 0.01, 0.04)), iron, Vector3(0, 0.094, 0.02), Vector3(0, 0.4, 0), g)
			# цевьё: скруглённое
			var fore := _mi(cyl(0.024, 0.026, 0.22, 10), wood, Vector3(0, 0.036, -0.26), r90, g)
			fore.scale = Vector3(1.05, 1.0, 0.8)
			for zz: float in [-0.2, -0.24, -0.28, -0.32]:
				_mi(box(Vector3(0.052, 0.003, 0.012)), dark_wood, Vector3(0, 0.017, zz), Vector3.ZERO, g)
			# шейка, приклад, затыльник
			var sgs := MeshInstance3D.new()
			sgs.mesh = slab(PackedVector2Array([Vector2(-0.01, 0.05), Vector2(0.1, 0.036), Vector2(0.345, 0.032), Vector2(0.355, -0.086), Vector2(0.3, -0.086), Vector2(0.1, -0.026), Vector2(0.02, -0.032), Vector2(-0.01, 0.0)]), 0.044, 0.0, 1.0, 1.0, 2.0)
			sgs.material_override = wood
			g.add_child(sgs)
			_mi(box(Vector3(0.046, 0.122, 0.012)), Tex.color_mat(Color(0.12, 0.1, 0.09), {"roughness": 0.8}), Vector3(0, -0.027, 0.356), Vector3(-0.04, 0, 0), g)
			# скоба и спуск
			_mi(box(Vector3(0.007, 0.006, 0.07)), iron, Vector3(0, -0.006, -0.03), Vector3.ZERO, g)
			_mi(box(Vector3(0.007, 0.03, 0.006)), iron, Vector3(0, 0.008, -0.066), Vector3.ZERO, g)
			_mi(box(Vector3(0.006, 0.024, 0.006)), dark, Vector3(0, 0.012, -0.022), Vector3(0.3, 0, 0), g)
			_marker("Muzzle", Vector3(0, 0.066, -0.72), g)
			_marker("LeftGrip", Vector3(0, 0.005, -0.27), g)
			_marker("Sight", Vector3(0, 0.102, -0.02), g)
			_marker("Top", Vector3(0, 0.1, -0.06), g)
			_marker("Under", Vector3(0, 0.03, -0.53), g)
		"rifle":
			# винтовка со скользящим затвором: деревянное ложе, кольца, ремень, оптика
			_mi(cyl(0.012, 0.014, 0.5, 10), dark, Vector3(0, 0.076, -0.55), r90, g)
			_mi(cyl(0.0055, 0.0055, 0.502, 6), Tex.color_mat(Color(0.04, 0.04, 0.04)), Vector3(0, 0.076, -0.55), r90, g)
			_mi(box(Vector3(0.006, 0.016, 0.008)), iron, Vector3(0, 0.094, -0.79), Vector3.ZERO, g)
			var stock := _mi(cyl(0.024, 0.026, 0.5, 10), wood, Vector3(0, 0.05, -0.2), r90, g)
			stock.scale = Vector3(1.0, 1.0, 1.15)
			for zz: float in [-0.12, -0.38]:
				_mi(cyl(0.028, 0.028, 0.014, 10), iron, Vector3(0, 0.055, zz), r90, g)
			_mi(box(Vector3(0.042, 0.042, 0.17)), iron, Vector3(0, 0.086, -0.02), Vector3.ZERO, g)
			_mi(cyl(0.006, 0.006, 0.055, 6), iron, Vector3(0.035, 0.09, 0.035), Vector3(0, 0, PI / 2.0), g)
			_mi(sphere(0.011, 6, 4), dark, Vector3(0.064, 0.09, 0.035), Vector3.ZERO, g)
			_mi(cyl(0.021, 0.021, 0.22, 10), dark, Vector3(0, 0.135, -0.05), r90, g)
			_mi(cyl(0.027, 0.023, 0.05, 10), dark, Vector3(0, 0.135, -0.17), r90, g)
			_mi(cyl(0.025, 0.021, 0.04, 10), dark, Vector3(0, 0.135, 0.07), r90, g)
			for zz: float in [-0.11, 0.0]:
				_mi(cyl(0.023, 0.023, 0.012, 10), iron, Vector3(0, 0.135, zz), r90, g)
			_mi(cyl(0.006, 0.006, 0.014, 6), iron, Vector3(0, 0.16, -0.05), Vector3.ZERO, g)
			_mi(cyl(0.02, 0.02, 0.002, 10), Tex.color_mat(Color(0.3, 0.55, 0.75), {"metallic": 0.9, "roughness": 0.05}), Vector3(0, 0.135, -0.196), r90, g)
			for z in [-0.1, 0.0]:
				_mi(box(Vector3(0.014, 0.03, 0.014)), dark, Vector3(0, 0.11, z), Vector3.ZERO, g)
			var rfs := MeshInstance3D.new()
			rfs.mesh = slab(PackedVector2Array([Vector2(0.0, 0.06), Vector2(0.13, 0.046), Vector2(0.375, 0.046), Vector2(0.385, -0.072), Vector2(0.33, -0.072), Vector2(0.13, -0.02), Vector2(0.075, -0.05), Vector2(0.035, -0.05), Vector2(0.03, 0.0), Vector2(0.0, 0.02)]), 0.046, 0.0, 1.0, 1.0, 2.0)
			rfs.material_override = wood
			g.add_child(rfs)
			_mi(box(Vector3(0.048, 0.12, 0.012)), Tex.color_mat(Color(0.12, 0.1, 0.09), {"roughness": 0.8}), Vector3(0, -0.013, 0.386), Vector3(-0.04, 0, 0), g)
			_mi(box(Vector3(0.008, 0.008, 0.06)), dark, Vector3(0, 0.012, -0.02), Vector3.ZERO, g)
			_mi(box(Vector3(0.007, 0.006, 0.07)), iron, Vector3(0, -0.006, -0.03), Vector3.ZERO, g)
			# ремень: от антабки под стволом к прикладу, провисает
			var sling := [Vector3(0.0, 0.02, -0.36), Vector3(0.006, -0.03, -0.2), Vector3(0.008, -0.05, 0.0), Vector3(0.006, -0.045, 0.17), Vector3(0.0, -0.035, 0.3)]
			for si in sling.size() - 1:
				var sseg := _seg(g, leather, sling[si], sling[si + 1], 0.006, 0.006, 4)
				sseg.scale = Vector3(2.2, 1.0, 0.5)
			_marker("Muzzle", Vector3(0, 0.076, -0.82), g)
			_marker("LeftGrip", Vector3(0, 0.008, -0.3), g)
			_marker("Sight", Vector3(0, 0.135, 0.09), g)
			_marker("Under", Vector3(0, 0.022, -0.43), g)
			_marker("MagBase", Vector3(0, 0.02, -0.07), g)
		"oil_lamp":
			# масляная лампа «летучая мышь», как на иконке: ржаво-красный бачок и крышка, стеклянный колпак в проволочной клетке, дужка
			var tin := Tex.mat("rust", Color(1.0, 0.72, 0.62), false, 3.0, {"roughness": 0.55, "metallic": 0.4})
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(1.0, 0.92, 0.75, 0.35)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.1
			_mi(box(Vector3(0.012, 0.012, 0.11)), tin, Vector3(0, 0.0, 0), Vector3.ZERO, g)
			for sz: float in [-0.055, 0.055]:
				_mi(box(Vector3(0.007, 0.09, 0.007)), tin, Vector3(0, -0.045, sz), Vector3.ZERO, g)
			_mi(cyl(0.012, 0.012, 0.012, 8), tin, Vector3(0, -0.078, 0), Vector3.ZERO, g)
			_mi(cyl(0.03, 0.052, 0.03, 12), tin, Vector3(0, -0.098, 0), Vector3.ZERO, g)
			_mi(cyl(0.054, 0.054, 0.008, 12), tin, Vector3(0, -0.116, 0), Vector3.ZERO, g)
			var globe := _mi(sphere(0.046, 12, 8), glass, Vector3(0, -0.165, 0), Vector3.ZERO, g)
			globe.scale = Vector3(1.0, 1.15, 1.0)
			for k in 4:
				var ang := float(k) * TAU / 4.0 + 0.4
				_mi(box(Vector3(0.004, 0.11, 0.004)), tin, Vector3(cos(ang) * 0.05, -0.165, sin(ang) * 0.05), Vector3.ZERO, g)
			_mi(cyl(0.05, 0.05, 0.004, 12), tin, Vector3(0, -0.165, 0), Vector3.ZERO, g)
			# боковые трубки к бачку
			for s: float in [-1.0, 1.0]:
				_mi(cyl(0.006, 0.006, 0.13, 6), tin, Vector3(s * 0.062, -0.17, 0), Vector3.ZERO, g)
			_mi(cyl(0.062, 0.066, 0.05, 14), tin, Vector3(0, -0.245, 0), Vector3.ZERO, g)
			_mi(cyl(0.067, 0.067, 0.008, 14), tin, Vector3(0, -0.268, 0), Vector3.ZERO, g)
			_mi(cyl(0.008, 0.008, 0.016, 8), brass, Vector3(0.03, -0.215, 0.04), Vector3(0, 0, 0.3), g)
			var lflame := Node3D.new()
			lflame.name = "Flame"
			lflame.position = Vector3(0, -0.18, 0)
			g.add_child(lflame)
			_mi(cyl(0.0, 0.012, 0.04, 6), _glow_mat(Color(1.0, 0.75, 0.3)), Vector3(0, 0.0, 0), Vector3.ZERO, lflame)
			var ll := OmniLight3D.new()
			ll.name = "Light"
			ll.position = Vector3(0, -0.17, 0)
			ll.light_color = Color(1.0, 0.78, 0.48)
			ll.light_energy = 1.35
			ll.omni_range = 14.0
			ll.omni_attenuation = 1.1
			ll.shadow_enabled = false
			g.add_child(ll)
		"flashlight":
			# фонарик, как на иконке: тёмный корпус с рифлёной рукоятью, хромированная головка, стекло сверху
			var body := Tex.color_mat(Color(0.16, 0.17, 0.19), {"roughness": 0.45, "metallic": 0.4})
			_mi(cyl(0.017, 0.017, 0.17, 12), body, Vector3(0, 0.02, 0), Vector3.ZERO, g)
			for ri in 9:
				_mi(cyl(0.0182, 0.0182, 0.005, 12), dark, Vector3(0, -0.045 + ri * 0.011, 0), Vector3.ZERO, g)
			_mi(cyl(0.018, 0.018, 0.016, 12), steel, Vector3(0, -0.066, 0), Vector3.ZERO, g)
			_mi(cyl(0.012, 0.012, 0.004, 10), body, Vector3(0, -0.075, 0), Vector3.ZERO, g)
			_mi(cyl(0.026, 0.018, 0.045, 12), steel, Vector3(0, 0.127, 0), Vector3.ZERO, g)
			_mi(cyl(0.0275, 0.0275, 0.01, 12), body, Vector3(0, 0.152, 0), Vector3.ZERO, g)
			_mi(cyl(0.023, 0.023, 0.004, 12), _glow_mat(Color(1.0, 0.97, 0.85)), Vector3(0, 0.157, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.012, 0.02, 0.01)), Tex.color_mat(Color(0.7, 0.15, 0.1)), Vector3(0, 0.085, -0.017), Vector3.ZERO, g)
			_mi(box(Vector3(0.006, 0.07, 0.003)), steel, Vector3(0, 0.05, 0.02), Vector3(0.08, 0, 0), g)
			_marker("Lamp", Vector3(0, 0.16, 0), g)
	if not att.is_empty():
		add_attachments(g, id, att)
	return g

## Материал, который светится сам (стекло фонаря, точка лазера)
static func _glow_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

const ATT_MOUNTS := {"muzzle": "Muzzle", "under": "Under", "sight": "Top", "mag": "MagBase"}

## Модули на оружии: ставятся в узлы-крепления модели (Muzzle, Under, Top, MagBase).
## Глушитель удлиняет ствол (узел Muzzle переезжает на его срез), коллиматор задаёт новую точку прицеливания (Sight)
static func add_attachments(g: Node3D, id: String, att: Dictionary) -> void:
	for slot in att:
		var aid := String(att[slot])
		if not ATT_MOUNTS.has(String(slot)):
			continue
		var mk := g.get_node_or_null(String(ATT_MOUNTS[String(slot)])) as Node3D
		if mk == null or not Items.can_attach(id, aid):
			continue
		var an := attachment(aid)
		an.name = "Att_" + String(slot)
		an.position = mk.position
		if aid == "att_extmag" and id == "pistol":
			an.rotation.x = -0.22
		g.add_child(an)
		if slot == "muzzle":
			var tip := an.get_node_or_null("Tip") as Node3D
			if tip != null:
				mk.position += tip.position
		elif slot == "sight":
			var s := g.get_node_or_null("Sight") as Node3D
			var hs := an.get_node_or_null("Sight") as Node3D
			if s != null and hs != null:
				s.position = an.position + hs.position

## Модель модуля в своих осях: крепление в (0,0,0), вперёд — −Z
static func attachment(aid: String) -> Node3D:
	var g := Node3D.new()
	var dark := Tex.color_mat(Color(0.13, 0.13, 0.14), {"roughness": 0.5, "metallic": 0.35})
	var steel := Tex.color_mat(Color(0.55, 0.57, 0.6), {"metallic": 0.6, "roughness": 0.35})
	var r90 := Vector3(PI / 2.0, 0, 0)
	match aid:
		"att_silencer":
			_mi(cyl(0.021, 0.021, 0.16, 12), dark, Vector3(0, 0, -0.08), r90, g)
			for z in [-0.006, -0.154]:
				_mi(cyl(0.0225, 0.0225, 0.012, 12), steel, Vector3(0, 0, z), r90, g)
			_mi(cyl(0.007, 0.007, 0.002, 8), Tex.color_mat(Color(0.02, 0.02, 0.02)), Vector3(0, 0, -0.161), r90, g)
			_marker("Tip", Vector3(0, 0, -0.163), g)
		"att_laser":
			_mi(box(Vector3(0.014, 0.008, 0.05)), steel, Vector3(0, -0.004, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.024, 0.026, 0.07)), dark, Vector3(0, -0.021, -0.005), Vector3.ZERO, g)
			_mi(box(Vector3(0.008, 0.006, 0.012)), Tex.color_mat(Color(0.75, 0.12, 0.1)), Vector3(0.0, -0.005, 0.02), Vector3.ZERO, g)
			_mi(cyl(0.006, 0.006, 0.004, 8), _glow_mat(Color(1.0, 0.12, 0.08)), Vector3(0, -0.021, -0.041), r90, g)
			_marker("Beam", Vector3(0, -0.021, -0.045), g)
		"att_flashlight":
			_mi(box(Vector3(0.014, 0.008, 0.05)), steel, Vector3(0, -0.004, 0), Vector3.ZERO, g)
			_mi(cyl(0.015, 0.015, 0.075, 12), dark, Vector3(0, -0.024, -0.005), r90, g)
			_mi(cyl(0.02, 0.016, 0.026, 12), dark, Vector3(0, -0.024, -0.053), r90, g)
			_mi(cyl(0.017, 0.017, 0.003, 12), _glow_mat(Color(1.0, 0.97, 0.85)), Vector3(0, -0.024, -0.067), r90, g)
			_marker("Lamp", Vector3(0, -0.024, -0.07), g)
		"att_holo":
			# коллиматор: основание на планке, окно с красной точкой; Sight — центр окна
			var wy := 0.042
			_mi(box(Vector3(0.03, 0.01, 0.06)), dark, Vector3(0, 0.005, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.034, 0.014, 0.026)), dark, Vector3(0, 0.017, 0.014), Vector3.ZERO, g)
			for sx in [-1.0, 1.0]:
				_mi(box(Vector3(0.005, 0.042, 0.012)), dark, Vector3(sx * 0.0215, wy, -0.012), Vector3.ZERO, g)
			_mi(box(Vector3(0.048, 0.005, 0.014)), dark, Vector3(0, wy + 0.023, -0.012), Vector3.ZERO, g)
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.55, 0.75, 0.95, 0.16)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.metallic = 0.3
			glass.roughness = 0.05
			_mi(box(Vector3(0.038, 0.04, 0.002)), glass, Vector3(0, wy, -0.012), Vector3.ZERO, g)
			_mi(sphere(0.0022, 6, 4), _glow_mat(Color(1.0, 0.1, 0.08)), Vector3(0, wy, -0.0135), Vector3.ZERO, g)
			_marker("Sight", Vector3(0, wy, 0.0), g)
		"att_extmag":
			_mi(box(Vector3(0.026, 0.065, 0.042)), dark, Vector3(0, -0.032, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.03, 0.01, 0.046)), steel, Vector3(0, -0.066, 0), Vector3.ZERO, g)
	return g

## Предмет в руке от первого лица (еда, бинт, ресурс, одежда, постройка). Лежит на кулаке (хват в 0,0,0).
static func held_item(id: String) -> Node3D:
	var g := Node3D.new()
	var m := Node3D.new()
	m.position = Vector3(0, 0.075, -0.012)
	g.add_child(m)
	var it: Dictionary = Items.ITEMS.get(id, {})
	var metal := Tex.mat("metal", Color(0.75, 0.77, 0.8), false, 3.0, {"metallic": 0.35, "roughness": 0.45})
	var stone := Tex.mat("rock", Color(0.72, 0.7, 0.67), false, 5.0)
	var canvas := Tex.mat("canvas", Color(0.85, 0.75, 0.55), false, 5.0)
	var r90 := Vector3(PI / 2.0, 0, 0)
	var rz := Vector3(0, 0, PI / 2.0)
	match id:
		"bandage":
			# бинт, как на иконке: кремовый рулон со слоями по торцам, свободный конец свисает
			var bcl := Tex.mat("cloth", Color(0.96, 0.92, 0.84), false, 6.0)
			_mi(cyl(0.036, 0.036, 0.066, 16), bcl, Vector3.ZERO, rz, m)
			for bx: float in [-0.0335, 0.0335]:
				for ri in 3:
					var tr := TorusMesh.new()
					tr.inner_radius = 0.016 + ri * 0.007
					tr.outer_radius = tr.inner_radius + 0.0025
					tr.rings = 16
					tr.ring_segments = 4
					_mi(tr, Tex.color_mat(Color(0.84, 0.78, 0.68)), Vector3(bx, 0, 0), rz, m)
			_mi(cyl(0.013, 0.013, 0.068, 10), Tex.color_mat(Color(0.62, 0.5, 0.36)), Vector3.ZERO, rz, m)
			_mi(box(Vector3(0.062, 0.004, 0.06)), bcl, Vector3(0, -0.026, -0.04), Vector3(0.7, 0, 0), m)
			_mi(box(Vector3(0.062, 0.004, 0.04)), bcl, Vector3(0, -0.058, -0.06), Vector3(1.3, 0, 0.05), m)
		"medkit":
			# аптечка, как на иконке: красный кейс со скруглёнными рёбрами, белый крест с обеих сторон, ручка и защёлки
			var red := Tex.color_mat(Color(0.82, 0.14, 0.12), {"roughness": 0.45})
			var dred := Tex.color_mat(Color(0.55, 0.08, 0.07), {"roughness": 0.5})
			var wm := Tex.color_mat(Color(0.97, 0.97, 0.95))
			var blk := Tex.color_mat(Color(0.14, 0.14, 0.15), {"roughness": 0.6})
			_mi(box(Vector3(0.13, 0.072, 0.06)), red, Vector3.ZERO, Vector3.ZERO, m)
			_mi(box(Vector3(0.118, 0.086, 0.06)), red, Vector3.ZERO, Vector3.ZERO, m)
			for cx: float in [-0.059, 0.059]:
				for cy: float in [-0.036, 0.036]:
					_mi(cyl(0.006, 0.006, 0.06, 8), red, Vector3(cx, cy, 0), r90, m)
			_mi(box(Vector3(0.134, 0.006, 0.062)), dred, Vector3(0, 0.012, 0), Vector3.ZERO, m)
			for fz: float in [-0.031, 0.031]:
				_mi(box(Vector3(0.052, 0.016, 0.003)), wm, Vector3(0, -0.012, fz), Vector3.ZERO, m)
				_mi(box(Vector3(0.016, 0.052, 0.003)), wm, Vector3(0, -0.012, fz), Vector3.ZERO, m)
			for lx: float in [-0.04, 0.04]:
				_mi(box(Vector3(0.014, 0.018, 0.006)), Tex.color_mat(Color(0.8, 0.8, 0.82), {"metallic": 0.7, "roughness": 0.3}), Vector3(lx, 0.014, -0.031), Vector3.ZERO, m)
			for hx: float in [-0.028, 0.028]:
				_mi(box(Vector3(0.01, 0.018, 0.014)), blk, Vector3(hx, 0.05, 0), Vector3.ZERO, m)
			_mi(box(Vector3(0.068, 0.012, 0.016)), blk, Vector3(0, 0.062, 0), Vector3.ZERO, m)
		"water":
			# пластиковая бутылка, как на иконке: прозрачно-голубая с водой внутри, рёбра, этикетка, синяя крышка
			var pet := StandardMaterial3D.new()
			pet.albedo_color = Color(0.7, 0.88, 1.0, 0.45)
			pet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			pet.roughness = 0.05
			pet.metallic = 0.1
			var wat := Tex.color_mat(Color(0.32, 0.62, 0.9), {"roughness": 0.1})
			_mi(cyl(0.029, 0.031, 0.12, 14), wat, Vector3(0, 0.02, 0), Vector3.ZERO, m)
			_mi(cyl(0.033, 0.034, 0.15, 14), pet, Vector3(0, 0.03, 0), Vector3.ZERO, m)
			for ry: float in [-0.03, -0.016, 0.078, 0.09]:
				_mi(cyl(0.0345, 0.0345, 0.004, 14), Tex.color_mat(Color(0.72, 0.88, 0.98), {"roughness": 0.1}), Vector3(0, ry, 0), Vector3.ZERO, m)
			_mi(cyl(0.0345, 0.0345, 0.05, 14), Tex.color_mat(Color(0.18, 0.45, 0.82)), Vector3(0, 0.03, 0), Vector3.ZERO, m)
			_mi(cyl(0.0348, 0.0348, 0.012, 14), Tex.color_mat(Color(0.95, 0.97, 1.0)), Vector3(0, 0.032, 0), Vector3.ZERO, m)
			_mi(cyl(0.013, 0.033, 0.04, 14), pet, Vector3(0, 0.125, 0), Vector3.ZERO, m)
			_mi(cyl(0.015, 0.015, 0.004, 10), Tex.color_mat(Color(0.75, 0.9, 1.0)), Vector3(0, 0.147, 0), Vector3.ZERO, m)
			_mi(cyl(0.0145, 0.0145, 0.02, 12), Tex.color_mat(Color(0.12, 0.38, 0.85), {"roughness": 0.4}), Vector3(0, 0.159, 0), Vector3.ZERO, m)
			for ci in 10:
				var ca := float(ci) * TAU / 10.0
				_mi(box(Vector3(0.003, 0.018, 0.003)), Tex.color_mat(Color(0.09, 0.3, 0.7)), Vector3(cos(ca) * 0.0148, 0.159, sin(ca) * 0.0148), Vector3.ZERO, m)
		"gasoline":
			# канистра: красная штампованная жесть с X-образным рельефом, ручка на трёх стойках, носик с крышкой
			var jc := Tex.tint("paint", Color(0.72, 0.1, 0.07), 3.0, {"metallic": 0.3, "roughness": 0.45})
			var jd := Tex.tint("paint", Color(0.5, 0.07, 0.05), 3.0, {"metallic": 0.3, "roughness": 0.5})
			var can := Node3D.new()
			can.rotation = Vector3(0, 0.35, 0)
			m.add_child(can)
			_mi(box(Vector3(0.1, 0.13, 0.045)), jc, Vector3.ZERO, Vector3.ZERO, can)
			_mi(box(Vector3(0.104, 0.134, 0.006)), jd, Vector3.ZERO, Vector3.ZERO, can)
			for sz: float in [-1.0, 1.0]:
				for d: float in [-1.0, 1.0]:
					_mi(box(Vector3(0.01, 0.14, 0.004)), jd, Vector3(0, -0.004, sz * 0.0235), Vector3(0, 0, d * 0.62), can)
				_mi(box(Vector3(0.026, 0.018, 0.002)), Tex.color_mat(Color(0.95, 0.8, 0.15)), Vector3(-0.026, 0.044, sz * 0.0237), Vector3.ZERO, can)
			for hx: float in [-0.03, 0.0, 0.03]:
				_mi(box(Vector3(0.008, 0.022, 0.012)), jc, Vector3(hx, 0.075, 0), Vector3.ZERO, can)
			_mi(box(Vector3(0.072, 0.009, 0.014)), jc, Vector3(0, 0.088, 0), Vector3.ZERO, can)
			_mi(cyl(0.009, 0.009, 0.02, 12), metal, Vector3(0.038, 0.072, 0), Vector3(0, 0, -0.5), can)
			_mi(cyl(0.011, 0.011, 0.01, 12), jd, Vector3(0.044, 0.082, 0), Vector3(0, 0, -0.5), can)
			_mi(box(Vector3(0.004, 0.02, 0.016)), metal, Vector3(0.03, 0.082, 0), Vector3(0, 0, -0.5), can)
		"crude_oil":
			# нефть: ржавый жестяной бидон с ручкой, доверху чёрная блестящая жижа, потёки по бокам
			var tin2 := Tex.mat("rust", Color(0.9, 0.85, 0.8), false, 5.0, {"metallic": 0.35, "roughness": 0.6})
			var oil := Tex.color_mat(Color(0.03, 0.025, 0.02), {"roughness": 0.06, "metallic": 0.25})
			_mi(cyl(0.04, 0.042, 0.1, 18), tin2, Vector3.ZERO, Vector3.ZERO, m)
			for ry: float in [-0.03, 0.0, 0.03]:
				_mi(cyl(0.0428, 0.0428, 0.004, 18), tin2, Vector3(0, ry, 0), Vector3.ZERO, m)
			var rim := TorusMesh.new()
			rim.inner_radius = 0.037
			rim.outer_radius = 0.043
			rim.rings = 18
			rim.ring_segments = 4
			_mi(rim, tin2, Vector3(0, 0.05, 0), Vector3.ZERO, m)
			_mi(cyl(0.038, 0.038, 0.002, 18), oil, Vector3(0, 0.047, 0), Vector3.ZERO, m)
			for i in 6:
				var a := i * 1.05 + 0.3
				var ln := 0.025 + (i % 3) * 0.018
				_mi(cyl(0.0035, 0.0045, ln, 5), oil, Vector3(cos(a) * 0.0425, 0.05 - ln / 2.0, sin(a) * 0.0425), Vector3.ZERO, m)
				_mi(sphere(0.0048, 6, 4), oil, Vector3(cos(a) * 0.0425, 0.05 - ln, sin(a) * 0.0425), Vector3.ZERO, m)
			var hd := TorusMesh.new()
			hd.inner_radius = 0.041
			hd.outer_radius = 0.044
			hd.rings = 20
			hd.ring_segments = 4
			_mi(hd, metal, Vector3(0, 0.05, 0), rz, m)
		"engine":
			# двигатель: двухцилиндровый блок с рёбрами охлаждения, свечи, маховик, карбюратор с фильтром, медные выхлопные трубы
			var castm := Tex.tint("paint", Color(0.3, 0.31, 0.33), 3.0, {"metallic": 0.45, "roughness": 0.5})
			var alu := Tex.mat("metal", Color(0.8, 0.81, 0.82), false, 5.0, {"metallic": 0.55, "roughness": 0.35})
			var blk2 := Tex.color_mat(Color(0.08, 0.08, 0.09), {"roughness": 0.6})
			var copper := Tex.color_mat(Color(0.75, 0.42, 0.22), {"metallic": 0.7, "roughness": 0.35})
			var en := Node3D.new()
			en.rotation = Vector3(0, 0.5, 0)
			en.position = Vector3(0, -0.005, 0)
			m.add_child(en)
			_mi(box(Vector3(0.12, 0.05, 0.07)), castm, Vector3(0, -0.02, 0), Vector3.ZERO, en)
			_mi(box(Vector3(0.1, 0.014, 0.056)), blk2, Vector3(0, -0.051, 0), Vector3.ZERO, en)
			for cx: float in [-0.03, 0.03]:
				_mi(cyl(0.02, 0.02, 0.06, 12), castm, Vector3(cx, 0.03, 0), Vector3.ZERO, en)
				for k in 5:
					_mi(cyl(0.028, 0.028, 0.0035, 14), alu, Vector3(cx, 0.01 + k * 0.01, 0), Vector3.ZERO, en)
				_mi(box(Vector3(0.05, 0.012, 0.05)), alu, Vector3(cx, 0.066, 0), Vector3.ZERO, en)
				_mi(cyl(0.004, 0.004, 0.016, 6), Tex.color_mat(Color(0.95, 0.95, 0.92)), Vector3(cx, 0.08, 0), Vector3.ZERO, en)
				_mi(cyl(0.0025, 0.0025, 0.006, 6), alu, Vector3(cx, 0.091, 0), Vector3.ZERO, en)
				_mi(cyl(0.005, 0.005, 0.05, 8), copper, Vector3(cx, 0.045, -0.035), Vector3(-0.6, 0, 0), en)
			_mi(cyl(0.036, 0.036, 0.012, 20), castm, Vector3(0.067, -0.01, 0), rz, en)
			_mi(cyl(0.01, 0.01, 0.016, 10), alu, Vector3(0.069, -0.01, 0), rz, en)
			_mi(box(Vector3(0.022, 0.02, 0.02)), alu, Vector3(0, 0.035, 0.045), Vector3.ZERO, en)
			_mi(cyl(0.019, 0.019, 0.012, 16), blk2, Vector3(0, 0.035, 0.062), r90, en)
		"radio_tubes":
			# радиолампы: картонная коробка с ватой, в ней три стеклянные лампы с серебристым напылением, анодом и цоколем
			var card := Tex.mat("canvas", Color(0.85, 0.72, 0.5), false, 4.0)
			var cotton := Tex.tint("fur", Color(0.96, 0.96, 0.94), 6.0, {"roughness": 1.0})
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.85, 0.92, 0.98, 0.32)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.05
			var getter := Tex.color_mat(Color(0.78, 0.79, 0.83), {"metallic": 0.9, "roughness": 0.2})
			var base_m := Tex.color_mat(Color(0.12, 0.1, 0.08), {"roughness": 0.6})
			var plate := Tex.color_mat(Color(0.4, 0.4, 0.42), {"metallic": 0.6, "roughness": 0.4})
			_mi(box(Vector3(0.12, 0.004, 0.08)), card, Vector3(0, -0.02, 0), Vector3.ZERO, m)
			for sz: float in [-1.0, 1.0]:
				_mi(box(Vector3(0.12, 0.03, 0.004)), card, Vector3(0, -0.005, sz * 0.038), Vector3.ZERO, m)
				_mi(box(Vector3(0.004, 0.03, 0.08)), card, Vector3(sz * 0.058, -0.005, 0), Vector3.ZERO, m)
			_mi(box(Vector3(0.112, 0.012, 0.072)), cotton, Vector3(0, -0.012, 0), Vector3.ZERO, m)
			for i in 3:
				var tn := Node3D.new()
				tn.position = Vector3(-0.036 + i * 0.036, 0.005, 0.004)
				tn.rotation = Vector3(PI / 2.0, 0, 0)
				m.add_child(tn)
				_mi(cyl(0.011, 0.011, 0.045, 14), glass, Vector3(0, 0.005, 0), Vector3.ZERO, tn)
				_mi(sphere(0.011, 14, 7), glass, Vector3(0, 0.0275, 0), Vector3.ZERO, tn)
				_mi(cyl(0.0105, 0.0105, 0.008, 14), getter, Vector3(0, 0.024, 0), Vector3.ZERO, tn)
				_mi(box(Vector3(0.012, 0.022, 0.004)), plate, Vector3(0, 0.004, 0), Vector3.ZERO, tn)
				_mi(cyl(0.012, 0.012, 0.012, 14), base_m, Vector3(0, -0.023, 0), Vector3.ZERO, tn)
				for pk in 4:
					var pa := pk * TAU / 4.0
					_mi(cyl(0.0012, 0.0012, 0.008, 4), getter, Vector3(cos(pa) * 0.006, -0.032, sin(pa) * 0.006), Vector3.ZERO, tn)
		"canned":
			# консервная банка: жесть с завальцованными краями, бумажная этикетка с рисунком, кольцо-открывашка
			var tin := Tex.tint("paint", Color(0.78, 0.79, 0.8), 3.0, {"metallic": 0.6, "roughness": 0.35})
			_mi(cyl(0.035, 0.035, 0.085, 18), tin, Vector3(0, 0.01, 0), Vector3.ZERO, m)
			for ry: float in [-0.0325, 0.0525]:
				_mi(cyl(0.0368, 0.0368, 0.006, 18), tin, Vector3(0, ry, 0), Vector3.ZERO, m)
			for ry2: float in [-0.024, 0.044]:
				_mi(cyl(0.0356, 0.0356, 0.003, 18), Tex.color_mat(Color(0.6, 0.61, 0.63), {"metallic": 0.6, "roughness": 0.4}), Vector3(0, ry2, 0), Vector3.ZERO, m)
			_mi(cyl(0.0358, 0.0358, 0.058, 18), Tex.tint("paint", Color(0.82, 0.3, 0.12), 2.0, {"roughness": 0.6}), Vector3(0, 0.01, 0), Vector3.ZERO, m)
			_mi(cyl(0.0361, 0.0361, 0.02, 18), Tex.color_mat(Color(0.96, 0.88, 0.5)), Vector3(0, 0.012, 0), Vector3.ZERO, m)
			# рисунок на этикетке — кусок мяса на белом овале
			var ov := _mi(cyl(0.013, 0.013, 0.002, 14), Tex.color_mat(Color(0.97, 0.95, 0.9)), Vector3(0, 0.012, -0.0362), r90, m)
			ov.scale = Vector3(1.4, 1.0, 1.0)
			var meat_l := _mi(sphere(0.009, 8, 6), Tex.color_mat(Color(0.62, 0.2, 0.12), {"roughness": 0.5}), Vector3(0, 0.012, -0.0372), Vector3.ZERO, m)
			meat_l.scale = Vector3(1.4, 0.8, 0.25)
			# крышка: концентрические выдавки и кольцо-открывашка
			for k in 2:
				var tr := TorusMesh.new()
				tr.inner_radius = 0.012 + k * 0.01
				tr.outer_radius = tr.inner_radius + 0.002
				tr.rings = 18
				tr.ring_segments = 3
				_mi(tr, tin, Vector3(0, 0.0555, 0), Vector3.ZERO, m)
			var pull := TorusMesh.new()
			pull.inner_radius = 0.006
			pull.outer_radius = 0.009
			pull.rings = 12
			pull.ring_segments = 3
			_mi(pull, metal, Vector3(0, 0.057, 0.012), Vector3.ZERO, m)
			_mi(box(Vector3(0.006, 0.002, 0.01)), metal, Vector3(0, 0.057, 0.002), Vector3.ZERO, m)
		"coconut":
			# кокос: волокнистая бурая скорлупа (волокна — текстура волос), три «глазка» и пучок волокон на макушке
			var husk := Tex.tint("hair", Color(0.42, 0.28, 0.15), 3.0, {"roughness": 1.0})
			var husk_l := Tex.tint("hair", Color(0.6, 0.45, 0.28), 3.0, {"roughness": 1.0})
			var cn := _mi(sphere(0.062, 18, 12), husk, Vector3(0, 0.01, 0), Vector3.ZERO, m)
			cn.scale = Vector3(1.0, 1.12, 1.0)
			for i in 3:
				var a := i * TAU / 3.0
				_mi(sphere(0.008, 6, 4), Tex.color_mat(Color(0.15, 0.08, 0.04)), Vector3(cos(a) * 0.015, 0.077, sin(a) * 0.015), Vector3.ZERO, m)
			for k in 7:
				var a2 := k * TAU / 7.0
				var tl := 0.5 + (k % 2) * 0.3
				_mi(cyl(0.001, 0.003, 0.028, 4), husk_l, Vector3(cos(a2) * 0.008, 0.083, sin(a2) * 0.008), Vector3(sin(a2) * tl, 0, -cos(a2) * tl), m)
		"berries":
			var bm := Tex.color_mat(Color(0.78, 0.08, 0.2), {"roughness": 0.25})
			for p in [Vector3(0, 0, 0), Vector3(0.03, 0.005, 0.01), Vector3(-0.028, 0.004, 0.012), Vector3(0.012, 0.004, -0.03), Vector3(-0.012, 0.03, -0.006), Vector3(0.014, 0.028, 0.012)]:
				_mi(sphere(0.019, 8, 5), bm, p, Vector3.ZERO, m)
			_mi(box(Vector3(0.05, 0.003, 0.025)), Tex.color_mat(Color(0.25, 0.55, 0.2)), Vector3(0.01, 0.05, 0), Vector3(0.2, 0.5, 0.3), m)
		"mushroom":
			var cap := Tex.color_mat(Color(0.55, 0.32, 0.16), {"roughness": 0.6})
			var stem_m := Tex.color_mat(Color(0.93, 0.9, 0.82))
			for mp in [[Vector3(0, 0, 0), 1.0, 0.0], [Vector3(0.035, -0.012, 0.012), 0.75, 0.35], [Vector3(-0.03, -0.015, -0.01), 0.65, -0.4]]:
				var o: Vector3 = mp[0]
				var k: float = mp[1]
				var st := _mi(cyl(0.011 * k, 0.014 * k, 0.06 * k, 8), stem_m, o, Vector3(0, 0, float(mp[2]) * 0.4), m)
				var cp := _mi(sphere(0.032 * k, 10, 6), cap, o + Vector3(0, 0.03 * k, 0), Vector3.ZERO, m)
				cp.scale = Vector3(1.0, 0.55, 1.0)
				st.scale = Vector3.ONE
		"fish":
			var fm := Tex.color_mat(Color(0.75, 0.48, 0.25), {"roughness": 0.6})
			var fb := _mi(sphere(0.05, 12, 8), fm, Vector3(0, 0.005, 0), Vector3.ZERO, m)
			fb.scale = Vector3(0.55, 0.75, 1.8)
			_mi(box(Vector3(0.008, 0.07, 0.05)), fm, Vector3(0, 0.005, 0.1), Vector3(0.6, 0, 0), m)
			for i in 3:
				_mi(box(Vector3(0.056, 0.004, 0.006)), Tex.color_mat(Color(0.25, 0.14, 0.07)), Vector3(0, 0.03, -0.03 + i * 0.03), Vector3(0, 0, 0), m)
		"raw_fish":
			var rf := Tex.color_mat(Color(0.62, 0.68, 0.74), {"roughness": 0.25, "metallic": 0.2})
			var rb := _mi(sphere(0.05, 12, 8), rf, Vector3(0, 0.005, 0), Vector3.ZERO, m)
			rb.scale = Vector3(0.5, 0.75, 1.8)
			_mi(box(Vector3(0.008, 0.07, 0.05)), rf, Vector3(0, 0.005, 0.1), Vector3(0.6, 0, 0), m)
			var back := _mi(sphere(0.045, 10, 6), Tex.color_mat(Color(0.25, 0.35, 0.45), {"roughness": 0.3}), Vector3(0, 0.022, 0), Vector3.ZERO, m)
			back.scale = Vector3(0.35, 0.4, 1.7)
			for s in [-1.0, 1.0]:
				_mi(sphere(0.007, 6, 4), Tex.color_mat(Color(0.05, 0.05, 0.05)), Vector3(s * 0.022, 0.015, -0.065), Vector3.ZERO, m)
		"raw_meat", "cooked_meat":
			var cooked := id == "cooked_meat"
			var mm := Tex.color_mat(Color(0.5, 0.27, 0.13) if cooked else Color(0.62, 0.14, 0.13), {"roughness": 0.75 if cooked else 0.5})
			var mb := _mi(sphere(0.045, 12, 8), mm, Vector3(0, 0.01, 0.02), Vector3.ZERO, m)
			mb.scale = Vector3(1.0, 0.6, 1.3)
			_mi(cyl(0.012, 0.012, 0.09, 8), Tex.color_mat(Color(0.93, 0.9, 0.82)), Vector3(0, 0.0, -0.08), r90, m)
			_mi(sphere(0.017, 8, 5), Tex.color_mat(Color(0.93, 0.9, 0.82)), Vector3(0, 0.0, -0.125), Vector3.ZERO, m)
			if not cooked:
				# прожилки жира
				for i in 3:
					_mi(box(Vector3(0.05, 0.004, 0.006)), Tex.color_mat(Color(0.93, 0.85, 0.78)), Vector3(-0.01 + i * 0.01, 0.026, -0.005 + i * 0.022), Vector3(0, 0.4 * i - 0.3, 0), m)
		"hide":
			# шкура: сложена мехом наружу, по краю светлая мездра, по углам лапы, сбоку хвост
			var furm := Tex.tint("fur", Color(0.5, 0.36, 0.22), 4.0, {"roughness": 1.0})
			var furd := Tex.tint("fur", Color(0.36, 0.25, 0.15), 4.0, {"roughness": 1.0})
			var flesh := Tex.mat("leather", Color(1.0, 0.9, 0.75), false, 4.0, {"roughness": 0.9})
			_mi(box(Vector3(0.13, 0.014, 0.1)), flesh, Vector3.ZERO, Vector3(0, 0.05, 0), m)
			_mi(box(Vector3(0.124, 0.02, 0.094)), furm, Vector3(0, 0.016, 0), Vector3(0, 0.05, 0), m)
			_mi(box(Vector3(0.116, 0.022, 0.086)), furd, Vector3(0.004, 0.036, -0.003), Vector3(0, -0.06, 0), m)
			_mi(box(Vector3(0.006, 0.016, 0.09)), flesh, Vector3(0.062, 0.03, -0.003), Vector3(0, -0.06, 0), m)
			for c: Vector2 in [Vector2(0.07, 0.045), Vector2(-0.07, 0.045), Vector2(0.07, -0.045), Vector2(-0.07, -0.045)]:
				_mi(box(Vector3(0.034, 0.008, 0.018)), furm, Vector3(c.x, 0.003, c.y), Vector3(0, -atan2(c.y, c.x), 0), m)
			_mi(cyl(0.004, 0.01, 0.055, 6), furd, Vector3(-0.02, 0.012, 0.072), Vector3(PI / 2.0 - 0.15, 0.4, 0), m)
		"fishing_rod":
			# удилище по оси хвата (+Y), как рукоять оружия; вперёд его наклоняет поза кисти. Кончик — маркер Tip
			# как на иконке: пробковая рукоять, катушка с ручкой, кольца, красно-белый поплавок на леске
			var rw := Tex.tint("wood", Color(0.38, 0.23, 0.11), 2.0)
			var cork := Tex.mat("cloth", Color(0.78, 0.6, 0.4), false, 5.0)
			_mi(cyl(0.006, 0.014, 1.12, 6), rw, Vector3(0, 0.71, 0), Vector3.ZERO, m)
			_mi(cyl(0.017, 0.019, 0.18, 10), cork, Vector3(0, -0.01, 0), Vector3.ZERO, m)
			_mi(cyl(0.02, 0.02, 0.02, 10), Tex.color_mat(Color(0.2, 0.2, 0.22), {"metallic": 0.5}), Vector3(0, -0.105, 0), Vector3.ZERO, m)
			_mi(cyl(0.016, 0.019, 0.06, 10), cork, Vector3(0, 0.18, 0), Vector3.ZERO, m)
			_mi(cyl(0.0165, 0.0165, 0.012, 10), Tex.color_mat(Color(0.75, 0.75, 0.78), {"metallic": 0.7}), Vector3(0, 0.215, 0), Vector3.ZERO, m)
			# катушка снизу удилища (со стороны ладони, к камере)
			var reel := Tex.color_mat(Color(0.25, 0.25, 0.28), {"metallic": 0.6, "roughness": 0.35})
			_mi(cyl(0.006, 0.006, 0.05, 5), metal, Vector3(0, 0.12, 0.022), r90, m)
			_mi(cyl(0.032, 0.032, 0.026, 14), reel, Vector3(0, 0.12, 0.05), rz, m)
			_mi(cyl(0.026, 0.026, 0.028, 14), Tex.color_mat(Color(0.85, 0.82, 0.7)), Vector3(0, 0.12, 0.05), rz, m)
			_mi(box(Vector3(0.005, 0.045, 0.008)), metal, Vector3(0.017, 0.12, 0.05), Vector3.ZERO, m)
			_mi(cyl(0.006, 0.006, 0.018, 6), Tex.color_mat(Color(0.15, 0.12, 0.1)), Vector3(0.026, 0.1, 0.05), rz, m)
			for yy: float in [0.4, 0.68, 0.94, 1.15]:
				var tr := TorusMesh.new()
				tr.inner_radius = 0.007
				tr.outer_radius = 0.0095
				tr.rings = 8
				tr.ring_segments = 4
				_mi(tr, metal, Vector3(0, yy, 0.014), Vector3.ZERO, m)
				_mi(box(Vector3(0.002, 0.002, 0.012)), metal, Vector3(0, yy, 0.007), Vector3.ZERO, m)
			# поплавок висит у катушки (леска намотана); красный верх, белый низ
			_mi(cyl(0.0008, 0.0008, 0.1, 3), Tex.color_mat(Color(0.95, 0.95, 0.95)), Vector3(0, 0.07, 0.075), Vector3.ZERO, m)
			_mi(sphere(0.013, 8, 6), Tex.color_mat(Color(0.88, 0.14, 0.1), {"roughness": 0.3}), Vector3(0, 0.022, 0.075), Vector3.ZERO, m).scale = Vector3(1.0, 1.2, 1.0)
			_mi(sphere(0.0125, 8, 6), Tex.color_mat(Color(0.96, 0.96, 0.94), {"roughness": 0.3}), Vector3(0, 0.008, 0.075), Vector3.ZERO, m).scale = Vector3(1.0, 1.1, 1.0)
			_marker("Tip", Vector3(0, 1.27, 0), m)
		"arrow":
			var wd := Tex.tint("wood", Color(0.42, 0.26, 0.13), 2.0)
			for i in 3:
				var x := (i - 1) * 0.014
				_mi(cyl(0.005, 0.005, 0.36, 5), wd, Vector3(x, 0.04, 0), Vector3(0, 0, 0.12), m)
				_mi(cyl(0.0, 0.011, 0.04, 4), stone, Vector3(x + 0.024, 0.24, 0), Vector3(0, 0, 0.12), m)
				_mi(box(Vector3(0.002, 0.06, 0.025)), Tex.color_mat(Color(0.92, 0.9, 0.85)), Vector3(x - 0.016, -0.1, 0), Vector3(0, 0, 0.12), m)
		"ammo_pistol", "ammo_rifle", "ammo_shell":
			var brass := Tex.color_mat(Color(0.85, 0.65, 0.3), {"metallic": 0.85, "roughness": 0.3})
			for i in 3:
				var x := (i - 1) * 0.026
				if id == "ammo_shell":
					_mi(cyl(0.012, 0.012, 0.06, 10), Tex.color_mat(Color(0.75, 0.15, 0.12)), Vector3(x, 0.01, 0), Vector3.ZERO, m)
					_mi(cyl(0.0125, 0.0125, 0.016, 10), brass, Vector3(x, -0.022, 0), Vector3.ZERO, m)
				else:
					var ln := 0.05 if id == "ammo_rifle" else 0.032
					_mi(cyl(0.008, 0.008, ln, 10), brass, Vector3(x, 0.0, 0), Vector3.ZERO, m)
					_mi(cyl(0.002, 0.0075, 0.02, 10), Tex.color_mat(Color(0.65, 0.45, 0.3), {"metallic": 0.7}), Vector3(x, ln / 2.0 + 0.01, 0), Vector3.ZERO, m)
		"scrap":
			# металлолом: ржавый лист с дырами, мятая труба, шестерёнка и пружина
			var rust := Tex.mat("rust", Color.WHITE, false, 5.0, {"metallic": 0.3, "roughness": 0.7})
			var steel2 := Tex.mat("metal", Color(0.66, 0.67, 0.7), false, 5.0, {"metallic": 0.5, "roughness": 0.45})
			_mi(box(Vector3(0.1, 0.005, 0.07)), rust, Vector3(0, -0.005, 0), Vector3(0.12, 0.4, 0.06), m)
			for hp: Vector2 in [Vector2(-0.03, 0.02), Vector2(0.03, -0.018)]:
				_mi(cyl(0.006, 0.006, 0.0065, 8), Tex.color_mat(Color(0.05, 0.04, 0.03)), Vector3(hp.x, -0.003, hp.y), Vector3(0.12, 0.4, 0.06), m)
			_mi(cyl(0.011, 0.011, 0.08, 10), steel2, Vector3(0.0, 0.016, 0.008), Vector3(0.2, 0.9, PI / 2.0), m)
			_mi(cyl(0.007, 0.007, 0.082, 8), Tex.color_mat(Color(0.04, 0.04, 0.04)), Vector3(0.0, 0.016, 0.008), Vector3(0.2, 0.9, PI / 2.0), m)
			_mi(cyl(0.02, 0.02, 0.008, 12), rust, Vector3(-0.025, 0.032, -0.012), Vector3(0.5, 0, 0.3), m)
			for i in 8:
				var a := i * TAU / 8.0
				var gp := Vector3(cos(a) * 0.023, 0.0, sin(a) * 0.023)
				_mi(box(Vector3(0.007, 0.008, 0.007)), rust, Vector3(-0.025, 0.032, -0.012) + Basis.from_euler(Vector3(0.5, 0, 0.3)) * gp, Vector3(0.5, a, 0.3), m)
		"wood":
			# полено: кора с сучком, торцы — светлая древесина с годовыми кольцами и трещиной
			var bark_m := Tex.mat("bark", Color(0.6, 0.45, 0.3), false, 4.0)
			var endw := Tex.tint("wood", Color(0.8, 0.64, 0.44), 6.0)
			var ring_m := Tex.color_mat(Color(0.55, 0.4, 0.24))
			_mi(cyl(0.044, 0.044, 0.24, 14), bark_m, Vector3.ZERO, rz, m)
			for s: float in [-1.0, 1.0]:
				_mi(cyl(0.041, 0.041, 0.004, 14), endw, Vector3(s * 0.1205, 0, 0), rz, m)
				for k in 3:
					var t := TorusMesh.new()
					t.inner_radius = 0.008 + k * 0.01
					t.outer_radius = t.inner_radius + 0.0016
					t.rings = 16
					t.ring_segments = 3
					_mi(t, ring_m, Vector3(s * 0.1225, 0, 0), rz, m)
				_mi(box(Vector3(0.002, 0.03, 0.0025)), Tex.color_mat(Color(0.18, 0.12, 0.07)), Vector3(s * 0.1228, 0.014, 0.003), Vector3(0.2, 0, 0), m)
			_mi(cyl(0.008, 0.012, 0.022, 8), bark_m, Vector3(0.03, 0.048, 0.0), Vector3(0, 0, -0.3), m)
			_mi(cyl(0.0075, 0.0075, 0.002, 8), endw, Vector3(0.0333, 0.0589, 0), Vector3(0, 0, -0.3), m)
		"stones", "metal_ore", "sulfur_ore":
			var r1 := _mi(sphere(0.045, 9, 6), stone, Vector3(-0.015, 0.0, 0.0), Vector3(0.3, 0.6, 0.0), m)
			r1.scale = Vector3(1.2, 0.85, 1.0)
			var r2 := _mi(sphere(0.035, 8, 5), stone, Vector3(0.035, 0.015, -0.01), Vector3(0.0, 0.2, 0.5), m)
			r2.scale = Vector3(1.0, 0.8, 1.1)
			if id != "stones":
				var vm_: Material = Tex.color_mat(Color(0.75, 0.6, 0.45), {"metallic": 0.9, "roughness": 0.25}) if id == "metal_ore" else Tex.color_mat(Color(0.95, 0.85, 0.2), {"roughness": 0.4})
				for p in [Vector3(-0.03, 0.03, -0.02), Vector3(0.01, 0.035, 0.015), Vector3(0.045, 0.035, -0.02), Vector3(-0.05, 0.0, 0.02)]:
					_mi(box(Vector3(0.018, 0.014, 0.016)), vm_, p, Vector3(0.5, 0.7, 0.2), m)
		"metal_frag":
			# обрезки металла: гнутые пластины, уголок, гайки и болт — часть со ржавчиной
			var rustm := Tex.mat("rust", Color.WHITE, false, 6.0, {"metallic": 0.3, "roughness": 0.7})
			var steel := Tex.mat("metal", Color(0.7, 0.71, 0.74), false, 6.0, {"metallic": 0.5, "roughness": 0.4})
			var hole := Tex.color_mat(Color(0.05, 0.05, 0.05))
			_mi(box(Vector3(0.06, 0.004, 0.04)), steel, Vector3(-0.015, 0, 0), Vector3(0.15, 0.3, 0.1), m)
			_mi(box(Vector3(0.05, 0.004, 0.035)), rustm, Vector3(0.02, 0.008, 0.01), Vector3(-0.2, -0.6, 0.15), m)
			var ang := Node3D.new()
			ang.position = Vector3(0.0, 0.02, -0.022)
			ang.rotation = Vector3(0, 0.9, 0.1)
			m.add_child(ang)
			_mi(box(Vector3(0.055, 0.004, 0.016)), rustm, Vector3(0, 0, 0.006), Vector3.ZERO, ang)
			_mi(box(Vector3(0.055, 0.016, 0.004)), rustm, Vector3(0, 0.006, -0.002), Vector3.ZERO, ang)
			for p: Vector3 in [Vector3(-0.03, 0.012, 0.025), Vector3(0.035, 0.02, -0.015)]:
				_mi(cyl(0.008, 0.008, 0.006, 6), steel, p, Vector3(0.3, 0, 0.2), m)
				_mi(cyl(0.0035, 0.0035, 0.0065, 8), hole, p, Vector3(0.3, 0, 0.2), m)
			_mi(cyl(0.004, 0.004, 0.04, 8), steel, Vector3(0.01, 0.015, 0.03), Vector3(0, 0, 1.3), m)
			_mi(cyl(0.007, 0.007, 0.005, 6), steel, Vector3(-0.0117, 0.021, 0.03), Vector3(0, 0, 1.3), m)
		"sulfur":
			# сера: жёлтые кристаллы-иглы на пористом жёлтом комке
			var sy := Tex.mat("rock", Color(1.4, 1.22, 0.42), false, 6.0, {"roughness": 0.6})
			var lump := _mi(sphere(0.036, 12, 8), sy, Vector3.ZERO, Vector3(0.3, 0.5, 0), m)
			lump.scale = Vector3(1.3, 0.75, 1.0)
			var cr := Tex.color_mat(Color(0.98, 0.86, 0.2), {"roughness": 0.2})
			for i in 10:
				var a := i * 2.4
				var tilt := 0.3 + (i % 3) * 0.25
				_mi(cyl(0.0015, 0.0075, 0.028 + (i % 4) * 0.008, 6), cr, Vector3(cos(a) * 0.022, 0.016, sin(a) * 0.017), Vector3(sin(a) * tilt, 0, -cos(a) * tilt), m)
		"charcoal":
			# уголь: обугленные чурки с сизым отливом, торцы чёрные с кольцами
			var chm := Tex.mat("bark", Color(0.17, 0.16, 0.16), false, 5.0, {"roughness": 0.5, "metallic": 0.2})
			var che := Tex.tint("wood", Color(0.07, 0.065, 0.065), 6.0, {"roughness": 0.45})
			for i in 4:
				var a := i * 1.6
				var ln := 0.05 + (i % 2) * 0.02
				var pc := Node3D.new()
				pc.position = Vector3(cos(a) * 0.022, (i % 2) * 0.02, sin(a) * 0.022)
				pc.rotation = Vector3(0.25 * i, a, PI / 2.0)
				m.add_child(pc)
				var rr := 0.013 + (i % 3) * 0.003
				_mi(cyl(rr, rr * 1.1, ln, 7), chm, Vector3.ZERO, Vector3.ZERO, pc)
				for sy2: float in [-1.0, 1.0]:
					_mi(cyl(rr * 0.92, rr * 0.92, 0.002, 7), che, Vector3(0, sy2 * ln / 2.0, 0), Vector3.ZERO, pc)
		"gunpowder":
			var sk := _mi(sphere(0.045, 10, 7), Tex.mat("canvas", Color(0.5, 0.45, 0.4), false, 5.0), Vector3(0, 0.0, 0), Vector3.ZERO, m)
			sk.scale = Vector3(1.0, 0.85, 1.0)
			_mi(cyl(0.012, 0.022, 0.03, 8), Tex.mat("canvas", Color(0.5, 0.45, 0.4), false, 5.0), Vector3(0, 0.045, 0), Vector3.ZERO, m)
			_mi(cyl(0.014, 0.014, 0.006, 8), Tex.color_mat(Color(0.7, 0.55, 0.3)), Vector3(0, 0.045, 0), Vector3.ZERO, m)
		"cloth":
			# ткань: стопка сложенных отрезов разного цвета, сгибы скруглены, перевязана бечёвкой
			var cols := [Color(0.92, 0.88, 0.78), Color(0.55, 0.62, 0.72), Color(0.78, 0.7, 0.52)]
			for i in 3:
				var cm := Tex.mat("cloth", cols[i], false, 6.0)
				var ly := Node3D.new()
				ly.position = Vector3(i * 0.003, i * 0.017 - 0.012, -i * 0.003)
				ly.rotation = Vector3(0, i * 0.06 - 0.06, 0)
				m.add_child(ly)
				_mi(box(Vector3(0.104, 0.016, 0.08)), cm, Vector3.ZERO, Vector3.ZERO, ly)
				_mi(cyl(0.008, 0.008, 0.08, 10), cm, Vector3(0.052, 0, 0), r90, ly)
			var twine := Tex.mat("canvas", Color(0.8, 0.66, 0.44), false, 8.0)
			_mi(box(Vector3(0.004, 0.056, 0.086)), twine, Vector3(-0.015, 0.006, -0.003), Vector3(0, -0.02, 0), m)
			_mi(box(Vector3(0.012, 0.006, 0.006)), twine, Vector3(-0.015, 0.036, -0.003), Vector3(0, 0.5, 0), m)
		"rope":
			for i in 2:
				var t := TorusMesh.new()
				t.inner_radius = 0.032
				t.outer_radius = 0.05
				t.rings = 16
				t.ring_segments = 6
				_mi(t, Tex.mat("canvas", Color(0.8, 0.66, 0.44), false, 6.0), Vector3(0, i * 0.016, 0), Vector3(0.3, 0, 0), m)
		"gears":
			var gm := metal
			_mi(cyl(0.04, 0.04, 0.016, 14), gm, Vector3.ZERO, r90, m)
			_mi(cyl(0.012, 0.012, 0.02, 8), Tex.color_mat(Color(0.2, 0.2, 0.22)), Vector3.ZERO, r90, m)
			for i in 10:
				var a := i * TAU / 10.0
				_mi(box(Vector3(0.014, 0.014, 0.016)), gm, Vector3(cos(a) * 0.045, sin(a) * 0.045, 0), Vector3(0, 0, a), m)
		"pipe":
			# стальная труба: резьба на одном конце, муфта на другом, ржавое пятно, тёмный просвет
			var pm := Tex.mat("metal", Color(0.6, 0.62, 0.66), false, 4.0, {"metallic": 0.5, "roughness": 0.45})
			var rustp := Tex.mat("rust", Color.WHITE, false, 4.0, {"metallic": 0.3, "roughness": 0.7})
			_mi(cyl(0.018, 0.018, 0.2, 14), pm, Vector3.ZERO, rz, m)
			_mi(cyl(0.0183, 0.0183, 0.05, 14), rustp, Vector3(0.02, 0, 0), rz, m)
			for k in 6:
				_mi(cyl(0.0188, 0.0188, 0.0018, 14), pm, Vector3(0.098 - k * 0.004, 0, 0), rz, m)
			_mi(cyl(0.024, 0.024, 0.03, 8), pm, Vector3(-0.1, 0, 0), rz, m)
			_mi(cyl(0.013, 0.013, 0.218, 10), Tex.color_mat(Color(0.04, 0.04, 0.04)), Vector3(-0.0075, 0, 0), rz, m)
		"spring":
			for i in 6:
				var t2 := TorusMesh.new()
				t2.inner_radius = 0.02
				t2.outer_radius = 0.026
				t2.rings = 14
				t2.ring_segments = 5
				_mi(t2, metal, Vector3(0, i * 0.014 - 0.02, 0), Vector3(0.12, 0, 0), m)
		"watch":
			# карманные часы: золотой корпус с ободком, циферблат с метками и стрелками, заводная головка, кольцо и цепочка
			var gold := Tex.color_mat(Color(0.95, 0.75, 0.3), {"metallic": 0.9, "roughness": 0.22})
			var ink2 := Tex.color_mat(Color(0.1, 0.1, 0.1))
			var fc := Node3D.new()
			fc.rotation = Vector3(0.5, 0, 0)
			m.add_child(fc)
			_mi(cyl(0.032, 0.032, 0.012, 24), gold, Vector3.ZERO, Vector3.ZERO, fc)
			var bz := TorusMesh.new()
			bz.inner_radius = 0.027
			bz.outer_radius = 0.0325
			bz.rings = 24
			bz.ring_segments = 6
			_mi(bz, gold, Vector3(0, 0.006, 0), Vector3.ZERO, fc)
			_mi(cyl(0.027, 0.027, 0.0125, 24), Tex.color_mat(Color(0.97, 0.95, 0.88)), Vector3.ZERO, Vector3.ZERO, fc)
			for hi in 12:
				var ha := float(hi) * TAU / 12.0
				var big := hi % 3 == 0
				_mi(box(Vector3(0.0025 if big else 0.0015, 0.001, 0.006 if big else 0.004)), ink2, Vector3(sin(ha) * 0.022, 0.0065, cos(ha) * 0.022), Vector3(0, ha, 0), fc)
			_mi(box(Vector3(0.0025, 0.001, 0.016)), ink2, Vector3(0.0, 0.0072, -0.007), Vector3.ZERO, fc)
			_mi(box(Vector3(0.002, 0.001, 0.02)), ink2, Vector3(0.007, 0.0076, 0.005), Vector3(0, 2.2, 0), fc)
			_mi(cyl(0.0045, 0.0045, 0.008, 10), gold, Vector3(0, 0, -0.036), r90, fc)
			var ringw := TorusMesh.new()
			ringw.inner_radius = 0.005
			ringw.outer_radius = 0.0075
			ringw.rings = 12
			ringw.ring_segments = 4
			_mi(ringw, gold, Vector3(0, 0, -0.046), rz, fc)
			for k in 7:
				var lk := TorusMesh.new()
				lk.inner_radius = 0.0028
				lk.outer_radius = 0.0042
				lk.rings = 8
				lk.ring_segments = 3
				_mi(lk, gold, Vector3(0.004 * k, -0.003 * k, -0.054 - k * 0.0058), rz if k % 2 == 0 else Vector3.ZERO, fc)
		"wristwatch":
			# часы, как на иконке: латунный корпус с заводной головкой, светлый циферблат с метками и стрелками, кожаный ремешок с пряжкой
			var face := Node3D.new()
			face.rotation = Vector3(0.5, 0, 0)
			face.position = Vector3(0, 0.01, 0)
			m.add_child(face)
			var brass_w := Tex.color_mat(Color(0.86, 0.66, 0.3), {"metallic": 0.85, "roughness": 0.3})
			var strap := Tex.mat("leather", Color(0.75, 0.5, 0.3), false, 5.0, {"roughness": 0.7})
			var ink_w := Tex.color_mat(Color(0.1, 0.1, 0.1))
			_mi(cyl(0.04, 0.042, 0.016, 20), brass_w, Vector3.ZERO, Vector3.ZERO, face)
			_mi(cyl(0.034, 0.034, 0.018, 20), Tex.color_mat(Color(0.97, 0.94, 0.85)), Vector3.ZERO, Vector3.ZERO, face)
			for hi in 12:
				var ha := float(hi) * TAU / 12.0
				var big := hi % 3 == 0
				_mi(box(Vector3(0.003 if big else 0.0018, 0.002, 0.008 if big else 0.005)), ink_w, Vector3(sin(ha) * 0.027, 0.0095, cos(ha) * 0.027), Vector3(0, ha, 0), face)
			_mi(box(Vector3(0.003, 0.002, 0.02)), ink_w, Vector3(0.0, 0.0105, -0.009), Vector3(0, 0.0, 0), face)
			_mi(box(Vector3(0.0025, 0.002, 0.026)), ink_w, Vector3(0.0085, 0.0112, 0.006), Vector3(0, 2.2, 0), face)
			_mi(cyl(0.003, 0.003, 0.004, 8), brass_w, Vector3(0, 0.011, 0), Vector3.ZERO, face)
			_mi(cyl(0.006, 0.006, 0.01, 10), brass_w, Vector3(0.045, 0, 0), rz, face)
			for sz: float in [-1.0, 1.0]:
				_mi(box(Vector3(0.026, 0.008, 0.02)), brass_w, Vector3(0, -0.002, sz * 0.042), Vector3.ZERO, face)
				_mi(box(Vector3(0.024, 0.005, 0.06)), strap, Vector3(0, -0.004, sz * 0.078), Vector3(sz * -0.25, 0, 0), face)
				for k in 2:
					_mi(cyl(0.002, 0.002, 0.006, 6), ink_w, Vector3(0, -0.001, sz * (0.07 + k * 0.016)), Vector3.ZERO, face)
			_mi(box(Vector3(0.03, 0.006, 0.004)), brass_w, Vector3(0, -0.006, 0.108), Vector3.ZERO, face)
			for bx2: float in [-0.014, 0.014]:
				_mi(box(Vector3(0.004, 0.006, 0.016)), brass_w, Vector3(bx2, -0.006, 0.1), Vector3.ZERO, face)
		"helmet":
			var hs := SphereMesh.new()
			hs.radius = 0.07
			hs.height = 0.07
			hs.is_hemisphere = true
			hs.radial_segments = 12
			hs.rings = 5
			_mi(hs, Tex.mat("rust", Color.WHITE, false, 4.0, {"metallic": 0.4, "roughness": 0.6}), Vector3(0, -0.01, 0), Vector3.ZERO, m)
			_mi(box(Vector3(0.15, 0.008, 0.03)), metal, Vector3(0, -0.01, -0.06), Vector3.ZERO, m)
		"armor", "wood_armor":
			# нагрудник: пластины на кожаной основе, наплечные ремни с пряжками; деревянный — из дощечек, металлический — из ржавых листов с заклёпками
			var wooden := id == "wood_armor"
			var am: Material = Tex.tint("wood", Color(0.55, 0.38, 0.22), 4.0) if wooden else Tex.mat("rust", Color.WHITE, false, 4.0, {"metallic": 0.4, "roughness": 0.6})
			var strap_m := Tex.mat("leather", Color(0.55, 0.38, 0.24), false, 5.0, {"roughness": 0.7})
			var rivet := Tex.color_mat(Color(0.75, 0.75, 0.72), {"metallic": 0.8, "roughness": 0.3})
			var ar := Node3D.new()
			ar.rotation = Vector3(-0.15, 0.25, 0)
			m.add_child(ar)
			_mi(box(Vector3(0.13, 0.13, 0.008)), strap_m, Vector3(0, 0.0, 0.006), Vector3.ZERO, ar)
			if wooden:
				for i in 5:
					_mi(box(Vector3(0.024, 0.124 - absf(i - 2.0) * 0.012, 0.01)), am, Vector3(-0.052 + i * 0.026, -0.004, 0), Vector3.ZERO, ar)
				for y: float in [-0.035, 0.03]:
					_mi(box(Vector3(0.136, 0.01, 0.004)), strap_m, Vector3(0, y, -0.006), Vector3.ZERO, ar)
			else:
				for i in 3:
					_mi(box(Vector3(0.14, 0.042, 0.008)), am, Vector3(0, 0.04 - i * 0.04, -0.002 - i * 0.002), Vector3(-0.08, 0, 0), ar)
					for sx: float in [-0.06, 0.06]:
						_mi(sphere(0.0035, 6, 4), rivet, Vector3(sx, 0.04 - i * 0.04, -0.007 - i * 0.002), Vector3.ZERO, ar)
			for sx2: float in [-0.04, 0.04]:
				_mi(box(Vector3(0.018, 0.05, 0.006)), strap_m, Vector3(sx2, 0.085, 0.012), Vector3(0.5, 0, 0), ar)
				_mi(box(Vector3(0.016, 0.004, 0.012)), rivet, Vector3(sx2, 0.068, -0.004), Vector3.ZERO, ar)
		"building_plan":
			# план строительства, как на иконке: синий лист с белой схемой и свёрнутый рулон, перевязанный верёвкой
			var paper := Tex.color_mat(Color(0.2, 0.42, 0.72), {"roughness": 0.8})
			var paper_in := Tex.color_mat(Color(0.15, 0.33, 0.6), {"roughness": 0.8})
			var ink := Tex.color_mat(Color(0.88, 0.93, 1.0), {"roughness": 0.8})
			var sheet := Node3D.new()
			sheet.rotation = Vector3(-0.35, 0, 0.05)
			m.add_child(sheet)
			_mi(box(Vector3(0.15, 0.004, 0.11)), paper, Vector3.ZERO, Vector3.ZERO, sheet)
			# схема дома: стены, крыша, дверь, окно и сетка
			var lines := [[0.0, 0.025, 0.07, 0.004], [0.0, -0.025, 0.07, 0.004], [-0.035, 0.0, 0.004, 0.05], [0.035, 0.0, 0.004, 0.05],
				[0.0, 0.008, 0.004, 0.018], [0.018, -0.008, 0.016, 0.003], [0.018, -0.008, 0.003, 0.016]]
			for ln: Array in lines:
				_mi(box(Vector3(ln[2], 0.0045, ln[3])), ink, Vector3(ln[0], 0.0005, ln[1]), Vector3.ZERO, sheet)
			for rs: float in [-1.0, 1.0]:
				_mi(box(Vector3(0.05, 0.0045, 0.004)), ink, Vector3(rs * 0.019, 0.0005, -0.039), Vector3(0, rs * 0.55, 0), sheet)
			for gx in 4:
				_mi(box(Vector3(0.0015, 0.0042, 0.1)), paper_in, Vector3(-0.06 + gx * 0.04, 0.0003, 0), Vector3.ZERO, sheet)
			_mi(cyl(0.018, 0.018, 0.16, 14), paper, Vector3(0, 0.025, 0.06), rz, m)
			_mi(cyl(0.011, 0.011, 0.162, 10), paper_in, Vector3(0, 0.025, 0.06), rz, m)
			for tx: float in [-0.045, 0.045]:
				_mi(cyl(0.0195, 0.0195, 0.008, 12), Tex.mat("canvas", Color(0.8, 0.66, 0.44), false, 5.0), Vector3(tx, 0.025, 0.06), rz, m)
		"door_wood":
			# дверь в миниатюре: вертикальные доски, Z-образная обвязка, кованые петли и кольцо-ручка
			var dr := Node3D.new()
			dr.rotation = Vector3(0, 0.3, 0)
			m.add_child(dr)
			var dw := Tex.tint("wood", Color(0.5, 0.34, 0.2), 6.0)
			var dk := Tex.tint("wood", Color(0.36, 0.24, 0.14), 6.0)
			var iron2 := Tex.color_mat(Color(0.16, 0.16, 0.17), {"metallic": 0.6, "roughness": 0.5})
			for i in 4:
				_mi(box(Vector3(0.0235, 0.17, 0.012)), dw if i % 2 == 0 else dk, Vector3(-0.0375 + i * 0.025, 0, 0), Vector3.ZERO, dr)
			for y: float in [-0.06, 0.06]:
				_mi(box(Vector3(0.095, 0.016, 0.008)), dk, Vector3(0, y, 0.009), Vector3.ZERO, dr)
				_mi(box(Vector3(0.045, 0.008, 0.003)), iron2, Vector3(-0.03, y, 0.0145), Vector3.ZERO, dr)
			_mi(box(Vector3(0.012, 0.13, 0.008)), dk, Vector3(0, 0, 0.009), Vector3(0, 0, atan2(0.095, 0.12)), dr)
			var rg := TorusMesh.new()
			rg.inner_radius = 0.006
			rg.outer_radius = 0.0085
			rg.rings = 12
			rg.ring_segments = 4
			_mi(rg, iron2, Vector3(0.033, -0.008, 0.016), r90, dr)
		"wall_spikes":
			# связка заострённых кольев на перекладине
			var bk := Tex.mat("bark", Color(0.62, 0.47, 0.32), false, 3.0)
			var sk := Tex.mat("bark", Color(0.85, 0.7, 0.5), false, 3.0)
			_mi(cyl(0.008, 0.008, 0.16, 6), bk, Vector3(0, -0.02, 0), rz, m)
			for i in 4:
				var x := -0.06 + i * 0.04
				_mi(cyl(0.001, 0.007, 0.16, 6), sk, Vector3(x, 0.03, 0.02), Vector3(-0.5, 0, 0), m)
		"lock":
			var lk_brass := Tex.color_mat(Color(0.85, 0.66, 0.3), {"metallic": 0.85, "roughness": 0.3})
			_mi(box(Vector3(0.06, 0.05, 0.026)), lk_brass, Vector3.ZERO, Vector3.ZERO, m)
			var sh := TorusMesh.new()
			sh.inner_radius = 0.016
			sh.outer_radius = 0.022
			sh.rings = 16
			sh.ring_segments = 6
			_mi(sh, metal, Vector3(0, 0.03, 0), Vector3(PI / 2.0, 0, 0), m)
			_mi(cyl(0.006, 0.006, 0.004, 8), Tex.color_mat(Color(0.1, 0.1, 0.1)), Vector3(0, -0.005, -0.014), r90, m)
		"quiver":
			m.scale = Vector3.ONE * 0.7
			m.rotation = Vector3(0.25, 0, -0.35)
			var qm := Tex.mat("cloth", Color(0.45, 0.3, 0.18), false, 4.0)
			_mi(cyl(0.045, 0.035, 0.32, 10), qm, Vector3(0, 0.1, 0), Vector3.ZERO, m)
			_mi(cyl(0.05, 0.05, 0.03, 10), Tex.color_mat(Color(0.3, 0.22, 0.15)), Vector3(0, 0.26, 0), Vector3.ZERO, m)
			var fe := Tex.color_mat(Color(0.82, 0.82, 0.8))
			var sh := Tex.tint("wood", Color(0.5, 0.34, 0.18), 2.0)
			for i in 4:
				var a4 := i * TAU / 4.0
				var ox := cos(a4) * 0.018
				var oz := sin(a4) * 0.018
				_mi(cyl(0.004, 0.004, 0.12, 4), sh, Vector3(ox, 0.31, oz), Vector3.ZERO, m)
				_mi(box(Vector3(0.002, 0.05, 0.022)), fe, Vector3(ox, 0.35, oz), Vector3(0, a4, 0), m)
		# --- 0.18: еда биомов, разделка, топливо, одежда из шкур ---
		"banana":
			# три банана на общем черешке, загнуты вверх
			var peel := Tex.color_mat(Color(0.95, 0.82, 0.25), {"roughness": 0.55})
			var tip := Tex.color_mat(Color(0.3, 0.22, 0.1))
			for i in 3:
				var o := float(i - 1)
				var bn := Node3D.new()
				bn.position = Vector3(o * 0.022, 0.0, 0.0)
				bn.rotation = Vector3(0.0, o * 0.25, o * 0.12)
				m.add_child(bn)
				for k in 4:
					var t := float(k) / 3.0
					_mi(cyl(0.013, 0.015, 0.05, 7), peel, Vector3(0, 0.012 + t * t * 0.05, -0.03 + t * 0.075), Vector3(-1.2 + t * 0.9, 0, 0), bn)
				_mi(sphere(0.007, 6, 4), tip, Vector3(0, 0.07, 0.07), Vector3.ZERO, bn)
			_mi(cyl(0.008, 0.012, 0.04, 6), Tex.color_mat(Color(0.4, 0.45, 0.2)), Vector3(0, 0.0, -0.06), r90, m)
		"cactus_fruit":
			var fr := Tex.color_mat(Color(0.8, 0.16, 0.36), {"roughness": 0.5})
			for fp in [Vector3(-0.022, 0, 0), Vector3(0.025, 0.002, 0.012)]:
				var f := _mi(sphere(0.026, 10, 6), fr, fp, Vector3(0.3, 0, 0.2), m)
				f.scale = Vector3(1.0, 1.0, 1.4)
				for k in 5:
					var a := k * 1.25
					_mi(sphere(0.003, 4, 3), Tex.color_mat(Color(0.95, 0.85, 0.6)), fp + Vector3(cos(a) * 0.024, sin(a) * 0.024, 0.0), Vector3.ZERO, m)
			_mi(cyl(0.012, 0.016, 0.01, 8), Tex.color_mat(Color(0.55, 0.12, 0.25)), Vector3(-0.022, 0, -0.037), r90, m)
		"pine_nuts":
			# кедровая шишка: чешуйки ярусами, рядом горсть орешков
			var sc := Tex.mat("bark", Color(0.55, 0.36, 0.2), false, 4.0)
			_mi(sphere(0.03, 10, 7), sc, Vector3(0, 0.01, 0), Vector3.ZERO, m).scale = Vector3(1, 1.4, 1)
			for k in 12:
				var a := k * 2.4
				var y := -0.025 + (k / 12.0) * 0.07
				_mi(box(Vector3(0.018, 0.006, 0.014)), sc, Vector3(cos(a) * 0.028, y, sin(a) * 0.028), Vector3(0.0, -a, 0.4), m)
			for k in 4:
				var a2 := k * 1.6
				_mi(sphere(0.007, 6, 4), Tex.color_mat(Color(0.93, 0.85, 0.66)), Vector3(0.05 + cos(a2) * 0.01, -0.03, sin(a2) * 0.012), Vector3.ZERO, m).scale = Vector3(0.8, 0.6, 1.3)
		"herbs":
			var lf := Tex.color_mat(Color(0.33, 0.6, 0.26), {"roughness": 0.8, "double": true})
			var fl := Tex.color_mat(Color(0.97, 0.96, 0.92))
			for k in 6:
				var a := k * TAU / 6.0
				_mi(box(Vector3(0.016, 0.11, 0.002)), lf, Vector3(cos(a) * 0.012, 0.05, sin(a) * 0.012), Vector3(sin(a) * 0.3, -a, cos(a) * 0.3), m)
				if k % 2 == 0:
					_mi(sphere(0.009, 6, 4), fl, Vector3(cos(a) * 0.03, 0.11, sin(a) * 0.03), Vector3.ZERO, m)
			_mi(cyl(0.008, 0.008, 0.012, 8), Tex.color_mat(Color(0.75, 0.62, 0.42)), Vector3(0, 0.0, 0), Vector3.ZERO, m)
		"fish_meat":
			# два куска филе: розовая мякоть с полосками, серебристая кожа снизу
			var fl2 := Tex.color_mat(Color(0.95, 0.52, 0.42), {"roughness": 0.45})
			var skin := Tex.color_mat(Color(0.7, 0.72, 0.75), {"roughness": 0.3, "metallic": 0.2})
			for i in 2:
				var o := Vector3(i * 0.02 - 0.01, i * 0.016, i * 0.012)
				_mi(box(Vector3(0.07, 0.016, 0.11)), fl2, o, Vector3(0, i * 0.35, 0), m)
				_mi(box(Vector3(0.07, 0.004, 0.11)), skin, o - Vector3(0, 0.009, 0), Vector3(0, i * 0.35, 0), m)
				for k in 4:
					_mi(box(Vector3(0.072, 0.0025, 0.004)), Tex.color_mat(Color(1.0, 0.82, 0.74)), o + Basis(Vector3.UP, i * 0.35) * Vector3(0, 0.009, -0.04 + k * 0.027), Vector3(0, i * 0.35, 0), m)
		"fat":
			# брусок жира, частично обёрнутый листом: слоистый срез с розовой прожилкой
			var fatm := Tex.tint("skin", Color(0.96, 0.92, 0.82), 6.0, {"roughness": 0.35})
			var fb := Node3D.new()
			fb.rotation = Vector3(0, 0.2, 0)
			m.add_child(fb)
			_mi(box(Vector3(0.11, 0.004, 0.09)), Tex.mat("leaves", Color(0.6, 0.85, 0.45), false, 3.0, {"double": true}), Vector3(0, -0.012, 0), Vector3.ZERO, fb)
			_mi(box(Vector3(0.08, 0.04, 0.06)), fatm, Vector3(0, 0.01, 0), Vector3.ZERO, fb)
			for k in 2:
				_mi(box(Vector3(0.0805, 0.004, 0.0605)), Tex.color_mat(Color(0.9, 0.6, 0.56), {"roughness": 0.5}), Vector3(0, 0.0 + k * 0.018, 0), Vector3.ZERO, fb)
			for e: float in [-1.0, 1.0]:
				var fe2 := _mi(cyl(0.02, 0.02, 0.06, 10), fatm, Vector3(e * 0.04, 0.01, 0), r90, fb)
				fe2.scale = Vector3(0.4, 1.0, 1.0)
		"resin":
			# янтарные комочки живицы на кусочке коры
			var am := Tex.color_mat(Color(0.97, 0.63, 0.12), {"roughness": 0.1, "metallic": 0.1, "emission": Color(0.4, 0.2, 0.02), "emission_energy": 0.25})
			_mi(box(Vector3(0.09, 0.014, 0.06)), Tex.mat("bark", Color(0.5, 0.36, 0.24), false, 4.0), Vector3(0, -0.01, 0), Vector3(0, 0.3, 0), m)
			for rp in [Vector3(0, 0.008, 0), Vector3(0.025, 0.006, 0.012), Vector3(-0.022, 0.005, -0.01), Vector3(0.006, 0.02, 0.004)]:
				_mi(sphere(0.014, 8, 5), am, rp, Vector3.ZERO, m).scale = Vector3(1.2, 0.8, 1.0)
		"turpentine", "lamp_oil":
			# склянка со скипидаром (стекло, пробка, бирка) или глиняный кувшин с маслом
			if id == "turpentine":
				var gl := StandardMaterial3D.new()
				gl.albedo_color = Color(0.92, 0.95, 0.75, 0.45)
				gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				gl.roughness = 0.08
				_mi(cyl(0.026, 0.028, 0.06, 12), Tex.color_mat(Color(0.95, 0.9, 0.55), {"roughness": 0.15}), Vector3(0, -0.005, 0), Vector3.ZERO, m)
				_mi(cyl(0.03, 0.032, 0.085, 12), gl, Vector3(0, 0.005, 0), Vector3.ZERO, m)
				_mi(cyl(0.011, 0.016, 0.03, 10), gl, Vector3(0, 0.06, 0), Vector3.ZERO, m)
				_mi(cyl(0.01, 0.01, 0.022, 8), Tex.tint("wood", Color(0.45, 0.3, 0.16), 3.0), Vector3(0, 0.08, 0), Vector3.ZERO, m)
				_mi(box(Vector3(0.025, 0.03, 0.002)), Tex.color_mat(Color(0.9, 0.85, 0.7)), Vector3(0.03, 0.02, 0.012), Vector3(0, 0.5, 0.2), m)
			else:
				var clay := Tex.color_mat(Color(0.62, 0.36, 0.22), {"roughness": 0.85})
				_mi(sphere(0.042, 12, 8), clay, Vector3(0, 0.0, 0), Vector3.ZERO, m).scale = Vector3(1, 1.1, 1)
				_mi(cyl(0.015, 0.022, 0.035, 10), clay, Vector3(0, 0.05, 0), Vector3.ZERO, m)
				_mi(cyl(0.014, 0.014, 0.018, 8), Tex.tint("wood", Color(0.42, 0.27, 0.15), 3.0), Vector3(0, 0.074, 0), Vector3.ZERO, m)
				_mi(cyl(0.005, 0.005, 0.05, 6), clay, Vector3(0.04, 0.02, 0), Vector3(0, 0, 0.5), m)
				_mi(sphere(0.006, 6, 4), Tex.color_mat(Color(0.95, 0.72, 0.2), {"roughness": 0.1}), Vector3(-0.012, 0.04, 0.038), Vector3.ZERO, m).scale = Vector3(1, 2.2, 1)
		"hide_hood", "hide_pants":
			var hm2 := Tex.mat("leather", Color.WHITE, false, 4.0, {"roughness": 0.8})
			var fur := Tex.tint("fur", Color(0.62, 0.5, 0.36), 4.0, {"roughness": 1.0})
			for i in 2:
				_mi(box(Vector3(0.12, 0.022, 0.09)), hm2, Vector3(0, i * 0.022, -i * 0.004), Vector3(0, i * 0.1, 0), m)
			# меховая опушка
			_mi(cyl(0.012, 0.012, 0.12, 8), fur, Vector3(0, 0.045, -0.042), rz, m)
		"hide_vest":
			# жилет из шкуры: сложенная кожа, меховой воротник и шнуровка
			var vm := Tex.mat("leather", Color.WHITE, false, 4.0, {"roughness": 0.8})
			var vfur := Tex.tint("fur", Color(0.72, 0.6, 0.45), 4.0, {"roughness": 1.0})
			for i in 2:
				_mi(box(Vector3(0.12, 0.022, 0.09)), vm, Vector3(0, i * 0.022, -i * 0.004), Vector3(0, i * 0.1, 0), m)
			_mi(cyl(0.012, 0.012, 0.12, 8), vfur, Vector3(0, 0.045, -0.042), rz, m)
			for k in 4:
				_mi(box(Vector3(0.022, 0.003, 0.003)), Tex.color_mat(Color(0.3, 0.2, 0.12)), Vector3(0, 0.0345, -0.03 + k * 0.02), Vector3(0, 0.6 * (1 - 2 * (k % 2)), 0), m)
		"burlap_hood", "burlap_shirt", "burlap_pants":
			for i in 2:
				_mi(box(Vector3(0.12, 0.022, 0.09)), canvas, Vector3(0, i * 0.022, -i * 0.004), Vector3(0, i * 0.1, 0), m)
			_mi(box(Vector3(0.12, 0.008, 0.01)), Tex.color_mat(Color(0.5, 0.38, 0.25)), Vector3(0, 0.034, -0.045), Vector3.ZERO, m)
		"keycard_green", "keycard_blue", "keycard_red":
			# ключ-карта: тонкий пластик цвета уровня, белая полоса с названием, золотой чип, магнитная полоса, отверстие
			var cc: Color = {"keycard_green": Color(0.22, 0.68, 0.3), "keycard_blue": Color(0.22, 0.42, 0.9), "keycard_red": Color(0.85, 0.2, 0.17)}[id]
			var card := Node3D.new()
			card.position = Vector3(0.0, 0.03, -0.01)
			card.rotation = Vector3(-0.35, 0.0, 0.0)
			m.add_child(card)
			var plastic := Tex.color_mat(cc, {"roughness": 0.35})
			_mi(box(Vector3(0.086, 0.054, 0.0025)), plastic, Vector3.ZERO, Vector3.ZERO, card)
			_mi(box(Vector3(0.086, 0.011, 0.0028)), Tex.color_mat(Color(0.95, 0.95, 0.93)), Vector3(0, 0.012, 0), Vector3.ZERO, card)
			_mi(box(Vector3(0.05, 0.003, 0.003)), Tex.color_mat(Color(0.2, 0.2, 0.22)), Vector3(-0.01, 0.012, 0), Vector3.ZERO, card)
			_mi(box(Vector3(0.014, 0.011, 0.003)), Tex.color_mat(Color(0.95, 0.75, 0.3), {"metallic": 0.85, "roughness": 0.3}), Vector3(-0.026, -0.008, 0), Vector3.ZERO, card)
			_mi(box(Vector3(0.086, 0.01, 0.0028)), Tex.color_mat(Color(0.06, 0.06, 0.07)), Vector3(0, -0.006, -0.0002), Vector3.ZERO, card)
			_mi(cyl(0.004, 0.004, 0.003, 10), Tex.color_mat(Color(0.05, 0.05, 0.05)), Vector3(0.033, 0.017, 0), Vector3(PI / 2.0, 0, 0), card)
			_mi(box(Vector3(0.02, 0.006, 0.003)), Tex.color_mat(cc.lightened(0.4)), Vector3(0.022, -0.019, 0), Vector3.ZERO, card)
		# 0.32: детали и заготовки
		"planks":
			# три доски стопкой, чуть вразнобой, с торцами посветлее
			var pw := Tex.mat("planks", Color(0.95, 0.85, 0.7), false, 3.0)
			var endc := Tex.color_mat(Color(0.82, 0.66, 0.45))
			for i in 3:
				var pl := Node3D.new()
				pl.position = Vector3(0, i * 0.024 - 0.024, 0)
				pl.rotation = Vector3(0, (i - 1) * 0.08, 0)
				m.add_child(pl)
				_mi(box(Vector3(0.22, 0.022, 0.06)), pw, Vector3.ZERO, Vector3.ZERO, pl)
				for ex: float in [-0.111, 0.111]:
					_mi(box(Vector3(0.002, 0.021, 0.059)), endc, Vector3(ex, 0, 0), Vector3.ZERO, pl)
		"nails":
			# горсть гвоздей: стержень, шляпка и острие, вразброс
			var nm := Tex.color_mat(Color(0.42, 0.4, 0.38), {"metallic": 0.5, "roughness": 0.5})
			for i in 7:
				var nl := Node3D.new()
				nl.position = Vector3((i % 3 - 1) * 0.014, floorf(i / 3.0) * 0.008, (i % 2) * 0.012 - 0.006)
				nl.rotation = Vector3(PI / 2.0 + (i % 2) * 0.3 - 0.15, i * 0.9, (i % 3 - 1) * 0.5)
				m.add_child(nl)
				_mi(cyl(0.0025, 0.0025, 0.07, 6), nm, Vector3.ZERO, Vector3.ZERO, nl)
				_mi(cyl(0.0065, 0.0065, 0.003, 8), nm, Vector3(0, 0.036, 0), Vector3.ZERO, nl)
				_mi(cyl(0.0025, 0.0003, 0.008, 6), nm, Vector3(0, -0.039, 0), Vector3.ZERO, nl)
		"tanned_leather":
			# скатка выделанной кожи, перехваченная шнурком
			var lm := Tex.mat("leather", Color(0.72, 0.45, 0.26), false, 4.0)
			_mi(cyl(0.032, 0.032, 0.15, 16), lm, Vector3.ZERO, rz, m)
			_mi(cyl(0.012, 0.012, 0.152, 10), Tex.color_mat(Color(0.4, 0.24, 0.13)), Vector3.ZERO, rz, m)
			_mi(box(Vector3(0.14, 0.004, 0.05)), lm, Vector3(0, -0.03, 0.03), Vector3(-0.5, 0, 0), m)
			for cx: float in [-0.03, 0.035]:
				var cord := TorusMesh.new()
				cord.inner_radius = 0.032
				cord.outer_radius = 0.036
				cord.rings = 16
				cord.ring_segments = 4
				_mi(cord, Tex.color_mat(Color(0.3, 0.18, 0.1)), Vector3(cx, 0, 0), rz, m)
		"glue":
			# глиняный горшочек с янтарным клеем и палочкой
			var clay := Tex.color_mat(Color(0.72, 0.42, 0.26), {"roughness": 0.8})
			var amber := Tex.color_mat(Color(0.9, 0.55, 0.12), {"roughness": 0.15})
			var pot := _mi(sphere(0.042, 14, 8), clay, Vector3(0, -0.005, 0), Vector3.ZERO, m)
			pot.scale = Vector3(1.0, 0.85, 1.0)
			_mi(cyl(0.03, 0.034, 0.016, 14), clay, Vector3(0, 0.032, 0), Vector3.ZERO, m)
			_mi(cyl(0.027, 0.027, 0.004, 14), amber, Vector3(0, 0.038, 0), Vector3.ZERO, m)
			_mi(cyl(0.004, 0.004, 0.09, 6), Tex.mat("wood", Color(0.85, 0.7, 0.5), false, 2.0), Vector3(0.008, 0.07, 0), Vector3(0, 0, -0.35), m)
			_mi(cyl(0.004, 0.006, 0.03, 6), amber, Vector3(0.03, 0.02, 0.02), Vector3(0, 0, 0.1), m)
		"metal_sheet":
			# два листа железа со сверлёными углами
			var sm := Tex.mat("metal", Color(0.6, 0.62, 0.66), false, 3.0, {"metallic": 0.4, "roughness": 0.5})
			var holes := Tex.color_mat(Color(0.08, 0.08, 0.09))
			for i in 2:
				var sh2 := Node3D.new()
				sh2.position = Vector3(i * 0.012, i * 0.007, i * 0.01)
				sh2.rotation = Vector3(0, i * 0.12, 0)
				m.add_child(sh2)
				_mi(box(Vector3(0.16, 0.005, 0.12)), sm, Vector3.ZERO, Vector3.ZERO, sh2)
				for hx: float in [-0.07, 0.07]:
					for hz: float in [-0.05, 0.05]:
						_mi(cyl(0.004, 0.004, 0.006, 6), holes, Vector3(hx, 0, hz), Vector3.ZERO, sh2)
		"wire":
			# моток медной проволоки со свободным концом
			var cu := Tex.color_mat(Color(0.85, 0.48, 0.25), {"metallic": 0.7, "roughness": 0.3})
			for i in 5:
				var wt := TorusMesh.new()
				wt.inner_radius = 0.032 + (i % 2) * 0.004
				wt.outer_radius = wt.inner_radius + 0.005
				wt.rings = 20
				wt.ring_segments = 4
				_mi(wt, cu, Vector3(0, i * 0.005 - 0.01, 0), Vector3(0.05 * (i % 2), 0, 0), m)
			_mi(cyl(0.0025, 0.0025, 0.07, 5), cu, Vector3(0.06, 0.008, 0.02), Vector3(0.3, 0, PI / 2.0 - 0.2), m)
		"blade":
			# заготовка клинка: полоса с заточенной кромкой и голым хвостовиком
			var st := Tex.mat("metal", Color(0.72, 0.74, 0.78), false, 3.0, {"metallic": 0.45, "roughness": 0.35})
			var dk := Tex.color_mat(Color(0.25, 0.25, 0.27), {"metallic": 0.4, "roughness": 0.6})
			_mi(box(Vector3(0.034, 0.17, 0.005)), st, Vector3(0, 0.04, 0), Vector3.ZERO, m)
			_mi(box(Vector3(0.01, 0.17, 0.0055)), dk, Vector3(-0.013, 0.04, 0), Vector3.ZERO, m)
			var tip := _mi(cyl(0.0, 0.024, 0.04, 3), st, Vector3(0.003, 0.144, 0), Vector3.ZERO, m)
			tip.scale = Vector3(0.75, 1.0, 0.12)
			_mi(box(Vector3(0.014, 0.06, 0.006)), dk, Vector3(-0.004, -0.075, 0), Vector3.ZERO, m)
		"glass":
			# толстое зеленоватое стекло с бликом
			var gl := StandardMaterial3D.new()
			gl.albedo_color = Color(0.62, 0.86, 0.78, 0.6)
			gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gl.roughness = 0.05
			gl.metallic_specular = 0.9
			_mi(box(Vector3(0.1, 0.14, 0.008)), gl, Vector3(0, 0.02, 0), Vector3(-0.2, 0.3, 0), m)
			_mi(box(Vector3(0.012, 0.1, 0.009)), Tex.color_mat(Color(0.92, 1.0, 0.97), {"roughness": 0.05}), Vector3(-0.02, 0.03, 0.002), Vector3(-0.2, 0.3, 0.25), m)
		"battery":
			# самодельная батарейка: жестянка в ткани, перевязанная проволокой, две клеммы
			var tin := Tex.mat("metal", Color(0.7, 0.72, 0.75), false, 3.0, {"metallic": 0.4, "roughness": 0.45})
			var wrapm := Tex.mat("canvas", Color(0.75, 0.62, 0.42), false, 6.0)
			_mi(cyl(0.026, 0.026, 0.1, 14), tin, Vector3.ZERO, Vector3.ZERO, m)
			_mi(cyl(0.0275, 0.0275, 0.06, 14), wrapm, Vector3(0, -0.012, 0), Vector3.ZERO, m)
			for wy: float in [-0.03, 0.006]:
				_mi(cyl(0.0285, 0.0285, 0.004, 14), Tex.color_mat(Color(0.35, 0.25, 0.15)), Vector3(0, wy, 0), Vector3.ZERO, m)
			_mi(cyl(0.006, 0.006, 0.016, 8), Tex.color_mat(Color(0.8, 0.15, 0.12)), Vector3(0.011, 0.056, 0), Vector3.ZERO, m)
			_mi(cyl(0.006, 0.006, 0.016, 8), Tex.color_mat(Color(0.12, 0.12, 0.13)), Vector3(-0.011, 0.056, 0), Vector3.ZERO, m)
		"circuit":
			# зелёная плата: микросхема, дорожки, пара конденсаторов
			var pcb := Tex.color_mat(Color(0.12, 0.45, 0.22), {"roughness": 0.5})
			var cu2 := Tex.color_mat(Color(0.85, 0.6, 0.3), {"metallic": 0.6, "roughness": 0.35})
			var bd := Node3D.new()
			bd.rotation = Vector3(-0.9, 0.2, 0)
			m.add_child(bd)
			_mi(box(Vector3(0.12, 0.004, 0.085)), pcb, Vector3.ZERO, Vector3.ZERO, bd)
			_mi(box(Vector3(0.034, 0.008, 0.034)), Tex.color_mat(Color(0.06, 0.06, 0.07)), Vector3(-0.01, 0.006, 0), Vector3.ZERO, bd)
			for k in 4:
				_mi(box(Vector3(0.05, 0.0012, 0.0025)), cu2, Vector3(0.03, 0.0026, -0.03 + k * 0.02), Vector3.ZERO, bd)
			_mi(cyl(0.006, 0.006, 0.014, 8), Tex.color_mat(Color(0.15, 0.3, 0.75)), Vector3(0.045, 0.009, 0.028), Vector3.ZERO, bd)
			_mi(cyl(0.005, 0.005, 0.012, 8), Tex.color_mat(Color(0.9, 0.5, 0.1)), Vector3(0.045, 0.008, -0.03), Vector3.ZERO, bd)
		# 0.33: пещеры
		"crystal":
			# друза из трёх светлых призм на сером камне
			var cm := Tex.color_mat(Color(0.7, 0.92, 1.0), {"roughness": 0.08, "metallic": 0.1, "emission": Color(0.25, 0.7, 0.95), "emission_energy": 0.8})
			var st := _mi(sphere(0.04, 10, 6), Tex.mat("rock", Color(0.6, 0.6, 0.64), false, 2.0), Vector3(0, -0.01, 0), Vector3.ZERO, m)
			st.scale = Vector3(1.0, 0.5, 0.85)
			for k in 3:
				var bs := Vector3(0.3 * (float(k) - 1.0), float(k) * 2.1, 0.15 * float(k))
				var hl := 0.1 - float(k) * 0.02
				var cmi := _mi(cyl(0.0, 0.018, hl, 6), cm, Vector3(0, 0, 0), bs, m)
				cmi.position = cmi.basis * Vector3(0, hl * 0.5, 0) + Vector3(0, 0.005, 0)
		"glow_mushroom":
			var gmi := MeshInstance3D.new()
			gmi.mesh = Caves.collect_mesh()
			gmi.scale = Vector3.ONE * 0.75
			gmi.position = Vector3(0, -0.05, 0)
			m.add_child(gmi)
		"cave_fish":
			# белая слепая рыба: вытянутое тело, прозрачные плавники, без глаз
			var fm := Tex.color_mat(Color(0.95, 0.92, 0.9), {"roughness": 0.3})
			var fin := Tex.color_mat(Color(0.95, 0.85, 0.85), {"roughness": 0.4, "double": true})
			var fb := Node3D.new()
			fb.rotation = Vector3(0, 0.6, 0.3)
			m.add_child(fb)
			var body := _mi(sphere(0.03, 12, 7), fm, Vector3.ZERO, Vector3.ZERO, fb)
			body.scale = Vector3(0.75, 0.9, 2.6)
			_mi(box(Vector3(0.002, 0.04, 0.035)), fin, Vector3(0, 0, -0.085), Vector3(PI / 4.0, 0, 0), fb)
			_mi(box(Vector3(0.002, 0.018, 0.04)), fin, Vector3(0, 0.028, 0.0), Vector3.ZERO, fb)
			_mi(sphere(0.012, 8, 5), Tex.color_mat(Color(0.95, 0.75, 0.75)), Vector3(0, -0.004, 0.072), Vector3.ZERO, fb)
		"lens":
			# двояковыпуклая линза в латунном ободке
			var lg := Tex.color_mat(Color(0.8, 0.95, 1.0), {"roughness": 0.03, "metallic": 0.25})
			var lb := Node3D.new()
			lb.rotation = Vector3(-1.1, 0.3, 0)
			m.add_child(lb)
			var lz := _mi(sphere(0.04, 16, 8), lg, Vector3.ZERO, Vector3.ZERO, lb)
			lz.scale = Vector3(1.0, 0.22, 1.0)
			var rim := TorusMesh.new()
			rim.inner_radius = 0.038
			rim.outer_radius = 0.045
			rim.rings = 24
			_mi(rim, Tex.color_mat(Color(0.8, 0.62, 0.3), {"metallic": 0.6, "roughness": 0.35}), Vector3.ZERO, Vector3.ZERO, lb)
		# 0.35: редкие находки пещер
		"fossil":
			# плитка песчаника с отпечатком спиральной раковины
			var fst := _mi(box(Vector3(0.11, 0.022, 0.085)), Tex.mat("rock", Color(0.86, 0.8, 0.68), false, 2.0), Vector3.ZERO, Vector3(0, 0, 0.05), m)
			fst.scale = Vector3.ONE
			var shm := Tex.color_mat(Color(0.55, 0.45, 0.34), {"roughness": 0.8})
			for i in 9:
				var fa := float(i) * 0.75
				var fr := 0.006 + float(i) * 0.0038
				_mi(sphere(0.006 + float(i) * 0.0009, 6, 4), shm, Vector3(cos(fa) * fr, 0.012, sin(fa) * fr), Vector3.ZERO, m)
			var rib := TorusMesh.new()
			rib.inner_radius = 0.03
			rib.outer_radius = 0.036
			rib.rings = 20
			rib.ring_segments = 4
			_mi(rib, shm, Vector3(0, 0.011, 0), Vector3.ZERO, m)
		"metal_nugget":
			# бесформенный блестящий самородок
			var nm := Tex.color_mat(Color(0.82, 0.7, 0.58), {"metallic": 0.75, "roughness": 0.3})
			var nb := _mi(deformed(sphere(0.035, 12, 8), 0.35, 71, Vector3(1.2, 0.75, 1.0)), nm, Vector3.ZERO, Vector3(0.3, 0.5, 0), m)
			nb.scale = Vector3.ONE
			_mi(deformed(sphere(0.018, 8, 6), 0.3, 72, Vector3.ONE), nm, Vector3(0.03, 0.01, 0.012), Vector3.ZERO, m)
		"ancient_idol":
			# сидящая фигурка из чёрного камня: большая голова, золотые глаза и узор
			var ib := Tex.color_mat(Color(0.12, 0.11, 0.11), {"roughness": 0.45, "metallic": 0.15})
			var ig := Tex.color_mat(Color(0.95, 0.72, 0.25), {"metallic": 0.8, "roughness": 0.3, "emission": Color(0.9, 0.6, 0.15), "emission_energy": 0.8})
			_mi(cyl(0.03, 0.036, 0.018, 10), ib, Vector3(0, -0.04, 0), Vector3.ZERO, m)
			var tb := _mi(sphere(0.03, 12, 8), ib, Vector3(0, -0.012, 0), Vector3.ZERO, m)
			tb.scale = Vector3(1.0, 1.15, 0.85)
			_mi(sphere(0.026, 12, 8), ib, Vector3(0, 0.038, 0), Vector3.ZERO, m)
			for sx in [-1.0, 1.0]:
				_mi(sphere(0.0055, 8, 6), ig, Vector3(sx * 0.01, 0.042, 0.022), Vector3.ZERO, m)
				_mi(cyl(0.006, 0.007, 0.032, 6), ib, Vector3(sx * 0.024, -0.012, 0.012), Vector3(0.9, 0, sx * 0.3), m)
			_mi(box(Vector3(0.04, 0.003, 0.003)), ig, Vector3(0, 0.0, 0.026), Vector3.ZERO, m)
			_mi(box(Vector3(0.03, 0.003, 0.003)), ig, Vector3(0, -0.018, 0.025), Vector3.ZERO, m)
		# 0.31: подводный мир
		"pearl":
			# жемчужина в половинке раковины, как на иконке
			var sh := Tex.color_mat(Color(0.9, 0.86, 0.8), {"roughness": 0.45})
			var nac := Tex.color_mat(Color(0.88, 0.86, 0.95), {"roughness": 0.12, "metallic": 0.35})
			var shell := _mi(sphere(0.055, 14, 7), sh, Vector3(0, 0.0, 0), Vector3.ZERO, m)
			shell.scale = Vector3(1.0, 0.3, 0.9)
			var inner := _mi(sphere(0.048, 14, 7), nac, Vector3(0, 0.008, 0), Vector3.ZERO, m)
			inner.scale = Vector3(1.0, 0.18, 0.88)
			for i in 7:
				var ra := -0.9 + i * 0.3
				_mi(box(Vector3(0.004, 0.006, 0.05)), Tex.color_mat(Color(0.75, 0.7, 0.64)), Vector3(sin(ra) * 0.026, 0.006, cos(ra) * 0.026 - 0.004), Vector3(0, ra, 0), m)
			_mi(sphere(0.022, 14, 10), Tex.color_mat(Color(1.0, 0.98, 0.96), {"roughness": 0.06, "metallic": 0.25}), Vector3(0, 0.026, 0.004), Vector3.ZERO, m)
		"pearl_necklace":
			# жемчуг на бечёвке кольцом, внизу — подвеска из красного коралла
			var pm := Tex.color_mat(Color(1.0, 0.97, 0.94), {"roughness": 0.08, "metallic": 0.25})
			var twine := Tex.color_mat(Color(0.6, 0.45, 0.3))
			var cr := Tex.color_mat(Color(0.92, 0.3, 0.24), {"roughness": 0.55})
			var tr := TorusMesh.new()
			tr.inner_radius = 0.052
			tr.outer_radius = 0.055
			tr.rings = 24
			tr.ring_segments = 4
			_mi(tr, twine, Vector3(0, 0.0, 0), Vector3.ZERO, m)
			for i in 18:
				var a := i * TAU / 18.0
				_mi(sphere(0.008, 8, 6), pm, Vector3(cos(a) * 0.0535, 0.0, sin(a) * 0.0535), Vector3.ZERO, m)
			_mi(cyl(0.004, 0.006, 0.03, 5), cr, Vector3(0, -0.004, 0.068), Vector3(PI / 2.0, 0, 0), m)
			_mi(cyl(0.003, 0.004, 0.018, 5), cr, Vector3(0.008, -0.004, 0.074), Vector3(PI / 2.0, 0, 0.7), m)
			_mi(cyl(0.003, 0.004, 0.018, 5), cr, Vector3(-0.008, -0.004, 0.074), Vector3(PI / 2.0, 0, -0.7), m)
		"coral":
			# ветка красного коралла
			var cm := Tex.color_mat(Color(0.95, 0.34, 0.26), {"roughness": 0.6})
			_mi(cyl(0.008, 0.012, 0.09, 6), cm, Vector3(0, 0.0, 0), Vector3.ZERO, m)
			for i in 5:
				var ba := i * TAU / 5.0 + 0.3
				var bas := Basis(Vector3.UP, ba) * Basis(Vector3.RIGHT, 0.65)
				var bp := Vector3(0, 0.035, 0) + bas * Vector3(0, 0.03, 0)
				_mi(cyl(0.004, 0.007, 0.06, 5), cm, bp, bas.get_euler(), m)
				_mi(sphere(0.007, 6, 4), cm, Vector3(0, 0.035, 0) + bas * Vector3(0, 0.06, 0), Vector3.ZERO, m)
		"seaweed":
			# пучок ламинарии, перехваченный травинкой
			var g1 := Tex.color_mat(Color(0.33, 0.48, 0.18), {"roughness": 0.6, "double": true})
			var g2 := Tex.color_mat(Color(0.42, 0.4, 0.15), {"roughness": 0.6, "double": true})
			for i in 7:
				var a2 := (i - 3) * 0.16
				var b2 := Basis(Vector3.FORWARD, a2) * Basis(Vector3.UP, i * 0.7)
				_mi(box(Vector3(0.022, 0.15, 0.003)), g1 if i % 2 else g2, b2 * Vector3(0, -0.05, 0), b2.get_euler(), m)
			_mi(cyl(0.017, 0.017, 0.012, 10), Tex.color_mat(Color(0.25, 0.32, 0.12)), Vector3(0, 0.025, 0), Vector3.ZERO, m)
		"diving_mask":
			# маска: латунная оправа, стекло, ремешок, трубка сбоку
			var brass := Tex.color_mat(Color(0.7, 0.55, 0.3), {"metallic": 0.6, "roughness": 0.35})
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.7, 0.9, 0.95, 0.45)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.05
			var strap := Tex.mat("leather", Color(0.55, 0.4, 0.3), false, 4.0)
			var rim := TorusMesh.new()
			rim.inner_radius = 0.042
			rim.outer_radius = 0.052
			rim.rings = 20
			rim.ring_segments = 8
			var face := Node3D.new()
			face.rotation = Vector3(-0.25, 0.3, 0)
			m.add_child(face)
			_mi(rim, brass, Vector3(0, 0.02, 0), Vector3(PI / 2.0, 0, 0), face)
			_mi(cyl(0.044, 0.044, 0.004, 18), glass, Vector3(0, 0.02, 0), Vector3(PI / 2.0, 0, 0), face)
			_mi(cyl(0.05, 0.052, 0.03, 18), Tex.color_mat(Color(0.12, 0.12, 0.12), {"roughness": 0.7}), Vector3(0, 0.02, 0.018), Vector3(PI / 2.0, 0, 0), face)
			for i in 8:
				var ra2 := i * TAU / 8.0
				_mi(sphere(0.004, 5, 3), brass, Vector3(cos(ra2) * 0.047, 0.02 + sin(ra2) * 0.047, -0.004), Vector3.ZERO, face)
			for sx: float in [-1.0, 1.0]:
				_mi(box(Vector3(0.04, 0.016, 0.004)), strap, Vector3(sx * 0.07, 0.02, 0.02), Vector3(0, -sx * 0.6, 0), face)
			_mi(cyl(0.007, 0.007, 0.13, 8), Tex.color_mat(Color(0.95, 0.75, 0.15), {"roughness": 0.4}), Vector3(0.06, 0.07, 0.02), Vector3.ZERO, face)
			_mi(cyl(0.007, 0.007, 0.03, 8), Tex.color_mat(Color(0.12, 0.12, 0.12)), Vector3(0.05, 0.0, 0.02), Vector3(0, 0, 0.9), face)
		"flippers":
			# пара ласт: кожаная калоша, лопасть на деревянных рёбрах
			var lth := Tex.mat("leather", Color(0.42, 0.3, 0.22), false, 4.0, {"roughness": 0.8})
			var blade := Tex.mat("leather", Color(0.3, 0.22, 0.16), false, 4.0, {"roughness": 0.7, "double": true})
			var rib := Tex.tint("wood", Color(0.6, 0.45, 0.28), 4.0)
			for sx2: float in [-0.04, 0.04]:
				var fp := Node3D.new()
				fp.position = Vector3(sx2, sx2 * 0.3, 0)
				fp.rotation = Vector3(0, sx2 * 2.0, 0)
				m.add_child(fp)
				var shoe := _mi(sphere(0.035, 10, 6), lth, Vector3(0, 0.012, 0.03), Vector3.ZERO, fp)
				shoe.scale = Vector3(0.9, 0.55, 1.6)
				_mi(box(Vector3(0.07, 0.005, 0.12)), blade, Vector3(0, 0.004, -0.06), Vector3(0.05, 0, 0), fp)
				for k in 3:
					_mi(box(Vector3(0.005, 0.008, 0.12)), rib, Vector3(-0.028 + k * 0.028, 0.008, -0.06), Vector3(0.05, 0, 0), fp)
				_mi(box(Vector3(0.06, 0.012, 0.012)), Tex.color_mat(Color(0.7, 0.6, 0.42)), Vector3(0, 0.03, 0.065), Vector3.ZERO, fp)
		"att_silencer", "att_laser", "att_flashlight", "att_holo", "att_extmag":
			var an := attachment(id)
			an.scale = Vector3.ONE * 1.6
			an.position = Vector3(0, 0.02 if id == "att_holo" else 0.06, 0.02)
			an.rotation = Vector3(0.25, 0.5, 0)
			m.add_child(an)
		_:
			var fm := Farm.held_model(id)
			if fm != null:
				m.add_child(fm)
			elif it.has("deploy"):
				var dm := Deploy.model(String(it["deploy"]))
				# светильник — вещь небольшая, в руке почти в натуральную величину; печь и верстак — уменьшенные
				# 0.30: крупное (машина, лодка, качалка) — масштаб по наибольшему размеру, чтобы в руке было не больше ~0.32 м
				var dsz: Vector3 = Deploy.SIZES.get(String(it["deploy"]), Vector3.ONE)
				dm.scale = Vector3.ONE * (0.6 if id == "wall_lamp" else (0.5 if id == "crystal_lamp" else minf(0.16, 0.32 / maxf(0.1, maxf(dsz.x, maxf(dsz.y, dsz.z))))))
				dm.position = Vector3(0, 0.08, -0.06) if id == "wall_lamp" else Vector3(0, -0.03, 0)
				m.add_child(dm)
			else:
				# запасной вид — безликая коробка (проверяется тестом 0.30: ни у одного предмета её быть не должно)
				_mi(box(Vector3(0.08, 0.06, 0.08)), Tex.color_mat(Color(0.7, 0.62, 0.5)), Vector3.ZERO, Vector3(0.3, 0.4, 0), m)
				g.set_meta("fallback", true)
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g

## Ящики/бочки/сумки. Возвращает Node3D (основание в y=0)
## Контейнеры с лутом. Ценность растёт: бочка < ящик < сундук < военный ящик — и выглядят они по-разному,
## чтобы ценный сундук было видно издалека. Детали каждого сливаются в один меш (Models.merge).
## variant — вид бочки: 0 — деревянная, 1 — ржавая железная
static func crate(kind: String, variant: int = 0) -> Node3D:
	var g := Node3D.new()
	var parts: Array = []
	var iron := Tex.color_mat(Color(0.19, 0.19, 0.2), {"metallic": 0.6, "roughness": 0.45})
	var bx := func(size: Vector3, pos: Vector3, m: Material, rot: Vector3) -> void:
		parts.append([box(size), Transform3D(Basis.from_euler(rot), pos), m])
	var cy := func(rt: float, rb: float, h: float, pos: Vector3, m: Material, rot: Vector3, seg: int) -> void:
		parts.append([cyl(rt, rb, h, seg), Transform3D(Basis.from_euler(rot), pos), m])
	match kind:
		"barrel":
			if variant == 0:
				# деревянная бочка: пузатые клёпки (каждая — две доски с изломом посередине), железные обручи
				var st1 := Tex.mat("planks", Color(0.95, 0.74, 0.5), true, 1.4)
				var st2 := Tex.mat("planks", Color(0.82, 0.62, 0.42), true, 1.4)
				var hoop := Tex.mat("rust", Color(0.55, 0.45, 0.4), true, 1.0, {"metallic": 0.4, "roughness": 0.6})
				var n := 14
				var r0 := 0.3
				var r1 := 0.36
				var hh := 0.475
				var ln := sqrt((r1 - r0) * (r1 - r0) + hh * hh)
				var a := atan2(r1 - r0, hh)
				var w := TAU * r1 / float(n) + 0.01
				for i in n:
					var th := TAU * float(i) / float(n)
					var m: Material = st1 if i % 2 == 0 else st2
					var rad := Vector3(sin(th), 0, cos(th)) * ((r0 + r1) * 0.5)
					parts.append([box(Vector3(w, ln, 0.05)), Transform3D(Basis(Vector3.UP, th) * Basis(Vector3.RIGHT, a), rad + Vector3(0, hh * 0.5, 0)), m])
					parts.append([box(Vector3(w, ln, 0.05)), Transform3D(Basis(Vector3.UP, th) * Basis(Vector3.RIGHT, -a), rad + Vector3(0, hh * 1.5, 0)), m])
				for y in [0.09, 0.86]:
					cy.call(0.322, 0.322, 0.05, Vector3(0, y, 0), hoop, Vector3.ZERO, 16)
				for y in [0.33, 0.62]:
					cy.call(0.357, 0.357, 0.05, Vector3(0, y, 0), hoop, Vector3.ZERO, 16)
				cy.call(0.29, 0.29, 0.03, Vector3(0, 0.915, 0), Tex.mat("planks", Color(0.6, 0.45, 0.3), true, 1.4), Vector3.ZERO, 16)
				cy.call(0.29, 0.29, 0.03, Vector3(0, 0.03, 0), Tex.mat("planks", Color(0.6, 0.45, 0.3), true, 1.4), Vector3.ZERO, 16)
			else:
				# ржавая железная бочка: облезлая краска, рёбра жёсткости, закраина и пробка
				var paint := Tex.mat("rust", Color(0.95, 0.62, 0.5), true, 1.0, {"metallic": 0.3, "roughness": 0.7})
				var rim := Tex.mat("rust", Color(0.6, 0.5, 0.45), true, 1.0, {"metallic": 0.4, "roughness": 0.6})
				cy.call(0.34, 0.34, 0.9, Vector3(0, 0.475, 0), paint, Vector3.ZERO, 16)
				for y in [0.04, 0.33, 0.62, 0.91]:
					cy.call(0.352, 0.352, 0.045, Vector3(0, y, 0), rim, Vector3.ZERO, 16)
				cy.call(0.05, 0.05, 0.03, Vector3(0.18, 0.935, 0.05), iron, Vector3.ZERO, 8)
		"military":
			# военный ящик: оливковый, на полозьях, рёбра, защёлки, ручки, жёлтая полоса (на текстуре)
			var olive := Tex.color_mat(Color(0.2, 0.25, 0.13), {"roughness": 0.75})
			var steel := Tex.color_mat(Color(0.55, 0.57, 0.6), {"metallic": 0.7, "roughness": 0.35})
			parts.append([box(Vector3(1.2, 0.5, 0.6)), Transform3D(Basis.IDENTITY, Vector3(0, 0.29, 0)), Tex.mat("military", Color.WHITE, false, 1.0)])
			bx.call(Vector3(1.23, 0.09, 0.63), Vector3(0, 0.575, 0), olive, Vector3.ZERO)
			bx.call(Vector3(1.22, 0.035, 0.62), Vector3(0, 0.505, 0), Tex.color_mat(Color(0.1, 0.12, 0.07)), Vector3.ZERO)
			for x in [-0.53, 0.53]:
				bx.call(Vector3(0.07, 0.5, 0.63), Vector3(x, 0.29, 0), olive, Vector3.ZERO)
			for z in [-0.2, 0.2]:
				bx.call(Vector3(1.12, 0.05, 0.09), Vector3(0, 0.025, z), Tex.color_mat(Color(0.12, 0.12, 0.1)), Vector3.ZERO)
			for x in [-0.3, 0.3]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.08, 0.13, 0.025), Vector3(x, 0.5, sz * 0.318), steel, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				bx.call(Vector3(0.03, 0.05, 0.24), Vector3(sx * 0.63, 0.38, 0), steel, Vector3.ZERO)
				bx.call(Vector3(0.03, 0.12, 0.03), Vector3(sx * 0.62, 0.38, 0.1), steel, Vector3.ZERO)
				bx.call(Vector3(0.03, 0.12, 0.03), Vector3(sx * 0.62, 0.38, -0.1), steel, Vector3.ZERO)
		"chest":
			# сундук: тёмное дерево, полукруглая крышка, железные полосы и уголки, золотой замок
			var wood := Tex.mat("planks", Color(0.78, 0.5, 0.32), true, 1.3)
			var gold := Tex.color_mat(Color(0.95, 0.72, 0.25), {"metallic": 0.85, "roughness": 0.3})
			bx.call(Vector3(1.0, 0.48, 0.62), Vector3(0, 0.24, 0), wood, Vector3.ZERO)
			cy.call(0.31, 0.31, 1.0, Vector3(0, 0.48, 0), wood, Vector3(0, 0, PI / 2.0), 18)
			bx.call(Vector3(1.03, 0.05, 0.65), Vector3(0, 0.47, 0), iron, Vector3.ZERO)
			bx.call(Vector3(1.03, 0.05, 0.65), Vector3(0, 0.025, 0), iron, Vector3.ZERO)
			for x in [-0.4, 0.0, 0.4]:
				if x != 0.0:
					bx.call(Vector3(0.07, 0.48, 0.645), Vector3(x, 0.24, 0), iron, Vector3.ZERO)
				cy.call(0.322, 0.322, 0.07, Vector3(x, 0.48, 0), iron, Vector3(0, 0, PI / 2.0), 18)
			for sx in [-1.0, 1.0]:
				cy.call(0.318, 0.318, 0.02, Vector3(sx * 0.505, 0.48, 0), iron, Vector3(0, 0, PI / 2.0), 18)
				bx.call(Vector3(0.03, 0.05, 0.2), Vector3(sx * 0.53, 0.3, 0), iron, Vector3.ZERO)
			bx.call(Vector3(0.15, 0.18, 0.03), Vector3(0, 0.43, 0.322), gold, Vector3.ZERO)
			bx.call(Vector3(0.025, 0.05, 0.01), Vector3(0, 0.41, 0.338), Tex.color_mat(Color(0.05, 0.04, 0.03)), Vector3.ZERO)
		"case_green", "case_blue", "case_red":
			# кейс с ключ-картой: алюминиевый чемоданчик, полоса цвета карты, замки и ручка
			var cc: Color = {"case_green": Color(0.25, 0.75, 0.35), "case_blue": Color(0.28, 0.48, 0.95), "case_red": Color(0.9, 0.22, 0.18)}[kind]
			var alu := Tex.mat("metal", Color(0.86, 0.87, 0.9), true, 1.2, {"metallic": 0.7, "roughness": 0.3})
			var rim := Tex.color_mat(Color(0.3, 0.31, 0.33), {"metallic": 0.6, "roughness": 0.4})
			var band := Tex.color_mat(cc, {"roughness": 0.4, "emission": cc, "emission_energy": 0.25})
			bx.call(Vector3(0.72, 0.1, 0.5), Vector3(0, 0.07, 0), alu, Vector3.ZERO)
			bx.call(Vector3(0.72, 0.1, 0.5), Vector3(0, 0.185, 0), alu, Vector3.ZERO)
			bx.call(Vector3(0.735, 0.022, 0.515), Vector3(0, 0.128, 0), rim, Vector3.ZERO)
			bx.call(Vector3(0.735, 0.02, 0.515), Vector3(0, 0.02, 0), rim, Vector3.ZERO)
			for x in [-0.2, 0.0, 0.2]:
				bx.call(Vector3(0.03, 0.008, 0.5), Vector3(x, 0.239, 0), rim, Vector3.ZERO)
			bx.call(Vector3(0.72, 0.03, 0.505), Vector3(0, 0.185, 0), band, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				bx.call(Vector3(0.05, 0.045, 0.02), Vector3(sx * 0.2, 0.13, 0.26), rim, Vector3.ZERO)
				bx.call(Vector3(0.02, 0.05, 0.03), Vector3(sx * 0.07, 0.13, 0.265), rim, Vector3.ZERO)
			bx.call(Vector3(0.12, 0.022, 0.03), Vector3(0, 0.175, 0.29), Tex.color_mat(Color(0.08, 0.08, 0.09)), Vector3.ZERO)
		"elite":
			# запертый ящик: чёрный, красные полосы, стальные уголки, кодовый замок с огоньком
			var blk := Tex.mat("metal", Color(0.16, 0.16, 0.17), true, 1.0, {"metallic": 0.45, "roughness": 0.55})
			var red := Tex.color_mat(Color(0.8, 0.1, 0.08), {"roughness": 0.5})
			var stl := Tex.color_mat(Color(0.6, 0.62, 0.65), {"metallic": 0.75, "roughness": 0.3})
			bx.call(Vector3(1.1, 0.56, 0.66), Vector3(0, 0.3, 0), blk, Vector3.ZERO)
			bx.call(Vector3(1.13, 0.08, 0.69), Vector3(0, 0.6, 0), blk, Vector3.ZERO)
			bx.call(Vector3(1.12, 0.03, 0.68), Vector3(0, 0.54, 0), Tex.color_mat(Color(0.05, 0.05, 0.05)), Vector3.ZERO)
			for x in [-0.3, 0.3]:
				bx.call(Vector3(0.09, 0.561, 0.665), Vector3(x, 0.3, 0), red, Vector3.ZERO)
				bx.call(Vector3(0.09, 0.081, 0.695), Vector3(x, 0.6, 0), red, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.07, 0.66, 0.07), Vector3(sx * 0.53, 0.33, sz * 0.31), stl, Vector3.ZERO)
				bx.call(Vector3(0.03, 0.05, 0.26), Vector3(sx * 0.57, 0.4, 0), stl, Vector3.ZERO)
			for z in [-0.22, 0.22]:
				bx.call(Vector3(1.0, 0.05, 0.08), Vector3(0, 0.025, z), Tex.color_mat(Color(0.08, 0.08, 0.08)), Vector3.ZERO)
			bx.call(Vector3(0.18, 0.14, 0.03), Vector3(0, 0.42, 0.34), stl, Vector3.ZERO)
			bx.call(Vector3(0.12, 0.06, 0.012), Vector3(0, 0.44, 0.357), Tex.color_mat(Color(0.05, 0.05, 0.06)), Vector3.ZERO)
			bx.call(Vector3(0.025, 0.025, 0.012), Vector3(0.05, 0.38, 0.357), Tex.color_mat(Color(1.0, 0.15, 0.1), {"emission": Color(1.0, 0.1, 0.05), "emission_energy": 2.0}), Vector3.ZERO)
		"airdrop":
			# сброшенный груз: синий армейский ящик с белыми полосами, рёбра жёсткости, маячок и дымовая шашка
			var blue := Tex.mat("metal", Color(0.22, 0.34, 0.55), true, 1.0, {"metallic": 0.35, "roughness": 0.55})
			var wht := Tex.color_mat(Color(0.92, 0.92, 0.88), {"roughness": 0.6})
			var rib := Tex.color_mat(Color(0.15, 0.2, 0.3), {"metallic": 0.5, "roughness": 0.45})
			bx.call(Vector3(1.3, 0.82, 0.9), Vector3(0, 0.45, 0), blue, Vector3.ZERO)
			bx.call(Vector3(1.34, 0.06, 0.94), Vector3(0, 0.88, 0), rib, Vector3.ZERO)
			bx.call(Vector3(1.34, 0.06, 0.94), Vector3(0, 0.06, 0), rib, Vector3.ZERO)
			for x in [-0.42, 0.42]:
				bx.call(Vector3(0.12, 0.83, 0.91), Vector3(x, 0.45, 0), wht, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.07, 0.9, 0.07), Vector3(sx * 0.64, 0.45, sz * 0.44), rib, Vector3.ZERO)
			bx.call(Vector3(0.3, 0.2, 0.02), Vector3(0, 0.55, 0.46), wht, Vector3.ZERO)
			cy.call(0.07, 0.07, 0.12, Vector3(0.45, 0.97, 0.25), rib, Vector3.ZERO, 8)
			cy.call(0.05, 0.06, 0.1, Vector3(0.45, 1.08, 0.25), Tex.color_mat(Color(1.0, 0.45, 0.1), {"emission": Color(1.0, 0.4, 0.05), "emission_energy": 3.0}), Vector3.ZERO, 8)
			cy.call(0.06, 0.06, 0.22, Vector3(-0.4, 1.02, -0.2), Tex.color_mat(Color(0.75, 0.15, 0.1)), Vector3.ZERO, 8)
		"coconuts":
			# кокосы, упавшие с пальмы: волокнистая скорлупа с тремя «глазками»
			var husk := Tex.mat("bark", Color(0.52, 0.36, 0.2), false, 2.0)
			var eye := Tex.color_mat(Color(0.15, 0.08, 0.04))
			for cp in [Vector3(0, 0.13, 0), Vector3(0.26, 0.12, 0.08), Vector3(-0.12, 0.12, 0.24), Vector3(0.1, 0.33, 0.1)]:
				parts.append([sphere(0.14, 10, 7), Transform3D(Basis.from_euler(Vector3(cp.x * 3.0, cp.z * 5.0, 0.3)).scaled(Vector3(1.0, 1.12, 1.0)), cp), husk])
				for k in 3:
					var a := k * TAU / 3.0
					parts.append([sphere(0.02, 5, 3), Transform3D(Basis.IDENTITY, cp + Vector3(cos(a) * 0.035, 0.14, sin(a) * 0.035)), eye])
		"bag":
			var b := _mi(sphere(0.3, 8, 6), Tex.mat("canvas", Color(0.7, 0.6, 0.4), false, 1.0), Vector3(0, 0.2, 0), Vector3.ZERO, g)
			b.scale = Vector3(1, 0.7, 1)
			_mi(cyl(0.06, 0.1, 0.15, 6), Tex.mat("canvas", Color(0.7, 0.6, 0.4), false, 1.0), Vector3(0, 0.42, 0), Vector3.ZERO, g)
		_:
			# ящик: светлые доски, тёмные рёбра по углам, обвязка сверху и снизу, диагональные распорки
			var body := Tex.mat("planks", Color(1.0, 0.85, 0.62), true, 1.6)
			var batten := Tex.mat("planks", Color(0.6, 0.43, 0.28), true, 1.6)
			bx.call(Vector3(0.96, 0.68, 0.66), Vector3(0, 0.36, 0), body, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.08, 0.72, 0.08), Vector3(sx * 0.46, 0.36, sz * 0.31), batten, Vector3.ZERO)
			for y in [0.04, 0.68]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.96, 0.07, 0.04), Vector3(0, y, sz * 0.34), batten, Vector3.ZERO)
				for sx in [-1.0, 1.0]:
					bx.call(Vector3(0.04, 0.07, 0.7), Vector3(sx * 0.49, y, 0), batten, Vector3.ZERO)
			var da := atan2(0.56, 0.84)
			for sz in [-1.0, 1.0]:
				bx.call(Vector3(1.0, 0.07, 0.03), Vector3(0, 0.36, sz * 0.345), batten, Vector3(0, 0, da * sz))
			for sx in [-1.0, 1.0]:
				bx.call(Vector3(0.03, 0.07, 0.76), Vector3(sx * 0.495, 0.36, 0), batten, Vector3(PI / 4.0 * sx, 0, 0))
	if not parts.is_empty():
		var mi := MeshInstance3D.new()
		mi.mesh = merge(parts)
		g.add_child(mi)
	return g

## Слияние примитивов в один ArrayMesh с несколькими поверхностями. parts: [[mesh, Transform3D, material], ...]
static func merge(parts: Array) -> ArrayMesh:
	var by_mat := {}
	var mats := []
	for p in parts:
		var m: Material = p[2]
		if not by_mat.has(m):
			by_mat[m] = []
			mats.append(m)
		by_mat[m].append(p)
	var out := ArrayMesh.new()
	for m in mats:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in by_mat[m]:
			var mesh: Mesh = p[0]
			st.append_from(mesh, int(p[4]) if p.size() > 4 else 0, p[1])
		st.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, m)
	return out

## Меш с искажёнными вершинами (для камней и крон)
static func deformed(mesh: PrimitiveMesh, amount: float, seed_v: int, squash: Vector3 = Vector3.ONE) -> ArrayMesh:
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 1.4
	for i in verts.size():
		var v := verts[i]
		var k := 1.0 + noise.get_noise_3dv(v * 1.0) * amount
		verts[i] = Vector3(v.x * k * squash.x, v.y * k * squash.y, v.z * k * squash.z)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.generate_normals()
	var out := st.commit()
	return out
