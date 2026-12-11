class_name Humanoid
extends Node3D
## Процедурная модель человека/зомби из боксов с анимацией в коде. Лицом смотрит в +Z.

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

const PALETTES := {
	"villager": {"skin": Color(0.77, 0.55, 0.36), "shirts": [Color(0.85, 0.78, 0.6), Color(0.5, 0.63, 0.72), Color(0.65, 0.77, 0.54), Color(0.85, 0.63, 0.48)], "pants": Color(0.42, 0.35, 0.25)},
	"trader": {"skin": Color(0.69, 0.48, 0.3), "shirts": [Color(0.35, 0.49, 0.6)], "pants": Color(0.3, 0.24, 0.16)},
	"bandit": {"skin": Color(0.82, 0.63, 0.48), "shirts": [Color(0.17, 0.17, 0.17), Color(0.23, 0.2, 0.15), Color(0.25, 0.19, 0.19)], "pants": Color(0.16, 0.19, 0.23)},
	"player": {"skin": Color(0.86, 0.66, 0.5), "shirts": [Color(0.22, 0.42, 0.62), Color(0.62, 0.36, 0.16), Color(0.3, 0.5, 0.28), Color(0.55, 0.2, 0.42)], "pants": Color(0.3, 0.3, 0.26)},
	"guard": {"skin": Color(0.74, 0.52, 0.34), "shirts": [Color(0.3, 0.42, 0.24), Color(0.36, 0.44, 0.28)], "pants": Color(0.33, 0.26, 0.18)},
	"zombie": {"skin": Color(0.44, 0.56, 0.35), "shirts": [Color(0.35, 0.32, 0.28), Color(0.29, 0.35, 0.42), Color(0.42, 0.29, 0.23), Color(0.47, 0.44, 0.38)], "pants": Color(0.23, 0.23, 0.27)},
}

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

func build(kind: String, weapon_id: String = "") -> Humanoid:
	var pal: Dictionary = PALETTES[kind]
	var skin_m := Tex.color_mat(pal["skin"])
	var shirts: Array = pal["shirts"]
	var shirt_m := Tex.mat("cloth", shirts[randi() % shirts.size()], false, 1.0)
	var pants_m := Tex.mat("cloth", pal["pants"], false, 1.0)
	body = Node3D.new(); add_child(body)
	hips = Node3D.new(); hips.position.y = 0.95; body.add_child(hips)
	_box(Vector3(0.5, 0.66, 0.28), shirt_m, Vector3(0, 0.33, 0), hips)
	head_pivot = Node3D.new(); head_pivot.position.y = 0.7; hips.add_child(head_pivot)
	_box(Vector3(0.32, 0.34, 0.32), skin_m, Vector3(0, 0.17, 0), head_pivot)
	var face := MeshInstance3D.new()
	var q := QuadMesh.new(); q.size = Vector2(0.32, 0.34)
	face.mesh = q
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = Tex.face(kind)
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	fm.roughness = 0.9
	face.material_override = fm
	face.position = Vector3(0, 0.17, 0.162)
	head_pivot.add_child(face)
	meshes.append(face)

	arm_l = _make_arm(1.0, shirt_m, skin_m)
	arm_r = _make_arm(-1.0, shirt_m, skin_m)
	leg_l = _make_leg(1.0, pants_m)
	leg_r = _make_leg(-1.0, pants_m)

	match kind:
		"villager":
			if randf() < 0.7:
				var hat := Tex.mat("thatch", Color(1, 0.95, 0.8), false, 1.0)
				_cyl(0.34, 0.36, 0.03, hat, Vector3(0, 0.35, 0), head_pivot, 12)
				_cyl(0.0, 0.2, 0.18, hat, Vector3(0, 0.44, 0), head_pivot, 10)
			else:
				_box(Vector3(0.34, 0.08, 0.34), Tex.color_mat(Color(0.16, 0.1, 0.06)), Vector3(0, 0.36, 0), head_pivot)
		"guard":
			# кожаный шлем, наплечный ремень и жилет
			var leather := Tex.mat("leather", Color.WHITE, false, 1.0, {"roughness": 0.75})
			_cyl(0.19, 0.2, 0.14, leather, Vector3(0, 0.34, 0), head_pivot, 10)
			_box(Vector3(0.36, 0.04, 0.36), leather, Vector3(0, 0.29, 0), head_pivot)
			_box(Vector3(0.52, 0.42, 0.3), leather, Vector3(0, 0.4, 0), hips)
			_box(Vector3(0.54, 0.08, 0.32), Tex.color_mat(Color(0.2, 0.14, 0.08)), Vector3(0, 0.05, 0), hips)
		"trader":
			var hat_m := Tex.mat("leather", Color(0.98, 1.0, 0.95), false, 1.0, {"roughness": 0.8})
			_cyl(0.32, 0.32, 0.03, hat_m, Vector3(0, 0.35, 0), head_pivot, 14)
			_cyl(0.19, 0.2, 0.18, hat_m, Vector3(0, 0.44, 0), head_pivot, 14)
			_box(Vector3(0.42, 0.5, 0.22), Tex.mat("canvas", Color(0.6, 0.45, 0.25), false, 1.0), Vector3(0, 0.35, -0.25), hips)
			_box(Vector3(0.52, 0.06, 0.3), Tex.color_mat(Color(0.54, 0.42, 0.23)), Vector3(0, 0.05, 0), hips)
		"bandit":
			var red := Tex.mat("cloth", Color(0.56, 0.1, 0.1), false, 1.0)
			_box(Vector3(0.35, 0.1, 0.35), red, Vector3(0, 0.33, 0), head_pivot)
			_box(Vector3(0.12, 0.08, 0.2), red, Vector3(0, 0.3, -0.22), head_pivot)
			_box(Vector3(0.54, 0.08, 0.32), Tex.color_mat(Color(0.23, 0.16, 0.1)), Vector3(0, 0.05, 0), hips)
			var strap := _box(Vector3(0.08, 0.75, 0.31), Tex.color_mat(Color(0.29, 0.23, 0.16)), Vector3(0, 0.33, 0), hips)
			strap.rotation.z = 0.7
		"player":
			# рюкзак и кепка — так выглядят другие игроки в сетевой игре
			_box(Vector3(0.4, 0.46, 0.2), Tex.mat("canvas", Color(0.36, 0.33, 0.22), false, 1.0), Vector3(0, 0.34, -0.24), hips)
			_box(Vector3(0.34, 0.08, 0.34), Tex.color_mat(Color(0.18, 0.2, 0.22)), Vector3(0, 0.36, 0), head_pivot)
			_box(Vector3(0.3, 0.03, 0.14), Tex.color_mat(Color(0.18, 0.2, 0.22)), Vector3(0, 0.33, 0.22), head_pivot)
		"zombie":
			_box(Vector3(0.2, 0.15, 0.02), skin_m, Vector3(0.1, 0.2, 0.145), hips)
			_box(Vector3(0.12, 0.2, 0.02), Tex.color_mat(Color(0.35, 0.1, 0.1)), Vector3(-0.12, 0.45, 0.145), hips)

	set_weapon(weapon_id)
	return self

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
		quiver.position = Vector3(0.12, 0.42, -0.2)
		quiver.rotation.z = -0.35
		hips.add_child(quiver)
		_cyl(0.065, 0.055, 0.5, Tex.mat("canvas", Color(0.45, 0.3, 0.18), false, 1.0), Vector3.ZERO, quiver, 8)
		var fm := Tex.color_mat(Color(0.92, 0.9, 0.85))
		for i in 4:
			_box(Vector3(0.02, 0.1, 0.004), fm, Vector3((i % 2) * 0.04 - 0.02, 0.3, (i / 2) * 0.04 - 0.02), quiver)

func _make_arm(side: float, shirt_m: Material, skin_m: Material) -> Node3D:
	var p := Node3D.new()
	p.position = Vector3(side * 0.33, 0.62, 0)
	hips.add_child(p)
	_box(Vector3(0.15, 0.36, 0.15), shirt_m, Vector3(0, -0.16, 0), p)
	_box(Vector3(0.13, 0.32, 0.13), skin_m, Vector3(0, -0.48, 0), p)
	return p

func _make_leg(side: float, pants_m: Material) -> Node3D:
	var p := Node3D.new()
	p.position = Vector3(side * 0.13, 0.95, 0)
	body.add_child(p)
	# бедро и голень с коленом; ботинок — на голени
	_box(Vector3(0.19, 0.48, 0.2), pants_m, Vector3(0, -0.23, 0), p)
	var kn := Node3D.new()
	kn.name = "Knee"
	kn.position = Vector3(0, -0.46, 0)
	p.add_child(kn)
	_box(Vector3(0.18, 0.44, 0.19), pants_m, Vector3(0, -0.2, 0), kn)
	_box(Vector3(0.2, 0.1, 0.3), Tex.color_mat(Color(0.16, 0.12, 0.09)), Vector3(0, -0.42, 0.04), kn)
	if side > 0.0:
		knee_l = kn
	else:
		knee_r = kn
	return p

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
	# в жесте предмет из руки убран (как в Rust), потом возвращается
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
		var skin: Material = Tex.color_mat(Color(0.86, 0.68, 0.52))
		for c in arm_r.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).position.y < -0.4:
				skin = (c as MeshInstance3D).material_override if (c as MeshInstance3D).material_override != null else (c as MeshInstance3D).get_active_material(0)
		thumb = _box(Vector3(0.05, 0.05, 0.13), skin, Vector3.ZERO, arm_r)
	thumb.visible = true
	thumb.position = Vector3(0, -0.6, 0.11 * float(dir))

func set_overlay(m: Material) -> void:
	for mi in meshes:
		if is_instance_valid(mi):
			mi.material_overlay = m
