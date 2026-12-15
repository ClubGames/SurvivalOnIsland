class_name ViewModel
extends Node3D
## Руки и предмет от первого лица.
## Каждая рука — цепочка плечо → локоть → запястье с двухзвенным IK: анимации задают только положение
## и поворот кисти, а плечо и локоть считаются сами, поэтому рука вращается от плеча, а не от запястья.
## Холодное оружие держится вертикально (рукоять вдоль оси хвата), огнестрел — двумя руками.

const L1 := 0.31         # плечо → локоть
const L2 := 0.29         # локоть → запястье
const WRIST := Vector3(0, -0.006, 0.1)   # запястье относительно точки хвата (в осях кисти)
const SH_R := Vector3(0.24, -0.36, 0.1)
const SH_L := Vector3(-0.24, -0.36, 0.1)

var kind := "fists"      # fists | melee | rock | gun | item | deploy
var weapon_id := "fists"
var item_id := ""
var arm_r := {}
var arm_l := {}
var item: Node3D         # предмет в правой руке (или между руками для построек)
var muzzle: Node3D
var left_grip: Node3D
var sight: Node3D        # точка прицеливания огнестрела (целик, окно коллиматора, оптика)
var laser: Node3D        # излучатель лазерного целеуказателя
var ads_k := 0.0         # прицеливание 0..1 (задаёт Player)

var anim := ""
var anim_t := 0.0
var anim_dur := 1.0
var punch_side := 1.0
var draw_t := 1.0
var recoil := 0.0
var recoil_seed := 0.0
var sway := Vector2.ZERO
var look_acc := Vector2.ZERO
var time := 0.0
var land := 0.0
var kick := 0.0
var sprint_k := 0.0
var move_k := 0.0
var crouch_k := 0.0
var _mat_cache := {}

# ---------- материалы: отдельный FOV и сжатие глубины, чтобы руки не залезали в стены ----------
func _vm_mat(m: Material) -> Material:
	if m == null:
		return m
	if _mat_cache.has(m):
		return _mat_cache[m]
	var d := m.duplicate() as BaseMaterial3D
	if d == null:
		return m
	d.set("use_z_clip_scale", true)
	d.set("z_clip_scale", 0.25)
	d.set("use_fov_override", true)
	d.set("fov_override", 80.0)
	_mat_cache[m] = d
	return d

func _capsule(r: float, h: float, mat: Material, z: float, parent: Node3D) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 2
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = mat
	mi.rotation.x = PI / 2.0
	mi.position.z = z
	parent.add_child(mi)
	return mi

## Рука: плечо (рукав), предплечье (рукав + кожа), кисть-кулак вокруг оси хвата (ось Y кисти)
func _make_arm(side: float, skin: Material, sleeve: Material, cuff: Material) -> Dictionary:
	var upper := Node3D.new()
	add_child(upper)
	_capsule(0.055, L1 + 0.1, sleeve, -L1 / 2.0, upper)
	var fore := Node3D.new()
	add_child(fore)
	_capsule(0.047, L2 * 0.72, sleeve, -L2 * 0.3, fore)
	var c := MeshInstance3D.new()
	c.mesh = Models.cyl(0.05, 0.052, 0.035, 10)
	c.material_override = cuff
	c.rotation.x = PI / 2.0
	c.position.z = -L2 * 0.62
	fore.add_child(c)
	_capsule(0.034, L2 * 0.5, skin, -L2 * 0.8, fore)
	var hand := Node3D.new()
	add_child(hand)
	# кулак вокруг оси хвата (Y): тыльная сторона снаружи, согнутые пальцы со стороны ладони, большой палец сверху
	Models._mi(Models.box(Vector3(0.072, 0.086, 0.095)), skin, Vector3(side * 0.006, -0.002, 0.026), Vector3.ZERO, hand)
	for i in 4:
		var fy := 0.031 - i * 0.021
		Models._mi(Models.box(Vector3(0.028, 0.0185, 0.078)), skin, Vector3(-side * 0.032, fy, 0.004), Vector3(0, 0, 0), hand)
		Models._mi(Models.box(Vector3(0.076, 0.0185, 0.02)), skin, Vector3(side * 0.002, fy, -0.026), Vector3(0, 0, 0), hand)
	Models._mi(Models.box(Vector3(0.024, 0.024, 0.07)), skin, Vector3(-side * 0.018, 0.047, 0.004), Vector3(0, -side * 0.25, 0), hand)
	return {"upper": upper, "fore": fore, "hand": hand}

## 0.36: цвет кожи и рукавов — из редактора персонажа
static var skin_c := Color(0.86, 0.66, 0.5)
static var sleeve_c := Color(0.3, 0.36, 0.43)

static func set_look(lk: Dictionary) -> void:
	if lk.is_empty():
		return
	skin_c = Appearance.color(lk, "skin")
	sleeve_c = Appearance.color(lk, "top_c")

func build(wid: String, hid: String, att: Dictionary = {}) -> void:
	for c in get_children():
		c.queue_free()
	_mat_cache.clear()
	weapon_id = wid
	item_id = hid
	muzzle = null
	left_grip = null
	sight = null
	laser = null
	item = null
	var skin := Tex.color_mat(skin_c, {"roughness": 0.7})
	var sleeve := Tex.mat("cloth", sleeve_c, false, 3.0)
	var cuff := Tex.mat("cloth", sleeve_c.darkened(0.25), false, 3.0)
	arm_r = _make_arm(1.0, skin, sleeve, cuff)
	arm_l = _make_arm(-1.0, skin, sleeve, cuff)
	if wid == "fists":
		if hid == "":
			kind = "fists"
		elif Items.ITEMS.get(hid, {}).has("deploy"):
			kind = "deploy"
			item = Models.held_item(hid)
			item.scale = Vector3.ONE * 0.7
			add_child(item)
		else:
			kind = "item"
			item = Models.held_item(hid)
			(arm_r["hand"] as Node3D).add_child(item)
	else:
		item = Models.weapon(wid, att)
		item.scale = Vector3.ONE * (1.0 if wid == "pistol" else 0.82)
		(arm_r["hand"] as Node3D).add_child(item)
		if wid == "rock":
			kind = "rock"
		elif Items.WEAPONS[wid]["melee"]:
			kind = "melee"
		else:
			kind = "gun"
			muzzle = item.get_node_or_null("Muzzle")
			left_grip = item.get_node_or_null("LeftGrip")
			sight = item.get_node_or_null("Sight")
			laser = item.find_child("Beam", true, false) as Node3D
	for mi in find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.material_override = _vm_mat(m.material_override)
	var two_hands := kind == "fists" or kind == "gun" or kind == "deploy"
	for k in ["upper", "fore", "hand"]:
		(arm_l[k] as Node3D).visible = two_hands
	anim = ""
	draw_t = 1.0
	recoil = 0.0

# ---------- события ----------
func play(nm: String, dur: float) -> void:
	anim = nm
	anim_t = 0.0
	anim_dur = maxf(dur, 0.05)
	if nm == "punch":
		punch_side = -punch_side

func fire() -> void:
	recoil = 1.0
	recoil_seed = randf_range(-1.0, 1.0)

func hit_kick(strength: float = 1.0) -> void:
	kick = maxf(kick, strength)

func add_look(rel: Vector2) -> void:
	look_acc += rel

func landed(v: float) -> void:
	land = clampf(v / 12.0, 0.2, 1.0)

## Длительность взмаха для оружия со скорострельностью rate и момент удара (доля длительности)
static func swing_time(rate: float) -> float:
	return clampf(rate * 0.95, 0.42, 0.85)

const HIT_AT := 0.42

const VM_FOV := 80.0

## Точка дула там, где её ВИДНО на экране. Руки рисуются со своим FOV (80°), а мир — с FOV камеры (72°),
## поэтому настоящая позиция узла Muzzle не совпадает с нарисованным стволом: трассеры и стрелы
## вылетали сбоку от ствола и казались кривыми. Пересчитываем точку в проекцию камеры.
func muzzle_global() -> Vector3:
	return node_global(muzzle)

## То же для любого узла модели (дуло, лазер): где его видно на экране
func node_global(n: Node3D) -> Vector3:
	var cam := get_parent() as Camera3D
	var local := transform * Vector3(0.15, -0.1, -0.6)
	if n != null and is_instance_valid(n):
		if cam == null:
			return n.global_position
		local = cam.global_transform.affine_inverse() * n.global_position
	if cam == null:
		return global_transform * local
	var k := tan(deg_to_rad(cam.fov * 0.5)) / tan(deg_to_rad(VM_FOV * 0.5))
	local.x *= k
	local.y *= k
	return cam.global_transform * local

# ---------- ключевые кадры ----------
static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)

## keys: [[t, Vector3 смещение, Vector3 поворот], ...] по возрастанию t (0..1)
static func _keys(t: float, keys: Array) -> Array:
	if t <= float(keys[0][0]):
		return [keys[0][1], keys[0][2]]
	for i in range(1, keys.size()):
		var b: Array = keys[i]
		if t <= float(b[0]):
			var a: Array = keys[i - 1]
			var k := _ease((t - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0])))
			return [(a[1] as Vector3).lerp(b[1], k), (a[2] as Vector3).lerp(b[2], k)]
	var last: Array = keys.back()
	return [last[1], last[2]]

const Z := Vector3.ZERO
const K_SWING := [[0.0, Z, Z], [0.3, Vector3(0.05, 0.05, 0.03), Vector3(0.42, 0.15, -0.3)],
	[0.46, Vector3(-0.11, 0.0, -0.1), Vector3(-0.75, 0.3, 0.6)], [0.6, Vector3(-0.1, -0.01, -0.08), Vector3(-0.65, 0.25, 0.5)], [1.0, Z, Z]]
const K_SMASH := [[0.0, Z, Z], [0.3, Vector3(0.02, 0.07, 0.06), Vector3(0.6, 0, -0.1)],
	[0.46, Vector3(-0.05, -0.02, -0.16), Vector3(-0.6, 0.1, 0.25)], [0.62, Vector3(-0.04, -0.02, -0.12), Vector3(-0.45, 0.1, 0.2)], [1.0, Z, Z]]
const K_PUNCH := [[0.0, Z, Z], [0.18, Vector3(0.01, -0.01, 0.04), Vector3(0.1, 0, 0)],
	[0.42, Vector3(-0.1, 0.08, -0.12), Vector3(-0.15, 0.15, 0.35)], [0.6, Vector3(-0.08, 0.06, -0.09), Vector3(-0.1, 0.1, 0.3)], [1.0, Z, Z]]
const K_USE := [[0.0, Z, Z], [0.35, Vector3(-0.12, 0.08, 0.12), Vector3(0.6, 0.5, 0.1)], [0.7, Vector3(-0.12, 0.09, 0.11), Vector3(0.65, 0.5, 0.15)], [1.0, Z, Z]]
const K_RELOAD := [[0.0, Z, Z], [0.18, Vector3(-0.04, -0.04, 0.02), Vector3(0.3, 0.2, 0.5)], [0.82, Vector3(-0.04, -0.035, 0.02), Vector3(0.32, 0.2, 0.5)], [1.0, Z, Z]]
const K_RELOAD_L := [[0.0, Z, Z], [0.25, Z, Z], [0.42, Vector3(0.0, -0.3, 0.12), Vector3(0.8, 0, 0)], [0.6, Vector3(0.0, -0.3, 0.12), Vector3(0.8, 0, 0)], [0.78, Z, Z], [1.0, Z, Z]]

## Поза покоя правой кисти: [позиция, поворот] в осях камеры
func _rest() -> Array:
	match kind:
		"melee":
			# рукоять почти вертикально, лёгкий наклон вперёд и чуть влево на экране (~7°), лезвие/боёк смотрит вперёд.
			# Раньше крен был 0.35 рад и рукоять ложилась по диагонали через весь экран.
			if weapon_id == "torch":
				return [Vector3(0.23, -0.3, -0.5), Vector3(-0.22, -0.1, 0.02)]
			if weapon_id == "oil_lamp":
				# лампа висит на дужке под кулаком справа, чуть впереди — светит вокруг и не закрывает обзор
				return [Vector3(0.24, -0.14, -0.5), Vector3(0.0, 0.0, 0.05)]
			if weapon_id == "flashlight":
				# фонарик лежит в кулаке стеклом вперёд и светит туда же, куда смотрит камера
				return [Vector3(0.2, -0.25, -0.44), Vector3(-1.48, 0.06, 0.0)]
			return [Vector3(0.21, -0.28, -0.47), Vector3(-0.32, -0.14, 0.04)]
		"rock":
			return [Vector3(0.2, -0.27, -0.44), Vector3(0.2, -0.1, 0.3)]
		"gun":
			# ствол (и стрела) направлены в точку прицела в ~20 м: раньше лук был развёрнут на 0.6 рад
			# и стрела на тетиве смотрела далеко влево от прицела
			if weapon_id == "pistol":
				return [Vector3(0.17, -0.21, -0.45), Vector3(0.007, 0.008, 0.0)]
			if weapon_id == "bow":
				# лук справа и завален верхом вправо: камера смотрит на него сбоку (~25°) и видно изгиб плеч
				# и тетиву, а не ребро; стрела при этом по-прежнему летит в прицел
				return [Vector3(0.17, -0.2, -0.5), Vector3(0.01, 0.009, -0.3)]
			return [Vector3(0.15, -0.22, -0.46), Vector3(0.009, 0.007, 0.0)]
		"item":
			if item_id == "fishing_rod":
				# удочка: кулак у пояса, удилище смотрит вперёд и вверх
				return [Vector3(0.24, -0.32, -0.42), Vector3(-0.95, 0.0, -0.32)]
			return [Vector3(0.18, -0.27, -0.42), Vector3(0.35, 0.35, 0.15)]
		"deploy":
			return [Vector3(0.14, -0.3, -0.46), Vector3(0.0, 0.2, -1.2)]
	return [Vector3(0.19, -0.27, -0.44), Vector3(0.05, 0.12, 0.3)]

# ---------- кадр ----------
## moving, sprint, crouch — состояние игрока; bob — фаза шага; reload — доля перезарядки (0..1) или -1
func animate(dt: float, moving: bool, sprint: bool, crouch: bool, bob: float, reload: float) -> void:
	time += dt
	move_k = lerpf(move_k, 1.0 if moving else 0.0, minf(1.0, dt * 8.0))
	sprint_k = lerpf(sprint_k, 1.0 if sprint and moving else 0.0, minf(1.0, dt * 7.0))
	crouch_k = lerpf(crouch_k, 1.0 if crouch else 0.0, minf(1.0, dt * 8.0))
	draw_t = maxf(0.0, draw_t - dt / 0.35)
	recoil = maxf(0.0, recoil - dt * 7.0)
	land = maxf(0.0, land - dt * 4.0)
	kick = maxf(0.0, kick - dt * 6.0)
	if anim != "":
		anim_t += dt / anim_dur
		if anim_t >= 1.0:
			anim = ""
	# инерция при повороте камеры
	var sway_target := Vector2(clampf(-look_acc.x * 0.0018, -0.12, 0.12), clampf(-look_acc.y * 0.0018, -0.1, 0.1))
	look_acc = Vector2.ZERO
	sway = sway.lerp(sway_target, minf(1.0, dt * 9.0))

	var rest := _rest()
	var pos: Vector3 = rest[0]
	var rot: Vector3 = rest[1]
	# прицеливание: оружие ровно по центру, точка прицеливания (Sight) — на оси взгляда
	var ak := _ease(ads_k) if kind == "gun" and sight != null and item != null else 0.0
	if ak > 0.0:
		var ap := ads_pose()
		pos = pos.lerp(ap[0], ak)
		rot = rot.lerp(ap[1], ak)
	var lpos := Vector3.ZERO
	var lrot := Vector3.ZERO
	var l_off := [Z, Z]

	# анимация действия
	var a := [Z, Z]
	match anim:
		"swing":
			a = _keys(anim_t, K_SWING)
		"smash":
			a = _keys(anim_t, K_SMASH)
		"use":
			a = _keys(anim_t, K_USE)
		"punch":
			if punch_side > 0.0:
				a = _keys(anim_t, K_PUNCH)
			else:
				var pk := _keys(anim_t, K_PUNCH)
				l_off = [Vector3(-(pk[0] as Vector3).x, (pk[0] as Vector3).y, (pk[0] as Vector3).z), Vector3((pk[1] as Vector3).x, -(pk[1] as Vector3).y, -(pk[1] as Vector3).z)]
	if reload >= 0.0 and kind == "gun":
		a = _keys(reload, K_RELOAD)
		var lk := _keys(reload, K_RELOAD_L)
		l_off = [l_off[0] + lk[0], l_off[1] + lk[1]]
	pos += a[0]
	rot += a[1]

	# ходьба, дыхание, бег, присед
	var bob_amp := (1.0 + sprint_k * 1.2) * move_k
	var breath := sin(time * 1.8)
	var common_p := Vector3(cos(bob) * 0.013 * bob_amp, -absf(sin(bob)) * 0.018 * bob_amp + breath * 0.004 - land * 0.05 - crouch_k * 0.012, 0)
	var common_r := Vector3(breath * 0.012 + land * 0.15, 0, cos(bob) * 0.035 * bob_amp)
	# инерция
	common_p += Vector3(sway.x * 0.18, sway.y * 0.15, 0)
	common_r += Vector3(sway.y * 0.9, sway.x * 1.1, sway.x * 0.6)
	# в прицеле оружие почти не качается
	common_p *= 1.0 - 0.85 * ak
	common_r *= 1.0 - 0.85 * ak
	# бег: оружие опускается и отводится
	if kind == "gun":
		pos += Vector3(-0.03, -0.05, 0.05) * sprint_k
		rot += Vector3(-0.45, 0.75, 0.3) * sprint_k
	else:
		pos += Vector3(0.0, -0.03, 0.05) * sprint_k
		rot += Vector3(-0.35, 0.0, 0.2) * sprint_k
	# отдача: назад и вверх, лёгкий случайный крен
	if kind == "gun":
		var rk := recoil * recoil
		pos += Vector3(0.0, 0.012 * (1.0 - 0.5 * ak), 0.075 * (1.0 - 0.4 * ak)) * rk
		rot += Vector3(0.3 * (1.0 - 0.6 * ak), recoil_seed * 0.04 * (1.0 - ak), recoil_seed * 0.06 * (1.0 - ak)) * rk
	# отскок при попадании по цели/ресурсу
	rot += Vector3(0.35, 0, -0.1) * kick
	pos += Vector3(0.0, 0.02, 0.04) * kick
	# доставание предмета
	var e := _ease(draw_t)
	pos += Vector3(0.02, -0.32, 0.06) * e
	rot += Vector3(-0.9, 0.2, 0.3) * e
	pos += common_p
	rot += common_r

	# факел: пламя дрожит, свет мерцает
	if item != null and weapon_id == "torch":
		var fl := item.get_node_or_null("Flame") as Node3D
		if fl != null:
			fl.scale = Vector3(1.0 + sin(time * 17.0) * 0.08, 1.0 + sin(time * 11.0 + 1.3) * 0.16 + sin(time * 23.0) * 0.06, 1.0 + cos(time * 15.0) * 0.08)
		var li := item.get_node_or_null("Light") as OmniLight3D
		if li != null:
			li.light_energy = 1.5 + sin(time * 9.0) * 0.18 + sin(time * 23.0 + 0.7) * 0.12
	# масляная лампа: огонёк под стеклом дрожит еле заметно
	elif item != null and weapon_id == "oil_lamp":
		var lf := item.get_node_or_null("Flame") as Node3D
		if lf != null:
			lf.scale = Vector3(1.0, 1.0 + sin(time * 13.0) * 0.07 + sin(time * 29.0) * 0.03, 1.0)
		var ll := item.get_node_or_null("Light") as OmniLight3D
		if ll != null:
			ll.light_energy = 1.35 + sin(time * 7.0) * 0.05 + sin(time * 19.0 + 0.4) * 0.03
	var grip_r := Transform3D(Basis.from_euler(rot), pos)
	_solve(arm_r, SH_R, grip_r, 1.0)

	# левая рука
	if kind == "gun" and left_grip != null:
		var hand_r: Node3D = arm_r["hand"]
		var lg: Transform3D = hand_r.transform * item.transform * left_grip.transform
		# кисть обхватывает цевьё снизу: ось хвата вдоль ствола
		var fwd: Vector3 = -lg.basis.z.normalized()
		var down: Vector3 = (lg.basis * Vector3(-0.45, -1.0, 0.0)).normalized()
		var y_ax := fwd
		var z_ax := (down - y_ax * down.dot(y_ax)).normalized()
		var x_ax := y_ax.cross(z_ax).normalized()
		var lb := Basis(x_ax, y_ax, z_ax)
		if weapon_id == "pistol":
			lb = lg.basis * Basis.from_euler(Vector3(0.0, -0.4, 0.5))
		var lt := Transform3D(lb * Basis.from_euler(l_off[1]), lg.origin + l_off[0])
		_solve(arm_l, SH_L, lt, -1.0)
	elif kind == "fists":
		var lp: Vector3 = Vector3(-0.19, -0.27, -0.44) + l_off[0] + Vector3(-common_p.x, common_p.y, common_p.z) + Vector3(0, -0.32, 0.06) * e
		var lr: Vector3 = Vector3(0.05, -0.12, -0.3) + l_off[1] + Vector3(common_r.x, -common_r.y, -common_r.z) + Vector3(-0.9, -0.2, -0.3) * e
		lp += Vector3(0.0, -0.03, 0.05) * sprint_k
		_solve(arm_l, SH_L, Transform3D(Basis.from_euler(lr), lp), -1.0)
	elif kind == "deploy":
		var dp := Vector3(-pos.x, pos.y, pos.z)
		var dr := Vector3(rot.x, -rot.y, -rot.z)
		_solve(arm_l, SH_L, Transform3D(Basis.from_euler(dr), dp), -1.0)
		if item != null:
			item.position = Vector3(0.0, pos.y - 0.07, pos.z - 0.01)
			item.rotation = Vector3(rot.x * 0.5 + 0.25, 0.4, 0)

## Поза кисти при прицеливании: [позиция, поворот]. Оружие ровно, точка Sight — на оси камеры (по центру экрана)
## на удобном для глаза расстоянии: целик пистолета ~32 см, приклад двустволки и винтовки — у плеча
func ads_pose() -> Array:
	if weapon_id == "bow" and sight != null and item != null:
		# лук при прицеливании (0.18): рукоять внизу слева от прицела, лук завален верхом влево и отодвинут
		# на полметра — плечи и кисть уходят к краю экрана, а стрела смотрит в прицел и центр остаётся открытым
		var br := Vector3(0.0, 0.0, 0.45)
		var bsp: Vector3 = Basis.from_euler(br) * (item.transform * sight.position)
		return [Vector3(-0.075, -0.085, -0.5) - bsp, br]
	var ar := Vector3(0.0, 0.0, -0.1) if weapon_id == "bow" else Vector3.ZERO
	var eye_z := -0.32
	match weapon_id:
		"shotgun":
			eye_z = -0.2
		"rifle":
			eye_z = -0.14
		"bow":
			eye_z = -0.3
	if sight == null or item == null:
		return [Vector3(0.0, -0.1, eye_z), ar]
	var sp: Vector3 = Basis.from_euler(ar) * (item.transform * sight.position)
	return [Vector3(0.0, 0.0, eye_z) - sp, ar]

## Двухзвенный IK: плечо sh, кисть в grip (точка хвата и оси кисти)
func _solve(arm: Dictionary, sh: Vector3, grip: Transform3D, side: float) -> void:
	var wrist := grip * WRIST
	var d := wrist - sh
	var dist := clampf(d.length(), 0.1, L1 + L2 - 0.003)
	var dn := d.normalized()
	# локоть смотрит вниз и наружу
	var pole := Vector3(side * 0.7, -1.0, 0.2)
	var n := pole - dn * pole.dot(dn)
	if n.length() < 0.001:
		n = Vector3(0, -1, 0)
	n = n.normalized()
	var ca := clampf((L1 * L1 + dist * dist - L2 * L2) / (2.0 * L1 * dist), -1.0, 1.0)
	var ang := acos(ca)
	var u := dn * cos(ang) + n * sin(ang)
	var elbow := sh + u * L1
	var reach := sh + dn * dist
	var f := (reach - elbow).normalized()
	var upper: Node3D = arm["upper"]
	var fore: Node3D = arm["fore"]
	var hand: Node3D = arm["hand"]
	upper.transform = Transform3D(_look(u, -n), sh)
	fore.transform = Transform3D(_look(f, grip.basis.y), elbow)
	# если рука не дотягивается — кисть остаётся на конце руки
	hand.transform = Transform3D(grip.basis, grip.origin + (reach - wrist))

static func _look(dir: Vector3, up: Vector3) -> Basis:
	var u := up
	if absf(dir.normalized().dot(u.normalized())) > 0.97:
		u = Vector3(0, 0, 1) if absf(dir.y) > 0.9 else Vector3.UP
	return Basis.looking_at(dir, u)
