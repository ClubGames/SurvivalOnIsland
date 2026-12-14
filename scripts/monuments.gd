@tool
class_name Monuments
extends RefCounted
## Сборка монументов из примитивов. Меши каждого монумента сливаются в один ArrayMesh (мало draw calls).
## Поверх кода монумент можно править в редакторе Godot: сцена scenes/monuments/<тип>.tscn (см. MonumentScene)
## заменяет геометрию, ящики и лампы из кода своими и добавляет любые свои узлы.

var world  # World
var mon: Dictionary
var root: Node3D
var body: StaticBody3D
var parts: Array = []        # [mesh, Transform3D, material]
var xf_stack: Array[Transform3D] = []
var xf := Transform3D.IDENTITY
# правка монумента в редакторе (MonumentScene): что из кода пропустить, потому что оно есть в сцене
var skip_geometry := false
var skip_crates := false
var skip_lamps := false
var preview := false          # предпросмотр в редакторе: без лута и мира
var crate_specs: Array = []   # [вид, Transform3D в координатах монумента, opts] — для переноса в сцену
var lamp_specs: Array = []    # [позиция, радиус, цвет, яркость]
var shape_specs: Array = []   # отдельные невидимые коллизии: [Shape3D, Transform3D]
var lamp_nodes: Array = []
var extra_nodes: Array = []   # узлы, добавленные из сцены монумента
var glass_on := false         # 0.24: стёкла в окнах (дома жилых деревень; у руин окна выбиты)

static var _box_cache := {}
## Автотест: детали без коллизии (для поиска «проходимых» дверей и стен) — [мир. трансформ, размер, тип, локально]
static var probe_on := false
static var probe: Array = []
## Автотест 0.23: дверные проёмы, куда должен проходить игрок — {mon, o (низ середины, мир), a (вдоль стены), n (нормаль), w, h}
static var doors: Array = []
static var _cyl_cache := {}

static func M(name: String) -> Material:
	match name:
		"planks": return Tex.mat("planks", Color.WHITE, true, 0.5)
		"rust": return Tex.mat("rust", Color.WHITE, true, 0.35, {"metallic": 0.35, "roughness": 0.75})
		"hull": return Tex.mat("metal", Color(0.26, 0.3, 0.35), true, 0.35, {"metallic": 0.15, "roughness": 0.75})     # 0.25: крашеная сталь (была пёстрая красная ржавчина)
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
		"stone": return Tex.mat("cobble", Color(1.05, 1.03, 1.0), true, 0.55)     # 0.30: бутовая кладка (была текстура скалы)
		"rock": return Tex.mat("rock", Color(0.6, 0.6, 0.58), true, 0.6)
		"shingles": return Tex.mat("shingles", Color.WHITE, true, 0.45)
		"bark": return Tex.mat("bark", Color.WHITE, true, 0.6)
		"wood_dark": return Tex.mat("planks", Color(0.55, 0.42, 0.32), true, 0.5)
		"wood_light": return Tex.mat("planks", Color(1.0, 0.92, 0.8), true, 0.5)
		"window": return Tex.color_mat(Color(0.1, 0.13, 0.17), {"roughness": 0.15, "metallic": 0.2})
		"lamp": return Tex.color_mat(Color(1.0, 0.85, 0.55), {"emission": Color(1.0, 0.72, 0.38), "emission_energy": 2.5})
		"screen": return Tex.color_mat(Color(0.3, 0.9, 0.5), {"emission": Color(0.2, 0.9, 0.45), "emission_energy": 1.6})
		"dirt": return Tex.mat("sand", Color(0.66, 0.54, 0.4), true, 0.35)
		"gravel": return Tex.mat("rock", Color(0.88, 0.85, 0.8), true, 0.9)
		"tarmac": return Tex.mat("concrete", Color(0.42, 0.42, 0.44), true, 0.25)
		"rope": return Tex.color_mat(Color(0.72, 0.6, 0.42), {"roughness": 1.0})
		"net": return Tex.mat("cloth", Color(0.42, 0.5, 0.42), false, 3.0, {"double": true})
		"steel": return Tex.mat("metal", Color(0.62, 0.64, 0.68), true, 0.5, {"metallic": 0.45, "roughness": 0.45})
		"olive": return Tex.mat("metal", Color(0.45, 0.5, 0.32), true, 0.5, {"metallic": 0.25, "roughness": 0.7})
		"bone": return Tex.color_mat(Color(0.92, 0.88, 0.78), {"roughness": 0.7})
		"leaves": return Tex.mat("leaves", Color(0.62, 0.8, 0.45), true, 0.8)
		"crate": return Tex.mat("crate", Color.WHITE, false, 1.0)
		"mil_crate": return Tex.mat("military", Color.WHITE, false, 1.0)
		"cloth_red": return Tex.mat("cloth", Color(0.75, 0.2, 0.15), false, 1.0, {"double": true})
		"cloth_dark": return Tex.mat("cloth", Color(0.12, 0.1, 0.09), false, 1.0, {"double": true})
		"yellow": return Tex.mat("concrete", Color(0.95, 0.78, 0.15), true, 0.3)
		"soot": return Tex.color_mat(Color(0.08, 0.07, 0.06), {"roughness": 1.0})
		"fish": return Tex.color_mat(Color(0.78, 0.55, 0.3), {"roughness": 0.5})
		"crop": return Tex.mat("leaves", Color(0.55, 0.85, 0.35), true, 1.2)
		"soil": return Tex.mat("soil", Color.WHITE, true, 0.5)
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
	# 0.25: мелочи без коллизии (меньше ~0.9 м по диагонали) — отдельным мешем, который вдали не рисуется
	# (ни сам, ни в тени): в деревнях их сотни, а издалека их всё равно не видно
	var big: Array = []
	var small: Array = []
	for p in parts:
		if not preview and not bool(p[3]) and _part_diag(p) < 0.9:
			small.append(p)
		else:
			big.append(p)
	if small.size() < 30:
		big = parts
		small = []
	var mi := MeshInstance3D.new()
	mi.mesh = Models.merge(big)
	root.add_child(mi)
	if not small.is_empty():
		var md := MeshInstance3D.new()
		md.name = "Details"
		md.mesh = Models.merge(small)
		md.visibility_range_end = 85.0
		md.visibility_range_end_margin = 10.0
		root.add_child(md)
	parts.clear()

static func _part_diag(p: Array) -> float:
	var ab: AABB = (p[0] as Mesh).get_aabb()
	var t: Transform3D = p[1]
	return (ab.size * t.basis.get_scale()).length()

# ---------- трансформации ----------
func push(pos: Vector3, ry: float, rz: float = 0.0, rx: float = 0.0) -> void:
	xf_stack.append(xf)
	xf = xf * Transform3D(Basis.from_euler(Vector3(rx, ry, rz)), pos)

func pop() -> void:
	xf = xf_stack.pop_back()

func wpos(lx: float, ly: float, lz: float) -> Vector3:
	return root.transform * Vector3(lx, ly, lz)

## Место для сюжета (0.20): мир запоминает точку, сюжет потом кладёт туда свою вещь
func story_spot(k: String, v) -> void:
	if not preview and world.get("story_spots") != null:
		world.story_spots[k] = v

## Мировая точка в текущей локальной системе (внутри push/pop)
func _xw(lx: float, ly: float, lz: float) -> Vector3:
	return root.transform * (xf * Vector3(lx, ly, lz))

# ---------- примитивы ----------
static func box_mesh(size: Vector3) -> BoxMesh:
	var k := str(size)
	if not _box_cache.has(k):
		_box_cache[k] = Models.box(size)
	return _box_cache[k]

## Насколько уходят в землю детали, стоящие на земле монумента: на неровном рельефе стены
## и столбы не висят в воздухе, а «врастают» в грунт (opts sink — своя глубина, 0 — не углублять)
const SINK := 1.0

## Деталь стоит на земле монумента: текущая система координат не поднята и не наклонена
func _on_ground(ly: float) -> bool:
	return absf(ly + xf.origin.y) < 0.02 and xf.basis.y.is_equal_approx(Vector3.UP)

func box(w: float, hh: float, d: float, lx: float, ly: float, lz: float, m: Material, o: Dictionary = {}) -> void:
	var rot := Vector3(o.get("rx", 0.0), o.get("ry", 0.0), o.get("rz", 0.0))
	var sink: float = o.get("sink", SINK if hh >= 0.3 else 0.0)
	if sink > 0.0 and rot.x == 0.0 and rot.z == 0.0 and _on_ground(ly):
		hh += sink
		ly -= sink
	var t := xf * Transform3D(Basis.from_euler(rot), Vector3(lx, ly + hh / 2.0, lz))
	var collide: bool = o.get("collide", (rot.x == 0.0 and rot.z == 0.0) or o.get("force_collide", false))
	# 4-й элемент — твёрдая ли деталь (при переносе в сцену коллизия строится по ней самой)
	parts.append([box_mesh(Vector3(w, hh, d)), t, m, collide])
	if probe_on and not collide and not preview:
		probe.append([root.transform * t, Vector3(w, hh, d), String(mon["type"]), t.origin])
	if collide:
		var sh := BoxShape3D.new()
		sh.size = Vector3(w, hh, d)
		_add_shape(sh, t)

## Отдельная невидимая коробка-коллизия
func _box_shape(size: Vector3, t: Transform3D) -> void:
	var sh := BoxShape3D.new()
	sh.size = size
	shape_specs.append([sh, t])
	_add_shape(sh, t)

func _add_shape(sh: Shape3D, t: Transform3D) -> void:
	if skip_geometry:
		return
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.transform = t
	body.add_child(cs)

func collider_box(size: Vector3, center: Vector3, ry: float = 0.0) -> void:
	_box_shape(size, xf * Transform3D(Basis.from_euler(Vector3(0, ry, 0)), center))

## Запомнить проём для проверки проходимости (только в автотесте): lc — низ середины проёма (локально),
## along — направление стены, w — ширина, h — высота в свету (99 — сверху открыто)
func _reg_door(lc: Vector3, w: float, h: float, along: Vector3 = Vector3.RIGHT) -> void:
	if not probe_on or preview or skip_geometry or String(mon.get("type", "")) == "loose":
		return
	var a: Vector3 = root.transform.basis * (xf.basis * along)
	a.y = 0.0
	a = a.normalized()
	doors.append({"mon": String(mon.get("name", mon["type"])), "o": root.transform * (xf * lc), "a": a, "n": a.cross(Vector3.UP).normalized(),
		"w": w, "h": h, "lp": xf * lc})

func cyl(rt: float, rb: float, hh: float, lx: float, ly: float, lz: float, m: Material, o: Dictionary = {}) -> void:
	var seg: int = o.get("seg", 12)
	var k := "%s|%s|%s|%s" % [rt, rb, hh, seg]
	if not _cyl_cache.has(k):
		_cyl_cache[k] = Models.cyl(rt, rb, hh, seg)
	var rot := Vector3(o.get("rx", 0.0), o.get("ry", 0.0), o.get("rz", 0.0))
	var sink: float = o.get("sink", SINK if hh >= 0.3 else 0.0)
	if sink > 0.0 and not o.has("center") and rot.x == 0.0 and rot.z == 0.0 and _on_ground(ly):
		hh += sink
		ly -= sink
		k = "%s|%s|%s|%s" % [rt, rb, hh, seg]
		if not _cyl_cache.has(k):
			_cyl_cache[k] = Models.cyl(rt, rb, hh, seg)
	var t := xf * Transform3D(Basis.from_euler(rot), Vector3(lx, ly + hh / 2.0, lz))
	if o.has("center"):
		t = xf * Transform3D(Basis.from_euler(rot), o["center"])
	var collide: bool = o.get("collide", rot.x == 0.0 and rot.z == 0.0)
	parts.append([_cyl_cache[k], t, m, collide])
	if probe_on and not collide and not preview:
		probe.append([root.transform * t, Vector3(maxf(rt, rb) * 2.0, hh, maxf(rt, rb) * 2.0), String(mon["type"]) + " (цилиндр)", t.origin])
	if collide:
		var sh := CylinderShape3D.new()
		sh.radius = maxf(rt, rb)
		sh.height = hh
		_add_shape(sh, t)

func mesh_part(mesh: Mesh, t: Transform3D, m: Material) -> void:
	parts.append([mesh, xf * t, m, false])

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
	if hh >= 1.5:
		_reg_door(Vector3(lx, ly, lz), gap, gap_h if hh > gap_h else 99.0)

func wall_z(L: float, hh: float, t: float, lx: float, ly: float, lz: float, m: Material, gap: float = 0.0, gap_h: float = 2.3) -> void:
	if gap <= 0.0:
		box(t, hh, L, lx, ly, lz, m)
		return
	var side := (L - gap) / 2.0
	box(t, hh, side, lx, ly, lz - gap / 2.0 - side / 2.0, m)
	box(t, hh, side, lx, ly, lz + gap / 2.0 + side / 2.0, m)
	if hh > gap_h:
		box(t, hh - gap_h, gap, lx, ly + gap_h, lz, m)
	if hh >= 1.5:
		_reg_door(Vector3(lx, ly, lz), gap, gap_h if hh > gap_h else 99.0, Vector3.BACK)

## Контейнеры по ценности: бочка < ящик < сундук < военный ящик (Items.roll_loot)
const CRATE_NAMES := {"sunken": "Затонувший сундук", "islet": "Тайник", "barrel": "Бочка", "wood": "Ящик", "chest": "Сундук", "military": "Военный ящик", "wreck": "Ящик с корабля", "cave": "Ящик шахтёров", "cave_chest": "Сундук шахтёров", "expedition": "Сундук экспедиции", "deep_cache": "Тайник в тупике",
	"elite": "Запертый ящик", "card_green": "Кейс смотрителя", "card_blue": "Кейс связиста", "card_red": "Кейс офицера"}
const CRATE_RESPAWN := {"sunken": 1500.0, "cave": 900.0, "cave_chest": 1500.0, "expedition": 1800.0, "deep_cache": 1500.0, "islet": 1500.0, "barrel": 300.0, "wood": 420.0, "chest": 540.0, "military": 720.0, "elite": 1200.0,
	"card_green": 900.0, "card_blue": 900.0, "card_red": 900.0}
## Размер коллизии контейнера
static func crate_size(kind: String) -> Vector3:
	match kind:
		"barrel":
			return Vector3(0.72, 0.95, 0.72)
		"military":
			return Vector3(1.2, 0.62, 0.62)
		"chest":
			return Vector3(1.0, 0.8, 0.64)
		"elite":
			return Vector3(1.16, 0.66, 0.7)
		"case_green", "case_blue", "case_red":
			return Vector3(0.74, 0.25, 0.52)
	return Vector3(1.0, 0.72, 0.72)

## Модель контейнера подбирается по ценности: кейсы с картами — алюминиевые чемоданчики, лучшая добыча — чёрный ящик
## с красными полосами. kind — вид из кода/сцены, loot — таблица лута
static func model_kind(kind: String, loot: String) -> String:
	if loot.begins_with("card_"):
		return "case_" + loot.substr(5)
	if loot == "elite":
		return "elite"
	return kind

## Ящик с лутом (интерактивный объект)
func crate(kind: String, lx: float, lz: float, ly: float = 0.0, ry: float = 0.0, opts: Dictionary = {}) -> Dictionary:
	var t := xf * Transform3D(Basis.from_euler(Vector3(0, ry, 0)), Vector3(lx, ly, lz))
	crate_specs.append([kind, t, opts])
	if skip_crates:
		return {}
	# ящики, добавленные в 0.23, создаются после всех старых объектов мира: номера и отпечаток мира для старых сохранений прежние
	if opts.get("late", false) and world.get("late_spawns") != null:
		(world.late_spawns as Array).append([self, kind, t, opts])  # массив держит строителя живым (Callable — нет)
		return {}
	return crate_at(kind, t, opts)

## Контейнер в точке t (координаты монумента)
func crate_at(kind: String, t: Transform3D, opts: Dictionary = {}) -> Dictionary:
	# вариант модели (деревянная бочка или ржавая железная) — от места, чтобы у всех игроков совпадал
	var wp: Vector3 = root.transform * t.origin
	var loot_kind: String = opts.get("loot", kind)
	if loot_kind == "" or loot_kind == "same":
		loot_kind = kind
	if kind.begins_with("case_") and not opts.has("loot"):
		loot_kind = "card_" + kind.substr(5)
	kind = model_kind(kind, loot_kind)
	var node := Models.crate(kind, absi(int(wp.x * 7.0) + int(wp.z * 13.0)) % 2)
	node.transform = t
	root.add_child(node)
	if preview:
		return {}
	var size := crate_size(kind)
	var hh := size.y
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = t * Transform3D(Basis.IDENTITY, Vector3(0, hh / 2.0, 0))
	body.add_child(cs)
	var gpos: Vector3 = root.transform * (t * Vector3(0, hh * 0.6, 0))
	var cont := {
		"type": "container", "kind": loot_kind, "name": String(opts.get("name", CRATE_NAMES.get(loot_kind, "Ящик"))), "node": node,
		"pos": gpos, "items": Inv.from_dict(Items.roll_loot(loot_kind), 12), "respawn": 0.0 if opts.get("no_respawn", false) else float(CRATE_RESPAWN.get(loot_kind, 420.0)),
		"timer": 0.0, "empty": false, "cs": cs, "model": kind,
	}
	# одиночный контейнер в глуши: после того как его опустошат, появится в другом месте (World.relocate_loose)
	if String(mon["type"]) == "loose":
		cont["loose"] = true
		cont["mroot"] = root
		cont["lmon"] = mon
	# запертый ящик: сначала взлом (секунды), во время взлома к нему идут враги
	if float(opts.get("hack", 0.0)) > 0.0:
		cont["hack"] = float(opts["hack"])
		cont["hack_state"] = 0
		cont["hack_t"] = 0.0
		cont["mon"] = mon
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

## Сторожевая вышка: площадка на высоте hh, стенки с трёх сторон. ry — поворот (открытая сторона — локальная +X),
## with_ladder — приставная лестница к открытой стороне (у блокпоста вместо неё сходни)
func tower(lx: float, lz: float, hh: float = 4.5, ry: float = 0.0, with_ladder: bool = true) -> void:
	push(Vector3(lx, 0, lz), ry)
	_tower(0.0, 0.0, hh)
	if with_ladder:
		ladder(1.5, 0.0, 0.0, hh + 0.2, PI / 2.0, M("wood_dark"), 1.0, 2.0)
	pop()

func _tower(lx: float, lz: float, hh: float) -> void:
	var wood := M("planks")
	for dd: Vector2 in [Vector2(-1.2, -1.2), Vector2(1.2, -1.2), Vector2(-1.2, 1.2), Vector2(1.2, 1.2)]:
		box(0.2, hh + 2.0, 0.2, lx + dd.x, 0, lz + dd.y, wood)
	box(2.8, 0.2, 2.8, lx, hh, lz, wood)
	# ограждение площадки твёрдое: с вышки не выпасть и сквозь доски не пройти
	box(2.8, 0.9, 0.1, lx, hh + 0.2, lz - 1.35, wood)
	box(2.8, 0.9, 0.1, lx, hh + 0.2, lz + 1.35, wood)
	box(0.1, 0.9, 2.8, lx - 1.35, hh + 0.2, lz, wood)
	box(3.2, 0.15, 3.2, lx, hh + 2.0, lz, M("thatch"), {"collide": false})

func label(n: String) -> void:
	mon["name"] = String(mon.get("title", n))

# =================== Детали: стены с окнами, крыши, дома ===================
## Тонкая «заплатка» земли: тропинки, площадки, гарь
func ground(w: float, d: float, lx: float, lz: float, m: Material, ry: float = 0.0) -> void:
	box(w, 0.04, d, lx, 0.0, lz, m, {"collide": false, "ry": ry})

## Стена вдоль X с проёмами. openings: [[центр, ширина, низ, верх], ...] (низ 0 — дверь)
func wall_open(L: float, hh: float, t: float, lx: float, ly: float, lz: float, m: Material, openings: Array, frame: Material = null) -> void:
	var x0 := -L / 2.0
	var ops := openings.duplicate()
	ops.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	for op in ops:
		var c: float = op[0]
		var w: float = op[1]
		var b: float = op[2]
		var tp: float = op[3]
		var a0 := c - w / 2.0
		if a0 - x0 > 0.01:
			box(a0 - x0, hh, t, lx + (x0 + a0) / 2.0, ly, lz, m)
		if b > 0.01:
			box(w, b, t, lx + c, ly, lz, m)
		if tp < hh - 0.01:
			box(w, hh - tp, t, lx + c, ly + tp, lz, m)
		if b <= 0.35 and w >= 0.5 and minf(tp, hh) - b >= 1.5:
			_reg_door(Vector3(lx + c, ly + b, lz), w, (tp if tp < hh - 0.01 else 99.0) - b)
		if frame != null:
			box(w + 0.16, 0.08, t + 0.06, lx + c, ly + tp, lz, frame, {"collide": false})
			for sd: float in [-1.0, 1.0]:
				box(0.08, tp - b, t + 0.06, lx + c + sd * (w / 2.0 + 0.04), ly + b, lz, frame, {"collide": false})
			if b > 0.01:
				box(w + 0.2, 0.07, t + 0.16, lx + c, ly + b - 0.07, lz, frame, {"collide": false})
				if glass_on:
					box(w, tp - b, 0.03, lx + c, ly + b, lz, M("window"), {"collide": false})
				box(0.05, tp - b, t * 0.4, lx + c, ly + b, lz, frame, {"collide": false})
				box(w, 0.05, t * 0.4, lx + c, ly + (b + tp) / 2.0, lz, frame, {"collide": false})
		x0 = c + w / 2.0
	if L / 2.0 - x0 > 0.01:
		box(L / 2.0 - x0, hh, t, lx + (x0 + L / 2.0) / 2.0, ly, lz, m)

## То же вдоль Z (центры проёмов отсчитываются по +Z)
func wall_open_z(L: float, hh: float, t: float, lx: float, ly: float, lz: float, m: Material, openings: Array, frame: Material = null) -> void:
	var ops: Array = []
	for op in openings:
		ops.append([-float(op[0]), op[1], op[2], op[3]])
	push(Vector3(lx, ly, lz), PI / 2.0)
	wall_open(L, hh, t, 0, 0, 0, m, ops, frame)
	pop()

## Двускатная крыша с коньком вдоль X; ly — высота стен
func roof_gable(w: float, d: float, rise: float, ly: float, m: Material, gable: Material = null, over: float = 0.45, trim: Material = null) -> void:
	var a := atan2(rise, d / 2.0)
	var L := (d / 2.0 + over) / cos(a)
	var tm: Material = trim if trim != null else M("wood_dark")
	for sd: float in [1.0, -1.0]:
		var cy := ly + rise - sin(a) * L / 2.0 + 0.05
		var cz := cos(a) * L / 2.0 * sd
		box(w + over * 2.0, 0.14, L, 0, cy - 0.07, cz, m, {"rx": a * sd, "collide": false})
		# 0.24: причелины по торцам и подзор по свесу — крыша не выглядит плоской плитой
		for ex: float in [-1.0, 1.0]:
			box(0.09, 0.26, L + 0.04, ex * (w / 2.0 + over + 0.02), cy - 0.12, cz, tm, {"rx": a * sd, "collide": false})
		box(w + over * 2.0 + 0.1, 0.18, 0.06, 0, cy - 0.07 - sin(a) * L / 2.0 - 0.1, sd * (d / 2.0 + over) + sd * 0.02, tm, {"collide": false})
	# «коньки» — скрещённые доски над торцами конька
	for ex: float in [-1.0, 1.0]:
		for k: float in [-1.0, 1.0]:
			box(0.07, 0.07, 0.75, ex * (w / 2.0 + over + 0.02), ly + rise + 0.05, k * 0.2, tm, {"rx": -k * 0.75, "collide": false})
	box(w + over * 2.0 + 0.1, 0.16, 0.22, 0, ly + rise - 0.02, 0, M("wood_dark"), {"collide": false})
	if gable != null:
		var pr := PrismMesh.new()
		pr.size = Vector3(w, rise, 0.16)
		for sd: float in [1.0, -1.0]:
			mesh_part(pr, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(sd * w / 2.0, ly + rise / 2.0, 0)), gable)
	# грубый коллайдер крыши, чтобы сквозь неё не стреляли
	collider_box(Vector3(w, rise * 0.6, d * 0.7), Vector3(0, ly + rise * 0.3, 0))

## Дом: стены с дверью и окнами, двускатная крыша, мебель внутри.
## o: lift (сваи), door_w, porch, chimney, interior, flat (плоская крыша), rise, frame, gable
func house(hx: float, hz: float, ry: float, w: float, d: float, hh: float, wall_m: Material, roof_m: Material, o: Dictionary = {}) -> void:
	var lift: float = o.get("lift", 0.0)
	push(Vector3(hx, lift, hz), ry)
	var t := 0.2
	var fr: Material = o.get("frame", M("wood_dark"))
	# 0.23: проём не уже 1.2 м и не ниже 2.25 м (при высоте стен от 2.5 м) — игрок с запасом проходит в полный рост
	var dw: float = maxf(1.2, float(o.get("door_w", 1.3)))
	var front: Array = [[0.0, dw, 0.0, minf(2.25, hh - 0.25)]]
	if w >= 4.0 and dw < 2.0:
		front.append([-w * 0.31, 0.85, 1.0, 1.85])
		front.append([w * 0.31, 0.85, 1.0, 1.85])
	glass_on = o.get("glass", false)
	wall_open(w, hh, t, 0, 0, d / 2.0 - t / 2.0, wall_m, front, fr)
	wall_open(w, hh, t, 0, 0, -d / 2.0 + t / 2.0, wall_m, [[w * 0.2, 1.0, 1.0, 1.85]] if w >= 4.0 else [], fr)
	var side: Array = [[0.0, 0.85, 1.0, 1.85]] if d >= 3.5 else []
	wall_open_z(d - t * 2.0, hh, t, -w / 2.0 + t / 2.0, 0, 0, wall_m, side, fr)
	wall_open_z(d - t * 2.0, hh, t, w / 2.0 - t / 2.0, 0, 0, wall_m, side, fr)
	glass_on = false
	box(w - 0.1, 0.12, d - 0.1, 0, 0, 0, M("planks"))
	# каменный цоколь уходит в землю: дом не висит над склоном
	if lift <= 0.0:
		box(w + 0.24, 1.25, d + 0.24, 0, -1.1, 0, o.get("plinth", M("stone")), {"collide": false})
	# 0.24: ставни, ящики с цветами под окнами, фонарь у двери
	if o.has("shutter"):
		var shm := tinted("planks", o["shutter"])
		if w >= 4.0 and dw < 2.0:
			for sx: float in [-1.0, 1.0]:
				_shutters_x(sx * w * 0.31, d / 2.0 + 0.03, 0.85, w, shm)
			_shutters_x(w * 0.2, -d / 2.0 - 0.03, 1.0, w, shm)
		if d >= 3.5:
			for sx: float in [-1.0, 1.0]:
				push(Vector3(sx * (w / 2.0 + 0.03), 0, 0), sx * PI / 2.0)
				_shutters_x(0.0, 0.0, 0.85, d, shm)
				pop()
	if o.get("flowers", false) and w >= 4.0 and dw < 2.0:
		var fcols := [Color(0.9, 0.2, 0.25), Color(0.98, 0.85, 0.2), Color(0.95, 0.5, 0.75), Color(0.97, 0.97, 0.95), Color(0.6, 0.35, 0.85)]
		for sx: float in [-1.0, 1.0]:
			var fx := sx * w * 0.31
			box(0.95, 0.16, 0.22, fx, 0.8, d / 2.0 + 0.13, fr, {"collide": false})
			box(0.85, 0.07, 0.15, fx, 0.96, d / 2.0 + 0.13, M("leaves"), {"collide": false})
			for k in 5:
				var fc: Color = fcols[(k + int(absf(hx * 3.0 + hz))) % fcols.size()]
				mesh_part(Models.sphere(0.065, 6, 4), Transform3D(Basis.IDENTITY, Vector3(fx - 0.34 + k * 0.17, 1.07, d / 2.0 + 0.13 + (0.03 if k % 2 else -0.03))), Tex.color_mat(fc, {"roughness": 0.8}))
	if o.get("lantern", false) and dw < 2.0:
		var lx2 := dw / 2.0 + 0.32
		box(0.05, 0.05, 0.22, lx2, 2.22, d / 2.0 + 0.1, M("dark"), {"collide": false})
		box(0.15, 0.22, 0.15, lx2, 1.98, d / 2.0 + 0.22, M("lamp"), {"collide": false})
		box(0.2, 0.05, 0.2, lx2, 2.2, d / 2.0 + 0.22, M("dark"), {"collide": false})
	# угловые брёвна
	for cx: float in [-w / 2.0, w / 2.0]:
		for cz: float in [-d / 2.0, d / 2.0]:
			box(0.26, hh, 0.26, cx, 0, cz, fr)
	if o.get("flat", false):
		box(w + 0.6, 0.22, d + 0.6, 0, hh, 0, roof_m)
		box(w + 0.7, 0.3, 0.12, 0, hh + 0.2, d / 2.0 + 0.3, fr, {"collide": false})
	else:
		var rise: float = o.get("rise", minf(2.2, d * 0.42))
		roof_gable(w, d, rise, hh, roof_m, o.get("gable", wall_m), float(o.get("over", 0.45)), o.get("trim", fr))
	if o.get("chimney", false):
		box(0.65, hh + 1.6, 0.65, w * 0.3, 0, -d * 0.25, M("stone"))
		box(0.8, 0.15, 0.8, w * 0.3, hh + 1.6, -d * 0.25, M("stone"), {"collide": false})
	# приоткрытая дверь (no_leaf — в проёме своя дверь, например стальная с ключ-картой)
	if dw < 2.0 and not o.get("no_leaf", false):
		# створка распахнута к стене и без коллизии: не загораживает проход ни игроку, ни жителям
		var ang := 1.5
		var door_m: Material = tinted("planks", o["door_c"]) if o.has("door_c") else M("wood_dark")
		box(dw - 0.08, 2.0, 0.06, -dw / 2.0 + cos(ang) * (dw / 2.0), 0.12, d / 2.0 + 0.04 + sin(ang) * (dw / 2.0), door_m, {"ry": -ang, "collide": false})
	if o.get("porch", false):
		box(w, 0.14, 1.7, 0, 0, d / 2.0 + 0.85, M("planks"))
		for sd: float in [-1.0, 1.0]:
			box(0.14, hh - 0.2, 0.14, sd * (w / 2.0 - 0.15), 0, d / 2.0 + 1.6, fr)
		box(w + 0.3, 0.1, 2.0, 0, hh - 0.25, d / 2.0 + 0.95, roof_m, {"rx": 0.18, "collide": false})
		bench(w * 0.3, d / 2.0 + 1.2, 0.0, 1.4)
		# 0.24: перила веранды по бокам и у края (посередине — проход к двери)
		for sd: float in [-1.0, 1.0]:
			var rxp := sd * (w / 2.0 - 0.15)
			box(0.06, 0.06, 1.55, rxp, 0.95, d / 2.0 + 0.82, fr, {"collide": false})
			box(w / 2.0 - 1.05, 0.06, 0.06, sd * (w / 4.0 + 0.375), 0.95, d / 2.0 + 1.6, fr, {"collide": false})
			for k in 4:
				box(0.05, 0.8, 0.05, rxp, 0.14, d / 2.0 + 0.25 + k * 0.42, fr, {"collide": false})
	if o.get("interior", true):
		_interior(w, d, o.get("kind", "home"))
	# дом, где жители прячутся ночью и по тревоге: точка у двери и точка внутри
	if lift <= 0.3 and dw < 2.0 and o.get("interior", true):
		if not mon.has("houses"):
			mon["houses"] = []
		(mon["houses"] as Array).append({"out": _xw(0, 0, d / 2.0 + 1.5), "door": _xw(0, 0, d / 2.0 - 0.3), "in": _xw(-0.4, 0, 0.3)})
	if lift > 0.0:
		for cx: float in [-w / 2.0 + 0.2, 0.0, w / 2.0 - 0.2]:
			for cz: float in [-d / 2.0 + 0.2, d / 2.0 - 0.2]:
				cyl(0.14, 0.16, lift + 6.0, cx, -lift - 6.0, cz, M("wood_dark"), {"seg": 7})
	pop()

## Пара ставен по бокам окна шириной wwin (центр cx, наружная плоскость стены z); wl — длина стены (ставни не наезжают на углы)
func _shutters_x(cx: float, z: float, wwin: float, wl: float, m: Material) -> void:
	var room := wl / 2.0 - 0.14 - (absf(cx) + wwin / 2.0 + 0.04)
	var sw := clampf(room, 0.2, wwin * 0.45)
	for sd: float in [-1.0, 1.0]:
		var sx := cx + sd * (wwin / 2.0 + 0.04 + sw / 2.0)
		box(sw, 0.95, 0.04, sx, 0.95, z, m, {"collide": false})
		for yy: float in [1.1, 1.6]:
			box(sw * 0.9, 0.05, 0.02, sx, yy, z + signf(z + 0.0001) * 0.03, M("dark"), {"collide": false})

func _interior(w: float, d: float, kind: String) -> void:
	var wd := M("wood_dark")
	match kind:
		"home":
			# кровать у задней стены, стол со стульями, полка
			box(0.95, 0.42, 1.9, -w / 2.0 + 0.7, 0.12, -d / 2.0 + 1.2, wd)
			box(0.85, 0.12, 1.8, -w / 2.0 + 0.7, 0.54, -d / 2.0 + 1.2, Tex.mat("cloth", Color(0.75, 0.68, 0.55), false, 2.0), {"collide": false})
			box(0.5, 0.12, 0.35, -w / 2.0 + 0.7, 0.66, -d / 2.0 + 0.45, Tex.mat("cloth", Color(0.92, 0.9, 0.85), false, 2.0), {"collide": false})
			table(w / 2.0 - 1.0, -0.2, 0.0)
			chair(w / 2.0 - 1.0, 0.5, PI)
			chair(w / 2.0 - 1.75, -0.2, PI / 2.0)
			shelf(w / 2.0 - 0.3, -d / 2.0 + 0.9, -PI / 2.0)
		"store":
			for i in 3:
				crate_deco(-w / 2.0 + 0.7 + i * 0.95, -d / 2.0 + 0.6, 0.12, 0.05 * i)
			crate_deco(-w / 2.0 + 1.1, -d / 2.0 + 0.6, 0.82, 0.3)
			barrel_deco(w / 2.0 - 0.6, -d / 2.0 + 0.6, 0.12)
			barrel_deco(w / 2.0 - 0.6, -d / 2.0 + 1.4, 0.12)
			shelf(-w / 2.0 + 0.3, 0.6, PI / 2.0)
		"armory":
			# оружейные стойки вдоль стен и ящики с патронами
			for sd: float in [-1.0, 1.0]:
				box(0.25, 1.8, d - 1.2, sd * (w / 2.0 - 0.35), 0.12, -0.2, M("olive"), {"collide": false})
				for k in 4:
					box(0.06, 1.1, 0.12, sd * (w / 2.0 - 0.5), 0.5, -d / 2.0 + 0.9 + k * 0.55, M("dark"), {"collide": false, "rz": sd * 0.12})
				collider_box(Vector3(0.5, 1.8, d - 1.2), Vector3(sd * (w / 2.0 - 0.4), 1.0, -0.2))
			crate_deco(0.0, -d / 2.0 + 0.55, 0.12, 0.0, true)
			crate_deco(0.0, -d / 2.0 + 0.55, 0.74, 0.2, true)
		"office":
			table(-w / 2.0 + 1.0, -d / 2.0 + 0.7, 0.0, true)
			chair(-w / 2.0 + 1.0, -d / 2.0 + 1.35, 0.0)
			shelf(w / 2.0 - 0.3, -0.3, -PI / 2.0)
			box(1.4, 0.9, 0.03, 0.4, 1.2, -d / 2.0 + 0.22, Tex.mat("canvas", Color(0.95, 0.9, 0.7), false, 1.0), {"collide": false})
			box(0.8, 0.42, 1.9, w / 2.0 - 0.6, 0.12, d / 2.0 - 1.4, M("olive"))

# =================== Реквизит ===================
func table(lx: float, lz: float, ry: float, gear: bool = false) -> void:
	var wd := M("wood_dark")
	push(Vector3(lx, 0.12, lz), ry)
	box(1.2, 0.07, 0.75, 0, 0.72, 0, M("wood_light"))
	for sx: float in [-0.52, 0.52]:
		for sz: float in [-0.3, 0.3]:
			box(0.07, 0.72, 0.07, sx, 0, sz, wd, {"collide": false})
	collider_box(Vector3(1.2, 0.8, 0.75), Vector3(0, 0.4, 0))
	if gear:
		box(0.5, 0.3, 0.35, -0.25, 0.79, -0.1, M("steel"), {"collide": false})
		box(0.32, 0.18, 0.02, -0.25, 0.85, 0.08, M("screen"), {"collide": false})
		box(0.3, 0.12, 0.25, 0.3, 0.79, -0.1, M("olive"), {"collide": false})
	else:
		cyl(0.05, 0.05, 0.14, 0.3, 0.79, 0.1, Tex.color_mat(Color(0.35, 0.55, 0.35), {"roughness": 0.2}), {"collide": false, "seg": 6})
		box(0.3, 0.03, 0.22, -0.2, 0.79, 0.0, M("wood_light"), {"collide": false})
	pop()

## 0.25: место, где можно сесть (E). lp — середина сиденья (верх, локально), f — куда смотрит сидящий;
## both — скамья без спинки: садятся лицом в ту сторону, откуда подошли
func seat(lp: Vector3, f: Vector3, nm: String, both: bool = false) -> void:
	if preview or world == null or world.get("seats") == null:
		return
	var wdir: Vector3 = root.transform.basis * (xf.basis * f)
	world.seats.append({"type": "seat", "pos": _xw(lp.x, lp.y, lp.z), "yaw": atan2(-wdir.x, -wdir.z), "both": both, "name": nm})

## Скамья длиной L вдоль локальной X: по месту на каждые ~0.65 м
func _bench_seats(L: float, top: float, nm: String) -> void:
	var n := maxi(1, int(L / 0.65))
	for i in n:
		seat(Vector3(-L / 2.0 + L * (float(i) + 0.5) / float(n), top, 0.0), Vector3(0, 0, 1), nm, true)

func chair(lx: float, lz: float, ry: float) -> void:
	var wd := M("wood_dark")
	push(Vector3(lx, 0.12, lz), ry)
	seat(Vector3(0, 0.5, 0.02), Vector3(0, 0, 1), "стул")
	box(0.45, 0.05, 0.45, 0, 0.45, 0, wd, {"collide": false})
	box(0.45, 0.5, 0.05, 0, 0.5, -0.2, wd, {"collide": false})
	for sx: float in [-0.19, 0.19]:
		for sz: float in [-0.19, 0.19]:
			box(0.05, 0.45, 0.05, sx, 0, sz, wd, {"collide": false})
	pop()

func bench(lx: float, lz: float, ry: float, L: float = 2.0) -> void:
	var wd := M("wood_dark")
	push(Vector3(lx, 0, lz), ry)
	box(L, 0.08, 0.4, 0, 0.45, 0, M("planks"), {"collide": false})
	for sx: float in [-L / 2.0 + 0.15, L / 2.0 - 0.15]:
		box(0.08, 0.45, 0.35, sx, 0, 0, wd, {"collide": false})
	collider_box(Vector3(L, 0.5, 0.4), Vector3(0, 0.25, 0))
	_bench_seats(L, 0.53, "скамья")
	pop()

func shelf(lx: float, lz: float, ry: float) -> void:
	var wd := M("wood_dark")
	push(Vector3(lx, 0.12, lz), ry)
	for sx: float in [-0.55, 0.55]:
		box(0.06, 1.8, 0.35, sx, 0, 0, wd, {"collide": false})
	var jar_c := [Color(0.75, 0.4, 0.2), Color(0.4, 0.55, 0.65), Color(0.85, 0.8, 0.6), Color(0.5, 0.35, 0.25)]
	for k in 4:
		box(1.14, 0.04, 0.35, 0, 0.25 + k * 0.45, 0, M("planks"), {"collide": false})
		for j in 3:
			var c: Color = jar_c[(k + j) % 4]
			cyl(0.06, 0.07, 0.18, -0.35 + j * 0.33 + (k % 2) * 0.05, 0.29 + k * 0.45, 0.0, Tex.color_mat(c, {"roughness": 0.4}), {"collide": false, "seg": 7})
	collider_box(Vector3(1.2, 1.8, 0.35), Vector3(0, 0.9, 0))
	pop()

func crate_deco(lx: float, lz: float, ly: float = 0.0, ry: float = 0.0, mil: bool = false) -> void:
	if mil:
		box(1.2, 0.55, 0.6, lx, ly, lz, M("mil_crate"), {"ry": ry})
	else:
		box(0.95, 0.7, 0.7, lx, ly, lz, M("crate"), {"ry": ry})

func barrel_deco(lx: float, lz: float, ly: float = 0.0, c: Color = Color(1.0, 0.85, 0.75)) -> void:
	cyl(0.33, 0.33, 0.9, lx, ly, lz, tinted("rust", c, {"metallic": 0.3, "roughness": 0.7}), {"seg": 12})
	for yy: float in [0.18, 0.72]:
		cyl(0.345, 0.345, 0.05, lx, ly + yy, lz, M("dark"), {"collide": false, "seg": 12})

func pallet(lx: float, lz: float, ry: float, ly: float = 0.0) -> void:
	push(Vector3(lx, ly, lz), ry)
	for i in 5:
		box(1.2, 0.03, 0.16, 0, 0.12, -0.4 + i * 0.2, M("wood_light"), {"collide": false})
	for sx: float in [-0.5, 0.0, 0.5]:
		box(0.12, 0.12, 1.0, sx, 0, 0, M("wood_light"), {"collide": false})
	pop()

func woodpile(lx: float, lz: float, ry: float, n: int = 3) -> void:
	push(Vector3(lx, 0, lz), ry)
	var bark := Tex.mat("bark", Color(0.65, 0.5, 0.35), true, 0.6)
	for row in n:
		var cnt := n + 1 - row
		for i in cnt:
			var zz := (i - (cnt - 1) / 2.0) * 0.34
			cyl(0.16, 0.16, 1.6, 0, 0, 0, bark, {"rz": PI / 2.0, "collide": false, "seg": 8, "center": Vector3(0, 0.16 + row * 0.29, zz)})
	collider_box(Vector3(1.6, n * 0.3, (n + 1) * 0.34), Vector3(0, n * 0.15, 0))
	pop()

## Фонарь на столбе (ночью светит)
func lamp_post(lx: float, lz: float, hh: float = 3.6, light: bool = true) -> void:
	cyl(0.07, 0.09, hh, lx, 0, lz, M("dark"), {"seg": 6})
	box(0.7, 0.06, 0.06, lx + 0.3, hh - 0.1, lz, M("dark"), {"collide": false})
	cyl(0.0, 0.2, 0.18, lx + 0.6, hh - 0.32, lz, M("dark"), {"collide": false, "seg": 8})
	box(0.14, 0.14, 0.14, lx + 0.6, hh - 0.45, lz, M("lamp"), {"collide": false})
	if light:
		lamp(lx + 0.6, hh - 0.6, lz, 10.0)

func torch_post(lx: float, lz: float) -> void:
	cyl(0.05, 0.06, 2.0, lx, 0, lz, M("wood_dark"), {"seg": 6, "collide": false})
	cyl(0.1, 0.06, 0.25, lx, 2.0, lz, M("soot"), {"seg": 6, "collide": false})
	box(0.14, 0.2, 0.14, lx, 2.2, lz, Tex.color_mat(Color(1.0, 0.55, 0.15), {"emission": Color(1.0, 0.45, 0.1), "emission_energy": 3.0}), {"collide": false, "ry": 0.7})
	lamp(lx, 2.5, lz, 8.0, Color(1.0, 0.55, 0.25))

func lamp(lx: float, ly: float, lz: float, rng_v: float, c: Color = Color(1.0, 0.8, 0.55)) -> void:
	var lp := xf * Vector3(lx, ly, lz)
	lamp_specs.append([lp, rng_v, c, 1.4])
	if skip_lamps:
		return
	lamp_at(lp, rng_v, c, 1.4)

## Ночной фонарь в точке lp (координаты монумента)
func lamp_at(lp: Vector3, rng_v: float, c: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.omni_range = rng_v
	l.omni_attenuation = 1.3
	l.light_energy = energy
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 20.0
	l.visible = preview
	l.position = lp
	root.add_child(l)
	world.lamps.append(l)
	lamp_nodes.append(l)

## Забор из столбов и двух жердей между точками
func fence(x0: float, z0: float, x1: float, z1: float, m: Material, hh: float = 1.1) -> void:
	var a := Vector2(x0, z0)
	var b := Vector2(x1, z1)
	var L := a.distance_to(b)
	var ang := atan2(b.y - a.y, b.x - a.x)
	var n := maxi(1, ceili(L / 2.2))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		box(0.12, hh + 0.15, 0.12, p.x, 0, p.y, m, {"collide": false})
	var mid := (a + b) / 2.0
	for yy: float in [hh * 0.35, hh * 0.8]:
		box(L, 0.08, 0.05, mid.x, yy, mid.y, m, {"ry": -ang, "collide": false})
	collider_box(Vector3(L, hh, 0.15), Vector3(mid.x, hh / 2.0, mid.y), -ang)

func rubble(lx: float, lz: float, r: float, n: int, m: Material) -> void:
	var g: RandomNumberGenerator = world.rng
	for i in n:
		var s := g.randf_range(0.15, 0.45)
		box(s * g.randf_range(1.0, 2.2), s * 0.6, s, lx + g.randf_range(-r, r), 0, lz + g.randf_range(-r, r), m, {"ry": g.randf() * 3.0, "rx": g.randf_range(-0.3, 0.3), "collide": false})

static var _rock_mesh: Mesh
static var _bush_mesh: Mesh
func rock_deco(lx: float, lz: float, s: float) -> void:
	if _rock_mesh == null:
		_rock_mesh = Models.deformed(Models.sphere(1.0, 9, 6), 0.3, 77, Vector3(1.1, 0.65, 1.0))
	mesh_part(_rock_mesh, Transform3D(Basis(Vector3.UP, lx * 1.7).scaled(Vector3(s, s, s)), Vector3(lx, s * 0.2, lz)), M("rock"))
	if s > 0.6:
		collider_box(Vector3(s * 1.6, s * 0.8, s * 1.6), Vector3(lx, s * 0.4, lz))

func bush_deco(lx: float, lz: float, s: float) -> void:
	if _bush_mesh == null:
		_bush_mesh = Models.deformed(Models.sphere(1.0, 9, 6), 0.3, 91, Vector3(1.0, 0.75, 1.0))
	mesh_part(_bush_mesh, Transform3D(Basis(Vector3.UP, lz).scaled(Vector3(s, s, s)), Vector3(lx, s * 0.45, lz)), M("leaves"))

## Ржавая машина
func car_wreck(lx: float, lz: float, ry: float, c: Color, truck: bool = false) -> void:
	push(Vector3(lx, 0, lz), ry, 0.03)
	var body_m := tinted("rust", c, {"metallic": 0.3, "roughness": 0.75})
	var L := 6.0 if truck else 4.2
	box(L, 0.75, 1.9, 0, 0.35, 0, body_m, {"collide": false})
	if truck:
		box(1.9, 1.3, 2.0, L / 2.0 - 0.95, 1.1, 0, body_m, {"collide": false})
		box(0.05, 0.6, 1.6, L / 2.0 + 0.01, 1.55, 0, M("window"), {"collide": false})
		# тент кузова
		box(3.8, 1.6, 2.05, -0.95, 1.1, 0, M("olive"), {"collide": false})
	else:
		box(2.2, 0.65, 1.7, -0.3, 1.1, 0, body_m, {"collide": false})
		box(0.05, 0.5, 1.5, 0.82, 1.18, 0, M("window"), {"collide": false, "rz": 0.4})
		box(2.0, 0.42, 1.72, -0.35, 1.18, 0, M("window"), {"collide": false})
		box(1.3, 0.05, 1.8, 1.45, 1.35, 0, body_m, {"collide": false, "rz": -0.9})
	for sx: float in [-L / 2.0 + 0.9, L / 2.0 - 0.9]:
		for sz: float in [-0.95, 0.95]:
			cyl(0.38, 0.38, 0.26, 0, 0, 0, M("dark"), {"rx": PI / 2.0, "collide": false, "center": Vector3(sx, 0.32, sz), "seg": 10})
	collider_box(Vector3(L, 1.8 if truck else 1.5, 2.0), Vector3(0, 0.9, 0))
	pop()

## Лодка; flipped — вверх дном
func boat(lx: float, lz: float, ly: float, ry: float, c: Color, flipped: bool = false, L: float = 3.6) -> void:
	push(Vector3(lx, ly + (0.62 if flipped else 0.0), lz), ry, PI if flipped else 0.0)
	var hull := tinted("planks", c)
	var k := L / 3.6
	box(L * 0.8, 0.1, 0.9, -L * 0.05, 0, 0, hull, {"collide": false})
	for sd: float in [-1.0, 1.0]:
		box(L * 0.8, 0.6, 0.07, -L * 0.05, 0.02, sd * 0.55, hull, {"rx": -sd * 0.35, "collide": false})
		box(1.15 * k, 0.6, 0.07, L * 0.43, 0.02, sd * 0.3, hull, {"ry": sd * 0.6, "rx": -sd * 0.2, "collide": false})
		box(L * 0.82, 0.07, 0.1, -L * 0.05, 0.6, sd * 0.66, M("wood_light"), {"collide": false})
	box(0.07, 0.55, 1.2, -L * 0.45, 0.02, 0, hull, {"collide": false})
	for sx: float in [-0.55 * k, 0.45 * k]:
		box(0.28, 0.05, 1.1, sx, 0.32, 0, M("wood_light"), {"collide": false})
	if not flipped:
		box(L * 0.75, 0.04, 0.07, -0.1, 0.4, 0.3, M("wood_light"), {"collide": false, "ry": 0.12})
	collider_box(Vector3(L, 0.65, 1.3), Vector3(0, 0.32, 0))
	pop()

func net_rack(lx: float, lz: float, ry: float) -> void:
	push(Vector3(lx, 0, lz), ry)
	for sx: float in [-1.4, 1.4]:
		cyl(0.06, 0.07, 2.4, sx, 0, 0, M("wood_dark"), {"seg": 6})
	box(3.0, 0.07, 0.07, 0, 2.3, 0, M("wood_dark"), {"collide": false})
	box(2.7, 1.8, 0.02, 0, 0.45, 0.02, M("net"), {"collide": false, "rx": 0.06})
	for i in 4:
		cyl(0.06, 0.06, 0.06, -1.0 + i * 0.66, 0.42, 0.06, Tex.color_mat(Color(0.95, 0.75, 0.2)), {"collide": false, "seg": 6, "rx": PI / 2.0})
	pop()

func fish_rack(lx: float, lz: float, ry: float) -> void:
	push(Vector3(lx, 0, lz), ry)
	for sx: float in [-1.2, 1.2]:
		for sd: float in [-1.0, 1.0]:
			box(0.07, 2.0, 0.07, sx, 0, sd * 0.35, M("wood_dark"), {"rx": sd * 0.17, "collide": false})
	for yy: float in [1.2, 1.75]:
		box(2.6, 0.05, 0.05, 0, yy, 0, M("wood_dark"), {"collide": false})
		for i in 7:
			box(0.05, 0.32, 0.12, -1.05 + i * 0.35, yy - 0.34, 0, M("fish"), {"collide": false})
	collider_box(Vector3(2.6, 2.0, 0.8), Vector3(0, 1.0, 0))
	pop()

func rope_coil(lx: float, lz: float, ly: float = 0.0) -> void:
	cyl(0.3, 0.3, 0.12, lx, ly, lz, M("rope"), {"collide": false, "seg": 10})
	cyl(0.24, 0.24, 0.12, lx, ly + 0.1, lz, M("rope"), {"collide": false, "seg": 10})

static var _torus_cache := {}
func ring(r_in: float, r_out: float, t: Transform3D, m: Material) -> void:
	var k := "%s|%s" % [r_in, r_out]
	if not _torus_cache.has(k):
		var tm := TorusMesh.new()
		tm.inner_radius = r_in
		tm.outer_radius = r_out
		tm.rings = 14
		tm.ring_segments = 6
		_torus_cache[k] = tm
	mesh_part(_torus_cache[k], t, m)

func flag_pole(lx: float, lz: float, hh: float, m: Material) -> void:
	cyl(0.05, 0.06, hh, lx, 0, lz, M("wood_dark"), {"seg": 6})
	box(1.3, 0.8, 0.02, lx + 0.7, hh - 0.9, lz, m, {"collide": false})

func smolder(lx: float, lz: float) -> void:
	for i in 3:
		cyl(0.09, 0.09, 1.1, 0, 0, 0, M("soot"), {"rz": PI / 2.0, "ry": i * 1.1, "collide": false, "center": Vector3(lx, 0.1, lz)})
	world.fires.append(wpos(lx, 0, lz))


# =================== Интерактив: двери с ключ-картой, рубильники, лестницы ===================
const CARD_NAMES := {"keycard_green": "зелёная ключ-карта", "keycard_blue": "синяя ключ-карта", "keycard_red": "красная ключ-карта"}
const CARD_COLORS := {"keycard_green": Color(0.25, 0.8, 0.35), "keycard_blue": Color(0.3, 0.5, 1.0), "keycard_red": Color(0.95, 0.25, 0.2)}
const DOOR_OPEN_TIME := 600.0   # открытая картой дверь сама закрывается через 10 минут

## Стальная дверь в проёме: петля в (lx - w/2), полотно вдоль локальной X, лицевая сторона (+Z) — где считыватель.
## need — какая карта нужна; power — рубильник, без питания которого считыватель не работает.
## Внутри (по -Z) — кнопка выхода: изнутри дверь открывается без карты.
func mon_door(lx: float, lz: float, ly: float, ry: float, w: float, hh: float, need: String, nm: String, power: Dictionary = {}) -> Dictionary:
	var t := xf * Transform3D(Basis(Vector3.UP, ry), Vector3(lx, ly, lz))
	var hinge := t * Transform3D(Basis.IDENTITY, Vector3(-w / 2.0, 0, 0))
	var pivot := Node3D.new()
	pivot.name = "MonDoor"
	pivot.transform = hinge
	root.add_child(pivot)
	var door_m := tinted("metal", Color(0.42, 0.45, 0.48), {"metallic": 0.55, "roughness": 0.45})
	var slab := MeshInstance3D.new()
	slab.mesh = box_mesh(Vector3(w - 0.04, hh - 0.02, 0.09))
	slab.material_override = door_m
	slab.position = Vector3(w / 2.0, hh / 2.0, 0)
	pivot.add_child(slab)
	# полоса цвета карты и ручка
	var stripe := MeshInstance3D.new()
	stripe.mesh = box_mesh(Vector3(w - 0.1, 0.12, 0.1))
	stripe.material_override = Tex.color_mat(CARD_COLORS.get(need, Color.WHITE))
	stripe.position = Vector3(w / 2.0, hh * 0.72, 0)
	pivot.add_child(stripe)
	var handle := MeshInstance3D.new()
	handle.mesh = box_mesh(Vector3(0.05, 0.05, 0.22))
	handle.material_override = M("dark")
	handle.position = Vector3(w - 0.14, 1.05, 0)
	pivot.add_child(handle)
	# коробка дверной рамы — в общий меш
	var fr := M("steel")
	push(Vector3(lx, ly, lz), ry)
	box(0.1, hh + 0.08, 0.3, -w / 2.0 - 0.05, 0, 0, fr, {"collide": false, "sink": 0.0})
	box(0.1, hh + 0.08, 0.3, w / 2.0 + 0.05, 0, 0, fr, {"collide": false, "sink": 0.0})
	box(w + 0.2, 0.08, 0.3, 0, hh, 0, fr, {"collide": false})
	# считыватель снаружи и кнопка выхода изнутри
	box(0.2, 0.3, 0.06, w / 2.0 + 0.35, 1.15, 0.2, M("dark"), {"collide": false})
	box(0.16, 0.16, 0.06, -w / 2.0 - 0.3, 1.15, -0.2, M("red"), {"collide": false})
	pop()
	var led := MeshInstance3D.new()
	led.mesh = box_mesh(Vector3(0.12, 0.07, 0.03))
	led.position = t * Vector3(w / 2.0 + 0.35, 1.38, 0.24)
	led.rotation.y = ry + xf.basis.get_euler().y
	root.add_child(led)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(w, hh, 0.14)
	cs.shape = sh
	cs.transform = t * Transform3D(Basis.IDENTITY, Vector3(0, hh / 2.0, 0))
	body.add_child(cs)
	var d := {"type": "mondoor", "name": nm, "need": need, "open": false, "timer": 0.0, "node": pivot, "shape": cs, "led": led,
		"pos": root.transform * (t * Vector3(w / 2.0 + 0.35, 1.3, 0.25)), "center": root.transform * (t * Vector3(0, 1.0, 0)),
		"rest": hinge.basis.get_euler().y, "mon": mon}
	if not power.is_empty():
		d["power"] = power
	world.interactables.append(d)
	var ex := {"type": "mondoor", "name": "Кнопка выхода", "exit_of": d, "pos": root.transform * (t * Vector3(-w / 2.0 - 0.3, 1.25, -0.25)), "mon": mon}
	world.interactables.append(ex)
	apply_door(d)
	return d

## Вид двери по состоянию: полотно, коллизия, огонёк считывателя
static func apply_door(d: Dictionary) -> void:
	var open := bool(d.get("open", false))
	var pv: Node3D = d["node"]
	if is_instance_valid(pv):
		pv.rotation.y = float(d["rest"]) + (1.75 if open else 0.0)
	var cs: CollisionShape3D = d["shape"]
	if is_instance_valid(cs):
		cs.set_deferred("disabled", open)
	var led: MeshInstance3D = d["led"]
	if is_instance_valid(led):
		var c := Color(0.2, 1.0, 0.3) if open else (Color(1.0, 0.75, 0.1) if door_powered(d) else Color(1.0, 0.12, 0.08))
		led.material_override = Tex.color_mat(c, {"emission": c, "emission_energy": 2.5})

static func door_powered(d: Dictionary) -> bool:
	if not d.has("power"):
		return true
	return bool((d["power"] as Dictionary).get("on", false))

## Рубильник/механизм: generator — питание на время, lamp — фонарь маяка (вкл/выкл)
func mon_switch(kind: String, lx: float, ly: float, lz: float, nm: String) -> Dictionary:
	var d := {"type": "switch", "kind": kind, "name": nm, "on": false, "timer": 0.0, "pos": _xw(lx, ly, lz), "mon": mon, "lights": []}
	world.interactables.append(d)
	return d

## Огонёк, который горит, пока рубильник включён
func switch_light(sw: Dictionary, lx: float, ly: float, lz: float, c: Color, rng_v: float = 0.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = box_mesh(Vector3(0.12, 0.12, 0.12))
	mi.material_override = Tex.color_mat(c, {"emission": c, "emission_energy": 3.0})
	mi.position = xf * Vector3(lx, ly, lz)
	mi.visible = false
	root.add_child(mi)
	(sw["lights"] as Array).append(mi)
	if rng_v > 0.0:
		var l := OmniLight3D.new()
		l.light_color = c
		l.omni_range = rng_v
		l.light_energy = 1.2
		l.position = xf * Vector3(lx, ly + 0.3, lz)
		l.visible = false
		root.add_child(l)
		(sw["lights"] as Array).append(l)

static func apply_switch(sw: Dictionary) -> void:
	var on := bool(sw.get("on", false))
	for n in sw.get("lights", []):
		if is_instance_valid(n):
			(n as Node3D).visible = on
	if sw.has("beam"):
		(sw["beam"] as Dictionary)["on"] = on
	if sw.has("on_change"):
		(sw["on_change"] as Callable).call()

## Прямой лестничный марш: низ в (lx, ly, lz), подъём на rise вдоль локальной +X (с поворотом ry) на длине run.
## Видны ступени и тетивы, ходят по наклонной коллизии (как у лестниц-построек).
## link_r > 0 — NPC знают про эти сходни (World.climbs): поднимаются к цели в радиусе link_r от верха
func stair(lx: float, ly: float, lz: float, ry: float, rise: float, run: float, w: float, m: Material, rail: bool = true, link_r: float = 3.0) -> void:
	push(Vector3(lx, ly, lz), ry)
	if link_r > 0.0:
		_add_climb({"kind": "stair", "path": [_xw(-0.7, 0, 0), _xw(run + 0.7, rise, 0)], "r": link_r})
	var n := maxi(2, ceili(rise / 0.24))
	var sr := rise / n
	var sd := run / n
	for i in n:
		box(sd + 0.04, 0.08, w, (i + 0.5) * sd, (i + 1) * sr - 0.08, 0, m, {"collide": false})
	var ang := atan2(rise, run)
	var ln := sqrt(rise * rise + run * run)
	for sz: float in [-1.0, 1.0]:
		box(ln, 0.22, 0.08, run / 2.0, rise / 2.0 - 0.2, sz * (w / 2.0 + 0.04), M("wood_dark") if m != M("steel") else M("dark"), {"rz": ang, "collide": false})
		if rail:
			box(ln, 0.06, 0.06, run / 2.0, rise / 2.0 + 0.85, sz * (w / 2.0 + 0.04), M("dark"), {"rz": ang, "collide": false})
			for k in 3:
				var u := (k + 0.5) / 3.0
				box(0.05, 0.95, 0.05, run * u, rise * u - 0.05, sz * (w / 2.0 + 0.04), M("dark"), {"collide": false, "sink": 0.0})
	# наклонная плита — по ней и ходят
	var nrm := Vector3(-sin(ang), cos(ang), 0)
	_box_shape(Vector3(ln, 0.2, w), xf * Transform3D(Basis(Vector3.FORWARD, -ang), Vector3(run / 2.0, rise / 2.0, 0) - nrm * 0.08))
	pop()

## Приставная лестница: низ в (lx, ly, lz), высота hh. Подходят к ней с локальной +Z (после поворота ry),
## наверху сходят вперёд, к −Z, на top_off. Перекладины без коллизии: игрок держится за них (W/S),
## NPC сами лезут, когда цель выше или ниже (World.climbs). r — радиус площадки наверху для NPC.
func ladder(lx: float, ly: float, lz: float, hh: float, ry: float, m: Material, top_off: float = 0.9, r: float = 2.5, w: float = 0.55) -> void:
	push(Vector3(lx, ly, lz), ry)
	for sx: float in [-w / 2.0, w / 2.0]:
		box(0.07, hh + 1.0, 0.07, sx, 0, 0, m, {"collide": false, "sink": 0.0})
	var n := int(floor((hh + 0.8) / 0.3))
	for i in n:
		box(w, 0.045, 0.045, 0, 0.25 + i * 0.3, 0, m, {"collide": false})
	var nn := _xw(0, 0, -1) - _xw(0, 0, 0)
	nn.y = 0.0
	nn = nn.normalized()
	var line := _xw(0, 0, 0.42)
	var mat := "metal" if m == M("steel") or m == M("dark") else "wood"
	_add_climb({"kind": "ladder", "line": line, "h": hh, "n": nn, "w": w, "top_off": top_off, "r": r, "mat": mat,
		"path": [_xw(0, 0, 1.1), line, line + Vector3(0, hh, 0), _xw(0, hh, -top_off)]})
	pop()

## Лестница или сходни в общий список мира (у редактора — тоже, но там никто не ходит)
func _add_climb(d: Dictionary) -> void:
	var path: Array = d["path"]
	d["bot"] = path[0]
	d["top"] = path[path.size() - 1]
	d["mon"] = mon
	world.climbs.append(d)

## Точки для обзорных снимков монумента в CI: [глаз, цель] в координатах монумента
func view(eye: Vector3, target: Vector3) -> void:
	if not mon.has("views"):
		mon["views"] = []
	(mon["views"] as Array).append([eye, target])

# =================== Конкретные монументы ===================
## Имя сцены монумента: тип, а рыбацкая деревня — отдельно от обычной
static func scene_key(m: Dictionary) -> String:
	if String(m["type"]) == "village" and m.get("fishing", false):
		return "fishing_village"
	return String(m["type"])

## layout — сцена монумента (MonumentScene); null — взять из scenes/monuments, если она там есть
func build(layout: Node = null) -> void:
	var own := false
	if layout == null and not preview and not ["loose", "islet", "sunken"].has(String(mon["type"])):
		layout = MonumentScene.instance_for(scene_key(mon))
		own = layout != null
	if layout != null:
		skip_geometry = MonumentScene.has_part(layout, "Geometry")
		skip_crates = MonumentScene.has_part(layout, "Crates")
		skip_lamps = MonumentScene.has_part(layout, "Lamps")
	_build_code()
	if layout != null:
		if skip_geometry:
			parts.clear()
		if not preview:
			MonumentScene.apply(self, layout)
		if own:
			layout.free()
	finish()

func _build_code() -> void:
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
		"islet": _islet()
		"sunken": _sunken()

## Островок (0.20): тайник с особой добычей и следы тех, кто здесь бывал. Тема — по номеру островка
func _islet() -> void:
	var idx: int = int(mon.get("idx", 0)) % 3
	var wd := M("wood_dark")
	var planks := M("planks")
	var stones := M("stone")
	var cloth := Tex.mat("canvas", Color(0.62, 0.58, 0.46), true, 0.5, {"double": true})
	match idx:
		0:
			label("Островок контрабандистов")
			tent(-3.0, 1.5, 0.4, Color(0.55, 0.6, 0.45))
			crate("chest", 1.5, -1.0, _gy(1.5, -1.0), 0.3, {"loot": "islet", "name": "Тайник контрабандистов"})
			crate("barrel", 2.8, 0.8, _gy(2.8, 0.8), 0.0)
			crate("barrel", 3.4, -0.4, _gy(3.4, -0.4), 0.7)
			for i in 7:
				var a := float(i) / 7.0 * TAU
				box(0.28, 0.2, 0.28, 0.5 + cos(a) * 0.6, _gy(0.5, 3.0), 3.0 + sin(a) * 0.6, stones, {"collide": false, "ry": a})
		1:
			label("Птичий утёс")
			for k in 6:
				var a2 := float(k) * 1.1
				var rr := 3.0 + float(k % 3)
				box(1.4, 1.1 + float(k % 2) * 0.8, 1.2, cos(a2) * rr, _gy(cos(a2) * rr, sin(a2) * rr), sin(a2) * rr, stones, {"ry": a2})
			crate("military", 0.0, 0.0, _gy(0.0, 0.0), 0.9, {"loot": "islet", "name": "Ящик метеостанции"})
			# мачта метеостанции с флюгером
			cyl(0.06, 0.08, 5.0, -1.5, _gy(-1.5, 1.2), 1.2, M("rust"), {"seg": 6})
			# шкаф с приборами у мачты: в нём запасные радиолампы (сюжет)
			box(0.7, 1.2, 0.45, -1.5, _gy(-1.5, 2.1), 2.1, M("white"))
			box(0.5, 0.3, 0.02, -1.5, _gy(-1.5, 2.1) + 0.7, 1.87, M("screen"), {"collide": false})
			story_spot("tubes", wpos(-1.5, _gy(-1.5, 2.1) + 0.9, 1.75))
			story_spot("tubes_name", "Птичий утёс")
			box(0.9, 0.05, 0.12, -1.5, _gy(-1.5, 1.2) + 5.0, 1.2, M("rust"), {"collide": false})
		_:
			label("Отмель с катером")
			# разбитый катер на боку
			push(Vector3(-2.5, _gy(-2.5, 0.0) + 0.3, 0.0), 0.6, 0.35)
			box(1.8, 0.1, 5.0, 0, 0, 0, M("hull"), {"collide": true, "force_collide": true})
			box(0.1, 0.9, 5.0, -0.9, 0, 0, M("hull"), {"collide": false})
			box(0.1, 0.9, 3.0, 0.9, 0, -1.0, M("hull"), {"collide": false})
			box(1.6, 0.06, 0.5, 0, 0.5, 1.0, planks, {"collide": false})
			pop()
			crate("wood", 0.5, 1.6, _gy(0.5, 1.6), 0.2, {"loot": "wreck"})
			crate("chest", 1.8, -1.2, _gy(1.8, -1.2), 1.1, {"loot": "islet", "name": "Сундук шкипера"})
			# обрывок паруса на шесте
			cyl(0.05, 0.06, 3.0, 3.0, _gy(3.0, 1.0), 1.0, wd, {"seg": 6})
			box(0.04, 1.0, 1.2, 3.0, _gy(3.0, 1.0) + 1.8, 1.6, cloth, {"collide": false})

## Затонувший корабль (0.31): лежит на дне у берега, сверху его отмечает буй. Тип — по номеру:
## 0 — деревянный парусник, 1 — стальной траулер, 2 — рассыпанный груз (контейнеры). Сундуки с добычей морского дна
func _sunken() -> void:
	var idx: int = int(mon.get("idx", 0)) % 3
	var lw := Player.WATER_Y - float(mon["baseY"])       # поверхность воды в локальных координатах
	var hh := clampf(lw - 0.8, 1.0, 2.4)                 # высота бортов: ничего не торчит из воды
	var wood := tinted("planks", Color(0.5, 0.52, 0.42))
	var dark := tinted("planks", Color(0.3, 0.32, 0.26))
	var algae := Tex.mat("leaves", Color(0.36, 0.46, 0.24), true, 0.8)
	var rust := M("rust")
	match idx:
		0:
			label("Затонувший парусник")
			push(Vector3(0, -0.2, 0), 0.0, 0.05, 0.22)
			box(9.0, 0.25, 2.8, 0, 0, 0, dark)
			# правый борт целый, в левом — пролом посередине: через него заплывают внутрь
			box(9.0, hh, 0.18, 0, 0, 1.4, wood)
			box(3.2, hh, 0.18, -2.9, 0, -1.4, wood)
			box(3.0, hh, 0.18, 3.0, 0, -1.4, wood)
			box(2.8, hh * 0.3, 0.18, 0.1, 0, -1.4, wood)
			# нос клином, транец, кормовая палуба
			box(2.2, hh, 0.18, 5.3, 0, 0.72, wood, {"ry": 0.6})
			box(2.2, hh, 0.18, 5.3, 0, -0.72, wood, {"ry": -0.6})
			box(0.18, hh, 2.8, -4.5, 0, 0, wood)
			box(2.4, 0.12, 2.8, -3.2, hh - 0.12, 0, dark)
			cyl(0.14, 0.17, minf(1.4, hh), 0.8, 0.12, 0, dark, {"seg": 8})
			# шпангоуты и водоросли на кромке бортов
			for i in 6:
				box(0.12, hh, 0.1, -3.6 + i * 1.5, 0, 1.28, dark, {"collide": false})
			for i in 5:
				box(0.6 + (i % 2) * 0.4, 0.06, 0.24, -3.5 + i * 1.8, hh, 1.4, algae, {"collide": false})
			pop()
			# упавшая мачта и обрывок паруса на песке
			cyl(0.12, 0.15, 6.0, 0, 0, 0, dark, {"rz": PI / 2.0, "ry": 0.45, "collide": false, "center": Vector3(1.0, _gy(1.0, -4.2) + 0.12, -4.2), "seg": 8})
			box(2.6, 0.03, 1.7, 2.2, _gy(2.2, -5.6) + 0.05, -5.6, Tex.mat("canvas", Color(0.7, 0.66, 0.55), true, 0.5, {"double": true}), {"collide": false, "ry": 0.3, "rx": 0.08})
			crate("chest", 0.3, 0.3, maxf(_gy(0.3, 0.3), 0.2) + 0.06, 0.35, {"loot": "sunken", "name": "Сундук с парусника"})
			crate("wood", -2.4, -3.4, _gy(-2.4, -3.4), 0.8, {"loot": "wreck"})
			crate("barrel", 3.8, -3.0, _gy(3.8, -3.0), 0.2)
		1:
			label("Затонувший траулер")
			var hullm := M("hull")
			push(Vector3(0, -0.3, 0), 0.0, -0.04, -0.3)
			box(12.0, 0.25, 3.6, 0, 0, 0, rust)
			box(12.0, hh, 0.2, 0, 0, 1.8, hullm)
			box(4.5, hh, 0.2, -3.75, 0, -1.8, hullm)
			box(4.5, hh, 0.2, 3.75, 0, -1.8, hullm)
			box(2.6, hh, 0.2, 6.9, 0, 0.95, hullm, {"ry": 0.65})
			box(2.6, hh, 0.2, 6.9, 0, -0.95, hullm, {"ry": -0.65})
			box(0.2, hh, 3.6, -6.0, 0, 0, hullm)
			# кормовая палуба; рубка — если над ней хватает глубины
			box(4.0, 0.12, 3.6, -4.0, hh - 0.12, 0, rust)
			if hh + 1.6 < lw - 0.5:
				box(2.4, 1.3, 0.12, -4.2, hh, -1.2, rust)
				box(2.4, 1.3, 0.12, -4.2, hh, 1.2, rust)
				box(0.12, 1.3, 2.4, -5.4, hh, 0, rust)
				box(2.6, 0.1, 2.6, -4.2, hh + 1.3, 0, hullm)
			# ржавые потёки, сеть на борту, обросшая кромка
			for i in 5:
				box(0.25, hh * 0.7, 0.02, -4.8 + i * 2.4, hh * 0.25, 1.92, M("dark"), {"collide": false})
			box(5.0, 0.04, hh * 0.9, 1.5, hh * 0.5, 1.95, M("net"), {"collide": false, "rx": PI / 2.0})
			for i in 6:
				box(0.8, 0.06, 0.26, -5.0 + i * 2.0, hh, 1.8, algae, {"collide": false})
			pop()
			# стрела лебёдки на дне
			cyl(0.1, 0.1, 5.0, 0, 0, 0, rust, {"rz": PI / 2.0, "ry": -0.6, "collide": false, "center": Vector3(2.0, _gy(2.0, -4.5) + 0.1, -4.5), "seg": 8})
			crate("chest", 1.5, 0.2, maxf(_gy(1.5, 0.2), 0.2) + 0.08, 1.6, {"loot": "sunken", "name": "Сундук траулера"})
			crate("wood", -1.5, -3.6, _gy(-1.5, -3.6), 0.4, {"loot": "wreck"})
			crate("barrel", 4.5, 3.2, _gy(4.5, 3.2), 0.0)
			crate("barrel", 5.3, 2.6, _gy(5.3, 2.6), 1.0)
		_:
			label("Затонувший груз")
			var ch := clampf(lw - 0.8, 1.0, 2.4)
			_sea_container(0.0, 0.0, 0.0, 0.0, Color(0.62, 0.22, 0.16), ch, true)
			_sea_container(-1.8, 4.6, 0.5, 0.0, Color(0.22, 0.36, 0.6), ch, false)
			_sea_container(4.2, -4.0, -0.8, 0.12, Color(0.28, 0.46, 0.3), ch, false)
			crate("chest", 0.6, 0.0, _gy(0.0, 0.0) + 0.01, PI / 2.0, {"loot": "sunken", "name": "Сундук в контейнере"})
			crate("wood", -3.8, -2.4, _gy(-3.8, -2.4), 0.6, {"loot": "wreck"})
			crate("wood", 5.0, 1.8, _gy(5.0, 1.8), 1.9, {"loot": "wreck"})
			crate("barrel", -4.6, 1.0, _gy(-4.6, 1.0), 0.0)
	# буй над местом крушения: виден с берега и с лодки
	var by := _gy(2.0, 2.0)
	box(0.03, maxf(0.2, lw - 0.4 - by), 0.03, 2.0, by, 2.0, M("rope"), {"collide": false})
	cyl(0.3, 0.3, 0.5, 2.0, lw - 0.35, 2.0, M("red"), {"collide": false, "seg": 12})
	cyl(0.31, 0.31, 0.14, 2.0, lw + 0.12, 2.0, M("white"), {"collide": false, "seg": 12})
	cyl(0.04, 0.04, 0.6, 2.0, lw + 0.26, 2.0, M("steel"), {"collide": false, "seg": 6})

## Морской контейнер на дне: ch — высота (меньше, если мелко), open — створки распахнуты
func _sea_container(lx: float, lz: float, ry: float, rz: float, c: Color, ch: float, open: bool) -> void:
	var m := Tex.mat("rust", c, true, 0.4, {"metallic": 0.3, "roughness": 0.8})
	var rib := Tex.mat("rust", c.darkened(0.35), true, 0.4, {"metallic": 0.3, "roughness": 0.8})
	push(Vector3(lx, _gy(lx, lz) - 0.15, lz), ry, rz)
	box(6.0, 0.15, 2.4, 0, 0, 0, m)
	box(6.0, ch, 0.1, 0, 0, 1.15, m)
	box(6.0, ch, 0.1, 0, 0, -1.15, m)
	box(0.1, ch, 2.4, -2.95, 0, 0, m)
	box(6.0, 0.1, 2.4, 0, ch - 0.1, 0, m)
	if open:
		box(0.08, ch, 1.15, 3.35, 0, 1.75, m, {"ry": 1.1})
		box(0.08, ch, 1.15, 3.2, 0, -1.8, m, {"ry": -1.3})
	else:
		box(0.1, ch, 2.4, 2.95, 0, 0, m)
	for sd: float in [-1.0, 1.0]:
		for i in 8:
			box(0.07, ch - 0.1, 0.03, -2.62 + i * 0.75, 0.05, sd * 1.215, rib, {"collide": false})
	pop()

## Название на борту (0.25): белые буквы на стали; ry — поворот надписи (лицом к +Z при 0)
func ship_name(txt: String, lp: Vector3, ry: float, px: float) -> void:
	if skip_geometry:
		return
	var lb := Label3D.new()
	lb.text = txt
	lb.font_size = 64
	lb.pixel_size = px
	lb.outline_size = 0
	lb.modulate = Color(0.92, 0.92, 0.88)
	lb.shaded = true
	lb.double_sided = false
	lb.visibility_range_end = 90.0
	lb.transform = xf * Transform3D(Basis(Vector3.UP, ry), lp)
	root.add_child(lb)

func _wreck() -> void:
	label("Обломки корабля")
	var hull := M("hull")
	var deck := M("planks")
	var rust := M("rust")
	var steel := M("steel")
	ground(26, 14, -2, 2, Tex.color_mat(Color(0.12, 0.1, 0.09), {"roughness": 0.3}), 0.2)   # мазут на песке
	# кормовая часть: трюм (вход с кормы и через разлом), над ним верхняя палуба с рубкой
	box(14, 0.3, 8, -8, 0, 0, deck)
	box(14, 4.5, 0.4, -8, 0, -4, hull)
	box(14, 4.5, 0.4, -8, 0, 4, hull)
	wall_z(8, 4.5, 0.4, -15, 0, 0, hull, 1.8, 2.4)
	# верхняя палуба с люком над трапом
	# люк длиннее трапа: под краем палубы проходят в полный рост (и NPC тоже)
	box(8.2, 0.3, 8.4, -10.9, 4.2, 0, deck)
	box(1.4, 0.3, 8.4, -1.7, 4.2, 0, deck)
	box(4.4, 0.3, 5.6, -4.6, 4.2, 1.4, deck)
	box(4.4, 0.06, 0.06, -4.6, 5.3, -1.4, steel, {"collide": false})       # ограждение люка
	for i in 4:
		box(0.06, 0.8, 0.06, -6.6 + i * 1.33, 4.5, -1.4, steel, {"collide": false})
	collider_box(Vector3(4.4, 1.0, 0.1), Vector3(-4.6, 5.0, -1.4))
	# трап из трюма на палубу
	stair(-8.5, 0.3, -2.6, 0.0, 4.2, 6.0, 2.0, steel)
	# переборка трюма и лампа
	for i in 3:
		box(0.25, 4.2, 0.25, -12.5 + i * 3.6, 0.3, 3.6, rust, {"collide": false})
	lamp(-9.0, 3.6, 2.5, 9.0, Color(1.0, 0.75, 0.45))
	# ватерлиния и иллюминаторы
	# 0.25: борт как у настоящего судна — красное днище до ватерлинии, белая полоса, швы листов,
	# ржавые потёки из иллюминаторов, планширь; на корме — название и порт приписки
	var antif := Tex.mat("rust", Color(0.62, 0.24, 0.2), true, 0.3, {"roughness": 0.85})
	var streak := Tex.mat("rust", Color(0.5, 0.32, 0.24), true, 0.6, {"roughness": 0.9})
	for sd: float in [-1.0, 1.0]:
		box(14.05, 1.15, 0.03, -8, 0.0, sd * 4.215, antif, {"collide": false})
		box(14.05, 0.16, 0.04, -8, 1.15, sd * 4.215, M("white"), {"collide": false})
		box(14.1, 0.14, 0.5, -8, 4.45, sd * 4.0, M("dark"), {"collide": false})
		for yy: float in [2.15, 3.6]:
			box(14.0, 0.04, 0.02, -8, yy, sd * 4.225, M("dark"), {"collide": false})
		for i in 6:
			box(0.04, 3.1, 0.02, -14.2 + i * 2.6 + 1.3, 1.31, sd * 4.225, M("dark"), {"collide": false})
		for i in 5:
			box(0.22 + (i % 2) * 0.08, 1.2 + (i % 3) * 0.3, 0.02, -13.5 + i * 2.6 + 0.05, 2.65 - (1.2 + (i % 3) * 0.3), sd * 4.23, streak, {"collide": false})
		for i in 5:
			cyl(0.3, 0.3, 0.1, 0, 0, 0, M("window"), {"rx": PI / 2.0, "collide": false, "center": Vector3(-13.5 + i * 2.6, 3.0, sd * 4.22), "seg": 10})
			ring(0.28, 0.38, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(-13.5 + i * 2.6, 3.0, sd * 4.25)), steel)
		# леер по борту — стоит на верхней палубе
		for i in 8:
			box(0.06, 0.9, 0.06, -14.6 + i * 1.95, 4.5, sd * 3.85, steel, {"collide": false})
		box(14, 0.06, 0.06, -8, 5.35, sd * 3.85, steel, {"collide": false})
		collider_box(Vector3(14, 1.0, 0.1), Vector3(-8, 5.0, sd * 3.85))
	ship_name("МЕРИДИАН", Vector3(-15.23, 3.55, 0.0), -PI / 2.0, 0.013)
	ship_name("Владивосток", Vector3(-15.23, 2.85, 0.0), -PI / 2.0, 0.0055)
	# спасательная шлюпка на шлюпбалках за левым бортом
	for dx: float in [-12.6, -9.4]:
		cyl(0.07, 0.08, 2.4, dx, 4.5, -3.95, steel, {"collide": false, "seg": 6})
		box(0.12, 0.12, 1.3, dx, 6.85, -4.55, steel, {"collide": false, "rx": -0.35})
		box(0.025, 1.2, 0.025, dx, 5.55, -5.15, M("rope"), {"collide": false})
	boat(-11.0, -5.15, 5.0, 0.0, Color(0.95, 0.45, 0.12), false, 3.6)
	ring(0.2, 0.32, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(-7.2, 3.9, 4.24)), Tex.color_mat(Color(0.95, 0.4, 0.15)))
	# рубка капитана: дверь к люку, окна, внутри стол и сейф
	var rx0 := -11.6
	var rw := M("rust")
	push(Vector3(rx0, 4.5, 0), 0.0)
	wall_open(6, 3, 0.2, 0, 0, -2.9, rw, [[-1.2, 1.4, 1.1, 2.1], [1.2, 1.4, 1.1, 2.1]], steel)
	wall_open(6, 3, 0.2, 0, 0, 2.9, rw, [[-1.2, 1.4, 1.1, 2.1], [1.2, 1.4, 1.1, 2.1]], steel)
	wall_open_z(5.6, 3, 0.2, -2.9, 0, 0, rw, [[0.0, 2.6, 1.0, 2.1]], steel)
	wall_open_z(5.6, 3, 0.2, 2.9, 0, 0, rw, [[0.0, 1.3, 0.0, 2.35], [-1.85, 0.8, 1.1, 2.0], [1.85, 0.8, 1.1, 2.0]], steel)
	box(6.4, 0.25, 6.4, 0, 3.0, 0, hull)
	box(5.6, 0.12, 5.6, 0, 0, 0, M("wood_dark"))
	table(-1.6, 1.4, 0.0, true)
	chair(-1.6, 0.7, 0.0)
	box(1.2, 1.0, 0.5, -2.4, 0, -1.6, steel)                       # штурвал на тумбе
	cyl(0.45, 0.45, 0.06, 0, 0, 0, M("wood_dark"), {"rx": PI / 2.0, "collide": false, "center": Vector3(-2.4, 1.45, -1.3), "seg": 10})
	box(0.9, 0.06, 0.02, -2.4, 1.42, -1.3, M("wood_dark"), {"collide": false})
	box(0.06, 0.9, 0.02, -2.4, 1.0, -1.3, M("wood_dark"), {"collide": false})
	lamp(0.0, 2.6, 0.0, 7.0)
	pop()
	crate("chest", rx0 + 1.5, -2.2, 4.62, PI, {"name": "Сейф капитана"})
	story_spot("log", wpos(rx0 - 1.35, 5.54, 1.55))       # журнал капитана — на столе в рубке
	crate("case_green", rx0 - 0.6, 2.3, 4.62, 0.0)
	# труба, мачта, прожектор — на крыше рубки
	cyl(0.25, 0.25, 3, rx0, 7.75, 0, M("metal"), {"collide": false})
	cyl(0.85, 0.95, 3.2, rx0 - 1.8, 7.75, 0, M("dark"), {"seg": 14})
	cyl(0.9, 0.9, 0.6, rx0 - 1.8, 9.6, 0, M("red"), {"collide": false, "seg": 14})
	box(0.6, 0.6, 1.4, rx0 + 2.5, 7.75, 0, steel, {"collide": false})
	# рваные края разлома
	for i in 4:
		box(0.4, 1.0 + i * 0.7, 0.8 + (i % 2), -0.8, 0, -3.5 + i * 2.3, hull, {"rz": 0.2 * (1 if i % 2 else -1), "force_collide": true})
	# голые шпангоуты в разломе: стоят на днище и сходятся балкой поверху
	for i in 4:
		var fx := 0.3 + i * 1.1
		var fh := 3.6 - i * 0.6
		box(0.25, 0.3, 8.0, fx, 0, 0, rust, {"collide": false})
		for sd: float in [-1.0, 1.0]:
			box(0.25, fh, 0.25, fx, 0.0, sd * 3.8, rust, {"collide": false})
		if i < 2:
			box(0.25, 0.25, 7.85, fx, fh - 0.25, 0, rust, {"collide": false})
	# нос, развёрнутый и наклонённый: борта врыты в песок, форштевень сходится клином
	push(Vector3(9, 0, 1), 0.35, 0.06)
	box(9, 0.3, 8, 0, 0, 0, deck)
	box(9, 6.2, 0.4, 0, -1.2, -4, hull)
	box(9, 6.2, 0.4, 0, -1.2, 4, hull)
	for sd: float in [-1.0, 1.0]:
		box(6.7, 6.2, 0.4, 7.0, -1.2, sd * 2.0, hull, {"ry": sd * 0.675, "force_collide": true})
		box(9.05, 2.35, 0.03, 0, -1.2, sd * 4.215, antif, {"collide": false, "sink": 0.0})
		box(9.05, 0.16, 0.04, 0, 1.15, sd * 4.215, M("white"), {"collide": false})
		box(6.7, 2.35, 0.03, 7.134, -1.2, sd * 2.168, antif, {"ry": sd * 0.675, "collide": false, "sink": 0.0})
		box(6.7, 0.16, 0.04, 7.134, 1.15, sd * 2.168, M("white"), {"ry": sd * 0.675, "collide": false})
		box(9.1, 0.14, 0.5, 0, 4.95, sd * 4.0, M("dark"), {"collide": false})
		ship_name("МЕРИДИАН", Vector3(0.8, 3.4, sd * 4.24), 0.0 if sd > 0.0 else PI, 0.016)
	box(5.0, 0.3, 4.6, 6.6, 0, 0, deck)
	box(2.4, 0.3, 1.8, 9.0, 0, 0, deck)
	box(0.5, 6.2, 0.5, 9.75, -1.2, 0, hull)
	cyl(0.35, 0.35, 0.6, 2, 0.3, -2, steel, {"seg": 10})   # кнехты
	cyl(0.35, 0.35, 0.6, 2, 0.3, 2, steel, {"seg": 10})
	box(1.4, 1.0, 1.4, 5.0, 0.3, 0, steel)                # брашпиль
	pop()
	# упавшая мачта — мостик с песка на борт кормы
	cyl(0.25, 0.3, 16, 0, 0, 0, deck, {"rz": PI / 2.0 - 0.06, "ry": 0.3, "collide": false, "center": Vector3(2, 0.7, 9)})
	push(Vector3(2, 0, 9), 0.3)
	collider_box(Vector3(16, 1.2, 0.6), Vector3(0, 0.6, 0))
	box(0.15, 0.15, 3.0, -4.0, 0.6, 0, deck, {"collide": false})
	pop()
	# якорь с цепью
	push(Vector3(10, 0, 10), 0.6, 1.3)
	cyl(0.12, 0.12, 2.6, 0, 0, 0, steel, {"collide": false, "seg": 8})
	box(1.6, 0.18, 0.18, 0, 2.2, 0, steel, {"collide": false})
	for sd: float in [-1.0, 1.0]:
		box(0.9, 0.18, 0.18, sd * 0.38, 0.12, 0, steel, {"collide": false, "rz": sd * 0.6})
	pop()
	for i in 12:
		var cp := Vector3(10, 0, 10).lerp(Vector3(13.5, 0, 3.0), i / 11.0)
		ring(0.07, 0.13, Transform3D(Basis(Vector3.FORWARD, PI / 2.0 * (i % 2)), cp + Vector3(0, 0.1, 0)), steel)
	# спасательная шлюпка и круг
	boat(-6, 9.5, 0.0, 0.5, Color(0.95, 0.5, 0.2), true, 4.2)
	ring(0.25, 0.42, Transform3D(Basis.IDENTITY, Vector3(-3.0, 0.08, 11.0)), M("cloth_red"))
	ring(0.25, 0.42, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(-6.0, 2.8, 4.25)), M("cloth_red"))
	# смытые контейнеры и груз
	_container(15, -9, Color(0.35, 0.5, 0.7), 0.5)
	_container(-4, -11, Color(0.75, 0.42, 0.25), -0.3)
	for i in 5:
		crate_deco(17.5 + (i % 3) * 1.1, -4.5 + (i / 3) * 1.2, 0.0, i * 0.4)
	crate_deco(18.0, -4.3, 0.7, 0.2)
	pallet(13, -4, 0.3)
	barrel_deco(-1.5, -8.0, 0.0, Color(0.6, 0.75, 1.0))
	barrel_deco(-0.8, -8.6, 0.0, Color(0.6, 0.75, 1.0))
	rope_coil(-2, 6.5)
	rope_coil(4.5, -6)
	for i in 6:
		box(2.0 + world.rng.randf() * 1.5, 0.08, 0.25, world.rng.randf_range(-14, 16), 0, world.rng.randf_range(6, 14), deck, {"ry": world.rng.randf() * 3.0, "collide": false})
	rock_deco(-17, 8, 1.4)
	rock_deco(20, 6, 1.1)
	crate("wood", -10, -2, 0.3, 0.2, {"loot": "wreck", "no_respawn": true})
	crate("wood", -5, 2.5, 0.3, 0.4)
	crate("barrel", -13, 2.5, 0.3)
	crate("barrel", 6, -8)
	crate("wood", 10, 1, 0.3, -0.3)
	crate("barrel", 16.5, -6.5)
	mon["spawn"] = wpos(-4, 0.5, 15)
	view(Vector3(-0.5, 1.7, 2.5), Vector3(-8.0, 2.5, -2.6))
	view(Vector3(-2.5, 6.3, 1.5), Vector3(-11.6, 5.5, 0.0))
	view(Vector3(-9.6, 6.2, 0.6), Vector3(-13.5, 5.2, -1.0))

func _lighthouse() -> void:
	label("Маяк")
	cyl(4.0, 4.2, 0.6, 0, 0, 0, M("stone"), {"seg": 18})
	# башня из 16 граней: внутри пусто, дверь со стороны +Z, винтовая лестница наверх
	const N := 16
	var step := TAU / N
	for i in 6:
		var y0 := 0.6 + i * 3.5
		var r_out := 3.2 - (i + 0.5) * 0.15
		var rc := r_out - 0.175
		var segw := 2.0 * r_out * tan(PI / N) + 0.06
		var wm := M("white") if i % 2 else M("red")
		for k in N:
			var a := k * step
			if i == 0 and k == 0:
				box(segw, 1.1, 0.35, 0, y0 + 2.4, rc, wm, {"ry": a})
				_reg_door(Vector3(0, y0, rc), 1.15, 2.4)
				continue
			box(segw, 3.5, 0.35, sin(a) * rc, y0, cos(a) * rc, wm, {"ry": a})
	# окна по спирали
	for i in 5:
		var kw: int = [3, 6, 10, 13, 1][i]
		var a := kw * step
		var yy := 4.5 + i * 3.6
		var rr := 3.2 - (yy - 0.6) / 3.5 * 0.15 - 0.17
		box(0.7, 1.1, 0.42, sin(a) * rr, yy, cos(a) * rr, M("window"), {"ry": a, "collide": false})
		box(0.9, 0.1, 0.5, sin(a) * (rr + 0.05), yy - 0.1, cos(a) * (rr + 0.05), M("white"), {"ry": a, "collide": false})
	# винтовая лестница вокруг столба: 85 ступеней по 25 см, 16 на оборот
	cyl(0.35, 0.35, 21.3, 0, 0.6, 0, M("stone"), {"seg": 10})
	var ang := atan(0.25 / (1.15 * step))
	for k in 85:
		var ac := (3 + k + 0.5) * step
		var yt := 0.6 + (k + 1) * 0.25
		box(0.66, 0.12, 1.6, sin(ac) * 1.15, yt - 0.12, cos(ac) * 1.15, M("wood_dark") if k % 2 else M("planks"), {"ry": ac, "collide": false})
		var yc := yt - 0.125 - 0.1 / cos(ang)
		_box_shape(Vector3(0.62 / cos(ang), 0.2, 1.6), Transform3D(Basis(Vector3.UP, ac) * Basis(Vector3.FORWARD, -ang), Vector3(sin(ac) * 1.15, yc, cos(ac) * 1.15)))
		# перила у стены
		if k % 2 == 0:
			box(0.05, 1.0, 0.05, sin(ac) * 1.9, yt, cos(ac) * 1.9, M("dark"), {"collide": false})
	# путь по винтовой лестнице для NPC: от входа по ступеням до пола фонарной комнаты
	var spath: Array = [_xw(sin(2.4 * step) * 1.5, 0.6, cos(2.4 * step) * 1.5)]
	for k in range(1, 85, 2):
		var ac2 := (3 + k + 0.5) * step
		spath.append(_xw(sin(ac2) * 1.15, 0.6 + (k + 1) * 0.25, cos(ac2) * 1.15))
	spath.append(_xw(sin(9.6 * step) * 1.3, 21.9, cos(9.6 * step) * 1.3))
	_add_climb({"kind": "stair", "path": spath, "r": 3.6})
	# освещение внутри башни (горит всегда — там темно и днём)
	for ly: float in [3.5, 10.5, 17.5]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.85, 0.6)
		l.omni_range = 6.5
		l.light_energy = 0.8
		l.shadow_enabled = false
		l.position = xf * Vector3(0.9, ly, 0.9)
		root.add_child(l)
	# верх: пол фонарной комнаты (над последним витком — проём) и галерея вокруг
	var ytop := 21.9
	for k in N:
		var a := (k + 0.5) * step
		if k >= 8 and k <= 14:
			box(2.0 * 2.05 * tan(PI / N) + 0.05, 0.3, 1.7, sin(a) * 1.2, ytop - 0.3, cos(a) * 1.2, M("dark"), {"ry": a})
		box(2.0 * 3.45 * tan(PI / N) + 0.05, 0.3, 1.4, sin(a) * 2.75, ytop - 0.3, cos(a) * 2.75, M("dark"), {"ry": a})
		# перила галереи
		var ra := k * step
		box(0.06, 1.0, 0.06, sin(ra) * 3.35, ytop, cos(ra) * 3.35, M("dark"), {"collide": false})
		box(1.32, 0.06, 0.06, sin(a) * 3.33, ytop + 0.95, cos(a) * 3.33, M("dark"), {"collide": false, "ry": a})
		collider_box(Vector3(1.34, 1.1, 0.08), Vector3(sin(a) * 3.33, ytop + 0.55, cos(a) * 3.33), a)
	# ограждение проёма лестницы
	var ra0 := 15 * step
	box(0.05, 1.0, 0.05, sin(ra0) * 2.0, ytop, cos(ra0) * 2.0, M("dark"), {"collide": false})
	box(0.06, 0.06, 1.65, sin(ra0) * 1.2, ytop + 0.95, cos(ra0) * 1.2, M("dark"), {"collide": false, "ry": ra0})
	collider_box(Vector3(0.08, 1.1, 1.7), Vector3(sin(ra0) * 1.2, ytop + 0.55, cos(ra0) * 1.2), ra0)
	# фонарная комната: восьмигранное остекление с дверью на галерею
	var pane := StandardMaterial3D.new()
	pane.albedo_color = Color(0.75, 0.9, 1.0, 0.22)
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.roughness = 0.05
	pane.metallic = 0.3
	for k in 8:
		var a := (k + 0.5) * TAU / 8.0
		var ra := k * TAU / 8.0
		box(0.09, 2.4, 0.09, sin(ra) * 2.08, ytop, cos(ra) * 2.08, M("dark"), {"collide": false})
		if k == 5:
			box(1.7, 0.3, 0.07, sin(a) * 2.0, ytop + 2.1, cos(a) * 2.0, M("dark"), {"ry": a})
			continue
		box(1.7, 2.4, 0.04, sin(a) * 2.0, ytop, cos(a) * 2.0, pane, {"ry": a})
		box(1.7, 0.5, 0.07, sin(a) * 2.0, ytop, cos(a) * 2.0, M("dark"), {"ry": a, "collide": false})
	cyl(2.35, 2.35, 0.15, 0, ytop + 2.4, 0, M("dark"), {"seg": 8, "ry": PI / 8.0})
	cyl(0.0, 2.7, 1.8, 0, ytop + 2.55, 0, M("red"), {"collide": false, "seg": 8, "ry": PI / 8.0})
	cyl(0.08, 0.08, 1.2, 0, ytop + 4.3, 0, M("dark"), {"collide": false, "seg": 6})
	# сам фонарь: тумба на столбе и линза; рядом рубильник
	box(0.9, 0.5, 0.9, 0, ytop, 0, M("steel"))
	var glass := Tex.color_mat(Color(1.0, 0.95, 0.7), {"emission": Color(1.0, 0.82, 0.38), "emission_energy": 0.6}).duplicate() as StandardMaterial3D
	cyl(0.55, 0.55, 1.1, 0, ytop + 0.5, 0, glass, {"collide": false, "seg": 12})
	cyl(0.6, 0.6, 0.1, 0, ytop + 1.6, 0, M("dark"), {"collide": false, "seg": 12})
	var sw := mon_switch("lamp", 0.0, ytop + 0.45, 0.5, "Фонарь маяка")
	box(0.25, 0.35, 0.08, 0.0, ytop + 0.1, 0.48, M("red"), {"collide": false})
	# добыча за подъём: сундук на галерее и кейс с зелёной картой у фонаря
	crate("chest", 2.75, 0.0, ytop, PI / 2.0, {"name": "Сундук смотрителя"})
	crate("case_green", -0.95, -0.85, ytop, 4.0)
	# дверной проём внизу: козырёк и ступени
	box(1.7, 0.15, 0.5, 0, 2.9, 3.3, M("white"), {"collide": false})
	box(1.8, 0.3, 1.2, 0, 0.0, 4.3, M("stone"))
	view(Vector3(0.2, 1.7, 2.4), Vector3(1.4, 2.6, -0.6))
	view(Vector3(-2.1, 10.2, 0.6), Vector3(1.0, 11.0, 0.3))
	view(Vector3(-0.9, ytop + 1.7, -1.2), Vector3(0.9, ytop + 0.4, 1.0))
	view(Vector3(0.5, ytop + 1.7, 2.85), Vector3(2.9, ytop + 0.6, -1.0))
	# вращающийся луч
	var beam := Node3D.new()
	beam.position = Vector3(0, 23.0, 0)
	root.add_child(beam)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(1.0, 0.94, 0.63, 0.1)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.disable_fog = true
	bm.no_depth_test = false
	for s: float in [1.0, -1.0]:
		var cone := MeshInstance3D.new()
		cone.mesh = Models.cyl(6.0, 0.0, 70.0, 16)
		cone.material_override = bm
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.rotation.z = s * PI / 2.0
		cone.position.x = s * 35.0
		beam.add_child(cone)
	# фонарь горит с самого начала; его можно погасить (и зажечь снова) рубильником наверху
	var bd := {"node": beam, "glass": glass, "on": true}
	world.beams.append(bd)
	sw["beam"] = bd
	sw["on"] = true
	# дом смотрителя
	var hx := 9.0
	house(hx, 0, 0, 8, 6, 3, M("brick"), M("red"), {"chimney": true, "gable": M("white"), "glass": true, "frame": M("white"), "trim": M("white"),
		"shutter": Color(0.2, 0.35, 0.6), "flowers": true, "lantern": true, "door_c": Color(0.2, 0.35, 0.6)})
	# 0.24: спасательный круг и якорь у дома, клумба, мачта с сигнальными флагами
	ring(0.22, 0.34, Transform3D(Basis(Vector3.FORWARD, PI / 2.0), Vector3(hx + 4.07, 1.7, 1.6)), M("cloth_red"))
	flower_bed(hx - 2.2, 4.0, 2.4, 0.8)
	var mx := hx + 5.0
	var mz := -3.8
	cyl(0.06, 0.08, 7.0, mx, 0, mz, M("white"), {"seg": 6})
	box(2.2, 0.05, 0.05, mx, 6.2, mz, M("white"), {"collide": false})
	var flag_c := [Color(0.9, 0.15, 0.15), Color(0.95, 0.85, 0.15), Color(0.15, 0.3, 0.75), Color(0.95, 0.95, 0.95)]
	for k in 4:
		box(0.5, 0.45, 0.03, mx + (k % 2) * 1.6 - 0.8, 5.65 - (k / 2) * 0.55, mz, Tex.mat("cloth", flag_c[k], false, 1.0, {"double": true}), {"collide": false})
	ground(1.4, 5.5, hx, 6.0, M("gravel"))
	ground(5.0, 1.3, hx - 3.0, 5.5, M("gravel"), 0.25)
	# сарай с лодкой
	house(-7, 6, PI / 2.0, 3.6, 3.0, 2.4, M("planks"), M("wood_dark"), {"flat": true, "kind": "store", "interior": true})
	boat(-6.5, 10.0, 0.0, 0.3, Color(0.3, 0.55, 0.75), true)
	# забор двора, фонари, скамейка
	var pk := M("white")
	fence(hx - 5.5, 4.5, hx - 1.2, 9.0, pk)
	fence(hx + 1.2, 9.0, hx + 5.5, 4.5, pk)
	fence(hx + 5.5, 4.5, hx + 5.5, -4.0, pk)
	lamp_post(hx - 1.8, 8.5)
	lamp_post(2.2, 5.5)
	bench(hx + 3.0, 4.6, 0.0, 1.6)
	woodpile(hx + 4.6, -2.0, PI / 2.0)
	barrel_deco(hx - 4.8, -3.6)
	rock_deco(-5, -6, 1.2)
	rock_deco(-8, -3, 0.8)
	rock_deco(4, -8, 1.5)
	crate("wood", hx - 2.5, -1.8, 0.12, 0.1)
	crate("chest", hx + 2.5, -1.8, 0.12, -0.2)
	crate("barrel", hx + 5, 3)
	crate("barrel", -4, -4)

## Площадка радиовышки с люком для лестницы (люк: x ±0.55, z −0.45…1.05) и перилами
func _radio_deck(w2: float, y: float) -> void:
	var st := M("steel")
	var hx := 0.55
	var z0 := -0.45
	var z1 := 1.05
	box(w2 - hx, 0.08, w2 * 2.0, -(w2 + hx) / 2.0, y, 0, st)
	box(w2 - hx, 0.08, w2 * 2.0, (w2 + hx) / 2.0, y, 0, st)
	box(hx * 2.0, 0.08, z0 + w2, 0, y, (z0 - w2) / 2.0, st)
	if w2 - z1 > 0.05:
		box(hx * 2.0, 0.08, w2 - z1, 0, y, (z1 + w2) / 2.0, st)
	for s: float in [-1.0, 1.0]:
		box(w2 * 2.0, 0.06, 0.06, 0, y + 1.0, s * w2, M("dark"), {"collide": false})
		box(0.06, 0.06, w2 * 2.0, s * w2, y + 1.0, 0, M("dark"), {"collide": false})
		collider_box(Vector3(w2 * 2.0, 1.1, 0.06), Vector3(0, y + 0.6, s * w2))
		collider_box(Vector3(0.06, 1.1, w2 * 2.0), Vector3(s * w2, y + 0.6, 0))

func _radio() -> void:
	label("Радиовышка")
	var metal := tinted("metal", Color(0.75, 0.25, 0.17), {"metallic": 0.4, "roughness": 0.6})
	var hh := 5.0
	var levels := 6
	box(6.2, 0.5, 6.2, 0, 0, 0, M("concrete"))
	for k in levels:
		var w := 2.6 - k * 0.35
		var w2 := 2.6 - (k + 1) * 0.35
		for sv: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			box(0.15, hh, 0.15, sv.x * (w + w2) / 2.0, k * hh, sv.y * (w + w2) / 2.0, metal, {"collide": k == 0})
		for s: float in [-1.0, 1.0]:
			box(w2 * 2.0, 0.12, 0.12, 0, (k + 1) * hh, s * w2, metal, {"collide": false})
			box(0.12, 0.12, w2 * 2.0, s * w2, (k + 1) * hh, 0, metal, {"collide": false})
			var diag := sqrt(w * w * 4.0 + hh * hh)
			box(diag, 0.08, 0.08, 0, k * hh + hh / 2.0 - 0.04, s * w, metal, {"collide": false, "rz": atan2(hh, w * 2.0) * (1.0 if k % 2 else -1.0)})
		if k == 1 or k == 3:
			_radio_deck(w2, (k + 1) * hh + 0.12)
	# лестница по центру через люки площадок: до верхней площадки на 20 м, наверху — ящик
	ladder(0.0, 0.5, 0.0, 4.0 * hh + 0.2 - 0.5, 0.0, M("steel"), 0.85, 1.4)
	crate("military", -0.88, 0.0, 4.0 * hh + 0.2, PI / 2.0)
	view(Vector3(0.9, 4.0 * hh + 1.9, 0.9), Vector3(-6.0, 4.0 * hh - 4.0, -8.0))
	var lamp_n := MeshInstance3D.new()
	lamp_n.mesh = Models.sphere(0.3, 8, 6)
	lamp_n.material_override = Tex.color_mat(Color(1, 0.1, 0.1), {"emission": Color(1, 0.1, 0.1), "emission_energy": 3.0})
	lamp_n.position = Vector3(0, levels * hh + 0.3, 0)
	root.add_child(lamp_n)
	world.blinkers.append(lamp_n)
	cyl(1.2, 1.2, 0.15, 0, 0, 0, M("metal"), {"rx": 1.1, "collide": false, "center": Vector3(0.9, 18, 0.9)})
	cyl(0.9, 0.9, 0.12, 0, 0, 0, M("white"), {"rx": -1.0, "ry": 0.8, "collide": false, "center": Vector3(-0.8, 12, -0.7)})
	cyl(0.04, 0.04, 1.0, 0, 0, 0, M("dark"), {"rx": -1.0, "ry": 0.8, "collide": false, "center": Vector3(-0.6, 12.3, -0.3)})
	# бункер с окнами и дверью
	var bx := 10.0
	var cn := M("concrete")
	var fr := M("steel")
	wall_open(10, 3.5, 0.5, bx, 0, -3.5, cn, [[-2.5, 1.4, 1.3, 2.3]], fr)
	wall_open(10, 3.5, 0.5, bx, 0, 3.5, cn, [[-1.0, 1.6, 0.0, 2.3], [-3.6, 1.2, 1.3, 2.3]], fr)
	wall_open_z(6.5, 3.5, 0.5, bx - 5, 0, 0, cn, [[0.0, 1.4, 1.3, 2.3]], fr)
	wall_open_z(6.5, 3.5, 0.5, bx + 5, 0, 0, cn, [])
	box(10.8, 0.4, 7.8, bx, 3.5, 0, cn)
	box(10.8, 0.5, 0.25, bx, 3.9, 3.8, cn, {"collide": false})
	box(10.8, 0.5, 0.25, bx, 3.9, -3.8, cn, {"collide": false})
	box(1.4, 0.8, 1.0, bx + 3.0, 3.9, -1.5, fr)            # кондиционер
	cyl(0.06, 0.06, 4.0, bx - 3.5, 3.9, 1.5, fr, {"collide": false, "seg": 6})   # мачта
	cyl(0.7, 0.7, 0.1, 0, 0, 0, M("white"), {"rx": -0.9, "collide": false, "center": Vector3(bx - 1.0, 4.7, 1.0)})
	box(0.1, 0.1, 6.0, bx + 5.4, 0.2, 0, M("dark"), {"collide": false})
	for i in 7:
		box(0.6, 0.06, 0.05, bx + 5.35, 0.4 + i * 0.5, 2.6, fr, {"collide": false})
	box(10.0, 0.08, 6.4, bx, 0, 0, M("tarmac"), {"collide": false})
	# внутри: комната связистов и запертая серверная за стальной дверью (зелёная карта + питание от генератора)
	table(bx - 2.5, -2.6, 0.0, true)
	table(bx - 0.9, -2.6, 0.0, true)
	chair(bx - 2.5, -1.9, PI)
	box(0.8, 0.42, 1.9, bx - 4.2, 0.08, 1.6, M("olive"))
	wall_open_z(6.5, 3.5, 0.3, bx + 2.0, 0, 0, cn, [[0.0, 1.2, 0.0, 2.3]])
	box(1.5, 1.0, 0.6, bx + 3.4, 0, -2.6, M("metal"))
	box(1.0, 0.35, 0.02, bx + 3.4, 0.7, -2.29, M("screen"), {"collide": false})
	for i in 3:
		box(0.6, 2.2, 0.9, bx + 4.45, 0, -0.6 + i * 1.0, M("dark"))
		for k in 4:
			box(0.02, 0.06, 0.5, bx + 4.14, 0.5 + k * 0.4, -0.6 + i * 1.0, M("screen"), {"collide": false})
	box(1.2, 0.6, 0.03, bx + 1.82, 2.5, 0.0, M("yellow"), {"collide": false, "ry": PI / 2.0})   # табличка «серверная»
	# генератор за бункером: даёт питание считывателю на 5 минут, но шумит — сбегаются враги
	var gen := mon_switch("generator", bx - 2.5, 0.9, -5.35, "Генератор")
	switch_light(gen, bx - 1.9, 1.3, -5.4, Color(0.3, 1.0, 0.4))
	switch_light(gen, bx - 0.5, 3.0, 0.0, Color(1.0, 0.92, 0.75), 9.0)
	switch_light(gen, bx + 3.4, 3.0, 0.5, Color(1.0, 0.92, 0.75), 7.0)
	box(0.3, 0.4, 0.1, bx - 2.5, 0.75, -5.4, M("red"), {"collide": false})
	var sdoor := mon_door(bx + 2.0, 0.0, 0.0, -PI / 2.0, 1.2, 2.3, "keycard_green", "Дверь серверной", gen)
	# без ссылки рубильник → дверь (дверь уже ссылается на рубильник; цикл словарей ломает сравнение ==)
	gen["on_change"] = func() -> void: Monuments.apply_door(sdoor)
	story_spot("radio_gen", gen)
	story_spot("tx", wpos(bx + 3.4, 1.15, -2.3))          # передатчик серверной (сюжет)
	# кабель от вышки к бункеру
	for i in 6:
		box(1.0, 0.08, 0.08, 2.2 + i * 0.9, 0.04, 0.6 + sin(i) * 0.2, M("dark"), {"collide": false, "ry": 0.15})
	# генератор и топливо
	box(1.8, 1.2, 1.1, bx - 2.5, 0, -6.0, M("olive"))
	cyl(0.08, 0.08, 1.0, bx - 2.0, 1.2, -6.3, M("dark"), {"collide": false, "seg": 6})
	for i in 2:
		cyl(0.8, 0.8, 3.0, 0, 0, 0, M("white"), {"rz": PI / 2.0, "collide": false, "center": Vector3(bx + 2.5, 1.1, -6.0 - i * 1.9)})
		for sx: float in [-1.0, 1.0]:
			box(0.2, 0.4, 1.4, bx + 2.5 + sx * 1.0, 0, -6.0 - i * 1.9, M("concrete"), {"collide": false})
	collider_box(Vector3(3.2, 1.9, 3.6), Vector3(bx + 2.5, 0.95, -6.95))
	# сетчатый забор вокруг
	var F := 15.5
	var fm := M("steel")
	fence(-F, -F, F, -F, fm, 2.0)
	fence(-F, -F, -F, F, fm, 2.0)
	fence(F, -F, F, F, fm, 2.0)
	fence(-F, F, -2.5, F, fm, 2.0)
	fence(2.5, F, F, F, fm, 2.0)
	box(1.0, 0.7, 0.05, -4.0, 1.0, F + 0.05, M("yellow"), {"collide": false})
	lamp_post(-F + 0.5, F - 0.5, 4.5)
	lamp_post(F - 0.5, -F + 0.5, 4.5)
	lamp_post(bx - 2.0, 4.6, 3.8)
	for i in 6:
		box(2, 0.9, 0.7, -8 + i * 3.5 * (1.0 if i % 2 else 0.6), 0, -9 + (i % 3) * 1.5, M("concrete"), {"ry": i * 0.7})
	car_wreck(-9, 9, 0.6, Color(0.55, 0.6, 0.75))
	# 0.24: большая спутниковая тарелка на постаменте и растяжки вышки
	cyl(0.9, 1.1, 0.4, -11.5, 0, 1.0, M("concrete"), {"seg": 10})
	cyl(0.25, 0.3, 2.4, -11.5, 0.4, 1.0, M("steel"), {"seg": 8})
	cyl(2.2, 2.2, 0.12, 0, 0, 0, M("white"), {"rx": 0.8, "ry": 0.6, "collide": false, "center": Vector3(-11.5, 3.3, 1.0), "seg": 18})
	cyl(0.6, 0.0, 0.5, 0, 0, 0, M("white"), {"rx": 0.8 + PI, "ry": 0.6, "collide": false, "center": Vector3(-11.5 - 0.15 * sin(0.6), 3.0, 1.0 - 0.15 * cos(0.6)), "seg": 12})
	for k in 3:
		var fa := 0.6 + k * TAU / 3.0
		box(0.04, 1.8, 0.04, -11.5 + sin(0.6) * 0.8 + cos(fa) * 0.7, 3.2, 1.0 + cos(0.6) * 0.8 - sin(fa) * 0.7, M("dark"), {"collide": false, "rx": -0.5})
	collider_box(Vector3(2.0, 2.8, 2.0), Vector3(-11.5, 1.4, 1.0))
	for sv: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var top := Vector3(sv.x * 1.2, 15.0, sv.y * 1.2)
		var anc := Vector3(sv.x * 11.5, 0.35, sv.y * 11.5)
		var dv := anc - top
		var mid := (anc + top) / 2.0
		box(dv.length(), 0.03, 0.03, mid.x, mid.y - 0.015, mid.z, M("dark"), {"collide": false, "ry": atan2(-dv.z, dv.x), "rz": atan2(dv.y, Vector2(dv.x, dv.z).length())})
		box(0.6, 0.35, 0.6, anc.x, 0, anc.z, M("concrete"), {"collide": false})
	crate("wood", bx - 2.5, 1.5, 0.08, 0.2)
	crate("military", bx + 3.0, 2.6, 0.08, 0.0)
	crate("case_blue", bx + 3.2, -1.4, 0.08, 0.3)
	crate("barrel", -5, 6)
	crate("barrel", -4.2, 6.6)
	crate("chest", 4, -7, 0, 0.6)
	view(Vector3(bx - 3.2, 1.7, 1.8), Vector3(bx + 2.0, 1.1, 0.0))
	view(Vector3(bx + 2.5, 1.7, 2.7), Vector3(bx + 4.4, 0.8, -1.2))
	view(Vector3(bx - 0.3, 1.7, -4.3), Vector3(bx - 2.5, 0.8, -6.0))

func _ruins() -> void:
	label("Заброшенная деревня")
	var br := M("brick")
	var fr := M("wood_dark")
	var houses := [Vector3(-10, -8, 0), Vector3(9, -9, 0.3), Vector3(-9, 10, -0.2), Vector3(10, 9, 0.1)]
	for idx in houses.size():
		var hx: float = houses[idx].x
		var hz: float = houses[idx].y
		var h1 := 2.8
		var h2 := 1.2 + (idx % 2) * 1.4
		wall_open(7, h1, 0.35, hx, 0, hz - 2.5, br, [[-1.8, 1.0, 1.0, 2.0], [1.8, 1.0, 1.0, 2.0]], fr)
		wall_open(7, h2, 0.35, hx, 0, hz + 2.5, br, [[0.0, 1.4, 0.0, 2.35]] if h2 > 2.2 else [[0.0, 1.4, 0.0, h2 + 1.0]])
		wall_open_z(5, h2 if idx % 2 else h1, 0.35, hx - 3.5, 0, hz, br, [[0.0, 0.9, 1.0, 1.9]] if (h2 if idx % 2 else h1) > 2.0 else [])
		if idx != 2:
			wall_z(5, 1.0 + idx * 0.4, 0.35, hx + 3.5, 0, hz, br, 1.4 if idx == 1 else 0.0)
		ground(6.6, 4.6, hx, hz, M("wood_dark"))
		if idx == 0:
			box(7.4, 0.2, 3, hx, h1, hz - 1.3, M("planks"), {"rx": 0.15, "collide": false})
		# обгоревшие балки крыши
		for i in 3:
			box(0.18, 0.18, 5.4, hx - 2.5 + i * 2.4, h1 - 0.1 - (i % 2) * 0.9, hz, fr, {"rx": 0.25 * (i - 1), "rz": 0.2 * (i % 2), "collide": false})
		# гнилая мебель, обломки
		box(1.2, 0.07, 0.75, hx + 1.4, 0.3, hz - 1.4, M("wood_dark"), {"rz": 0.4, "collide": false})
		box(0.9, 0.4, 1.9, hx - 2.4, 0, hz + 0.6, fr, {"rz": 0.08})
		for i in 4:
			box(0.6 + world.rng.randf(), 0.3 + world.rng.randf() * 0.4, 0.5 + world.rng.randf(), hx + (world.rng.randf() - 0.5) * 8.0, 0, hz + 3.5 + world.rng.randf() * 2.0, br, {"ry": world.rng.randf() * 3.0, "collide": false})
		rubble(hx, hz + 3.0, 2.5, 8, br)
		bush_deco(hx + 3.8, hz - 2.8, 0.9)
		bush_deco(hx - 3.9, hz + 2.2, 0.7)
		crate(["wood", "chest", "barrel", "military"][idx % 4], hx - 1.5, hz - 1, 0, 0.3 * idx)
	# часовня с колокольней
	push(Vector3(0, 0, -17), 0.0)
	wall_open(8, 4.0, 0.4, 0, 0, 3.0, br, [[0.0, 1.6, 0.0, 2.8]], fr)
	wall_open(8, 2.2, 0.4, 0, 0, -3.0, br, [[0.0, 1.0, 1.2, 2.2]])
	wall_open_z(6, 4.0, 0.4, -4.0, 0, 0, br, [[-1.2, 0.8, 1.4, 3.0], [1.2, 0.8, 1.4, 3.0]], fr)
	wall_open_z(6, 3.0, 0.4, 4.0, 0, 0, br, [[1.2, 0.8, 1.4, 3.0]], fr)
	# 0.23: колокольня полая — вход в часовню через неё (раньше глухая башня закрывала дверь), а по наружной
	# лестнице можно забраться в звонницу к колоколу и сундуку звонаря
	push(Vector3(0, 0, 4.8), 0.0)
	var TW := 3.0
	var tt := 0.35
	var zf := TW / 2.0 - tt / 2.0
	var bell_win := [0.0, 0.9, 6.9, 8.0]
	# дверь и окно звонницы над ней — двумя ярусами: проёмы с общим центром в одной стене дали бы сплошной подоконник через дверь
	for zs: float in [zf, -zf]:
		wall_open(TW, 6.9, tt, 0, 0, zs, br, [[0.0, 1.5, 0.0, 2.8]], fr)
		wall_open(TW, 1.6, tt, 0, 6.9, zs, br, [[0.0, 0.9, 0.0, 1.1]], fr)
	wall_open_z(TW - tt * 2.0, 8.5, tt, -zf, 0, 0, br, [bell_win], fr)
	wall_open_z(TW - tt * 2.0, 8.5, tt, zf, 0, 0, br, [[0.0, 1.0, 6.1, 8.0]], fr)
	# каменные карнизы ярусов
	for cy: float in [2.9, 5.9]:
		box(TW + 0.2, 0.18, TW + 0.2, 0, cy, 0, M("stone"), {"collide": false})
	# пол звонницы, свод и шатёр
	box(TW - tt * 2.0 + 0.02, 0.15, TW - tt * 2.0 + 0.02, 0, 5.95, 0, M("wood_dark"))
	box(3.4, 0.3, 3.4, 0, 8.5, 0, M("stone"))
	cyl(0.0, 2.2, 2.0, 0, 8.8, 0, M("wood_dark"), {"collide": false, "seg": 4, "ry": PI / 4.0})
	cyl(0.05, 0.05, 1.2, 0, 10.6, 0, M("dark"), {"collide": false, "seg": 5})
	box(0.6, 0.06, 0.06, 0, 11.4, 0, M("dark"), {"collide": false})
	# колокол на балке и верёвка
	box(TW - tt * 2.0, 0.2, 0.2, 0, 7.95, 0, M("wood_dark"), {"collide": false})
	cyl(0.35, 0.55, 0.7, 0, 7.25, 0, Tex.color_mat(Color(0.65, 0.5, 0.25), {"metallic": 0.7, "roughness": 0.35}), {"collide": false, "seg": 12})
	cyl(0.08, 0.08, 0.25, 0, 7.05, 0, M("dark"), {"collide": false, "seg": 6})
	cyl(0.015, 0.015, 0.9, 0.2, 6.15, 0.1, M("rope"), {"collide": false, "seg": 4})
	# деревянные жалюзи в проёмах звонницы
	for k in 3:
		var ry_w: float = [0.0, PI, -PI / 2.0][k]
		push(Vector3(0, 0, 0), ry_w)
		for j in 4:
			box(0.86, 0.04, 0.22, 0, 7.1 + j * 0.24, zf, M("wood_dark"), {"collide": false, "rx": -0.5})
		pop()
	# наружная лестница к проёму звонницы
	ladder(TW / 2.0 + 0.06, 0.0, 0.0, 6.1, PI / 2.0, M("wood_dark"), 1.1, 2.0)
	crate("chest", -0.62, -0.55, 6.1, 0.2, {"late": true, "name": "Сундук звонаря"})
	pop()
	# алтарь, подсвечники и кафедра у дальней стены
	box(1.8, 0.95, 0.8, 0, 0, -2.2, M("stone"))
	box(2.0, 0.06, 0.95, 0, 0.95, -2.2, M("white"), {"collide": false})
	for sx: float in [-0.7, 0.7]:
		cyl(0.04, 0.05, 0.35, sx, 1.01, -2.2, M("bone"), {"collide": false, "seg": 6})
	box(0.6, 1.1, 0.6, 2.6, 0, -1.6, M("wood_dark"))
	for i in 3:
		bench(-1.7 + (i % 2) * 3.4, -0.9 + i * 1.2, 0.0, 2.2)
	pop()
	# кладбище
	for i in 7:
		var gx := -15.0 + (i % 4) * 1.8
		var gz := -18.0 + (i / 4) * 2.4
		box(0.12, 1.0, 0.12, gx, 0, gz, M("wood_dark"), {"collide": false, "rz": world.rng.randf_range(-0.2, 0.2)})
		box(0.6, 0.1, 0.12, gx, 0.65, gz, M("wood_dark"), {"collide": false})
		box(0.7, 0.2, 1.6, gx, 0, gz + 0.9, M("dirt"), {"collide": false})
		if not mon.has("graves"):
			mon["graves"] = []
		(mon["graves"] as Array).append(wpos(gx, 0, gz + 0.9))
	fence(-17, -20, -9, -20, M("wood_dark"), 0.9)
	fence(-17, -20, -17, -13, M("wood_dark"), 0.9)
	# сухие деревья, телега, колодец
	for dt: Vector2 in [Vector2(16, -2), Vector2(-17, 2), Vector2(-14.5, 16.5)]:
		cyl(0.18, 0.25, 4.5, dt.x, 0, dt.y, M("bark"), {"seg": 7})
		for k in 3:
			cyl(0.05, 0.09, 1.8, 0, 0, 0, M("bark"), {"collide": false, "seg": 5, "rz": 0.9 - k * 0.6, "ry": k * 2.1, "center": Vector3(dt.x + cos(k * 2.1) * 0.6, 2.8 + k * 0.5, dt.y - sin(k * 2.1) * 0.6)})
	push(Vector3(-3, 0, 4), 0.7, 0.12)
	box(2.4, 0.1, 1.3, 0, 0.6, 0, M("wood_dark"), {"collide": false})
	for sd: float in [-1.0, 1.0]:
		box(2.4, 0.4, 0.06, 0, 0.7, sd * 0.65, M("wood_dark"), {"collide": false})
	cyl(0.55, 0.55, 0.08, 0, 0, 0, M("wood_dark"), {"rx": PI / 2.0, "collide": false, "center": Vector3(0.2, 0.55, 0.75), "seg": 10})
	box(1.8, 0.06, 0.06, 1.9, 0.25, 0.3, M("wood_dark"), {"collide": false, "ry": 0.2, "rz": -0.3})
	collider_box(Vector3(2.4, 1.0, 1.4), Vector3(0, 0.5, 0))
	pop()
	crate("barrel", 0, 0)
	crate("barrel", 1, 0.7)
	crate("wood", -2, 2, 0, 1)
	cyl(1.0, 1.1, 0.9, 2, 0, -2, M("stone"), {"seg": 10})
	box(0.1, 1.8, 0.1, 1.1, 0.9, -2, M("wood_dark"), {"collide": false})
	box(0.1, 1.8, 0.1, 2.9, 0.9, -2, M("wood_dark"), {"collide": false})
	box(2.0, 0.1, 0.1, 2, 2.6, -2, M("wood_dark"), {"collide": false})
	_manor(0.5, 15.5)

## 0.23: двухэтажная усадьба в заброшенной деревне — лестница на второй этаж, обрушенное крыло, добыча наверху.
## Локально фасад смотрит на +Z (дом развёрнут к площади деревни)
func _manor(mx: float, mz: float) -> void:
	var br := M("brick")
	var fr := M("wood_dark")
	var st := M("stone")
	var W := 10.0
	var D := 7.0
	var t := 0.35
	var H1 := 3.0
	var yf := 3.0                       # пол второго этажа
	var xi := W / 2.0 - t               # внутренняя грань боковых стен (4.65)
	var zi := D / 2.0 - t               # внутренняя грань фасада и задней стены (3.15)
	var g := RandomNumberGenerator.new()
	g.seed = 23017                      # свои мелочи — общий генератор мира не трогаем
	push(Vector3(mx, 0, mz), PI)
	# цоколь и пол первого этажа
	box(W + 0.3, 0.4, D + 0.3, 0, -0.3, 0, st, {"collide": false, "sink": 0.0})
	box(W - t * 2.0, 0.12, D - t * 2.0, 0, 0, 0, M("wood_dark"))
	# первый этаж: парадная дверь, окна, боковой вход в разрушенное крыло
	wall_open(W, H1, t, 0, 0, D / 2.0 - t / 2.0, br, [[-1.5, 1.5, 0.0, 2.45], [-3.9, 1.0, 1.0, 2.15], [0.55, 0.9, 1.0, 2.15], [3.4, 1.0, 1.0, 2.15]], fr)
	wall_open(W, H1, t, 0, 0, -D / 2.0 + t / 2.0, br, [[-4.0, 0.8, 1.2, 2.15], [3.3, 1.0, 1.0, 2.15]], fr)
	wall_open_z(D - t * 2.0, H1, t, -W / 2.0 + t / 2.0, 0, 0, br, [[1.8, 1.0, 1.0, 2.15]], fr)
	wall_open_z(D - t * 2.0, H1, t, W / 2.0 - t / 2.0, 0, 0, br, [[1.6, 1.3, 0.0, 2.4]], fr)
	# перегородка между залом и обрушенным крылом
	wall_open_z(D - t * 2.0, H1 - 0.15, 0.25, 1.5, 0, 0, br, [[1.2, 1.2, 0.0, 2.35]], fr)
	# каменные пояса и угловые пилястры
	for sd: float in [-1.0, 1.0]:
		box(W + 0.12, 0.2, 0.12, 0, yf - 0.2, sd * D / 2.0, st, {"collide": false})
		box(0.12, 0.2, D, sd * W / 2.0, yf - 0.2, 0, st, {"collide": false})
	for cx: float in [-W / 2.0, W / 2.0]:
		for cz: float in [-D / 2.0, D / 2.0]:
			box(0.5, 4.6, 0.5, cx, 0, cz, st)
	# крыльцо с козырьком
	box(2.6, 0.18, 1.4, -1.5, 0, D / 2.0 + 0.7, st, {"sink": 0.0})
	for sx: float in [-2.6, -0.4]:
		box(0.2, 2.6, 0.2, sx, 0.18, D / 2.0 + 1.25, fr, {"collide": false})
	box(2.8, 0.12, 1.6, -1.5, 2.75, D / 2.0 + 0.75, M("planks"), {"collide": false, "rx": 0.12})
	# перекрытие: проём над лестницей (x −3.75…1.05 у задней стены) и провал над крылом (x > 2.2, z < 0.6)
	var sy := yf - 0.15
	var hx0 := -3.75
	var hx1 := 1.05
	var hz := -zi + 1.3
	box(2.2 - (-xi), 0.15, zi - hz, (-xi + 2.2) / 2.0, sy, (hz + zi) / 2.0, M("planks"))
	box(xi - 2.2, 0.15, zi - 0.6, (2.2 + xi) / 2.0, sy, (0.6 + zi) / 2.0, M("planks"))
	box(2.2 - hx1, 0.15, hz + zi, (hx1 + 2.2) / 2.0, sy, (-zi + hz) / 2.0, M("planks"))
	box(hx0 + xi, 0.15, hz + zi, (-xi + hx0) / 2.0, sy, (-zi + hz) / 2.0, M("planks"))
	# балки перекрытия видны снизу
	for i in 5:
		box(0.16, 0.2, zi - hz, -4.0 + i * 1.6, sy - 0.2, (hz + zi) / 2.0, fr, {"collide": false})
	# лестница вдоль задней стены и перила проёма наверху
	stair(-3.55, 0.12, -zi + 0.6, 0.0, yf - 0.12, 4.4, 1.1, M("planks"), true)
	box(hx1 - 0.4 - hx0, 0.06, 0.06, (hx0 + hx1 - 0.4) / 2.0, yf + 0.95, hz, M("dark"), {"collide": false})
	for i in 4:
		box(0.06, 0.95, 0.06, hx0 + i * (hx1 - 0.4 - hx0) / 3.0, yf, hz, M("dark"), {"collide": false})
	collider_box(Vector3(hx1 - 0.4 - hx0, 1.0, 0.08), Vector3((hx0 + hx1 - 0.4) / 2.0, yf + 0.5, hz))
	# второй этаж: стены обломаны, задняя рухнула над крылом
	wall_open(7.5, 2.4, t, -1.25, yf, D / 2.0 - t / 2.0, br, [[-2.65, 1.0, 0.9, 2.1], [-0.25, 1.2, 0.9, 2.2]], fr)
	box(2.5, 1.3, t, 3.75, yf, D / 2.0 - t / 2.0, br)
	box(6.7, 2.4, t, -1.65, yf, -D / 2.0 + t / 2.0, br)
	box(1.2, 1.0, t, 2.3, yf, -D / 2.0 + t / 2.0, br)
	wall_open_z(D - t * 2.0, 2.4, t, -W / 2.0 + t / 2.0, yf, 0, br, [[0.6, 1.0, 0.9, 2.1]], fr)
	box(t, 1.5, zi - 0.6, W / 2.0 - t / 2.0, yf, (0.6 + zi) / 2.0, br)
	# остатки кровли: стропила и уцелевший скат над западной частью
	for i in 4:
		box(0.16, 0.16, 4.4, -4.2 + i * 1.5, yf + 2.4 + 0.9, 1.6, fr, {"collide": false, "rx": 0.45})
		box(0.16, 0.16, 4.4, -4.2 + i * 1.5, yf + 2.4 + 0.9, -1.6, fr, {"collide": false, "rx": -0.45})
	box(5.2, 0.12, 4.2, -2.2, yf + 3.25, 1.65, M("thatch"), {"collide": false, "rx": 0.45})
	box(10.4, 0.18, 0.22, 0, yf + 4.3, 0, fr, {"collide": false, "rz": 0.04})
	box(0.6, 3.6, 0.7, -xi + 0.3, yf, -0.4, st)
	box(0.8, 0.2, 0.9, -xi + 0.3, yf + 3.6, -0.4, st, {"collide": false})
	# рухнувшая плита перекрытия в крыле — лежит наискось, по ней не пройти, но и сквозь неё тоже
	push(Vector3(3.4, 0, -1.5), 0.0, 0.0, -0.9)
	box(2.3, 0.18, 3.9, 0, 0.9, 0, M("planks"), {"force_collide": true})
	pop()
	rubble(3.2, -2.0, 1.2, 10, br)
	for i in 6:
		box(g.randf_range(0.3, 0.7), g.randf_range(0.15, 0.35), g.randf_range(0.3, 0.6), g.randf_range(2.2, 4.3), 0.12, g.randf_range(-2.8, 0.2),
			br, {"collide": false, "ry": g.randf() * 3.0, "rx": g.randf_range(-0.3, 0.3)})
	# зал: камин, стол, шкаф, ковёр
	box(0.6, 1.3, 1.6, -xi + 0.3, 0.12, -0.4, st, {"sink": 0.0})
	box(0.05, 0.7, 0.9, -xi + 0.62, 0.22, -0.4, M("soot"), {"collide": false})
	box(0.5, 1.6, 0.7, -xi + 0.25, 1.42, -0.4, st, {"collide": false})
	box(2.6, 0.02, 1.8, -2.0, 0.12, 0.6, M("cloth_red"), {"collide": false})
	table(-2.0, 0.5, 0.0)
	chair(-2.0, 1.2, PI)
	chair(-2.0, -0.2, 0.0)
	shelf(1.375 - 0.2, -0.6, -PI / 2.0)
	lamp(-1.0, 2.6, 0.5, 8.0)
	crate("barrel", 2.3, 2.6, 0.12, 0.0, {"late": true})
	# второй этаж: кабинет хозяина — кровать, стол, сундук и ящик
	push(Vector3(0, yf - 0.12, 0), 0.0)
	box(1.0, 0.42, 2.0, -3.9, 0.12, 1.8, fr)
	box(0.9, 0.12, 1.9, -3.9, 0.54, 1.8, Tex.mat("cloth", Color(0.55, 0.45, 0.4), false, 2.0), {"collide": false})
	table(0.4, 2.2, 0.0, false)
	chair(0.4, 1.5, 0.0)
	pop()
	crate("chest", -3.9, -0.4, yf, PI / 2.0, {"late": true, "name": "Сундук хозяина"})
	crate("wood", 3.6, 2.3, yf, 0.3, {"late": true})
	pop()
	view(Vector3(mx + 1.5, 1.7, mz - 2.3), Vector3(mx + 3.0, 1.5, mz + 1.5))
	view(Vector3(mx + 1.0, yf + 1.7, mz - 1.5), Vector3(mx + 3.9, yf + 0.4, mz + 0.4))

func _container(cx: float, cz: float, color: Color, ry: float) -> void:
	push(Vector3(cx, 0, cz), ry)
	var m := tinted("rust", color, {"metallic": 0.35, "roughness": 0.7})
	box(6, 2.6, 0.12, 0, 0, -1.2, m)
	box(6, 2.6, 0.12, 0, 0, 1.2, m)
	box(0.12, 2.6, 2.4, -3, 0, 0, m)
	box(6, 0.12, 2.5, 0, 2.6, 0, m)
	box(6, 0.1, 2.4, 0, 0, 0, m, {"collide": false})
	# рёбра и распахнутые створки
	for i in 9:
		for sd: float in [-1.0, 1.0]:
			box(0.08, 2.5, 0.06, -2.8 + i * 0.7, 0.05, sd * 1.28, m, {"collide": false})
	box(0.06, 2.5, 1.2, 3.55, 0.05, -1.75, m, {"ry": -0.9})
	box(0.06, 2.5, 1.2, 3.3, 0.05, 1.9, m, {"ry": 1.3})
	_reg_door(Vector3(3.0, 0.0, 0.0), 2.1, 2.45, Vector3.BACK)
	pop()

func _military() -> void:
	label("Военный блокпост")
	var sb := M("sandbag")
	var S := 17.0
	wall_x(S * 2, 1.3, 1.0, 0, 0, -S, sb)
	wall_x(S * 2, 1.3, 1.0, 0, 0, S, sb, 4, 5)
	wall_z(S * 2, 1.3, 1.0, -S, 0, 0, sb)
	wall_z(S * 2, 1.3, 1.0, S, 0, 0, sb, 4, 5)
	# колючая проволока по стенам
	var wire := M("steel")
	for i in 26:
		var u := -S + 0.65 + i * 1.3
		for wp: Vector3 in [Vector3(u, 1.6, -S), Vector3(-S, 1.6, u)]:
			ring(0.3, 0.33, Transform3D(Basis(Vector3.UP, PI / 2.0 if wp.x == -S else 0.0) * Basis(Vector3.RIGHT, PI / 2.0), wp), wire)
		if absf(u) > 2.6:
			ring(0.3, 0.33, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(u, 1.6, S)), wire)
			ring(0.3, 0.33, Transform3D(Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.RIGHT, PI / 2.0), Vector3(S, 1.6, u)), wire)
	ground(4.5, 40, 0, S, M("tarmac"))
	ground(36, 4.5, S, 0, M("tarmac"))
	# шлагбаум и будка у ворот
	box(0.3, 1.1, 0.3, -2.2, 0, S + 1.0, M("white"))
	for i in 5:
		box(0.85, 0.15, 0.15, -1.75 + i * 0.85, 1.0, S + 1.0, M("red") if i % 2 == 0 else M("white"), {"collide": false})
	# будка КПП: дверь — к въезду, а не к стене из мешков
	house(-4.6, S - 3.2, PI / 2.0, 2.8, 2.6, 2.6, M("olive"), M("olive"), {"flat": true, "interior": false, "door_w": 1.2, "frame": M("steel")})
	# бетонные блоки на подъезде
	for i in 4:
		var jx := -5.0 + (i % 2) * 10.0
		var jz := S + 5.0 + i * 1.6
		box(2.0, 0.35, 0.7, jx * 0.6, 0, jz, M("concrete"), {"ry": 0.1 * i})
		box(2.0, 0.55, 0.35, jx * 0.6, 0.35, jz, M("concrete"), {"ry": 0.1 * i})
	_container(-9, -9, Color(0.45, 0.6, 0.45), 0)
	_container(9, -10, Color(0.4, 0.5, 0.75), PI)
	_container(-10, 8, Color(0.75, 0.45, 0.3), PI / 2.0)
	# оружейная: стальная дверь открывается синей картой (её добывают в серверной радиовышки)
	house(1.0, -12.0, 0.0, 6.0, 4.0, 2.7, M("olive"), M("olive"), {"flat": true, "kind": "armory", "frame": M("steel"), "no_leaf": true, "door_w": 1.2})
	mon_door(1.0, -10.1, 0.0, 0.0, 1.2, 2.25, "keycard_blue", "Дверь оружейной")
	box(1.6, 0.5, 0.04, 1.0, 2.75, -9.88, M("yellow"), {"collide": false})
	# оружейная (синяя карта): кейс с красной картой, запертый оружейный ящик и военный ящик
	crate("case_red", -1.2, -13.3, 0.12, 0.2)
	crate("elite", 1.0, -13.25, 0.12, 0.0, {"loot": "elite", "name": "Оружейный ящик"})
	crate("military", 3.0, -13.3, 0.12, 0.0)
	cyl(0.05, 0.05, 6.0, 3.6, 2.9, -13.5, M("steel"), {"collide": false, "seg": 6})
	# вышки: открытая сторона у первой смотрит внутрь базы (−X) — к восточной стене сходни не влезали
	tower(10, 10, 4.5, PI, false)
	tower(-13.5, 13.5, 4.5, 0.0, false)
	# лестницы на вышки: подходят к открытой стороне площадки
	stair(10.0 - 1.4 - 4.9, 0.0, 10.0, 0.0, 4.7, 4.9, 1.2, M("planks"), true)
	stair(-13.5 + 1.4 + 4.9, 0.0, 13.5, PI, 4.7, 4.9, 1.2, M("planks"), true)
	# 0.23: двухэтажный штаб вместо двух палаток
	_hq(-1.5, -5.0)
	# маскировочная сеть над грузовиком
	car_wreck(7, 2, PI / 2.0 + 0.1, Color(0.5, 0.56, 0.38), true)
	for cp: Vector2 in [Vector2(4.8, -1.8), Vector2(9.2, -1.8), Vector2(4.8, 5.8), Vector2(9.2, 5.8)]:
		cyl(0.06, 0.06, 3.2, cp.x, 0, cp.y, M("wood_dark"), {"seg": 6, "collide": false})
	box(5.4, 0.04, 8.6, 7, 3.2, 2, Tex.mat("cloth", Color(0.38, 0.45, 0.28), false, 2.0, {"double": true}), {"collide": false, "rz": 0.04})
	# вертолётная площадка
	cyl(4.6, 4.6, 0.06, 2, 0, 9.5, M("tarmac"), {"collide": false, "seg": 20})
	for k in 20:
		var a := k * TAU / 20.0
		box(1.3, 0.02, 0.18, 2 + sin(a) * 4.2, 0.06, 9.5 + cos(a) * 4.2, M("yellow"), {"collide": false, "ry": a + PI / 2.0})
	for sx: float in [-0.9, 0.9]:
		box(0.35, 0.02, 2.6, 2 + sx, 0.06, 9.5, M("white"), {"collide": false})
	box(1.5, 0.02, 0.35, 2, 0.06, 9.5, M("white"), {"collide": false})
	# пулемётное гнездо в центре
	for k in 7:
		var a := -PI / 2.0 + k * PI / 6.0 - PI / 2.0
		box(1.3, 0.9, 0.7, -6 + cos(a) * 1.6, 0, 2 + sin(a) * 1.6, sb, {"ry": -a + PI / 2.0})
	cyl(0.05, 0.05, 1.4, 0, 0, 0, M("dark"), {"collide": false, "rx": PI / 2.0 - 0.1, "center": Vector3(-6, 1.15, 0.6), "seg": 6})
	box(0.25, 0.25, 0.6, -6, 0.9, 1.4, M("dark"), {"collide": false})
	# склад боеприпасов и топлива
	for i in 6:
		crate_deco(12.5 + (i % 2) * 1.3, -4.0 + (i / 2) * 0.7, 0.0, 0.0, true)
	crate_deco(13.1, -3.6, 0.55, 0.1, true)
	for i in 5:
		barrel_deco(-14.5 + (i % 3) * 0.75, -3.0 + (i / 3) * 0.75, 0.0, Color(0.6, 0.8, 0.55))
	box(1.6, 1.1, 1.0, 14.5, 0, 6, M("olive"))
	lamp_post(-S + 1.2, -S + 1.2, 5.0)
	lamp_post(S - 1.5, -S + 1.2, 5.0)
	lamp_post(3.0, S - 1.5, 4.5)
	lamp_post(-S + 1.2, 1.0, 4.5)
	crate("military", -10.5, -9, 0.1, 0)
	crate("military", 10.5, -10, 0.1, 0)
	crate("chest", -10, 7, 0.1, 0.4)
	crate("wood", 4, 3, 0, 0.8)
	crate("barrel", -3, 6)
	crate("barrel", -2.3, 6.5)
	cyl(0.06, 0.06, 7, 3, 0, -2, M("metal"))
	box(1.6, 0.9, 0.02, 3.8, 6, -2, Tex.mat("cloth", Color(0.25, 0.4, 0.2), false, 1.0, {"double": true}), {"collide": false})
	# мародёры занимают блокпост: появляются, когда игрок рядом
	mon["guards"] = [wpos(-2.0, 0, -9.0), wpos(4.0, 0, -8.8), wpos(-6.0, 0, 4.0), wpos(10.0, 4.75, 10.0), wpos(-13.5, 4.75, 13.5), wpos(-2.5, 3.1, -4.0)]
	view(Vector3(1.0, 1.7, -8.7), Vector3(1.0, 1.2, -10.1))
	view(Vector3(-0.5, 1.7, -3.2), Vector3(-4.0, 1.2, -6.8))
	view(Vector3(-4.5, 4.7, -3.0), Vector3(1.5, 3.4, -6.5))

## 0.23: штаб блокпоста — бетонная казарма, внутри лестница на второй этаж: наблюдательный пост под плоской крышей.
## Фасад (локально +Z) — к пулемётному гнезду
func _hq(qx: float, qz: float) -> void:
	var cn := M("concrete")
	var stl := M("steel")
	var W := 8.6
	var D := 5.6
	var t := 0.3
	var H1 := 2.9
	var yf := 3.0
	var xi := W / 2.0 - t
	var zi := D / 2.0 - t
	push(Vector3(qx, 0, qz), 0.0)
	box(W - t * 2.0, 0.1, D - t * 2.0, 0, 0, 0, M("tarmac"))
	wall_open(W, H1, t, 0, 0, D / 2.0 - t / 2.0, cn, [[1.6, 1.4, 0.0, 2.4], [-2.4, 1.8, 1.1, 2.0], [3.4, 0.8, 1.1, 2.0]], stl)
	wall_open(W, H1, t, 0, 0, -D / 2.0 + t / 2.0, cn, [[2.9, 1.2, 1.1, 2.0]], stl)
	wall_open_z(D - t * 2.0, H1, t, -W / 2.0 + t / 2.0, 0, 0, cn, [[-0.9, 1.0, 1.1, 2.0]], stl)
	wall_open_z(D - t * 2.0, H1, t, W / 2.0 - t / 2.0, 0, 0, cn, [[1.6, 1.0, 1.1, 2.0]], stl)
	# перекрытие с проёмом над лестницей (x −3.2…1.4 у задней стены)
	var sy := yf - 0.2
	var hx0 := -3.2
	var hx1 := 1.4
	var hz := -zi + 1.35
	box(W, 0.2, D / 2.0 - hz, 0, sy, (hz + D / 2.0) / 2.0, cn)
	box(W / 2.0 - hx1, 0.2, hz + D / 2.0, (hx1 + W / 2.0) / 2.0, sy, (hz - D / 2.0) / 2.0, cn)
	box(hx0 + W / 2.0, 0.2, hz + D / 2.0, (hx0 - W / 2.0) / 2.0, sy, (hz - D / 2.0) / 2.0, cn)
	box(hx1 - hx0, 0.2, D / 2.0 - zi, (hx0 + hx1) / 2.0, sy, -(D / 2.0 + zi) / 2.0, cn)
	stair(-3.0, 0.1, -zi + 0.6, 0.0, yf - 0.1, 4.2, 1.1, stl, true)
	# перила проёма
	box(hx1 - 0.6 - hx0, 0.06, 0.06, (hx0 + hx1 - 0.6) / 2.0, yf + 0.95, hz, M("dark"), {"collide": false})
	for i in 4:
		box(0.06, 0.95, 0.06, hx0 + i * (hx1 - 0.6 - hx0) / 3.0, yf, hz, M("dark"), {"collide": false})
	collider_box(Vector3(hx1 - 0.6 - hx0, 1.0, 0.08), Vector3((hx0 + hx1 - 0.6) / 2.0, yf + 0.5, hz))
	# первый этаж: нары, шкафчики, стол дежурного, сейф
	box(0.85, 0.4, 1.9, -xi + 0.5, 0.1, 0.9, M("olive"))
	box(0.85, 0.1, 1.9, -xi + 0.5, 1.3, 0.9, M("olive"), {"collide": false})
	for bz: float in [-0.02, 1.82]:
		for k in 2:
			box(0.06, 1.35, 0.06, -xi + 0.1 + k * 0.8, 0.1, bz, M("dark"), {"collide": false})
	for i in 4:
		box(0.5, 1.9, 0.5, xi - 0.3, 0.1, -1.0 + i * 0.52, M("olive"))
		box(0.02, 0.1, 0.3, xi - 0.56, 1.3, -1.0 + i * 0.52, M("dark"), {"collide": false})
	push(Vector3(0, -0.02, 0), 0.0)
	table(-0.2, 1.6, 0.0, true)
	chair(-0.2, 0.9, PI)
	pop()
	box(1.3, 0.9, 0.03, -0.8, 1.2, -zi + 0.02, Tex.mat("canvas", Color(0.85, 0.82, 0.62), false, 1.0), {"collide": false})
	crate("chest", 3.0, -1.8, 0.1, PI, {"late": true, "name": "Сейф штаба"})
	lamp(0.0, 2.55, 0.5, 8.0, Color(0.95, 0.95, 1.0))
	box(0.6, 0.08, 0.2, 0.0, 2.7, 0.5, M("lamp"), {"collide": false})
	# табличка над дверью
	box(1.4, 0.4, 0.05, 1.6, 2.45, D / 2.0 + 0.03, M("yellow"), {"collide": false})
	# второй этаж: бруствер, стойки и плоская крыша — пост с круговым обзором
	for sd: float in [-1.0, 1.0]:
		box(W, 1.05, t, 0, yf, sd * (D / 2.0 - t / 2.0), cn)
		box(t, 1.05, D - t * 2.0, sd * (W / 2.0 - t / 2.0), yf, 0, cn)
		box(W - 0.2, 0.3, 0.55, 0, yf + 1.05, sd * (D / 2.0 - 0.2), M("sandbag"), {"collide": false})
	for cp: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(0, -1), Vector2(0, 1)]:
		box(0.3, 2.4, 0.3, cp.x * (W / 2.0 - 0.15), yf, cp.y * (D / 2.0 - 0.15), cn)
	box(W + 0.6, 0.22, D + 0.6, 0, yf + 2.4, 0, cn)
	box(W + 0.7, 0.3, 0.12, 0, yf + 2.55, D / 2.0 + 0.3, stl, {"collide": false})
	# на посту: пулемёт на треноге, прожектор, рация, военный ящик
	push(Vector3(-1.2, yf, D / 2.0 - 0.7), 0.0)
	for k in 3:
		var a := k * TAU / 3.0
		box(0.04, 0.85, 0.04, sin(a) * 0.22, 0.0, cos(a) * 0.22, M("dark"), {"collide": false, "rx": cos(a) * 0.25, "rz": -sin(a) * 0.25})
	box(0.16, 0.18, 0.7, 0, 0.88, 0.05, M("dark"), {"collide": false})
	cyl(0.03, 0.03, 0.8, 0, 0, 0, M("dark"), {"collide": false, "rx": PI / 2.0, "center": Vector3(0, 0.97, 0.75), "seg": 6})
	box(0.25, 0.2, 0.2, 0.18, 0.75, -0.1, M("olive"), {"collide": false})
	pop()
	cyl(0.05, 0.06, 1.3, xi - 0.5, yf, D / 2.0 - 0.6, M("dark"), {"seg": 6, "collide": false})
	cyl(0.3, 0.26, 0.4, 0, 0, 0, M("steel"), {"collide": false, "rx": PI / 2.0 - 0.25, "center": Vector3(xi - 0.5, yf + 1.45, D / 2.0 - 0.5), "seg": 10})
	cyl(0.25, 0.25, 0.02, 0, 0, 0, M("lamp"), {"collide": false, "rx": PI / 2.0 - 0.25, "center": Vector3(xi - 0.5, yf + 1.5, D / 2.0 - 0.3), "seg": 10})
	push(Vector3(0, yf - 0.12, 0), 0.0)
	table(0.6, -0.4, 0.0, true)
	chair(0.6, 0.3, PI)
	pop()
	crate("military", 2.6, 1.6, yf, 0.0, {"late": true})
	crate_deco(-3.3, 1.6, yf, PI / 2.0, true)
	# антенны и бак на крыше
	cyl(0.04, 0.04, 3.0, -3.4, yf + 2.62, -1.8, stl, {"collide": false, "seg": 5})
	cyl(0.03, 0.03, 2.0, -3.0, yf + 2.62, -1.8, stl, {"collide": false, "seg": 5})
	cyl(0.55, 0.55, 1.1, 2.6, yf + 2.62, -1.2, M("olive"), {"seg": 12})
	pop()


func _plane() -> void:
	label("Разбившийся самолёт")
	var al := Tex.mat("metal", Color(0.82, 0.84, 0.86), true, 0.4, {"metallic": 0.6, "roughness": 0.45, "double": true})
	var stripe := Tex.mat("concrete", Color(0.2, 0.35, 0.65), true, 0.3)
	# борозда и гарь
	ground(30, 5, 14, -1.0, M("dirt"), -0.08)
	ground(10, 8, -4, 0, M("soot"), 0.1)
	cyl(1.8, 1.8, 9, 0, 0, 0, al, {"rz": PI / 2.0, "seg": 16, "collide": false, "center": Vector3(-5, 1.7, 0)})
	cyl(1.82, 1.82, 9, 0, 0, 0, stripe, {"rz": PI / 2.0, "seg": 16, "collide": false, "center": Vector3(-5, 1.25, 0)})
	cyl(0.6, 1.8, 4, 0, 0, 0, al, {"rz": PI / 2.0, "seg": 16, "collide": false, "center": Vector3(-11.5, 1.9, 0)})
	# 0.23: хвостовая часть фюзеляжа полая — через разлом заходят в салон: ряды кресел, багажные полки, кухня
	collider_box(Vector3(4.0, 3.5, 3.6), Vector3(-11.5, 1.75, 0))       # хвостовой конус — сплошной
	_plane_cabin()
	# иллюминаторы
	for sd: float in [-1.0, 1.0]:
		for i in 7:
			box(0.3, 0.38, 0.06, -8.4 + i * 1.1, 2.15, sd * 1.8, M("window"), {"collide": false})
	push(Vector3(6, 0, 1.5), 0.4)
	cyl(1.8, 1.8, 7, 0, 0, 0, al, {"rz": PI / 2.0 - 0.1, "seg": 16, "collide": false, "center": Vector3(0, 1.6, 0)})
	cyl(0.3, 1.8, 2.5, 0, 0, 0, al, {"rz": -PI / 2.0, "collide": false, "center": Vector3(4.7, 1.25, 0)})
	# кабина
	for sd: float in [-1.0, 1.0]:
		box(1.1, 0.5, 0.06, 4.3, 2.4, sd * 0.85, M("window"), {"collide": false, "ry": -sd * 0.5, "rz": -0.3})
	collider_box(Vector3(7, 3.4, 3.6), Vector3(0, 1.7, 0))
	pop()
	# крыло с двигателем и винтом
	# крыло — две консоли по бокам фюзеляжа (сквозь салон не проходит)
	for sd: float in [-1.0, 1.0]:
		box(3, 0.25, 6.6, -5, 0.6 - sd * 4.7 * sin(0.05), sd * 4.7, al, {"rx": 0.05, "collide": false})
		collider_box(Vector3(3, 1.0, 6.4), Vector3(-5, 0.5, sd * 4.85))
	for wz: float in [-4.5, 4.5]:
		cyl(0.65, 0.55, 2.6, 0, 0, 0, al, {"rz": PI / 2.0, "collide": false, "center": Vector3(-4.0, 0.4, wz), "seg": 12})
		cyl(0.25, 0.0, 0.5, 0, 0, 0, M("dark"), {"rz": -PI / 2.0, "collide": false, "center": Vector3(-2.5, 0.4, wz), "seg": 8})
		for k in 3:
			box(0.08, 1.5, 0.22, -2.6, 0.4, wz, M("dark"), {"collide": false, "rx": k * TAU / 3.0 + (0.4 if wz > 0 else 1.1), "rz": 0.2})
	smolder(-4.0, 6.5)
	# хвост
	box(0.2, 3, 2.2, -12.8, 2.6, 0, al, {"collide": false})
	box(0.22, 0.6, 2.25, -12.8, 4.6, 0, M("red"), {"collide": false})
	box(1.6, 0.12, 5.0, -12.6, 2.6, 0, al, {"collide": false, "rx": 0.06})
	# оторванное крыло, шасси, сломанные деревья
	box(5, 0.2, 2.5, 3, 0, -9, al, {"ry": 0.7, "rz": 0.2, "collide": false})
	collider_box(Vector3(5, 1.0, 2.5), Vector3(3, 0.5, -9), 0.7)
	cyl(0.45, 0.45, 0.3, 0, 0, 0, M("dark"), {"rx": PI / 2.0, "collide": false, "center": Vector3(-7.5, 0.45, 3.4), "seg": 10})
	box(0.12, 1.2, 0.12, -7.5, 0.45, 3.0, M("steel"), {"collide": false, "rx": 0.5})
	for tp: Vector2 in [Vector2(16, 4), Vector2(19, -4), Vector2(22, 2)]:
		cyl(0.3, 0.35, 1.3, tp.x, 0, tp.y, M("bark"), {"seg": 7})
		cyl(0.25, 0.3, 4.5, 0, 0, 0, M("bark"), {"collide": true, "seg": 7, "rz": 1.45, "ry": tp.x, "center": Vector3(tp.x + 1.8, 0.4, tp.y + 1.0)})
	# разбросанные чемоданы
	var bag_c := [Color(0.6, 0.2, 0.2), Color(0.25, 0.3, 0.5), Color(0.3, 0.25, 0.2), Color(0.45, 0.5, 0.3)]
	for i in 8:
		var c: Color = bag_c[i % 4]
		box(0.7, 0.25, 0.5, world.rng.randf_range(-6, 10), 0, world.rng.randf_range(-7, 7), Tex.mat("canvas", c, true, 0.6), {"ry": world.rng.randf() * 3.0, "collide": false})
	# груз самолёта: запертый ящик — 90 секунд взлома, а на шум идут враги
	crate("elite", 2.2, -1.6, 0, 0.3, {"loot": "elite", "hack": 90.0})
	box(0.9, 0.06, 0.6, 2.2, 0.62, -1.6, M("yellow"), {"collide": false, "ry": 0.3})
	crate("military", 1, -3.6, 0, 0.5)
	crate("chest", -1, 4, 0, 0.2)
	crate("wood", 3, 5, 0, 1.0)
	crate("barrel", -14, 4)
	crate("wood", 13, -3, 0, -0.3)
	for i in 8:
		box(0.5 + world.rng.randf(), 0.1, 0.5 + world.rng.randf(), (world.rng.randf() - 0.5) * 24.0, 0, (world.rng.randf() - 0.5) * 16.0, al, {"ry": world.rng.randf() * 3.0, "collide": false})
	view(Vector3(4.6, 1.7, -4.2), Vector3(2.2, 0.4, -1.6))
	view(Vector3(-1.2, 2.1, 0.0), Vector3(-8.8, 1.2, 0.0))
	view(Vector3(-15.5, 3.0, 4.5), Vector3(-10.0, 2.0, 0.0))

## Салон хвостовой части (x −9.5…−0.5, ось фюзеляжа на высоте 1.7, радиус 1.8): пол, стенки-коллизии, кресла,
## полки, кухня с бортовым сейфом. Проход посередине шириной ~1 м
func _plane_cabin() -> void:
	var x0 := -9.45
	var x1 := -0.5
	var L := x1 - x0
	var xc := (x0 + x1) / 2.0
	var fy := 0.42                      # уровень пола салона
	box(L, 0.12, 2.5, xc, fy - 0.12, 0, Tex.mat("cloth", Color(0.42, 0.4, 0.37), false, 2.0))
	box(L, 0.02, 0.5, xc, fy, 0, Tex.mat("cloth", Color(0.45, 0.16, 0.14), false, 2.0), {"collide": false})
	# стенки и потолок салона (сам фюзеляж — тонкая оболочка без коллизии)
	for sd: float in [-1.0, 1.0]:
		collider_box(Vector3(L, 0.7, 0.12), Vector3(xc, fy + 0.35, sd * 1.36))
		collider_box(Vector3(L, 2.0, 0.12), Vector3(xc, fy + 1.6, sd * 1.66))
	collider_box(Vector3(L, 0.2, 3.0), Vector3(xc, 3.42, 0))
	# 0.24: обшивка салона — матовый пластик (металл фюзеляжа изнутри отсвечивал синим), изнутри — иллюминаторы
	cyl(1.72, 1.72, L, 0, 0, 0, Tex.mat("concrete", Color(0.86, 0.84, 0.78), true, 0.6, {"double": true, "roughness": 0.95}), {"collide": false, "rz": PI / 2.0, "center": Vector3(xc, 1.7, 0), "seg": 16})
	for sd: float in [-1.0, 1.0]:
		for i in 7:
			box(0.26, 0.34, 0.04, -8.4 + i * 1.1, 2.17, sd * 1.61, Tex.color_mat(Color(0.75, 0.85, 0.95), {"emission": Color(0.6, 0.75, 0.9), "emission_energy": 0.6}), {"collide": false})
	# переборка у хвоста
	cyl(1.75, 1.75, 0.08, 0, 0, 0, M("white"), {"collide": false, "rz": PI / 2.0, "center": Vector3(x0, 1.7, 0), "seg": 16})
	box(0.05, 1.9, 0.75, x0 + 0.05, fy, 0, M("steel"), {"collide": false})
	# кресла: по два у каждого борта, ряд через 0.9 м; часть сорвана и валяется в проходе
	var seat_m := Tex.mat("cloth", Color(0.5, 0.47, 0.42), false, 2.0)     # 0.25: серо-бежевая обивка (была синей)
	for i in 8:
		var rx := -1.5 - i * 0.9
		for sd: float in [-1.0, 1.0]:
			if (i == 3 and sd > 0.0) or (i == 6 and sd < 0.0):
				continue
			for k in 2:
				var sz := sd * (0.78 + k * 0.46)
				box(0.5, 0.12, 0.44, rx, fy + 0.35, sz, seat_m, {"collide": false})
				box(0.12, 0.62, 0.44, rx - 0.28, fy + 0.4, sz, seat_m, {"collide": false, "rz": 0.12})
				box(0.06, 0.35, 0.06, rx, fy, sz, M("dark"), {"collide": false})
				seat(Vector3(rx - 0.03, fy + 0.47, sz), Vector3(1, 0, 0), "кресло")
			collider_box(Vector3(0.62, 0.6, 0.95), Vector3(rx - 0.04, fy + 0.3, sd * 1.01))
	# сорванный ряд кресел лежит на боку
	push(Vector3(-6.9, fy + 0.2, -0.95), -0.5, 1.2)
	box(0.5, 0.12, 0.9, 0, 0.0, 0, seat_m, {"collide": false})
	box(0.12, 0.62, 0.9, -0.28, 0.05, 0, seat_m, {"collide": false})
	pop()
	# багажные полки (одна распахнута), кислородные маски, свет
	for sd: float in [-1.0, 1.0]:
		box(L - 0.6, 0.3, 0.45, xc, 2.5, sd * 1.12, M("white"), {"collide": false})
		box(L - 0.6, 0.05, 0.2, xc, 2.45, sd * 0.86, M("steel"), {"collide": false})
	box(1.6, 0.04, 0.45, -3.4, 2.75, 0.75, M("white"), {"collide": false, "rx": 0.9})
	for i in 7:
		var mx := -1.6 - i * 1.15
		box(0.05, 0.45, 0.05, mx, 2.0, 0.7 * (1.0 if i % 2 else -1.0), M("rope"), {"collide": false})
		box(0.14, 0.1, 0.12, mx, 1.92, 0.7 * (1.0 if i % 2 else -1.0), M("yellow"), {"collide": false})
	box(L - 0.6, 0.04, 0.18, xc, 3.28, 0, M("lamp"), {"collide": false})
	lamp(-4.5, 2.6, 0.0, 6.5, Color(1.0, 0.75, 0.55))
	# кухня у переборки: шкафы по бортам, тележка, бортовой сейф
	for sd: float in [-1.0, 1.0]:
		box(0.7, 1.05, 0.62, x0 + 0.42, fy, sd * 0.98, M("steel"))
		box(0.72, 0.04, 0.64, x0 + 0.42, fy + 1.05, sd * 0.98, M("dark"), {"collide": false})
	crate("chest", x0 + 0.55, 0.0, fy, PI / 2.0, {"late": true, "name": "Бортовой сейф"})
	crate("wood", -4.2, 1.0, fy, PI / 2.0, {"late": true, "name": "Багаж"})
	# рваные края разлома
	for i in 7:
		var a := i * TAU / 7.0
		box(0.25, 0.6, 0.06, x1 + 0.05, 1.7 + cos(a) * 1.72, sin(a) * 1.72, M("steel"), {"collide": false, "rx": -a, "ry": 0.3 * (1.0 if i % 2 else -1.0)})
	_reg_door(Vector3(x1 - 0.1, fy, 0), 1.0, 2.6, Vector3.BACK)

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
	var wd := M("wood_dark")
	var S := 22.0
	var H := 4.5
	box(S * 2, H, 0.7, 0, 0, -S, logs); _spikes(S * 2, 0, -S, true, H)
	box(0.7, H, S * 2, -S, 0, 0, logs); _spikes(S * 2, -S, 0, false, H)
	box(0.7, H, S * 2, S, 0, 0, logs); _spikes(S * 2, S, 0, false, H)
	var side := S - 3.5
	box(side, H, 0.7, -S + side / 2.0, 0, S, logs); _spikes(side, -S + side / 2.0, S, true, H)
	box(side, H, 0.7, S - side / 2.0, 0, S, logs); _spikes(side, S - side / 2.0, S, true, H)
	box(7.6, 0.6, 0.8, 0, H, S, logs, {"collide": false})
	# распахнутые ворота
	for sd: float in [-1.0, 1.0]:
		box(3.4, 3.6, 0.25, sd * (3.5 - cos(1.2) * 1.7), 0, S + sin(1.2) * 1.7, logs, {"ry": sd * 1.2, "collide": false})
	# помост для часовых вдоль стен
	for seg in [[0.0, -S + 1.0, S * 2.0 - 2.0, true], [-S + 1.0, 0.0, S * 2.0 - 2.0, false], [S - 1.0, 0.0, S * 2.0 - 2.0, false]]:
		var along: bool = seg[3]
		var L: float = seg[2]
		box(L if along else 1.2, 0.12, 1.2 if along else L, seg[0], 3.0, seg[1], M("planks"))
		var n := int(L / 4.0)
		for i in n + 1:
			var u := -L / 2.0 + i * L / n
			box(0.18, 3.0, 0.18, seg[0] + (u if along else 0.5 * signf(-float(seg[0]))), 0, seg[1] + (0.0 if along else u) + (0.5 if along else 0.0), wd, {"collide": false})
	# сходни на помост: с него видно, что за частоколом
	stair(-14.0, 0.0, -S + 1.6 + 5.0, PI / 2.0, 3.0, 5.0, 1.4, M("planks"), false)
	stair(-S + 1.6 + 5.0, 0.0, 10.0, PI, 3.0, 5.0, 1.4, M("planks"), false)
	# черепа на кольях у ворот
	for sx: float in [-5.0, 5.0, -7.0, 7.0]:
		cyl(0.05, 0.06, 2.2, sx, 0, S + 1.8, wd, {"seg": 5, "collide": false})
		mesh_part(Models.sphere(0.18, 8, 6), Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1.1, 1.1)), Vector3(sx, 2.35, S + 1.8)), M("bone"))
		box(0.06, 0.06, 0.02, sx - 0.07, 2.37, S + 1.99, M("soot"), {"collide": false})
		box(0.06, 0.06, 0.02, sx + 0.07, 2.37, S + 1.99, M("soot"), {"collide": false})
	# вышки по углам: открытая сторона и лестница — внутрь лагеря
	tower(-S + 3, -S + 3, 4.5)
	tower(S - 3, S - 3.5, 4.5, PI)
	tower(-S + 3, S - 3.5, 4.5)
	tower(S - 3, -S + 3, 4.5, PI)
	for tp: Vector2 in [Vector2(-S + 3, -S + 3), Vector2(S - 3, S - 3.5), Vector2(-S + 3, S - 3.5), Vector2(S - 3, -S + 3)]:
		flag_pole(tp.x + 1.3, tp.y + 1.3, 8.5, M("cloth_dark"))
	tent(-12, -12, 0.3, Color(0.6, 0.45, 0.3))
	tent(-4, -14, 0, Color(0.45, 0.3, 0.22))
	tent(12, -6, PI / 2.0, Color(0.52, 0.38, 0.28))
	tent(12, 4, PI / 2.0, Color(0.6, 0.45, 0.3))
	# длинный дом вожака
	house(3.5, -17.0, 0.0, 8.0, 5.0, 2.8, logs, M("thatch"), {"kind": "store", "gable": logs})
	# казна главаря за перегородкой: дверь открывается красной картой (она лежит в оружейной блокпоста)
	push(Vector3(3.5, 0, -17.0), 0.0)
	wall_open_z(4.6, 2.8, 0.2, 1.5, 0, 0, logs, [[0.0, 1.2, 0.0, 2.25]])
	mon_door(1.5, 0.0, 0.0, -PI / 2.0, 1.2, 2.25, "keycard_red", "Дверь казны")
	# самая трудная комната острова — и самые ценные ящики: два запертых ящика с лучшей добычей
	crate("elite", 3.3, 1.3, 0.12, PI / 2.0, {"loot": "elite", "name": "Сейф главаря"})
	crate("elite", 3.3, -1.3, 0.12, PI / 2.0, {"loot": "elite", "name": "Оружейный ящик главаря"})
	pop()
	view(Vector3(1.2, 1.7, -16.2), Vector3(5.0, 1.0, -17.0))
	view(Vector3(-14.0, 4.8, -19.8), Vector3(-14.0, 1.0, -13.0))
	torch_post(0.8, -13.6)
	torch_post(6.2, -13.6)
	# костёр со скамьями из брёвен
	fire(0, 0)
	for k in 4:
		var a := k * TAU / 4.0 + 0.4
		# 0.25: бревно лежит по касательной к кругу у костра (раньше было повёрнуто вкось), на нём можно сидеть
		cyl(0.22, 0.22, 1.8, 0, 0, 0, M("bark"), {"rz": PI / 2.0, "ry": PI / 2.0 - a, "collide": false, "center": Vector3(cos(a) * 2.6, 0.22, sin(a) * 2.6)})
		var tg := Vector3(-sin(a), 0, cos(a))
		var lc := Vector3(cos(a) * 2.6, 0.44, sin(a) * 2.6)
		for sd: float in [-0.45, 0.45]:
			seat(lc + tg * sd, Vector3(-cos(a), 0, -sin(a)), "бревно", true)
	# мастерская под навесом
	push(Vector3(17.5, 0, -12.5), PI / 2.0)
	for cp: Vector2 in [Vector2(-2, -1.3), Vector2(2, -1.3), Vector2(-2, 1.3), Vector2(2, 1.3)]:
		box(0.16, 2.6, 0.16, cp.x, 0, cp.y, wd)
	box(4.6, 0.12, 3.2, 0, 2.6, 0, M("planks"), {"collide": false, "rx": 0.08})
	table(-0.8, 0.4, 0.0)
	box(0.9, 0.9, 0.6, 1.2, 0, 0.6, M("steel"))
	box(1.6, 1.2, 0.08, 0, 0.8, -1.25, wd)
	for k in 4:
		box(0.06, 0.6, 0.06, -0.6 + k * 0.4, 1.1, -1.18, M("steel"), {"collide": false, "rz": 0.1 * k})
	pop()
	# чучела для тренировки
	for sx: float in [6.5, 9.5]:
		cyl(0.06, 0.06, 1.8, sx, 0, 11, wd, {"seg": 5, "collide": false})
		box(0.9, 0.08, 0.08, sx, 1.3, 11, wd, {"collide": false})
		box(0.45, 0.6, 0.3, sx, 0.9, 11, M("sandbag"), {"collide": false})
		mesh_part(Models.sphere(0.2, 8, 6), Transform3D(Basis.IDENTITY, Vector3(sx, 1.75, 11)), M("sandbag"))
	# сушилка шкур, дрова, нужник, бочки
	push(Vector3(-18.5, 0, -6.5), PI / 2.0)
	for sx: float in [-1.2, 1.2]:
		box(0.1, 2.2, 0.1, sx, 0, 0, wd, {"collide": false})
	box(2.6, 0.08, 0.08, 0, 2.1, 0, wd, {"collide": false})
	for k in 3:
		box(0.7, 1.0, 0.03, -0.8 + k * 0.8, 1.05, 0, Tex.mat("canvas", Color(0.55, 0.4, 0.28), false, 1.0, {"double": true}), {"collide": false, "rz": 0.05 * k})
	pop()
	woodpile(-18.5, -1.0, PI / 2.0, 3)
	house(18.5, 9.5, -PI / 2.0, 2.0, 2.0, 2.6, M("planks"), M("planks"), {"flat": true, "interior": false, "door_w": 1.2})
	for i in 4:
		barrel_deco(15.5 + (i % 2) * 0.75, -1.5 - (i / 2) * 0.75)
	torch_post(-2.6, 17.5)
	torch_post(2.6, 17.5)
	torch_post(-7.0, 9.0)
	torch_post(8.5, -3.0)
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
			for s: float in [-1.0, 1.0]:
				collider_box(Vector3(side_l, 2.4, 0.2), Vector3(lx + s * (gap / 2.0 + side_l / 2.0), 1.2, lz))
		else:
			collider_box(Vector3(cw if ax else 0.2, 2.4, 0.2 if ax else cw), Vector3(lx, 1.2, lz))
	box(cw + 0.2, 0.1, cw + 0.2, cx, 2.4, cz, bars, {"collide": false})
	ground(cw, cw, cx, cz, M("dirt"))
	box(0.9, 0.12, 1.8, cx - 2.2, 0, cz - 1.8, Tex.mat("thatch", Color(0.9, 0.85, 0.7), true, 0.6), {"collide": false})
	mon["cage"] = [wpos(cx - 1.5, 0, cz - 1.5), wpos(cx + 1.5, 0, cz - 1.5), wpos(cx - 1.5, 0, cz + 1), wpos(cx + 1.5, 0, cz + 1), wpos(cx, 0, cz)]
	cyl(0.08, 0.08, 8, 5, 0, -5, M("planks"))
	box(2.2, 1.3, 0.02, 6.1, 6.5, -5, Tex.mat("cloth", Color(0.07, 0.07, 0.07), false, 1.0, {"double": true}), {"collide": false})
	box(0.5, 0.5, 0.03, 6.1, 6.9, -5, Tex.color_mat(Color(0.67, 0.07, 0.07)), {"collide": false})
	ground(5, 26, 0, 8, M("dirt"))
	crate("military", 14, -16, 0, 0)
	crate("military", -16, -16, 0, 0.3)
	crate("military", 16, 16, 0, 0)
	crate("wood", 2.0, -16, 0.12, 0.1)
	crate("chest", -6, 12, 0, 0.6)
	crate("barrel", 17, -2)
	crate("barrel", 17, -1.2)
	mon["guards"] = [wpos(-3, 0, 17), wpos(3, 0, 17), wpos(-8, 0, -8), wpos(8, 0, 0), wpos(0, 0, -10), wpos(-14, 0, 2)]
	mon["bossPos"] = wpos(2.6, 0, 2.4)
	mon["gate"] = wpos(0, 0, S + 6)
	mon["gateIn"] = wpos(0, 0, S - 4)
	mon["cageDoor"] = wpos(cx, 0, cz + cw / 2.0 + 1.6)

## 0.26.1: поворот прилавка лицом к точке (cx, cz) — обычно к площади. Прилавок открыт в свою +Z
static func face_to(sx: float, sz: float, cx: float, cz: float) -> float:
	return atan2(cx - sx, cz - sz)

func _stall(sx: float, sz: float, ry: float, color: Color, shop: String) -> Dictionary:
	push(Vector3(sx, 0, sz), ry)
	var pl := M("planks")
	for pp: Vector2 in [Vector2(-1.4, -0.6), Vector2(1.4, -0.6), Vector2(-1.4, 0.9), Vector2(1.4, 0.9)]:
		box(0.12, 2.4, 0.12, pp.x, 0, pp.y, pl, {"collide": false})
	box(3, 0.9, 0.7, 0, 0, 0.9, pl)
	box(3.4, 0.05, 2.2, 0, 2.42, 0.15, Tex.mat("canvas", color, true, 0.5, {"double": true}), {"rx": -0.15, "collide": false})
	# зубчатая кромка навеса
	for i in 8:
		box(0.42, 0.25, 0.02, -1.5 + i * 0.43, 2.12, 1.28, Tex.mat("canvas", color.lightened(0.15), true, 0.5, {"double": true}), {"collide": false})
	# товар на прилавке
	match shop:
		"weapons":
			box(0.9, 0.06, 0.2, -0.6, 0.9, 0.95, M("wood_dark"), {"collide": false, "ry": 0.2})
			box(0.5, 0.15, 0.3, 0.5, 0.9, 0.9, M("mil_crate"), {"collide": false})
			box(1.4, 0.05, 0.05, 0, 1.7, -0.55, M("steel"), {"collide": false})
		"medic":
			for i in 4:
				cyl(0.06, 0.06, 0.2, -0.9 + i * 0.3, 0.9, 0.95, Tex.color_mat(Color(0.5, 0.75, 0.9), {"roughness": 0.15}), {"collide": false, "seg": 8})
			box(0.4, 0.2, 0.25, 0.7, 0.9, 0.9, Tex.color_mat(Color(0.82, 0.16, 0.14)), {"collide": false})
		"food":
			for i in 5:
				box(0.3, 0.06, 0.12, -1.0 + i * 0.36, 0.9, 0.95, M("fish"), {"collide": false, "ry": 0.3 * i})
			mesh_part(Models.sphere(0.12, 8, 6), Transform3D(Basis.IDENTITY, Vector3(0.9, 1.0, 0.9)), Tex.mat("bark", Color(0.55, 0.38, 0.22), false, 4.0))
		"farmer":
			# тыквы, картошка в мешках, связка кукурузы
			for i in 3:
				var pk := Models.sphere(0.16, 10, 6)
				mesh_part(pk, Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 0.75, 1.0)), Vector3(-1.0 + i * 0.35, 1.0, 0.95)), Farm.mat("pumpkin"))
			box(0.45, 0.4, 0.35, 0.3, 0.9, 0.95, Tex.mat("canvas", Color(0.75, 0.65, 0.45), false, 1.0), {"collide": false})
			for i in 4:
				mesh_part(Models.sphere(0.06, 6, 4), Transform3D(Basis.IDENTITY, Vector3(0.2 + i * 0.07, 1.33, 0.95)), Farm.mat("potato"))
			for i in 5:
				mesh_part(Models.cyl(0.03, 0.035, 0.2, 6), Transform3D(Basis.from_euler(Vector3(0.3, 0, -0.4 + i * 0.2)), Vector3(0.9 + i * 0.05, 1.9, -0.5)), Farm.mat("cob"))
	crate_deco(1.9, -0.2, 0.0, 0.3)
	pop()
	return {"pos": wpos(sx - sin(ry) * 0.2, 0, sz - cos(ry) * 0.2), "facing": float(mon["rot"]) + ry, "shop": shop}

func _well(wx: float, wz: float) -> void:
	cyl(1.0, 1.1, 0.9, wx, 0, wz, M("stone"), {"seg": 12})
	cyl(0.85, 0.85, 0.02, wx, 0.86, wz, M("window"), {"collide": false, "seg": 12})
	for sd: float in [-1.0, 1.0]:
		box(0.12, 2.2, 0.12, wx + sd * 1.0, 0.0, wz, M("wood_dark"), {"collide": false})
	box(2.4, 0.1, 0.1, wx, 2.0, wz, M("planks"), {"collide": false})
	box(2.8, 0.08, 1.2, wx, 2.35, wz + 0.42, M("thatch"), {"collide": false, "rx": 0.55})
	box(2.8, 0.08, 1.2, wx, 2.35, wz - 0.42, M("thatch"), {"collide": false, "rx": -0.55})
	cyl(0.18, 0.15, 0.3, wx + 0.3, 1.25, wz, M("wood_dark"), {"collide": false, "seg": 8})
	box(0.02, 0.75, 0.02, wx + 0.3, 1.55, wz, M("rope"), {"collide": false})

func _laundry(x0: float, z0: float, x1: float, z1: float) -> void:
	for p: Vector2 in [Vector2(x0, z0), Vector2(x1, z1)]:
		box(0.1, 2.2, 0.1, p.x, 0, p.y, M("wood_dark"), {"collide": false})
	var a := Vector2(x0, z0)
	var b := Vector2(x1, z1)
	var ang := atan2(b.y - a.y, b.x - a.x)
	var mid := (a + b) / 2.0
	box(a.distance_to(b), 0.02, 0.02, mid.x, 2.1, mid.y, M("rope"), {"ry": -ang, "collide": false})
	var cols := [Color(0.85, 0.3, 0.25), Color(0.3, 0.5, 0.8), Color(0.95, 0.92, 0.85), Color(0.9, 0.75, 0.3)]
	for i in 4:
		var p := a.lerp(b, 0.15 + i * 0.22)
		var c: Color = cols[i]
		box(0.55, 0.6 + (i % 2) * 0.2, 0.02, p.x, 1.45 - (i % 2) * 0.2, p.y, Tex.mat("cloth", c, false, 1.0, {"double": true}), {"ry": -ang, "collide": false})

## Огород жителей 5×4 м: 4 ряда по 5 растений, у каждого ряда своя культура; сдвиг фазы — ряды зреют по очереди
func _field(g: Vector2, gi: int) -> void:
	var h := absi(int(float(mon["x"]) * 7.0 + float(mon["z"]) * 13.0)) + gi * 3
	for r in 4:
		var crop: String = Farm.BASE_CROPS[(h + r * 2) % Farm.BASE_CROPS.size()]
		var ph := fposmod(float(gi) * 0.45 + float(r) * 0.17 + float(h % 10) * 0.031, 1.0)
		for k in 5:
			var lp := Vector3(g.x - 2.0 + k * 1.0, 0.0, g.y - 1.5 + r * 1.0)
			box(0.5, 0.06, 0.5, lp.x, 0.0, lp.z, M("soil"), {"collide": false})
			(mon["plots"] as Array).append([wpos(lp.x, 0.0, lp.z), crop, fposmod(ph + float(k) * 0.006, 1.0)])
		# места работы жителей — у открытых торцов огорода (вдоль рядов забор, через него не пройти)
		if not mon.has("field_spots"):
			mon["field_spots"] = []
		for sx: float in [-2.9, 2.9]:
			(mon["field_spots"] as Array).append(wpos(g.x + sx, 0.0, g.y - 1.5 + r * 1.0))

# =================== 0.24: убранство деревень ===================
## Стиль деревни по названию: материалы стен, крыш, цвет ставен, деревья, забор
func _vstyle() -> Dictionary:
	var nm := String(mon.get("villageName", ""))
	if mon.get("fishing", false):
		return {"kind": "fish", "walls": [tinted("planks", Color(0.72, 0.24, 0.2)), tinted("planks", Color(0.92, 0.72, 0.35)), tinted("planks", Color(0.45, 0.62, 0.8)),
			tinted("planks", Color(0.95, 0.93, 0.88)), tinted("planks", Color(0.5, 0.7, 0.62))],
			"roofs": [Tex.mat("shingles", Color(0.8, 0.8, 0.85), true, 0.45), M("thatch"), Tex.mat("shingles", Color(1.0, 0.65, 0.55), true, 0.45)],
			"trim": M("white"), "shutters": [Color(0.2, 0.35, 0.55), Color(0.95, 0.95, 0.92), Color(0.25, 0.45, 0.3)], "tree": "palm", "fence": "picket"}
	if nm.find("Пальм") >= 0:
		# 0.25: светлая штукатурка пастельных цветов (были брёвна)
		return {"kind": "palm", "walls": [Tex.mat("concrete", Color(0.98, 0.96, 0.9), true, 0.3), Tex.mat("concrete", Color(1.0, 0.87, 0.62), true, 0.3), Tex.mat("concrete", Color(0.98, 0.76, 0.66), true, 0.3)],
			"roofs": [Tex.mat("thatch", Color(1.05, 0.95, 0.72), true, 0.5), Tex.mat("thatch", Color(0.85, 0.75, 0.5), true, 0.5)],
			"trim": tinted("planks", Color(0.5, 0.36, 0.24)), "shutters": [Color(0.15, 0.6, 0.62), Color(0.9, 0.45, 0.35), Color(0.95, 0.75, 0.25)], "tree": "palm", "fence": "bamboo"}
	if nm.find("Степн") >= 0:
		return {"kind": "steppe", "walls": [Tex.mat("concrete", Color(0.98, 0.96, 0.9), true, 0.3), Tex.mat("concrete", Color(0.95, 0.9, 0.78), true, 0.3)],
			"roofs": [M("thatch"), Tex.mat("thatch", Color(0.85, 0.78, 0.6), true, 0.5)],
			"trim": tinted("planks", Color(0.3, 0.45, 0.7)), "shutters": [Color(0.3, 0.5, 0.8), Color(0.35, 0.6, 0.4)], "tree": "round", "fence": "wattle"}
	return {"kind": "forest", "walls": [M("logs"), Tex.mat("logwall", Color(0.85, 0.72, 0.58), true, 0.25), tinted("planks", Color(0.62, 0.3, 0.22))],
		"roofs": [M("shingles"), Tex.mat("shingles", Color(0.75, 0.9, 0.78), true, 0.45), M("thatch")],
		"trim": tinted("planks", Color(0.93, 0.9, 0.82)), "shutters": [Color(0.25, 0.5, 0.35), Color(0.7, 0.2, 0.18), Color(0.25, 0.4, 0.65)], "tree": "pine", "fence": "rail"}

## Опции дома для стиля: i — номер дома (материалы по кругу)
func _vhouse(st: Dictionary, i: int, extra: Dictionary = {}) -> Dictionary:
	var o := {"glass": true, "frame": st["trim"], "trim": st["trim"], "shutter": (st["shutters"] as Array)[i % (st["shutters"] as Array).size()],
		"flowers": i % 3 != 2, "lantern": true, "door_c": [Color(0.55, 0.3, 0.2), Color(0.3, 0.42, 0.55), Color(0.42, 0.5, 0.3)][i % 3]}
	o.merge(extra, true)
	return o

static var _crown_mesh: Mesh
## Декоративное дерево: ствол твёрдый, крона без коллизии
func tree_deco(lx: float, lz: float, s: float, kind: String) -> void:
	if _crown_mesh == null:
		_crown_mesh = Models.deformed(Models.sphere(1.0, 10, 7), 0.25, 53, Vector3(1.0, 0.85, 1.0))
	var ry0 := fposmod(lx * 1.3 + lz * 0.7, TAU)
	match kind:
		"palm":
			var lean := 0.12 + fposmod(lx * 0.37, 0.15)
			var top := Vector3(lx, 0, lz)
			var seg_h := 1.2 * s
			for k in 5:
				var a := lean * (k + 1) * 0.5
				var c := top + Vector3(sin(a) * seg_h * 0.5 * cos(ry0), seg_h * 0.5 * cos(a), sin(a) * seg_h * 0.5 * sin(ry0))
				cyl(0.13 * s - k * 0.012, 0.16 * s - k * 0.012, seg_h + 0.05, 0, 0, 0, M("bark"), {"collide": false, "seg": 7, "center": c,
					"rx": a * sin(ry0), "rz": -a * cos(ry0)})
				top = top + Vector3(sin(a) * seg_h * cos(ry0), seg_h * cos(a), sin(a) * seg_h * sin(ry0))
			collider_box(Vector3(0.32 * s, 2.5, 0.32 * s), Vector3(lx, 1.25, lz))
			var fm := Tex.mat("leaves", Color(0.45, 0.75, 0.32), true, 1.0, {"double": true})
			for k in 8:
				var fa := ry0 + k * TAU / 8.0
				push(top, fa)
				box(0.55 * s, 0.03, 2.4 * s, 0, -0.35 * s, 1.1 * s, fm, {"rx": 0.45 + (k % 2) * 0.25, "collide": false})
				pop()
			for k in 3:
				mesh_part(Models.sphere(0.13 * s, 6, 4), Transform3D(Basis.IDENTITY, top + Vector3(cos(k * 2.1) * 0.2, -0.25, sin(k * 2.1) * 0.2)), Tex.color_mat(Color(0.45, 0.32, 0.18)))
		"pine":
			cyl(0.14 * s, 0.2 * s, 1.6 * s, lx, 0, lz, M("bark"), {"seg": 7})
			var pm := Tex.mat("leaves", Color(0.3, 0.5, 0.3), true, 0.9)
			for k in 4:
				cyl(0.0, (1.7 - k * 0.32) * s, 1.9 * s, lx, (1.2 + k * 1.15) * s, lz, pm, {"collide": false, "seg": 9, "ry": ry0 + k})
		"birch":
			cyl(0.1 * s, 0.14 * s, 4.0 * s, lx, 0, lz, Tex.color_mat(Color(0.92, 0.9, 0.86), {"roughness": 0.8}), {"seg": 7})
			for k in 4:
				box(0.13 * s, 0.05, 0.13 * s, lx, (0.6 + k * 0.85) * s, lz, M("dark"), {"collide": false, "ry": ry0 + k})
			var bm := Tex.mat("leaves", Color(0.75, 0.9, 0.45), true, 0.9)
			for k in 3:
				mesh_part(_crown_mesh, Transform3D(Basis(Vector3.UP, ry0 + k).scaled(Vector3(1.1, 1.4, 1.1) * s * (1.0 - k * 0.15)), Vector3(lx + (k - 1) * 0.3 * s, (3.6 + k * 0.7) * s, lz)), bm)
		_:
			cyl(0.15 * s, 0.22 * s, 2.0 * s, lx, 0, lz, M("bark"), {"seg": 7})
			var rm := M("leaves")
			mesh_part(_crown_mesh, Transform3D(Basis(Vector3.UP, ry0).scaled(Vector3(1.9, 1.5, 1.9) * s), Vector3(lx, 3.1 * s, lz)), rm)
			mesh_part(_crown_mesh, Transform3D(Basis(Vector3.UP, ry0 + 1.0).scaled(Vector3(1.2, 1.0, 1.2) * s), Vector3(lx + 0.8 * s, 2.6 * s, lz + 0.5 * s)), rm)
			# яблоки
			for k in 6:
				var ap := Vector3(lx + cos(k * 1.05 + ry0) * 1.6 * s, (2.5 + (k % 3) * 0.4) * s, lz + sin(k * 1.05 + ry0) * 1.6 * s)
				mesh_part(Models.sphere(0.08, 6, 4), Transform3D(Basis.IDENTITY, ap), Tex.color_mat(Color(0.8, 0.15, 0.1)))

## Гирлянда флажков между точками (провисает посередине)
func bunting(a: Vector3, b: Vector3, sag: float = 0.6) -> void:
	var n := maxi(4, int(a.distance_to(b) / 0.7))
	var cols := [Color(0.85, 0.2, 0.2), Color(0.95, 0.8, 0.2), Color(0.2, 0.5, 0.85), Color(0.25, 0.7, 0.35), Color(0.95, 0.95, 0.92)]
	var prism := PrismMesh.new()
	prism.size = Vector3(0.28, 0.34, 0.01)
	var prev := a
	for i in range(1, n + 1):
		var tt := float(i) / n
		var p := a.lerp(b, tt) - Vector3(0, sag * 4.0 * tt * (1.0 - tt), 0)
		var dv := p - prev
		var hl := Vector2(dv.x, dv.z).length()
		var mid := (p + prev) / 2.0
		box(dv.length(), 0.02, 0.02, mid.x, mid.y - 0.01, mid.z, M("rope"), {"ry": atan2(-dv.z, dv.x), "rz": atan2(dv.y, hl), "collide": false})
		var c: Color = cols[i % cols.size()]
		var basis := Basis(Vector3.UP, atan2(-dv.z, dv.x)) * Basis(Vector3.FORWARD, PI)
		mesh_part(prism, Transform3D(basis, mid - Vector3(0, 0.19, 0)), Tex.mat("cloth", c, false, 1.0, {"double": true}))
		prev = p

## Полоса дорожки от a до b (координаты монумента), y — высота верха (разные, чтобы полосы не мерцали)
## rng — свой генератор для камешков (null — общий генератор мира; от числа его вызовов зависит остальной мир)
func path_strip(a: Vector2, b: Vector2, wdt: float, m: Material, y: float = 0.03, rng: RandomNumberGenerator = null) -> void:
	walk_note(a, b, wdt)
	var v := b - a
	var mid := (a + b) / 2.0
	box(wdt, y, v.length(), mid.x, 0.0, mid.y, m, {"ry": atan2(v.x, v.y), "collide": false})
	# камешки по краям
	var g: RandomNumberGenerator = world.rng if rng == null else rng
	for i in int(v.length() / 1.6):
		var pp := a.lerp(b, (i + 0.5) / maxf(1.0, int(v.length() / 1.6)))
		var nrm := Vector2(-v.y, v.x).normalized() * (wdt / 2.0 + 0.15) * (1.0 if i % 2 else -1.0)
		box(0.22, 0.08, 0.18, pp.x + nrm.x, 0.0, pp.y + nrm.y, M("stone"), {"ry": g.randf() * 3.0, "collide": false})

## 0.26.1: запомнить дорогу/дорожку (для автотеста: на ней не должно стоять огородов и прилавков)
func walk_note(a: Vector2, b: Vector2, wdt: float) -> void:
	if not mon.has("walks"):
		mon["walks"] = []
	(mon["walks"] as Array).append([wpos(a.x, 0, a.y), wpos(b.x, 0, b.y), wdt])

## Точка у двери дома (центр, поворот, глубина) с отступом ext
static func door_pt(hx: float, hz: float, ry: float, d: float, ext: float) -> Vector2:
	var L := d / 2.0 + ext
	return Vector2(hx + L * sin(ry), hz + L * cos(ry))

## Мощёная площадь с бордюром
func plaza(r: float, lx: float = 0.0, lz: float = 0.0) -> void:
	cyl(r, r, 0.06, lx, 0, lz, Tex.mat("rock", Color(0.78, 0.74, 0.68), true, 1.4), {"collide": false, "seg": 28})
	var n := int(TAU * r / 0.9)
	for i in n:
		var a := i * TAU / n
		box(0.75, 0.1, 0.28, lx + cos(a) * (r + 0.05), 0.0, lz + sin(a) * (r + 0.05), M("stone"), {"ry": -a + PI / 2.0, "collide": false})

## Забор-кольцо радиуса R вокруг деревни; skip(a) — где проход. Коллизия — по прежним 5-метровым пролётам
func ring_fence(R: float, st: Dictionary, skip: Callable) -> void:
	var kind := String(st["fence"])
	var post_m := M("wood_dark")
	var rail_m := M("planks")
	match kind:
		"picket":
			post_m = M("white")
			rail_m = M("white")
		"bamboo":
			post_m = Tex.mat("bark", Color(0.85, 0.78, 0.45), true, 0.6)
			rail_m = post_m
		"wattle":
			rail_m = Tex.mat("bark", Color(0.7, 0.55, 0.38), true, 0.8)
	for i in 30:
		var a := (i / 30.0) * TAU
		if skip.call(a):
			continue
		var c := Vector2(cos(a), sin(a)) * R
		var ry := -a + PI / 2.0
		push(Vector3(c.x, 0, c.y), ry)
		collider_box(Vector3(5.0, 1.1, 0.15), Vector3(0, 0.55, 0))
		box(0.18, 1.45, 0.18, -2.5, 0, 0, post_m, {"collide": false})
		cyl(0.0, 0.14, 0.18, -2.5, 1.45, 0, post_m, {"collide": false, "seg": 4})
		match kind:
			"picket":
				for k in 12:
					box(0.1, 1.0, 0.03, -2.3 + k * 0.41, 0, 0.04, rail_m, {"collide": false})
					cyl(0.0, 0.07, 0.12, -2.3 + k * 0.41, 1.0, 0.04, rail_m, {"collide": false, "seg": 4, "ry": PI / 4.0})
				for yy: float in [0.25, 0.75]:
					box(5.0, 0.08, 0.04, 0, yy, 0.0, rail_m, {"collide": false})
			"bamboo":
				for k in 20:
					cyl(0.045, 0.05, 1.05 + (k % 3) * 0.12, -2.4 + k * 0.25, 0, 0, rail_m, {"collide": false, "seg": 5})
				for yy: float in [0.3, 0.85]:
					box(5.0, 0.05, 0.05, 0, yy, 0.06, M("rope"), {"collide": false})
			"wattle":
				for k in 6:
					box(0.07, 1.15, 0.07, -2.0 + k * 0.8, 0, 0, post_m, {"collide": false})
				for yy in 7:
					box(4.95, 0.11, 0.06, 0, 0.12 + yy * 0.13, 0.03 if yy % 2 else -0.03, rail_m, {"collide": false})
			_:
				for yy: float in [0.35, 0.8]:
					box(5.0, 0.12, 0.08, 0, yy, 0, rail_m, {"collide": false, "rz": 0.02})
				box(5.2, 0.1, 0.1, 0, 0.6, 0.0, rail_m, {"collide": false, "rx": 0.0, "rz": 0.18})
		pop()

## Ворота: два столба и перекладина с крышей и вывеской; проход вдоль оси ry, ширина w
func gate(lx: float, lz: float, ry: float, w: float, st: Dictionary) -> void:
	push(Vector3(lx, 0, lz), ry)
	var pm: Material = st["trim"] if String(st["kind"]) != "forest" else M("wood_dark")
	for sd: float in [-1.0, 1.0]:
		box(0.32, 3.3, 0.32, sd * w / 2.0, 0, 0, pm)
		box(0.42, 0.25, 0.42, sd * w / 2.0, 0, 0, M("stone"), {"collide": false})
	box(w + 1.0, 0.22, 0.3, 0, 3.05, 0, pm, {"collide": false})
	box(w + 1.4, 0.07, 0.9, 0, 3.4, 0.22, (st["roofs"] as Array)[0], {"rx": 0.35, "collide": false})
	box(w + 1.4, 0.07, 0.9, 0, 3.4, -0.22, (st["roofs"] as Array)[0], {"rx": -0.35, "collide": false})
	box(2.2, 0.55, 0.06, 0, 2.35, 0.16, M("wood_light"), {"collide": false})
	box(2.0, 0.08, 0.07, 0, 2.6, 0.18, M("wood_dark"), {"collide": false})
	for sd: float in [-1.0, 1.0]:
		box(0.03, 0.25, 0.03, sd * 0.8, 2.9, 0.16, M("rope"), {"collide": false})
		lamp_post_wall(sd * (w / 2.0 + 0.2), 2.4, 0.2)
	pop()

## Фонарь на кронштейне (без света)
func lamp_post_wall(lx: float, ly: float, lz: float) -> void:
	box(0.05, 0.05, 0.25, lx, ly + 0.2, lz, M("dark"), {"collide": false})
	box(0.15, 0.22, 0.15, lx, ly - 0.02, lz + 0.15, M("lamp"), {"collide": false})
	box(0.2, 0.05, 0.2, lx, ly + 0.2, lz + 0.15, M("dark"), {"collide": false})

## Ветряная мельница (внутрь не войти): каменная башня, крыша, четыре крыла
func windmill(lx: float, lz: float, ry: float, wall_m: Material) -> void:
	push(Vector3(lx, 0, lz), ry)
	cyl(1.35, 1.8, 5.6, 0, 0, 0, wall_m, {"seg": 8, "ry": PI / 8.0})
	cyl(1.5, 1.5, 0.2, 0, 5.5, 0, M("wood_dark"), {"collide": false, "seg": 8, "ry": PI / 8.0})
	cyl(0.0, 1.75, 2.0, 0, 5.7, 0, M("thatch"), {"collide": false, "seg": 8, "ry": PI / 8.0})
	box(1.0, 2.0, 0.1, 0, 0, 1.72, M("wood_dark"), {"collide": false, "rx": -0.08})
	box(1.2, 0.12, 0.2, 0, 2.0, 1.75, M("stone"), {"collide": false})
	for k in 3:
		box(0.5, 0.6, 0.08, sin(k * 2.1 + 1.0) * 1.5, 2.6 + k * 0.9, cos(k * 2.1 + 1.0) * 1.5, M("window"), {"collide": false, "ry": k * 2.1 + 1.0})
	# вал и крылья
	cyl(0.12, 0.12, 1.2, 0, 0, 0, M("wood_dark"), {"collide": false, "rx": PI / 2.0, "center": Vector3(0, 5.8, 1.6), "seg": 8})
	var hub := Vector3(0, 5.8, 2.2)
	var sail := Tex.mat("canvas", Color(0.92, 0.88, 0.78), true, 0.6, {"double": true})
	for k in 4:
		var th := k * PI / 2.0 + 0.35
		var dir := Vector3(-sin(th), cos(th), 0)
		var c := hub + dir * 2.4
		box(0.12, 4.6, 0.1, c.x, c.y - 2.3, c.z, M("wood_dark"), {"rz": th, "collide": false})
		var c2 := hub + dir * 2.7 + Vector3(cos(th), sin(th), 0) * 0.45
		box(0.75, 3.6, 0.03, c2.x, c2.y - 1.8, c2.z + 0.04, sail, {"rz": th, "collide": false})
	pop()

func hay_bale(lx: float, lz: float, ry: float) -> void:
	cyl(0.6, 0.6, 1.1, 0, 0, 0, Tex.mat("thatch", Color(1.1, 1.0, 0.75), true, 0.8), {"rx": PI / 2.0, "ry": ry, "collide": false, "center": Vector3(lx, 0.58, lz), "seg": 12})
	collider_box(Vector3(1.2, 1.15, 1.15), Vector3(lx, 0.58, lz), ry)

func beehive(lx: float, lz: float) -> void:
	box(0.6, 0.45, 0.6, lx, 0, lz, M("wood_dark"), {"collide": false})
	for k in 3:
		box(0.55 - k * 0.08, 0.22, 0.55 - k * 0.08, lx, 0.45 + k * 0.2, lz, Tex.mat("thatch", Color(1.0, 0.85, 0.5), true, 0.6), {"collide": false})
	box(0.12, 0.05, 0.05, lx, 0.5, lz + 0.3, M("dark"), {"collide": false})
	collider_box(Vector3(0.6, 1.05, 0.6), Vector3(lx, 0.52, lz))

## Клумба: каменный бордюр и цветы
func flower_bed(lx: float, lz: float, w: float, d: float, ry: float = 0.0) -> void:
	push(Vector3(lx, 0, lz), ry)
	box(w, 0.08, d, 0, 0, 0, M("soil"), {"collide": false})
	for sd: float in [-1.0, 1.0]:
		box(w + 0.2, 0.18, 0.1, 0, 0, sd * (d / 2.0 + 0.05), M("stone"), {"collide": false})
		box(0.1, 0.18, d, sd * (w / 2.0 + 0.05), 0, 0, M("stone"), {"collide": false})
	var cols := [Color(0.9, 0.2, 0.25), Color(0.98, 0.85, 0.2), Color(0.95, 0.5, 0.75), Color(0.97, 0.97, 0.95), Color(0.55, 0.35, 0.9)]
	var nx := int(w / 0.3)
	var nz := int(d / 0.3)
	for i in nx:
		for j in nz:
			var px := -w / 2.0 + 0.15 + i * 0.3 + (0.05 if j % 2 else 0.0)
			var pz := -d / 2.0 + 0.15 + j * 0.3
			box(0.03, 0.3, 0.03, px, 0.05, pz, M("crop"), {"collide": false})
			mesh_part(Models.sphere(0.07, 6, 4), Transform3D(Basis.IDENTITY, Vector3(px, 0.38, pz)), Tex.color_mat(cols[(i * 3 + j) % cols.size()], {"roughness": 0.8}))
	pop()

## Доска объявлений
func notice_board(lx: float, lz: float, ry: float) -> void:
	push(Vector3(lx, 0, lz), ry)
	for sd: float in [-1.0, 1.0]:
		box(0.12, 2.1, 0.12, sd * 0.85, 0, 0, M("wood_dark"), {"collide": false})
	box(1.6, 1.0, 0.06, 0, 0.9, 0, M("planks"), {"collide": false})
	box(1.9, 0.07, 0.4, 0, 2.05, 0, M("wood_dark"), {"collide": false, "rx": 0.2})
	var pc := [Color(0.95, 0.93, 0.85), Color(0.9, 0.85, 0.7), Color(0.95, 0.9, 0.8)]
	for k in 4:
		box(0.32, 0.4, 0.01, -0.5 + k * 0.33, 1.15 + (k % 2) * 0.25, 0.04, Tex.color_mat(pc[k % 3]), {"collide": false, "rz": 0.08 * (k - 1.5)})
	pop()

## Подсолнухи рядком
func sunflowers(lx: float, lz: float, n: int, ry: float = 0.0) -> void:
	push(Vector3(lx, 0, lz), ry)
	for i in n:
		var px := -n * 0.25 + i * 0.5
		var hh := 1.5 + fposmod(px * 7.3, 0.5)
		box(0.05, hh, 0.05, px, 0, 0, M("crop"), {"collide": false})
		cyl(0.2, 0.2, 0.05, 0, 0, 0, Tex.color_mat(Color(0.98, 0.8, 0.12)), {"collide": false, "rx": PI / 2.0 - 0.3, "center": Vector3(px, hh, 0.06), "seg": 10})
		cyl(0.1, 0.1, 0.06, 0, 0, 0, Tex.color_mat(Color(0.3, 0.2, 0.1)), {"collide": false, "rx": PI / 2.0 - 0.3, "center": Vector3(px, hh, 0.08), "seg": 8})
	pop()

## Телега
func cart(lx: float, lz: float, ry: float, load_m: Material = null) -> void:
	push(Vector3(lx, 0, lz), ry)
	box(2.4, 0.1, 1.3, 0, 0.6, 0, M("wood_dark"), {"collide": false})
	for sd: float in [-1.0, 1.0]:
		box(2.4, 0.4, 0.06, 0, 0.7, sd * 0.65, M("wood_dark"), {"collide": false})
		cyl(0.55, 0.55, 0.08, 0, 0, 0, M("wood_dark"), {"rx": PI / 2.0, "collide": false, "center": Vector3(0.2, 0.55, sd * 0.75), "seg": 10})
		cyl(0.12, 0.12, 0.12, 0, 0, 0, M("dark"), {"rx": PI / 2.0, "collide": false, "center": Vector3(0.2, 0.55, sd * 0.8), "seg": 8})
		box(1.8, 0.06, 0.06, 1.9, 0.25, sd * 0.35, M("wood_dark"), {"collide": false, "ry": sd * 0.1, "rz": -0.3})
	if load_m != null:
		box(2.2, 0.45, 1.15, 0, 0.7, 0, load_m, {"collide": false})
		box(1.6, 0.3, 0.9, 0, 1.15, 0, load_m, {"collide": false})
	collider_box(Vector3(2.4, 1.0, 1.4), Vector3(0, 0.5, 0))
	pop()

func _village() -> void:
	label(mon.get("villageName", "Деревня"))
	if mon.get("fishing", false):
		_fishing_village()
		return
	var pl := M("planks")
	var st := _vstyle()
	var kind := String(st["kind"])
	var walls: Array = st["walls"]
	var roofs: Array = st["roofs"]
	# 0.24: улица между воротами, мощёная площадь, дорожки к дверям
	ground(3.6, 50, 0, 0, M("dirt"), PI / 2.0)
	walk_note(Vector2(-25, 0), Vector2(25, 0), 3.6)
	plaza(6.6)
	mon["plaza"] = wpos(0, 0, 0)
	var path_m := Tex.mat("sand", Color(0.74, 0.64, 0.5), true, 0.4)
	var hs := [
		[-12.0, -10.0, 0.3, 5.0, 5.0, 2.6, {"porch": true}],
		[12.0, -11.0, -0.3, 5.0, 5.0, 2.6, {"chimney": true}],
		[-14.0, 8.0, PI / 2.0 + 0.2, 5.0, 4.5, 2.6, {"kind": "store"}],
		[15.0, 9.5, -PI / 2.0, 5.0, 5.0, 2.6, {"porch": true}],     # 0.26.2: чуть дальше — дорожка от веранды проходит за прилавком фермера
		[0.0, -18.0, 0.0, 7.0, 5.0, 2.8, {"chimney": true, "porch": true}],
	]
	for i in hs.size():
		var h: Array = hs[i]
		var ho: Dictionary = h[6]
		house(h[0], h[1], h[2], h[3], h[4], h[5], walls[i % walls.size()], roofs[i % roofs.size()], _vhouse(st, i, ho))
		var dp := door_pt(h[0], h[1], h[2], h[4], 2.1 if ho.get("porch", false) else 0.4)
		# 0.26.2: от двери сначала прямо (вдоль дорожки вдоль фасада раньше стояли столбы веранды и угол стены),
		# потом к улице
		var nrm := Vector2(sin(h[2]), cos(h[2]))
		var dp2 := dp + nrm * 0.8
		var to := Vector2(dp2.x, signf(dp2.y) * 1.7) if absf(dp2.x) > 7.0 else dp2.normalized() * 6.5
		# общий генератор мира тратим столько же раз, сколько на прежнюю дорожку (иначе сдвинется весь остальной мир
		# и старые сохранения), а камешки новых дорожек — от своего генератора
		var to0 := Vector2(dp.x, signf(dp.y) * 1.7) if absf(dp.x) > 7.0 else dp.normalized() * 6.5
		for _k in int((to0 - dp).length() / 1.6):
			world.rng.randf()
		var prng := RandomNumberGenerator.new()
		prng.seed = absi(int(dp.x * 131.0 + dp.y * 17.0)) + 7
		if nrm.dot((to - dp).normalized()) > 0.9:
			path_strip(dp, to, 1.4, path_m, 0.03 + i * 0.002, prng)
		else:
			path_strip(dp, dp2 + nrm * 0.7, 1.4, path_m, 0.03 + i * 0.002, prng)
			path_strip(dp2, to, 1.4, path_m, 0.031 + i * 0.002, prng)
	fire(0, 0)
	for k in 3:
		var a := k * TAU / 3.0 + 0.9
		bench(cos(a) * 2.8, sin(a) * 2.8, -a + PI / 2.0, 1.6)
	# 0.26.1: прилавки — дугой с южной стороны площади, все открыты к костру (раньше смотрели наружу,
	# а лавка фермера стояла поперёк улицы); между ними проходы, дорожки к домам свободны
	mon["traders"] = [
		_stall(-7.2, 5.0, face_to(-7.2, 5.0, 0, 0), Color(0.63, 0.19, 0.19), "weapons"),
		_stall(-2.9, 8.6, face_to(-2.9, 8.6, 0, 0), Color(0.19, 0.38, 0.63), "medic"),
		_stall(2.9, 8.6, face_to(2.9, 8.6, 0, 0), Color(0.19, 0.63, 0.31), "food"),
	]
	_well(-5, -4)
	mon["well"] = wpos(-5, 0.9, -4)
	# огороды жителей (0.22): настоящие растения, растут и собираются по часам игры (Farm.tick_fields)
	mon["plots"] = []
	var gi := 0
	# 0.26.1: огороды сдвинуты с улицы (стояли прямо на дороге между воротами) на края деревни за домами
	for g: Vector2 in [Vector2(-17.5, -5.5), Vector2(17.5, -5.5)]:
		ground(5, 4, g.x, g.y, M("dirt"))
		_field(g, gi)
		fence(g.x - 2.6, g.y - 2.2, g.x + 2.6, g.y - 2.2, pl, 0.8)
		fence(g.x - 2.6, g.y + 2.2, g.x + 2.6, g.y + 2.2, pl, 0.8)
		scarecrow(g.x + (0.8 if gi == 0 else -0.8), g.y - 2.9, 0.2 * (gi * 2 - 1))
		gi += 1
	# лавка фермера: семена, удобрения, ведро, грядка
	mon["traders"].append(_stall(7.2, 5.0, face_to(7.2, 5.0, 0, 0), Color(0.72, 0.58, 0.22), "farmer"))
	_laundry(-9, -15, -4, -14)
	woodpile(8.5, -16.5, 0.2)
	woodpile(-16.5, 12.5, 1.2, 2)
	for lp: Vector2 in [Vector2(-3, 3), Vector2(4, -6), Vector2(-9, 12), Vector2(10, 14), Vector2(18, 2)]:
		lamp_post(lp.x, lp.y, 3.2)
	# флажки над площадью
	bunting(Vector3(-3, 3.05, 3), Vector3(4, 3.05, -6), 0.55)
	bunting(Vector3(-3, 3.05, 3), Vector3(-9, 3.05, 12), 0.4)
	# забор с воротами на обоих концах улицы
	# (проходы по бокам ворот прежние, широкие — их закрывают только кусты без коллизии: жители и банды ходят как раньше)
	ring_fence(24.0, st, func(a: float) -> bool: return absf(cos(a)) > 0.96)
	for sx: float in [-1.0, 1.0]:
		gate(sx * 24.0, 0.0, PI / 2.0, 4.6, st)
		for sz: float in [-1.0, 1.0]:
			for k in 4:
				bush_deco(sx * (23.6 - k * 0.1), sz * (3.3 + k * 1.15), 0.75 + (k % 2) * 0.15)
	# деревья, клумбы, доска объявлений
	var trees := [Vector2(-7, -20.5), Vector2(10.5, -20.5), Vector2(-15.0, -17.0), Vector2(17.5, -14.5), Vector2(-7, 18), Vector2(9, 17), Vector2(-12, 17), Vector2(17, 15)]
	for i in trees.size():
		var tp: Vector2 = trees[i]
		var tk := String(st["tree"])
		if kind == "forest" and i % 3 == 1:
			tk = "birch"
		elif kind == "palm" and i % 3 == 2:
			tk = "round"
		elif kind == "steppe" and i % 4 == 3:
			tk = "birch"
		tree_deco(tp.x, tp.y, 1.0 + fposmod(tp.x * 0.37 + tp.y * 0.11, 0.35), tk)
	for sx: float in [-2.5, 2.5]:
		flower_bed(sx, -12.6, 2.0, 0.9)
	notice_board(-2.8, -9.6, 0.0)
	cart(5.6, -21.0, 0.2, Tex.mat("thatch", Color(1.1, 1.0, 0.75), true, 0.8) if kind != "palm" else null)
	match kind:
		"palm":
			pavilion(-18.2, -11.2, face_to(-18.2, -11.2, 0, 0) + PI / 2.0, roofs[0])
			hammock(Vector2(-7, 18), Vector2(-12, 17))
			for bp: Vector2 in [Vector2(20.8, -9.6), Vector2(19.6, -10.4)]:
				barrel_deco(bp.x, bp.y, 0.0, Color(0.9, 0.75, 0.55))
		_:
			windmill(-18.5, -11.0, atan2(18.5, 11.0), walls[0] if kind == "steppe" else M("stone"))
			hay_bale(20.5, -9.5, 0.3)
			hay_bale(19.2, -10.6, -0.4)
			beehive(-20.2, 5.0)
			beehive(-20.4, 6.4)
			if kind == "steppe":
				# между огородом и улицей
				sunflowers(-17.5, -2.6, 9)
				sunflowers(17.5, -2.6, 7)
	crate("barrel", 9, -3.2)
	crate("wood", -8.3, -3.4, 0, 0.5)     # 0.26.1: был посреди улицы
	mon["guardPosts"] = [wpos(-21, 0, 1.2), wpos(21, 0, 1.2), wpos(0, 0, 20.5)]
	mon["homePoints"] = [wpos(-4, 0, 2), wpos(4, 0, -2), wpos(-7, 0, -8), wpos(7, 0, -6), wpos(0, 0, -12), wpos(-6, 0, 2.6), wpos(9.5, 0, 2.2), wpos(2, 0, 14)]
	view(Vector3(-22.0, 1.7, 0.0), Vector3(-10.0, 1.5, -6.0))
	view(Vector3(3.0, 1.7, -6.0), Vector3(0.0, 1.8, -16.0))

## Пугало у огорода
func scarecrow(lx: float, lz: float, ry: float) -> void:
	push(Vector3(lx, 0, lz), ry)
	box(0.08, 1.9, 0.08, 0, 0, 0, M("wood_dark"), {"collide": false})
	box(1.3, 0.07, 0.07, 0, 1.4, 0, M("wood_dark"), {"collide": false})
	box(0.55, 0.6, 0.25, 0, 1.0, 0, Tex.mat("cloth", Color(0.55, 0.3, 0.25), false, 1.0), {"collide": false})
	box(1.1, 0.22, 0.2, 0, 1.33, 0, Tex.mat("cloth", Color(0.55, 0.3, 0.25), false, 1.0), {"collide": false})
	mesh_part(Models.sphere(0.2, 8, 6), Transform3D(Basis.IDENTITY, Vector3(0, 1.85, 0)), Tex.mat("canvas", Color(0.9, 0.82, 0.6), false, 1.0))
	cyl(0.38, 0.38, 0.03, 0, 1.98, 0, M("thatch"), {"collide": false, "seg": 10})
	cyl(0.0, 0.2, 0.3, 0, 2.0, 0, M("thatch"), {"collide": false, "seg": 10})
	pop()

## Навес на столбах (открытый со всех сторон) со столом и лавками
func pavilion(lx: float, lz: float, ry: float, roof_m: Material) -> void:
	push(Vector3(lx, 0, lz), ry)
	for cx: float in [-2.0, 2.0]:
		for cz: float in [-1.5, 1.5]:
			cyl(0.1, 0.12, 2.6, cx, 0, cz, M("bark"), {"seg": 7})
	box(4.6, 0.15, 3.6, 0, 2.55, 0, M("wood_dark"), {"collide": false})
	roof_gable(4.2, 3.0, 1.3, 2.6, roof_m, null, 0.5)
	table(0.0, 0.0, 0.0)
	bench(0.0, -0.9, 0.0, 1.6)
	bench(0.0, 0.9, 0.0, 1.6)
	pop()

## Гамак между двумя деревьями
func hammock(a: Vector2, b: Vector2) -> void:
	var v := b - a
	var L := v.length()
	var mid := (a + b) / 2.0
	push(Vector3(mid.x, 0, mid.y), atan2(-v.y, v.x))
	for sd: float in [-1.0, 1.0]:
		box(L * 0.25, 0.03, 0.03, sd * L * 0.37, 1.3, 0, M("rope"), {"collide": false, "rz": -sd * 0.25})
	box(L * 0.45, 0.04, 0.9, 0, 0.95, 0, Tex.mat("cloth", Color(0.85, 0.35, 0.3), false, 1.0, {"double": true}), {"collide": false})
	for k in 3:
		box(L * 0.45, 0.045, 0.1, 0, 0.955, -0.3 + k * 0.3, Tex.mat("cloth", Color(0.95, 0.85, 0.3), false, 1.0, {"double": true}), {"collide": false})
	pop()

## Деревня рыбаков: локальная +Z смотрит в море, причал уходит в воду
## высота рельефа в локальных координатах монумента
func _gy(lx: float, lz: float) -> float:
	var p := wpos(lx, 0, lz)
	return world.h(p.x, p.z) - float(mon["baseY"])

func _fishing_village() -> void:
	var pl := M("planks")
	var th := M("thatch")
	var wd := M("wood_dark")
	var lw := -float(mon["baseY"])          # уровень моря в локальных координатах
	var deck_y := minf(0.0, lw + 1.0)        # настил причала на метр выше воды
	var st := _vstyle()
	var walls: Array = st["walls"]
	var roofs: Array = st["roofs"]
	# 0.26.2: дорога к причалу кончается у веранды дома (раньше уходила под веранду)
	ground(3.5, 26.3, 0, -2.15, M("dirt"))
	ground(30, 3.0, 0, 2, M("dirt"))
	walk_note(Vector2(0, -15.3), Vector2(0, 11), 3.5)
	walk_note(Vector2(-15, 2), Vector2(15, 2), 3.0)
	mon["plaza"] = wpos(0, 0, -3)
	# 0.24: крашеные дома (красный, охра, голубой, белый, зелёный), белые наличники, ставни, цветы
	house(-14, -4, PI / 2.0, 5.0, 5.0, 2.6, walls[0], roofs[0], _vhouse(st, 0, {"porch": true}))
	house(14, -3, -PI / 2.0, 5.0, 5.0, 2.6, walls[1], roofs[1], _vhouse(st, 1, {"chimney": true}))
	house(-8, -15, 0.25, 5.0, 4.5, 2.6, walls[2], roofs[2], _vhouse(st, 2, {"kind": "store"}))
	house(8, -15, -0.25, 5.0, 5.0, 2.6, walls[3], roofs[0], _vhouse(st, 3, {"porch": true}))
	house(0, -20, 0, 7.0, 5.0, 2.8, walls[4], roofs[1], _vhouse(st, 4, {"chimney": true, "porch": true}))
	var path_m := Tex.mat("sand", Color(0.8, 0.72, 0.58), true, 0.4)
	plaza(5.5, 0, -3)
	path_strip(Vector2(-9.4, -4), Vector2(-5.5, -3.4), 1.4, path_m, 0.03)
	path_strip(Vector2(11.1, -3), Vector2(5.5, -3), 1.4, path_m, 0.032)
	path_strip(Vector2(-7.35, -12.4), Vector2(-1.7, -12.4), 1.4, path_m, 0.034)
	path_strip(Vector2(6.86, -10.5), Vector2(1.7, -10.5), 1.4, path_m, 0.036)
	for sx: float in [-2.9, 2.9]:
		flower_bed(sx, -14.9, 2.0, 0.9)
	notice_board(3.2, -6.5, -0.74)
	for sx: float in [-1.0, 1.0]:
		ground(6.0, 3.0, sx * 18.0, 2.0, M("dirt"))
		gate(sx * 18.5, 2.0, PI / 2.0, 5.2, st)
	for tp: Vector2 in [Vector2(-20, -6), Vector2(20.5, -6.5), Vector2(-19, 7), Vector2(19, 7), Vector2(12.5, -19), Vector2(-18.5, 16), Vector2(-12.5, -20)]:
		tree_deco(tp.x, tp.y, 1.0 + fposmod(tp.x * 0.37 + tp.y * 0.11, 0.35), "palm")
	# лодочный сарай на берегу, открытый к морю
	house(14, 17, 0.15, 6.0, 7.0, 3.0, walls[0], roofs[0], _vhouse(st, 0, {"door_w": 4.2, "kind": "store", "rise": 1.8}))
	# спасательные круги на стене сарая
	push(Vector3(14, 0, 17), 0.15)
	for sx: float in [-3.04, 3.04]:
		ring(0.22, 0.34, Transform3D(Basis(Vector3.FORWARD, PI / 2.0), Vector3(sx, 1.8, 1.0)), M("cloth_red"))
	pop()
	boat(14, 16.5, 0.12, PI / 2.0 + 0.15, Color(0.85, 0.85, 0.8))
	fire(0, -3)
	for k in 3:
		var a := k * TAU / 3.0 + 0.9
		bench(cos(a) * 2.8, -3 + sin(a) * 2.8, -a + PI / 2.0, 1.6)
	# 0.26.1: прилавки по обе стороны дороги к причалу, лицом к площади (раньше смотрели в море,
	# аптекарь перегораживал дорогу к причалу, а фермер стоял на улице)
	mon["traders"] = [
		_stall(-6.5, 6.5, face_to(-6.5, 6.5, 0, -3), Color(0.63, 0.19, 0.19), "weapons"),
		_stall(6.5, 6.5, face_to(6.5, 6.5, 0, -3), Color(0.19, 0.38, 0.63), "medic"),
		_stall(11.5, 7.2, face_to(11.5, 7.2, 0, -3), Color(0.19, 0.63, 0.31), "food"),
	]
	_well(-5, -9)
	mon["well"] = wpos(-5, 0.9, -9)
	mon["plots"] = []
	ground(5, 4, 17, -11, M("dirt"))
	_field(Vector2(17, -11), 1)
	fence(14.4, -13.2, 19.6, -13.2, pl, 0.8)
	fence(14.4, -8.8, 19.6, -8.8, pl, 0.8)
	mon["traders"].append(_stall(-11.5, 7.2, face_to(-11.5, 7.2, 0, -3), Color(0.72, 0.58, 0.22), "farmer"))
	# сушилки рыбы, сети, перевёрнутая лодка, ловушки
	fish_rack(-10, 12, 0.2)
	fish_rack(-5.5, 15, -0.1)
	net_rack(-15, 12, PI / 2.0 - 0.2)
	net_rack(-12.5, 17.5, 0.3)
	boat(7.5, 13, 0.0, 0.6, Color(0.3, 0.5, 0.65), true)
	for i in 3:
		push(Vector3(-1.5 + i * 0.9, 0, 18.5), 0.2 * i)
		box(0.7, 0.5, 0.5, 0, 0, 0, M("net"), {"collide": false})
		box(0.72, 0.04, 0.52, 0, 0.5, 0, wd, {"collide": false})
		pop()
	for i in 4:
		crate_deco(4.2 + (i % 2) * 1.0, 18.5 + (i / 2) * 0.8, 0.0, 0.1 * i)
		for k in 3:
			box(0.28, 0.06, 0.1, 3.95 + (i % 2) * 1.0 + k * 0.25, 0.7, 18.5 + (i / 2) * 0.8, M("fish"), {"collide": false, "ry": k})
	barrel_deco(-3.5, 19.5)
	barrel_deco(-4.2, 20.1)
	rope_coil(5.5, 21)
	_laundry(-18, -11, -13, -14)
	woodpile(9.5, -20.5, 0.3)
	# причал: настил на сваях над водой, с берега — дощатый спуск по рельефу
	var px := 2.0
	var z0 := 24.0
	for i in 40:
		var zz0 := 22.0 + i * 0.5
		if _gy(px, zz0) < deck_y + 0.05:
			z0 = zz0
			break
		z0 = zz0
	z0 = minf(z0, 48.0)
	# дощатая дорожка по берегу до начала настила
	var zp := 21.0
	while zp < z0 - 0.4:
		var gy := _gy(px, zp)
		box(2.4, 0.1, 1.05, px, gy + 0.02, zp + 0.5, pl, {"collide": false, "rx": atan2(gy - _gy(px, zp + 1.0), 1.0)})
		zp += 1.0
	var dl := 59.0 - z0
	box(3.0, 0.2, dl, px, deck_y - 0.2, z0 + dl / 2.0, pl)
	var np := int(dl / 3.0) + 1
	for i in np:
		var zz := z0 + 0.5 + i * (dl - 1.0) / maxf(1.0, np - 1.0)
		for sd: float in [-1.0, 1.0]:
			var gb := minf(_gy(px + sd * 1.45, zz), deck_y - 0.3)
			cyl(0.16, 0.18, deck_y - gb + 0.6, px + sd * 1.45, gb - 0.6, zz, wd, {"seg": 7})
		box(3.1, 0.12, 0.18, px, deck_y - 0.35, zz, wd, {"collide": false})
	for sd: float in [-1.0, 1.0]:
		box(0.1, 0.12, dl, px + sd * 1.45, deck_y + 0.45, z0 + dl / 2.0, wd, {"collide": false})
		for i in int(dl / 4.0):
			cyl(0.05, 0.05, 0.5, px + sd * 1.45, deck_y, z0 + 2.0 + i * 4.0, wd, {"collide": false, "seg": 5})
	# Т-образный конец причала
	box(9.0, 0.2, 3.0, px, deck_y - 0.2, 57.5, pl)
	mon["pierEnd"] = wpos(px, deck_y, 57.0)        # здесь удобно рыбачить: глубоко, клюёт чаще
	mon["pierSea"] = wpos(px, deck_y, 70.0)
	for sx: float in [-4.2, -1.4, 1.4, 4.2]:
		for zz: float in [56.2, 58.8]:
			var gb2 := minf(_gy(px + sx, zz), deck_y - 0.3)
			cyl(0.16, 0.18, deck_y - gb2 + 0.6, px + sx, gb2 - 0.6, zz, wd, {"seg": 7})
	for bp: Vector2 in [Vector2(px - 1.3, 32), Vector2(px + 1.3, 44), Vector2(px - 1.3, 50), Vector2(px + 4.0, 58.6)]:
		cyl(0.14, 0.17, 0.5, bp.x, deck_y, bp.y, M("dark"), {"seg": 8})
	push(Vector3(0, deck_y, 0), 0.0)
	lamp_post(px + 1.2, maxf(z0 + 3.0, 40.0), 3.4)
	lamp_post(px - 4.0, 57.5, 3.4)
	pop()
	crate_deco(px + 3.5, 57.0, deck_y, 0.3)
	crate_deco(px + 3.4, 57.1, deck_y + 0.7, 0.1)
	barrel_deco(px - 2.8, 58.3, deck_y)
	rope_coil(px + 0.8, 47, deck_y)
	for i in 3:
		box(0.03, 2.2, 0.03, px - 1.6 + i * 0.25, deck_y, 58.9, wd, {"collide": false, "rx": 0.5})   # удочки
	# лодки у причала и рыбацкий баркас
	boat(px + 2.5, maxf(z0 + 4.0, 42.0), lw + 0.05, PI / 2.0 + 0.08, Color(0.75, 0.3, 0.2))
	boat(px - 2.5, maxf(z0 + 6.0, 49.0), lw + 0.05, -PI / 2.0 - 0.1, Color(0.25, 0.45, 0.35))
	push(Vector3(px + 5.0, lw, 50.5), -PI / 2.0 + 0.05)
	var hull := tinted("planks", Color(0.9, 0.88, 0.82))
	box(7.0, 1.2, 2.6, 0, -0.4, 0, hull, {"collide": false})
	box(1.8, 1.2, 0.08, 4.1, -0.4, 0.75, hull, {"ry": 0.65, "collide": false})
	box(1.8, 1.2, 0.08, 4.1, -0.4, -0.75, hull, {"ry": -0.65, "collide": false})
	box(7.05, 0.25, 2.65, 0, 0.55, 0, M("red"), {"collide": false})
	box(2.2, 1.6, 2.0, -1.4, 0.8, 0, M("white"), {"collide": false})
	box(0.05, 0.5, 1.6, -0.29, 1.7, 0, M("window"), {"collide": false})
	box(2.6, 0.12, 2.3, -1.4, 2.4, 0, M("red"), {"collide": false})
	cyl(0.06, 0.06, 4.0, 0, 0, 0, wd, {"seg": 6, "collide": false, "center": Vector3(1.5, 2.8, 0)})
	box(1.6, 1.0, 0.02, 2.0, 2.5, 0, M("net"), {"collide": false})
	collider_box(Vector3(7.5, 2.6, 2.7), Vector3(0, 0.6, 0))
	pop()
	# буйки
	for bp: Vector2 in [Vector2(-6, 44), Vector2(10, 40), Vector2(-3, 60), Vector2(12, 62)]:
		mesh_part(Models.sphere(0.35, 10, 6), Transform3D(Basis.IDENTITY, Vector3(bp.x, lw + 0.1, bp.y)), M("cloth_red"))
	# хижина на сваях с мостками
	# дверь — к мосткам (раньше смотрела в море, и войти было нельзя)
	house(-12, 31, PI, 4.5, 4.0, 2.6, walls[2], th, _vhouse(st, 2, {"lift": 0.6, "kind": "store"}))
	box(1.4, 0.15, Vector2(3.0, 0.6).length(), -12, 0.2, 23.5, pl, {"rx": atan2(-0.6, 3.0), "force_collide": true})
	box(1.4, 0.15, 4.0, -12, 0.45, 27.25, pl)
	for zz: float in [25.5, 27.5]:
		for sd: float in [-1.0, 1.0]:
			cyl(0.12, 0.14, 7.0, -12 + sd * 0.65, -6.4, zz, wd, {"seg": 6})
	# забор только со стороны суши
	ring_fence(24.0, st, func(a: float) -> bool: return absf(cos(a)) > 0.96 or sin(a) * 24.0 > -3.0)
	for lp: Vector2 in [Vector2(-3, 0), Vector2(4, -9), Vector2(-9, 9), Vector2(9, 9), Vector2(-0.8, 19)]:
		lamp_post(lp.x, lp.y, 3.2)
	bunting(Vector3(-3, 3.05, 0), Vector3(4, 3.05, -9), 0.5)
	bunting(Vector3(-9, 3.05, 9), Vector3(9, 3.05, 9), 0.3)
	rock_deco(-20, 20, 1.3)
	rock_deco(20, 24, 1.0)
	crate("barrel", 9, -4.8)     # 0.26.1: стояла на дорожке к дому
	crate("wood", -9, 0, 0, 0.5)
	crate("chest", px + 2.5, 58.0, deck_y, 0.4)
	mon["guardPosts"] = [wpos(-21, 0, 1.2), wpos(21, 0, 1.2), wpos(17, 0, -14)]
	view(Vector3(-15.0, 1.7, 6.0), Vector3(-6.0, 1.5, -4.0))
	view(Vector3(6.0, 1.7, -4.0), Vector3(0.0, 1.8, -18.0))
	mon["homePoints"] = [wpos(-4, 0, 1), wpos(4, 0, -1), wpos(-8, 0, -9), wpos(8, 0, -8), wpos(0, 0, -13), wpos(-8, 0, 15), wpos(3, 0, 16), wpos(10, 0, 4)]
