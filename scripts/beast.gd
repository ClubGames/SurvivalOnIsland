class_name Beast
extends Humanoid
## Процедурная модель четвероногого (олень, кабан, волк) из боксов и цилиндров.
## Смотрит в +Z, анимация в коде: рысь/галоп, щипание травы, бросок, падение на бок.

var species := "deer"
var torso: Node3D
var legs: Array = []          # [ПЛ, ПП, ЗЛ, ЗП] — шарниры у плеча/бедра
var tail: Node3D
var leg_h := 0.6
var grazing := false

const LOOKS := {
	# len — длина корпуса, h — высота спины, leg — длина ноги, w — ширина, col — шерсть, belly — живот
	"deer": {"len": 1.05, "h": 1.0, "leg": 0.62, "w": 0.32, "col": Color(0.56, 0.38, 0.22), "belly": Color(0.86, 0.76, 0.6)},
	"boar": {"len": 0.95, "h": 0.72, "leg": 0.34, "w": 0.42, "col": Color(0.3, 0.24, 0.19), "belly": Color(0.38, 0.31, 0.25)},
	"wolf": {"len": 0.92, "h": 0.74, "leg": 0.44, "w": 0.3, "col": Color(0.47, 0.46, 0.45), "belly": Color(0.78, 0.76, 0.72)},
}

func build(kind: String, _weapon_id: String = "") -> Humanoid:
	species = kind if LOOKS.has(kind) else "deer"
	var L: Dictionary = LOOKS[species]
	var tone := randf_range(0.88, 1.1)
	var col: Color = (L["col"] as Color) * tone
	col.a = 1.0
	var fur := Tex.color_mat(col, {"roughness": 0.95})
	var belly := Tex.color_mat(L["belly"], {"roughness": 0.95})
	var dark := Tex.color_mat(Color(0.08, 0.07, 0.06), {"roughness": 0.6})
	var hoof := Tex.color_mat(Color(0.15, 0.12, 0.1), {"roughness": 0.7})
	var ln: float = L["len"]
	var hh: float = L["h"]
	var w: float = L["w"]
	leg_h = L["leg"]
	body = Node3D.new()
	add_child(body)
	torso = Node3D.new()
	torso.position.y = leg_h
	body.add_child(torso)
	hips = torso
	var th := hh - leg_h + 0.06       # толщина корпуса
	_box(Vector3(w, th, ln), fur, Vector3(0, th * 0.5, 0), torso)
	_box(Vector3(w * 0.86, th * 0.35, ln * 0.8), belly, Vector3(0, th * 0.12, 0), torso)
	# ноги
	legs.clear()
	var lw := 0.07 if species == "deer" else (0.1 if species == "boar" else 0.08)
	for i in 4:
		var front := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var lp := Node3D.new()
		lp.position = Vector3(side * (w * 0.5 - lw * 0.5), leg_h + 0.04, (ln * 0.5 - 0.1) if front else (-ln * 0.5 + 0.12))
		body.add_child(lp)
		_box(Vector3(lw, leg_h * 0.55, lw * 1.25), fur, Vector3(0, -leg_h * 0.27, 0), lp)
		_box(Vector3(lw * 0.75, leg_h * 0.5, lw * 0.85), fur if species != "deer" else belly, Vector3(0, -leg_h * 0.74, 0), lp)
		_box(Vector3(lw * 0.85, 0.05, lw * 1.0), hoof, Vector3(0, -leg_h - 0.015, 0.005), lp)
		legs.append(lp)
	leg_l = legs[0]
	leg_r = legs[1]
	# голова
	head_pivot = Node3D.new()
	torso.add_child(head_pivot)
	match species:
		"deer":
			head_pivot.position = Vector3(0, th * 0.8, ln * 0.5 - 0.02)
			var neck := _box(Vector3(0.15, 0.48, 0.17), fur, Vector3(0, 0.2, 0.07), head_pivot)
			neck.rotation.x = 0.45
			_box(Vector3(0.17, 0.16, 0.3), fur, Vector3(0, 0.44, 0.22), head_pivot)
			_box(Vector3(0.11, 0.1, 0.12), belly, Vector3(0, 0.4, 0.38), head_pivot)
			_box(Vector3(0.06, 0.05, 0.04), dark, Vector3(0, 0.42, 0.44), head_pivot)
			for s in [-1.0, 1.0]:
				var ear := _box(Vector3(0.05, 0.13, 0.03), fur, Vector3(s * 0.11, 0.55, 0.15), head_pivot)
				ear.rotation.z = -s * 0.7
				_box(Vector3(0.025, 0.025, 0.025), dark, Vector3(s * 0.085, 0.47, 0.3), head_pivot)
			if randf() < 0.55:
				# рога у самца
				var horn := Tex.color_mat(Color(0.82, 0.74, 0.6), {"roughness": 0.8})
				for s in [-1.0, 1.0]:
					var a1 := _cyl(0.014, 0.022, 0.32, horn, Vector3(s * 0.07, 0.66, 0.12), head_pivot, 5)
					a1.rotation = Vector3(-0.35, 0, -s * 0.45)
					var a2 := _cyl(0.01, 0.016, 0.2, horn, Vector3(s * 0.17, 0.8, 0.18), head_pivot, 5)
					a2.rotation = Vector3(0.5, 0, -s * 0.2)
					var a3 := _cyl(0.008, 0.013, 0.16, horn, Vector3(s * 0.12, 0.78, 0.04), head_pivot, 5)
					a3.rotation = Vector3(-0.8, 0, -s * 0.3)
			tail = Node3D.new()
			tail.position = Vector3(0, th * 0.85, -ln * 0.5)
			torso.add_child(tail)
			_box(Vector3(0.09, 0.12, 0.05), belly, Vector3(0, -0.04, -0.02), tail)
		"boar":
			head_pivot.position = Vector3(0, th * 0.55, ln * 0.5 - 0.04)
			_box(Vector3(0.32, 0.3, 0.3), fur, Vector3(0, 0.0, 0.12), head_pivot)
			var snout := _box(Vector3(0.2, 0.17, 0.2), fur, Vector3(0, -0.06, 0.32), head_pivot)
			snout.rotation.x = 0.2
			_box(Vector3(0.14, 0.11, 0.03), Tex.color_mat(Color(0.45, 0.33, 0.3)), Vector3(0, -0.08, 0.43), head_pivot)
			var tusk := Tex.color_mat(Color(0.93, 0.9, 0.8), {"roughness": 0.5})
			for s in [-1.0, 1.0]:
				var t1 := _cyl(0.0, 0.016, 0.11, tusk, Vector3(s * 0.09, -0.07, 0.38), head_pivot, 5)
				t1.rotation = Vector3(-0.5, 0, s * 0.5)
				var ear2 := _box(Vector3(0.07, 0.1, 0.03), fur, Vector3(s * 0.12, 0.17, 0.05), head_pivot)
				ear2.rotation = Vector3(-0.3, 0, -s * 0.5)
				_box(Vector3(0.03, 0.03, 0.03), dark, Vector3(s * 0.1, 0.05, 0.26), head_pivot)
			# щетина по хребту
			for i in 6:
				_box(Vector3(0.05, 0.08, 0.12), Tex.color_mat(Color(col.r * 0.6, col.g * 0.6, col.b * 0.6)), Vector3(0, th + 0.02, ln * 0.35 - i * 0.13), torso)
			tail = Node3D.new()
			tail.position = Vector3(0, th * 0.8, -ln * 0.5)
			torso.add_child(tail)
			_cyl(0.01, 0.015, 0.16, fur, Vector3(0, -0.07, -0.02), tail, 4)
		_:
			head_pivot.position = Vector3(0, th * 0.7, ln * 0.5 - 0.02)
			var neck2 := _box(Vector3(0.2, 0.26, 0.22), fur, Vector3(0, 0.06, 0.06), head_pivot)
			neck2.rotation.x = 0.6
			_box(Vector3(0.22, 0.2, 0.22), fur, Vector3(0, 0.15, 0.18), head_pivot)
			_box(Vector3(0.11, 0.1, 0.2), belly, Vector3(0, 0.1, 0.36), head_pivot)
			_box(Vector3(0.05, 0.04, 0.04), dark, Vector3(0, 0.14, 0.46), head_pivot)
			for s in [-1.0, 1.0]:
				var ear3 := _cyl(0.0, 0.045, 0.12, fur, Vector3(s * 0.07, 0.3, 0.13), head_pivot, 4)
				ear3.rotation.z = -s * 0.2
				_box(Vector3(0.03, 0.025, 0.02), Tex.color_mat(Color(0.9, 0.75, 0.2), {"emission": Color(0.5, 0.4, 0.05), "emission_energy": 0.6}), Vector3(s * 0.065, 0.2, 0.29), head_pivot)
			tail = Node3D.new()
			tail.position = Vector3(0, th * 0.8, -ln * 0.5)
			torso.add_child(tail)
			var tl := _cyl(0.035, 0.06, 0.38, fur, Vector3(0, -0.14, -0.08), tail, 6)
			tl.rotation.x = -0.45
	for mi in meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return self

func set_weapon(_weapon_id: String) -> void:
	pass

func animate(phase: float, speed: float, _pose: String, attack: float, dead: float, _aim: bool) -> void:
	if torso == null:
		return
	var run := speed > 4.0
	var k := minf(1.0, speed / 2.0)
	var amp := (0.85 if run else 0.5) * k
	var ph := phase * (0.75 if run else 1.0)
	# рысь: диагональные пары ног вместе, галоп — передние и задние парами
	for i in legs.size():
		var lp: Node3D = legs[i]
		var off := 0.0
		if run:
			off = 0.0 if i < 2 else PI * 0.8
			off += 0.25 * float(i % 2)
		else:
			off = 0.0 if (i == 0 or i == 3) else PI
		lp.rotation.x = sin(ph + off) * amp
	torso.position.y = leg_h + absf(sin(ph)) * k * (0.07 if run else 0.025)
	torso.rotation.x = sin(ph * 2.0) * 0.04 * k if not run else sin(ph) * 0.08
	head_pivot.rotation = Vector3.ZERO
	if speed < 0.2 and species != "wolf":
		# щиплет траву / роет землю
		var g := maxf(0.0, sin(phase * 0.18))
		head_pivot.rotation.x = g * (0.95 if species == "deer" else 0.4)
	elif species == "wolf" and speed < 0.2:
		head_pivot.rotation.x = sin(phase * 0.2) * 0.1
	head_pivot.rotation.x += attack * (0.5 if species == "boar" else 0.35)
	head_pivot.rotation.y = sin(phase * 0.13) * 0.15 * (1.0 - k)
	if tail != null:
		tail.rotation.x = 0.3 + sin(phase * (3.0 if species == "wolf" else 1.7)) * 0.15
		tail.rotation.y = sin(phase * 1.3) * (0.4 if species == "wolf" else 0.2)
	if dead > 0.0:
		var t := minf(1.0, dead * 2.5)
		body.rotation.z = t * PI / 2.0
		body.position.y = t * 0.05
		for lp in legs:
			(lp as Node3D).rotation.x = 0.3
