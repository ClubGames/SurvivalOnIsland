class_name Fx
extends Node3D
## Частицы на MultiMesh: кровь, земля, огонь, вспышки, трассеры

const CAP := 1600

class Pool:
	var mm: MultiMesh
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var life := PackedFloat32Array()
	var maxl := PackedFloat32Array()
	var size := PackedFloat32Array()
	var grav := PackedFloat32Array()
	var col := PackedColorArray()
	var count := 0
	var shrink := true

	func _init(m: MultiMesh) -> void:
		mm = m

	const SMOKE_WIND := Vector3(0.9, 0.0, 0.35)

	func add(p: Vector3, v: Vector3, l: float, s: float, g: float, c: Color) -> void:
		if count >= 1600:
			return
		if pos.size() <= count:
			pos.append(p); vel.append(v); life.append(l); maxl.append(l); size.append(s); grav.append(g); col.append(c)
		else:
			pos[count] = p; vel[count] = v; life[count] = l; maxl[count] = l; size[count] = s; grav[count] = g; col[count] = c
		count += 1

	func update(dt: float) -> void:
		var i := 0
		while i < count:
			life[i] -= dt
			if life[i] <= 0.0:
				count -= 1
				pos[i] = pos[count]; vel[i] = vel[count]; life[i] = life[count]; maxl[i] = maxl[count]
				size[i] = size[count]; grav[i] = grav[count]; col[i] = col[count]
				continue
			var v := vel[i]
			v.y -= grav[i] * dt
			v *= (1.0 - minf(1.0, dt * 1.5))
			vel[i] = v
			pos[i] += v * dt
			if size[i] < 0.0:
				pos[i] += SMOKE_WIND * dt     # дым сносит ветром
			i += 1
		mm.visible_instance_count = count
		for k in count:
			var t := life[k] / maxl[k]
			var s := size[k] * (t if shrink else 1.0)
			if size[k] < 0.0:
				# дым (отрицательный размер): клубы растут и тают по мере подъёма
				s = -size[k] * (0.35 + (1.0 - t) * 1.25) * minf(1.0, t * 4.0)
			mm.set_instance_transform(k, Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), pos[k]))
			var c := col[k]
			if not shrink:
				c.a = t
			mm.set_instance_color(k, c)

var lit: Pool
var glow: Pool
var tracers: Array = []
var tracer_mesh: ImmediateMesh
var flash_light: OmniLight3D
var flash_t := 0.0
# стрелы: [узел, откуда, куда, время полёта, прошло, воткнуть в конце]
const ARROW_SPEED := 55.0
const ARROW_CAP := 40
var arrows: Array = []
var arrow_free: Array = []

func _ready() -> void:
	lit = Pool.new(_make_mm(false))
	glow = Pool.new(_make_mm(true))
	tracer_mesh = ImmediateMesh.new()
	var tmi := MeshInstance3D.new()
	tmi.mesh = tracer_mesh
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.vertex_color_use_as_albedo = true
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tmi.material_override = tm
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tmi)
	flash_light = OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.8, 0.45)
	flash_light.omni_range = 9.0
	flash_light.light_energy = 0.0
	add_child(flash_light)

func _make_mm(additive: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = CAP
	mm.visible_instance_count = 0
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	if additive:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_fog = false
	else:
		m.roughness = 0.8
	bm.material = m
	mm.mesh = bm
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 16384.0
	add_child(mmi)
	return mm

static func rv(s: float) -> Vector3:
	return Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))

func blood(p: Vector3, dir: Vector3, n: int = 8, zombie: bool = false) -> void:
	var c := Color(0.3, 0.42, 0.12) if zombie else Color(0.55, 0.04, 0.04)
	for i in n:
		var v := dir * randf_range(1.0, 3.0) + rv(1.8) + Vector3(0, 1.5, 0)
		lit.add(p + rv(0.15), v, randf_range(0.4, 0.8), randf_range(0.05, 0.11), 9.8, c.darkened(randf() * 0.3))

func dirt(p: Vector3, n: int = 2) -> void:
	for i in n:
		lit.add(p + Vector3(randf_range(-0.5, 0.5), 0.1, randf_range(-0.5, 0.5)), Vector3(randf_range(-1, 1), randf_range(2, 4), randf_range(-1, 1)), randf_range(0.5, 0.9), randf_range(0.08, 0.16), 9.8, Color(0.3, 0.22, 0.14))

func fire(p: Vector3, n: int = 2) -> void:
	for i in n:
		glow.add(p + Vector3(randf_range(-0.3, 0.3), randf_range(0.2, 1.7), randf_range(-0.3, 0.3)), Vector3(randf_range(-0.3, 0.3), randf_range(1.2, 2.4), randf_range(-0.3, 0.3)), randf_range(0.3, 0.6), randf_range(0.1, 0.22), -0.5, Color(1.0, randf_range(0.3, 0.6), 0.05, 1))

func campfire(p: Vector3) -> void:
	if randf() < 0.6:
		glow.add(p + Vector3(randf_range(-0.25, 0.25), 0.15, randf_range(-0.25, 0.25)), Vector3(randf_range(-0.2, 0.2), randf_range(0.8, 1.6), randf_range(-0.2, 0.2)), randf_range(0.4, 0.8), randf_range(0.12, 0.22), -0.3, Color(1.0, randf_range(0.35, 0.7), 0.08, 1))
	if randf() < 0.08:
		lit.add(p + Vector3(0, 1.0, 0), Vector3(randf_range(-0.2, 0.2), 1.0, randf_range(-0.2, 0.2)), 2.0, 0.25, -0.2, Color(0.25, 0.25, 0.25))

## Сигнальный дым (сброшенный груз): клубы поднимаются столбом метров на 10–15
func smoke(p: Vector3, c: Color = Color(0.88, 0.32, 0.22)) -> void:
	var col := c.lerp(Color(0.55, 0.53, 0.52), randf_range(0.15, 0.75))
	lit.add(p + rv(0.25), Vector3(randf_range(-1.6, 1.6), randf_range(1.0, 2.0), randf_range(-1.6, 1.6)), randf_range(4.0, 6.0), -randf_range(0.4, 0.75), -2.2, col)

func flash(p: Vector3) -> void:
	for i in 6:
		glow.add(p, rv(2.0), 0.06, randf_range(0.08, 0.16), 0.0, Color(1.0, 0.8, 0.3, 1))
	flash_light.global_position = p
	flash_light.light_energy = 3.0
	flash_t = 0.06

func impact(p: Vector3, c: Color = Color(0.5, 0.45, 0.38), n: int = 6) -> void:
	for i in n:
		lit.add(p, rv(2.0) + Vector3(0, 1.5, 0), randf_range(0.3, 0.6), randf_range(0.03, 0.07), 9.8, c.darkened(randf() * 0.25))
	glow.add(p, Vector3.ZERO, 0.05, 0.12, 0.0, Color(1.0, 0.85, 0.5, 1))

func tracer(a: Vector3, b: Vector3) -> void:
	tracers.append([a, b, 0.07])

## Летящая стрела; stick — воткнуть в конце полёта (промах в землю/стену), иначе исчезает
func arrow(a: Vector3, b: Vector3, stick: bool = false) -> void:
	var n: Node3D
	if not arrow_free.is_empty():
		n = arrow_free.pop_back()
	elif arrows.size() < ARROW_CAP:
		n = _make_arrow()
	else:
		var old: Array = arrows.pop_front()
		n = old[0]
	n.visible = true
	var dur := maxf(0.05, a.distance_to(b) / ARROW_SPEED)
	arrows.append([n, a, b, dur, 0.0, stick])
	_place_arrow(n, a, b, 0.0, dur)

func _make_arrow() -> Node3D:
	var n := Node3D.new()
	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.008
	cm.bottom_radius = 0.008
	cm.height = 0.72
	cm.radial_segments = 5
	cm.rings = 1
	shaft.mesh = cm
	shaft.rotation.x = PI / 2.0
	shaft.material_override = Tex.color_mat(Color(0.55, 0.4, 0.25))
	n.add_child(shaft)
	var tip := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.0
	tm.bottom_radius = 0.02
	tm.height = 0.07
	tm.radial_segments = 4
	tm.rings = 1
	tip.mesh = tm
	tip.rotation.x = -PI / 2.0
	tip.position.z = -0.39
	tip.material_override = Tex.color_mat(Color(0.35, 0.35, 0.37))
	n.add_child(tip)
	for k in 2:
		var f := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(0.05, 0.002, 0.11) if k == 0 else Vector3(0.002, 0.05, 0.11)
		f.mesh = fb
		f.position.z = 0.3
		f.material_override = Tex.color_mat(Color(0.92, 0.9, 0.85))
		n.add_child(f)
	for c in n.get_children():
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

func _place_arrow(n: Node3D, a: Vector3, b: Vector3, t: float, dur: float) -> void:
	var k := clampf(t / dur, 0.0, 1.0)
	var d := a.distance_to(b)
	# лёгкая дуга полёта
	var arc := Vector3(0, sin(k * PI) * d * 0.03, 0)
	var p := a.lerp(b, k) + arc
	var dir := (b - a).normalized() + Vector3(0, cos(k * PI) * 0.06, 0)
	n.position = p
	if dir.length() > 0.001 and absf(dir.normalized().y) < 0.999:
		n.basis = Basis.looking_at(dir.normalized(), Vector3.UP)

func _process(dt: float) -> void:
	lit.update(dt)
	glow.update(dt)
	var ai := arrows.size() - 1
	while ai >= 0:
		var e: Array = arrows[ai]
		e[4] = float(e[4]) + dt
		var dur := float(e[3])
		if float(e[4]) < dur:
			_place_arrow(e[0], e[1], e[2], e[4], dur)
		elif e[5] and float(e[4]) < dur + 6.0:
			pass    # торчит из земли
		else:
			(e[0] as Node3D).visible = false
			arrow_free.append(e[0])
			arrows.remove_at(ai)
		ai -= 1
	if flash_t > 0.0:
		flash_t -= dt
		if flash_t <= 0.0:
			flash_light.light_energy = 0.0
	tracer_mesh.clear_surfaces()
	var i := tracers.size() - 1
	while i >= 0:
		tracers[i][2] -= dt
		if tracers[i][2] <= 0.0:
			tracers.remove_at(i)
		i -= 1
	if tracers.is_empty():
		return
	tracer_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for t in tracers:
		tracer_mesh.surface_set_color(Color(1.0, 0.85, 0.5, 0.25))
		tracer_mesh.surface_add_vertex(t[0])
		tracer_mesh.surface_set_color(Color(1.0, 0.9, 0.6, 0.9))
		tracer_mesh.surface_add_vertex(t[1])
	tracer_mesh.surface_end()
