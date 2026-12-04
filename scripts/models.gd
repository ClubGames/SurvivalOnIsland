class_name Models
extends RefCounted
## Процедурные модели: оружие, ящики, растительность

static func _mi(mesh: Mesh, m: Material, pos: Vector3, rot: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func cyl(rt: float, rb: float, h: float, seg: int = 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func sphere(r: float, seg: int = 10, rings: int = 6) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = rings
	return s

## Модель оружия; ствол смотрит в -Z
static func weapon(id: String) -> Node3D:
	var g := Node3D.new()
	var wood := Tex.mat("planks", Color(0.75, 0.6, 0.45), false, 2.0)
	var metal := Tex.mat("metal", Color(0.7, 0.72, 0.75), false, 2.0, {"metallic": 0.6, "roughness": 0.45})
	var dark := Tex.color_mat(Color(0.12, 0.12, 0.12), {"roughness": 0.5, "metallic": 0.4})
	var rust := Tex.mat("rust", Color.WHITE, false, 2.0, {"metallic": 0.3, "roughness": 0.7})
	var r90 := Vector3(PI / 2.0, 0, 0)
	var stone := Tex.mat("rock", Color(0.8, 0.78, 0.74), false, 3.0)
	var rope := Tex.mat("canvas", Color(0.75, 0.62, 0.4), false, 3.0)
	match id:
		"rock":
			var r := _mi(sphere(0.085, 8, 6), stone, Vector3(0, 0.02, -0.12), Vector3.ZERO, g)
			r.scale = Vector3(1.0, 0.8, 1.2)
		"stone_hatchet", "stone_pickaxe", "hatchet", "pickaxe":
			var head_m: Material = stone if id.begins_with("stone") else metal
			_mi(cyl(0.022, 0.026, 0.62, 8), wood, Vector3(0, 0, -0.25), r90, g)
			_mi(cyl(0.03, 0.03, 0.07, 8), rope, Vector3(0, 0, -0.5), r90, g)
			if id.ends_with("hatchet"):
				_mi(box(Vector3(0.035, 0.16, 0.11)), head_m, Vector3(0, 0.07, -0.53), Vector3.ZERO, g)
			else:
				_mi(box(Vector3(0.035, 0.36, 0.05)), head_m, Vector3(0, 0.0, -0.53), Vector3(0, 0, 0), g)
				_mi(box(Vector3(0.03, 0.08, 0.04)), head_m, Vector3(0, 0.2, -0.5), Vector3(0.5, 0, 0), g)
				_mi(box(Vector3(0.03, 0.08, 0.04)), head_m, Vector3(0, -0.2, -0.5), Vector3(-0.5, 0, 0), g)
		"club":
			_mi(cyl(0.03, 0.05, 0.75, 8), wood, Vector3(0, 0, -0.3), r90, g)
			_mi(cyl(0.052, 0.052, 0.2, 8), rust, Vector3(0, 0, -0.55), r90, g)
			for i in 4:
				var a := i * PI / 2.0
				_mi(box(Vector3(0.015, 0.015, 0.07)), metal, Vector3(cos(a) * 0.06, sin(a) * 0.06, -0.55), Vector3(0, 0, a), g)
		"machete":
			_mi(box(Vector3(0.04, 0.05, 0.16)), dark, Vector3.ZERO, Vector3.ZERO, g)
			_mi(box(Vector3(0.01, 0.07, 0.55)), Tex.color_mat(Color(0.7, 0.72, 0.74), {"metallic": 0.8, "roughness": 0.3}), Vector3(0, 0.01, -0.35), Vector3.ZERO, g)
		"pistol":
			_mi(box(Vector3(0.045, 0.06, 0.24)), rust, Vector3(0, 0.03, -0.1), Vector3.ZERO, g)
			_mi(cyl(0.018, 0.018, 0.12, 8), metal, Vector3(0, 0.045, -0.26), r90, g)
			_mi(box(Vector3(0.04, 0.13, 0.06)), wood, Vector3(0, -0.06, 0.0), Vector3(-0.25, 0, 0), g)
		"shotgun":
			_mi(cyl(0.022, 0.022, 0.7, 10), metal, Vector3(0.022, 0.03, -0.45), r90, g)
			_mi(cyl(0.022, 0.022, 0.7, 10), metal, Vector3(-0.022, 0.03, -0.45), r90, g)
			_mi(box(Vector3(0.07, 0.07, 0.25)), rust, Vector3(0, 0, -0.05), Vector3.ZERO, g)
			_mi(box(Vector3(0.06, 0.1, 0.35)), wood, Vector3(0, -0.04, 0.22), Vector3(-0.2, 0, 0), g)
		"rifle":
			_mi(cyl(0.016, 0.016, 0.6, 8), metal, Vector3(0, 0.04, -0.55), r90, g)
			_mi(box(Vector3(0.06, 0.08, 0.55)), wood, Vector3(0, 0, -0.15), Vector3.ZERO, g)
			_mi(box(Vector3(0.05, 0.12, 0.3)), wood, Vector3(0, -0.04, 0.25), Vector3(-0.15, 0, 0), g)
			_mi(cyl(0.025, 0.025, 0.2, 8), dark, Vector3(0, 0.1, -0.12), r90, g)
	return g

## Предмет в руке от первого лица (еда, бинт, ресурс, постройка)
static func held_item(id: String) -> Node3D:
	var g := Node3D.new()
	var it: Dictionary = Items.ITEMS.get(id, {})
	var col := Color(0.7, 0.65, 0.55)
	var mesh: Mesh = box(Vector3(0.09, 0.07, 0.11))
	if it.has("use"):
		match id:
			"bandage":
				col = Color(0.93, 0.9, 0.85)
				mesh = cyl(0.045, 0.045, 0.07, 10)
			"medkit":
				col = Color(0.85, 0.2, 0.18)
			"water":
				col = Color(0.4, 0.7, 0.95)
				mesh = cyl(0.03, 0.035, 0.18, 10)
			"coconut":
				col = Color(0.45, 0.3, 0.15)
				mesh = sphere(0.07, 10, 6)
			"berries":
				col = Color(0.75, 0.1, 0.2)
				mesh = sphere(0.05, 8, 5)
			"canned":
				col = Color(0.75, 0.75, 0.78)
				mesh = cyl(0.04, 0.04, 0.08, 10)
			_:
				col = Color(0.8, 0.55, 0.3)
	elif it.has("deploy"):
		col = Color(0.62, 0.48, 0.32)
		mesh = box(Vector3(0.14, 0.1, 0.12))
	elif id == "stones" or id == "metal_ore" or id == "sulfur_ore":
		col = {"stones": Color(0.6, 0.6, 0.6), "metal_ore": Color(0.6, 0.45, 0.35), "sulfur_ore": Color(0.85, 0.78, 0.35)}[id]
		mesh = sphere(0.06, 8, 5)
	elif id == "wood":
		col = Color(0.55, 0.4, 0.25)
		mesh = cyl(0.03, 0.03, 0.2, 8)
	var m := _mi(mesh, Tex.color_mat(col, {"roughness": 0.7}), Vector3.ZERO, Vector3(0.3, 0.4, 0), g)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g

## Ящики/бочки/сумки. Возвращает Node3D (основание в y=0)
static func crate(kind: String) -> Node3D:
	var g := Node3D.new()
	match kind:
		"wood":
			_mi(box(Vector3(1.0, 0.7, 0.7)), Tex.mat("crate", Color.WHITE, false, 1.0), Vector3(0, 0.35, 0), Vector3.ZERO, g)
		"military":
			_mi(box(Vector3(1.2, 0.55, 0.6)), Tex.mat("military", Color.WHITE, false, 1.0), Vector3(0, 0.275, 0), Vector3.ZERO, g)
			_mi(box(Vector3(1.22, 0.06, 0.62)), Tex.color_mat(Color(0.17, 0.22, 0.12)), Vector3(0, 0.56, 0), Vector3.ZERO, g)
		"barrel":
			_mi(cyl(0.35, 0.35, 0.95, 14), Tex.mat("rust", Color(1, 0.85, 0.75), true, 1.0, {"metallic": 0.3, "roughness": 0.7}), Vector3(0, 0.475, 0), Vector3.ZERO, g)
			_mi(cyl(0.36, 0.36, 0.05, 14), Tex.color_mat(Color(0.25, 0.25, 0.25)), Vector3(0, 0.2, 0), Vector3.ZERO, g)
			_mi(cyl(0.36, 0.36, 0.05, 14), Tex.color_mat(Color(0.25, 0.25, 0.25)), Vector3(0, 0.75, 0), Vector3.ZERO, g)
		"bag":
			var b := _mi(sphere(0.3, 8, 6), Tex.mat("canvas", Color(0.7, 0.6, 0.4), false, 1.0), Vector3(0, 0.2, 0), Vector3.ZERO, g)
			b.scale = Vector3(1, 0.7, 1)
			_mi(cyl(0.06, 0.1, 0.15, 6), Tex.mat("canvas", Color(0.7, 0.6, 0.4), false, 1.0), Vector3(0, 0.42, 0), Vector3.ZERO, g)
	return g

## Слияние примитивов в один ArrayMesh с несколькими поверхностями. parts: [[mesh, Transform3D, material], ...]
static func merge(parts: Array) -> ArrayMesh:
	var by_mat := {}
	var mats := []
	for p in parts:
		var m: Material = p[2]
		if not by_mat.has(m):
			by_mat[m] = []
			mats.append(m)
		by_mat[m].append(p)
	var out := ArrayMesh.new()
	for m in mats:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in by_mat[m]:
			var mesh: Mesh = p[0]
			st.append_from(mesh, 0, p[1])
		st.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, m)
	return out

## Меш с искажёнными вершинами (для камней и крон)
static func deformed(mesh: PrimitiveMesh, amount: float, seed_v: int, squash: Vector3 = Vector3.ONE) -> ArrayMesh:
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 1.4
	for i in verts.size():
		var v := verts[i]
		var k := 1.0 + noise.get_noise_3dv(v * 1.0) * amount
		verts[i] = Vector3(v.x * k * squash.x, v.y * k * squash.y, v.z * k * squash.z)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.generate_normals()
	var out := st.commit()
	return out
