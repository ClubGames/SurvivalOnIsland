class_name Vehicles
extends RefCounted
## Транспорт и нефть (0.28): пикап и мотоцикл на бензине, перегонный куб и нефтекачалка.
## Машины — это постройки (Deploy) со своей прочностью, баком и водителем: устроены как лодки,
## только ездят по рельефу. Нос смотрит в −Z, начало координат — на земле между колёсами.

## Параметры машин. vmax/rev — скорость вперёд и назад (м/с), acc — разгон (м/с²), turn — руль (рад/с),
## fuel — секунд полного газа от одной канистры бензина, seat — место водителя (точка тела сидящего),
## len/wid — полубаза и полуколея (по ним машина ложится на рельеф), wheel — радиус колеса,
## climb — самый крутой склон (cos угла нормали), на который ещё заезжает, cam — камера сзади
const VEH := {
	"car": {"hp": 600.0, "vmax": 16.5, "rev": 5.0, "acc": 4.6, "brake": 13.0, "turn": 1.15, "fuel": 90.0,
		"seat": Vector3(-0.42, 0.45, 0.05), "len": 1.3, "wid": 0.95, "wheel": 0.42, "climb": 0.78, "cam": 5.4, "crash": 7.0},
	"motorbike": {"hp": 260.0, "vmax": 19.5, "rev": 2.2, "acc": 6.8, "brake": 15.0, "turn": 1.75, "fuel": 150.0,
		"seat": Vector3(0.0, 0.41, 0.25), "len": 0.72, "wid": 0.3, "wheel": 0.34, "climb": 0.74, "cam": 3.9, "crash": 6.0},
}
const FUEL_ID := "gasoline"
## Нефть: перегонный куб берёт одну порцию за REFINE_TICK секунд (и одно полено), даёт канистру бензина
const REFINE := {"crude_oil": "gasoline"}
const REFINE_TICK := 4.0
## Нефтекачалка: порция нефти раз в PUMP_TICK секунд, если стоит у нефтяного выхода (не дальше PUMP_R м)
const PUMP_TICK := 40.0
const PUMP_R := 7.0

static func is_vehicle(kind: String) -> bool:
	return VEH.has(kind)

static func spec(kind: String) -> Dictionary:
	return VEH.get(kind, {})

static func max_hp(kind: String) -> float:
	return float(VEH.get(kind, {}).get("hp", 100.0))

## Высота машины и наклон по четырём колёсам: {y, pitch, roll}. Считается из рельефа — одинаково у всех игроков
static func ground(game, kind: String, pos: Vector3, rot: float) -> Dictionary:
	var v: Dictionary = VEH[kind]
	var t: Terrain = game.world.terrain
	var b := Basis(Vector3.UP, rot)
	var f: Vector3 = b * Vector3(0, 0, -float(v["len"]))
	var s: Vector3 = b * Vector3(float(v["wid"]), 0, 0)
	var fr := t.height(pos.x + f.x + s.x, pos.z + f.z + s.z)
	var fl := t.height(pos.x + f.x - s.x, pos.z + f.z - s.z)
	var br := t.height(pos.x - f.x + s.x, pos.z - f.z + s.z)
	var bl := t.height(pos.x - f.x - s.x, pos.z - f.z - s.z)
	var hc := t.height(pos.x, pos.z)
	var y := maxf((fr + fl + br + bl) / 4.0, hc - 0.12)
	var pitch := atan2((fr + fl) * 0.5 - (br + bl) * 0.5, 2.0 * float(v["len"]))
	var roll := atan2((fr + br) * 0.5 - (fl + bl) * 0.5, 2.0 * float(v["wid"]))
	if kind == "motorbike":
		roll *= 0.25        # мотоцикл держит равновесие: поперёк склона почти не кренится
	return {"y": y, "pitch": clampf(pitch, -0.8, 0.8), "roll": clampf(roll, -0.6, 0.6)}

static func ground_basis(game, kind: String, pos: Vector3, rot: float) -> Basis:
	if game == null or game.world == null:
		return Basis(Vector3.UP, rot)
	var g := ground(game, kind, pos, rot)
	return Basis.from_euler(Vector3(float(g["pitch"]), rot, float(g["roll"])))

## Поставить машину: положение, поворот, наклон
static func move(d: Dictionary, pos: Vector3, rot: float, pitch: float, roll: float) -> void:
	d["base"] = pos
	d["rot"] = rot
	d["pos"] = pos + Vector3(0, 0.9, 0)
	var nd = d.get("node")
	if nd != null and is_instance_valid(nd):
		(nd as Node3D).position = pos
		(nd as Node3D).rotation = Vector3(pitch, rot, roll)

## Колёса крутятся на dist метров, передние повёрнуты на steer
static func spin_wheels(d: Dictionary, dist: float, steer: float) -> void:
	var m = d.get("model")
	if m == null or not is_instance_valid(m):
		return
	var r := float(VEH[String(d["kind"])]["wheel"])
	for i in 4:
		var w: Node3D = (m as Node3D).find_child("W%d" % i, true, false)
		if w != null:
			w.rotate_x(-dist / r)
	for i in 2:
		var s: Node3D = (m as Node3D).get_node_or_null("S%d" % i)
		if s != null:
			s.rotation.y = lerpf(s.rotation.y, steer, 0.3)

## Фары: горят ночью, пока за рулём кто-то есть
static func set_lights(d: Dictionary, on: bool) -> void:
	if bool(d.get("lights", false)) == on:
		return
	d["lights"] = on
	var m = d.get("model")
	if m == null or not is_instance_valid(m):
		return
	var gl: Node3D = (m as Node3D).get_node_or_null("Lights")
	if gl != null:
		gl.visible = on

## Нефтекачалка: качалка ходит, пока есть место; хозяин раз в PUMP_TICK кладёт нефть. true — содержимое изменилось
static func tick_pump(game, d: Dictionary, dt: float, host: bool) -> bool:
	var items: Array = d["items"]
	var room := Inv.free_slots(items) > 0 or (Inv.count(items, "crude_oil") % Items.stack_of("crude_oil")) != 0
	if not d.has("oil_ok"):
		d["oil_ok"] = not game.world.oil_near(d["base"], PUMP_R).is_empty()
	var work: bool = room and bool(d["oil_ok"])
	d["anim"] = float(d.get("anim", 0.0)) + (dt if work else 0.0)
	var m = d.get("model")
	if m != null and is_instance_valid(m):
		var a := float(d["anim"]) * 1.7
		var beam: Node3D = (m as Node3D).get_node_or_null("Beam")
		if beam != null:
			beam.rotation.x = sin(a) * 0.26
		var crank: Node3D = (m as Node3D).get_node_or_null("Crank")
		if crank != null:
			crank.rotation.x = -a
	if not host or not work:
		return false
	d["t"] = float(d.get("t", 0.0)) + dt
	if float(d["t"]) < PUMP_TICK:
		return false
	d["t"] = 0.0
	return Inv.add(items, "crude_oil", 1) == 0

# ---------------- модели ----------------
static func _mi(mesh: Mesh, m: Material, pos: Vector3, parent: Node3D, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return Models._mi(mesh, m, pos, rot, parent)

static func _node(nm: String, pos: Vector3, parent: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n

static func _glass() -> StandardMaterial3D:
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.7, 0.82, 0.88, 0.28)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 0.05
	gm.metallic = 0.2
	return gm

static func _lamp_mat() -> StandardMaterial3D:
	return Tex.color_mat(Color(1.0, 0.95, 0.8), {"emission": Color(1.0, 0.92, 0.7), "emission_energy": 5.0})

## Колесо: шина, диск и спицы (чтобы было видно, как оно крутится)
static func _wheel(nm: String, pos: Vector3, r: float, w: float, parent: Node3D) -> Node3D:
	var piv := _node(nm, pos, parent)
	var tire := Tex.tint("rubber", Color(0.08, 0.08, 0.085), 2.0, {"roughness": 0.95})
	var rim := Tex.color_mat(Color(0.55, 0.56, 0.58), {"roughness": 0.4, "metallic": 0.5})
	_mi(Models.cyl(r, r, w, 16), tire, Vector3.ZERO, piv, Vector3(0, 0, PI / 2.0))
	_mi(Models.cyl(r * 0.55, r * 0.55, w + 0.02, 10), rim, Vector3.ZERO, piv, Vector3(0, 0, PI / 2.0))
	for k in 3:
		_mi(Models.box(Vector3(w + 0.04, r * 1.05, 0.05)), rim, Vector3.ZERO, piv, Vector3(float(k) * PI / 3.0, 0, 0))
	return piv

## Фара: стекло светится, свет — узел Lights (включают ночью)
static func _headlight(pos: Vector3, r: float, parent: Node3D, lights: Node3D) -> void:
	var dark := Tex.color_mat(Color(0.12, 0.12, 0.13), {"roughness": 0.5, "metallic": 0.4})
	_mi(Models.cyl(r * 1.15, r * 1.15, 0.08, 12), dark, pos + Vector3(0, 0, 0.02), parent, Vector3(PI / 2.0, 0, 0))
	_mi(Models.cyl(r, r, 0.02, 12), Tex.color_mat(Color(0.85, 0.85, 0.8), {"roughness": 0.1, "metallic": 0.3}), pos - Vector3(0, 0, 0.03), parent, Vector3(PI / 2.0, 0, 0))
	_mi(Models.cyl(r, r, 0.025, 12), _lamp_mat(), pos - Vector3(0, 0, 0.035), lights, Vector3(PI / 2.0, 0, 0))

static func _spot(pos: Vector3, rng: float, parent: Node3D) -> void:
	var sl := SpotLight3D.new()
	sl.position = pos
	sl.rotation.x = -0.12
	sl.light_color = Color(1.0, 0.94, 0.8)
	sl.light_energy = 3.0
	sl.spot_range = rng
	sl.spot_angle = 32.0
	sl.spot_attenuation = 0.8
	sl.shadow_enabled = false
	parent.add_child(sl)

static func model(kind: String) -> Node3D:
	var g := Node3D.new()
	match kind:
		"car":
			_car(g)
		"motorbike":
			_bike(g)
		"refinery":
			_refinery(g)
		"pumpjack":
			_pumpjack(g)
	return g

## Самодельный пикап: капот, открытая кабина с дугой безопасности, кузов
static func _car(g: Node3D) -> void:
	var paint := Tex.tint("paint", Color(0.24, 0.29, 0.19), 0.8, {"metallic": 0.2, "roughness": 0.55})
	var paint2 := Tex.tint("paint", Color(0.19, 0.23, 0.15), 0.8, {"metallic": 0.2, "roughness": 0.6})
	var dark := Tex.color_mat(Color(0.11, 0.11, 0.12), {"roughness": 0.6, "metallic": 0.3})
	var steel := Tex.mat("metal", Color(0.62, 0.63, 0.65), false, 1.5, {"metallic": 0.5, "roughness": 0.4})
	var rust := Tex.mat("rust", Color.WHITE, false, 1.5, {"metallic": 0.3, "roughness": 0.7})
	var seat := Tex.mat("leather", Color(0.42, 0.28, 0.18), false, 1.5)
	var lights := _node("Lights", Vector3.ZERO, g)
	lights.visible = false
	# рама и днище
	_mi(Models.box(Vector3(1.5, 0.16, 3.7)), dark, Vector3(0, 0.5, 0), g)
	_mi(Models.box(Vector3(1.8, 0.1, 1.4)), paint2, Vector3(0, 0.63, -0.05), g)
	# капот, решётка, бампер, фары
	_mi(Models.box(Vector3(1.8, 0.44, 1.25)), paint, Vector3(0, 0.88, -1.3), g)
	_mi(Models.box(Vector3(1.6, 0.04, 1.0)), paint2, Vector3(0, 1.11, -1.32), g)
	_mi(Models.box(Vector3(1.5, 0.34, 0.06)), dark, Vector3(0, 0.86, -1.94), g)
	for gx in [-0.45, -0.15, 0.15, 0.45]:
		_mi(Models.box(Vector3(0.05, 0.3, 0.04)), steel, Vector3(gx, 0.86, -1.97), g)
	_mi(Models.box(Vector3(1.95, 0.14, 0.16)), steel, Vector3(0, 0.56, -2.0), g)
	for hx in [-0.68, 0.68]:
		_headlight(Vector3(hx, 0.92, -1.96), 0.1, g, lights)
	_spot(Vector3(0, 1.0, -2.05), 32.0, lights)
	# крылья над колёсами
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_mi(Models.box(Vector3(0.34, 0.06, 1.05)), paint, Vector3(sx * 0.96, 0.95, sz * 1.3), g)
			_mi(Models.box(Vector3(0.34, 0.25, 0.06)), paint, Vector3(sx * 0.96, 0.83, sz * 1.3 - 0.52), g)
	# кабина: двери, торпеда, рамка стекла, сиденья, руль
	for sx2 in [-1.0, 1.0]:
		_mi(Models.box(Vector3(0.06, 0.5, 1.3)), paint, Vector3(sx2 * 0.9, 0.92, -0.05), g)
		_mi(Models.box(Vector3(0.07, 0.05, 1.3)), steel, Vector3(sx2 * 0.9, 1.18, -0.05), g)
		_mi(Models.box(Vector3(0.06, 0.66, 0.06)), dark, Vector3(sx2 * 0.86, 1.42, -0.66), g, Vector3(-0.22, 0, 0))
		_mi(Models.cyl(0.04, 0.04, 0.95, 8), steel, Vector3(sx2 * 0.84, 1.3, 0.56), g)
	_mi(Models.box(Vector3(1.74, 0.06, 0.06)), dark, Vector3(0, 1.73, -0.59), g)
	_mi(Models.box(Vector3(1.66, 0.58, 0.02)), _glass(), Vector3(0, 1.43, -0.66), g, Vector3(-0.22, 0, 0))
	_mi(Models.box(Vector3(1.72, 0.3, 0.3)), dark, Vector3(0, 1.08, -0.58), g)
	_mi(Models.cyl(0.04, 0.04, 1.7, 8), steel, Vector3(0, 1.77, 0.56), g, Vector3(0, 0, PI / 2.0))
	for sx3 in [-0.42, 0.42]:
		_mi(Models.box(Vector3(0.55, 0.14, 0.5)), seat, Vector3(sx3, 0.88, 0.07), g)
		_mi(Models.box(Vector3(0.55, 0.6, 0.12)), seat, Vector3(sx3, 1.22, 0.36), g, Vector3(0.14, 0, 0))
	_mi(Models.cyl(0.025, 0.025, 0.45, 6), dark, Vector3(-0.42, 1.18, -0.42), g, Vector3(0.93, 0, 0))
	_mi(Models.cyl(0.19, 0.19, 0.035, 18), dark, Vector3(-0.42, 1.3, -0.27), g, Vector3(0.93, 0, 0))
	# кузов: пол, борта, задний борт, запаска и канистра
	_mi(Models.box(Vector3(1.8, 0.08, 1.5)), rust, Vector3(0, 0.72, 1.3), g)
	for sx4 in [-1.0, 1.0]:
		_mi(Models.box(Vector3(0.06, 0.42, 1.5)), paint, Vector3(sx4 * 0.9, 0.97, 1.3), g)
	_mi(Models.box(Vector3(1.8, 0.42, 0.06)), paint, Vector3(0, 0.97, 2.03), g)
	_mi(Models.box(Vector3(1.8, 0.5, 0.06)), paint2, Vector3(0, 0.99, 0.57), g)
	_mi(Models.box(Vector3(1.95, 0.12, 0.14)), steel, Vector3(0, 0.56, 2.08), g)
	for tx in [-0.6, 0.6]:
		_mi(Models.box(Vector3(0.2, 0.1, 0.04)), Tex.color_mat(Color(0.75, 0.08, 0.06), {"emission": Color(0.5, 0.02, 0.0), "emission_energy": 0.6}), Vector3(tx, 1.0, 2.07), g)
	_mi(Models.cyl(0.32, 0.32, 0.2, 14), Tex.tint("rubber", Color(0.08, 0.08, 0.085), 2.0, {"roughness": 0.95}), Vector3(-0.35, 0.86, 1.45), g)
	_mi(Models.box(Vector3(0.2, 0.34, 0.32)), Tex.tint("paint", Color(0.72, 0.12, 0.08), 2.0, {"roughness": 0.5}), Vector3(0.55, 0.93, 1.7), g)
	# колёса: передние — на поворотных узлах
	for i in 4:
		var front := i < 2
		var sx5 := -1.0 if i % 2 == 0 else 1.0
		var at := Vector3(sx5 * 0.95, 0.42, -1.3 if front else 1.3)
		if front:
			var st := _node("S%d" % i, Vector3(at.x, 0, at.z), g)
			_wheel("W%d" % i, Vector3(0, 0.42, 0), 0.42, 0.3, st)
		else:
			_wheel("W%d" % i, at, 0.42, 0.3, g)

## Мотоцикл: бак, седло, вилка с рулём и фарой (поворотный узел S0), выхлопная труба
static func _bike(g: Node3D) -> void:
	var paint := Tex.tint("paint", Color(0.38, 0.08, 0.06), 1.0, {"metallic": 0.25, "roughness": 0.4})
	var dark := Tex.color_mat(Color(0.1, 0.1, 0.11), {"roughness": 0.55, "metallic": 0.35})
	var steel := Tex.mat("metal", Color(0.66, 0.67, 0.7), false, 1.5, {"metallic": 0.55, "roughness": 0.35})
	var seat := Tex.mat("leather", Color(0.2, 0.14, 0.1), false, 1.5)
	var lights := _node("Lights", Vector3.ZERO, g)
	lights.visible = false
	# мотор, рама, маятник
	_mi(Models.box(Vector3(0.3, 0.3, 0.44)), dark, Vector3(0, 0.5, 0.0), g)
	_mi(Models.cyl(0.07, 0.07, 0.34, 10), steel, Vector3(0, 0.55, 0.0), g, Vector3(0, 0, PI / 2.0))
	_mi(Models.box(Vector3(0.08, 0.08, 1.0)), steel, Vector3(0, 0.8, -0.1), g, Vector3(0.28, 0, 0))
	_mi(Models.box(Vector3(0.07, 0.5, 0.07)), steel, Vector3(0, 0.6, 0.28), g, Vector3(-0.35, 0, 0))
	for sx in [-0.08, 0.08]:
		_mi(Models.box(Vector3(0.05, 0.06, 0.72)), steel, Vector3(sx, 0.4, 0.38), g, Vector3(-0.08, 0, 0))
	# бак и седло
	_mi(Models.box(Vector3(0.32, 0.24, 0.5)), paint, Vector3(0, 0.9, -0.24), g, Vector3(0.12, 0, 0))
	_mi(Models.box(Vector3(0.12, 0.03, 0.2)), steel, Vector3(0, 1.03, -0.3), g, Vector3(0.12, 0, 0))
	_mi(Models.box(Vector3(0.3, 0.1, 0.64)), seat, Vector3(0, 0.86, 0.27), g)
	_mi(Models.box(Vector3(0.16, 0.05, 0.52)), paint, Vector3(0, 0.77, 0.74), g, Vector3(-0.25, 0, 0))
	_mi(Models.box(Vector3(0.14, 0.05, 0.04)), Tex.color_mat(Color(0.8, 0.08, 0.06), {"emission": Color(0.5, 0.02, 0.0), "emission_energy": 0.6}), Vector3(0, 0.83, 0.98), g)
	# выхлоп
	_mi(Models.cyl(0.045, 0.055, 0.8, 8), steel, Vector3(0.19, 0.42, 0.42), g, Vector3(PI / 2.0 - 0.08, 0, 0))
	# заднее колесо
	_wheel("W2", Vector3(0, 0.34, 0.72), 0.34, 0.13, g)
	# вилка, переднее колесо, руль, фара
	var st := _node("S0", Vector3(0, 0, -0.72), g)
	_wheel("W0", Vector3(0, 0.34, 0), 0.34, 0.11, st)
	for fx in [-0.08, 0.08]:
		_mi(Models.box(Vector3(0.04, 0.82, 0.04)), steel, Vector3(fx, 0.72, 0.1), st, Vector3(-0.32, 0, 0))
	_mi(Models.box(Vector3(0.13, 0.04, 0.4)), paint, Vector3(0, 0.71, 0.0), st)
	_mi(Models.cyl(0.018, 0.018, 0.74, 6), dark, Vector3(0, 1.1, 0.25), st, Vector3(0, 0, PI / 2.0))
	for gx in [-0.33, 0.33]:
		_mi(Models.cyl(0.026, 0.026, 0.12, 6), Tex.color_mat(Color(0.05, 0.05, 0.05)), Vector3(gx, 1.1, 0.25), st, Vector3(0, 0, PI / 2.0))
	_headlight(Vector3(0, 0.98, 0.0), 0.085, st, lights)
	_spot(Vector3(0, 1.0, -0.8), 26.0, lights)

## Перегонный куб: кирпичная топка, бак с куполом, медный змеевик к холодильнику, канистра под краном
static func _refinery(g: Node3D) -> void:
	var brick := Tex.mat("brick", Color(0.85, 0.72, 0.62), false, 2.0)
	var rust := Tex.mat("rust", Color.WHITE, false, 1.5, {"metallic": 0.3, "roughness": 0.7})
	var copper := Tex.color_mat(Color(0.78, 0.45, 0.26), {"metallic": 0.45, "roughness": 0.35})
	var dark := Tex.color_mat(Color(0.12, 0.12, 0.12), {"roughness": 0.7})
	_mi(Models.box(Vector3(1.0, 0.75, 1.0)), brick, Vector3(-0.15, 0.375, 0), g)
	_mi(Models.box(Vector3(0.36, 0.28, 0.06)), Tex.color_mat(Color(0.04, 0.03, 0.03)), Vector3(-0.15, 0.3, 0.49), g)
	var glow := _mi(Models.box(Vector3(0.3, 0.2, 0.05)), Tex.color_mat(Color(1.0, 0.45, 0.1), {"emission": Color(1.0, 0.4, 0.05), "emission_energy": 3.0}), Vector3(-0.15, 0.28, 0.5), g)
	glow.name = "Glow"
	glow.visible = false
	_mi(Models.cyl(0.44, 0.44, 0.85, 14), rust, Vector3(-0.15, 1.17, 0), g)
	_mi(Models.cyl(0.1, 0.44, 0.28, 14), rust, Vector3(-0.15, 1.74, 0), g)
	_mi(Models.cyl(0.46, 0.46, 0.05, 14), dark, Vector3(-0.15, 0.78, 0), g)
	_mi(Models.cyl(0.05, 0.05, 0.35, 8), copper, Vector3(-0.15, 2.04, 0), g)
	# змеевик: колено вверху и наклонная труба к холодильнику
	_mi(Models.cyl(0.045, 0.045, 0.72, 8), copper, Vector3(0.2, 2.12, 0), g, Vector3(0, 0, PI / 2.0 + 0.25))
	_mi(Models.cyl(0.045, 0.045, 0.5, 8), copper, Vector3(0.55, 1.82, 0), g)
	_mi(Models.cyl(0.21, 0.21, 0.75, 12), Tex.mat("metal", Color(0.55, 0.6, 0.62), false, 1.5, {"metallic": 0.4, "roughness": 0.45}), Vector3(0.55, 1.18, 0), g)
	for yy in [0.92, 1.18, 1.44]:
		_mi(Models.cyl(0.225, 0.225, 0.04, 12), copper, Vector3(0.55, yy, 0), g)
	_mi(Models.cyl(0.03, 0.03, 0.3, 6), copper, Vector3(0.55, 0.68, 0.1), g, Vector3(0.6, 0, 0))
	_mi(Models.box(Vector3(0.22, 0.3, 0.14)), Tex.tint("paint", Color(0.72, 0.12, 0.08), 2.0, {"roughness": 0.5}), Vector3(0.55, 0.15, 0.24), g)
	# труба топки сзади
	_mi(Models.cyl(0.08, 0.09, 1.3, 8), dark, Vector3(-0.45, 1.3, -0.35), g)

## Нефтекачалка: рама, стойка, качающееся коромысло с «головой» (узел Beam), кривошип с противовесом (Crank), мотор
static func _pumpjack(g: Node3D) -> void:
	var yellow := Tex.mat("metal", Color(0.88, 0.62, 0.16), false, 1.5, {"metallic": 0.25, "roughness": 0.5})
	var dark := Tex.color_mat(Color(0.13, 0.13, 0.14), {"roughness": 0.6, "metallic": 0.35})
	var steel := Tex.mat("metal", Color(0.6, 0.61, 0.63), false, 1.5, {"metallic": 0.5, "roughness": 0.4})
	var rust := Tex.mat("rust", Color.WHITE, false, 1.5, {"metallic": 0.3, "roughness": 0.7})
	_mi(Models.box(Vector3(1.1, 0.16, 3.1)), rust, Vector3(0, 0.08, 0.1), g)
	for sx in [-1.0, 1.0]:
		_mi(Models.box(Vector3(0.1, 2.15, 0.1)), yellow, Vector3(sx * 0.32, 1.12, -0.18), g, Vector3(0.18, 0, sx * 0.12))
		_mi(Models.box(Vector3(0.1, 2.15, 0.1)), yellow, Vector3(sx * 0.32, 1.12, 0.22), g, Vector3(-0.18, 0, sx * 0.12))
	_mi(Models.box(Vector3(0.5, 0.12, 0.2)), dark, Vector3(0, 2.2, 0), g)
	var beam := _node("Beam", Vector3(0, 2.3, 0), g)
	_mi(Models.box(Vector3(0.2, 0.26, 2.7)), yellow, Vector3(0, 0, 0.05), beam)
	_mi(Models.box(Vector3(0.24, 0.8, 0.36)), yellow, Vector3(0, -0.18, -1.38), beam, Vector3(-0.15, 0, 0))
	_mi(Models.cyl(0.025, 0.025, 1.5, 6), steel, Vector3(0, -1.2, -1.5), beam)
	_mi(Models.box(Vector3(0.14, 0.9, 0.08)), dark, Vector3(0, -0.5, 1.25), beam)
	var crank := _node("Crank", Vector3(0, 0.95, 1.2), g)
	for sx2 in [-1.0, 1.0]:
		_mi(Models.box(Vector3(0.08, 0.7, 0.16)), dark, Vector3(sx2 * 0.24, -0.2, 0), crank)
		_mi(Models.box(Vector3(0.12, 0.34, 0.46)), rust, Vector3(sx2 * 0.24, -0.5, 0), crank)
	_mi(Models.cyl(0.07, 0.07, 0.6, 8), steel, Vector3.ZERO, crank, Vector3(0, 0, PI / 2.0))
	_mi(Models.box(Vector3(0.36, 0.5, 0.5)), dark, Vector3(0, 0.5, 1.2), g)
	_mi(Models.box(Vector3(0.5, 0.4, 0.4)), Tex.color_mat(Color(0.3, 0.32, 0.34), {"roughness": 0.5, "metallic": 0.4}), Vector3(0, 0.36, 1.48), g)
	# устье скважины
	_mi(Models.cyl(0.14, 0.16, 0.55, 10), steel, Vector3(0, 0.36, -1.5), g)
	_mi(Models.cyl(0.18, 0.18, 0.04, 12), dark, Vector3(0, 0.55, -1.5), g)
	_mi(Models.cyl(0.05, 0.05, 0.42, 6), steel, Vector3(0.2, 0.3, -1.5), g, Vector3(0, 0, PI / 2.0))
	_mi(Models.cyl(0.12, 0.12, 0.03, 10), Tex.color_mat(Color(0.75, 0.12, 0.08)), Vector3(0.42, 0.3, -1.5), g, Vector3(0, 0, PI / 2.0))
