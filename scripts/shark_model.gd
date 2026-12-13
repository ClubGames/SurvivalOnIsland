class_name SharkModel
extends Humanoid
## Модель акулы (0.20): веретенообразное тело, спинной плавник над водой, хвост виляет. Смотрит в +Z.

var tail: Node3D
var jaw: Node3D

func build(_kind: String, _weapon_id: String = "") -> Humanoid:
	var skin := Tex.tint("skin", Color(0.38, 0.44, 0.5), 2.0, {"roughness": 0.45})
	var back := Tex.tint("skin", Color(0.3, 0.35, 0.41), 2.0, {"roughness": 0.45})
	var belly := Tex.tint("skin", Color(0.86, 0.88, 0.88), 2.0, {"roughness": 0.5})
	var dark := Tex.color_mat(Color(0.04, 0.04, 0.05), {"roughness": 0.2})
	var gum := Tex.color_mat(Color(0.45, 0.12, 0.12), {"roughness": 0.5})
	var tooth := Tex.color_mat(Color(0.95, 0.93, 0.86), {"roughness": 0.4})
	body = Node3D.new()
	add_child(body)
	hips = body
	# тело — вытянутый эллипсоид, тёмная спина и светлое брюхо, сужение к хвостовому стеблю
	_sp(body, skin, Vector3(0, 0, 0.1), Vector3(0.4, 0.42, 1.15))
	_sp(body, back, Vector3(0, 0.1, 0.0), Vector3(0.33, 0.33, 1.0))
	_sp(body, belly, Vector3(0, -0.12, 0.18), Vector3(0.35, 0.3, 1.02))
	_cy(body, skin, Vector3(0, 0.0, -0.85), 0.24, 0.08, 0.62, Vector3(PI / 2.0, 0, 0), 0.9, 12)
	# спинной плавник — торчит над водой (треугольный, отогнут назад)
	_pr(body, back, Vector3(0, 0.56, -0.05), Vector3(0.6, 0.55, 0.06), 0.85, Basis(Vector3.UP, PI / 2.0))
	# второй спинной и анальный плавники
	_pr(body, back, Vector3(0, 0.22, -0.95), Vector3(0.18, 0.14, 0.03), 0.85, Basis(Vector3.UP, PI / 2.0))
	for s in [-1.0, 1.0]:
		# грудные плавники
		_sp(body, skin, Vector3(s * 0.45, -0.22, 0.35), Vector3(0.34, 0.025, 0.14), Vector3(0, s * 0.5, s * -0.3))
		_sp(body, skin, Vector3(s * 0.14, -0.2, -0.65), Vector3(0.1, 0.015, 0.06), Vector3(0, s * 0.5, s * -0.2))
		# глаза и жаберные щели
		_sp(body, dark, Vector3(s * 0.25, 0.08, 0.9), Vector3(0.03, 0.03, 0.03))
		for i in 5:
			_bx(body, dark, Vector3(s * (0.375 - float(i) * 0.008), -0.02, 0.62 - float(i) * 0.065), Vector3(0.012, 0.2 - float(i) * 0.012, 0.014), Vector3(0, 0, s * 0.15))
	# морда снизу: тёмная щель рта
	_bx(body, gum, Vector3(0, -0.2, 1.0), Vector3(0.3, 0.02, 0.1))
	jaw = Node3D.new()
	jaw.position = Vector3(0, -0.18, 1.05)
	body.add_child(jaw)
	_sp(jaw, belly, Vector3(0, -0.02, -0.04), Vector3(0.24, 0.05, 0.18))
	_cy(jaw, gum, Vector3(0, 0.02, 0.0), 0.18, 0.18, 0.02, Vector3.ZERO, 0.6, 14)
	for i in 7:
		var a := (float(i) - 3.0) * 0.38
		_pr(jaw, tooth, Vector3(sin(a) * 0.16, 0.05, cos(a) * 0.095 - 0.02), Vector3(0.03, 0.045, 0.006), 0.5, Basis(Vector3.UP, a))
	tail = Node3D.new()
	tail.position = Vector3(0, 0, -1.15)
	body.add_child(tail)
	# хвост: верхняя лопасть длиннее нижней
	_pr(tail, back, Vector3(0, 0.26, -0.12), Vector3(0.3, 0.62, 0.05), 0.9, Basis(Vector3.RIGHT, -0.55) * Basis(Vector3.UP, PI / 2.0))
	_pr(tail, skin, Vector3(0, -0.14, -0.08), Vector3(0.22, 0.36, 0.05), 0.15, Basis(Vector3.RIGHT, PI + 0.6) * Basis(Vector3.UP, PI / 2.0))
	_sp(tail, skin, Vector3(0, 0, -0.02), Vector3(0.07, 0.09, 0.1))
	_flush()
	for mi in meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return self

func set_weapon(_weapon_id: String) -> void:
	pass

func animate(phase: float, speed: float, _pose: String, attack: float, dead: float, _aim: bool) -> void:
	if tail == null:
		return
	var k := 0.35 + minf(1.0, speed / 5.0)
	tail.rotation.y = sin(phase * 2.2) * 0.45 * k
	body.rotation.y = sin(phase * 2.2 + 1.2) * 0.06 * k
	jaw.rotation.x = attack * 0.6
	if dead > 0.0:
		body.rotation.z = minf(1.0, dead * 1.5) * PI      # кверху брюхом
