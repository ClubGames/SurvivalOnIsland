class_name Beast
extends Humanoid
## Процедурная модель четвероногого (олень, кабан, волк): 0.29 — округлое тело, мышцы ног, морды с деталями.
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
	# 0.33: пещерник — бледный, безволосый, поджарый; вместо глаз гладкая кожа, огромные уши
	"lurker": {"len": 1.05, "h": 0.68, "leg": 0.46, "w": 0.28, "col": Color(0.7, 0.63, 0.6), "belly": Color(0.8, 0.72, 0.7)},
}

func build(kind: String, _weapon_id: String = "") -> Humanoid:
	species = kind if LOOKS.has(kind) else "deer"
	var L: Dictionary = LOOKS[species]
	var tone := 0.88 + 0.055 * float(randi() % 5)
	var col: Color = (L["col"] as Color) * tone
	col.a = 1.0
	var ftex := "skin" if species == "lurker" else "fur"
	var fur := Tex.tint(ftex, col, 2.0, {"roughness": 0.95 if ftex == "fur" else 0.55})
	var fur_d := Tex.tint(ftex, col.darkened(0.3), 2.0, {"roughness": 0.95 if ftex == "fur" else 0.55})
	var belly := Tex.tint(ftex, L["belly"], 2.0, {"roughness": 0.95 if ftex == "fur" else 0.55})
	var canine := species == "wolf" or species == "lurker"
	var dark := Tex.color_mat(Color(0.06, 0.05, 0.05), {"roughness": 0.35})
	var hoof := Tex.color_mat(Color(0.13, 0.1, 0.08), {"roughness": 0.6})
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
	# корпус: бочка, грудь, круп, светлое брюхо
	var br := th * (0.36 if canine else (0.47 if species == "boar" else 0.42))
	_cap(torso, fur, Vector3(0, th * 0.5, 0), br, ln * 0.92, Vector3(PI / 2.0, 0, 0), Vector3(w * 0.5 / br, 1, 1))
	match species:
		"wolf", "lurker":
			_sp(torso, fur, Vector3(0, th * 0.5, ln * 0.28), Vector3(w * 0.53, th * 0.58, ln * 0.24))
			_sp(torso, fur, Vector3(0, th * 0.58, -ln * 0.32), Vector3(w * 0.45, th * 0.42, ln * 0.2))
			_sp(torso, fur_d, Vector3(0, th * 0.8, -ln * 0.04), Vector3(w * 0.36, th * 0.2, ln * 0.32))
			_sp(torso, belly, Vector3(0, th * 0.24, ln * 0.2), Vector3(w * 0.4, th * 0.32, ln * 0.2))
			if species == "lurker":
				# выпирающий хребет и рёбра
				for i in 8:
					_sp(torso, fur_d, Vector3(0, th * 0.9 - absf(float(i) - 3.0) * 0.008, ln * 0.36 - float(i) * 0.1), Vector3(0.022, 0.035, 0.03))
				for sd in [-1.0, 1.0]:
					for i in 4:
						_sp(torso, fur_d, Vector3(sd * w * 0.44, th * 0.5, ln * 0.2 - float(i) * 0.07), Vector3(0.012, th * 0.3, 0.014), Vector3(0, 0, sd * 0.2))
		"boar":
			_sp(torso, fur, Vector3(0, th * 0.62, ln * 0.24), Vector3(w * 0.52, th * 0.48, ln * 0.26))
			_sp(torso, fur, Vector3(0, th * 0.52, -ln * 0.3), Vector3(w * 0.5, th * 0.46, ln * 0.22))
			_sp(torso, belly, Vector3(0, th * 0.22, 0), Vector3(w * 0.42, th * 0.26, ln * 0.38))
			# щетина по хребту
			var bristle := Tex.tint("hair", col.darkened(0.45), 1.0, {"roughness": 1.0})
			for i in 7:
				var hgt := 0.12 - absf(float(i) - 1.5) * 0.012
				_pr(torso, bristle, Vector3(0, th * 0.98 + hgt * 0.3 - float(i) * 0.012, ln * 0.4 - float(i) * 0.11), Vector3(0.16, hgt, 0.05), 0.65, Basis(Vector3.UP, PI / 2.0))
		_:
			_sp(torso, fur, Vector3(0, th * 0.52, ln * 0.3), Vector3(w * 0.5, th * 0.5, ln * 0.22))
			_sp(torso, fur, Vector3(0, th * 0.56, -ln * 0.32), Vector3(w * 0.5, th * 0.46, ln * 0.22))
			_sp(torso, belly, Vector3(0, th * 0.28, ln * 0.02), Vector3(w * 0.42, th * 0.3, ln * 0.36))
			# светлое «зеркало» на крупе
			_sp(torso, belly, Vector3(0, th * 0.62, -ln * 0.48), Vector3(w * 0.32, th * 0.3, 0.04))
	# ноги: мышца у корпуса, бедро/предплечье, сустав, тонкая цевка, копыто или лапа
	legs.clear()
	var lw := 0.07 if species == "deer" else (0.1 if species == "boar" else 0.08)
	var low: Material = belly if species == "deer" else (fur_d if species == "boar" else fur)
	var claw := Tex.color_mat(Color(0.15, 0.13, 0.12), {"roughness": 0.4})
	for i in 4:
		var front := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var lp := Node3D.new()
		lp.position = Vector3(side * (w * 0.5 - lw * 0.5), leg_h + 0.04, (ln * 0.5 - 0.1) if front else (-ln * 0.5 + 0.12))
		body.add_child(lp)
		var bk := 0.0 if front else -1.0
		_sp(lp, fur, Vector3(0, -leg_h * 0.1, bk * 0.01), Vector3(lw * 0.95, leg_h * 0.26, lw * (1.25 if front else 1.6)))
		_cy(lp, fur, Vector3(0, -leg_h * 0.36, bk * lw * 0.15), lw * 0.56, lw * 0.4, leg_h * 0.4)
		_sp(lp, low, Vector3(0, -leg_h * 0.57, bk * lw * 0.28), Vector3(lw * 0.42, lw * 0.5, lw * 0.46))
		_cy(lp, low, Vector3(0, -leg_h * 0.78, 0), lw * 0.36, lw * 0.32, leg_h * 0.42)
		if canine:
			_sp(lp, fur_d, Vector3(0, -leg_h - 0.012, 0.022), Vector3(lw * 0.58, 0.028, lw * 0.85))
			if species == "lurker":
				for cl in 3:
					_cy(lp, claw, Vector3((float(cl) - 1.0) * 0.022, -leg_h - 0.02, 0.07), 0.0, 0.008, 0.05, Vector3(PI / 2.0, 0, 0), 1.0, 4)
		else:
			_sp(lp, low, Vector3(0, -leg_h * 0.95, 0), Vector3(lw * 0.4, lw * 0.36, lw * 0.4))
			_cy(lp, hoof, Vector3(0, -leg_h - 0.015, 0.008), lw * 0.32, lw * 0.44, 0.05, Vector3.ZERO, 1.0, 8)
		legs.append(lp)
	leg_l = legs[0]
	leg_r = legs[1]
	# голова
	head_pivot = Node3D.new()
	torso.add_child(head_pivot)
	tail = Node3D.new()
	torso.add_child(tail)
	match species:
		"deer":
			head_pivot.position = Vector3(0, th * 0.8, ln * 0.5 - 0.02)
			var hp := head_pivot
			_cy(hp, fur, Vector3(0, 0.2, 0.07), 0.055, 0.085, 0.5, Vector3(0.45, 0, 0), 1.25)
			_cy(hp, belly, Vector3(0, 0.17, 0.11), 0.03, 0.055, 0.4, Vector3(0.45, 0, 0), 0.8)
			_sp(hp, fur, Vector3(0, 0.45, 0.21), Vector3(0.068, 0.072, 0.12))
			_sp(hp, fur, Vector3(0, 0.477, 0.18), Vector3(0.064, 0.058, 0.07))
			_sp(hp, belly, Vector3(0, 0.415, 0.318), Vector3(0.042, 0.044, 0.074))
			_sp(hp, dark, Vector3(0, 0.425, 0.388), Vector3(0.03, 0.025, 0.018))
			for s in [-1.0, 1.0]:
				_sp(hp, dark, Vector3(s * 0.06, 0.465, 0.24), Vector3(0.015, 0.017, 0.015))
				_sp(hp, fur, Vector3(s * 0.09, 0.53, 0.15), Vector3(0.022, 0.068, 0.038), Vector3(0, 0, -s * 0.75))
				_sp(hp, belly, Vector3(s * 0.094, 0.53, 0.16), Vector3(0.012, 0.05, 0.022), Vector3(0, 0, -s * 0.75))
			if randi() % 20 < 11:
				# рога у самца: ствол, отростки
				var horn := Tex.tint("wood", Color(0.82, 0.74, 0.6), 1.0, {"roughness": 0.8})
				for s in [-1.0, 1.0]:
					_cy(hp, horn, Vector3(s * 0.07, 0.66, 0.12), 0.012, 0.02, 0.32, Vector3(-0.35, 0, -s * 0.45), 1.0, 6)
					_cy(hp, horn, Vector3(s * 0.17, 0.8, 0.18), 0.008, 0.014, 0.2, Vector3(0.5, 0, -s * 0.2), 1.0, 6)
					_cy(hp, horn, Vector3(s * 0.12, 0.78, 0.04), 0.007, 0.012, 0.16, Vector3(-0.8, 0, -s * 0.3), 1.0, 6)
					_cy(hp, horn, Vector3(s * 0.2, 0.92, 0.12), 0.005, 0.01, 0.14, Vector3(-0.2, 0, -s * 0.5), 1.0, 5)
					_cy(hp, horn, Vector3(s * 0.1, 0.62, 0.2), 0.006, 0.01, 0.1, Vector3(0.9, 0, -s * 0.2), 1.0, 5)
			tail.position = Vector3(0, th * 0.85, -ln * 0.5)
			_sp(tail, belly, Vector3(0, -0.045, -0.02), Vector3(0.045, 0.07, 0.028))
			_sp(tail, fur, Vector3(0, -0.02, -0.035), Vector3(0.034, 0.05, 0.018))
		"boar":
			head_pivot.position = Vector3(0, th * 0.55, ln * 0.5 - 0.04)
			var hp := head_pivot
			var pink := Tex.color_mat(Color(0.5, 0.36, 0.33), {"roughness": 0.6})
			_sp(hp, fur, Vector3(0, 0.0, 0.1), Vector3(0.15, 0.15, 0.16))
			_cy(hp, fur, Vector3(0, -0.05, 0.3), 0.065, 0.11, 0.22, Vector3(PI / 2.0, 0, 0), 0.85)
			_cy(hp, pink, Vector3(0, -0.05, 0.412), 0.068, 0.068, 0.016, Vector3(PI / 2.0, 0, 0), 0.85)
			var tusk := Tex.color_mat(Color(0.93, 0.9, 0.8), {"roughness": 0.5})
			for s in [-1.0, 1.0]:
				_sp(hp, dark, Vector3(s * 0.024, -0.05, 0.42), Vector3(0.012, 0.014, 0.006))
				_cy(hp, tusk, Vector3(s * 0.075, -0.075, 0.37), 0.0, 0.016, 0.11, Vector3(-0.5, 0, s * 0.5), 1.0, 6)
				_sp(hp, fur, Vector3(s * 0.11, 0.15, 0.04), Vector3(0.035, 0.065, 0.015), Vector3(-0.3, 0, -s * 0.55))
				_sp(hp, dark, Vector3(s * 0.1, 0.045, 0.23), Vector3(0.017, 0.017, 0.017))
				_sp(hp, fur_d, Vector3(s * 0.1, -0.02, 0.12), Vector3(0.06, 0.08, 0.09))
			tail.position = Vector3(0, th * 0.8, -ln * 0.5)
			_cy(tail, fur, Vector3(0, -0.07, -0.02), 0.01, 0.015, 0.16, Vector3.ZERO, 1.0, 5)
			_sp(tail, fur_d, Vector3(0, -0.155, -0.02), Vector3(0.02, 0.035, 0.02))
		"lurker":
			# вытянутый череп без глаз, уши-локаторы, пасть с рядом игл-зубов
			head_pivot.position = Vector3(0, th * 0.72, ln * 0.5 - 0.02)
			var hp := head_pivot
			var gum := Tex.color_mat(Color(0.45, 0.18, 0.2), {"roughness": 0.5})
			var tooth := Tex.color_mat(Color(0.95, 0.93, 0.85), {"roughness": 0.35})
			_cy(hp, fur, Vector3(0, 0.05, 0.05), 0.075, 0.1, 0.24, Vector3(0.7, 0, 0), 1.0)
			_sp(hp, fur, Vector3(0, 0.12, 0.17), Vector3(0.09, 0.075, 0.12))
			_cy(hp, fur, Vector3(0, 0.11, 0.31), 0.028, 0.06, 0.2, Vector3(PI / 2.0, 0, 0), 0.8)
			_cy(hp, gum, Vector3(0, 0.07, 0.3), 0.024, 0.05, 0.18, Vector3(PI / 2.0 + 0.25, 0, 0), 0.8)
			_cy(hp, fur_d, Vector3(0, 0.045, 0.29), 0.022, 0.045, 0.17, Vector3(PI / 2.0 + 0.4, 0, 0), 0.75)
			_sp(hp, Tex.color_mat(Color(0.08, 0.05, 0.05)), Vector3(0, 0.125, 0.412), Vector3(0.016, 0.012, 0.01))
			for s in [-1.0, 1.0]:
				# гладкие впадины на месте глаз
				_sp(hp, fur_d, Vector3(s * 0.05, 0.15, 0.22), Vector3(0.024, 0.016, 0.02))
				# огромные тонкие уши
				_sp(hp, fur, Vector3(s * 0.1, 0.22, 0.1), Vector3(0.012, 0.11, 0.075), Vector3(-0.2, 0, -s * 0.55))
				_sp(hp, gum, Vector3(s * 0.098, 0.22, 0.106), Vector3(0.006, 0.085, 0.055), Vector3(-0.2, 0, -s * 0.55))
				for t in 4:
					_cy(hp, tooth, Vector3(s * (0.03 - float(t) * 0.003), 0.085, 0.38 - float(t) * 0.035), 0.0, 0.006, 0.03, Vector3(PI, 0, 0), 1.0, 4)
			tail.position = Vector3(0, th * 0.8, -ln * 0.5)
			_cap(tail, fur, Vector3(0, -0.12, -0.2), 0.025, 0.5, Vector3(1.1, 0, 0))
			_cy(tail, fur_d, Vector3(0, -0.24, -0.44), 0.0, 0.025, 0.08, Vector3(1.9, 0, 0), 1.0, 5)
		_:
			head_pivot.position = Vector3(0, th * 0.7, ln * 0.5 - 0.02)
			var hp := head_pivot
			var eye := Tex.color_mat(Color(0.9, 0.75, 0.2), {"emission": Color(0.5, 0.4, 0.05), "emission_energy": 0.6})
			_cy(hp, fur, Vector3(0, 0.06, 0.06), 0.085, 0.11, 0.26, Vector3(0.6, 0, 0), 1.1)
			_sp(hp, belly, Vector3(0, 0.02, 0.11), Vector3(0.115, 0.13, 0.1))
			_sp(hp, fur, Vector3(0, 0.16, 0.17), Vector3(0.095, 0.085, 0.1))
			_cy(hp, fur, Vector3(0, 0.13, 0.3), 0.03, 0.05, 0.17, Vector3(PI / 2.0, 0, 0), 0.85)
			_cy(hp, belly, Vector3(0, 0.1, 0.28), 0.022, 0.038, 0.15, Vector3(PI / 2.0 - 0.1, 0, 0), 0.7)
			_sp(hp, dark, Vector3(0, 0.135, 0.388), Vector3(0.022, 0.018, 0.018))
			for s in [-1.0, 1.0]:
				_sp(hp, belly, Vector3(s * 0.06, 0.12, 0.2), Vector3(0.045, 0.045, 0.05))
				_sp(hp, eye, Vector3(s * 0.045, 0.18, 0.252), Vector3(0.014, 0.011, 0.01))
				_cy(hp, fur, Vector3(s * 0.055, 0.27, 0.14), 0.0, 0.04, 0.11, Vector3(-0.15, 0, -s * 0.25), 0.5, 6)
			tail.position = Vector3(0, th * 0.8, -ln * 0.5)
			_cap(tail, fur, Vector3(0, -0.19, -0.085), 0.05, 0.42, Vector3(0.42, 0, 0))
			_sp(tail, fur_d, Vector3(0, -0.37, -0.165), Vector3(0.04, 0.06, 0.04))
	_flush()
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
	var canine := species == "wolf" or species == "lurker"
	if speed < 0.2 and not canine:
		# щиплет траву / роет землю
		var g := maxf(0.0, sin(phase * 0.18))
		head_pivot.rotation.x = g * (0.95 if species == "deer" else 0.4)
	elif canine and speed < 0.2:
		head_pivot.rotation.x = sin(phase * 0.2) * 0.1
	head_pivot.rotation.x += attack * (0.5 if species == "boar" else 0.35)
	head_pivot.rotation.y = sin(phase * 0.13) * 0.15 * (1.0 - k)
	if tail != null:
		tail.rotation.x = 0.3 + sin(phase * (3.0 if canine else 1.7)) * 0.15
		tail.rotation.y = sin(phase * 1.3) * (0.4 if canine else 0.2)
	if dead > 0.0:
		var t := minf(1.0, dead * 2.5)
		body.rotation.z = t * PI / 2.0
		body.position.y = t * 0.05
		for lp in legs:
			(lp as Node3D).rotation.x = 0.3
