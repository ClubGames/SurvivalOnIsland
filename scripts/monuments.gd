class_name Monuments
extends RefCounted
## Сборка монументов из примитивов. Меши каждого монумента сливаются в один ArrayMesh (мало draw calls).

var world  # World
var mon: Dictionary
var root: Node3D
var body: StaticBody3D
var parts: Array = []        # [mesh, Transform3D, material]
var xf_stack: Array[Transform3D] = []
var xf := Transform3D.IDENTITY

static var _box_cache := {}
static var _cyl_cache := {}

static func M(name: String) -> Material:
	match name:
		"planks": return Tex.mat("planks", Color.WHITE, true, 0.5)
		"rust": return Tex.mat("rust", Color.WHITE, true, 0.35, {"metallic": 0.35, "roughness": 0.75})
		"hull": return Tex.mat("rust", Color(0.75, 0.42, 0.36), true, 0.3, {"metallic": 0.3, "roughness": 0.8})
		"concrete": return Tex.mat("concrete", Color.WHITE, true, 0.25)
		"brick": return Tex.mat("brick", Color.WHITE, true, 0.4)
		"thatch": return Tex.mat("thatch", Color.WHITE, true, 0.5)
		"canvas": return Tex.mat("canvas", Color.WHITE, true, 0.5, {"double": true})
		"metal": return Tex.mat("metal", Color.WHITE, true, 0.5, {"metallic": 0.5, "roughness": 0.5})
		"logs": return Tex.mat("logwall", Color.WHITE, true, 0.25)
		"sandbag": return Tex.mat("sandbag", Color.WHITE, true, 0.6)
		"dark": return Tex.color_mat(Color(0.1, 0.1, 0.1))
		"white": return Tex.mat("concrete", Color(0.95, 0.95, 0.95), true, 0.3)
		"red": return Tex.mat("concrete", Color(0.72, 0.13, 0.13), true, 0.3)
		"stone": return Tex.mat("rock", Color(0.6, 0.6, 0.58), true, 0.6)
		"bark": return Tex.mat("bark", Color.WHITE, true, 0.6)
	return Tex.color_mat(Color.MAGENTA)

static func tinted(tex: String, c: Color, extra: Dictionary = {}) -> Material:
	return Tex.mat(tex, c, true, 0.4, extra)

func _init(w, m: Dictionary) -> void:
	world = w
	mon = m
	root = Node3D.new()
	root.name = "Mon_" + String(m["type"])
	root.position = Vector3(m["x"], m["baseY"], m["z"])
	root.rotation.y = m["rot"]
	world.root.add_child(root)
	body = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)

func finish() -> void:
	if parts.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = Models.merge(parts)
	root.add_child(mi)
	parts.clear()

# ---------- трансформации ----------
func push(pos: Vector3, ry: float, rz: float = 0.0, rx: float = 0.0) -> void:
	xf_stack.append(xf)
	xf = xf * Transform3D(Basis.from_euler(Vector3(rx, ry, rz)), pos)

func pop() -> void:
	xf = xf_stack.pop_back()

func wpos(lx: float, ly: float, lz: float) -> Vector3:
	return root.transform * Vector3(lx, ly, lz)

# ---------- примитивы ----------
static func box_mesh(size: Vector3) -> BoxMesh:
	var k := str(size)
	if not _box_cache.has(k):
		_box_cache[k] = Models.box(size)
	return _box_cache[k]

func box(w: float, hh: float, d: float, lx: float, ly: float, lz: float, m: Material, o: Dictionary = {}) -> void:
	var rot := Vector3(o.get("rx", 0.0), o.get("ry", 0.0), o.get("rz", 0.0))
	var t := xf * Transform3D(Basis.from_euler(rot), Vector3(lx, ly + hh / 2.0, lz))
	parts.append([box_mesh(Vector3(w, hh, d)), t, m])
	var collide: bool = o.get("collide", (rot.x == 0.0 and rot.z == 0.0) or o.get("force_collide", false))
	if collide:
		_box_shape(Vector3(w, hh, d), t)

func _box_shape(size: Vector3, t: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = t
	body.add_child(cs)

func collider_box(size: Vector3, center: Vector3, ry: float = 0.0) -> void:
	_box_shape(size, xf * Transform3D(Basis.from_euler(Vector3(0, ry, 0)), center))

func cyl(rt: float, rb: float, hh: float, lx: float, ly: float, lz: float, m: Material, o: Dictionary = {}) -> void:
	var seg: int = o.get("seg", 12)
	var k := "%s|%s|%s|%s" % [rt, rb, hh, seg]
	if not _cyl_cache.has(k):
		_cyl_cache[k] = Models.cyl(rt, rb, hh, seg)
	var rot := Vector3(o.get("rx", 0.0), o.get("ry", 0.0), o.get("rz", 0.0))
	var t := xf * Transform3D(Basis.from_euler(rot), Vector3(lx, ly + hh / 2.0, lz))
	if o.has("center"):
		t = xf * Transform3D(Basis.from_euler(rot), o["center"])
	parts.append([_cyl_cache[k], t, m])
	var collide: bool = o.get("collide", rot.x == 0.0 and rot.z == 0.0)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = maxf(rt, rb)
		sh.height = hh
		cs.shape = sh
		cs.transform = t
		body.add_child(cs)

func mesh_part(mesh: Mesh, t: Transform3D, m: Material) -> void:
	parts.append([mesh, xf * t, m])

## Стена вдоль X длиной L с проёмом посередине
func wall_x(L: float, hh: float, t: float, lx: float, ly: float, lz: float, m: Material, gap: float = 0.0, gap_h: float = 2.3) -> void:
	if gap <= 0.0:
		box(L, hh, t, lx, ly, lz, m)
		return
	var side := (L - gap) / 2.0
	box(side, hh, t, lx - gap / 2.0 - side / 2.0, ly, lz, m)
	box(side, hh, t, lx + gap / 2.0 + side / 2.0, ly, lz, m)
	if hh > gap_h:
		box(gap, hh - gap_h, t, lx, ly + gap_h, lz, m)

func wall_z(L: float, hh: float, t: float, lx: float, ly: float, lz: float, m: Material, gap: float = 0.0, gap_h: float = 2.3) -> void:
	if gap <= 0.0:
		box(t, hh, L, lx, ly, lz, m)
		return
	var side := (L - gap) / 2.0
	box(t, hh, side, lx, ly, lz - gap / 2.0 - side / 2.0, m)
	box(t, hh, side, lx, ly, lz + gap / 2.0 + side / 2.0, m)
	if hh > gap_h:
		box(t, hh - gap_h, gap, lx, ly + gap_h, lz, m)

const CRATE_NAMES := {"wood": "Деревянный ящик", "military": "Военный ящик", "barrel": "Ржавая бочка", "wreck": "Ящик с корабля"}

## Ящик с лутом (интерактивный объект)
func crate(kind: String, lx: float, lz: float, ly: float = 0.0, ry: float = 0.0, opts: Dictionary = {}) -> Dictionary:
	var node := Models.crate(kind)
	var t := xf * Transform3D(Basis.from_euler(Vector3(0, ry, 0)), Vector3(lx, ly, lz))
	node.transform = t
	root.add_child(node)
	var hh := 0.95 if kind == "barrel" else (0.6 if kind == "military" else 0.7)
	var size := Vector3(0.75, hh, 0.75) if kind == "barrel" else (Vector3(1.2, hh, 0.6) if kind == "military" else Vector3(1.0, hh, 0.7))
	_box_shape(size, t * Transform3D(Basis.IDENTITY, Vector3(0, hh / 2.0, 0)))
	var loot_kind: String = opts.get("loot", kind)
	var gpos: Vector3 = root.transform * (t * Vector3(0, hh * 0.6, 0))
	var cont := {
		"type": "container", "kind": loot_kind, "name": CRATE_NAMES.get(loot_kind, "Ящик"), "node": node,
		"pos": gpos, "items": Inv.from_dict(Items.roll_loot(loot_kind), 12), "respawn": 0.0 if opts.get("no_respawn", false) else (600.0 if kind == "military" else 420.0),
		"timer": 0.0, "empty": false,
	}
	world.interactables.append(cont)
	return cont

func fire(lx: float, lz: float, ly: float = 0.0) -> Vector3:
	var stones := M("stone")
	for i in 8:
		var a := i / 8.0 * TAU
		box(0.3, 0.22, 0.3, lx + cos(a) * 0.65, ly, lz + sin(a) * 0.65, stones, {"collide": false, "ry": a})
	var log_m := Tex.mat("bark", Color(0.6, 0.45, 0.3), true, 0.6)
	for i in 3:
		cyl(0.08, 0.08, 1.0, lx, ly, lz, log_m, {"rz": PI / 2.0, "ry": i * 1.05, "collide": false, "center": Vector3(lx, ly + 0.1, lz)})
	var p := wpos(lx, ly, lz)
	world.fires.append(p)
	_box_shape(Vector3(1.4, 0.4, 1.4), xf * Transform3D(Basis.IDENTITY, Vector3(lx, ly + 0.2, lz)))
	return p

func tent(lx: float, lz: float, ry: float = 0.0, color: Color = Color.WHITE) -> void:
	var prism := PrismMesh.new()
	prism.size = Vector3(3.2, 2.2, 3.5)
	var m := Tex.mat("canvas", color, true, 0.5, {"double": true})
	mesh_part(prism, Transform3D(Basis.from_euler(Vector3(0, ry, 0)), Vector3(lx, 1.1, lz)), m)
	collider_box(Vector3(3.2, 2.2, 3.5), Vector3(lx, 1.1, lz), ry)

func tower(lx: float, lz: float, hh: float = 4.5) -> void:
	var wood := M("planks")
	for dd in [Vector2(-1.2, -1.2), Vector2(1.2, -1.2), Vector2(-1.2, 1.2), Vector2(1.2, 1.2)]:
		box(0.2, hh + 2.0, 0.2, lx + dd.x, 0, lz + dd.y, wood)
	box(2.8, 0.2, 2.8, lx, hh, lz, wood, {"collide": false})
	box(2.8, 0.9, 0.1, lx, hh + 0.2, lz - 1.35, wood, {"collide": false})
	box(2.8, 0.9, 0.1, lx, hh + 0.2, lz + 1.35, wood, {"collide": false})
	box(0.1, 0.9, 2.8, lx - 1.35, hh + 0.2, lz, wood, {"collide": false})
	box(3.2, 0.15, 3.2, lx, hh + 2.0, lz, M("thatch"), {"collide": false})

func label(n: String) -> void:
	mon["name"] = n

# =================== Конкретные монументы ===================
func build() -> void:
	match String(mon["type"]):
		"wreck": _wreck()
		"lighthouse": _lighthouse()
		"radio": _radio()
		"ruins": _ruins()
		"military": _military()
		"plane": _plane()
		"bandit_base": _bandit_base()
		"village": _village()
		"loose": crate(mon["kind"], 0, 0)
	finish()

func _wreck() -> void:
	label("Обломки корабля")
	var hull := M("hull")
	var deck := M("planks")
	var rust := M("rust")
	box(14, 0.3, 8, -8, 0, 0, deck)
	box(14, 4.5, 0.4, -8, 0, -4, hull)
	box(14, 4.5, 0.4, -8, 0, 4, hull)
	wall_z(8, 4.5, 0.4, -15, 0, 0, hull, 1.8, 2.4)
	box(6, 3, 6, -11, 4.5, 0, rust, {"collide": false})
	box(6.4, 0.25, 6.4, -11, 7.5, 0, hull, {"collide": false})
	cyl(0.25, 0.25, 3, -11, 7.7, 0, M("metal"), {"collide": false})
	for i in 4:
		box(0.4, 1.0 + i * 0.7, 0.8 + (i % 2), -0.8, 0, -3.5 + i * 2.3, hull, {"rz": 0.2 * (1 if i % 2 else -1), "force_collide": true})
	# нос, развёрнутый и наклонённый
	push(Vector3(9, 0, 1), 0.35, 0.06)
	box(9, 0.3, 8, 0, 0, 0, deck)
	box(9, 5, 0.4, 0, 0, -4, hull)
	box(9, 5, 0.4, 0, 0, 4, hull)
	box(5.5, 5, 0.4, 6.2, 0, -2.1, hull, {"ry": 0.75})
	box(5.5, 5, 0.4, 6.2, 0, 2.1, hull, {"ry": -0.75})
	pop()
	# упавшая мачта
	cyl(0.25, 0.3, 16, 0, 0, 0, deck, {"rz": PI / 2.0 - 0.06, "ry": 0.3, "collide": false, "center": Vector3(2, 0.7, 9)})
	push(Vector3(2, 0, 9), 0.3)
	collider_box(Vector3(16, 1.2, 0.6), Vector3(0, 0.6, 0))
	pop()
	box(3.5, 0.6, 1.4, -6, 0, 9, tinted("planks", Color(0.85, 0.46, 0.17)), {"ry": 0.5})
	crate("wood", -10, -2, 0.3, 0.2, {"loot": "wreck", "no_respawn": true})
	crate("wood", -5, 2.5, 0.3, 0.4)
	crate("barrel", -13, 2.5, 0.3)
	crate("barrel", 6, -8)
	crate("wood", 10, 1, 0.3, -0.3)
	mon["spawn"] = wpos(-4, 0.5, 15)

func _lighthouse() -> void:
	label("Маяк")
	for i in 6:
		var r0 := 3.2 - i * 0.15
		var r1 := 3.2 - (i + 1) * 0.15
		cyl(r1, r0, 3.5, 0, i * 3.5, 0, M("white") if i % 2 else M("red"), {"seg": 18, "collide": i == 0})
	_box_shape(Vector3(4.4, 26, 4.4), Transform3D(Basis.IDENTITY, Vector3(0, 13, 0)))
	cyl(3.2, 3.2, 0.3, 0, 21, 0, M("dark"), {"collide": false})
	var glass := Tex.color_mat(Color(1.0, 0.95, 0.7), {"emission": Color(1.0, 0.82, 0.38), "emission_energy": 0.6}).duplicate() as StandardMaterial3D
	cyl(1.8, 1.8, 2.4, 0, 21.3, 0, glass, {"collide": false})
	cyl(0.0, 2.4, 1.8, 0, 23.7, 0, M("red"), {"collide": false})
	box(1.2, 2.2, 0.3, 0, 0, 3.15, M("dark"), {"collide": false})
	# вращающийся луч
	var beam := Node3D.new()
	beam.position = Vector3(0, 22.5, 0)
	root.add_child(beam)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(1.0, 0.94, 0.63, 0.1)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.disable_fog = true
	bm.no_depth_test = false
	for s in [1.0, -1.0]:
		var cone := MeshInstance3D.new()
		cone.mesh = Models.cyl(6.0, 0.0, 70.0, 16)
		cone.material_override = bm
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.rotation.z = s * PI / 2.0
		cone.position.x = s * 35.0
		beam.add_child(cone)
	world.beams.append({"node": beam, "glass": glass})
	var hx := 9.0
	wall_x(8, 3, 0.3, hx, 0, -3, M("brick"))
	wall_x(8, 3, 0.3, hx, 0, 3, M("brick"), 1.4)
	wall_z(6, 3, 0.3, hx - 4, 0, 0, M("brick"))
	wall_z(6, 3, 0.3, hx + 4, 0, 0, M("brick"))
	box(8.6, 0.25, 6.6, hx, 3, 0, M("planks"))
	box(8.4, 0.1, 6.4, hx, 0, 0, M("planks"), {"collide": false})
	crate("wood", hx - 2.5, -1.8, 0, 0.1)
	crate("wood", hx + 2.5, -1.8, 0, -0.2)
	crate("barrel", hx + 5, 3)
	crate("barrel", -4, -4)

func _radio() -> void:
	label("Радиовышка")
	var metal := tinted("metal", Color(0.75, 0.25, 0.17), {"metallic": 0.4, "roughness": 0.6})
	var hh := 5.0
	var levels := 6
	for k in levels:
		var w := 2.6 - k * 0.35
		var w2 := 2.6 - (k + 1) * 0.35
		for sv in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			box(0.15, hh, 0.15, sv.x * (w + w2) / 2.0, k * hh, sv.y * (w + w2) / 2.0, metal, {"collide": k == 0})
		for s in [-1.0, 1.0]:
			box(w2 * 2.0, 0.12, 0.12, 0, (k + 1) * hh, s * w2, metal, {"collide": false})
			box(0.12, 0.12, w2 * 2.0, s * w2, (k + 1) * hh, 0, metal, {"collide": false})
			var diag := sqrt(w * w * 4.0 + hh * hh)
			box(diag, 0.08, 0.08, 0, k * hh + hh / 2.0 - 0.04, s * w, metal, {"collide": false, "rz": atan2(hh, w * 2.0) * (1.0 if k % 2 else -1.0)})
	var lamp := MeshInstance3D.new()
	lamp.mesh = Models.sphere(0.3, 8, 6)
	lamp.material_override = Tex.color_mat(Color(1, 0.1, 0.1), {"emission": Color(1, 0.1, 0.1), "emission_energy": 3.0})
	lamp.position = Vector3(0, levels * hh + 0.3, 0)
	root.add_child(lamp)
	world.blinkers.append(lamp)
	cyl(1.2, 1.2, 0.15, 0, 0, 0, M("metal"), {"rx": 1.1, "collide": false, "center": Vector3(0.9, 18, 0.9)})
	var bx := 10.0
	wall_x(10, 3.5, 0.5, bx, 0, -3.5, M("concrete"))
	wall_x(10, 3.5, 0.5, bx, 0, 3.5, M("concrete"), 1.6)
	wall_z(7, 3.5, 0.5, bx - 5, 0, 0, M("concrete"))
	wall_z(7, 3.5, 0.5, bx + 5, 0, 0, M("concrete"))
	box(10.8, 0.4, 7.8, bx, 3.5, 0, M("concrete"))
	box(1.5, 1.0, 0.6, bx + 2.5, 0, -2.6, M("metal"))
	box(2.2, 0.9, 0.6, bx - 2.5, 0, -2.6, M("metal"))
	crate("military", bx - 2.5, 1.5, 0, 0.2)
	crate("wood", bx + 3, 1.5, 0, -0.3)
	for i in 6:
		box(2, 0.9, 0.7, -8 + i * 3.5 * (1.0 if i % 2 else 0.6), 0, -9 + (i % 3) * 1.5, M("concrete"), {"ry": i * 0.7})
	crate("barrel", -5, 6)
	crate("barrel", -4.2, 6.6)
	crate("wood", 4, -7, 0, 0.6)

func _ruins() -> void:
	label("Заброшенная деревня")
	var houses := [Vector3(-10, -8, 0), Vector3(9, -9, 0.3), Vector3(-9, 10, -0.2), Vector3(10, 9, 0.1)]
	for idx in houses.size():
		var hx: float = houses[idx].x
		var hz: float = houses[idx].y
		var br := M("brick")
		var h1 := 2.8
		var h2 := 1.2 + (idx % 2) * 1.4
		wall_x(7, h1, 0.35, hx, 0, hz - 2.5, br)
		wall_x(7, h2, 0.35, hx, 0, hz + 2.5, br, 1.6)
		wall_z(5, h2 if idx % 2 else h1, 0.35, hx - 3.5, 0, hz, br)
		if idx != 2:
			wall_z(5, 1.0 + idx * 0.4, 0.35, hx + 3.5, 0, hz, br, 1.4 if idx == 1 else 0.0)
		if idx == 0:
			box(7.4, 0.2, 3, hx, h1, hz - 1.3, M("planks"), {"rx": 0.15, "collide": false})
		for i in 4:
			box(0.6 + world.rng.randf(), 0.3 + world.rng.randf() * 0.4, 0.5 + world.rng.randf(), hx + (world.rng.randf() - 0.5) * 8.0, 0, hz + 3.5 + world.rng.randf() * 2.0, br, {"ry": world.rng.randf() * 3.0, "collide": false})
		crate("military" if idx == 3 else "wood", hx - 1.5, hz - 1, 0, 0.3 * idx)
	crate("barrel", 0, 0)
	crate("barrel", 1, 0.7)
	crate("wood", -2, 2, 0, 1)
	cyl(1.0, 1.1, 0.9, 2, 0, -2, M("stone"), {"seg": 10})

func _container(cx: float, cz: float, color: Color, ry: float) -> void:
	push(Vector3(cx, 0, cz), ry)
	var m := tinted("rust", color, {"metallic": 0.35, "roughness": 0.7})
	box(6, 2.6, 0.12, 0, 0, -1.2, m)
	box(6, 2.6, 0.12, 0, 0, 1.2, m)
	box(0.12, 2.6, 2.4, -3, 0, 0, m)
	box(6, 0.12, 2.5, 0, 2.6, 0, m)
	box(6, 0.1, 2.4, 0, 0, 0, m, {"collide": false})
	pop()

func _military() -> void:
	label("Военный блокпост")
	var sb := M("sandbag")
	var S := 17.0
	wall_x(S * 2, 1.3, 1.0, 0, 0, -S, sb)
	wall_x(S * 2, 1.3, 1.0, 0, 0, S, sb, 4, 5)
	wall_z(S * 2, 1.3, 1.0, -S, 0, 0, sb)
	wall_z(S * 2, 1.3, 1.0, S, 0, 0, sb, 4, 5)
	_container(-9, -9, Color(0.45, 0.6, 0.45), 0)
	_container(9, -10, Color(0.4, 0.5, 0.75), PI)
	_container(-10, 8, Color(0.75, 0.45, 0.3), PI / 2.0)
	tower(10, 10, 4.5)
	tent(0, -4, 0, Color(0.6, 0.68, 0.45))
	crate("military", -10.5, -9, 0.1, 0)
	crate("military", 10.5, -10, 0.1, 0)
	crate("wood", -10, 7, 0.1, 0.4)
	crate("wood", 4, 3, 0, 0.8)
	crate("barrel", -3, 6)
	crate("barrel", -2.3, 6.5)
	cyl(0.06, 0.06, 7, 3, 0, -2, M("metal"))
	box(1.6, 0.9, 0.02, 3.8, 6, -2, Tex.mat("cloth", Color(0.25, 0.4, 0.2), false, 1.0, {"double": true}), {"collide": false})

func _plane() -> void:
	label("Разбившийся самолёт")
	var al := Tex.mat("metal", Color(0.82, 0.84, 0.86), true, 0.4, {"metallic": 0.6, "roughness": 0.45, "double": true})
	cyl(1.8, 1.8, 9, 0, 0, 0, al, {"rz": PI / 2.0, "seg": 16, "collide": false, "center": Vector3(-5, 1.7, 0)})
	cyl(1.8, 0.6, 4, 0, 0, 0, al, {"rz": PI / 2.0, "seg": 16, "collide": false, "center": Vector3(-11.5, 2.0, 0)})
	collider_box(Vector3(13, 3.5, 3.6), Vector3(-7, 1.75, 0))
	push(Vector3(6, 0, 1.5), 0.4)
	cyl(1.8, 1.8, 7, 0, 0, 0, al, {"rz": PI / 2.0 - 0.1, "seg": 16, "collide": false, "center": Vector3(0, 1.6, 0)})
	cyl(1.8, 0.3, 2.5, 0, 0, 0, al, {"rz": -PI / 2.0, "collide": false, "center": Vector3(4.6, 1.8, 0.2)})
	collider_box(Vector3(7, 3.4, 3.6), Vector3(0, 1.7, 0))
	pop()
	box(3, 0.25, 16, -5, 0.6, 0, al, {"rx": 0.05, "collide": false})
	collider_box(Vector3(3, 1.0, 16), Vector3(-5, 0.5, 0))
	box(0.2, 3, 2.2, -12.8, 2.6, 0, al, {"collide": false})
	box(5, 0.2, 2.5, 3, 0, -9, al, {"ry": 0.7, "rz": 0.2, "collide": false})
	crate("military", 1, -3.3, 0, 0.5)
	crate("wood", -1, 4, 0, 0.2)
	crate("wood", 3, 5, 0, 1.0)
	crate("barrel", -14, 4)
	crate("wood", 13, -3, 0, -0.3)
	for i in 8:
		box(0.5 + world.rng.randf(), 0.1, 0.5 + world.rng.randf(), (world.rng.randf() - 0.5) * 24.0, 0, (world.rng.randf() - 0.5) * 16.0, al, {"ry": world.rng.randf() * 3.0, "collide": false})

func _spikes(L: float, lx: float, lz: float, along_x: bool, hh: float) -> void:
	var cone := Models.cyl(0.0, 0.3, 0.8, 5)
	var m := Tex.mat("bark", Color(0.6, 0.45, 0.3), true, 0.6)
	var i := -L / 2.0 + 0.3
	while i < L / 2.0:
		var p := Vector3(lx + (i if along_x else 0.0), hh + 0.4, lz + (0.0 if along_x else i))
		mesh_part(cone, Transform3D(Basis.IDENTITY, p), m)
		i += 0.6

func _bandit_base() -> void:
	label("База разбойников")
	var logs := M("logs")
	var S := 22.0
	var H := 4.5
	box(S * 2, H, 0.7, 0, 0, -S, logs); _spikes(S * 2, 0, -S, true, H)
	box(0.7, H, S * 2, -S, 0, 0, logs); _spikes(S * 2, -S, 0, false, H)
	box(0.7, H, S * 2, S, 0, 0, logs); _spikes(S * 2, S, 0, false, H)
	var side := S - 3.5
	box(side, H, 0.7, -S + side / 2.0, 0, S, logs); _spikes(side, -S + side / 2.0, S, true, H)
	box(side, H, 0.7, S - side / 2.0, 0, S, logs); _spikes(side, S - side / 2.0, S, true, H)
	box(7.6, 0.6, 0.8, 0, H, S, logs, {"collide": false})
	tower(-S + 3, -S + 3, 4.5)
	tower(S - 3, S - 3.5, 4.5)
	tower(-S + 3, S - 3.5, 4.5)
	tent(-12, -12, 0.3, Color(0.6, 0.45, 0.3))
	tent(-4, -14, 0, Color(0.45, 0.3, 0.22))
	tent(12, -6, PI / 2.0, Color(0.52, 0.38, 0.28))
	tent(12, 4, PI / 2.0, Color(0.6, 0.45, 0.3))
	fire(0, 0)
	# клетка для пленников
	var cx := -11.0
	var cz := 6.0
	var cw := 6.0
	var bars := Tex.mat("metal", Color(0.35, 0.35, 0.35), true, 0.5, {"metallic": 0.6, "roughness": 0.5})
	var sides := [[cx, cz - cw / 2.0, true, 0.0], [cx, cz + cw / 2.0, true, 1.4], [cx - cw / 2.0, cz, false, 0.0], [cx + cw / 2.0, cz, false, 0.0]]
	for sd in sides:
		var lx: float = sd[0]
		var lz: float = sd[1]
		var ax: bool = sd[2]
		var gap: float = sd[3]
		var i := -cw / 2.0
		while i <= cw / 2.0 + 0.01:
			if not (gap > 0.0 and absf(i) < gap / 2.0):
				box(0.06, 2.4, 0.06, lx + (i if ax else 0.0), 0, lz + (0.0 if ax else i), bars, {"collide": false})
			i += 0.4
		box(cw if ax else 0.08, 0.08, 0.08 if ax else cw, lx, 1.2, lz, bars, {"collide": false})
		if gap > 0.0:
			var side_l := (cw - gap) / 2.0
			for s in [-1.0, 1.0]:
				collider_box(Vector3(side_l, 2.4, 0.2), Vector3(lx + s * (gap / 2.0 + side_l / 2.0), 1.2, lz))
		else:
			collider_box(Vector3(cw if ax else 0.2, 2.4, 0.2 if ax else cw), Vector3(lx, 1.2, lz))
	box(cw + 0.2, 0.1, cw + 0.2, cx, 2.4, cz, bars, {"collide": false})
	mon["cage"] = [wpos(cx - 1.5, 0, cz - 1.5), wpos(cx + 1.5, 0, cz - 1.5), wpos(cx - 1.5, 0, cz + 1), wpos(cx + 1.5, 0, cz + 1), wpos(cx, 0, cz)]
	cyl(0.08, 0.08, 8, 5, 0, -5, M("planks"))
	box(2.2, 1.3, 0.02, 6.1, 6.5, -5, Tex.mat("cloth", Color(0.07, 0.07, 0.07), false, 1.0, {"double": true}), {"collide": false})
	box(0.5, 0.5, 0.03, 6.1, 6.9, -5, Tex.color_mat(Color(0.67, 0.07, 0.07)), {"collide": false})
	crate("military", 14, -16, 0, 0)
	crate("military", -16, -16, 0, 0.3)
	crate("military", 16, 16, 0, 0)
	crate("wood", 5, -16, 0, 0.1)
	crate("wood", -6, 12, 0, 0.6)
	crate("barrel", 17, -2)
	crate("barrel", 17, -1.2)
	mon["guards"] = [wpos(-3, 0, 17), wpos(3, 0, 17), wpos(-8, 0, -8), wpos(8, 0, 0), wpos(0, 0, -10), wpos(-14, 0, 2)]
	mon["gate"] = wpos(0, 0, S + 6)
	mon["gateIn"] = wpos(0, 0, S - 4)
	mon["cageDoor"] = wpos(cx, 0, cz + cw / 2.0 + 1.6)

func _hut(hx: float, hz: float, ry: float) -> void:
	push(Vector3(hx, 0, hz), ry)
	var pl := M("planks")
	box(5, 2.6, 0.2, 0, 0, -2.5, pl)
	box(0.2, 2.6, 5, -2.5, 0, 0, pl)
	box(0.2, 2.6, 5, 2.5, 0, 0, pl)
	box(1.8, 2.6, 0.2, -1.6, 0, 2.5, pl)
	box(1.8, 2.6, 0.2, 1.6, 0, 2.5, pl)
	box(5, 0.1, 5, 0, 0, 0, pl, {"collide": false})
	var roof := Models.cyl(0.0, 4.3, 2.4, 4)
	mesh_part(roof, Transform3D(Basis.from_euler(Vector3(0, PI / 4.0, 0)), Vector3(0, 3.8, 0)), M("thatch"))
	box(0.6, 0.5, 1.6, -1.6, 0, -1.3, pl)
	pop()

func _stall(sx: float, sz: float, ry: float, color: Color, shop: String) -> Dictionary:
	push(Vector3(sx, 0, sz), ry)
	var pl := M("planks")
	for pp in [Vector2(-1.4, -0.6), Vector2(1.4, -0.6), Vector2(-1.4, 0.9), Vector2(1.4, 0.9)]:
		box(0.12, 2.4, 0.12, pp.x, 0, pp.y, pl, {"collide": false})
	box(3, 0.9, 0.7, 0, 0, 0.9, pl)
	box(3.4, 0.05, 2.2, 0, 2.42, 0.15, Tex.mat("canvas", color, true, 0.5, {"double": true}), {"rx": -0.15, "collide": false})
	pop()
	return {"pos": wpos(sx - sin(ry) * 0.2, 0, sz - cos(ry) * 0.2), "facing": float(mon["rot"]) + ry, "shop": shop}

func _village() -> void:
	label(mon.get("villageName", "Деревня"))
	_hut(-12, -10, 0.3)
	_hut(12, -11, -0.3)
	_hut(-14, 8, PI / 2.0 + 0.2)
	_hut(14, 9, -PI / 2.0)
	_hut(0, -18, 0)
	fire(0, 0)
	mon["traders"] = [
		_stall(-6, 6, 0.5, Color(0.63, 0.19, 0.19), "weapons"),
		_stall(0, 9, 0, Color(0.19, 0.38, 0.63), "medic"),
		_stall(6, 6, -0.5, Color(0.19, 0.63, 0.31), "food"),
	]
	cyl(1.0, 1.1, 0.9, -5, 0, -4, M("stone"), {"seg": 10})
	box(2.4, 0.1, 0.1, -5, 2, -4, M("planks"), {"collide": false})
	for i in 30:
		var a := (i / 30.0) * TAU
		if absf(cos(a)) > 0.96:
			continue
		box(5.0, 1.0, 0.12, cos(a) * 24.0, 0, sin(a) * 24.0, M("planks"), {"ry": -a + PI / 2.0})
		box(0.15, 1.3, 0.15, cos(a + 0.105) * 24.0, 0, sin(a + 0.105) * 24.0, M("planks"), {"collide": false})
	crate("barrel", 9, -3)
	crate("wood", -9, 0, 0, 0.5)
	var hp := []
	for i in 8:
		hp.append(wpos((world.rng.randf() - 0.5) * 26.0, 0, (world.rng.randf() - 0.5) * 26.0))
	mon["homePoints"] = hp
