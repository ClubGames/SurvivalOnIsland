@tool
class_name MonumentScene
extends Node3D
## Сцена монумента для правки в редакторе Godot: scenes/monuments/<тип>.tscn.
##
## Откройте сцену — в окне 3D сразу виден весь монумент, собранный кодом (scripts/monuments.gd).
## Кнопки в инспекторе корневого узла переносят его части в сцену, и дальше их можно двигать мышью:
##   Geometry — стены, крыши, мебель (MeshInstance3D; метаданные collide = true — твёрдая деталь),
##              невидимые стенки — StaticBody3D с CollisionShape3D;
##   Crates   — контейнеры с лутом (MonumentCrate: вид, особый лут);
##   Lamps    — фонари, которые горят ночью (OmniLight3D).
## Что лежит в сцене, заменяет то же самое из кода; чего в сцене нет (пустой узел или его нет) — строит код.
## Любые свои узлы прямо в корне (модели, CSG-коробки с use_collision, свет…) добавляются к монументу как есть.
## Костры, луч маяка, люди, двери домов и точки появления NPC остаются в коде.

const DIR := "res://scenes/monuments/"
const TYPES := ["wreck", "lighthouse", "radio", "ruins", "military", "plane", "bandit_base", "village", "fishing_village"]
const PARTS := ["Geometry", "Crates", "Lamps"]

## Какой монумент правится (имя файла сцены совпадает с ним)
@export_enum("wreck", "lighthouse", "radio", "ruins", "military", "plane", "bandit_base", "village", "fishing_village") var monument_type: String = "lighthouse":
	set(v):
		monument_type = v
		if is_inside_tree() and Engine.is_editor_hint():
			refresh_preview()
## Зерно случайных мелочей (мусор, камни) в предпросмотре и при переносе в сцену
@export var preview_seed := 12345
@export_tool_button("Обновить предпросмотр", "Reload") var btn_refresh = refresh_preview
@export_tool_button("Ящики и фонари → в сцену", "Add") var btn_crates = bake_crates
@export_tool_button("Весь монумент → в сцену", "Edit") var btn_all = bake_all
@export_tool_button("Вернуть всё как в коде", "Clear") var btn_reset = reset_to_code

# ---------------- игра: загрузка и применение ----------------
static var _packed := {}

## Экземпляр сцены монумента (не в дереве) или null, если сцены нет или она пустая
static func instance_for(key: String) -> Node:
	if not _packed.has(key):
		var path := DIR + key + ".tscn"
		_packed[key] = load(path) if ResourceLoader.exists(path) else null
	var ps: PackedScene = _packed[key]
	if ps == null:
		return null
	var n := ps.instantiate()
	if n.get_child_count() == 0:
		n.free()
		return null
	return n

## Подменить сцену монумента (автотест); null — снова читать с диска
static func set_override(key: String, ps: PackedScene) -> void:
	if ps == null:
		_packed.erase(key)
	else:
		_packed[key] = ps

static func has_part(layout: Node, nm: String) -> bool:
	var n := layout.get_node_or_null(nm)
	return n != null and n.get_child_count() > 0

## Положение узла относительно корня сцены (сцена не в дереве — считаем сами)
static func rel(n: Node, top: Node) -> Transform3D:
	var t: Transform3D = (n as Node3D).transform if n is Node3D else Transform3D.IDENTITY
	var p := n.get_parent()
	while p != null and p != top:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t

## Достроить монумент m по сцене layout (после кода; части, которые есть в сцене, код пропустил)
static func apply(m, layout: Node) -> void:
	if has_part(layout, "Geometry"):
		_apply_geometry(m, layout.get_node("Geometry"), layout)
	if has_part(layout, "Crates"):
		for c in layout.get_node("Crates").find_children("*", "", true, false):
			if c is MonumentCrate:
				var mc := c as MonumentCrate
				m.crate_at(mc.kind, rel(mc, layout).orthonormalized(), mc.opts())
	if has_part(layout, "Lamps"):
		for l in layout.get_node("Lamps").find_children("*", "OmniLight3D", true, false):
			var ol := l as OmniLight3D
			m.lamp_at(rel(ol, layout).origin, ol.omni_range, ol.light_color, ol.light_energy)
	for c in layout.get_children():
		if PARTS.has(String(c.name)) or String(c.name).begins_with("_"):
			continue
		_add_copy(m, c, layout)

static func _add_copy(m, n: Node, layout: Node) -> void:
	var d := n.duplicate()
	if d is Node3D:
		(d as Node3D).transform = rel(n, layout)
	m.root.add_child(d)
	m.extra_nodes.append(d)
	# свой свет в монументе горит ночью, как фонари
	var lights: Array = d.find_children("*", "Light3D", true, false)
	if d is Light3D:
		lights.append(d)
	for l in lights:
		(l as Light3D).visible = m.preview
		m.world.lamps.append(l)

static func _apply_geometry(m, node: Node, layout: Node) -> void:
	for c in node.get_children():
		if c is MeshInstance3D and c.has_meta("mat"):
			var mi := c as MeshInstance3D
			if mi.mesh != null and mi.visible:
				var t := rel(mi, layout)
				var mat: Material = Tex.from_meta(mi.get_meta("mat"))
				for s in mi.mesh.get_surface_count():
					m.parts.append([mi.mesh, t, mat if s == 0 else mi.get_active_material(s), false, s])
				if mi.get_meta("collide", false):
					var sp := shape_for(mi.mesh, t)
					if not sp.is_empty():
						var cs := CollisionShape3D.new()
						cs.shape = sp[0]
						cs.transform = sp[1]
						m.body.add_child(cs)
			_apply_geometry(m, mi, layout)
		elif c.get_class() == "Node3D" and c.get_script() == null:
			_apply_geometry(m, c, layout)   # папка
		elif c is MeshInstance3D and (c as MeshInstance3D).mesh is PrimitiveMesh and c.get_script() == null and c.get_child_count() == 0:
			# своя простая деталь (коробка, цилиндр…) — тоже в общий меш
			var pm := c as MeshInstance3D
			if pm.visible:
				var t2 := rel(pm, layout)
				m.parts.append([pm.mesh, t2, pm.get_active_material(0), false, 0])
				if pm.get_meta("collide", false):
					var sp2 := shape_for(pm.mesh, t2)
					if not sp2.is_empty():
						var cs2 := CollisionShape3D.new()
						cs2.shape = sp2[0]
						cs2.transform = sp2[1]
						m.body.add_child(cs2)
		else:
			_add_copy(m, c, layout)

## Коллизия по форме меша с учётом масштаба узла: [Shape3D, Transform3D без масштаба]
static func shape_for(mesh: Mesh, t: Transform3D) -> Array:
	var sc := t.basis.get_scale().abs()
	var tt := Transform3D(t.basis.orthonormalized(), t.origin)
	if mesh is BoxMesh:
		var b := BoxShape3D.new()
		b.size = (mesh as BoxMesh).size * sc
		return [b, tt]
	if mesh is CylinderMesh:
		var cm := mesh as CylinderMesh
		var c := CylinderShape3D.new()
		c.radius = maxf(cm.top_radius, cm.bottom_radius) * maxf(sc.x, sc.z)
		c.height = cm.height * sc.y
		return [c, tt]
	if mesh is SphereMesh:
		var s := SphereShape3D.new()
		s.radius = (mesh as SphereMesh).radius * maxf(sc.x, maxf(sc.y, sc.z))
		return [s, tt]
	var cv := mesh.create_convex_shape()
	if cv == null:
		return []
	var pts := PackedVector3Array()
	for p in cv.points:
		pts.append(p * sc)
	cv.points = pts
	return [cv, tt]

# ---------------- редактор ----------------
## Мир-заглушка для сборки монумента в редакторе
class PreviewWorld:
	extends RefCounted
	var root: Node3D
	var rng := RandomNumberGenerator.new()
	var fires: Array = []
	var interactables: Array = []
	var lamps: Array = []
	var beams: Array = []
	var blinkers: Array = []
	var climbs: Array = []
	var sea := false

	## Рельеф: ровная земля; у рыбацкой деревни берег уходит в море по +Z
	func h(_x: float, z: float) -> float:
		if not sea:
			return 0.0
		return 2.5 - clampf((z - 4.0) * 0.12, -1.0, 7.0)

func _ready() -> void:
	if Engine.is_editor_hint():
		restore_materials()
		refresh_preview()

func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		strip_materials()
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		restore_materials()

func _mon_dict(w: PreviewWorld) -> Dictionary:
	var t := monument_type
	var m := {"type": t, "x": 0.0, "z": 0.0, "rot": 0.0, "baseY": 0.0, "r": 30.0, "name": t}
	if t == "fishing_village":
		m["type"] = "village"
		m["fishing"] = true
		m["villageName"] = "Рыбацкая деревня"
		w.sea = true
		m["baseY"] = w.h(0.0, 0.0)
	elif t == "village":
		m["villageName"] = "Деревня"
	return m

## Сборщик монумента в узле holder (монумент стоит в начале координат сцены)
func _builder(holder: Node3D) -> Monuments:
	var w := PreviewWorld.new()
	w.root = holder
	w.rng.seed = preview_seed
	var mon := _mon_dict(w)
	holder.position = Vector3(0, -float(mon["baseY"]), 0)
	var m := Monuments.new(w, mon)
	m.preview = true
	return m

## Пересобрать предпросмотр: то, чего ещё нет в сцене, показывает код (полупрозрачно не делаем — как в игре)
func refresh_preview() -> void:
	var old := get_node_or_null("_Preview")
	if old != null:
		remove_child(old)
		old.queue_free()
	if not TYPES.has(monument_type):
		return
	var pv := Node3D.new()
	pv.name = "_Preview"
	add_child(pv)
	var m := _builder(pv)
	m.build(self)

func _part_node(nm: String) -> Node3D:
	var n := get_node_or_null(nm) as Node3D
	if n == null:
		n = Node3D.new()
		n.name = nm
		add_child(n)
		n.owner = _owner_root()
	return n

func _owner_root() -> Node:
	if Engine.is_editor_hint() and is_inside_tree() and get_tree().edited_scene_root != null:
		return get_tree().edited_scene_root
	return self

func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

func _own(n: Node, ow: Node) -> void:
	n.owner = ow
	for c in n.get_children():
		_own(c, ow)

## Перенести в сцену ящики и фонари (геометрия остаётся из кода)
func bake_crates() -> void:
	_bake(false, true, true)

## Перенести в сцену всё: геометрию с коллизией, ящики и фонари
func bake_all() -> void:
	_bake(true, true, true)

## Удалить из сцены перенесённые части — монумент снова целиком строит код
func reset_to_code() -> void:
	for nm in PARTS:
		var n := get_node_or_null(nm)
		if n != null:
			remove_child(n)
			n.queue_free()
	refresh_preview()

func _bake(geo: bool, crates: bool, lamps: bool) -> void:
	var holder := Node3D.new()
	var m := _builder(holder)
	m._build_code()
	var ow := _owner_root()
	if geo:
		var g := _part_node("Geometry")
		_clear(g)
		var i := 0
		for p in m.parts:
			var mi := MeshInstance3D.new()
			mi.mesh = p[0]
			mi.transform = p[1]
			var mat: Material = p[2]
			var tn := "mesh"
			if mat != null and mat.has_meta("tex") and is_same(Tex.from_meta(mat.get_meta("tex")), mat):
				var a: Array = mat.get_meta("tex")
				mi.set_meta("mat", a)
				tn = String(a[0]) if String(a[0]) != "" else "color"
			mi.material_override = mat
			if p.size() > 3 and bool(p[3]):
				mi.set_meta("collide", true)
			var kind := "Box" if p[0] is BoxMesh else ("Cyl" if p[0] is CylinderMesh else ("Sphere" if p[0] is SphereMesh else "Mesh"))
			mi.name = "%s_%s_%d" % [kind, tn, i]
			i += 1
			g.add_child(mi)
			mi.owner = ow
		var j := 0
		for sp in m.shape_specs:
			var sb := StaticBody3D.new()
			sb.name = "Collider_%d" % j
			sb.collision_mask = 0
			sb.transform = sp[1]
			var cs := CollisionShape3D.new()
			cs.name = "Shape"
			cs.shape = sp[0]
			sb.add_child(cs)
			g.add_child(sb)
			_own(sb, ow)
			j += 1
	if crates:
		var cr := _part_node("Crates")
		_clear(cr)
		var k := 0
		for c in m.crate_specs:
			var mc := MonumentCrate.new()
			mc.kind = String(c[0])
			var o: Dictionary = c[2]
			mc.loot = String(o.get("loot", "same"))
			mc.no_respawn = bool(o.get("no_respawn", false))
			mc.title = String(o.get("name", ""))
			mc.hack_time = float(o.get("hack", 0.0))
			var tc: Transform3D = c[1]
			mc.transform = tc.orthonormalized()
			mc.name = "%s_%d" % [String(c[0]), k]
			k += 1
			cr.add_child(mc)
			mc.owner = ow
	if lamps:
		var lp := _part_node("Lamps")
		_clear(lp)
		var n := 0
		for l in m.lamp_specs:
			var ol := OmniLight3D.new()
			ol.name = "Lamp_%d" % n
			ol.position = l[0]
			ol.omni_range = float(l[1])
			ol.light_color = l[2]
			ol.light_energy = float(l[3])
			ol.omni_attenuation = 1.3
			lp.add_child(ol)
			ol.owner = ow
			n += 1
	holder.free()
	if is_inside_tree() and Engine.is_editor_hint():
		refresh_preview()

## Перед сохранением: материалы из Tex строятся из метаданных mat, текстуры в .tscn не пишем
func strip_materials() -> void:
	var g := get_node_or_null("Geometry")
	if g == null:
		return
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("mat"):
			if mi.material_override == null or is_same(mi.material_override, Tex.from_meta(mi.get_meta("mat"))):
				mi.material_override = null
			else:
				mi.remove_meta("mat")   # материал поменяли в инспекторе — сохраняем его как есть

func restore_materials() -> void:
	var g := get_node_or_null("Geometry")
	if g == null:
		return
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("mat") and mi.material_override == null:
			mi.material_override = Tex.from_meta(mi.get_meta("mat"))
