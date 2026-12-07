class_name SharkModel
extends Humanoid
## Модель акулы (0.20): веретенообразное тело, спинной плавник над водой, хвост виляет. Смотрит в +Z.

var tail: Node3D
var jaw: Node3D

func build(_kind: String, _weapon_id: String = "") -> Humanoid:
	var skin := Tex.color_mat(Color(0.38, 0.44, 0.5), {"roughness": 0.45})
	var belly := Tex.color_mat(Color(0.86, 0.88, 0.88), {"roughness": 0.5})
	var dark := Tex.color_mat(Color(0.05, 0.05, 0.06), {"roughness": 0.3})
	body = Node3D.new()
	add_child(body)
	hips = body
	# тело — сплюснутые цилиндры, сужающиеся к хвосту
	var t1 := _cyl(0.34, 0.42, 1.1, skin, Vector3(0, 0, 0.25), body, 10)
	t1.rotation.x = PI / 2.0
	var t2 := _cyl(0.42, 0.22, 0.9, skin, Vector3(0, 0, -0.7), body, 10)
	t2.rotation.x = PI / 2.0
	var nose := _cyl(0.06, 0.34, 0.6, skin, Vector3(0, 0, 1.08), body, 10)
	nose.rotation.x = PI / 2.0
	var bl := _box(Vector3(0.5, 0.12, 1.6), belly, Vector3(0, -0.28, 0.2), body)
	bl.scale = Vector3(1, 1, 1)
	# спинной плавник — торчит над водой
	var fin := _box(Vector3(0.06, 0.55, 0.45), skin, Vector3(0, 0.55, 0.0), body)
	fin.rotation.x = -0.45
	# грудные плавники
	for s in [-1.0, 1.0]:
		var pf := _box(Vector3(0.55, 0.04, 0.3), skin, Vector3(s * 0.45, -0.2, 0.35), body)
		pf.rotation = Vector3(0, s * 0.4, s * -0.35)
		# глаза
		_box(Vector3(0.05, 0.06, 0.06), dark, Vector3(s * 0.22, 0.08, 1.05), body)
	jaw = Node3D.new()
	jaw.position = Vector3(0, -0.18, 1.05)
	body.add_child(jaw)
	_box(Vector3(0.36, 0.06, 0.3), belly, Vector3(0, 0, 0.0), jaw)
	tail = Node3D.new()
	tail.position = Vector3(0, 0, -1.15)
	body.add_child(tail)
	var tu := _box(Vector3(0.05, 0.7, 0.32), skin, Vector3(0, 0.25, -0.2), tail)
	tu.rotation.x = 0.6
	var td := _box(Vector3(0.05, 0.4, 0.24), skin, Vector3(0, -0.15, -0.15), tail)
	td.rotation.x = -0.6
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
