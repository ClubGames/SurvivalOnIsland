class_name Building
extends RefCounted
## Строительство в стиле Rust.
## План строительства (ПКМ — выбор детали, R — поворот, ЛКМ — поставить) ставит соломенные детали по сетке 3×3 м:
## фундамент, стена, дверной и оконный проёмы, перекрытие, лестница. Дверь ставится в проём, на дверь вешается замок.
## Киянка: ЛКМ — ремонт, ПКМ — меню (улучшить до дерева, камня, металла; повернуть; снести).
## Запись детали: {"type": "build" | "door", "piece", "tier", "base", "rot", "hp", "nid", "owner", "lock", "open", "node"}.
## В сетевой игре детали ведёт хозяин: клиенты присылают запросы, хозяин рассылает изменения.

const CELL := 3.0       # размер клетки
const H := 3.0          # высота стены и этажа
const WT := 0.2         # толщина стены
const WW := 3.18        # ширина стены (чуть больше клетки — углы без щелей)
const FD := 3.0         # глубина фундамента
const STEPS := 10       # ступенек в пролёте лестницы
const DOOR_HP := 200.0
const DOOR_ARMOR := 0.4
## Осада: какая доля удара мертвеца проходит в постройку. Солому зомби рвут сразу, дерево держит
## обычных мертвецов почти всю ночь, камень им почти не по зубам — его ломает только громила (×BRUTE_SIEGE)
const SIEGE := {"twig": 1.0, "wood": 0.12, "stone": 0.012, "metal": 0.005}
const DOOR_SIEGE := 0.1
const BRUTE_SIEGE := 7.0
const DOOR_REPAIR := {"wood": 150}
## Сильная и слабая сторона стены (0.15.2). Внутренняя сторона — та, где стоит фундамент или перекрытие
## (пол дома), внешняя — где пусто. Удары снаружи ослаблены (стена сделана, чтобы держать),
## изнутри стену легко разобрать (снести лишнее или прорубить выход). Стены между двумя клетками — обычные.
const SIDE_OUT_K := 0.75
const SIDE_IN_K := 3.0
## Колючки: рама с заострёнными кольями на земле. Ранят и замедляют всех, кто в них зашёл, и понемногу
## изнашиваются сами. Не улучшаются; чинятся киянкой.
const SPIKES_HP := 300.0
const SPIKES_ARMOR := 0.5
const SPIKES_SIEGE := 0.3
const SPIKES_REPAIR := {"wood": 100}
const SPIKE_DPS := 8.0          # урон в секунду мертвецам, зверям и людям
const SPIKE_DPS_PLAYER := 5.0   # урон в секунду игроку (до брони)
const SPIKE_SLOW := 0.4         # во сколько раз падает скорость в колючках
const SPIKE_WEAR := 2.0         # износ колючек в секунду, пока об них кто-то ранится
const SPIKE_TICK := 0.5
const SPIKE_LAYER := 8          # слой физики колючек: сквозь них ходят, но молоток и пули по ним попадают
const SPIKE_W := 1.55           # полуширина зоны кольев (вдоль рамы)
const SPIKE_D := 1.0            # полуглубина зоны кольев (поперёк рамы)

const PIECES := {
	"foundation": {"name": "Фундамент", "icon": "b_foundation", "k": 1.0, "desc": "Основа дома. Ставится на землю, следующие фундаменты прилипают к соседним."},
	"wall": {"name": "Стена", "icon": "b_wall", "k": 1.0, "desc": "Ставится на край фундамента или перекрытия, а также поверх другой стены."},
	"doorway": {"name": "Дверной проём", "icon": "b_doorway", "k": 0.7, "desc": "Стена с проёмом под дверь."},
	"window": {"name": "Оконный проём", "icon": "b_window", "k": 0.7, "desc": "Стена с окном — удобно отстреливаться."},
	"floor": {"name": "Перекрытие", "icon": "b_floor", "k": 0.5, "desc": "Пол второго этажа и крыша. Держится на стенах или соседнем перекрытии."},
	"stairs": {"name": "Лестница", "icon": "b_stairs", "k": 1.0, "desc": "П-образная лестница на следующий этаж. Ставится на фундамент или перекрытие."},
	"door": {"name": "Деревянная дверь", "icon": "door_wood", "k": 1.0, "desc": ""},
	"spikes": {"name": "Колючки", "icon": "wall_spikes", "k": 1.0, "desc": ""},
}
## Предмет, которым ставится деталь (и который возвращается, если поставить не вышло)
const ITEM_PIECES := {"door_wood": "door", "wall_spikes": "spikes"}
const MENU := ["foundation", "wall", "doorway", "window", "floor", "stairs"]
const TIERS := ["twig", "wood", "stone", "metal"]
## cost — цена детали с k = 1; hp — прочность; armor — какая доля урона проходит
const TIER := {
	"twig": {"name": "Солома", "res": "wood", "cost": 50, "hp": 60.0, "armor": 1.0},
	"wood": {"name": "Дерево", "res": "wood", "cost": 150, "hp": 250.0, "armor": 0.5},
	"stone": {"name": "Камень", "res": "stones", "cost": 200, "hp": 500.0, "armor": 0.15},
	"metal": {"name": "Металл", "res": "metal_frag", "cost": 100, "hp": 1000.0, "armor": 0.06},
}

# ---------------- справочные функции ----------------
static func is_cell(p: String) -> bool:
	return p == "foundation" or p == "floor"

static func is_edge(p: String) -> bool:
	return p == "wall" or p == "doorway" or p == "window"

static func piece_name(b: Dictionary) -> String:
	return String(PIECES[String(b["piece"])]["name"])

static func tier_name(t: String) -> String:
	return String(TIER[t]["name"])

static func cost(piece: String, tier: String) -> Dictionary:
	var t: Dictionary = TIER[tier]
	return {String(t["res"]): int(ceil(float(t["cost"]) * float(PIECES[piece]["k"])))}

## Деталь улучшается по материалам (дверь и колючки — нет)
static func has_tier(piece: String) -> bool:
	return piece != "door" and piece != "spikes"

## Деталь ставится предметом (дверь, колючки), а не планом строительства
static func is_item_piece(piece: String) -> bool:
	return ITEM_PIECES.values().has(piece)

## Что вернуть игроку, если хозяин отказал в установке
static func refund_of(piece: String) -> Dictionary:
	for id in ITEM_PIECES:
		if ITEM_PIECES[id] == piece:
			return {id: 1}
	return cost(piece, "twig")

static func max_hp(piece: String, tier: String) -> float:
	if piece == "door":
		return DOOR_HP
	if piece == "spikes":
		return SPIKES_HP
	return float(TIER[tier]["hp"]) * (0.7 if piece == "floor" else 1.0)

static func armor_of(b: Dictionary) -> float:
	if String(b["piece"]) == "door":
		return DOOR_ARMOR
	if String(b["piece"]) == "spikes":
		return SPIKES_ARMOR
	return float(TIER[String(b["tier"])]["armor"])

static func siege_k(b: Dictionary) -> float:
	if String(b["piece"]) == "door":
		return DOOR_SIEGE
	if String(b["piece"]) == "spikes":
		return SPIKES_SIEGE
	return float(SIEGE.get(String(b["tier"]), 1.0))

## Множитель урона по стене от удара из точки from: SIDE_OUT_K снаружи, SIDE_IN_K изнутри, 1 — для остального
static func side_k(g, b: Dictionary, from) -> float:
	var s := wall_side(g, b, from)
	return SIDE_OUT_K if s == 1 else (SIDE_IN_K if s == -1 else 1.0)

## С какой стороны стены точка from: 1 — снаружи (пол дома по ту сторону), -1 — изнутри, 0 — непонятно
## (не стена, стена между двумя клетками или вовсе без пола)
static func wall_side(g, b: Dictionary, from) -> int:
	if not (from is Vector3) or not is_edge(String(b["piece"])):
		return 0
	var base: Vector3 = b["base"]
	var n: Vector3 = Basis(Vector3.UP, float(b["rot"])) * Vector3(0, 0, 1)
	var dd: float = n.dot((from as Vector3) - base)
	if absf(dd) < 0.02:
		return 0
	var sg := signf(dd)
	var lift := Vector3(0, 0.05, 0)
	var mine := not cell_at(g, base + n * sg * CELL * 0.5 + lift, 0.45).is_empty()
	var other := not cell_at(g, base - n * sg * CELL * 0.5 + lift, 0.45).is_empty()
	if other and not mine:
		return 1
	if mine and not other:
		return -1
	return 0

## Камень или металл: обычный мертвец у такой стены долго не стоит и идёт искать слабое место
static func is_stone_like(b: Dictionary) -> bool:
	return has_tier(String(b["piece"])) and (String(b["tier"]) == "stone" or String(b["tier"]) == "metal")

static func cost_text(c: Dictionary) -> String:
	var parts := PackedStringArray()
	for id in c:
		parts.append("%s ×%d" % [Items.item_name(String(id)), int(c[id])])
	return ", ".join(parts)

static func can_pay(p, c: Dictionary) -> bool:
	for id in c:
		if p.count(String(id)) < int(c[id]):
			return false
	return true

static func pay(p, c: Dictionary) -> void:
	for id in c:
		p.take(String(id), int(c[id]))
	p.changed()

static func data_of(b: Dictionary) -> Dictionary:
	var d := {"nid": int(b["nid"]), "piece": String(b["piece"]), "tier": String(b["tier"]), "pos": b["base"], "rot": float(b["rot"]),
		"hp": float(b["hp"]), "owner": String(b["owner"]), "lock": String(b["lock"]), "open": bool(b["open"])}
	if String(b["piece"]) == "spikes":
		d["gs"] = true   # колючки на земле (0.11+)
	return d

static func find(g, nid: int) -> Dictionary:
	for b in g.builds:
		if int(b["nid"]) == nid:
			return b
	return {}

static func near(g, p: Vector3, r: float) -> Array:
	var out: Array = []
	var r2 := r * r
	for b in g.builds:
		if (b["base"] as Vector3).distance_squared_to(p) < r2:
			out.append(b)
	return out

## Начало координат узла: у двери — петля, у остальных — точка base
static func origin(piece: String, base: Vector3, rot: float) -> Vector3:
	if piece == "door":
		return base + Basis(Vector3.UP, rot) * Vector3(-0.58, 0, 0)
	return base

# ---------------- форма ----------------
## Коробки детали в локальных координатах: [центр, размер, наклон по X]
static func boxes(piece: String) -> Array:
	var sw := (WW - 1.2) / 2.0
	var sx := 0.6 + sw / 2.0
	match piece:
		"foundation":
			return [[Vector3(0, -FD / 2.0, 0), Vector3(CELL, FD, CELL), 0.0]]
		"floor":
			return [[Vector3(0, -0.1, 0), Vector3(CELL, 0.2, CELL), 0.0]]
		"wall":
			return [[Vector3(0, H / 2.0, 0), Vector3(WW, H, WT), 0.0]]
		"doorway":
			return [[Vector3(-sx, H / 2.0, 0), Vector3(sw, H, WT), 0.0], [Vector3(sx, H / 2.0, 0), Vector3(sw, H, WT), 0.0],
				[Vector3(0, 2.6, 0), Vector3(1.2, 0.8, WT), 0.0]]
		"window":
			return [[Vector3(-sx, H / 2.0, 0), Vector3(sw, H, WT), 0.0], [Vector3(sx, H / 2.0, 0), Vector3(sw, H, WT), 0.0],
				[Vector3(0, 0.5, 0), Vector3(1.2, 1.0, WT), 0.0], [Vector3(0, 2.5, 0), Vector3(1.2, 1.0, WT), 0.0]]
		"stairs":
			# первый пролёт слева (x < 0) от передней кромки (+Z) к площадке, второй справа обратно — наверх
			var a := atan2(1.5, 1.8)
			var ln := sqrt(1.8 * 1.8 + 1.5 * 1.5)
			var n1 := Vector3(0, cos(a), sin(a))
			var n2 := Vector3(0, cos(a), -sin(a))
			return [
				[Vector3(0, 0.75, -0.9), Vector3(2.9, 1.5, 1.1), 0.0],
				[Vector3(0.75, 0.75, 0.55), Vector3(1.4, 1.5, 1.8), 0.0],
				[Vector3(-0.75, 0.8, 0.55) - n1 * 0.1, Vector3(1.4, 0.2, ln), a],
				[Vector3(0.75, 2.3, 0.55) - n2 * 0.1, Vector3(1.4, 0.2, ln), -a],
			]
		"door":
			return [[Vector3(0.58, 1.1, 0), Vector3(1.16, 2.16, 0.08), 0.0]]
		"spikes":
			# коробка только для наведения молотком (слой SPIKE_LAYER): сквозь колья можно пройти — и пораниться
			return [[Vector3(0, 0.42, 0), Vector3(3.0, 0.84, 1.9), 0.0]]
	return []

static func tier_mat(tier: String) -> Material:
	match tier:
		"wood":
			return Tex.mat("planks", Color(0.8, 0.62, 0.43), true, 0.55)
		"stone":
			return Tex.mat("brick", Color(0.76, 0.75, 0.72), true, 0.42)
		"metal":
			return Tex.mat("metal", Color(0.6, 0.62, 0.64), true, 0.5, {"metallic": 0.45, "roughness": 0.55})
	return Tex.mat("thatch", Color(0.98, 0.86, 0.58), true, 0.8)

static func trim_mat(tier: String) -> Material:
	match tier:
		"wood":
			return Tex.mat("bark", Color(0.55, 0.4, 0.28), true, 0.8)
		"stone":
			return Tex.mat("concrete", Color(0.6, 0.6, 0.58), true, 0.6)
		"metal":
			return Tex.mat("rust", Color(0.85, 0.8, 0.75), true, 0.7, {"metallic": 0.4, "roughness": 0.6})
	return Tex.mat("bark", Color(0.82, 0.68, 0.45), true, 0.9)

static func _box(parent: Node3D, size: Vector3, pos: Vector3, rx: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Models.box(size)
	mi.material_override = m
	mi.position = pos
	mi.rotation.x = rx
	parent.add_child(mi)
	return mi

## Модель детали; ghost — материал «призрака» (тогда без мелких деталей)
static func model(piece: String, tier: String, ghost: Material = null, locked: bool = false) -> Node3D:
	var g := Node3D.new()
	g.name = "Model"
	var m: Material = ghost if ghost != null else tier_mat(tier)
	var tm: Material = ghost if ghost != null else trim_mat(tier)
	match piece:
		"stairs":
			_box(g, Vector3(2.9, 1.5, 1.1), Vector3(0, 0.75, -0.9), 0.0, m)
			_box(g, Vector3(1.4, 1.5, 1.8), Vector3(0.75, 0.75, 0.55), 0.0, m)
			var rise := 1.5 / float(STEPS)
			var run := 1.8 / float(STEPS)
			for i in STEPS:
				var hh := (i + 1) * rise
				_box(g, Vector3(1.4, hh, run), Vector3(-0.75, hh / 2.0, 1.45 - (i + 0.5) * run), 0.0, tm if i % 2 == 0 else m)
				_box(g, Vector3(1.4, hh, run), Vector3(0.75, 1.5 + hh / 2.0, -0.35 + (i + 0.5) * run), 0.0, tm if i % 2 == 0 else m)
		"door":
			var dm: Material = ghost if ghost != null else Tex.mat("planks", Color(0.62, 0.45, 0.3), true, 0.7)
			_box(g, Vector3(1.16, 2.16, 0.08), Vector3(0.58, 1.1, 0), 0.0, dm)
			if ghost == null:
				var dark := Tex.mat("bark", Color(0.42, 0.3, 0.2), true, 0.9)
				for y in [0.35, 1.1, 1.85]:
					_box(g, Vector3(1.1, 0.12, 0.11), Vector3(0.58, y, 0), 0.0, dark)
				var metal := Tex.color_mat(Color(0.2, 0.2, 0.21), {"metallic": 0.6, "roughness": 0.4})
				for s in [-1.0, 1.0]:
					_box(g, Vector3(0.05, 0.05, 0.16), Vector3(1.02, 1.05, 0), 0.0, metal)
					_box(g, Vector3(0.14, 0.03, 0.03), Vector3(1.02, 1.05, s * 0.08), 0.0, metal)
				for y in [0.3, 1.9]:
					_box(g, Vector3(0.25, 0.06, 0.1), Vector3(0.12, y, 0), 0.0, metal)
				if locked:
					var brass := Tex.color_mat(Color(0.85, 0.66, 0.3), {"metallic": 0.85, "roughness": 0.3})
					_box(g, Vector3(0.1, 0.13, 0.13), Vector3(1.0, 0.95, 0), 0.0, brass)
		"spikes":
			_spikes_model(g, ghost)
		_:
			for bx in boxes(piece):
				_box(g, bx[1], bx[0], float(bx[2]), m)
	if ghost == null:
		_trim(g, piece, tm)
	return g

static func _cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, rot: Vector3, m: Material, seg: int = 7) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Models.cyl(rt, rb, h, seg)
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## Колючки на земле: рама из двух брёвен вдоль X и трёх поперечин, от брёвен веером наружу
## торчат два ряда заострённых кольев (вперёд и назад), между ними — короткие колья торчком
static func _spikes_model(g: Node3D, ghost: Material) -> void:
	var bark: Material = ghost if ghost != null else Tex.mat("bark", Color(0.72, 0.56, 0.4), true, 0.8)
	var stake: Material = ghost if ghost != null else Tex.mat("bark", Color(0.95, 0.8, 0.6), true, 1.2)
	var tip: Material = ghost if ghost != null else Tex.color_mat(Color(1.0, 0.92, 0.74), {"roughness": 0.85})
	for z in [-0.42, 0.42]:
		_cyl(g, 0.085, 0.085, 3.0, Vector3(0, 0.085, z), Vector3(0, 0, PI / 2.0), bark, 8)
	for x in [-1.32, 0.0, 1.32]:
		_cyl(g, 0.07, 0.07, 1.25, Vector3(x, 0.2, 0), Vector3(PI / 2.0, 0, 0), bark, 7)
	for side in [-1.0, 1.0]:
		for i in 7:
			var x := -1.32 + i * 0.44
			var wob := sin(i * 2.3 + side) * 0.08
			var el := 0.95 + cos(i * 1.7) * 0.08       # подъём кола над землёй
			var ln := 0.95 + sin(i * 3.1 + side) * 0.08
			var d := Vector3(wob, sin(el), side * cos(el)).normalized()
			var root := Vector3(x, 0.12, side * 0.42)
			var mi := _cyl(g, 0.012, 0.06, ln, root + d * (ln * 0.5), Vector3.ZERO, stake, 6)
			mi.basis = _dir_basis(d)
			if ghost == null:
				var t := _cyl(g, 0.004, 0.028, 0.24, root + d * (ln - 0.1), Vector3.ZERO, tip, 6)
				t.basis = mi.basis
	for i in 6:
		var x2 := -1.1 + i * 0.44
		var d2 := Vector3(sin(i * 1.9) * 0.15, 1.0, cos(i * 2.7) * 0.15).normalized()
		var r2 := Vector3(x2, 0.15, 0)
		var m2 := _cyl(g, 0.01, 0.05, 0.62, r2 + d2 * 0.31, Vector3.ZERO, stake, 6)
		m2.basis = _dir_basis(d2)
		if ghost == null:
			var t2 := _cyl(g, 0.004, 0.024, 0.2, r2 + d2 * 0.54, Vector3.ZERO, tip, 6)
			t2.basis = m2.basis
	if ghost == null:
		var rope := Tex.color_mat(Color(0.78, 0.66, 0.46), {"roughness": 1.0})
		for x in [-1.32, 0.0, 1.32]:
			for z in [-0.42, 0.42]:
				_box(g, Vector3(0.2, 0.2, 0.2), Vector3(x, 0.13, z), 0.0, rope)

## Поворот цилиндра (ось Y) вдоль направления d: сперва наклон вперёд, потом рыскание
static func _dir_basis(d: Vector3) -> Basis:
	return Basis(Vector3.UP, atan2(d.x, d.z)) * Basis(Vector3.RIGHT, PI / 2.0 - asin(clampf(d.y, -1.0, 1.0)))

## Окантовка: столбы по краям стен, рамы проёмов, бортик фундамента
static func _trim(g: Node3D, piece: String, tm: Material) -> void:
	if is_edge(piece):
		for s in [-1.0, 1.0]:
			_box(g, Vector3(0.14, H, WT + 0.06), Vector3(s * 1.5, H / 2.0, 0), 0.0, tm)
		_box(g, Vector3(WW - 0.3, 0.12, WT + 0.04), Vector3(0, H - 0.06, 0), 0.0, tm)
	if piece == "doorway":
		for s in [-1.0, 1.0]:
			_box(g, Vector3(0.08, 2.2, WT + 0.05), Vector3(s * 0.64, 1.1, 0), 0.0, tm)
		_box(g, Vector3(1.36, 0.08, WT + 0.05), Vector3(0, 2.24, 0), 0.0, tm)
	elif piece == "window":
		for s in [-1.0, 1.0]:
			_box(g, Vector3(0.08, 1.16, WT + 0.05), Vector3(s * 0.64, 1.5, 0), 0.0, tm)
			_box(g, Vector3(1.36, 0.08, WT + 0.05), Vector3(0, 1.5 + s * 0.54, 0), 0.0, tm)
		for x in [-0.2, 0.2]:
			_box(g, Vector3(0.04, 1.0, 0.04), Vector3(x, 1.5, 0), 0.0, tm)
	elif piece == "foundation":
		_box(g, Vector3(CELL + 0.06, 0.16, CELL + 0.06), Vector3(0, -0.1, 0), 0.0, tm)
	elif piece == "floor":
		_box(g, Vector3(CELL + 0.04, 0.08, CELL + 0.04), Vector3(0, -0.14, 0), 0.0, tm)

# ---------------- создание и изменение ----------------
## Создать деталь по данным (pos, rot, piece, tier, hp, nid, owner, lock, open)
static func spawn(g, d: Dictionary) -> Dictionary:
	var piece := String(d["piece"])
	var tier := String(d.get("tier", "twig"))
	var base: Vector3 = d["pos"]
	if piece == "spikes":
		tier = "wood"
		if d.get("old_wall", false):
			# колючки из сохранений 0.10 висели на стене кольями наружу — переносим их на землю перед стеной
			var rr := float(d.get("rot", 0.0))
			base = base + Basis(Vector3.UP, rr) * Vector3(0, 0, 1.05)
			if g.world != null:
				base.y = float(g.world.h(base.x, base.z))
	var b := {"type": "door" if piece == "door" else "build", "piece": piece, "tier": tier, "base": base, "rot": float(d.get("rot", 0.0)),
		"hp": float(d.get("hp", max_hp(piece, tier))), "owner": String(d.get("owner", "")), "lock": String(d.get("lock", "")),
		"open": bool(d.get("open", false)), "name": String(PIECES[piece]["name"])}
	var nid := int(d.get("nid", -1))
	b["nid"] = nid if nid >= 0 else g.new_nid()
	if nid >= int(g.next_nid):
		g.next_nid = nid
	var body := StaticBody3D.new()
	body.collision_layer = SPIKE_LAYER if piece == "spikes" else 1
	body.collision_mask = 0
	for bx in boxes(piece):
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = bx[1]
		cs.shape = sh
		cs.position = bx[0]
		cs.rotation.x = float(bx[2])
		body.add_child(cs)
	body.set_meta("build", b)
	b["node"] = body
	g.game3d.add_child(body)
	place_node(b)
	rebuild_mesh(b)
	if piece == "door":
		b["pos"] = base + Vector3(0, 1.1, 0)
		g.world.interactables.append(b)
	g.builds.append(b)
	return b

static func place_node(b: Dictionary) -> void:
	var body: Node3D = b["node"]
	var rot := float(b["rot"])
	body.position = origin(String(b["piece"]), b["base"], rot)
	body.rotation = Vector3(0, rot + (PI / 2.0 if bool(b["open"]) else 0.0), 0)

static func rebuild_mesh(b: Dictionary) -> void:
	var body: Node3D = b["node"]
	var old := body.get_node_or_null("Model")
	if old != null:
		body.remove_child(old)
		old.queue_free()
	var m := model(String(b["piece"]), String(b["tier"]), null, String(b["lock"]) != "")
	body.add_child(m)

## Путь NPC по П-образной лестнице постройки (как сходни монументов в World.climbs)
static func stair_link(b: Dictionary) -> Dictionary:
	var key := "%s|%s" % [b["base"], b["rot"]]
	if String(b.get("_lk", "")) == key:
		return b["_link"]
	var t := Transform3D(Basis(Vector3.UP, float(b["rot"])), b["base"])
	var path: Array = []
	for q: Vector3 in [Vector3(-0.75, 0.0, 1.25), Vector3(-0.75, 1.5, -0.5), Vector3(0.75, 1.5, -0.6), Vector3(0.75, H, 1.45), Vector3(0.75, H, 2.1)]:
		path.append(t * q)
	var L := {"kind": "stair", "path": path, "bot": path[0], "top": path[path.size() - 1], "r": 5.0, "build": true}
	b["_lk"] = key
	b["_link"] = L
	return L

static func remove(g, b: Dictionary) -> void:
	if b.has("node") and is_instance_valid(b["node"]):
		(b["node"] as Node).queue_free()
	g.builds.erase(b)
	if String(b["piece"]) == "door":
		g.world.interactables.erase(b)
	b["removed"] = true

## Применить состояние детали от хозяина (клиент)
static func apply_data(g, b: Dictionary, d: Dictionary) -> void:
	var mesh := String(d["tier"]) != String(b["tier"]) or String(d["lock"]) != String(b["lock"])
	b["tier"] = String(d["tier"])
	b["hp"] = float(d["hp"])
	b["lock"] = String(d["lock"])
	b["owner"] = String(d["owner"])
	b["open"] = bool(d["open"])
	b["rot"] = float(d["rot"])
	place_node(b)
	if mesh:
		rebuild_mesh(b)

# ---------------- опора ----------------
static func _edges(b: Dictionary) -> Array:
	var r := float(b["rot"])
	var B := Basis(Vector3.UP, r)
	var P: Vector3 = b["base"]
	return [[P + B * Vector3(0, 0, -1.5), r], [P + B * Vector3(0, 0, 1.5), r], [P + B * Vector3(1.5, 0, 0), r + PI / 2.0], [P + B * Vector3(-1.5, 0, 0), r + PI / 2.0]]

static func _neighbours(b: Dictionary) -> Array:
	var r := float(b["rot"])
	var B := Basis(Vector3.UP, r)
	var P: Vector3 = b["base"]
	return [[P + B * Vector3(CELL, 0, 0), r], [P + B * Vector3(-CELL, 0, 0), r], [P + B * Vector3(0, 0, CELL), r], [P + B * Vector3(0, 0, -CELL), r]]

## Клетки по обе стороны от стены на высоте dy от её низа
static func _cells_of_edge(w: Dictionary, dy: float) -> Array:
	var r := float(w["rot"])
	var B := Basis(Vector3.UP, r)
	var Q: Vector3 = (w["base"] as Vector3) + Vector3(0, dy, 0)
	return [[Q + B * Vector3(0, 0, 1.5), r], [Q + B * Vector3(0, 0, -1.5), r]]

static func _has_point(list: Array, p: Vector3) -> bool:
	for s in list:
		if (s[0] as Vector3).distance_to(p) < 0.4:
			return true
	return false

## На чём держится деталь (pool — где искать)
static func supporters(piece: String, pos: Vector3, pool: Array) -> Array:
	var out: Array = []
	for o in pool:
		var op := String(o["piece"])
		var q: Vector3 = o["base"]
		match piece:
			"floor":
				if is_edge(op) and _has_point(_cells_of_edge(o, H), pos):
					out.append(o)
				elif op == "floor" and absf(q.y - pos.y) < 0.3 and _has_point(_neighbours(o), pos):
					out.append(o)
			"wall", "doorway", "window":
				if is_cell(op) and absf(q.y - pos.y) < 0.3 and _has_point(_edges(o), pos):
					out.append(o)
				elif is_edge(op) and (q + Vector3(0, H, 0)).distance_to(pos) < 0.4:
					out.append(o)
			"stairs":
				if is_cell(op) and q.distance_to(pos) < 0.4:
					out.append(o)
			"door":
				if op == "doorway" and q.distance_to(pos) < 0.4:
					out.append(o)
			"spikes":
				# на земле опора не нужна; на фундаменте или перекрытии — держатся на нём
				if is_cell(op) and absf(q.y - pos.y) < 0.3 and Vector2(q.x - pos.x, q.z - pos.z).length() < 2.2:
					out.append(o)
	return out

## Детали, потерявшие опору после сноса (держатся только через цепочку до фундамента)
static func unsupported(g) -> Array:
	var ok := {}
	for b in g.builds:
		if String(b["piece"]) == "foundation":
			ok[int(b["nid"])] = true
	var changed := true
	while changed:
		changed = false
		for b in g.builds:
			var id := int(b["nid"])
			if ok.has(id):
				continue
			if String(b["piece"]) == "spikes" and _on_ground(g, b["base"]):
				ok[id] = true
				changed = true
				continue
			for s in supporters(String(b["piece"]), b["base"], near(g, b["base"], 4.5)):
				if ok.has(int(s["nid"])):
					ok[id] = true
					changed = true
					break
	var out: Array = []
	for b in g.builds:
		if not ok.has(int(b["nid"])):
			out.append(b)
	return out

# ---------------- установка ----------------
## Точки, куда может встать деталь piece рядом с деталью b: [позиция, поворот]
static func _sockets(piece: String, b: Dictionary, yaw: float, eye: Vector3) -> Array:
	var bp := String(b["piece"])
	match piece:
		"foundation":
			if bp == "foundation":
				return _neighbours(b)
		"floor":
			if is_edge(bp):
				return _cells_of_edge(b, H)
			if bp == "floor":
				return _neighbours(b)
		"wall", "doorway", "window":
			if is_cell(bp):
				return _edges(b)
			if is_edge(bp):
				return [[(b["base"] as Vector3) + Vector3(0, H, 0), float(b["rot"])]]
		"stairs":
			if is_cell(bp):
				var r := float(b["rot"])
				var k := roundf(wrapf(yaw - r, -PI, PI) / (PI / 2.0))
				return [[b["base"], r + k * PI / 2.0]]
		"door":
			if bp == "doorway":
				var dr := float(b["rot"])
				var to := eye - (b["base"] as Vector3)
				return [[b["base"], dr if to.dot(Vector3(sin(dr), 0, cos(dr))) >= 0.0 else dr + PI]]
	return []

static func _socket_dist(piece: String, pos: Vector3, aim: Vector3) -> float:
	if is_edge(piece):
		return aim.distance_to(Vector3(pos.x, clampf(aim.y, pos.y, pos.y + H), pos.z))
	if piece == "door":
		return aim.distance_to(pos + Vector3(0, 1.1, 0))
	return aim.distance_to(pos)

static func _snap_lim(piece: String) -> float:
	if is_cell(piece):
		return 2.4
	if piece == "stairs":
		return 2.2
	return 1.7

## Куда встанет деталь, если игрок смотрит из eye в направлении fwd. {ok, pos, rot, why}
static func find_placement(g, piece: String, eye: Vector3, fwd: Vector3, yaw: float, prot: float) -> Dictionary:
	var r: Dictionary = g._ray(eye, eye + fwd * 6.0, 1)
	var aim: Vector3 = r["position"] if not r.is_empty() else eye + fwd * 4.0
	if piece == "spikes":
		return _place_spikes(g, r, aim, yaw + prot)
	var best: Array = []
	var bd := _snap_lim(piece)
	for b in near(g, aim, 9.0):
		for s in _sockets(piece, b, yaw, eye):
			var d := _socket_dist(piece, s[0], aim)
			if d < bd:
				bd = d
				best = s
	var pos := aim
	var rot := yaw + prot
	if not best.is_empty():
		pos = best[0]
		rot = float(best[1])
		if piece == "stairs":
			rot += prot
	elif piece == "foundation":
		if r.is_empty() or (r["collider"] is Node and (r["collider"] as Node).has_meta("build")):
			return {"ok": false, "pos": aim, "rot": rot, "why": "Наведите на землю"}
		pos.y = _ground_top(g, aim, rot)
	else:
		var need := "Нужен дверной проём" if piece == "door" else ("Нужен фундамент или перекрытие" if piece == "stairs" else "Нужен фундамент рядом")
		return {"ok": false, "pos": aim, "rot": rot, "why": need}
	var why := check(g, piece, pos, rot, true)
	return {"ok": why == "", "pos": pos, "rot": wrapf(rot, -PI, PI), "why": why}

## Колючки ставятся на землю (или на пол дома) перед игроком, длинной стороной поперёк взгляда
static func _place_spikes(g, r: Dictionary, aim: Vector3, rot: float) -> Dictionary:
	var fail := {"ok": false, "pos": aim, "rot": wrapf(rot, -PI, PI), "why": "Наведите на землю"}
	if r.is_empty() or (r["normal"] as Vector3).y < 0.55:
		return fail
	var pos := aim
	var col = r["collider"]
	if col is Node and (col as Node).has_meta("build"):
		var cb: Dictionary = (col as Node).get_meta("build")
		if not is_cell(String(cb["piece"])):
			fail["why"] = "Колючки ставятся на землю или на пол"
			return fail
		pos.y = (cb["base"] as Vector3).y
	elif absf(aim.y - float(g.world.h(aim.x, aim.z))) > 0.45:
		return fail
	else:
		pos.y = float(g.world.h(aim.x, aim.z))
	var why := check(g, "spikes", pos, rot, true)
	return {"ok": why == "", "pos": pos, "rot": wrapf(rot, -PI, PI), "why": why}

## Стоят ли колючки прямо на земле (не на постройке)
static func _on_ground(g, pos: Vector3) -> bool:
	# на землю колючки встают ровно по высоте рельефа, а верх фундамента всегда выше хотя бы на 0,15 м
	return g.world != null and absf(pos.y - float(g.world.h(pos.x, pos.z))) < 0.08

## Почему нельзя поставить колючки на землю здесь (пусто — можно)
static func _spikes_err(g, pos: Vector3, rot: float) -> String:
	var B := Basis(Vector3.UP, rot)
	var hmin := INF
	var hmax := -INF
	for o in [Vector3.ZERO, Vector3(1.4, 0, 0), Vector3(-1.4, 0, 0), Vector3(0, 0, 0.8), Vector3(0, 0, -0.8)]:
		var q: Vector3 = pos + B * o
		var hh: float = g.world.h(q.x, q.z)
		hmin = minf(hmin, hh)
		hmax = maxf(hmax, hh)
	if hmin < -0.4:
		return "В воде колючки не поставить"
	if hmax - hmin > 1.1:
		return "Слишком круто"
	if not (g.world.near_monument(pos.x, pos.z, 6.0) as Dictionary).is_empty():
		return "У монумента строить нельзя"
	return ""

static func _samples(pos: Vector3, rot: float) -> Array:
	var B := Basis(Vector3.UP, rot)
	var out: Array = []
	for o in [Vector3.ZERO, Vector3(1.4, 0, 1.4), Vector3(-1.4, 0, 1.4), Vector3(1.4, 0, -1.4), Vector3(-1.4, 0, -1.4),
			Vector3(1.4, 0, 0), Vector3(-1.4, 0, 0), Vector3(0, 0, 1.4), Vector3(0, 0, -1.4)]:
		out.append(pos + B * o)
	return out

static func _ground_top(g, pos: Vector3, rot: float) -> float:
	var hmax := -INF
	for p in _samples(pos, rot):
		hmax = maxf(hmax, float(g.world.h(p.x, p.z)))
	return hmax + 0.15

static func _terrain_err(g, pos: Vector3, rot: float) -> String:
	var hmin := INF
	var hmax := -INF
	for p in _samples(pos, rot):
		var h: float = g.world.h(p.x, p.z)
		hmin = minf(hmin, h)
		hmax = maxf(hmax, h)
	if hmax < -0.9:
		return "В воде строить нельзя"
	if hmax > pos.y + 0.6:
		return "Мешает склон"
	if pos.y - hmin > FD - 0.2:
		return "Слишком высоко над землёй"
	if not (g.world.near_monument(pos.x, pos.z, 6.0) as Dictionary).is_empty():
		return "У монумента строить нельзя"
	return ""

## Пусто, если деталь можно поставить; иначе — причина. local — проверять ещё и людей/ящики рядом
static func check(g, piece: String, pos: Vector3, rot: float, local: bool) -> String:
	var pool := near(g, pos, 6.0)
	for b in pool:
		var bp := String(b["piece"])
		var q: Vector3 = b["base"]
		var dq := q.distance_to(pos)
		if piece == "door":
			if bp == "door" and dq < 0.4:
				return "Дверь уже стоит"
		elif piece == "spikes":
			if bp == "spikes" and Vector2(q.x - pos.x, q.z - pos.z).length() < 1.5 and absf(q.y - pos.y) < 1.0:
				return "Здесь уже стоят колючки"
		elif is_cell(piece):
			if is_cell(bp) and absf(q.y - pos.y) < 1.0 and Vector2(q.x - pos.x, q.z - pos.z).length() < 2.6:
				return "Место занято"
			if piece == "floor" and bp == "stairs" and q.distance_to(pos - Vector3(0, H, 0)) < 0.4:
				return "Над лестницей перекрытие не ставится"
		elif is_edge(piece):
			if is_edge(bp) and dq < 0.4:
				return "Здесь уже есть стена"
		elif piece == "stairs":
			if bp == "stairs" and dq < 0.4:
				return "Здесь уже есть лестница"
			if bp == "floor" and q.distance_to(pos + Vector3(0, H, 0)) < 0.4:
				return "Мешает перекрытие сверху"
	if piece == "foundation":
		var te := _terrain_err(g, pos, rot)
		if te != "":
			return te
	elif piece == "spikes":
		if _on_ground(g, pos):
			var se := _spikes_err(g, pos, rot)
			if se != "":
				return se
		elif supporters(piece, pos, pool).is_empty():
			return "Нет опоры"
	elif supporters(piece, pos, pool).is_empty():
		return "Нет опоры"
	if local and (not is_item_piece(piece) or piece == "spikes"):
		var be := _blocker(g, piece, pos, rot)
		if be != "":
			return "Мешает " + be
	return ""

## Кто стоит на месте будущей детали
static func _blocker(g, piece: String, pos: Vector3, rot: float) -> String:
	var inv := Transform3D(Basis(Vector3.UP, rot), origin(piece, pos, rot)).affine_inverse()
	var bx: Array = boxes(piece)
	if piece == "stairs":
		bx = [[Vector3(0, 1.5, 0), Vector3(CELL, H, CELL), 0.0]]
	var pts: Array = []
	if g.player != null:
		pts.append([g.player.position + Vector3(0, 0.9, 0), Vector3(0.35, 0.9, 0.35), "игрок"])
	for a in g.actors + g.net.puppet_list():
		if is_instance_valid(a) and a.alive and not a.removed:
			pts.append([a.position + Vector3(0, 0.9, 0), Vector3(0.35, 0.9, 0.35), "кто-то рядом"])
	for d in g.deploys:
		pts.append([(d["base"] as Vector3) + Vector3(0, 0.35, 0), Vector3(0.35, 0.35, 0.35), String(d["name"]).to_lower()])
	for e in pts:
		var lp: Vector3 = inv * (e[0] as Vector3)
		var m: Vector3 = e[1]
		for b in bx:
			var c: Vector3 = b[0]
			var s: Vector3 = (b[1] as Vector3) / 2.0
			if absf(lp.x - c.x) < s.x + m.x and absf(lp.y - c.y) < s.y + m.y and absf(lp.z - c.z) < s.z + m.z:
				return String(e[2])
	return ""

## Мешает ли деталь дома поставить ящик/печь/спальник (для Main.deploy_space_free):
## честное пересечение повёрнутого прямоугольника предмета с коробками стен, проёмов, лестниц и колышков.
## Пол и фундамент не мешают — на них ставят
static func blocks_deploy(g, pos: Vector3, rot: float, half: Vector2, height: float) -> bool:
	var y0 := pos.y + 0.05
	var y1 := pos.y + height
	for b in near(g, pos, 5.5):
		var piece := String(b["piece"])
		if is_cell(piece) or b.get("removed", false):
			continue
		var node = b.get("node")
		if node == null or not is_instance_valid(node):
			continue
		var org: Vector3 = (node as Node3D).position
		var br: float = (node as Node3D).rotation.y
		for bx in boxes(piece):
			var c: Vector3 = Basis(Vector3.UP, br) * (bx[0] as Vector3)
			var hs: Vector3 = (bx[1] as Vector3) / 2.0
			var t := float(bx[2])
			var hy := absf(cos(t)) * hs.y + absf(sin(t)) * hs.z
			var hz := absf(sin(t)) * hs.y + absf(cos(t)) * hs.z
			var cy := org.y + c.y
			if cy + hy - 0.02 <= y0 or cy - hy + 0.02 >= y1:
				continue
			if Deploy.rects_overlap(Vector2(pos.x, pos.z), half, rot, Vector2(org.x + c.x, org.z + c.z), Vector2(hs.x - 0.02, hz - 0.02), br):
				return true
	return false

## Пол или фундамент под точкой p (по вертикали не дальше tol от его верха); {} — нет
static func cell_at(g, p: Vector3, tol: float) -> Dictionary:
	var best: Dictionary = {}
	var bd := tol
	for b in near(g, p, 3.0):
		if not is_cell(String(b["piece"])) or b.get("removed", false):
			continue
		var base: Vector3 = b["base"]
		var l: Vector3 = Basis(Vector3.UP, float(b["rot"])).inverse() * (p - base)
		if absf(l.x) > CELL / 2.0 + 0.03 or absf(l.z) > CELL / 2.0 + 0.03:
			continue
		if absf(l.y) < bd:
			bd = absf(l.y)
			best = b
	return best

# ---------------- игрок: призрак, установка, подсказки ----------------
## Какая деталь ставится предметом в руках
static func piece_for(p) -> String:
	var hid := String(p.held_id)
	if hid == "building_plan":
		return String(p.build_piece)
	return String(ITEM_PIECES.get(hid, ""))

## Обновить «призрак» детали перед игроком (каждый кадр)
static func update_ghost(p, show: bool) -> void:
	var piece := piece_for(p) if show else ""
	if piece == "":
		if p.bghost != null:
			p.bghost.queue_free()
			p.bghost = null
			p.bghost_kind = ""
		p.bplace = {}
		return
	var res := find_placement(p.game, piece, p.eye_pos(), p.forward(), p.yaw, p.place_rot)
	p.bplace = res
	p.bplace["piece"] = piece
	var key := piece + ("1" if bool(res["ok"]) else "0")
	if p.bghost == null or p.bghost_kind != key:
		if p.bghost != null:
			p.bghost.queue_free()
		p.bghost = model(piece, "twig", Deploy.ghost_mat(bool(res["ok"])))
		p.bghost_kind = key
		for mi in p.bghost.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.game.game3d.add_child(p.bghost)
	var rot := float(res["rot"])
	p.bghost.position = origin(piece, res["pos"], rot)
	p.bghost.rotation = Vector3(0, rot, 0)

## ЛКМ с планом строительства или дверью
static func try_place(p) -> void:
	var g = p.game
	var res: Dictionary = p.bplace
	if res.is_empty():
		return
	var piece := String(res.get("piece", ""))
	if not bool(res["ok"]):
		g.hud.message(String(res["why"]), "warn")
		return
	var c: Dictionary = {} if is_item_piece(piece) else cost(piece, "twig")
	if not can_pay(p, c):
		g.hud.message("Не хватает: %s" % cost_text(c), "warn")
		return
	pay(p, c)
	if is_item_piece(piece):
		p.s_take_held()
	g.place_build(piece, res["pos"], float(res["rot"]))

## Деталь, на которую смотрит игрок (до 4 м)
static func look_target(g) -> Dictionary:
	var eye: Vector3 = g.player.eye_pos()
	var r: Dictionary = g._ray(eye, eye + g.player.forward() * 4.0, 1 | SPIKE_LAYER)
	if r.is_empty():
		return {}
	var col = r["collider"]
	if col is Node and (col as Node).has_meta("build"):
		var b: Dictionary = (col as Node).get_meta("build")
		if not b.get("removed", false):
			return b
	return {}

## Текст подсказки над поясом
static func hint(p) -> String:
	var g = p.game
	var hid := String(p.held_id)
	if hid == "building_plan":
		var piece := String(p.build_piece)
		var t := "%s · %s" % [PIECES[piece]["name"], cost_text(cost(piece, "twig"))]
		if not p.bplace.is_empty() and not bool(p.bplace["ok"]):
			t += "\n" + String(p.bplace["why"])
		return t + "\n[ЛКМ] поставить   [ПКМ] выбрать деталь   [R] повернуть"
	if hid == "door_wood":
		var t2 := "Деревянная дверь — наведите на дверной проём"
		if not p.bplace.is_empty() and not bool(p.bplace["ok"]):
			t2 += "\n" + String(p.bplace["why"])
		return t2 + "\n[ЛКМ] поставить"
	if hid == "wall_spikes":
		var t3 := "Колючки — наведите на землю перед собой"
		if not p.bplace.is_empty() and not bool(p.bplace["ok"]):
			t3 += "\n" + String(p.bplace["why"])
		return t3 + "\n[ЛКМ] поставить   [R] повернуть"
	if hid == "lock":
		var d := look_target(g)
		if not d.is_empty() and String(d["piece"]) == "door":
			return "[ЛКМ] повесить замок — открывать сможете только вы" if String(d["lock"]) == "" else "На двери уже есть замок"
		return "Замок — наведите на дверь"
	if String(p.weapon) == "hammer":
		var b := look_target(g)
		if b.is_empty():
			return "Киянка — наведите на постройку"
		var tn := "" if not has_tier(String(b["piece"])) else " · " + tier_name(String(b["tier"]))
		return "%s%s · %d/%d\n[ЛКМ] ремонт   [ПКМ] улучшить, повернуть, снести" % [piece_name(b), tn, int(ceil(float(b["hp"]))), int(max_hp(String(b["piece"]), String(b["tier"])))]
	return ""

## ЛКМ с замком в руке
static func try_lock(p) -> void:
	var g = p.game
	var d := look_target(g)
	if d.is_empty() or String(d["piece"]) != "door":
		g.hud.message("Наведите замок на дверь", "warn")
		return
	if String(d["lock"]) != "":
		g.hud.message("На двери уже есть замок", "warn")
		return
	p.s_take_held()
	g.build_op(d, "lock", String(g.net.my_name))

## Стоимость ремонта amount единиц прочности
static func repair_cost(b: Dictionary, amount: float) -> Dictionary:
	var piece := String(b["piece"])
	var full: Dictionary = DOOR_REPAIR if piece == "door" else (SPIKES_REPAIR if piece == "spikes" else cost(piece, String(b["tier"])))
	var out := {}
	for id in full:
		out[id] = maxi(1, int(ceil(float(full[id]) * 0.5 * amount / max_hp(piece, String(b["tier"])))))
	return out

## Удар по детали: киянкой — ремонт, остальным — урон
static func melee_hit(g, b: Dictionary, def: Dictionary, weapon: String, point: Vector3) -> void:
	var p = g.player
	var piece := String(b["piece"])
	var tier := String(b["tier"])
	if weapon == "hammer":
		var mx := max_hp(piece, tier)
		var hp := float(b["hp"])
		if hp >= mx - 0.5:
			g.fx.impact(point, Color(0.9, 0.9, 0.85), 4)
			g.sfx.play("hit_stone" if is_stone_like(b) else "hit_wood", 0.35)
			g.hud.message("%s цела" % piece_name(b), "info")
			return
		var amount := minf(mx * 0.2, mx - hp)
		var c := repair_cost(b, amount)
		if not can_pay(p, c):
			g.hud.message("Для ремонта нужно: %s" % cost_text(c), "warn")
			return
		pay(p, c)
		g.fx.impact(point, Color(1.0, 0.9, 0.6), 8)
		g.sfx.play("repair", 0.8)
		p.vm.hit_kick(0.7)
		g.build_op(b, "repair", amount)
		return
	var sk := side_k(g, b, p.position)
	var dmg := float(def["damage"]) * armor_of(b) * sk
	if sk > 1.0 and not bool(b.get("_soft_told", false)):
		b["_soft_told"] = true
		g.hud.message("Изнутри стена разбирается быстро — это её слабая сторона", "info")
	g.fx.impact(point, _hit_color(b), 8)
	g.sfx.play("hit_stone" if is_stone_like(b) else "hit_wood", 0.7)
	p.vm.hit_kick(0.8)
	g.build_op(b, "damage", dmg)

static func _hit_color(b: Dictionary) -> Color:
	match String(b["tier"]):
		"stone":
			return Color(0.7, 0.7, 0.68)
		"metal":
			return Color(1.0, 0.85, 0.5)
	return Color(0.7, 0.55, 0.32)

# ---------------- действия (выполняет хозяин или одиночная игра) ----------------
## op: upgrade / repair / rotate / demolish / toggle / lock / damage. who — имя игрока. Возвращает ошибку или ""
static func apply_op(g, b: Dictionary, op: String, arg: Variant, who: String) -> String:
	if b.get("removed", false):
		return "Постройки уже нет"
	var piece := String(b["piece"])
	match op:
		"upgrade":
			var t := String(arg)
			if not TIER.has(t) or not has_tier(piece):
				return "Нельзя улучшить"
			if TIERS.find(t) <= TIERS.find(String(b["tier"])):
				return "Уже улучшено"
			b["tier"] = t
			b["hp"] = max_hp(piece, t)
			rebuild_mesh(b)
			g.sound_at("craft", b["base"], 0.05)
			g.fx_net("dirt", [(b["base"] as Vector3) + Vector3(0, 1.0, 0), 6])
		"repair":
			b["hp"] = minf(max_hp(piece, String(b["tier"])), float(b["hp"]) + float(arg))
		"rotate":
			if piece == "stairs":
				var nr := float(b["rot"]) + PI / 2.0
				var blk := _blocker(g, piece, b["base"], nr) if who == String(g.net.my_name) else ""
				if blk != "" and blk != "игрок":
					return "Мешает " + blk
				b["rot"] = wrapf(nr, -PI, PI)
			elif piece == "door":
				b["rot"] = wrapf(float(b["rot"]) + PI, -PI, PI)
				b["open"] = false
			elif piece == "spikes":
				b["rot"] = wrapf(float(b["rot"]) + PI / 2.0, -PI, PI)
			else:
				return "Эту деталь нельзя повернуть"
			place_node(b)
		"demolish":
			if not g.net.can_use(String(b["owner"]), who):
				return "Сносить может только строитель (%s) или его команда" % String(b["owner"])
			destroy(g, b)
			return ""
		"toggle":
			if piece != "door":
				return ""
			if not g.net.can_use(String(b["lock"]), who):     # 0.27: замок пускает и команду хозяина
				g.sound_at("click", b["pos"], 0.08)
				return "Заперто (%s)" % String(b["lock"])
			b["open"] = not bool(b["open"])
			place_node(b)
			g.sound_at("door_open" if bool(b["open"]) else "door_close", b["pos"], 0.06)
		"lock":
			if piece != "door" or String(b["lock"]) != "":
				return "На двери уже есть замок"
			b["lock"] = String(arg)
			rebuild_mesh(b)
			g.sound_at("click", b["pos"], 0.06)
		"damage":
			b["hp"] = float(b["hp"]) - float(arg)
			b["hit_t"] = float(g.elapsed)      # шкаф строителя не чинит деталь, по которой только что били
			if float(b["hp"]) <= 0.0:
				destroy(g, b)
				return ""
		_:
			return "?"
	g.net.on_build_set(b)
	return ""

## Разрушить деталь и всё, что держалось только на ней
static func destroy(g, b: Dictionary) -> void:
	var gone: Array = [b]
	var c: Vector3 = (b["base"] as Vector3) + Vector3(0, 1.0 if not is_cell(String(b["piece"])) else -0.2, 0)
	remove(g, b)
	for o in unsupported(g):
		gone.append(o)
		remove(g, o)
	var nids: Array = []
	for o in gone:
		nids.append(int(o["nid"]))
	g.fx_net("dirt", [c, 14])
	g.sound_at("break_stone" if is_stone_like(b) else "break_wood", c, 0.05, 0.9)
	g.net.on_build_del(nids)

# ---------------- колючки: урон и замедление ----------------
static var _spike_t := 0.0

## Точка p (ноги) внутри кольев детали b: полоса 3,1 × 2 м на земле
static func in_spikes(b: Dictionary, p: Vector3) -> bool:
	var lp: Vector3 = Basis(Vector3.UP, float(b["rot"])).inverse() * (p - (b["base"] as Vector3))
	return absf(lp.x) < SPIKE_W and absf(lp.z) < SPIKE_D and lp.y > -0.7 and lp.y < 1.3

## Раз в SPIKE_TICK: ранит и замедляет своего игрока (у каждого клиента — свой), а у хозяина ещё
## мертвецов, зверей и людей. Колючки, о которые кто-то ранился, изнашиваются (только хозяин)
static func tick_spikes(g, dt: float) -> void:
	_spike_t += dt
	if _spike_t < SPIKE_TICK:
		return
	var step := minf(_spike_t, 1.0)
	_spike_t = 0.0
	var list: Array = []
	for b in g.builds:
		if String(b["piece"]) == "spikes" and not b.get("removed", false):
			list.append(b)
	if list.is_empty():
		return
	var host: bool = g.net.mode != "client" and not g.client_world
	var worn: Array = []
	var p = g.player
	if p != null and p.alive:
		for b in list:
			if in_spikes(b, p.position):
				p.slow_t = SPIKE_TICK + 0.15
				p.last_attacker = "колючки"
				p.damage(SPIKE_DPS_PLAYER * step, ((b["base"] as Vector3) - p.position).normalized())
				if not worn.has(b):
					worn.append(b)
				break
	if host:
		for a in g.actors:
			if not is_instance_valid(a) or not a.alive or a.removed or a is NetPlayer or String(a.kind) == "trader":
				continue
			for b in list:
				if (b["base"] as Vector3).distance_squared_to(a.position) > 10.0:
					continue
				if in_spikes(b, a.position):
					a.slow_t = SPIKE_TICK + 0.15
					a.take_damage(SPIKE_DPS * step, null, ((a.position - (b["base"] as Vector3)) * Vector3(1, 0, 1)).normalized())
					if not worn.has(b):
						worn.append(b)
					break
		for b in worn:
			apply_op(g, b, "damage", SPIKE_WEAR * step, "")
