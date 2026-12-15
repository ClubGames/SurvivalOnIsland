class_name Deploy
extends RefCounted
## Размещаемые постройки: ящик, печь, верстаки, спальник, кровать и шкаф строителя. Модели, коллизия, работа печи и шкафа.

const NAMES := {"box": "Деревянный ящик", "furnace": "Печь", "workbench1": "Верстак ур. 1", "workbench2": "Верстак ур. 2",
	"sleeping_bag": "Спальник", "bed": "Кровать", "campfire": "Костёр", "cupboard": "Шкаф строителя", "wall_lamp": "Настенный светильник", "crystal_lamp": "Хрустальный светильник", "mirror": "Зеркало",
	"raft": "Плот", "motor_boat": "Моторная лодка", "rain_barrel": "Бочка для дождя",
	"planter": "Грядка", "composter": "Компостер",
	"car": "Пикап", "motorbike": "Мотоцикл", "refinery": "Перегонный куб", "pumpjack": "Нефтекачалка"}
const SIZES := {"box": Vector3(1.0, 0.7, 0.65), "furnace": Vector3(1.1, 1.5, 1.1), "workbench1": Vector3(1.8, 1.0, 0.85), "workbench2": Vector3(1.8, 1.0, 0.85),
	"sleeping_bag": Vector3(1.9, 0.22, 0.85), "bed": Vector3(2.1, 0.62, 1.1), "campfire": Vector3(1.1, 0.35, 1.1),
	"cupboard": Vector3(0.95, 1.8, 0.55), "wall_lamp": Vector3(0.3, 0.5, 0.4), "crystal_lamp": Vector3(0.42, 0.5, 0.42), "mirror": Vector3(0.8, 1.7, 0.4),
	"raft": Vector3(2.0, 0.5, 3.0), "motor_boat": Vector3(1.7, 0.85, 4.4), "rain_barrel": Vector3(0.8, 1.0, 0.8),
	"planter": Vector3(1.9, 0.36, 1.9), "composter": Vector3(1.0, 0.95, 1.0),
	"car": Vector3(2.0, 1.6, 4.1), "motorbike": Vector3(0.8, 1.2, 2.1), "refinery": Vector3(1.4, 2.2, 1.1), "pumpjack": Vector3(1.2, 2.6, 3.2)}
## Спальные места: на них можно возродиться после смерти; число — перезарядка в секундах после возрождения
const SPAWN_COOL := {"sleeping_bag": 120.0, "bed": 60.0}

static func is_spawn(kind: String) -> bool:
	return SPAWN_COOL.has(kind)
const SLOTS := {"box": 18, "furnace": 6, "campfire": 4, "cupboard": 12, "wall_lamp": 1, "raft": 4, "motor_boat": 8, "rain_barrel": 4, "composter": 6,
	"car": 12, "motorbike": 2, "refinery": 6, "pumpjack": 6}

## Лодки (0.20): плот на вёслах и моторная лодка (мотор на ламповом масле или скипидаре).
## Спускаются на воду, начало координат — у ватерлинии, нос смотрит в −Z
const BOAT_HP := {"raft": 120.0, "motor_boat": 320.0}

static func is_boat(kind: String) -> bool:
	return BOAT_HP.has(kind)

## 0.28: машины (пикап, мотоцикл) — см. Vehicles. «На чём едут»: лодка или машина — общая часть (седок, бак, прочность)
static func is_vehicle(kind: String) -> bool:
	return Vehicles.is_vehicle(kind)

static func is_ride(kind: String) -> bool:
	return is_boat(kind) or Vehicles.is_vehicle(kind)

static func ride_hp(kind: String) -> float:
	return float(BOAT_HP[kind]) if is_boat(kind) else Vehicles.max_hp(kind)

## Шкаф строителя (0.15.2): пока в нём есть дерево, камень или металл, все детали дома в радиусе
## CUP_R понемногу чинятся сами — за счёт ресурса своего материала (как ремонт киянкой).
## Деталь, по которой били последние CUP_HIT_DELAY секунд, не чинится: шкаф не спасает от штурма,
## но после него сам латает дыры, пока хозяина нет дома.
const CUP_RES := ["wood", "stones", "metal_frag"]
const CUP_R := 25.0
const CUP_TICK := 2.0          # раз в столько секунд — порция ремонта
const CUP_FRAC := 0.025        # доля прочности детали за порцию (2,5% за 2 с ≈ полная починка за 80 с)
const CUP_PIECES := 3          # сколько деталей чинится за порцию (самые побитые)
const CUP_HIT_DELAY := 12.0

static func is_cupboard(kind: String) -> bool:
	return kind == "cupboard"

## Есть ли в шкафу хоть что-то для ремонта
static func cup_has_res(d: Dictionary) -> bool:
	for id in CUP_RES:
		if Inv.count(d["items"], id) > 0:
			return true
	return false

## Хозяин: порция ремонта от шкафа d. Возвращает число починенных деталей
static func tick_cupboard(game, d: Dictionary, dt: float) -> int:
	d["t"] = float(d.get("t", 0.0)) + dt
	if float(d["t"]) < CUP_TICK:
		return 0
	d["t"] = 0.0
	var items: Array = d["items"]
	var c: Vector3 = d["base"]
	var now: float = float(game.elapsed)
	var hurt: Array = []
	for b in game.builds:
		if b.get("removed", false):
			continue
		var q: Vector3 = b["base"]
		if Vector2(q.x - c.x, q.z - c.z).length() > CUP_R or absf(q.y - c.y) > 15.0:
			continue
		var mx := Building.max_hp(String(b["piece"]), String(b["tier"]))
		if float(b["hp"]) >= mx - 0.01:
			continue
		if now - float(b.get("hit_t", -999.0)) < CUP_HIT_DELAY:
			continue
		hurt.append([float(b["hp"]) / mx, b, mx])
	if hurt.is_empty():
		d["working"] = false
		return 0
	hurt.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	var n := 0
	for e in hurt:
		if n >= CUP_PIECES:
			break
		var b: Dictionary = e[1]
		var mx: float = e[2]
		var amount := minf(mx * CUP_FRAC, mx - float(b["hp"]))
		var cost := Building.repair_cost(b, amount)
		var ok := true
		for id in cost:
			if Inv.count(items, String(id)) < int(cost[id]):
				ok = false
		if not ok:
			continue
		for id in cost:
			Inv.remove(items, String(id), int(cost[id]))
		Building.apply_op(game, b, "repair", amount, "")
		n += 1
	d["working"] = n > 0
	return n

## Печь и костёр: горят на дровах (слот 0), печь плавит руду и жарит еду, костёр только жарит
static func is_fire(kind: String) -> bool:
	return kind == "furnace" or kind == "campfire" or kind == "refinery"

## Настенный светильник (0.18): висит на стене, горит на ламповом масле (один слот), светит, но не греет и не жарит
static func is_lamp(kind: String) -> bool:
	return kind == "wall_lamp"

## Всё, что зажигают: печь, костёр, светильник
static func burns(kind: String) -> bool:
	return is_fire(kind) or is_lamp(kind)

## Чем топится: светильник — ламповым маслом, остальное — дровами
static func fuel_of(kind: String) -> String:
	return "lamp_oil" if is_lamp(kind) else "wood"

const LAMP_BURN := 180.0       # секунд горения светильника на одну порцию масла

## Светильник: пока горит, раз в LAMP_BURN секунд берёт порцию масла; кончилось — гаснет. true — содержимое изменилось
static func tick_lamp(game, d: Dictionary, dt: float) -> bool:
	if not d.get("lit", false):
		return false
	d["t"] = float(d.get("t", 0.0)) - dt
	if float(d["t"]) > 0.0:
		return false
	if Inv.remove(d["items"], "lamp_oil", 1) < 1:
		set_lit(game, d, false)
		return true
	d["t"] = float(d["t"]) + LAMP_BURN
	return true
const FURNACE_TICK := 1.2      # секунд на одну порцию
const WOOD_PER_CHARCOAL := 1   # каждое сгоревшее полено даёт уголь

static var _ghost_ok: StandardMaterial3D
static var _ghost_bad: StandardMaterial3D

static func ghost_mat(ok: bool) -> StandardMaterial3D:
	if _ghost_ok == null:
		for i in 2:
			var m := StandardMaterial3D.new()
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.35, 1.0, 0.45, 0.38) if i == 0 else Color(1.0, 0.3, 0.25, 0.38)
			m.no_depth_test = false
			if i == 0:
				_ghost_ok = m
			else:
				_ghost_bad = m
	return _ghost_ok if ok else _ghost_bad

static func _mi(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return Models._mi(mesh, m, pos, rot, parent)

## Модель (основание в y = 0, лицевая сторона смотрит в +Z)
static func model(kind: String) -> Node3D:
	if kind == "planter":
		return Farm.planter_model()
	if kind == "composter":
		return Farm.composter_model()
	if Vehicles.is_vehicle(kind) or kind == "refinery" or kind == "pumpjack":
		return Vehicles.model(kind)
	var g := Node3D.new()
	var planks := Tex.mat("planks", Color(0.82, 0.66, 0.48), false, 1.5)
	var dark_wood := Tex.mat("planks", Color(0.55, 0.42, 0.3), false, 1.5)
	var metal := Tex.mat("metal", Color(0.62, 0.64, 0.66), false, 1.5, {"metallic": 0.6, "roughness": 0.45})
	var rust := Tex.mat("rust", Color.WHITE, false, 1.5, {"metallic": 0.3, "roughness": 0.7})
	match kind:
		"mirror":
			# 0.36: зеркало в полный рост на подставке — E открывает редактор персонажа
			var glass := Tex.color_mat(Color(0.86, 0.9, 0.93), {"roughness": 0.04, "metallic": 1.0})
			for s in [-1.0, 1.0]:
				_mi(Models.box(Vector3(0.06, 1.18, 0.06)), dark_wood, Vector3(s * 0.36, 0.59, 0), g)
				_mi(Models.box(Vector3(0.08, 0.06, 0.38)), dark_wood, Vector3(s * 0.36, 0.03, 0), g)
				_mi(Models.box(Vector3(0.05, 1.32, 0.06)), dark_wood, Vector3(s * 0.305, 0.98, 0), g)
				_mi(Models.cyl(0.028, 0.028, 0.05, 10), metal, Vector3(s * 0.4, 1.0, 0), g, Vector3(0, 0, PI / 2.0))
			_mi(Models.box(Vector3(0.66, 1.3, 0.03)), planks, Vector3(0, 0.98, -0.014), g)
			_mi(Models.box(Vector3(0.56, 1.22, 0.012)), glass, Vector3(0, 0.98, 0.008), g)
			_mi(Models.box(Vector3(0.66, 0.05, 0.06)), dark_wood, Vector3(0, 1.62, 0), g)
			_mi(Models.box(Vector3(0.66, 0.05, 0.06)), dark_wood, Vector3(0, 0.34, 0), g)
			_mi(Models.box(Vector3(0.7, 0.045, 0.045)), dark_wood, Vector3(0, 0.16, 0), g)
		"crystal_lamp":
			# 0.33: друза хрусталя со светящимися грибами в железной оправе — светит всегда, без топлива
			var iron2 := Tex.color_mat(Color(0.2, 0.2, 0.21), {"roughness": 0.5, "metallic": 0.55})
			var cm := Tex.color_mat(Color(0.62, 0.9, 1.0), {"roughness": 0.08, "metallic": 0.1, "emission": Color(0.25, 0.75, 1.0), "emission_energy": 2.0})
			_mi(Models.cyl(0.19, 0.21, 0.06, 12), iron2, Vector3(0, 0.03, 0), g)
			for k in 4:
				var ang := float(k) * TAU / 4.0
				_mi(Models.box(Vector3(0.025, 0.24, 0.025)), iron2, Vector3(cos(ang) * 0.17, 0.15, sin(ang) * 0.17), g, Vector3(sin(ang) * 0.18, 0, -cos(ang) * 0.18))
			var cr := [[0.0, 0.0, 0.36, 0.0, 0.0], [0.07, 0.03, 0.26, 0.35, 0.5], [-0.07, 0.04, 0.24, -0.3, 1.7], [0.02, -0.08, 0.22, 0.4, 3.0], [-0.05, -0.05, 0.18, -0.45, 4.2]]
			for c in cr:
				var bs := Basis(Vector3.UP, float(c[4])) * Basis(Vector3.RIGHT, float(c[3]))
				var hh: float = c[2]
				var mi := _mi(Models.cyl(0.0, 0.05, hh, 6), cm, Vector3(float(c[0]), 0.06, float(c[1])) + bs * Vector3(0, hh * 0.5, 0), g)
				mi.basis = bs
			var gm := _mi(Caves.collect_mesh(), null, Vector3(0.0, 0.055, 0.0), g)
			gm.scale = Vector3.ONE * 0.9
			var cl := OmniLight3D.new()
			cl.name = "Light"
			cl.position = Vector3(0, 0.35, 0)
			cl.light_color = Color(0.5, 0.85, 1.0)
			cl.light_energy = 1.6
			cl.omni_range = 7.0
			cl.shadow_enabled = false
			cl.distance_fade_enabled = true
			cl.distance_fade_begin = 40.0
			cl.distance_fade_length = 10.0
			g.add_child(cl)
		"wall_lamp":
			# кронштейн на стене (начало координат — точка на стене, +Z — от стены), на нём фонарь
			var iron := Tex.color_mat(Color(0.18, 0.18, 0.19), {"roughness": 0.55, "metallic": 0.5})
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(1.0, 0.93, 0.78, 0.3)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.1
			_mi(Models.box(Vector3(0.12, 0.2, 0.025)), dark_wood, Vector3(0, 0.0, 0.012), g)
			_mi(Models.box(Vector3(0.025, 0.025, 0.3)), iron, Vector3(0, 0.05, 0.15), g)
			_mi(Models.box(Vector3(0.02, 0.02, 0.2)), iron, Vector3(0, -0.03, 0.08), g, Vector3(-0.7, 0, 0))
			_mi(Models.cyl(0.004, 0.004, 0.06, 4), iron, Vector3(0, 0.02, 0.29), g)
			_mi(Models.cyl(0.02, 0.07, 0.05, 8), iron, Vector3(0, -0.03, 0.29), g)
			_mi(Models.cyl(0.055, 0.055, 0.14, 10), glass, Vector3(0, -0.125, 0.29), g)
			for k in 4:
				var ang := float(k) * TAU / 4.0 + PI / 4.0
				_mi(Models.box(Vector3(0.008, 0.14, 0.008)), iron, Vector3(cos(ang) * 0.055, -0.125, 0.29 + sin(ang) * 0.055), g)
			_mi(Models.cyl(0.065, 0.06, 0.04, 10), iron, Vector3(0, -0.215, 0.29), g)
			var gl := Node3D.new()
			gl.name = "Glow"
			gl.visible = false
			g.add_child(gl)
			_mi(Models.cyl(0.0, 0.014, 0.05, 6), Tex.color_mat(Color(1.0, 0.8, 0.35), {"emission": Color(1.0, 0.7, 0.25), "emission_energy": 4.0}), Vector3(0, -0.13, 0.29), gl)
			var lt := OmniLight3D.new()
			lt.name = "Light"
			lt.position = Vector3(0, -0.12, 0.34)
			lt.light_color = Color(1.0, 0.8, 0.5)
			lt.light_energy = 1.5
			lt.omni_range = 13.0
			lt.omni_attenuation = 1.1
			lt.shadow_enabled = false
			gl.add_child(lt)
		"raft":
			# брёвна, связанные верёвкой, настил из досок, весло
			var logs := Tex.mat("bark", Color(0.6, 0.46, 0.32), false, 1.5)
			var rope := Tex.color_mat(Color(0.72, 0.62, 0.42), {"roughness": 1.0})
			for i in 6:
				var x := -0.85 + i * 0.34
				_mi(Models.cyl(0.17, 0.17, 3.0, 8), logs, Vector3(x, 0.0, 0), g, Vector3(PI / 2.0, 0, 0))
			for z in [-1.15, 0.0, 1.15]:
				_mi(Models.box(Vector3(2.1, 0.05, 0.08)), rope, Vector3(0, 0.15, z), g)
			for z2 in [-0.5, -0.2, 0.1, 0.4, 0.7]:
				_mi(Models.box(Vector3(1.2, 0.04, 0.26)), planks, Vector3(0, 0.19, z2), g)
			_mi(Models.cyl(0.03, 0.03, 2.2, 6), dark_wood, Vector3(0.75, 0.3, 0.3), g, Vector3(0.15, 0, PI / 2.0 - 0.15))
			_mi(Models.box(Vector3(0.05, 0.03, 0.4)), dark_wood, Vector3(1.8, 0.14, 0.3), g)
			# мачта с тряпичным парусом-флажком
			_mi(Models.cyl(0.04, 0.05, 1.6, 6), dark_wood, Vector3(0, 0.95, -0.6), g)
			_mi(Models.box(Vector3(0.7, 0.5, 0.02)), Tex.mat("cloth", Color(0.85, 0.82, 0.72), false, 2.0, {"roughness": 1.0}), Vector3(0.36, 1.45, -0.6), g)
		"motor_boat":
			# корпус: днище, борта, клиновидный нос, банки, мотор на корме
			var hull := Tex.mat("metal", Color(0.85, 0.87, 0.9), false, 1.5, {"metallic": 0.5, "roughness": 0.4})
			var stripe := Tex.color_mat(Color(0.75, 0.2, 0.15), {"roughness": 0.6})
			var dark := Tex.color_mat(Color(0.12, 0.12, 0.13), {"roughness": 0.5, "metallic": 0.4})
			_mi(Models.box(Vector3(1.5, 0.12, 3.4)), hull, Vector3(0, -0.28, 0.35), g)
			for sx in [-1.0, 1.0]:
				_mi(Models.box(Vector3(0.08, 0.7, 3.4)), hull, Vector3(sx * 0.75, 0.05, 0.35), g)
				_mi(Models.box(Vector3(0.09, 0.1, 3.4)), stripe, Vector3(sx * 0.76, 0.32, 0.35), g)
				# нос: борта сходятся к форштевню
				_mi(Models.box(Vector3(0.08, 0.7, 1.15)), hull, Vector3(sx * 0.38, 0.05, -1.82), g, Vector3(0, -sx * 0.58, 0))
			_mi(Models.box(Vector3(0.9, 0.12, 1.0)), hull, Vector3(0, -0.22, -1.75), g)
			_mi(Models.box(Vector3(1.5, 0.7, 0.08)), hull, Vector3(0, 0.05, 2.04), g)
			for z3 in [-0.6, 0.6]:
				_mi(Models.box(Vector3(1.42, 0.06, 0.34)), planks, Vector3(0, 0.12, z3), g)
			_mi(Models.box(Vector3(1.0, 0.3, 0.6)), planks, Vector3(0, -0.05, 1.55), g)
			# подвесной мотор
			_mi(Models.box(Vector3(0.36, 0.42, 0.42)), dark, Vector3(0, 0.55, 2.25), g)
			_mi(Models.box(Vector3(0.32, 0.05, 0.38)), stripe, Vector3(0, 0.78, 2.25), g)
			_mi(Models.box(Vector3(0.12, 0.9, 0.14)), dark, Vector3(0, -0.05, 2.32), g)
			_mi(Models.cyl(0.03, 0.03, 0.55, 6), metal, Vector3(0, 0.55, 1.85), g, Vector3(PI / 2.0, 0, 0))
			var prop := _mi(Models.box(Vector3(0.36, 0.06, 0.03)), metal, Vector3(0, -0.45, 2.42), g)
			prop.name = "Prop"
		"rain_barrel":
			# бочка из досок с обручами и воронкой из ткани сверху
			var staves := Tex.mat("planks", Color(0.7, 0.52, 0.34), false, 1.2)
			_mi(Models.cyl(0.36, 0.33, 0.95, 12), staves, Vector3(0, 0.475, 0), g)
			for y6 in [0.15, 0.5, 0.85]:
				_mi(Models.cyl(0.375, 0.375, 0.05, 12), rust, Vector3(0, y6, 0), g)
			_mi(Models.cyl(0.5, 0.2, 0.18, 12), Tex.mat("canvas", Color(0.72, 0.68, 0.56), false, 2.0), Vector3(0, 1.02, 0), g)
			var wtr := _mi(Models.cyl(0.3, 0.3, 0.02, 12), Tex.color_mat(Color(0.25, 0.45, 0.6), {"roughness": 0.05}), Vector3(0, 0.6, 0), g)
			wtr.name = "Water"
		"box":
			_mi(Models.box(Vector3(1.0, 0.62, 0.62)), planks, Vector3(0, 0.31, 0), g)
			_mi(Models.box(Vector3(1.04, 0.08, 0.66)), dark_wood, Vector3(0, 0.64, 0), g)
			for x in [-0.48, 0.48]:
				for z in [-0.29, 0.29]:
					_mi(Models.box(Vector3(0.07, 0.7, 0.07)), rust, Vector3(x, 0.35, z), g)
			_mi(Models.box(Vector3(0.12, 0.12, 0.03)), metal, Vector3(0, 0.5, 0.33), g)
		"furnace":
			var stone := Tex.mat("rock", Color(0.75, 0.72, 0.68), false, 1.2)
			_mi(Models.cyl(0.42, 0.55, 1.1, 10), stone, Vector3(0, 0.55, 0), g)
			_mi(Models.cyl(0.18, 0.22, 0.5, 8), stone, Vector3(0, 1.32, 0), g)
			var mouth := _mi(Models.box(Vector3(0.38, 0.3, 0.12)), Tex.color_mat(Color(0.05, 0.04, 0.03)), Vector3(0, 0.35, 0.47), g)
			mouth.name = "Mouth"
			var glow := _mi(Models.box(Vector3(0.3, 0.2, 0.05)), Tex.color_mat(Color(1.0, 0.45, 0.1), {"emission": Color(1.0, 0.4, 0.05), "emission_energy": 3.0}), Vector3(0, 0.33, 0.52), g)
			glow.name = "Glow"
			glow.visible = false
		"campfire":
			var stone2 := Tex.mat("rock", Color(0.62, 0.6, 0.58), false, 1.2)
			var logs := Tex.mat("bark", Color(0.55, 0.4, 0.28), false, 1.5)
			var ash := Tex.color_mat(Color(0.12, 0.11, 0.1), {"roughness": 1.0})
			_mi(Models.cyl(0.42, 0.45, 0.03, 12), ash, Vector3(0, 0.015, 0), g)
			for i in 9:
				var a := i * TAU / 9.0
				var st := _mi(Models.sphere(0.12, 7, 5), stone2, Vector3(cos(a) * 0.48, 0.07, sin(a) * 0.48), g)
				st.scale = Vector3(1.0, 0.75, 0.85)
			for i in 4:
				var a2 := i * TAU / 4.0 + 0.4
				_mi(Models.cyl(0.045, 0.055, 0.62, 7), logs, Vector3(cos(a2) * 0.12, 0.17, sin(a2) * 0.12), g, Vector3(0.75 * cos(a2 + PI / 2.0), 0, 0.75 * sin(a2 + PI / 2.0)))
			# рогатины и вертел
			for s2 in [-1.0, 1.0]:
				_mi(Models.cyl(0.02, 0.025, 0.7, 6), logs, Vector3(s2 * 0.45, 0.35, 0), g)
			_mi(Models.cyl(0.015, 0.015, 1.0, 6), logs, Vector3(0, 0.66, 0), g, Vector3(0, 0, PI / 2.0))
			var fl := Node3D.new()
			fl.name = "Glow"
			fl.visible = false
			g.add_child(fl)
			var fm := Tex.color_mat(Color(1.0, 0.55, 0.12), {"emission": Color(1.0, 0.45, 0.08), "emission_energy": 3.5})
			var fm2 := Tex.color_mat(Color(1.0, 0.85, 0.3), {"emission": Color(1.0, 0.8, 0.2), "emission_energy": 4.0})
			_mi(Models.cyl(0.0, 0.16, 0.42, 6), fm, Vector3(0, 0.33, 0), fl)
			_mi(Models.cyl(0.0, 0.09, 0.3, 5), fm2, Vector3(0.03, 0.3, 0.02), fl)
			_mi(Models.cyl(0.0, 0.08, 0.26, 5), fm, Vector3(-0.08, 0.26, -0.05), fl)
		"workbench1", "workbench2":
			var top_m: Material = planks if kind == "workbench1" else metal
			var leg_m: Material = dark_wood if kind == "workbench1" else rust
			_mi(Models.box(Vector3(1.8, 0.09, 0.85)), top_m, Vector3(0, 0.92, 0), g)
			for x in [-0.82, 0.82]:
				for z in [-0.36, 0.36]:
					_mi(Models.box(Vector3(0.09, 0.9, 0.09)), leg_m, Vector3(x, 0.45, z), g)
			_mi(Models.box(Vector3(1.7, 0.05, 0.75)), leg_m, Vector3(0, 0.25, 0), g)
			# тиски и инструменты
			_mi(Models.box(Vector3(0.18, 0.14, 0.16)), metal, Vector3(-0.65, 1.04, 0.2), g)
			_mi(Models.box(Vector3(0.5, 0.02, 0.12)), metal, Vector3(0.3, 0.975, 0.18), g, Vector3(0, 0.3, 0))
			_mi(Models.cyl(0.02, 0.02, 0.3, 6), dark_wood, Vector3(0.15, 0.985, -0.2), g, Vector3(0, 0, PI / 2.0))
			_mi(Models.box(Vector3(0.08, 0.06, 0.06)), metal, Vector3(0.32, 0.985, -0.2), g)
			if kind == "workbench2":
				_mi(Models.box(Vector3(0.4, 0.22, 0.25)), Tex.color_mat(Color(0.2, 0.2, 0.22), {"metallic": 0.7, "roughness": 0.4}), Vector3(0.55, 1.08, -0.15), g)
				_mi(Models.box(Vector3(1.8, 0.5, 0.04)), rust, Vector3(0, 1.2, -0.42), g)
		"sleeping_bag":
			# стёганый мешок из ткани, лежит вдоль X; изголовье с подушкой — в -X
			var shell := Tex.mat("cloth", Color(0.36, 0.42, 0.3), false, 2.0, {"roughness": 1.0})
			var lining := Tex.mat("cloth", Color(0.66, 0.5, 0.32), false, 2.0, {"roughness": 1.0})
			var pillow := Tex.mat("cloth", Color(0.84, 0.8, 0.7), false, 2.0, {"roughness": 1.0})
			_mi(Models.box(Vector3(1.86, 0.06, 0.82)), shell, Vector3(0, 0.03, 0), g)
			# пухлый верх мешка — две «подушки» стёжки
			_mi(Models.box(Vector3(0.62, 0.09, 0.74)), shell, Vector3(0.58, 0.09, 0), g)
			_mi(Models.box(Vector3(0.6, 0.085, 0.74)), shell, Vector3(-0.04, 0.088, 0), g)
			# откинутый уголок с подкладкой у изголовья
			_mi(Models.box(Vector3(0.56, 0.03, 0.8)), lining, Vector3(-0.62, 0.075, 0), g)
			_mi(Models.box(Vector3(0.3, 0.11, 0.52)), pillow, Vector3(-0.68, 0.14, 0), g, Vector3(0, 0, 0.12))
		"cupboard":
			# высокий узкий шкаф из досок с железными уголками; на дверце — молоток и пила
			_mi(Models.box(Vector3(0.9, 1.7, 0.5)), dark_wood, Vector3(0, 0.9, 0), g)
			_mi(Models.box(Vector3(0.95, 0.06, 0.55)), planks, Vector3(0, 1.78, 0), g)
			for x2 in [-0.48, 0.48]:
				_mi(Models.box(Vector3(0.06, 1.8, 0.06)), planks, Vector3(x2, 0.9, 0.25), g)
				_mi(Models.box(Vector3(0.06, 1.8, 0.06)), planks, Vector3(x2, 0.9, -0.25), g)
			# две створки и щель между ними
			for x3 in [-0.22, 0.22]:
				_mi(Models.box(Vector3(0.42, 1.5, 0.03)), planks, Vector3(x3, 0.95, 0.26), g)
				for y3 in [0.45, 1.45]:
					_mi(Models.box(Vector3(0.2, 0.05, 0.02)), rust, Vector3(x3 + (0.1 if x3 < 0 else -0.1) * -1.0, y3, 0.285), g)
			_mi(Models.box(Vector3(0.02, 1.5, 0.035)), Tex.color_mat(Color(0.08, 0.06, 0.05)), Vector3(0, 0.95, 0.265), g)
			for x4 in [-0.05, 0.05]:
				_mi(Models.box(Vector3(0.03, 0.12, 0.04)), metal, Vector3(x4, 1.0, 0.29), g)
			# уголки
			for x5 in [-0.45, 0.45]:
				for y5 in [0.12, 1.72]:
					_mi(Models.box(Vector3(0.1, 0.1, 0.03)), rust, Vector3(x5, y5, 0.28), g)
			# молоток на крюке сбоку
			_mi(Models.cyl(0.02, 0.02, 0.36, 6), planks, Vector3(0.5, 1.15, 0.05), g)
			_mi(Models.box(Vector3(0.05, 0.06, 0.16)), metal, Vector3(0.5, 1.33, 0.05), g)
			# лампочка-индикатор: горит, пока шкаф чинит дом
			var lamp := _mi(Models.sphere(0.04, 6, 4), Tex.color_mat(Color(0.4, 1.0, 0.4), {"emission": Color(0.3, 1.0, 0.3), "emission_energy": 2.5}), Vector3(0, 1.62, 0.29), g)
			lamp.name = "Glow"
			lamp.visible = false
		"bed":
			var frame := Tex.mat("planks", Color(0.62, 0.48, 0.34), false, 1.5)
			var mattress := Tex.mat("canvas", Color(0.7, 0.66, 0.58), false, 2.0)
			var blanket := Tex.mat("cloth", Color(0.36, 0.4, 0.5), false, 2.0)
			var pillow2 := Tex.mat("cloth", Color(0.86, 0.82, 0.72), false, 2.0)
			# ножки и рама
			for x in [-1.0, 1.0]:
				for z in [-0.5, 0.5]:
					_mi(Models.box(Vector3(0.1, 0.42 if x > 0 else 0.85, 0.1)), frame, Vector3(x, (0.42 if x > 0 else 0.85) / 2.0, z), g)
			_mi(Models.box(Vector3(2.0, 0.1, 0.06)), frame, Vector3(0, 0.3, -0.52), g)
			_mi(Models.box(Vector3(2.0, 0.1, 0.06)), frame, Vector3(0, 0.3, 0.52), g)
			_mi(Models.box(Vector3(1.96, 0.05, 1.0)), frame, Vector3(0, 0.3, 0), g)
			# спинки
			_mi(Models.box(Vector3(0.06, 0.4, 1.0)), frame, Vector3(-1.0, 0.62, 0), g)
			_mi(Models.box(Vector3(0.06, 0.16, 1.0)), frame, Vector3(1.0, 0.4, 0), g)
			_mi(Models.box(Vector3(1.9, 0.16, 0.94)), mattress, Vector3(0, 0.41, 0), g)
			_mi(Models.box(Vector3(1.2, 0.05, 0.98)), blanket, Vector3(0.33, 0.5, 0), g)
			_mi(Models.box(Vector3(0.36, 0.12, 0.6)), pillow2, Vector3(-0.72, 0.54, 0), g)
	return g

## Наклон по склону (0.21): предмет, стоящий на земле, ложится по рельефу под своим основанием.
## Считается из положения и рельефа, поэтому одинаков у хозяина и гостей и после загрузки — хранить не нужно.
## На полу, фундаменте и площадках монументов (земля под ними ниже) — стоит ровно. Высокие вещи
## (печь, шкаф) наклоняются вполовину, светильники и лодки — никогда
static func ground_basis(game, kind: String, pos: Vector3, rot: float) -> Basis:
	if Vehicles.is_vehicle(kind):
		return Vehicles.ground_basis(game, kind, pos, rot)
	var b := Basis(Vector3.UP, rot)
	if is_lamp(kind) or is_boat(kind) or game == null or game.world == null:
		return b
	var t: Terrain = game.world.terrain
	if absf(pos.y - t.height(pos.x, pos.z)) > 0.15 or not Building.cell_at(game, pos, 0.75).is_empty():
		return b
	var sz: Vector3 = SIZES[kind]
	var hx := maxf(sz.x * 0.5, 0.3)
	var hz := maxf(sz.z * 0.5, 0.3)
	var ax := b.x
	var az := b.z
	var sx := (t.height(pos.x + ax.x * hx, pos.z + ax.z * hx) - t.height(pos.x - ax.x * hx, pos.z - ax.z * hx)) / (2.0 * hx)
	var sz2 := (t.height(pos.x + az.x * hz, pos.z + az.z * hz) - t.height(pos.x - az.x * hz, pos.z - az.z * hz)) / (2.0 * hz)
	var k := 1.0 if sz.y <= 1.05 else 0.5
	var n := (Vector3.UP - ax * sx * k - az * sz2 * k).normalized()
	if n.y < 0.6:
		n = n.lerp(Vector3.UP, 0.5).normalized()
	if n.is_equal_approx(Vector3.UP):
		return b
	return Basis(Quaternion(Vector3.UP, n)) * b

## Создаёт постройку в мире; возвращает запись для world.interactables
static func spawn(game, kind: String, pos: Vector3, rot: float) -> Dictionary:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	var sz: Vector3 = SIZES[kind]
	sh.size = sz
	cs.shape = sh
	cs.position.y = sz.y / 2.0
	if is_lamp(kind):
		cs.position = Vector3(0, -0.1, 0.22)
	elif is_boat(kind):
		cs.position.y = sz.y / 2.0 - 0.3
	body.add_child(cs)
	var m := model(kind)
	body.add_child(m)
	body.position = pos
	body.basis = ground_basis(game, kind, pos, rot)
	body.set_meta("deploy", true)
	game.game3d.add_child(body)
	var d := {
		"type": "deploy", "kind": kind, "name": NAMES[kind], "node": body, "model": m,
		"pos": pos + Vector3(0, minf(sz.y * 0.7, 1.0), 0), "base": pos, "rot": rot,
	}
	if is_lamp(kind):
		d["pos"] = pos + Basis(Vector3.UP, rot) * Vector3(0, -0.12, 0.3)
	if SLOTS.has(kind):
		d["items"] = Inv.make(SLOTS[kind])
	if burns(kind):
		d["lit"] = false
		d["t"] = 0.0
		d["burn"] = 0
	if is_cupboard(kind):
		d["t"] = 0.0
	if is_boat(kind):
		d["hp"] = float(BOAT_HP[kind])
		d["fuel"] = 0.0
		d["rider"] = ""
		d["pos"] = pos + Vector3(0, 0.3, 0)
	if Vehicles.is_vehicle(kind):
		d["hp"] = Vehicles.max_hp(kind)
		d["fuel"] = 0.0
		d["rider"] = ""
		d["pos"] = pos + Vector3(0, 0.9, 0)
	if kind == "pumpjack":
		d["t"] = 0.0
	if kind == "rain_barrel" or kind == "composter":
		d["t"] = 0.0
	if Farm.is_planter(kind):
		Farm.init_state(d)
		d["pos"] = pos + Vector3(0, 0.45, 0)
	return d

## Лодка: поставить на новое место (движение, покачивание на волнах)
static func move_boat(d: Dictionary, pos: Vector3, rot: float, tilt: Vector2 = Vector2.ZERO) -> void:
	d["base"] = pos
	d["rot"] = rot
	d["pos"] = pos + Vector3(0, 0.3, 0)
	var nd = d.get("node")
	if nd != null and is_instance_valid(nd):
		(nd as Node3D).position = pos
		(nd as Node3D).rotation = Vector3(tilt.x, rot, tilt.y)

## Половина размера предмета в плане (x — ширина, y — глубина)
static func half_size(kind: String) -> Vector2:
	var sz: Vector3 = SIZES[kind]
	return Vector2(sz.x * 0.5, sz.z * 0.5)

## Пересекаются ли два повёрнутых вокруг вертикали прямоугольника (по осям обоих — теорема о разделяющей оси).
## c — центр в плане (x, z), h — полуразмеры, r — поворот, как rotation.y у узла
static func rects_overlap(ca: Vector2, ha: Vector2, ra: float, cb: Vector2, hb: Vector2, rb: float) -> bool:
	var ax := Vector2(cos(ra), -sin(ra))
	var az := Vector2(sin(ra), cos(ra))
	var bx := Vector2(cos(rb), -sin(rb))
	var bz := Vector2(sin(rb), cos(rb))
	var dc := cb - ca
	for n in [ax, az, bx, bz]:
		var pa: float = ha.x * absf(ax.dot(n)) + ha.y * absf(az.dot(n))
		var pb: float = hb.x * absf(bx.dot(n)) + hb.y * absf(bz.dot(n))
		if absf(dc.dot(n)) >= pa + pb:
			return false
	return true

## Углы прямоугольника предмета в плане (мировые x, z)
static func corners(pos: Vector3, kind: String, rot: float) -> Array:
	var h := half_size(kind)
	var out: Array = []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var l := Basis(Vector3.UP, rot) * Vector3(h.x * sx, 0, h.y * sz)
			out.append(Vector2(pos.x + l.x, pos.z + l.z))
	return out

static func wb_level(kind: String) -> int:
	return 2 if kind == "workbench2" else (1 if kind == "workbench1" else 0)

## Печь и костёр: слот 0 — топливо (дерево), остальные — руда/еда и результат
## quiet — состояние пришло по сети: без проверки дров, сообщений и звука
static func set_lit(game, d: Dictionary, on: bool, quiet: bool = false) -> void:
	var lamp := is_lamp(String(d.get("kind", "")))
	if on and not quiet and Inv.count(d["items"], fuel_of(String(d.get("kind", "")))) <= 0:
		game.hud.message("Заправьте светильник ламповым маслом" if lamp else ("Нет дров в слоте топлива" if d.get("kind", "") == "campfire" else ("В топке куба нет дров" if d.get("kind", "") == "refinery" else "В печи нет дров")), "warn")
		on = false
	d["lit"] = on
	var glow: Node3D = (d["model"] as Node3D).get_node_or_null("Glow")
	if glow != null:
		glow.visible = on
	if lamp:
		# светильник светит, но не греет: в список костров (тепло, жарка, страх волков) не попадает
		if on and not quiet:
			game.sfx.play("click", 0.6)
		return
	var fp: Vector3 = (d["base"] as Vector3) + Vector3(0, 0.15 if d.get("kind", "") == "campfire" else 0.6, 0)
	while game.world.fires.has(fp):
		game.world.fires.erase(fp)     # повторное «зажечь» не должно оставлять второй огонь
	if on:
		game.world.fires.append(fp)
		if not quiet:
			game.sfx.play("burn", 0.6)

static func tick_furnace(game, d: Dictionary, dt: float) -> bool:
	if not d.get("lit", false):
		return false
	d["t"] = float(d["t"]) + dt
	var changed := false
	var refinery := String(d.get("kind", "")) == "refinery"
	var step := Vehicles.REFINE_TICK if refinery else FURNACE_TICK
	while float(d["t"]) >= step:
		d["t"] = float(d["t"]) - step
		var items: Array = d["items"]
		if Inv.remove(items, "wood", 1) < 1:
			set_lit(game, d, false)
			return true
		changed = true
		if refinery:
			# 0.28: перегонный куб — одна порция нефти за раз превращается в бензин
			for j in range(1, items.size()):
				var rs = items[j]
				if rs == null or not Vehicles.REFINE.has(rs["id"]):
					continue
				if not _put(items, String(Vehicles.REFINE[rs["id"]]), 1):
					break
				rs["n"] = int(rs["n"]) - 1
				if int(rs["n"]) <= 0:
					items[j] = null
				break
			_put(items, "charcoal", WOOD_PER_CHARCOAL)
			continue
		# плавим по одной единице руды из каждой стопки
		for i in range(items.size()):
			var s = items[i]
			if s == null or not Crafting.SMELT.has(s["id"]):
				continue
			if d.get("kind", "") == "campfire" and not Crafting.COOK.has(s["id"]):
				continue
			var out: String = Crafting.SMELT[s["id"]]
			if not _put(items, out, int(Crafting.SMELT_N.get(s["id"], 1))):
				continue
			s["n"] = int(s["n"]) - 1
			if int(s["n"]) <= 0:
				items[i] = null
		_put(items, "charcoal", WOOD_PER_CHARCOAL)
	return changed

## Кладёт результат в печь (не в слот топлива). false — места нет
static func _put(items: Array, id: String, n: int) -> bool:
	var mx := Items.stack_of(id)
	for i in range(1, items.size()):
		var s = items[i]
		if s != null and s["id"] == id and int(s["n"]) + n <= mx:
			s["n"] = int(s["n"]) + n
			return true
	for i in range(1, items.size()):
		if items[i] == null:
			items[i] = Inv.new_stack(id, n)
			return true
	return false

## Запись постройки по узлу коллизии (для полоски над прицелом)
static func from_node(deploys: Array, n: Node) -> Dictionary:
	for it in deploys:
		if it["node"] == n:
			return it
	return {}
