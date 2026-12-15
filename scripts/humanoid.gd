class_name Humanoid
extends Node3D
## Процедурная модель человека/зомби с анимацией в коде. Лицом смотрит в +Z.
## 0.29: реалистичные пропорции и детали — лицо (глаза, нос, брови, уши, губы), причёски и бороды,
## кисти с пальцами, обувь с подошвой, одежда по ролям. Детали каждой части тела сливаются в один меш
## (несколько поверхностей — по материалам), а одинаковая геометрия кэшируется между моделями.

var body: Node3D
var hips: Node3D
var head_pivot: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var knee_l: Node3D            # колени (0.19): голень — отдельный шарнир, можно присесть и шагать по-человечески
var knee_r: Node3D
const HIP_Y := 0.95
var weapon: Node3D
var weapon_name := ""
var quiver: Node3D
var meshes: Array[MeshInstance3D] = []
var gesture := ""             # 0.26: эмоция поверх позы (см. Gestures)
var gesture_t := 0.0
var thumb: MeshInstance3D     # большой палец правой руки — виден только в жестах «класс» и «плохо»
var hand_m: Material          # материал кистей (кожа или перчатки) — для пальца в жестах
var look := {}                # 0.29: внешность (пол, причёска, рукава…) — для тестов и отладки
var app := {}                 # 0.36: внешность из редактора персонажа (Appearance) — задаётся до build(); только для "player"

var _acc := {}                # узел → детали [ключ формы, меш, Transform3D, материал], до слияния
var _acc_order: Array = []
static var _shapes := {}      # ключ формы → меш (масштаб «запечён» с правильными нормалями)
static var _segs := {}        # подпись части тела → слитый ArrayMesh (без материалов)

const PALETTES := {
	"villager": {"skin": Color(0.77, 0.55, 0.36), "shirts": [Color(0.85, 0.78, 0.6), Color(0.5, 0.63, 0.72), Color(0.65, 0.77, 0.54), Color(0.85, 0.63, 0.48), Color(0.78, 0.74, 0.7)], "pants": Color(0.42, 0.35, 0.25)},
	"trader": {"skin": Color(0.69, 0.48, 0.3), "shirts": [Color(0.86, 0.84, 0.76), Color(0.72, 0.8, 0.86)], "pants": Color(0.3, 0.24, 0.16)},
	"bandit": {"skin": Color(0.82, 0.63, 0.48), "shirts": [Color(0.17, 0.17, 0.17), Color(0.23, 0.2, 0.15), Color(0.25, 0.19, 0.19)], "pants": Color(0.16, 0.19, 0.23)},
	"player": {"skin": Color(0.86, 0.66, 0.5), "shirts": [Color(0.22, 0.42, 0.62), Color(0.62, 0.36, 0.16), Color(0.3, 0.5, 0.28), Color(0.55, 0.2, 0.42), Color(0.45, 0.45, 0.48)], "pants": Color(0.3, 0.3, 0.26)},
	"guard": {"skin": Color(0.74, 0.52, 0.34), "shirts": [Color(0.3, 0.42, 0.24), Color(0.36, 0.44, 0.28)], "pants": Color(0.33, 0.26, 0.18)},
	"zombie": {"skin": Color(0.5, 0.58, 0.42), "shirts": [Color(0.35, 0.32, 0.28), Color(0.29, 0.35, 0.42), Color(0.42, 0.29, 0.23), Color(0.47, 0.44, 0.38)], "pants": Color(0.23, 0.23, 0.27)},
}
const SKINS := [Color(0.94, 0.78, 0.66), Color(0.88, 0.68, 0.53), Color(0.78, 0.57, 0.4), Color(0.64, 0.44, 0.29), Color(0.45, 0.31, 0.21)]
const HAIRS := [Color(0.09, 0.07, 0.05), Color(0.22, 0.14, 0.08), Color(0.42, 0.28, 0.15), Color(0.72, 0.57, 0.33), Color(0.55, 0.53, 0.5), Color(0.4, 0.15, 0.07)]
const IRIS := [Color(0.28, 0.17, 0.08), Color(0.22, 0.38, 0.58), Color(0.27, 0.42, 0.26), Color(0.12, 0.08, 0.05)]
const FEM := {"villager": 0.45, "trader": 0.3, "bandit": 0.2, "player": 0.35, "guard": 0.15, "zombie": 0.4}

# ---------------- формы и слияние ----------------

static func _k(v: float) -> String:
	return str(snappedf(v, 0.0001))

## Примитив с «запечённым» масштабом: вершины растянуты, нормали пересчитаны (обратно-транспонированно)
static func _bake(pm: PrimitiveMesh, s: Vector3) -> Mesh:
	if s.is_equal_approx(Vector3.ONE):
		return pm
	var a := pm.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
	var inv := Vector3(1.0 / s.x, 1.0 / s.y, 1.0 / s.z)
	var has_t := t.size() == v.size() * 4
	for i in v.size():
		v[i] = v[i] * s
		var nn := n[i] * inv
		n[i] = nn.normalized() if nn.length_squared() > 0.0 else Vector3.UP
		if has_t:
			var tv := (Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2]) * s).normalized()
			t[i * 4] = tv.x
			t[i * 4 + 1] = tv.y
			t[i * 4 + 2] = tv.z
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	if has_t:
		a[Mesh.ARRAY_TANGENT] = t
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return am

func _put(par: Node3D, key: String, mesh: Mesh, m: Material, pos: Vector3, b: Basis) -> void:
	if not _acc.has(par):
		_acc[par] = []
		_acc_order.append(par)
	(_acc[par] as Array).append([key, mesh, Transform3D(b, pos), m])

## Эллипсоид (полусфера — купол вверх от основания) с полуосями r
func _sp(par: Node3D, m: Material, pos: Vector3, r: Vector3, rot := Vector3.ZERO, hemi := false) -> void:
	var key := "s%s,%s,%s,%d" % [_k(r.x), _k(r.y), _k(r.z), int(hemi)]
	var mesh: Mesh = _shapes.get(key)
	if mesh == null:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 1.0 if hemi else 2.0
		sm.is_hemisphere = hemi
		sm.radial_segments = 14
		sm.rings = 10 if hemi else 7
		mesh = _bake(sm, r)
		_shapes[key] = mesh
	_put(par, key, mesh, m, pos, Basis.from_euler(rot))

## Цилиндр/конус вдоль Y; sz — сплющивание по Z (овальное сечение)
func _cy(par: Node3D, m: Material, pos: Vector3, rt: float, rb: float, h: float, rot := Vector3.ZERO, sz := 1.0, seg := 12) -> void:
	var key := "c%s,%s,%s,%s,%d" % [_k(rt), _k(rb), _k(h), _k(sz), seg]
	var mesh: Mesh = _shapes.get(key)
	if mesh == null:
		var cm := CylinderMesh.new()
		cm.top_radius = rt
		cm.bottom_radius = rb
		cm.height = h
		cm.radial_segments = seg
		cm.rings = 1
		mesh = _bake(cm, Vector3(1, 1, sz))
		_shapes[key] = mesh
	_put(par, key, mesh, m, pos, Basis.from_euler(rot))

func _bx(par: Node3D, m: Material, pos: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var key := "b%s,%s,%s" % [_k(size.x), _k(size.y), _k(size.z)]
	var mesh: Mesh = _shapes.get(key)
	if mesh == null:
		var bm := BoxMesh.new()
		bm.size = size
		mesh = bm
		_shapes[key] = mesh
	_put(par, key, mesh, m, pos, Basis.from_euler(rot))

## Капсула вдоль Y (h — полная длина), scl — растяжение до поворота
func _cap(par: Node3D, m: Material, pos: Vector3, r: float, h: float, rot := Vector3.ZERO, scl := Vector3.ONE) -> void:
	var key := "p%s,%s,%s,%s,%s" % [_k(r), _k(h), _k(scl.x), _k(scl.y), _k(scl.z)]
	var mesh: Mesh = _shapes.get(key)
	if mesh == null:
		var cm := CapsuleMesh.new()
		cm.radius = r
		cm.height = maxf(h, r * 2.0)
		cm.radial_segments = 12
		cm.rings = 4
		mesh = _bake(cm, scl)
		_shapes[key] = mesh
	_put(par, key, mesh, m, pos, Basis.from_euler(rot))

## Тор в плоскости XZ (воротник, манжеты, обод шлема)
func _tor(par: Node3D, m: Material, pos: Vector3, rin: float, rout: float, rot := Vector3.ZERO, scl := Vector3.ONE) -> void:
	var key := "t%s,%s,%s,%s,%s" % [_k(rin), _k(rout), _k(scl.x), _k(scl.y), _k(scl.z)]
	var mesh: Mesh = _shapes.get(key)
	if mesh == null:
		var tm := TorusMesh.new()
		tm.inner_radius = rin
		tm.outer_radius = rout
		tm.rings = 16
		tm.ring_segments = 6
		mesh = _bake(tm, scl)
		_shapes[key] = mesh
	_put(par, key, mesh, m, pos, Basis.from_euler(rot))

## Треугольная призма (плавники, уши, зубы): треугольник в XY, вершина смещена l2r, толщина по Z
func _pr(par: Node3D, m: Material, pos: Vector3, size: Vector3, l2r: float, b: Basis) -> void:
	var key := "r%s,%s,%s,%s" % [_k(size.x), _k(size.y), _k(size.z), _k(l2r)]
	var mesh: Mesh = _shapes.get(key)
	if mesh == null:
		var pm := PrismMesh.new()
		pm.size = size
		pm.left_to_right = l2r
		mesh = pm
		_shapes[key] = mesh
	_put(par, key, mesh, m, pos, b)

## Слить накопленные детали: на каждый узел один MeshInstance3D, поверхности — по материалам
func _flush() -> void:
	if _segs.size() > 800:
		_segs.clear()
	for par in _acc_order:
		var parts: Array = _acc[par]
		var mats: Array = []
		var slots := PackedInt32Array()
		var sig := PackedStringArray()
		for p in parts:
			var si := mats.find(p[3])
			if si < 0:
				si = mats.size()
				mats.append(p[3])
			slots.append(si)
			var xf: Transform3D = p[2]
			sig.append("%d:%s:%s" % [si, p[0], str(xf)])
		var key := ";".join(sig)
		var mesh: ArrayMesh = _segs.get(key)
		if mesh == null:
			mesh = ArrayMesh.new()
			for si in mats.size():
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				for i in parts.size():
					if slots[i] == si:
						st.append_from(parts[i][1], 0, parts[i][2])
				st.commit(mesh)
			_segs[key] = mesh
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		for si in mats.size():
			mi.set_surface_override_material(si, mats[si])
		(par as Node3D).add_child(mi)
		meshes.append(mi)
	_acc.clear()
	_acc_order.clear()

# отдельные детали (колчан, палец в жестах; ими же пользуются старые модели)
func _box(size: Vector3, m: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	meshes.append(mi)
	return mi

func _cyl(rt: float, rb: float, h: float, m: Material, pos: Vector3, parent: Node3D, seg: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rt
	cm.bottom_radius = rb
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	meshes.append(mi)
	return mi

static func _cloth(c: Color) -> Material:
	return Tex.mat("cloth", c, false, 1.0)

static func _leather(c: Color) -> Material:
	return Tex.mat("leather", c, false, 1.0, {"roughness": 0.72})

static func _pick(a: Array):
	return a[randi() % a.size()]

# ---------------- внешность ----------------

func build(kind: String, weapon_id: String = "") -> Humanoid:
	if not PALETTES.has(kind):
		kind = "villager"
	var pal: Dictionary = PALETTES[kind]
	var zomb := kind == "zombie"
	var ap := Appearance.clean(app) if kind == "player" and not app.is_empty() else {}
	var fem := bool(ap["fem"]) if not ap.is_empty() else randf() < float(FEM.get(kind, 0.4))
	var skin_c: Color = (pal["skin"] as Color) * (0.9 + 0.06 * float(randi() % 4)) if zomb else _pick(SKINS)
	if not ap.is_empty():
		skin_c = Appearance.color(ap, "skin")
	skin_c.a = 1.0
	var hair_c: Color = _pick(HAIRS) if ap.is_empty() else Appearance.color(ap, "hair_c")
	if zomb:
		hair_c = hair_c.lerp(Color(0.3, 0.3, 0.28), 0.5)
	var top_c: Color = _pick(pal["shirts"]) if ap.is_empty() else Appearance.color(ap, "top_c")
	var L := {
		"kind": kind, "fem": fem, "zombie": zomb,
		"sx": 0.205 if fem else 0.225,
		"skin": Tex.tint("skin", skin_c, 3.0, {"roughness": 0.62}), "skin_c": skin_c,
		"hair": Tex.tint("hair", hair_c, 2.0, {"roughness": 0.75}),
		"top": _cloth(top_c), "sleeve_l": null, "sleeve_r": null,
		"pants": _cloth(pal["pants"]), "pants_shin_l": null, "pants_shin_r": null,
		"boot": _leather(Color(0.36, 0.25, 0.17)), "boot_l": null, "boot_r": null,
		"sole": Tex.tint("rubber", Color(0.1, 0.09, 0.08), 4.0, {"roughness": 0.85}),
		"belt": _leather(Color(0.3, 0.2, 0.12)),
		"metal": Tex.mat("metal", Color(0.75, 0.73, 0.68), false, 4.0, {"roughness": 0.4, "metallic": 0.5}),
		"sleeves": "long", "hairstyle": "short", "beard": false, "tall_boots": false,
		"cargo": false, "buttons": true, "belt_on": true,
		"app": ap, "hair_c": hair_c, "iris_c": null, "beard_s": "", "hat": "",
	}
	L["hands"] = L["skin"]
	if fem:
		L["hairstyle"] = _pick(["long", "long", "bun", "short"])
	else:
		L["hairstyle"] = _pick(["short", "short", "buzz", "bald"]) if kind != "player" else _pick(["short", "buzz"])
		L["beard"] = randi() % 3 == 0 and kind != "player" and not zomb
	match kind:
		"villager":
			L["sleeves"] = _pick(["short", "long", "rolled"])
			L["boot"] = _leather(_pick([Color(0.36, 0.25, 0.17), Color(0.25, 0.18, 0.12)]))
		"trader":
			L["sleeves"] = "rolled"
		"bandit":
			L["top"] = _leather(top_c.lightened(0.15))
			L["hands"] = _leather(Color(0.14, 0.12, 0.1))
			L["boot"] = _leather(Color(0.14, 0.12, 0.1))
			L["buttons"] = false
		"guard":
			L["tall_boots"] = true
			L["boot"] = _leather(Color(0.25, 0.17, 0.1))
		"player":
			L["cargo"] = true
			L["buttons"] = false
			L["boot"] = _leather(Color(0.22, 0.22, 0.22))
			if not ap.is_empty():
				# 0.36: всё — из редактора персонажа
				L["pants"] = _cloth(Appearance.color(ap, "pants_c"))
				L["boot"] = _leather(Appearance.color(ap, "boots_c"))
				L["sleeves"] = String(ap["sleeves"])
				L["hairstyle"] = String(ap["hair"])
				L["beard_s"] = String(ap["beard"])
				L["beard"] = L["beard_s"] != "none"
				L["iris_c"] = Appearance.color(ap, "eyes")
				L["hat"] = String(ap["head"])
		"zombie":
			L["sleeves"] = "short"
			L["sleeve_l"] = L["skin"]     # один рукав оторван
			L["hairstyle"] = _pick(["buzz", "bald", "long" if fem else "patchy", "patchy"])
			if randi() % 2 == 0:
				L["pants_shin_r"] = L["skin"]     # штанина разорвана
			if randi() % 2 == 0:
				L["boot_l"] = L["skin"]           # потерял ботинок
			L["belt_on"] = randi() % 2 == 0
	for k in ["sleeve_l", "sleeve_r"]:
		if L[k] == null:
			L[k] = L["top"]
	for k in ["pants_shin_l", "pants_shin_r"]:
		if L[k] == null:
			L[k] = L["pants"]
	for k in ["boot_l", "boot_r"]:
		if L[k] == null:
			L[k] = L["boot"]
	if String(L["beard_s"]) == "":
		L["beard_s"] = "full" if L["beard"] else "none"
	look = {"kind": kind, "fem": fem, "hairstyle": L["hairstyle"], "beard": L["beard"], "sleeves": L["sleeves"]}
	if not ap.is_empty():
		for lk in ["beard", "head", "glasses", "scar", "paint", "tattoo", "freckles", "height", "build"]:
			look[lk] = ap[lk]
	hand_m = L["hands"]

	body = Node3D.new(); add_child(body)
	# телосложение: рост и ширина немного разные у каждого
	var wk := (0.94 + 0.03 * float(randi() % 3)) if fem else (0.97 + 0.04 * float(randi() % 3))
	var hk := (0.95 + 0.02 * float(randi() % 3)) if fem else (0.98 + 0.02 * float(randi() % 4))
	body.scale = Vector3(wk, hk, wk) if ap.is_empty() else Appearance.body_scale(ap)
	hips = Node3D.new(); hips.position.y = HIP_Y; body.add_child(hips)
	head_pivot = Node3D.new(); head_pivot.position.y = 0.7; hips.add_child(head_pivot)
	_torso(L)
	_head(L)
	arm_l = _make_arm(1.0, L)
	arm_r = _make_arm(-1.0, L)
	leg_l = _make_leg(1.0, L)
	leg_r = _make_leg(-1.0, L)
	_outfit(L)
	if not ap.is_empty():
		_extras(L)
	_flush()
	set_weapon(weapon_id)
	return self

## Туловище: таз, талия, грудная клетка, плечевой пояс, шея, воротник, ремень, пуговицы
func _torso(L: Dictionary) -> void:
	var h := hips
	var fem: bool = L["fem"]
	var top: Material = L["top"]
	var sx: float = L["sx"]
	_sp(h, L["pants"], Vector3(0, 0.03, -0.005), Vector3(0.172 if fem else 0.163, 0.13, 0.12))
	_cy(h, top, Vector3(0, 0.215, 0), 0.134 if fem else 0.152, 0.158 if fem else 0.162, 0.27, Vector3.ZERO, 0.72)
	_sp(h, top, Vector3(0, 0.425, 0), Vector3(0.163, 0.158, 0.108) if fem else Vector3(0.178, 0.17, 0.115))
	if fem:
		for s in [-1.0, 1.0]:
			_sp(h, top, Vector3(s * 0.06, 0.4, 0.072), Vector3(0.055, 0.05, 0.045))
	# плечи — от сустава до сустава, лопатки и трапеция к шее
	_cap(h, top, Vector3(0, 0.55, -0.008), 0.064, sx * 2.0 + 0.06, Vector3(0, 0, PI / 2.0), Vector3(1, 1, 1.32))
	_cy(h, top, Vector3(0, 0.6, -0.01), 0.056, 0.12, 0.08, Vector3.ZERO, 0.74)
	_cy(h, L["skin"], Vector3(0, 0.68, 0.0), 0.046, 0.052, 0.14)
	if L["kind"] != "player":
		_tor(h, top, Vector3(0, 0.628, 0.006), 0.046, 0.068, Vector3(0.22, 0, 0), Vector3(1, 1, 1.12))
	if L["belt_on"]:
		_cy(h, L["belt"], Vector3(0, 0.085, 0), 0.168, 0.168, 0.05, Vector3.ZERO, 0.74)
		_bx(h, L["metal"], Vector3(0, 0.085, 0.127), Vector3(0.05, 0.036, 0.012))
	if L["buttons"]:
		for y in [0.17, 0.26, 0.35, 0.44]:
			_cy(h, L["metal"], Vector3(0, y, _front_z(y, fem) + 0.002), 0.008, 0.008, 0.006, Vector3(PI / 2.0, 0, 0), 1.0, 6)

## Передняя поверхность туловища на высоте y (для пуговиц, ремней, лямок)
static func _front_z(y: float, fem: bool) -> float:
	var ab := 0.0
	if y >= 0.08 and y <= 0.35:
		ab = lerpf(0.158 if fem else 0.162, 0.134 if fem else 0.152, (y - 0.08) / 0.27) * 0.72
	var cy := (y - 0.425) / (0.158 if fem else 0.17)
	var ch := 0.0
	if absf(cy) < 1.0:
		ch = (0.108 if fem else 0.115) * sqrt(1.0 - cy * cy)
	return maxf(ab, ch)

## Голова: шея, череп, челюсть, нос, глаза с радужкой, брови, уши, губы, причёска и борода
func _head(L: Dictionary) -> void:
	var hp := head_pivot
	var sk: Material = L["skin"]
	var fem: bool = L["fem"]
	var zomb: bool = L["zombie"]
	var hair: Material = L["hair"]
	var sw := 0.092 if fem else 0.098
	_cy(hp, sk, Vector3(0, 0.005, 0.004), 0.045, 0.05, 0.12)
	_sp(hp, sk, Vector3(0, 0.138, -0.008), Vector3(sw, 0.113, 0.108))
	_sp(hp, sk, Vector3(0, 0.078, 0.022), Vector3(0.068, 0.055, 0.074) if fem else Vector3(0.078, 0.062, 0.08))
	_sp(hp, sk, Vector3(0, 0.062, 0.07), Vector3(0.026, 0.022, 0.022) if fem else Vector3(0.03, 0.025, 0.024))
	# нос: спинка и кончик
	_cap(hp, sk, Vector3(0, 0.128, 0.102), 0.011, 0.046, Vector3(-0.32, 0, 0))
	_sp(hp, sk, Vector3(0, 0.109, 0.11), Vector3(0.016, 0.014, 0.016))
	var white := Tex.color_mat(Color(0.93, 0.92, 0.88) if not zomb else Color(0.85, 0.8, 0.45), {"roughness": 0.3})
	var iris: Material
	if zomb:
		iris = Tex.color_mat(Color(0.95, 0.85, 0.2), {"emission": Color(0.7, 0.55, 0.05), "emission_energy": 0.8})
	else:
		iris = Tex.color_mat(_pick(IRIS) if L["iris_c"] == null else L["iris_c"], {"roughness": 0.25})
	for s in [-1.0, 1.0]:
		_sp(hp, white, Vector3(s * 0.036, 0.148, 0.086), Vector3(0.015, 0.014, 0.014))
		_sp(hp, iris, Vector3(s * 0.036, 0.148, 0.097), Vector3(0.0085, 0.0085, 0.005))
		# верхнее веко даёт тень над глазом
		_sp(hp, sk, Vector3(s * 0.036, 0.157, 0.088), Vector3(0.018, 0.007, 0.014), Vector3(0.25, 0, 0))
		if not zomb:
			_bx(hp, hair, Vector3(s * 0.037, 0.169, 0.093), Vector3(0.04, 0.009 if fem else 0.011, 0.014), Vector3(0, 0, -s * 0.12))
		_sp(hp, sk, Vector3(s * 0.096, 0.136, -0.006), Vector3(0.013, 0.027, 0.02))
	var lip := Tex.color_mat((L["skin_c"] as Color).lerp(Color(0.6, 0.25, 0.22), 0.45 if fem else 0.3), {"roughness": 0.5})
	if zomb:
		# рот приоткрыт: тёмная щель и зубы
		_bx(hp, Tex.color_mat(Color(0.15, 0.04, 0.04)), Vector3(0, 0.087, 0.098), Vector3(0.04, 0.018, 0.012))
		_bx(hp, Tex.color_mat(Color(0.82, 0.78, 0.6)), Vector3(0, 0.093, 0.1), Vector3(0.034, 0.006, 0.008))
	else:
		_bx(hp, lip, Vector3(0, 0.088, 0.101), Vector3(0.036, 0.009, 0.01))
	var hs := String(L["hairstyle"])
	var hat := String(L["hat"])
	match hs:
		"short", "long", "bun", "ponytail", "curly":
			_sp(hp, hair, Vector3(0, 0.17, -0.012), Vector3(sw + 0.009, 0.092, 0.118), Vector3.ZERO, true)
			_sp(hp, hair, Vector3(0, 0.15, -0.03), Vector3(sw + 0.003, 0.1, 0.098))
			if hs == "long":
				_sp(hp, hair, Vector3(0, 0.06, -0.06), Vector3(0.098, 0.15, 0.058))
				for s in [-1.0, 1.0]:
					_sp(hp, hair, Vector3(s * 0.08, 0.08, -0.025), Vector3(0.025, 0.11, 0.045))
			elif hs == "bun":
				_sp(hp, hair, Vector3(0, 0.21, -0.11), Vector3(0.045, 0.042, 0.042))
			elif hs == "ponytail":
				# 0.36: хвост — резинка на затылке и пучок волос, спадающий назад
				_sp(hp, hair, Vector3(0, 0.152, -0.118), Vector3(0.026, 0.024, 0.022))
				_cap(hp, hair, Vector3(0, 0.072, -0.152), 0.026, 0.16, Vector3(0.25, 0, 0))
			elif hs == "curly":
				# 0.36: кудри — шапка мелких завитков поверх короткой стрижки
				var rx := sw + 0.012
				for ring in [[0.2, 4], [0.65, 8], [1.1, 11], [1.5, 9]]:
					var pa: float = ring[0]
					var cnt: int = ring[1]
					for i in cnt:
						var az := (float(i) + (0.5 if cnt % 2 == 0 else 0.0)) * TAU / float(cnt)
						if pa > 1.3 and cos(az) > -0.1:
							continue      # нижний ряд — только сзади, лоб и уши открыты
						var cp := Vector3(sin(pa) * sin(az) * rx, cos(pa) * 0.095, sin(pa) * cos(az) * 0.12)
						_sp(hp, hair, Vector3(0, 0.168 if pa < 1.3 else 0.13, -0.012) + cp, Vector3(0.027, 0.025, 0.027))
		"buzz", "undercut":
			_sp(hp, hair, Vector3(0, 0.175, -0.01), Vector3(sw + 0.004, 0.083, 0.112), Vector3.ZERO, true)
			_sp(hp, hair, Vector3(0, 0.15, -0.03), Vector3(sw + 0.001, 0.095, 0.094))
			if hs == "undercut":
				# 0.36: виски выбриты, сверху — объём и зачёс вперёд
				_sp(hp, hair, Vector3(0, 0.2, -0.004), Vector3(0.078, 0.064, 0.114), Vector3.ZERO, true)
				_sp(hp, hair, Vector3(0.012, 0.238, 0.056), Vector3(0.062, 0.034, 0.058), Vector3(0.2, 0, -0.1))
		"mohawk":
			# 0.36: ирокез — бока выбриты, по темени гребень (под шапкой и банданой гребня не видно)
			_sp(hp, hair, Vector3(0, 0.13, -0.04), Vector3(sw + 0.002, 0.06, 0.088))
			if hat == "" or hat == "none" or hat == "band":
				var crest := [[0.95, 0.045], [0.6, 0.06], [0.25, 0.068], [-0.1, 0.066], [-0.45, 0.06], [-0.8, 0.052], [-1.15, 0.04]]
				for cr in crest:
					var a: float = cr[0]
					var hh: float = cr[1]
					var nrm := Vector3(0, cos(a), sin(a))
					var at := Vector3(0, 0.138, -0.008) + Vector3(0, 0.113 * cos(a), 0.108 * sin(a)) + nrm * (hh * 0.5 - 0.006)
					_bx(hp, hair, at, Vector3(0.022, hh, 0.05), Vector3(a, 0, 0))
		"patchy":
			# клочья волос на облезлой голове
			_sp(hp, hair, Vector3(0.03, 0.19, -0.03), Vector3(0.07, 0.065, 0.09), Vector3(0, 0, -0.3), true)
			_sp(hp, hair, Vector3(-0.05, 0.13, -0.06), Vector3(0.05, 0.07, 0.06))
		"bald":
			_sp(hp, hair, Vector3(0, 0.13, -0.04), Vector3(sw + 0.002, 0.06, 0.088))
	var jaw := Vector3(0.068, 0.055, 0.074) if fem else Vector3(0.078, 0.062, 0.08)
	match String(L["beard_s"]):
		"full":
			_sp(hp, hair, Vector3(0, 0.071, 0.026), Vector3(0.082, 0.055, 0.08))
			_bx(hp, hair, Vector3(0, 0.097, 0.104), Vector3(0.046, 0.011, 0.012))
			for s in [-1.0, 1.0]:
				_sp(hp, hair, Vector3(s * 0.082, 0.115, 0.005), Vector3(0.016, 0.045, 0.035))
		"stubble":
			# щетина: тонкий тёмный слой по челюсти (цвет — между кожей и волосами)
			var stb := Tex.color_mat((L["skin_c"] as Color).lerp(L["hair_c"] as Color, 0.5), {"roughness": 0.9})
			_sp(hp, stb, Vector3(0, 0.077, 0.023), jaw + Vector3(0.0025, 0.0025, 0.0025))
			_sp(hp, stb, Vector3(0, 0.061, 0.071), Vector3(0.033, 0.027, 0.026))
			_bx(hp, stb, Vector3(0, 0.097, 0.103), Vector3(0.044, 0.01, 0.01))
		"mustache", "goatee":
			_bx(hp, hair, Vector3(0, 0.098, 0.105), Vector3(0.046, 0.012, 0.012))
			for s in [-1.0, 1.0]:
				_bx(hp, hair, Vector3(s * 0.025, 0.088, 0.1), Vector3(0.01, 0.022, 0.01), Vector3(0, 0, s * 0.15))
			if String(L["beard_s"]) == "goatee":
				_sp(hp, hair, Vector3(0, 0.058, 0.074), Vector3(0.03, 0.03, 0.026))
				_bx(hp, hair, Vector3(0, 0.077, 0.099), Vector3(0.014, 0.014, 0.01))

## Рука от плеча: дельта, плечо, локоть, предплечье, манжета, кисть с четырьмя пальцами и большим
func _make_arm(side: float, L: Dictionary) -> Node3D:
	var p := Node3D.new()
	p.position = Vector3(side * float(L["sx"]), 0.62, 0)
	hips.add_child(p)
	var fem: bool = L["fem"]
	var k := 0.88 if fem else 1.0
	var sleeve: Material = L["sleeve_l"] if side > 0.0 else L["sleeve_r"]
	var sk: Material = L["skin"]
	var sl: String = L["sleeves"]
	if sleeve == sk:
		sl = "none"
	var upper_m: Material = sk if sl == "none" else sleeve
	var fore_m: Material = sleeve if sl == "long" else sk
	_sp(p, upper_m, Vector3(side * 0.008, -0.03, 0), Vector3(0.066, 0.075, 0.068) * k)
	_cy(p, upper_m, Vector3(0, -0.17, 0), 0.054 * k, 0.045 * k, 0.3)
	_sp(p, fore_m, Vector3(0, -0.315, -0.004), Vector3(0.045, 0.045, 0.045) * k)
	_sp(p, fore_m, Vector3(0, -0.385, 0.004), Vector3(0.047, 0.085, 0.045) * k)
	_cy(p, fore_m, Vector3(0, -0.45, 0), 0.043 * k, 0.032 * k, 0.24)
	match sl:
		"long":
			_tor(p, sleeve, Vector3(0, -0.548, 0), 0.028 * k, 0.045 * k)
		"short":
			_tor(p, sleeve, Vector3(0, -0.245, 0), 0.04 * k, 0.059 * k)
		"rolled":
			# закатанный рукав чуть ниже локтя
			_cy(p, sleeve, Vector3(0, -0.29, 0), 0.05 * k, 0.05 * k, 0.07)
			_tor(p, sleeve, Vector3(0, -0.33, 0), 0.036 * k, 0.056 * k)
	var hm: Material = L["hands"]
	_sp(p, hm, Vector3(0, -0.574, 0), Vector3(0.028, 0.024, 0.033) * k)
	_sp(p, hm, Vector3(-side * 0.003, -0.613, 0.002), Vector3(0.021, 0.041, 0.04) * k)
	var lens := [0.05, 0.06, 0.058, 0.046]
	for i in 4:
		var ln: float = lens[i] * k
		_cap(p, hm, Vector3(-side * 0.008, -0.648 - ln * 0.35, (-0.027 + float(i) * 0.018) * k), 0.0105 * k, ln, Vector3(0, 0, -side * 0.28))
	_cap(p, hm, Vector3(-side * 0.012, -0.6, 0.036 * k), 0.012 * k, 0.05 * k, Vector3(-0.6, 0, -side * 0.3))
	return p

## Нога от бедра: ягодица, бедро, колено (шарнир), икра, голень, ботинок с подошвой
func _make_leg(side: float, L: Dictionary) -> Node3D:
	var p := Node3D.new()
	p.position = Vector3(side * 0.1, HIP_Y, 0)
	body.add_child(p)
	var pm: Material = L["pants"]
	var fem: bool = L["fem"]
	var k := 0.93 if fem else 1.0
	_sp(p, pm, Vector3(side * 0.012, -0.04, -0.012), Vector3(0.1, 0.1, 0.104) * k)
	_cy(p, pm, Vector3(0, -0.245, 0.004), 0.088 * k, 0.06 * k, 0.42)
	if L["cargo"]:
		_bx(p, pm, Vector3(side * 0.077, -0.26, 0.004), Vector3(0.022, 0.11, 0.1))
		_bx(p, pm, Vector3(side * 0.088, -0.21, 0.004), Vector3(0.006, 0.02, 0.104))
	var kn := Node3D.new()
	kn.name = "Knee"
	kn.position = Vector3(0, -0.46, 0)
	p.add_child(kn)
	if side > 0.0:
		knee_l = kn
	else:
		knee_r = kn
	var shin: Material = L["pants_shin_l"] if side > 0.0 else L["pants_shin_r"]
	_sp(kn, pm, Vector3.ZERO, Vector3(0.06, 0.062, 0.064) * k)
	_sp(kn, shin, Vector3(0, -0.12, -0.014), Vector3(0.056, 0.11, 0.058) * k)
	_cy(kn, shin, Vector3(0, -0.2, 0), 0.058 * k, 0.044 * k, 0.34)
	if shin != pm:
		# рваный край штанины
		_cy(kn, pm, Vector3(0, -0.06, 0), 0.064 * k, 0.062 * k, 0.07)
	var bt: Material = L["boot_l"] if side > 0.0 else L["boot_r"]
	if bt == L["skin"]:
		# босая ступня
		_sp(kn, bt, Vector3(0, -0.452, 0.04), Vector3(0.042, 0.032, 0.105))
		_sp(kn, bt, Vector3(0, -0.44, -0.015), Vector3(0.038, 0.045, 0.05))
		return p
	if L["tall_boots"]:
		_cy(kn, bt, Vector3(0, -0.3, 0), 0.06, 0.054, 0.28)
		_tor(kn, bt, Vector3(0, -0.165, 0), 0.05, 0.066)
	else:
		_cy(kn, bt, Vector3(0, -0.37, 0), 0.052, 0.054, 0.13)
	_sp(kn, bt, Vector3(0, -0.443, 0.046), Vector3(0.05, 0.041, 0.116))
	_sp(kn, bt, Vector3(0, -0.428, -0.012), Vector3(0.05, 0.05, 0.058))
	_bx(kn, L["sole"], Vector3(0, -0.478, 0.042), Vector3(0.104, 0.024, 0.252))
	# шнуровка
	for i in 3:
		_bx(kn, L["sole"], Vector3(0, -0.405 - float(i) * 0.012, 0.045 + float(i) * 0.022), Vector3(0.05, 0.006, 0.008), Vector3(-0.5, 0, 0))
	return p

## Одежда и снаряжение по ролям
func _outfit(L: Dictionary) -> void:
	var h := hips
	var hp := head_pivot
	var fem: bool = L["fem"]
	var sw := 0.092 if fem else 0.098
	match String(L["kind"]):
		"villager":
			var r := randi() % 4
			if r <= 1 and not fem:
				# соломенная шляпа
				var straw := Tex.mat("thatch", Color(1, 0.95, 0.8), false, 1.0)
				_cy(hp, straw, Vector3(0, 0.215, -0.01), 0.2, 0.205, 0.012, Vector3.ZERO, 1.0, 16)
				_cy(hp, straw, Vector3(0, 0.272, -0.012), 0.088, 0.106, 0.1, Vector3.ZERO, 1.0, 14)
				_cy(hp, _cloth(Color(0.45, 0.2, 0.12)), Vector3(0, 0.232, -0.012), 0.107, 0.107, 0.022, Vector3.ZERO, 1.0, 14)
			elif r <= 1:
				# косынка
				var sc := _cloth(_pick([Color(0.75, 0.25, 0.2), Color(0.85, 0.8, 0.65), Color(0.35, 0.45, 0.65)]))
				_sp(hp, sc, Vector3(0, 0.16, -0.014), Vector3(sw + 0.014, 0.1, 0.122), Vector3.ZERO, true)
				_sp(hp, sc, Vector3(0, 0.15, -0.12), Vector3(0.03, 0.025, 0.02))
				_bx(hp, sc, Vector3(0, 0.12, -0.13), Vector3(0.05, 0.06, 0.008), Vector3(0.3, 0, 0))
			if randi() % 3 == 0:
				# фартук
				var ap := _cloth(Color(0.82, 0.78, 0.68))
				_bx(h, ap, Vector3(0, -0.02, 0.124), Vector3(0.26, 0.3, 0.012), Vector3(-0.08, 0, 0))
				_bx(h, ap, Vector3(0, 0.3, 0.117), Vector3(0.18, 0.28, 0.012), Vector3(0.04, 0, 0))
			elif randi() % 2 == 0 and not fem:
				# подтяжки
				var su := _leather(Color(0.3, 0.2, 0.12))
				for s in [-1.0, 1.0]:
					_bx(h, su, Vector3(s * 0.075, 0.32, _front_z(0.32, fem) + 0.006), Vector3(0.024, 0.46, 0.01), Vector3(-0.06, 0, 0))
					_bx(h, su, Vector3(s * 0.075, 0.33, -0.118), Vector3(0.024, 0.44, 0.01))
		"trader":
			# жилет, широкополая шляпа, сумка через плечо и большой рюкзак со скаткой
			var vest := _leather(Color(0.48, 0.33, 0.18))
			_sp(h, vest, Vector3(0, 0.425, -0.004), Vector3(0.186, 0.176, 0.12))
			_cy(h, vest, Vector3(0, 0.24, 0), 0.158, 0.166, 0.24, Vector3.ZERO, 0.73)
			for y in [0.2, 0.28, 0.36]:
				_sp(h, L["metal"], Vector3(0.02, y, _front_z(y, fem) + 0.012), Vector3(0.008, 0.008, 0.006))
			var hat := _leather(Color(0.62, 0.52, 0.36))
			_cy(hp, hat, Vector3(0, 0.218, -0.01), 0.17, 0.172, 0.012, Vector3(-0.06, 0, 0), 1.0, 16)
			_cy(hp, hat, Vector3(0, 0.275, -0.012), 0.082, 0.1, 0.11, Vector3.ZERO, 1.0, 14)
			_cy(hp, _leather(Color(0.2, 0.14, 0.08)), Vector3(0, 0.236, -0.012), 0.101, 0.101, 0.022, Vector3.ZERO, 1.0, 14)
			var canvas := Tex.mat("canvas", Color(0.6, 0.45, 0.25), false, 1.0)
			_bx(h, canvas, Vector3(0, 0.33, -0.21), Vector3(0.3, 0.38, 0.16))
			_bx(h, canvas, Vector3(0, 0.2, -0.3), Vector3(0.22, 0.14, 0.04))
			_cy(h, _cloth(Color(0.35, 0.4, 0.3)), Vector3(0, 0.56, -0.21), 0.06, 0.06, 0.36, Vector3(0, 0, PI / 2.0))
			var strap := _leather(Color(0.35, 0.24, 0.13))
			for s in [-1.0, 1.0]:
				_bx(h, strap, Vector3(s * 0.09, 0.42, _front_z(0.42, fem) + 0.008), Vector3(0.035, 0.3, 0.012), Vector3(-0.12, 0, 0))
			_bx(h, strap, Vector3(-0.17, 0.03, 0.02), Vector3(0.06, 0.13, 0.13))
		"bandit":
			var red := _cloth(Color(0.56, 0.1, 0.1))
			# бандана на голове и платок на лице
			_sp(hp, red, Vector3(0, 0.168, -0.012), Vector3(sw + 0.012, 0.096, 0.121), Vector3.ZERO, true)
			_sp(hp, red, Vector3(0, 0.19, -0.122), Vector3(0.028, 0.024, 0.02))
			_bx(hp, red, Vector3(0.012, 0.15, -0.135), Vector3(0.03, 0.07, 0.006), Vector3(0.25, 0, 0.2))
			_cy(hp, red, Vector3(0, 0.088, 0.018), 0.093, 0.083, 0.075, Vector3.ZERO, 1.1, 14)
			_bx(hp, red, Vector3(0, 0.04, 0.083), Vector3(0.09, 0.05, 0.02), Vector3(0.35, 0, 0))
			# патронташ через грудь, кобура на бедре, наколенники
			var lb := _leather(Color(0.29, 0.21, 0.13))
			_bx(h, lb, Vector3(0, 0.33, _front_z(0.33, fem) + 0.012), Vector3(0.05, 0.6, 0.02), Vector3(0, 0, 0.72))
			_bx(h, lb, Vector3(0, 0.33, -0.125), Vector3(0.05, 0.6, 0.02), Vector3(0, 0, -0.72))
			var brass := Tex.color_mat(Color(0.72, 0.56, 0.26), {"roughness": 0.4, "metallic": 0.4})
			for i in 5:
				var t := (float(i) - 2.0) * 0.07
				var y := 0.33 + t * 1.2
				_bx(h, brass, Vector3(-t * 0.9, y, _front_z(y, fem) + 0.026), Vector3(0.016, 0.04, 0.016), Vector3(0, 0, 0.72))
			_bx(leg_r, lb, Vector3(-0.09, -0.18, 0.0), Vector3(0.03, 0.16, 0.08))
			for kn in [knee_l, knee_r]:
				_sp(kn, lb, Vector3(0, 0, 0.045), Vector3(0.058, 0.064, 0.03))
		"guard":
			# кожаная кираса с пластинами, наплечники, наручи, шлем с наносником
			var lea := _leather(Color(0.62, 0.45, 0.28))
			var dark := _leather(Color(0.3, 0.2, 0.12))
			_sp(h, lea, Vector3(0, 0.43, 0), Vector3(0.19, 0.178, 0.128))
			for i in 3:
				_cy(h, lea if i % 2 == 0 else dark, Vector3(0, 0.15 + float(i) * 0.065, 0), 0.165 - float(i) * 0.004, 0.17 - float(i) * 0.004, 0.06, Vector3.ZERO, 0.75)
			for a in [arm_l, arm_r]:
				var s := 1.0 if a == arm_l else -1.0
				_sp(a, lea, Vector3(s * 0.012, -0.03, 0), Vector3(0.085, 0.07, 0.088), Vector3(0, 0, s * 0.35), true)
				_cy(a, dark, Vector3(0, -0.47, 0), 0.05, 0.042, 0.15)
			var helm := Tex.tint("paint", Color(0.55, 0.55, 0.52), 2.0, {"roughness": 0.45, "metallic": 0.45})
			_sp(hp, helm, Vector3(0, 0.172, -0.01), Vector3(0.113, 0.106, 0.124), Vector3.ZERO, true)
			_tor(hp, dark, Vector3(0, 0.174, -0.01), 0.104, 0.12, Vector3.ZERO, Vector3(1, 1, 1.08))
			_bx(hp, helm, Vector3(0, 0.15, 0.118), Vector3(0.014, 0.055, 0.01))
			_sp(hp, helm, Vector3(0, 0.29, -0.01), Vector3(0.012, 0.03, 0.05))
			for s in [-1.0, 1.0]:
				_bx(h, dark, Vector3(s * 0.15, 0.06, 0.06), Vector3(0.04, 0.07, 0.06))
		"player":
			# толстовка с капюшоном и карманом, кепка, рюкзак с лямками
			var top: Material = L["top"]
			_sp(h, top, Vector3(0, 0.6, -0.09), Vector3(0.13, 0.065, 0.075))
			_tor(h, top, Vector3(0, 0.622, 0.0), 0.05, 0.078, Vector3(0.2, 0, 0), Vector3(1, 1.3, 1.15))
			_bx(h, top, Vector3(0, 0.17, _front_z(0.17, fem) + 0.006), Vector3(0.18, 0.1, 0.014))
			var cord := Tex.color_mat(Color(0.9, 0.9, 0.88))
			for s in [-1.0, 1.0]:
				_bx(h, cord, Vector3(s * 0.03, 0.53, _front_z(0.53, fem) + 0.016), Vector3(0.006, 0.09, 0.006))
			var cap := _cloth(_pick([Color(0.18, 0.2, 0.22), Color(0.6, 0.15, 0.12), Color(0.85, 0.85, 0.82)]))
			if randi() % 4 != 0 and (L["app"] as Dictionary).is_empty():
				_sp(hp, cap, Vector3(0, 0.178, -0.008), Vector3(sw + 0.01, 0.088, 0.117), Vector3.ZERO, true)
				_cy(hp, cap, Vector3(0, 0.181, 0.1), 0.072, 0.072, 0.01, Vector3(-0.12, 0, 0), 0.85, 14)
				_sp(hp, cap, Vector3(0, 0.266, -0.008), Vector3(0.012, 0.006, 0.012))
			var canvas := Tex.mat("canvas", Color(0.36, 0.33, 0.22), false, 1.0)
			_bx(h, canvas, Vector3(0, 0.34, -0.185), Vector3(0.28, 0.36, 0.13))
			_bx(h, canvas, Vector3(0, 0.5, -0.19), Vector3(0.29, 0.07, 0.145))
			_bx(h, canvas, Vector3(0, 0.25, -0.262), Vector3(0.2, 0.14, 0.035))
			var strap := Tex.color_mat(Color(0.15, 0.15, 0.14))
			for s in [-1.0, 1.0]:
				_bx(h, strap, Vector3(s * 0.085, 0.41, _front_z(0.41, fem) + 0.01), Vector3(0.035, 0.32, 0.012), Vector3(-0.1, 0, 0))
		"zombie":
			# раны и кровь на одежде, торчащие рёбра
			var blood := Tex.color_mat(Color(0.32, 0.06, 0.05), {"roughness": 0.4})
			var wound := Tex.color_mat(Color(0.5, 0.12, 0.1), {"roughness": 0.35})
			var bone := Tex.color_mat(Color(0.86, 0.82, 0.7))
			var v := randi() % 3
			_sp(h, blood, Vector3(-0.07 + 0.07 * float(v), 0.3, _front_z(0.3, fem) - 0.004), Vector3(0.06, 0.08, 0.012))
			_sp(h, blood, Vector3(0.09, 0.12, _front_z(0.12, fem) - 0.004), Vector3(0.04, 0.05, 0.01))
			_sp(h, wound, Vector3(0.08, 0.44, _front_z(0.44, fem) - 0.006), Vector3(0.05, 0.06, 0.014))
			for i in 3:
				_cy(h, bone, Vector3(0.08, 0.415 + float(i) * 0.022, _front_z(0.44, fem) + 0.003), 0.005, 0.005, 0.07, Vector3(0, 0, PI / 2.0 + 0.15), 1.0, 5)
			_sp(hp, wound, Vector3(-0.06, 0.2, 0.06), Vector3(0.025, 0.02, 0.012), Vector3(0, -0.5, 0))
			_sp(arm_r, blood, Vector3(0, -0.4, 0.042), Vector3(0.025, 0.05, 0.008))
	# лук и прочее оружие вешает set_weapon

# ---------------- 0.36: детали из редактора персонажа ----------------

## Насколько вперёд выступает лицо в точке (x, y) головы: самая передняя из сфер черепа, челюсти и подбородка
static func _face_z(x: float, y: float, fem: bool) -> float:
	var sw := 0.092 if fem else 0.098
	var ell := [[Vector3(0, 0.138, -0.008), Vector3(sw, 0.113, 0.108)],
		[Vector3(0, 0.078, 0.022), Vector3(0.068, 0.055, 0.074) if fem else Vector3(0.078, 0.062, 0.08)],
		[Vector3(0, 0.062, 0.07), Vector3(0.026, 0.022, 0.022) if fem else Vector3(0.03, 0.025, 0.024)]]
	var best := -1.0
	for e in ell:
		var c: Vector3 = e[0]
		var r: Vector3 = e[1]
		var q := 1.0 - pow((x - c.x) / r.x, 2.0) - pow((y - c.y) / r.y, 2.0)
		if q > 0.0:
			best = maxf(best, c.z + r.z * sqrt(q))
	return best

## Плоская деталь на лице (шрам, краска, веснушка): тонкая пластинка, лежащая по поверхности
func _decal(m: Material, fem: bool, x: float, y: float, w: float, h: float, roll: float = 0.0) -> void:
	var z := _face_z(x, y, fem)
	if z < -0.5:
		return
	var e := 0.003
	var zx0 := _face_z(x - e, y, fem)
	var zx1 := _face_z(x + e, y, fem)
	var zy0 := _face_z(x, y - e, fem)
	var zy1 := _face_z(x, y + e, fem)
	var dx := clampf((zx1 - zx0) / (2.0 * e), -3.0, 3.0) if zx0 > -0.5 and zx1 > -0.5 else 0.0
	var dy := clampf((zy1 - zy0) / (2.0 * e), -3.0, 3.0) if zy0 > -0.5 and zy1 > -0.5 else 0.0
	var n := Vector3(-dx, -dy, 1.0).normalized()
	var b := Basis.looking_at(-n, Vector3.UP) * Basis(Vector3(0, 0, 1), roll)
	var sz := Vector3(w, h, 0.004)
	var key := "b%s,%s,%s" % [_k(sz.x), _k(sz.y), _k(sz.z)]
	var mesh: Mesh = _shapes.get(key)
	if mesh == null:
		var bm := BoxMesh.new()
		bm.size = sz
		mesh = bm
		_shapes[key] = mesh
	_put(head_pivot, key, mesh, m, Vector3(x, y, z) + n * 0.0006, b)

func _extras(L: Dictionary) -> void:
	var ap: Dictionary = L["app"]
	var hp := head_pivot
	var fem: bool = L["fem"]
	var sw := 0.092 if fem else 0.098
	var skin_c: Color = L["skin_c"]
	var hat_m := _cloth(Appearance.color(ap, "hat_c"))
	# головной убор
	match String(ap["head"]):
		"cap":
			_sp(hp, hat_m, Vector3(0, 0.178, -0.008), Vector3(sw + 0.01, 0.088, 0.117), Vector3.ZERO, true)
			_cy(hp, hat_m, Vector3(0, 0.181, 0.1), 0.072, 0.072, 0.01, Vector3(-0.12, 0, 0), 0.85, 14)
			_sp(hp, hat_m, Vector3(0, 0.266, -0.008), Vector3(0.012, 0.006, 0.012))
		"bandana":
			_sp(hp, hat_m, Vector3(0, 0.168, -0.012), Vector3(sw + 0.012, 0.096, 0.121), Vector3.ZERO, true)
			_sp(hp, hat_m, Vector3(0, 0.19, -0.122), Vector3(0.028, 0.024, 0.02))
			_bx(hp, hat_m, Vector3(0.012, 0.15, -0.135), Vector3(0.03, 0.07, 0.006), Vector3(0.25, 0, 0.2))
			_bx(hp, hat_m, Vector3(-0.014, 0.155, -0.132), Vector3(0.026, 0.06, 0.006), Vector3(0.3, 0, -0.25))
		"beanie":
			var knit := Tex.mat("fur", Appearance.color(ap, "hat_c"), false, 3.0, {"roughness": 0.95})
			_sp(hp, knit, Vector3(0, 0.172, -0.012), Vector3(sw + 0.014, 0.112, 0.125), Vector3.ZERO, true)
			_cy(hp, knit, Vector3(0, 0.186, -0.012), sw + 0.017, sw + 0.019, 0.042, Vector3.ZERO, 1.13, 16)
			_sp(hp, knit, Vector3(0, 0.292, -0.016), Vector3(0.03, 0.028, 0.03))
		"band":
			_cy(hp, hat_m, Vector3(0, 0.19, -0.012), 0.108, 0.108, 0.026, Vector3.ZERO, 1.1, 16)
			_sp(hp, hat_m, Vector3(0.0, 0.19, -0.133), Vector3(0.018, 0.016, 0.012))
			for s in [-1.0, 1.0]:
				_bx(hp, hat_m, Vector3(s * 0.014, 0.16, -0.136), Vector3(0.016, 0.055, 0.005), Vector3(0.2, 0, s * 0.3))
	# очки
	var gl := String(ap["glasses"])
	if gl != "none":
		var fr := Tex.color_mat(Color(0.1, 0.09, 0.085), {"roughness": 0.35, "metallic": 0.3})
		var lens := Tex.color_mat(Color(0.04, 0.05, 0.06), {"roughness": 0.06, "metallic": 0.6})
		for s in [-1.0, 1.0]:
			var c := Vector3(s * 0.036, 0.148, 0.113)
			match gl:
				"round":
					_tor(hp, fr, c, 0.0145, 0.0185, Vector3(PI / 2.0, 0, 0))
				"square":
					_bx(hp, fr, c + Vector3(0, 0.0135, 0), Vector3(0.04, 0.0045, 0.004))
					_bx(hp, fr, c + Vector3(0, -0.0125, 0), Vector3(0.04, 0.0035, 0.004))
					_bx(hp, fr, c + Vector3(0.019, 0, 0), Vector3(0.004, 0.027, 0.004))
					_bx(hp, fr, c + Vector3(-0.019, 0, 0), Vector3(0.004, 0.027, 0.004))
				"sun":
					_sp(hp, lens, c + Vector3(0, -0.001, -0.001), Vector3(0.02, 0.0155, 0.004))
					_bx(hp, fr, c + Vector3(0, 0.013, 0), Vector3(0.043, 0.005, 0.005))
			# дужка до уха
			_bx(hp, fr, Vector3(s * 0.08, 0.152, 0.052), Vector3(0.004, 0.004, 0.118), Vector3(0, -s * 0.33, 0))
		_bx(hp, fr, Vector3(0, 0.153, 0.115), Vector3(0.018, 0.004, 0.004))
	# шрам
	var scar := Tex.color_mat(skin_c.lerp(Color(0.88, 0.62, 0.6), 0.6), {"roughness": 0.4})
	match String(ap["scar"]):
		"cheek":
			_decal(scar, fem, 0.058, 0.118, 0.0065, 0.042, 0.45)
		"brow":
			_bx(hp, scar, Vector3(-0.043, 0.169, 0.1), Vector3(0.0055, 0.016, 0.006), Vector3(0, 0, -0.25))
			_decal(scar, fem, -0.045, 0.184, 0.005, 0.02, -0.25)
		"eye":
			_bx(hp, scar, Vector3(0.039, 0.169, 0.1), Vector3(0.0055, 0.016, 0.006), Vector3(0, 0, 0.15))
			_decal(scar, fem, 0.041, 0.186, 0.005, 0.022, 0.15)
			_decal(scar, fem, 0.033, 0.124, 0.005, 0.028, 0.15)
		"lip":
			_decal(scar, fem, 0.02, 0.097, 0.0045, 0.017, 0.25)
	# веснушки
	if bool(ap["freckles"]):
		var fk := Tex.color_mat(skin_c.darkened(0.28), {"roughness": 0.7})
		for f in [[0.03, 0.126], [0.043, 0.119], [0.055, 0.128], [0.04, 0.132], [0.064, 0.117], [0.05, 0.111], [0.017, 0.131]]:
			for s in [-1.0, 1.0]:
				_decal(fk, fem, s * float(f[0]) + s * 0.002 * float(int(f[0] * 1000.0) % 3), float(f[1]), 0.0048, 0.0048, 0.785)
	# раскраска
	var pm := Tex.color_mat(Appearance.color(ap, "paint_c"), {"roughness": 0.65})
	match String(ap["paint"]):
		"stripes":
			for s in [-1.0, 1.0]:
				_decal(pm, fem, s * 0.06, 0.127, 0.03, 0.0065, -s * 0.12)
				_decal(pm, fem, s * 0.06, 0.113, 0.03, 0.0065, -s * 0.12)
		"mask":
			_decal(pm, fem, 0.0, 0.152, 0.022, 0.026)
			for s in [-1.0, 1.0]:
				_decal(pm, fem, s * 0.071, 0.15, 0.028, 0.026)
				_decal(pm, fem, s * 0.036, 0.135, 0.032, 0.009)
				_decal(pm, fem, s * 0.036, 0.162, 0.03, 0.006)
		"dots":
			for s in [-1.0, 1.0]:
				for f in [[0.03, 0.125], [0.045, 0.12], [0.06, 0.126]]:
					_decal(pm, fem, s * float(f[0]), float(f[1]), 0.0085, 0.0085, 0.785)
			_decal(pm, fem, 0.0, 0.205, 0.009, 0.009, 0.785)
		"chin":
			_decal(pm, fem, 0.0, 0.069, 0.009, 0.028)
			for s in [-1.0, 1.0]:
				_decal(pm, fem, s * 0.017, 0.071, 0.006, 0.022, -s * 0.3)
	# татуировка
	var ink := Tex.color_mat(Color(0.13, 0.19, 0.3), {"roughness": 0.6})
	var k := 0.88 if fem else 1.0
	match String(ap["tattoo"]):
		"arm":
			_cy(arm_l, ink, Vector3(0, -0.42, 0.002), 0.0455 * k, 0.0455 * k, 0.008, Vector3.ZERO, 0.98, 14)
			_cy(arm_l, ink, Vector3(0, -0.455, 0.0), 0.0375 * k, 0.0375 * k, 0.008, Vector3.ZERO, 1.0, 14)
			_bx(arm_l, ink, Vector3(0.042 * k, -0.4375, 0.0), Vector3(0.004, 0.017, 0.017), Vector3(PI / 4.0, 0, 0))
		"hand":
			_bx(arm_r, ink, Vector3(0.003 - 0.021 * k - 0.0005, -0.612, 0.002), Vector3(0.003, 0.017, 0.017), Vector3(PI / 4.0, 0, 0))
		"neck":
			for rx in [0.55, -0.55]:
				_bx(hp, ink, Vector3(0.0478, 0.0, 0.008), Vector3(0.003, 0.034, 0.007), Vector3(rx, 0, 0))
			_bx(hp, ink, Vector3(0.0478, 0.0, 0.008), Vector3(0.003, 0.007, 0.03))
		"face":
			for r in [0.0, 1.05, -1.05]:
				_decal(ink, fem, 0.047, 0.121, 0.0038, 0.017, r)

## Предмет в правой руке (пустая строка — без оружия)
func set_weapon(weapon_id: String) -> void:
	for n in [weapon, quiver]:
		if n != null:
			for c in n.find_children("*", "MeshInstance3D", true, false):
				meshes.erase(c)
			n.queue_free()
	weapon = null
	quiver = null
	weapon_name = weapon_id
	if weapon_id == "":
		return
	# 0.21.1: модели в руках стали подробнее — у NPC их детали сливаются в один меш (собирается раз на вид оружия)
	weapon = Models.npc_weapon(weapon_id)
	weapon.position = Vector3(0, -0.62, 0.05)
	weapon.rotation.x = PI / 2.0 if Models.is_upright(weapon_id) else -PI / 2.0
	arm_r.add_child(weapon)
	for c in weapon.find_children("*", "MeshInstance3D", true, false):
		meshes.append(c)
	if weapon_id == "bow":
		# колчан со стрелами за спиной
		quiver = Node3D.new()
		quiver.position = Vector3(0.1, 0.4, -0.17)
		quiver.rotation.z = -0.35
		hips.add_child(quiver)
		_cyl(0.06, 0.05, 0.5, Tex.mat("leather", Color(0.6, 0.42, 0.26), false, 1.0), Vector3.ZERO, quiver, 10)
		var fm := Tex.color_mat(Color(0.92, 0.9, 0.85))
		var shaft := Tex.color_mat(Color(0.55, 0.4, 0.25))
		for i in 4:
			var o := Vector3((i % 2) * 0.04 - 0.02, 0.0, (i / 2) * 0.04 - 0.02)
			_cyl(0.004, 0.004, 0.12, shaft, o + Vector3(0, 0.29, 0), quiver, 4)
			_box(Vector3(0.024, 0.07, 0.003), fm, o + Vector3(0, 0.31, 0), quiver)

## Анимация: phase — фаза шага, speed — скорость, pose — normal/zombie/captive/sit, attack 0..1, dead 0..1+
func animate(phase: float, speed: float, pose: String, attack: float, dead: float, aim: bool) -> void:
	var k := minf(1.0, speed / 3.0)
	var sw := sin(phase) * k * 0.8
	leg_l.rotation.x = sw
	leg_r.rotation.x = -sw
	leg_l.position.y = HIP_Y
	leg_r.position.y = HIP_Y
	# колено сгибается, когда нога идёт вперёд (перенос), и чуть-чуть — под весом
	var kl := k * (0.08 + maxf(0.0, -cos(phase)) * 0.85)
	var kr := k * (0.08 + maxf(0.0, cos(phase)) * 0.85)
	if knee_l != null:
		knee_l.rotation.x = kl
		knee_r.rotation.x = kr
	# тело опускается в момент переноса ноги (на согнутом колене) и поднимается над опорной
	hips.position.y = HIP_Y - absf(sin(phase)) * k * 0.035
	hips.rotation = Vector3.ZERO
	if k > 0.5:
		hips.rotation.x = (k - 0.5) * 0.22   # на бегу корпус наклонён вперёд
	head_pivot.rotation = Vector3.ZERO
	body.position.z = 0.0         # 0.27: лёжа в жесте тело сдвинуто вперёд
	if dead <= 0.0 and pose != "downed" and body.rotation.x != 0.0:
		body.rotation.x = 0.0
		body.position.y = 0.0
	elif dead <= 0.0 and body.rotation.x == 0.0:
		body.position.y = 0.0     # после подскока в жесте
	match pose:
		"downed":
			# раненый ползёт: лежит ничком, тянется руками вперёд, голова приподнята
			body.rotation.x = -1.38
			body.position.y = 0.22
			var cr := sin(phase * 0.8) * (0.25 + k * 0.35)
			arm_l.rotation = Vector3(-2.7 + cr, 0, 0.25)
			arm_r.rotation = Vector3(-2.7 - cr, 0, -0.25)
			leg_l.rotation.x = cr * 0.5
			leg_r.rotation.x = -cr * 0.5
			head_pivot.rotation.x = -0.6
		"zombie":
			arm_l.rotation = Vector3(-1.45 + sin(phase * 0.5) * 0.15, 0, 0.1)
			arm_r.rotation = Vector3(-1.35 - sin(phase * 0.5) * 0.15 - attack * 0.8, 0, -0.1)
			head_pivot.rotation.z = sin(phase * 0.3) * 0.2
			hips.rotation.x = 0.15
		"captive":
			arm_l.rotation = Vector3(0.5, 0, -0.35)
			arm_r.rotation = Vector3(0.5, 0, 0.35)
			hips.rotation.x = 0.2
			head_pivot.rotation.x = 0.35
		"crouch":
			# присел на корточки (за укрытием, стрельба с колена): бёдра вперёд, колени согнуты; присядкой можно и идти
			var cw := sin(phase) * k * 0.35
			var hy := 0.55
			leg_l.position.y = hy
			leg_r.position.y = hy
			leg_l.rotation.x = -1.15 + cw
			leg_r.rotation.x = -0.95 - cw
			if knee_l != null:
				knee_l.rotation.x = 2.05 - cw * 0.5
				knee_r.rotation.x = 1.85 + cw * 0.5
			hips.position.y = hy
			hips.rotation.x = 0.32
			head_pivot.rotation.x = -0.25
			if aim:
				arm_r.rotation = Vector3(-1.8, 0, 0)
				arm_l.rotation = Vector3(-1.6, 0, -0.5)
			else:
				arm_l.rotation = Vector3(-0.5, 0, 0.1)
				arm_r.rotation = Vector3(-0.6 - attack * 2.0, 0, -0.1)
		"sit":
			leg_l.rotation.x = -1.4
			leg_r.rotation.x = -1.4
			leg_l.position.y = 0.5
			leg_r.position.y = 0.5
			if knee_l != null:
				knee_l.rotation.x = 1.4
				knee_r.rotation.x = 1.4
			hips.position.y = 0.5
			arm_l.rotation = Vector3(0.5, 0, -0.35)
			arm_r.rotation = Vector3(0.5, 0, 0.35)
			head_pivot.rotation.x = 0.4
		_:
			arm_l.rotation = Vector3(-sw * 0.8, 0, 0.05)
			if aim:
				arm_r.rotation = Vector3(-1.5, 0, 0)
				arm_l.rotation = Vector3(-1.3, 0, -0.5)
			else:
				arm_r.rotation = Vector3(sw * 0.8 - attack * 2.2, 0, -0.05)
	# 0.26: эмоция поверх позы (лёжа раненым и мёртвым — нет)
	var gest_on := gesture != "" and dead <= 0.0 and pose != "downed"
	if gest_on:
		Gestures.apply(self, gesture, gesture_t, pose != "sit")
	elif thumb != null and thumb.visible:
		thumb.visible = false
	# в жесте предмет из руки убран, потом возвращается
	if weapon != null:
		var wv := not gest_on or Gestures.envelope(gesture, gesture_t) < 0.35
		if weapon.visible != wv:
			weapon.visible = wv
	# факел: пламя всегда тянется вверх, дрожит, свет мерцает (как у факела в своих руках)
	if weapon_name == "torch" and weapon != null and weapon.is_inside_tree():
		var tm := Time.get_ticks_msec() / 1000.0 + float(get_instance_id() % 100)
		var fl := weapon.get_node_or_null("Flame") as Node3D
		if fl != null:
			var fs := Vector3(1.0 + sin(tm * 17.0) * 0.08, 1.0 + sin(tm * 11.0 + 1.3) * 0.16 + sin(tm * 23.0) * 0.06, 1.0 + cos(tm * 15.0) * 0.08) * 1.35
			fl.global_basis = Basis.from_scale(fs)
		var li := weapon.get_node_or_null("Light") as OmniLight3D
		if li != null:
			li.light_energy = 1.6 + sin(tm * 9.0) * 0.18 + sin(tm * 23.0 + 0.7) * 0.12
	# лук: при прицеливании древко вертикально, в опущенной руке — вдоль руки
	if weapon_name == "bow" and weapon != null:
		weapon.rotation.x = -PI / 2.0 if aim and (pose == "normal" or pose == "crouch") else 0.0
	if dead > 0.0:
		var t := minf(1.0, dead * 2.5)
		body.rotation.x = -t * PI / 2.0
		body.position.y = t * 0.15

## Начать эмоцию ("" — прервать)
func play_gesture(id: String) -> void:
	gesture = id if Gestures.has(id) else ""
	gesture_t = 0.0

## Время эмоции идёт; закончилась — обычная поза
func gesture_tick(dt: float) -> void:
	if gesture == "":
		return
	gesture_t += dt
	if gesture_t >= Gestures.dur(gesture):
		gesture = ""
		gesture_t = 0.0

## Большой палец: 1 — вверх, −1 — вниз, 0 — спрятан
func show_thumb(dir: int) -> void:
	if dir == 0:
		if thumb != null:
			thumb.visible = false
		return
	if thumb == null:
		var cm := CapsuleMesh.new()
		cm.radius = 0.014
		cm.height = 0.07
		cm.radial_segments = 8
		cm.rings = 2
		thumb = MeshInstance3D.new()
		thumb.mesh = cm
		thumb.material_override = hand_m if hand_m != null else Tex.color_mat(Color(0.86, 0.68, 0.52))
		thumb.rotation.x = PI / 2.0
		arm_r.add_child(thumb)
		meshes.append(thumb)
	thumb.visible = true
	thumb.position = Vector3(0, -0.6, 0.06 * float(dir))

func set_overlay(m: Material) -> void:
	for mi in meshes:
		if is_instance_valid(mi):
			mi.material_overlay = m
