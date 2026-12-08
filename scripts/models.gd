@tool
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

## Холодное оружие и инструменты держатся вертикально: рукоять вдоль +Y, хват в начале координат
static func is_upright(id: String) -> bool:
	return Items.WEAPONS.has(id) and bool(Items.WEAPONS[id]["melee"]) and id != "fists" and id != "rock"

static func _marker(nm: String, pos: Vector3, parent: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n

## Модель оружия/инструмента. Хват — в (0,0,0).
## Холодное: рукоять вдоль +Y, лезвие/боёк смотрит в -Z. Огнестрел: ствол в -Z, рукоятка под хватом.
## У огнестрела есть узлы "Muzzle" (дуло) и "LeftGrip" (куда кладётся левая рука).
static func weapon(id: String, att: Dictionary = {}) -> Node3D:
	var g := Node3D.new()
	var wood := Tex.mat("planks", Color(0.8, 0.62, 0.44), false, 2.5)
	var dark_wood := Tex.mat("bark", Color(0.62, 0.47, 0.34), false, 3.0)
	var metal := Tex.mat("metal", Color(0.72, 0.74, 0.77), false, 2.5, {"metallic": 0.35, "roughness": 0.45})
	var steel := Tex.color_mat(Color(0.86, 0.88, 0.9), {"metallic": 0.4, "roughness": 0.3})
	var dark := Tex.color_mat(Color(0.2, 0.2, 0.21), {"roughness": 0.5, "metallic": 0.3})
	var rust := Tex.mat("rust", Color.WHITE, false, 2.5, {"metallic": 0.3, "roughness": 0.7})
	var stone := Tex.mat("rock", Color(0.8, 0.78, 0.74), false, 4.0)
	var rope := Tex.mat("canvas", Color(0.8, 0.66, 0.44), false, 5.0)
	var wrap := Tex.mat("cloth", Color(0.33, 0.25, 0.19), false, 4.0)
	var r90 := Vector3(PI / 2.0, 0, 0)
	match id:
		"rock":
			# камень с кулак (0.21: раньше был вдвое меньше и терялся в руке), неровный — из двух глыб
			var r := _mi(sphere(0.092, 10, 7), stone, Vector3(0, 0.05, -0.02), Vector3(0.3, 0.5, 0.2), g)
			r.scale = Vector3(1.18, 0.86, 1.0)
			var r2 := _mi(sphere(0.06, 8, 6), stone, Vector3(0.045, 0.085, -0.05), Vector3(-0.4, 0.9, 0.3), g)
			r2.scale = Vector3(1.1, 0.75, 1.05)
		"hammer":
			# киянка: деревянная рукоять, металлическая голова с бойком (−Z) и гвоздодёром (+Z)
			_mi(cyl(0.017, 0.021, 0.5, 8), wood, Vector3(0, 0.16, 0), Vector3.ZERO, g)
			_mi(cyl(0.024, 0.024, 0.13, 8), wrap, Vector3(0, -0.02, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.042, 0.05, 0.075)), metal, Vector3(0, 0.4, -0.005), Vector3.ZERO, g)
			_mi(cyl(0.026, 0.026, 0.06, 10), steel, Vector3(0, 0.4, -0.07), r90, g)
			for sx in [-0.011, 0.011]:
				_mi(box(Vector3(0.012, 0.022, 0.085)), metal, Vector3(sx, 0.392, 0.07), Vector3(-0.35, 0, 0), g)
		"torch":
			# факел: палка, обмотка из ткани сверху, пламя (светится само) и свет "Light"
			_mi(cyl(0.017, 0.021, 0.55, 8), dark_wood, Vector3(0, 0.17, 0), Vector3.ZERO, g)
			var rag := Tex.mat("cloth", Color(0.32, 0.24, 0.16), false, 4.0)
			_mi(cyl(0.033, 0.028, 0.11, 9), rag, Vector3(0, 0.45, 0), Vector3.ZERO, g)
			_mi(cyl(0.035, 0.035, 0.018, 9), rope, Vector3(0, 0.41, 0), Vector3.ZERO, g)
			var flame := Node3D.new()
			flame.name = "Flame"
			flame.position = Vector3(0, 0.5, 0)
			g.add_child(flame)
			var fo := StandardMaterial3D.new()
			fo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fo.albedo_color = Color(1.0, 0.45, 0.08)
			fo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fo.albedo_color.a = 0.85
			var fi := StandardMaterial3D.new()
			fi.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fi.albedo_color = Color(1.0, 0.86, 0.4)
			_mi(cyl(0.0, 0.04, 0.14, 8), fo, Vector3(0, 0.06, 0), Vector3.ZERO, flame)
			_mi(cyl(0.0, 0.024, 0.09, 7), fi, Vector3(0, 0.035, 0), Vector3.ZERO, flame)
			_mi(sphere(0.036, 8, 5), fo, Vector3(0, 0.0, 0), Vector3.ZERO, flame)
			var lt := OmniLight3D.new()
			lt.name = "Light"
			lt.position = Vector3(0, 0.62, 0)
			lt.light_color = Color(1.0, 0.62, 0.3)
			lt.light_energy = 1.6
			lt.omni_range = 11.0
			lt.omni_attenuation = 1.3
			lt.shadow_enabled = false
			g.add_child(lt)
		"club":
			_mi(cyl(0.046, 0.022, 0.68, 10), dark_wood, Vector3(0, 0.27, 0), Vector3.ZERO, g)
			_mi(cyl(0.027, 0.027, 0.17, 10), wrap, Vector3(0, -0.005, 0), Vector3.ZERO, g)
			_mi(cyl(0.049, 0.047, 0.05, 10), rust, Vector3(0, 0.47, 0), Vector3.ZERO, g)
			for i in 9:
				var a := i * TAU / 9.0 + float(i % 2) * 0.35
				var y := 0.42 + float(i % 3) * 0.065
				var rr := 0.022 + (y + 0.06) / 0.68 * 0.024 + 0.012
				_mi(box(Vector3(0.007, 0.007, 0.06)), metal, Vector3(cos(a) * rr, y, sin(a) * rr), Vector3(0, PI / 2.0 - a, 0), g)
		"machete":
			_mi(cyl(0.021, 0.023, 0.16, 8), wrap, Vector3(0, 0, 0), Vector3.ZERO, g)
			_mi(cyl(0.025, 0.025, 0.02, 8), dark, Vector3(0, -0.09, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.03, 0.02, 0.085)), dark, Vector3(0, 0.09, -0.005), Vector3.ZERO, g)
			_mi(box(Vector3(0.006, 0.46, 0.06)), steel, Vector3(0, 0.33, -0.012), Vector3.ZERO, g)
			_mi(box(Vector3(0.0075, 0.46, 0.012)), dark, Vector3(0, 0.33, 0.02), Vector3.ZERO, g)
			_mi(box(Vector3(0.006, 0.1, 0.052)), steel, Vector3(0, 0.585, -0.024), Vector3(-0.45, 0, 0), g)
		"sword":
			# самодельный меч: рукоять в верёвке, гарда поперёк клинка, клинок вверх (+Y), лезвие к -Z
			_mi(cyl(0.019, 0.021, 0.17, 8), wrap, Vector3(0, 0, 0), Vector3.ZERO, g)
			_mi(sphere(0.028, 8, 6), metal, Vector3(0, -0.1, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.026, 0.026, 0.17)), metal, Vector3(0, 0.095, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.008, 0.6, 0.048)), steel, Vector3(0, 0.41, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.0095, 0.52, 0.01)), dark, Vector3(0, 0.39, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.0085, 0.06, 0.034)), rust, Vector3(0, 0.3, -0.008), Vector3.ZERO, g)
			var tip := _mi(box(Vector3(0.008, 0.06, 0.034)), steel, Vector3(0, 0.725, 0), Vector3(0.785, 0, 0), g)
			tip.scale = Vector3(1.0, 1.0, 1.0)
		"bow":
			# лук: древко вертикально (+Y), рукоять в 0, плечи изогнуты к стрелку (+Z), тетива сзади
			var L := 0.56
			var k := 0.11
			var n := 7
			for side in [-1.0, 1.0]:
				for i in n:
					var y0 := float(i) / n * L
					var y1 := float(i + 1) / n * L
					var z0 := k * pow(y0 / L, 2.0)
					var z1 := k * pow(y1 / L, 2.0)
					var mid := Vector3(0, side * (y0 + y1) / 2.0, (z0 + z1) / 2.0)
					var seg_len := Vector2(y1 - y0, z1 - z0).length()
					var ang: float = atan2(z1 - z0, y1 - y0) * side
					var r0 := 0.017 - 0.008 * float(i) / n
					# плечи плоские и широкие, как у настоящего лука
					var limb := _mi(cyl(r0 - 0.002, r0, seg_len + 0.004, 6), wood, mid, Vector3(ang, 0, 0), g)
					limb.scale = Vector3(1.7, 1.0, 0.75)
				_mi(cyl(0.012, 0.012, 0.03, 6), rope, Vector3(0, side * (L - 0.03), k * 0.9), Vector3.ZERO, g)
			_mi(cyl(0.022, 0.022, 0.13, 8), wrap, Vector3(0, 0, 0), Vector3.ZERO, g)
			# тетива
			_mi(cyl(0.0025, 0.0025, L * 2.0, 4), rope, Vector3(0, 0, k + 0.004), Vector3.ZERO, g)
			# стрела на тетиве
			_mi(cyl(0.006, 0.006, 0.68, 5), wood, Vector3(0.018, 0.02, k - 0.33), r90, g)
			_mi(cyl(0.0, 0.014, 0.05, 4), stone, Vector3(0.018, 0.02, k - 0.69), Vector3(-PI / 2.0, 0, 0), g)
			_mi(box(Vector3(0.002, 0.035, 0.08)), Tex.color_mat(Color(0.92, 0.9, 0.85)), Vector3(0.018, 0.02, k - 0.05), Vector3.ZERO, g)
			_marker("Muzzle", Vector3(0.018, 0.02, -0.6), g)
			_marker("LeftGrip", Vector3(0.0, 0.0, k + 0.03), g)
			_marker("Sight", Vector3(0.018, 0.045, 0.05), g)
		"stone_hatchet", "hatchet", "stone_pickaxe", "pickaxe":
			var is_stone := id.begins_with("stone")
			var head_m: Material = stone if is_stone else metal
			var top := 0.46
			_mi(cyl(0.02, 0.024, 0.6, 8), wood, Vector3(0, 0.2, 0), Vector3.ZERO, g)
			_mi(cyl(0.026, 0.026, 0.12, 8), wrap if not is_stone else rope, Vector3(0, -0.02, 0), Vector3.ZERO, g)
			if id.ends_with("hatchet"):
				if is_stone:
					var h1 := _mi(box(Vector3(0.045, 0.1, 0.15)), head_m, Vector3(0, top, -0.05), Vector3(0.12, 0, 0), g)
					h1.scale = Vector3(1.0, 1.0, 1.0)
					_mi(box(Vector3(0.026, 0.13, 0.05)), head_m, Vector3(0, top, -0.13), Vector3(0.1, 0, 0), g)
					for yy in [top - 0.06, top + 0.06]:
						_mi(cyl(0.031, 0.031, 0.025, 8), rope, Vector3(0, yy, 0), Vector3.ZERO, g)
					_mi(box(Vector3(0.05, 0.13, 0.02)), rope, Vector3(0, top, 0.0), Vector3(0, 0, 0.5), g)
				else:
					_mi(box(Vector3(0.036, 0.065, 0.1)), head_m, Vector3(0, top, -0.03), Vector3.ZERO, g)
					_mi(box(Vector3(0.012, 0.14, 0.06)), steel, Vector3(0, top, -0.105), Vector3.ZERO, g)
					_mi(box(Vector3(0.04, 0.055, 0.035)), dark, Vector3(0, top, 0.035), Vector3.ZERO, g)
			else:
				var pt := top + 0.04
				var cm: Material = rope if is_stone else dark
				_mi(box(Vector3(0.05, 0.065, 0.055)), cm, Vector3(0, pt, 0), Vector3.ZERO, g)
				_mi(box(Vector3(0.034, 0.04, 0.17)), head_m, Vector3(0, pt - 0.012, -0.1), Vector3(-0.28, 0, 0), g)
				_mi(box(Vector3(0.022, 0.026, 0.07)), head_m if is_stone else steel, Vector3(0, pt - 0.05, -0.2), Vector3(-0.5, 0, 0), g)
				_mi(box(Vector3(0.034, 0.04, 0.17)), head_m, Vector3(0, pt - 0.012, 0.1), Vector3(0.28, 0, 0), g)
				_mi(box(Vector3(0.022, 0.026, 0.07)), head_m if is_stone else steel, Vector3(0, pt - 0.05, 0.2), Vector3(0.5, 0, 0), g)
		"pistol":
			_mi(box(Vector3(0.034, 0.046, 0.2)), rust, Vector3(0, 0.072, -0.07), Vector3.ZERO, g)
			_mi(cyl(0.014, 0.014, 0.07, 10), metal, Vector3(0, 0.074, -0.2), r90, g)
			_mi(cyl(0.007, 0.007, 0.072, 6), dark, Vector3(0, 0.074, -0.2), r90, g)
			_mi(box(Vector3(0.03, 0.11, 0.046)), wood, Vector3(0, 0.0, 0.022), Vector3(-0.22, 0, 0), g)
			_mi(box(Vector3(0.008, 0.008, 0.055)), dark, Vector3(0, 0.022, -0.035), Vector3.ZERO, g)
			_mi(box(Vector3(0.008, 0.03, 0.008)), dark, Vector3(0, 0.035, -0.062), Vector3.ZERO, g)
			_mi(box(Vector3(0.006, 0.022, 0.006)), dark, Vector3(0, 0.038, -0.03), Vector3(0.3, 0, 0), g)
			_mi(box(Vector3(0.008, 0.012, 0.01)), dark, Vector3(0, 0.1, -0.16), Vector3.ZERO, g)
			_mi(box(Vector3(0.022, 0.012, 0.01)), dark, Vector3(0, 0.1, 0.02), Vector3.ZERO, g)
			_mi(box(Vector3(0.012, 0.022, 0.016)), dark, Vector3(0, 0.094, 0.038), Vector3(-0.3, 0, 0), g)
			_marker("Muzzle", Vector3(0, 0.074, -0.24), g)
			_marker("LeftGrip", Vector3(-0.04, -0.02, 0.02), g)
			_marker("Sight", Vector3(0, 0.106, 0.03), g)
			_marker("Top", Vector3(0, 0.095, -0.075), g)
			_marker("Under", Vector3(0, 0.049, -0.15), g)
			_marker("MagBase", Vector3(0, -0.05, 0.034), g)
		"shotgun":
			for x in [-0.02, 0.02]:
				_mi(cyl(0.019, 0.019, 0.62, 10), metal, Vector3(x, 0.065, -0.4), r90, g)
				_mi(cyl(0.012, 0.012, 0.622, 8), dark, Vector3(x, 0.065, -0.4), r90, g)
			_mi(box(Vector3(0.012, 0.006, 0.6)), dark, Vector3(0, 0.088, -0.4), Vector3.ZERO, g)
			_mi(box(Vector3(0.056, 0.062, 0.16)), rust, Vector3(0, 0.055, -0.03), Vector3.ZERO, g)
			_mi(box(Vector3(0.052, 0.036, 0.22)), wood, Vector3(0, 0.032, -0.25), Vector3.ZERO, g)
			_mi(box(Vector3(0.04, 0.09, 0.06)), wood, Vector3(0, 0.0, 0.05), Vector3(-0.35, 0, 0), g)
			_mi(box(Vector3(0.046, 0.085, 0.27)), wood, Vector3(0, -0.012, 0.2), Vector3(-0.1, 0, 0), g)
			_mi(box(Vector3(0.008, 0.008, 0.06)), dark, Vector3(0, 0.012, -0.03), Vector3.ZERO, g)
			_mi(box(Vector3(0.006, 0.024, 0.006)), dark, Vector3(0, 0.028, -0.02), Vector3(0.3, 0, 0), g)
			_marker("Muzzle", Vector3(0, 0.065, -0.72), g)
			_marker("LeftGrip", Vector3(0, 0.005, -0.27), g)
			_marker("Sight", Vector3(0, 0.094, -0.02), g)
			_marker("Top", Vector3(0, 0.086, -0.06), g)
			_marker("Under", Vector3(0, 0.046, -0.53), g)
		"rifle":
			_mi(cyl(0.013, 0.013, 0.5, 10), metal, Vector3(0, 0.076, -0.55), r90, g)
			_mi(box(Vector3(0.05, 0.055, 0.52)), wood, Vector3(0, 0.045, -0.2), Vector3.ZERO, g)
			_mi(box(Vector3(0.042, 0.042, 0.17)), dark, Vector3(0, 0.086, -0.02), Vector3.ZERO, g)
			_mi(cyl(0.006, 0.006, 0.055, 6), dark, Vector3(0.035, 0.09, 0.035), Vector3(0, 0, PI / 2.0), g)
			_mi(sphere(0.011, 6, 4), dark, Vector3(0.064, 0.09, 0.035), Vector3.ZERO, g)
			_mi(cyl(0.021, 0.021, 0.22, 10), dark, Vector3(0, 0.135, -0.05), r90, g)
			_mi(cyl(0.027, 0.023, 0.05, 10), dark, Vector3(0, 0.135, -0.17), r90, g)
			_mi(cyl(0.025, 0.021, 0.04, 10), dark, Vector3(0, 0.135, 0.07), r90, g)
			_mi(cyl(0.02, 0.02, 0.002, 10), Tex.color_mat(Color(0.3, 0.55, 0.75), {"metallic": 0.9, "roughness": 0.05}), Vector3(0, 0.135, -0.196), r90, g)
			for z in [-0.1, 0.0]:
				_mi(box(Vector3(0.014, 0.03, 0.014)), dark, Vector3(0, 0.11, z), Vector3.ZERO, g)
			_mi(box(Vector3(0.04, 0.09, 0.06)), wood, Vector3(0, 0.0, 0.06), Vector3(-0.35, 0, 0), g)
			_mi(box(Vector3(0.046, 0.095, 0.27)), wood, Vector3(0, 0.0, 0.24), Vector3(-0.08, 0, 0), g)
			_mi(box(Vector3(0.008, 0.008, 0.06)), dark, Vector3(0, 0.012, -0.02), Vector3.ZERO, g)
			_marker("Muzzle", Vector3(0, 0.076, -0.82), g)
			_marker("LeftGrip", Vector3(0, 0.008, -0.3), g)
			_marker("Sight", Vector3(0, 0.135, 0.09), g)
			_marker("Under", Vector3(0, 0.017, -0.43), g)
			_marker("MagBase", Vector3(0, 0.02, -0.07), g)
		"oil_lamp":
			# масляная лампа «летучая мышь»: дужка-ручка в хвате (0,0,0), под ней стеклянный колпак с фитилём, бачок с маслом
			var tin := Tex.color_mat(Color(0.32, 0.36, 0.3), {"roughness": 0.5, "metallic": 0.45})
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(1.0, 0.92, 0.75, 0.35)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.1
			_mi(box(Vector3(0.012, 0.012, 0.11)), tin, Vector3(0, 0.0, 0), Vector3.ZERO, g)
			for sz in [-0.055, 0.055]:
				_mi(box(Vector3(0.008, 0.09, 0.008)), tin, Vector3(0, -0.045, sz), Vector3.ZERO, g)
			_mi(cyl(0.03, 0.05, 0.035, 10), tin, Vector3(0, -0.1, 0), Vector3.ZERO, g)
			_mi(cyl(0.045, 0.045, 0.1, 12), glass, Vector3(0, -0.165, 0), Vector3.ZERO, g)
			for k in 3:
				var ang := float(k) * TAU / 3.0
				_mi(box(Vector3(0.006, 0.1, 0.006)), tin, Vector3(cos(ang) * 0.047, -0.165, sin(ang) * 0.047), Vector3.ZERO, g)
			_mi(cyl(0.06, 0.06, 0.05, 12), tin, Vector3(0, -0.24, 0), Vector3.ZERO, g)
			var lflame := Node3D.new()
			lflame.name = "Flame"
			lflame.position = Vector3(0, -0.18, 0)
			g.add_child(lflame)
			_mi(cyl(0.0, 0.012, 0.04, 6), _glow_mat(Color(1.0, 0.75, 0.3)), Vector3(0, 0.0, 0), Vector3.ZERO, lflame)
			var ll := OmniLight3D.new()
			ll.name = "Light"
			ll.position = Vector3(0, -0.17, 0)
			ll.light_color = Color(1.0, 0.78, 0.48)
			ll.light_energy = 1.35
			ll.omni_range = 14.0
			ll.omni_attenuation = 1.1
			ll.shadow_enabled = false
			g.add_child(ll)
		"flashlight":
			# фонарик: корпус вдоль оси хвата (+Y), стекло сверху — в руке его поворачивают стеклом вперёд
			var body := Tex.color_mat(Color(0.16, 0.17, 0.19), {"roughness": 0.45, "metallic": 0.4})
			_mi(cyl(0.017, 0.017, 0.17, 12), body, Vector3(0, 0.02, 0), Vector3.ZERO, g)
			for yy in [-0.03, -0.005, 0.02]:
				_mi(cyl(0.0185, 0.0185, 0.008, 12), rust, Vector3(0, yy, 0), Vector3.ZERO, g)
			_mi(cyl(0.026, 0.018, 0.045, 12), body, Vector3(0, 0.127, 0), Vector3.ZERO, g)
			_mi(cyl(0.0265, 0.0265, 0.008, 12), steel, Vector3(0, 0.152, 0), Vector3.ZERO, g)
			_mi(cyl(0.023, 0.023, 0.004, 12), _glow_mat(Color(1.0, 0.97, 0.85)), Vector3(0, 0.155, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.012, 0.02, 0.01)), dark, Vector3(0, 0.07, -0.017), Vector3.ZERO, g)
			_marker("Lamp", Vector3(0, 0.16, 0), g)
	if not att.is_empty():
		add_attachments(g, id, att)
	return g

## Материал, который светится сам (стекло фонаря, точка лазера)
static func _glow_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

const ATT_MOUNTS := {"muzzle": "Muzzle", "under": "Under", "sight": "Top", "mag": "MagBase"}

## Модули на оружии: ставятся в узлы-крепления модели (Muzzle, Under, Top, MagBase).
## Глушитель удлиняет ствол (узел Muzzle переезжает на его срез), коллиматор задаёт новую точку прицеливания (Sight)
static func add_attachments(g: Node3D, id: String, att: Dictionary) -> void:
	for slot in att:
		var aid := String(att[slot])
		if not ATT_MOUNTS.has(String(slot)):
			continue
		var mk := g.get_node_or_null(String(ATT_MOUNTS[String(slot)])) as Node3D
		if mk == null or not Items.can_attach(id, aid):
			continue
		var an := attachment(aid)
		an.name = "Att_" + String(slot)
		an.position = mk.position
		if aid == "att_extmag" and id == "pistol":
			an.rotation.x = -0.22
		g.add_child(an)
		if slot == "muzzle":
			var tip := an.get_node_or_null("Tip") as Node3D
			if tip != null:
				mk.position += tip.position
		elif slot == "sight":
			var s := g.get_node_or_null("Sight") as Node3D
			var hs := an.get_node_or_null("Sight") as Node3D
			if s != null and hs != null:
				s.position = an.position + hs.position

## Модель модуля в своих осях: крепление в (0,0,0), вперёд — −Z
static func attachment(aid: String) -> Node3D:
	var g := Node3D.new()
	var dark := Tex.color_mat(Color(0.13, 0.13, 0.14), {"roughness": 0.5, "metallic": 0.35})
	var steel := Tex.color_mat(Color(0.55, 0.57, 0.6), {"metallic": 0.6, "roughness": 0.35})
	var r90 := Vector3(PI / 2.0, 0, 0)
	match aid:
		"att_silencer":
			_mi(cyl(0.021, 0.021, 0.16, 12), dark, Vector3(0, 0, -0.08), r90, g)
			for z in [-0.006, -0.154]:
				_mi(cyl(0.0225, 0.0225, 0.012, 12), steel, Vector3(0, 0, z), r90, g)
			_mi(cyl(0.007, 0.007, 0.002, 8), Tex.color_mat(Color(0.02, 0.02, 0.02)), Vector3(0, 0, -0.161), r90, g)
			_marker("Tip", Vector3(0, 0, -0.163), g)
		"att_laser":
			_mi(box(Vector3(0.014, 0.008, 0.05)), steel, Vector3(0, -0.004, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.024, 0.026, 0.07)), dark, Vector3(0, -0.021, -0.005), Vector3.ZERO, g)
			_mi(box(Vector3(0.008, 0.006, 0.012)), Tex.color_mat(Color(0.75, 0.12, 0.1)), Vector3(0.0, -0.005, 0.02), Vector3.ZERO, g)
			_mi(cyl(0.006, 0.006, 0.004, 8), _glow_mat(Color(1.0, 0.12, 0.08)), Vector3(0, -0.021, -0.041), r90, g)
			_marker("Beam", Vector3(0, -0.021, -0.045), g)
		"att_flashlight":
			_mi(box(Vector3(0.014, 0.008, 0.05)), steel, Vector3(0, -0.004, 0), Vector3.ZERO, g)
			_mi(cyl(0.015, 0.015, 0.075, 12), dark, Vector3(0, -0.024, -0.005), r90, g)
			_mi(cyl(0.02, 0.016, 0.026, 12), dark, Vector3(0, -0.024, -0.053), r90, g)
			_mi(cyl(0.017, 0.017, 0.003, 12), _glow_mat(Color(1.0, 0.97, 0.85)), Vector3(0, -0.024, -0.067), r90, g)
			_marker("Lamp", Vector3(0, -0.024, -0.07), g)
		"att_holo":
			# коллиматор: основание на планке, окно с красной точкой; Sight — центр окна
			var wy := 0.042
			_mi(box(Vector3(0.03, 0.01, 0.06)), dark, Vector3(0, 0.005, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.034, 0.014, 0.026)), dark, Vector3(0, 0.017, 0.014), Vector3.ZERO, g)
			for sx in [-1.0, 1.0]:
				_mi(box(Vector3(0.005, 0.042, 0.012)), dark, Vector3(sx * 0.0215, wy, -0.012), Vector3.ZERO, g)
			_mi(box(Vector3(0.048, 0.005, 0.014)), dark, Vector3(0, wy + 0.023, -0.012), Vector3.ZERO, g)
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.55, 0.75, 0.95, 0.16)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.metallic = 0.3
			glass.roughness = 0.05
			_mi(box(Vector3(0.038, 0.04, 0.002)), glass, Vector3(0, wy, -0.012), Vector3.ZERO, g)
			_mi(sphere(0.0022, 6, 4), _glow_mat(Color(1.0, 0.1, 0.08)), Vector3(0, wy, -0.0135), Vector3.ZERO, g)
			_marker("Sight", Vector3(0, wy, 0.0), g)
		"att_extmag":
			_mi(box(Vector3(0.026, 0.065, 0.042)), dark, Vector3(0, -0.032, 0), Vector3.ZERO, g)
			_mi(box(Vector3(0.03, 0.01, 0.046)), steel, Vector3(0, -0.066, 0), Vector3.ZERO, g)
	return g

## Предмет в руке от первого лица (еда, бинт, ресурс, одежда, постройка). Лежит на кулаке (хват в 0,0,0).
static func held_item(id: String) -> Node3D:
	var g := Node3D.new()
	var m := Node3D.new()
	m.position = Vector3(0, 0.075, -0.012)
	g.add_child(m)
	var it: Dictionary = Items.ITEMS.get(id, {})
	var metal := Tex.mat("metal", Color(0.75, 0.77, 0.8), false, 3.0, {"metallic": 0.35, "roughness": 0.45})
	var stone := Tex.mat("rock", Color(0.72, 0.7, 0.67), false, 5.0)
	var canvas := Tex.mat("canvas", Color(0.85, 0.75, 0.55), false, 5.0)
	var r90 := Vector3(PI / 2.0, 0, 0)
	var rz := Vector3(0, 0, PI / 2.0)
	match id:
		"bandage":
			_mi(cyl(0.035, 0.035, 0.065, 14), Tex.mat("cloth", Color(0.96, 0.94, 0.9), false, 6.0), Vector3.ZERO, rz, m)
			_mi(cyl(0.012, 0.012, 0.067, 8), Tex.color_mat(Color(0.75, 0.7, 0.62)), Vector3.ZERO, rz, m)
			_mi(box(Vector3(0.06, 0.004, 0.07)), Tex.mat("cloth", Color(0.96, 0.94, 0.9), false, 6.0), Vector3(0, -0.03, -0.04), Vector3(0.6, 0, 0), m)
		"medkit":
			_mi(box(Vector3(0.13, 0.085, 0.055)), Tex.color_mat(Color(0.82, 0.16, 0.14), {"roughness": 0.5}), Vector3.ZERO, Vector3.ZERO, m)
			var wm := Tex.color_mat(Color(0.97, 0.97, 0.95))
			_mi(box(Vector3(0.05, 0.015, 0.004)), wm, Vector3(0, 0, -0.029), Vector3.ZERO, m)
			_mi(box(Vector3(0.015, 0.05, 0.004)), wm, Vector3(0, 0, -0.029), Vector3.ZERO, m)
			_mi(box(Vector3(0.06, 0.012, 0.02)), Tex.color_mat(Color(0.15, 0.15, 0.15)), Vector3(0, 0.05, 0), Vector3.ZERO, m)
		"water":
			_mi(cyl(0.031, 0.033, 0.15, 14), Tex.color_mat(Color(0.5, 0.75, 0.92), {"roughness": 0.08, "metallic": 0.1}), Vector3(0, 0.03, 0), Vector3.ZERO, m)
			_mi(cyl(0.0335, 0.0335, 0.055, 14), Tex.color_mat(Color(0.15, 0.4, 0.75)), Vector3(0, 0.02, 0), Vector3.ZERO, m)
			_mi(cyl(0.013, 0.03, 0.035, 12), Tex.color_mat(Color(0.5, 0.75, 0.92), {"roughness": 0.08}), Vector3(0, 0.122, 0), Vector3.ZERO, m)
			_mi(cyl(0.014, 0.014, 0.02, 10), Tex.color_mat(Color(0.95, 0.95, 0.97)), Vector3(0, 0.148, 0), Vector3.ZERO, m)
		"canned":
			_mi(cyl(0.036, 0.036, 0.085, 14), metal, Vector3(0, 0.01, 0), Vector3.ZERO, m)
			_mi(cyl(0.037, 0.037, 0.06, 14), Tex.color_mat(Color(0.85, 0.35, 0.15)), Vector3(0, 0.01, 0), Vector3.ZERO, m)
			_mi(cyl(0.0372, 0.0372, 0.02, 14), Tex.color_mat(Color(0.95, 0.85, 0.4)), Vector3(0, 0.012, 0), Vector3.ZERO, m)
		"coconut":
			var cn := _mi(sphere(0.062, 12, 8), Tex.mat("bark", Color(0.55, 0.38, 0.22), false, 4.0), Vector3(0, 0.01, 0), Vector3.ZERO, m)
			cn.scale = Vector3(1.0, 1.1, 1.0)
			for i in 3:
				var a := i * TAU / 3.0
				_mi(sphere(0.008, 6, 4), Tex.color_mat(Color(0.15, 0.08, 0.04)), Vector3(cos(a) * 0.015, 0.075, sin(a) * 0.015), Vector3.ZERO, m)
		"berries":
			var bm := Tex.color_mat(Color(0.78, 0.08, 0.2), {"roughness": 0.25})
			for p in [Vector3(0, 0, 0), Vector3(0.03, 0.005, 0.01), Vector3(-0.028, 0.004, 0.012), Vector3(0.012, 0.004, -0.03), Vector3(-0.012, 0.03, -0.006), Vector3(0.014, 0.028, 0.012)]:
				_mi(sphere(0.019, 8, 5), bm, p, Vector3.ZERO, m)
			_mi(box(Vector3(0.05, 0.003, 0.025)), Tex.color_mat(Color(0.25, 0.55, 0.2)), Vector3(0.01, 0.05, 0), Vector3(0.2, 0.5, 0.3), m)
		"mushroom":
			var cap := Tex.color_mat(Color(0.55, 0.32, 0.16), {"roughness": 0.6})
			var stem_m := Tex.color_mat(Color(0.93, 0.9, 0.82))
			for mp in [[Vector3(0, 0, 0), 1.0, 0.0], [Vector3(0.035, -0.012, 0.012), 0.75, 0.35], [Vector3(-0.03, -0.015, -0.01), 0.65, -0.4]]:
				var o: Vector3 = mp[0]
				var k: float = mp[1]
				var st := _mi(cyl(0.011 * k, 0.014 * k, 0.06 * k, 8), stem_m, o, Vector3(0, 0, float(mp[2]) * 0.4), m)
				var cp := _mi(sphere(0.032 * k, 10, 6), cap, o + Vector3(0, 0.03 * k, 0), Vector3.ZERO, m)
				cp.scale = Vector3(1.0, 0.55, 1.0)
				st.scale = Vector3.ONE
		"fish":
			var fm := Tex.color_mat(Color(0.75, 0.48, 0.25), {"roughness": 0.6})
			var fb := _mi(sphere(0.05, 12, 8), fm, Vector3(0, 0.005, 0), Vector3.ZERO, m)
			fb.scale = Vector3(0.55, 0.75, 1.8)
			_mi(box(Vector3(0.008, 0.07, 0.05)), fm, Vector3(0, 0.005, 0.1), Vector3(0.6, 0, 0), m)
			for i in 3:
				_mi(box(Vector3(0.056, 0.004, 0.006)), Tex.color_mat(Color(0.25, 0.14, 0.07)), Vector3(0, 0.03, -0.03 + i * 0.03), Vector3(0, 0, 0), m)
		"raw_fish":
			var rf := Tex.color_mat(Color(0.62, 0.68, 0.74), {"roughness": 0.25, "metallic": 0.2})
			var rb := _mi(sphere(0.05, 12, 8), rf, Vector3(0, 0.005, 0), Vector3.ZERO, m)
			rb.scale = Vector3(0.5, 0.75, 1.8)
			_mi(box(Vector3(0.008, 0.07, 0.05)), rf, Vector3(0, 0.005, 0.1), Vector3(0.6, 0, 0), m)
			var back := _mi(sphere(0.045, 10, 6), Tex.color_mat(Color(0.25, 0.35, 0.45), {"roughness": 0.3}), Vector3(0, 0.022, 0), Vector3.ZERO, m)
			back.scale = Vector3(0.35, 0.4, 1.7)
			for s in [-1.0, 1.0]:
				_mi(sphere(0.007, 6, 4), Tex.color_mat(Color(0.05, 0.05, 0.05)), Vector3(s * 0.022, 0.015, -0.065), Vector3.ZERO, m)
		"raw_meat", "cooked_meat":
			var cooked := id == "cooked_meat"
			var mm := Tex.color_mat(Color(0.5, 0.27, 0.13) if cooked else Color(0.62, 0.14, 0.13), {"roughness": 0.75 if cooked else 0.5})
			var mb := _mi(sphere(0.045, 12, 8), mm, Vector3(0, 0.01, 0.02), Vector3.ZERO, m)
			mb.scale = Vector3(1.0, 0.6, 1.3)
			_mi(cyl(0.012, 0.012, 0.09, 8), Tex.color_mat(Color(0.93, 0.9, 0.82)), Vector3(0, 0.0, -0.08), r90, m)
			_mi(sphere(0.017, 8, 5), Tex.color_mat(Color(0.93, 0.9, 0.82)), Vector3(0, 0.0, -0.125), Vector3.ZERO, m)
			if not cooked:
				# прожилки жира
				for i in 3:
					_mi(box(Vector3(0.05, 0.004, 0.006)), Tex.color_mat(Color(0.93, 0.85, 0.78)), Vector3(-0.01 + i * 0.01, 0.026, -0.005 + i * 0.022), Vector3(0, 0.4 * i - 0.3, 0), m)
		"hide":
			var hm := Tex.mat("cloth", Color(0.48, 0.33, 0.2), false, 4.0, {"roughness": 1.0})
			for i in 3:
				_mi(box(Vector3(0.13, 0.018, 0.1)), hm, Vector3(0, i * 0.018, 0), Vector3(0, i * 0.15, 0), m)
			_mi(box(Vector3(0.006, 0.06, 0.104)), Tex.color_mat(Color(0.3, 0.2, 0.12)), Vector3(0, 0.025, 0), Vector3.ZERO, m)
		"fishing_rod":
			# удилище по оси хвата (+Y), как рукоять оружия; вперёд его наклоняет поза кисти. Кончик — маркер Tip
			var rw := Tex.mat("planks", Color(0.72, 0.55, 0.36), false, 2.5)
			_mi(cyl(0.006, 0.016, 1.3, 6), rw, Vector3(0, 0.62, 0), Vector3.ZERO, m)
			_mi(cyl(0.02, 0.02, 0.2, 8), Tex.mat("cloth", Color(0.3, 0.25, 0.2), false, 4.0), Vector3(0, -0.02, 0), Vector3.ZERO, m)
			# катушка снизу удилища (со стороны ладони, к камере)
			_mi(cyl(0.032, 0.032, 0.025, 10), Tex.color_mat(Color(0.4, 0.3, 0.2)), Vector3(0, 0.14, 0.045), rz, m)
			_mi(cyl(0.006, 0.006, 0.05, 5), metal, Vector3(0, 0.14, 0.022), r90, m)
			for yy in [0.45, 0.8, 1.1]:
				_mi(cyl(0.008, 0.008, 0.004, 6), metal, Vector3(0, yy, 0.012), r90, m)
			_marker("Tip", Vector3(0, 1.27, 0), m)
		"arrow":
			var wd := Tex.mat("planks", Color(0.8, 0.62, 0.44), false, 2.5)
			for i in 3:
				var x := (i - 1) * 0.014
				_mi(cyl(0.005, 0.005, 0.36, 5), wd, Vector3(x, 0.04, 0), Vector3(0, 0, 0.12), m)
				_mi(cyl(0.0, 0.011, 0.04, 4), stone, Vector3(x + 0.024, 0.24, 0), Vector3(0, 0, 0.12), m)
				_mi(box(Vector3(0.002, 0.06, 0.025)), Tex.color_mat(Color(0.92, 0.9, 0.85)), Vector3(x - 0.016, -0.1, 0), Vector3(0, 0, 0.12), m)
		"ammo_pistol", "ammo_rifle", "ammo_shell":
			var brass := Tex.color_mat(Color(0.85, 0.65, 0.3), {"metallic": 0.85, "roughness": 0.3})
			for i in 3:
				var x := (i - 1) * 0.026
				if id == "ammo_shell":
					_mi(cyl(0.012, 0.012, 0.06, 10), Tex.color_mat(Color(0.75, 0.15, 0.12)), Vector3(x, 0.01, 0), Vector3.ZERO, m)
					_mi(cyl(0.0125, 0.0125, 0.016, 10), brass, Vector3(x, -0.022, 0), Vector3.ZERO, m)
				else:
					var ln := 0.05 if id == "ammo_rifle" else 0.032
					_mi(cyl(0.008, 0.008, ln, 10), brass, Vector3(x, 0.0, 0), Vector3.ZERO, m)
					_mi(cyl(0.002, 0.0075, 0.02, 10), Tex.color_mat(Color(0.65, 0.45, 0.3), {"metallic": 0.7}), Vector3(x, ln / 2.0 + 0.01, 0), Vector3.ZERO, m)
		"scrap":
			var rust := Tex.mat("rust", Color.WHITE, false, 5.0, {"metallic": 0.3, "roughness": 0.7})
			_mi(box(Vector3(0.09, 0.008, 0.06)), rust, Vector3(0, 0, 0), Vector3(0.2, 0.4, 0.1), m)
			_mi(box(Vector3(0.06, 0.008, 0.05)), metal, Vector3(0.01, 0.015, 0.005), Vector3(-0.3, -0.5, 0.2), m)
			_mi(cyl(0.022, 0.022, 0.01, 10), metal, Vector3(-0.02, 0.03, -0.01), Vector3(0.4, 0, 0.3), m)
		"wood":
			_mi(cyl(0.042, 0.046, 0.24, 10), Tex.mat("bark", Color(0.6, 0.45, 0.3), false, 4.0), Vector3.ZERO, rz, m)
			for s in [-1.0, 1.0]:
				_mi(cyl(0.039, 0.039, 0.004, 10), Tex.color_mat(Color(0.85, 0.7, 0.48)), Vector3(s * 0.121, 0, 0), rz, m)
		"stones", "metal_ore", "sulfur_ore":
			var r1 := _mi(sphere(0.045, 9, 6), stone, Vector3(-0.015, 0.0, 0.0), Vector3(0.3, 0.6, 0.0), m)
			r1.scale = Vector3(1.2, 0.85, 1.0)
			var r2 := _mi(sphere(0.035, 8, 5), stone, Vector3(0.035, 0.015, -0.01), Vector3(0.0, 0.2, 0.5), m)
			r2.scale = Vector3(1.0, 0.8, 1.1)
			if id != "stones":
				var vm_: Material = Tex.color_mat(Color(0.75, 0.6, 0.45), {"metallic": 0.9, "roughness": 0.25}) if id == "metal_ore" else Tex.color_mat(Color(0.95, 0.85, 0.2), {"roughness": 0.4})
				for p in [Vector3(-0.03, 0.03, -0.02), Vector3(0.01, 0.035, 0.015), Vector3(0.045, 0.035, -0.02), Vector3(-0.05, 0.0, 0.02)]:
					_mi(box(Vector3(0.018, 0.014, 0.016)), vm_, p, Vector3(0.5, 0.7, 0.2), m)
		"metal_frag":
			for i in 5:
				var a := i * 1.3
				_mi(box(Vector3(0.03, 0.012, 0.022)), metal, Vector3(cos(a) * 0.025, (i % 2) * 0.012, sin(a) * 0.025), Vector3(a, a * 0.7, 0.3), m)
		"sulfur":
			for i in 6:
				var a := i * 1.1
				_mi(box(Vector3(0.022, 0.03, 0.022)), Tex.color_mat(Color(0.98, 0.88, 0.25), {"roughness": 0.35}), Vector3(cos(a) * 0.025, (i % 2) * 0.014, sin(a) * 0.025), Vector3(a, a, 0.4), m)
		"charcoal":
			for i in 5:
				var a := i * 1.4
				_mi(box(Vector3(0.035, 0.022, 0.025)), Tex.color_mat(Color(0.08, 0.08, 0.08), {"roughness": 0.95}), Vector3(cos(a) * 0.025, (i % 2) * 0.015, sin(a) * 0.025), Vector3(a, a * 0.5, 0.2), m)
		"gunpowder":
			var sk := _mi(sphere(0.045, 10, 7), Tex.mat("canvas", Color(0.5, 0.45, 0.4), false, 5.0), Vector3(0, 0.0, 0), Vector3.ZERO, m)
			sk.scale = Vector3(1.0, 0.85, 1.0)
			_mi(cyl(0.012, 0.022, 0.03, 8), Tex.mat("canvas", Color(0.5, 0.45, 0.4), false, 5.0), Vector3(0, 0.045, 0), Vector3.ZERO, m)
			_mi(cyl(0.014, 0.014, 0.006, 8), Tex.color_mat(Color(0.7, 0.55, 0.3)), Vector3(0, 0.045, 0), Vector3.ZERO, m)
		"cloth":
			for i in 3:
				_mi(box(Vector3(0.11, 0.018, 0.08)), Tex.mat("cloth", Color(0.92, 0.88, 0.78).darkened(i * 0.06), false, 5.0), Vector3(i * 0.004, i * 0.018 - 0.01, -i * 0.004), Vector3(0, i * 0.08, 0), m)
		"rope":
			for i in 2:
				var t := TorusMesh.new()
				t.inner_radius = 0.032
				t.outer_radius = 0.05
				t.rings = 16
				t.ring_segments = 6
				_mi(t, Tex.mat("canvas", Color(0.8, 0.66, 0.44), false, 6.0), Vector3(0, i * 0.016, 0), Vector3(0.3, 0, 0), m)
		"gears":
			var gm := metal
			_mi(cyl(0.04, 0.04, 0.016, 14), gm, Vector3.ZERO, r90, m)
			_mi(cyl(0.012, 0.012, 0.02, 8), Tex.color_mat(Color(0.2, 0.2, 0.22)), Vector3.ZERO, r90, m)
			for i in 10:
				var a := i * TAU / 10.0
				_mi(box(Vector3(0.014, 0.014, 0.016)), gm, Vector3(cos(a) * 0.045, sin(a) * 0.045, 0), Vector3(0, 0, a), m)
		"pipe":
			_mi(cyl(0.018, 0.018, 0.22, 12), metal, Vector3.ZERO, rz, m)
			for s in [-1.0, 1.0]:
				_mi(cyl(0.011, 0.011, 0.003, 10), Tex.color_mat(Color(0.05, 0.05, 0.05)), Vector3(s * 0.111, 0, 0), rz, m)
		"spring":
			for i in 6:
				var t2 := TorusMesh.new()
				t2.inner_radius = 0.02
				t2.outer_radius = 0.026
				t2.rings = 14
				t2.ring_segments = 5
				_mi(t2, metal, Vector3(0, i * 0.014 - 0.02, 0), Vector3(0.12, 0, 0), m)
		"watch":
			var gold := Tex.color_mat(Color(0.95, 0.75, 0.3), {"metallic": 0.95, "roughness": 0.2})
			_mi(cyl(0.032, 0.032, 0.012, 16), gold, Vector3.ZERO, Vector3(0.5, 0, 0), m)
			_mi(cyl(0.027, 0.027, 0.014, 16), Tex.color_mat(Color(0.96, 0.94, 0.88)), Vector3.ZERO, Vector3(0.5, 0, 0), m)
			_mi(box(Vector3(0.022, 0.004, 0.12)), Tex.color_mat(Color(0.35, 0.22, 0.12)), Vector3(0, -0.01, 0.0), Vector3(0.5, 0, 0), m)
		"wristwatch":
			var steel_w := Tex.color_mat(Color(0.78, 0.8, 0.83), {"metallic": 0.8, "roughness": 0.3})
			_mi(cyl(0.03, 0.03, 0.012, 16), steel_w, Vector3.ZERO, Vector3(0.5, 0, 0), m)
			_mi(cyl(0.025, 0.025, 0.014, 16), Tex.color_mat(Color(0.96, 0.95, 0.9)), Vector3.ZERO, Vector3(0.5, 0, 0), m)
			_mi(box(Vector3(0.002, 0.003, 0.018)), Tex.color_mat(Color(0.1, 0.1, 0.1)), Vector3(0, 0.0045, -0.006), Vector3(0.5, 0, 0), m)
			_mi(box(Vector3(0.024, 0.004, 0.13)), Tex.mat("cloth", Color(0.45, 0.28, 0.15), false, 4.0), Vector3(0, -0.01, 0.0), Vector3(0.5, 0, 0), m)
		"helmet":
			var hs := SphereMesh.new()
			hs.radius = 0.07
			hs.height = 0.07
			hs.is_hemisphere = true
			hs.radial_segments = 12
			hs.rings = 5
			_mi(hs, Tex.mat("rust", Color.WHITE, false, 4.0, {"metallic": 0.4, "roughness": 0.6}), Vector3(0, -0.01, 0), Vector3.ZERO, m)
			_mi(box(Vector3(0.15, 0.008, 0.03)), metal, Vector3(0, -0.01, -0.06), Vector3.ZERO, m)
		"armor", "wood_armor":
			var am: Material = Tex.mat("planks", Color(0.75, 0.58, 0.4), false, 4.0) if id == "wood_armor" else Tex.mat("rust", Color.WHITE, false, 4.0, {"metallic": 0.4, "roughness": 0.6})
			for i in 3:
				_mi(box(Vector3(0.14, 0.035, 0.012)), am, Vector3(0, i * 0.038 - 0.02, 0), Vector3(-0.15, 0, 0), m)
			for x in [-0.045, 0.045]:
				_mi(box(Vector3(0.014, 0.12, 0.016)), Tex.color_mat(Color(0.3, 0.2, 0.12)), Vector3(x, 0.02, -0.004), Vector3(-0.15, 0, 0), m)
		"building_plan":
			var paper := Tex.color_mat(Color(0.2, 0.42, 0.72), {"roughness": 0.8})
			var ink := Tex.color_mat(Color(0.88, 0.93, 1.0), {"roughness": 0.8})
			_mi(box(Vector3(0.15, 0.004, 0.11)), paper, Vector3(0, 0, 0), Vector3(-0.35, 0, 0.05), m)
			for i in 3:
				_mi(box(Vector3(0.1 - i * 0.02, 0.0045, 0.004)), ink, Vector3(0, 0.0005 + (0.03 - i * 0.025) * sin(0.35), -0.03 + i * 0.025), Vector3(-0.35, 0, 0.05), m)
			_mi(box(Vector3(0.004, 0.0045, 0.06)), ink, Vector3(-0.04, 0.0005, 0), Vector3(-0.35, 0, 0.05), m)
			_mi(cyl(0.017, 0.017, 0.16, 12), paper, Vector3(0, 0.025, 0.06), rz, m)
			_mi(cyl(0.018, 0.018, 0.012, 12), Tex.color_mat(Color(0.75, 0.6, 0.35)), Vector3(0, 0.025, 0.06), rz, m)
		"door_wood":
			var dw := Tex.mat("planks", Color(0.62, 0.45, 0.3), false, 6.0)
			_mi(box(Vector3(0.1, 0.17, 0.012)), dw, Vector3.ZERO, Vector3(0, 0.3, 0), m)
			for y in [-0.05, 0.05]:
				_mi(box(Vector3(0.095, 0.012, 0.016)), Tex.color_mat(Color(0.38, 0.27, 0.18)), Vector3(0, y, 0), Vector3(0, 0.3, 0), m)
		"wall_spikes":
			# связка заострённых кольев на перекладине
			var bk := Tex.mat("bark", Color(0.62, 0.47, 0.32), false, 3.0)
			var sk := Tex.mat("bark", Color(0.85, 0.7, 0.5), false, 3.0)
			_mi(cyl(0.008, 0.008, 0.16, 6), bk, Vector3(0, -0.02, 0), rz, m)
			for i in 4:
				var x := -0.06 + i * 0.04
				_mi(cyl(0.001, 0.007, 0.16, 6), sk, Vector3(x, 0.03, 0.02), Vector3(-0.5, 0, 0), m)
		"lock":
			var lk_brass := Tex.color_mat(Color(0.85, 0.66, 0.3), {"metallic": 0.85, "roughness": 0.3})
			_mi(box(Vector3(0.06, 0.05, 0.026)), lk_brass, Vector3.ZERO, Vector3.ZERO, m)
			var sh := TorusMesh.new()
			sh.inner_radius = 0.016
			sh.outer_radius = 0.022
			sh.rings = 16
			sh.ring_segments = 6
			_mi(sh, metal, Vector3(0, 0.03, 0), Vector3(PI / 2.0, 0, 0), m)
			_mi(cyl(0.006, 0.006, 0.004, 8), Tex.color_mat(Color(0.1, 0.1, 0.1)), Vector3(0, -0.005, -0.014), r90, m)
		"quiver":
			m.scale = Vector3.ONE * 0.7
			m.rotation = Vector3(0.25, 0, -0.35)
			var qm := Tex.mat("cloth", Color(0.45, 0.3, 0.18), false, 4.0)
			_mi(cyl(0.045, 0.035, 0.32, 10), qm, Vector3(0, 0.1, 0), Vector3.ZERO, m)
			_mi(cyl(0.05, 0.05, 0.03, 10), Tex.color_mat(Color(0.3, 0.22, 0.15)), Vector3(0, 0.26, 0), Vector3.ZERO, m)
			var fe := Tex.color_mat(Color(0.82, 0.82, 0.8))
			var sh := Tex.mat("planks", Color(0.8, 0.62, 0.44), false, 2.5)
			for i in 4:
				var a4 := i * TAU / 4.0
				var ox := cos(a4) * 0.018
				var oz := sin(a4) * 0.018
				_mi(cyl(0.004, 0.004, 0.12, 4), sh, Vector3(ox, 0.31, oz), Vector3.ZERO, m)
				_mi(box(Vector3(0.002, 0.05, 0.022)), fe, Vector3(ox, 0.35, oz), Vector3(0, a4, 0), m)
		# --- 0.18: еда биомов, разделка, топливо, одежда из шкур ---
		"banana":
			# три банана на общем черешке, загнуты вверх
			var peel := Tex.color_mat(Color(0.95, 0.82, 0.25), {"roughness": 0.55})
			var tip := Tex.color_mat(Color(0.3, 0.22, 0.1))
			for i in 3:
				var o := float(i - 1)
				var bn := Node3D.new()
				bn.position = Vector3(o * 0.022, 0.0, 0.0)
				bn.rotation = Vector3(0.0, o * 0.25, o * 0.12)
				m.add_child(bn)
				for k in 4:
					var t := float(k) / 3.0
					_mi(cyl(0.013, 0.015, 0.05, 7), peel, Vector3(0, 0.012 + t * t * 0.05, -0.03 + t * 0.075), Vector3(-1.2 + t * 0.9, 0, 0), bn)
				_mi(sphere(0.007, 6, 4), tip, Vector3(0, 0.07, 0.07), Vector3.ZERO, bn)
			_mi(cyl(0.008, 0.012, 0.04, 6), Tex.color_mat(Color(0.4, 0.45, 0.2)), Vector3(0, 0.0, -0.06), r90, m)
		"cactus_fruit":
			var fr := Tex.color_mat(Color(0.8, 0.16, 0.36), {"roughness": 0.5})
			for fp in [Vector3(-0.022, 0, 0), Vector3(0.025, 0.002, 0.012)]:
				var f := _mi(sphere(0.026, 10, 6), fr, fp, Vector3(0.3, 0, 0.2), m)
				f.scale = Vector3(1.0, 1.0, 1.4)
				for k in 5:
					var a := k * 1.25
					_mi(sphere(0.003, 4, 3), Tex.color_mat(Color(0.95, 0.85, 0.6)), fp + Vector3(cos(a) * 0.024, sin(a) * 0.024, 0.0), Vector3.ZERO, m)
			_mi(cyl(0.012, 0.016, 0.01, 8), Tex.color_mat(Color(0.55, 0.12, 0.25)), Vector3(-0.022, 0, -0.037), r90, m)
		"pine_nuts":
			# кедровая шишка: чешуйки ярусами, рядом горсть орешков
			var sc := Tex.mat("bark", Color(0.55, 0.36, 0.2), false, 4.0)
			_mi(sphere(0.03, 10, 7), sc, Vector3(0, 0.01, 0), Vector3.ZERO, m).scale = Vector3(1, 1.4, 1)
			for k in 12:
				var a := k * 2.4
				var y := -0.025 + (k / 12.0) * 0.07
				_mi(box(Vector3(0.018, 0.006, 0.014)), sc, Vector3(cos(a) * 0.028, y, sin(a) * 0.028), Vector3(0.0, -a, 0.4), m)
			for k in 4:
				var a2 := k * 1.6
				_mi(sphere(0.007, 6, 4), Tex.color_mat(Color(0.93, 0.85, 0.66)), Vector3(0.05 + cos(a2) * 0.01, -0.03, sin(a2) * 0.012), Vector3.ZERO, m).scale = Vector3(0.8, 0.6, 1.3)
		"herbs":
			var lf := Tex.color_mat(Color(0.33, 0.6, 0.26), {"roughness": 0.8, "double": true})
			var fl := Tex.color_mat(Color(0.97, 0.96, 0.92))
			for k in 6:
				var a := k * TAU / 6.0
				_mi(box(Vector3(0.016, 0.11, 0.002)), lf, Vector3(cos(a) * 0.012, 0.05, sin(a) * 0.012), Vector3(sin(a) * 0.3, -a, cos(a) * 0.3), m)
				if k % 2 == 0:
					_mi(sphere(0.009, 6, 4), fl, Vector3(cos(a) * 0.03, 0.11, sin(a) * 0.03), Vector3.ZERO, m)
			_mi(cyl(0.008, 0.008, 0.012, 8), Tex.color_mat(Color(0.75, 0.62, 0.42)), Vector3(0, 0.0, 0), Vector3.ZERO, m)
		"fish_meat":
			# два куска филе: розовая мякоть с полосками, серебристая кожа снизу
			var fl2 := Tex.color_mat(Color(0.95, 0.52, 0.42), {"roughness": 0.45})
			var skin := Tex.color_mat(Color(0.7, 0.72, 0.75), {"roughness": 0.3, "metallic": 0.2})
			for i in 2:
				var o := Vector3(i * 0.02 - 0.01, i * 0.016, i * 0.012)
				_mi(box(Vector3(0.07, 0.016, 0.11)), fl2, o, Vector3(0, i * 0.35, 0), m)
				_mi(box(Vector3(0.07, 0.004, 0.11)), skin, o - Vector3(0, 0.009, 0), Vector3(0, i * 0.35, 0), m)
				for k in 4:
					_mi(box(Vector3(0.072, 0.0025, 0.004)), Tex.color_mat(Color(1.0, 0.82, 0.74)), o + Basis(Vector3.UP, i * 0.35) * Vector3(0, 0.009, -0.04 + k * 0.027), Vector3(0, i * 0.35, 0), m)
		"fat":
			# брусок жира, частично обёрнутый листом
			_mi(box(Vector3(0.08, 0.04, 0.06)), Tex.color_mat(Color(0.96, 0.93, 0.85), {"roughness": 0.4}), Vector3(0, 0.01, 0), Vector3(0, 0.2, 0), m)
			_mi(box(Vector3(0.082, 0.006, 0.062)), Tex.color_mat(Color(0.9, 0.62, 0.6)), Vector3(0, 0.017, 0), Vector3(0, 0.2, 0), m)
			_mi(box(Vector3(0.11, 0.004, 0.09)), Tex.color_mat(Color(0.3, 0.55, 0.22), {"double": true}), Vector3(0, -0.012, 0), Vector3(0, 0.2, 0), m)
		"resin":
			# янтарные комочки живицы на кусочке коры
			var am := Tex.color_mat(Color(0.97, 0.63, 0.12), {"roughness": 0.1, "metallic": 0.1, "emission": Color(0.4, 0.2, 0.02), "emission_energy": 0.25})
			_mi(box(Vector3(0.09, 0.014, 0.06)), Tex.mat("bark", Color(0.5, 0.36, 0.24), false, 4.0), Vector3(0, -0.01, 0), Vector3(0, 0.3, 0), m)
			for rp in [Vector3(0, 0.008, 0), Vector3(0.025, 0.006, 0.012), Vector3(-0.022, 0.005, -0.01), Vector3(0.006, 0.02, 0.004)]:
				_mi(sphere(0.014, 8, 5), am, rp, Vector3.ZERO, m).scale = Vector3(1.2, 0.8, 1.0)
		"turpentine", "lamp_oil":
			# склянка со скипидаром (стекло, пробка, бирка) или глиняный кувшин с маслом
			if id == "turpentine":
				var gl := StandardMaterial3D.new()
				gl.albedo_color = Color(0.92, 0.95, 0.75, 0.45)
				gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				gl.roughness = 0.08
				_mi(cyl(0.026, 0.028, 0.06, 12), Tex.color_mat(Color(0.95, 0.9, 0.55), {"roughness": 0.15}), Vector3(0, -0.005, 0), Vector3.ZERO, m)
				_mi(cyl(0.03, 0.032, 0.085, 12), gl, Vector3(0, 0.005, 0), Vector3.ZERO, m)
				_mi(cyl(0.011, 0.016, 0.03, 10), gl, Vector3(0, 0.06, 0), Vector3.ZERO, m)
				_mi(cyl(0.01, 0.01, 0.022, 8), Tex.mat("planks", Color(0.75, 0.55, 0.35), false, 4.0), Vector3(0, 0.08, 0), Vector3.ZERO, m)
				_mi(box(Vector3(0.025, 0.03, 0.002)), Tex.color_mat(Color(0.9, 0.85, 0.7)), Vector3(0.03, 0.02, 0.012), Vector3(0, 0.5, 0.2), m)
			else:
				var clay := Tex.color_mat(Color(0.62, 0.36, 0.22), {"roughness": 0.85})
				_mi(sphere(0.042, 12, 8), clay, Vector3(0, 0.0, 0), Vector3.ZERO, m).scale = Vector3(1, 1.1, 1)
				_mi(cyl(0.015, 0.022, 0.035, 10), clay, Vector3(0, 0.05, 0), Vector3.ZERO, m)
				_mi(cyl(0.014, 0.014, 0.018, 8), Tex.mat("planks", Color(0.7, 0.5, 0.32), false, 4.0), Vector3(0, 0.074, 0), Vector3.ZERO, m)
				_mi(cyl(0.005, 0.005, 0.05, 6), clay, Vector3(0.04, 0.02, 0), Vector3(0, 0, 0.5), m)
				_mi(sphere(0.006, 6, 4), Tex.color_mat(Color(0.95, 0.72, 0.2), {"roughness": 0.1}), Vector3(-0.012, 0.04, 0.038), Vector3.ZERO, m).scale = Vector3(1, 2.2, 1)
		"hide_hood", "hide_pants":
			var hm2 := Tex.mat("leather", Color.WHITE, false, 4.0, {"roughness": 0.8})
			var fur := Tex.color_mat(Color(0.62, 0.5, 0.36), {"roughness": 1.0})
			for i in 2:
				_mi(box(Vector3(0.12, 0.022, 0.09)), hm2, Vector3(0, i * 0.022, -i * 0.004), Vector3(0, i * 0.1, 0), m)
			# меховая опушка
			for k in 6:
				_mi(sphere(0.014, 6, 4), fur, Vector3(-0.05 + k * 0.02, 0.046, -0.045), Vector3.ZERO, m)
		"hide_vest":
			for i in 2:
				_mi(box(Vector3(0.12, 0.022, 0.09)), Tex.mat("leather", Color(1.0, 1.0, 1.0), false, 4.0, {"roughness": 0.8}), Vector3(0, i * 0.022, -i * 0.004), Vector3(0, i * 0.1, 0), m)
			_mi(box(Vector3(0.12, 0.02, 0.025)), Tex.color_mat(Color(0.75, 0.68, 0.58), {"roughness": 1.0}), Vector3(0, 0.045, -0.04), Vector3.ZERO, m)
		"burlap_hood", "burlap_shirt", "burlap_pants":
			for i in 2:
				_mi(box(Vector3(0.12, 0.022, 0.09)), canvas, Vector3(0, i * 0.022, -i * 0.004), Vector3(0, i * 0.1, 0), m)
			_mi(box(Vector3(0.12, 0.008, 0.01)), Tex.color_mat(Color(0.5, 0.38, 0.25)), Vector3(0, 0.034, -0.045), Vector3.ZERO, m)
		"keycard_green", "keycard_blue", "keycard_red":
			# ключ-карта: тонкий пластик цвета уровня, белая полоса с названием, золотой чип, магнитная полоса, отверстие
			var cc: Color = {"keycard_green": Color(0.22, 0.68, 0.3), "keycard_blue": Color(0.22, 0.42, 0.9), "keycard_red": Color(0.85, 0.2, 0.17)}[id]
			var card := Node3D.new()
			card.position = Vector3(0.0, 0.03, -0.01)
			card.rotation = Vector3(-0.35, 0.0, 0.0)
			m.add_child(card)
			var plastic := Tex.color_mat(cc, {"roughness": 0.35})
			_mi(box(Vector3(0.086, 0.054, 0.0025)), plastic, Vector3.ZERO, Vector3.ZERO, card)
			_mi(box(Vector3(0.086, 0.011, 0.0028)), Tex.color_mat(Color(0.95, 0.95, 0.93)), Vector3(0, 0.012, 0), Vector3.ZERO, card)
			_mi(box(Vector3(0.05, 0.003, 0.003)), Tex.color_mat(Color(0.2, 0.2, 0.22)), Vector3(-0.01, 0.012, 0), Vector3.ZERO, card)
			_mi(box(Vector3(0.014, 0.011, 0.003)), Tex.color_mat(Color(0.95, 0.75, 0.3), {"metallic": 0.85, "roughness": 0.3}), Vector3(-0.026, -0.008, 0), Vector3.ZERO, card)
			_mi(box(Vector3(0.086, 0.01, 0.0028)), Tex.color_mat(Color(0.06, 0.06, 0.07)), Vector3(0, -0.006, -0.0002), Vector3.ZERO, card)
			_mi(cyl(0.004, 0.004, 0.003, 10), Tex.color_mat(Color(0.05, 0.05, 0.05)), Vector3(0.033, 0.017, 0), Vector3(PI / 2.0, 0, 0), card)
			_mi(box(Vector3(0.02, 0.006, 0.003)), Tex.color_mat(cc.lightened(0.4)), Vector3(0.022, -0.019, 0), Vector3.ZERO, card)
		"att_silencer", "att_laser", "att_flashlight", "att_holo", "att_extmag":
			var an := attachment(id)
			an.scale = Vector3.ONE * 1.6
			an.position = Vector3(0, 0.02 if id == "att_holo" else 0.06, 0.02)
			an.rotation = Vector3(0.25, 0.5, 0)
			m.add_child(an)
		_:
			if it.has("deploy"):
				var dm := Deploy.model(String(it["deploy"]))
				# светильник — вещь небольшая, в руке почти в натуральную величину; печь и верстак — уменьшенные
				dm.scale = Vector3.ONE * (0.6 if id == "wall_lamp" else 0.16)
				dm.position = Vector3(0, 0.08, -0.06) if id == "wall_lamp" else Vector3(0, -0.03, 0)
				m.add_child(dm)
			else:
				_mi(box(Vector3(0.08, 0.06, 0.08)), Tex.color_mat(Color(0.7, 0.62, 0.5)), Vector3.ZERO, Vector3(0.3, 0.4, 0), m)
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g

## Ящики/бочки/сумки. Возвращает Node3D (основание в y=0)
## Контейнеры с лутом. Ценность растёт: бочка < ящик < сундук < военный ящик — и выглядят они по-разному,
## чтобы ценный сундук было видно издалека. Детали каждого сливаются в один меш (Models.merge).
## variant — вид бочки: 0 — деревянная, 1 — ржавая железная
static func crate(kind: String, variant: int = 0) -> Node3D:
	var g := Node3D.new()
	var parts: Array = []
	var iron := Tex.color_mat(Color(0.19, 0.19, 0.2), {"metallic": 0.6, "roughness": 0.45})
	var bx := func(size: Vector3, pos: Vector3, m: Material, rot: Vector3) -> void:
		parts.append([box(size), Transform3D(Basis.from_euler(rot), pos), m])
	var cy := func(rt: float, rb: float, h: float, pos: Vector3, m: Material, rot: Vector3, seg: int) -> void:
		parts.append([cyl(rt, rb, h, seg), Transform3D(Basis.from_euler(rot), pos), m])
	match kind:
		"barrel":
			if variant == 0:
				# деревянная бочка: пузатые клёпки (каждая — две доски с изломом посередине), железные обручи
				var st1 := Tex.mat("planks", Color(0.95, 0.74, 0.5), true, 1.4)
				var st2 := Tex.mat("planks", Color(0.82, 0.62, 0.42), true, 1.4)
				var hoop := Tex.mat("rust", Color(0.55, 0.45, 0.4), true, 1.0, {"metallic": 0.4, "roughness": 0.6})
				var n := 14
				var r0 := 0.3
				var r1 := 0.36
				var hh := 0.475
				var ln := sqrt((r1 - r0) * (r1 - r0) + hh * hh)
				var a := atan2(r1 - r0, hh)
				var w := TAU * r1 / float(n) + 0.01
				for i in n:
					var th := TAU * float(i) / float(n)
					var m: Material = st1 if i % 2 == 0 else st2
					var rad := Vector3(sin(th), 0, cos(th)) * ((r0 + r1) * 0.5)
					parts.append([box(Vector3(w, ln, 0.05)), Transform3D(Basis(Vector3.UP, th) * Basis(Vector3.RIGHT, a), rad + Vector3(0, hh * 0.5, 0)), m])
					parts.append([box(Vector3(w, ln, 0.05)), Transform3D(Basis(Vector3.UP, th) * Basis(Vector3.RIGHT, -a), rad + Vector3(0, hh * 1.5, 0)), m])
				for y in [0.09, 0.86]:
					cy.call(0.322, 0.322, 0.05, Vector3(0, y, 0), hoop, Vector3.ZERO, 16)
				for y in [0.33, 0.62]:
					cy.call(0.357, 0.357, 0.05, Vector3(0, y, 0), hoop, Vector3.ZERO, 16)
				cy.call(0.29, 0.29, 0.03, Vector3(0, 0.915, 0), Tex.mat("planks", Color(0.6, 0.45, 0.3), true, 1.4), Vector3.ZERO, 16)
				cy.call(0.29, 0.29, 0.03, Vector3(0, 0.03, 0), Tex.mat("planks", Color(0.6, 0.45, 0.3), true, 1.4), Vector3.ZERO, 16)
			else:
				# ржавая железная бочка: облезлая краска, рёбра жёсткости, закраина и пробка
				var paint := Tex.mat("rust", Color(0.95, 0.62, 0.5), true, 1.0, {"metallic": 0.3, "roughness": 0.7})
				var rim := Tex.mat("rust", Color(0.6, 0.5, 0.45), true, 1.0, {"metallic": 0.4, "roughness": 0.6})
				cy.call(0.34, 0.34, 0.9, Vector3(0, 0.475, 0), paint, Vector3.ZERO, 16)
				for y in [0.04, 0.33, 0.62, 0.91]:
					cy.call(0.352, 0.352, 0.045, Vector3(0, y, 0), rim, Vector3.ZERO, 16)
				cy.call(0.05, 0.05, 0.03, Vector3(0.18, 0.935, 0.05), iron, Vector3.ZERO, 8)
		"military":
			# военный ящик: оливковый, на полозьях, рёбра, защёлки, ручки, жёлтая полоса (на текстуре)
			var olive := Tex.color_mat(Color(0.2, 0.25, 0.13), {"roughness": 0.75})
			var steel := Tex.color_mat(Color(0.55, 0.57, 0.6), {"metallic": 0.7, "roughness": 0.35})
			parts.append([box(Vector3(1.2, 0.5, 0.6)), Transform3D(Basis.IDENTITY, Vector3(0, 0.29, 0)), Tex.mat("military", Color.WHITE, false, 1.0)])
			bx.call(Vector3(1.23, 0.09, 0.63), Vector3(0, 0.575, 0), olive, Vector3.ZERO)
			bx.call(Vector3(1.22, 0.035, 0.62), Vector3(0, 0.505, 0), Tex.color_mat(Color(0.1, 0.12, 0.07)), Vector3.ZERO)
			for x in [-0.53, 0.53]:
				bx.call(Vector3(0.07, 0.5, 0.63), Vector3(x, 0.29, 0), olive, Vector3.ZERO)
			for z in [-0.2, 0.2]:
				bx.call(Vector3(1.12, 0.05, 0.09), Vector3(0, 0.025, z), Tex.color_mat(Color(0.12, 0.12, 0.1)), Vector3.ZERO)
			for x in [-0.3, 0.3]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.08, 0.13, 0.025), Vector3(x, 0.5, sz * 0.318), steel, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				bx.call(Vector3(0.03, 0.05, 0.24), Vector3(sx * 0.63, 0.38, 0), steel, Vector3.ZERO)
				bx.call(Vector3(0.03, 0.12, 0.03), Vector3(sx * 0.62, 0.38, 0.1), steel, Vector3.ZERO)
				bx.call(Vector3(0.03, 0.12, 0.03), Vector3(sx * 0.62, 0.38, -0.1), steel, Vector3.ZERO)
		"chest":
			# сундук: тёмное дерево, полукруглая крышка, железные полосы и уголки, золотой замок
			var wood := Tex.mat("planks", Color(0.78, 0.5, 0.32), true, 1.3)
			var gold := Tex.color_mat(Color(0.95, 0.72, 0.25), {"metallic": 0.85, "roughness": 0.3})
			bx.call(Vector3(1.0, 0.48, 0.62), Vector3(0, 0.24, 0), wood, Vector3.ZERO)
			cy.call(0.31, 0.31, 1.0, Vector3(0, 0.48, 0), wood, Vector3(0, 0, PI / 2.0), 18)
			bx.call(Vector3(1.03, 0.05, 0.65), Vector3(0, 0.47, 0), iron, Vector3.ZERO)
			bx.call(Vector3(1.03, 0.05, 0.65), Vector3(0, 0.025, 0), iron, Vector3.ZERO)
			for x in [-0.4, 0.0, 0.4]:
				if x != 0.0:
					bx.call(Vector3(0.07, 0.48, 0.645), Vector3(x, 0.24, 0), iron, Vector3.ZERO)
				cy.call(0.322, 0.322, 0.07, Vector3(x, 0.48, 0), iron, Vector3(0, 0, PI / 2.0), 18)
			for sx in [-1.0, 1.0]:
				cy.call(0.318, 0.318, 0.02, Vector3(sx * 0.505, 0.48, 0), iron, Vector3(0, 0, PI / 2.0), 18)
				bx.call(Vector3(0.03, 0.05, 0.2), Vector3(sx * 0.53, 0.3, 0), iron, Vector3.ZERO)
			bx.call(Vector3(0.15, 0.18, 0.03), Vector3(0, 0.43, 0.322), gold, Vector3.ZERO)
			bx.call(Vector3(0.025, 0.05, 0.01), Vector3(0, 0.41, 0.338), Tex.color_mat(Color(0.05, 0.04, 0.03)), Vector3.ZERO)
		"case_green", "case_blue", "case_red":
			# кейс с ключ-картой: алюминиевый чемоданчик, полоса цвета карты, замки и ручка
			var cc: Color = {"case_green": Color(0.25, 0.75, 0.35), "case_blue": Color(0.28, 0.48, 0.95), "case_red": Color(0.9, 0.22, 0.18)}[kind]
			var alu := Tex.mat("metal", Color(0.86, 0.87, 0.9), true, 1.2, {"metallic": 0.7, "roughness": 0.3})
			var rim := Tex.color_mat(Color(0.3, 0.31, 0.33), {"metallic": 0.6, "roughness": 0.4})
			var band := Tex.color_mat(cc, {"roughness": 0.4, "emission": cc, "emission_energy": 0.25})
			bx.call(Vector3(0.72, 0.1, 0.5), Vector3(0, 0.07, 0), alu, Vector3.ZERO)
			bx.call(Vector3(0.72, 0.1, 0.5), Vector3(0, 0.185, 0), alu, Vector3.ZERO)
			bx.call(Vector3(0.735, 0.022, 0.515), Vector3(0, 0.128, 0), rim, Vector3.ZERO)
			bx.call(Vector3(0.735, 0.02, 0.515), Vector3(0, 0.02, 0), rim, Vector3.ZERO)
			for x in [-0.2, 0.0, 0.2]:
				bx.call(Vector3(0.03, 0.008, 0.5), Vector3(x, 0.239, 0), rim, Vector3.ZERO)
			bx.call(Vector3(0.72, 0.03, 0.505), Vector3(0, 0.185, 0), band, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				bx.call(Vector3(0.05, 0.045, 0.02), Vector3(sx * 0.2, 0.13, 0.26), rim, Vector3.ZERO)
				bx.call(Vector3(0.02, 0.05, 0.03), Vector3(sx * 0.07, 0.13, 0.265), rim, Vector3.ZERO)
			bx.call(Vector3(0.12, 0.022, 0.03), Vector3(0, 0.175, 0.29), Tex.color_mat(Color(0.08, 0.08, 0.09)), Vector3.ZERO)
		"elite":
			# запертый ящик: чёрный, красные полосы, стальные уголки, кодовый замок с огоньком
			var blk := Tex.mat("metal", Color(0.16, 0.16, 0.17), true, 1.0, {"metallic": 0.45, "roughness": 0.55})
			var red := Tex.color_mat(Color(0.8, 0.1, 0.08), {"roughness": 0.5})
			var stl := Tex.color_mat(Color(0.6, 0.62, 0.65), {"metallic": 0.75, "roughness": 0.3})
			bx.call(Vector3(1.1, 0.56, 0.66), Vector3(0, 0.3, 0), blk, Vector3.ZERO)
			bx.call(Vector3(1.13, 0.08, 0.69), Vector3(0, 0.6, 0), blk, Vector3.ZERO)
			bx.call(Vector3(1.12, 0.03, 0.68), Vector3(0, 0.54, 0), Tex.color_mat(Color(0.05, 0.05, 0.05)), Vector3.ZERO)
			for x in [-0.3, 0.3]:
				bx.call(Vector3(0.09, 0.561, 0.665), Vector3(x, 0.3, 0), red, Vector3.ZERO)
				bx.call(Vector3(0.09, 0.081, 0.695), Vector3(x, 0.6, 0), red, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.07, 0.66, 0.07), Vector3(sx * 0.53, 0.33, sz * 0.31), stl, Vector3.ZERO)
				bx.call(Vector3(0.03, 0.05, 0.26), Vector3(sx * 0.57, 0.4, 0), stl, Vector3.ZERO)
			for z in [-0.22, 0.22]:
				bx.call(Vector3(1.0, 0.05, 0.08), Vector3(0, 0.025, z), Tex.color_mat(Color(0.08, 0.08, 0.08)), Vector3.ZERO)
			bx.call(Vector3(0.18, 0.14, 0.03), Vector3(0, 0.42, 0.34), stl, Vector3.ZERO)
			bx.call(Vector3(0.12, 0.06, 0.012), Vector3(0, 0.44, 0.357), Tex.color_mat(Color(0.05, 0.05, 0.06)), Vector3.ZERO)
			bx.call(Vector3(0.025, 0.025, 0.012), Vector3(0.05, 0.38, 0.357), Tex.color_mat(Color(1.0, 0.15, 0.1), {"emission": Color(1.0, 0.1, 0.05), "emission_energy": 2.0}), Vector3.ZERO)
		"airdrop":
			# сброшенный груз: синий армейский ящик с белыми полосами, рёбра жёсткости, маячок и дымовая шашка
			var blue := Tex.mat("metal", Color(0.22, 0.34, 0.55), true, 1.0, {"metallic": 0.35, "roughness": 0.55})
			var wht := Tex.color_mat(Color(0.92, 0.92, 0.88), {"roughness": 0.6})
			var rib := Tex.color_mat(Color(0.15, 0.2, 0.3), {"metallic": 0.5, "roughness": 0.45})
			bx.call(Vector3(1.3, 0.82, 0.9), Vector3(0, 0.45, 0), blue, Vector3.ZERO)
			bx.call(Vector3(1.34, 0.06, 0.94), Vector3(0, 0.88, 0), rib, Vector3.ZERO)
			bx.call(Vector3(1.34, 0.06, 0.94), Vector3(0, 0.06, 0), rib, Vector3.ZERO)
			for x in [-0.42, 0.42]:
				bx.call(Vector3(0.12, 0.83, 0.91), Vector3(x, 0.45, 0), wht, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.07, 0.9, 0.07), Vector3(sx * 0.64, 0.45, sz * 0.44), rib, Vector3.ZERO)
			bx.call(Vector3(0.3, 0.2, 0.02), Vector3(0, 0.55, 0.46), wht, Vector3.ZERO)
			cy.call(0.07, 0.07, 0.12, Vector3(0.45, 0.97, 0.25), rib, Vector3.ZERO, 8)
			cy.call(0.05, 0.06, 0.1, Vector3(0.45, 1.08, 0.25), Tex.color_mat(Color(1.0, 0.45, 0.1), {"emission": Color(1.0, 0.4, 0.05), "emission_energy": 3.0}), Vector3.ZERO, 8)
			cy.call(0.06, 0.06, 0.22, Vector3(-0.4, 1.02, -0.2), Tex.color_mat(Color(0.75, 0.15, 0.1)), Vector3.ZERO, 8)
		"coconuts":
			# кокосы, упавшие с пальмы: волокнистая скорлупа с тремя «глазками»
			var husk := Tex.mat("bark", Color(0.52, 0.36, 0.2), false, 2.0)
			var eye := Tex.color_mat(Color(0.15, 0.08, 0.04))
			for cp in [Vector3(0, 0.13, 0), Vector3(0.26, 0.12, 0.08), Vector3(-0.12, 0.12, 0.24), Vector3(0.1, 0.33, 0.1)]:
				parts.append([sphere(0.14, 10, 7), Transform3D(Basis.from_euler(Vector3(cp.x * 3.0, cp.z * 5.0, 0.3)).scaled(Vector3(1.0, 1.12, 1.0)), cp), husk])
				for k in 3:
					var a := k * TAU / 3.0
					parts.append([sphere(0.02, 5, 3), Transform3D(Basis.IDENTITY, cp + Vector3(cos(a) * 0.035, 0.14, sin(a) * 0.035)), eye])
		"bag":
			var b := _mi(sphere(0.3, 8, 6), Tex.mat("canvas", Color(0.7, 0.6, 0.4), false, 1.0), Vector3(0, 0.2, 0), Vector3.ZERO, g)
			b.scale = Vector3(1, 0.7, 1)
			_mi(cyl(0.06, 0.1, 0.15, 6), Tex.mat("canvas", Color(0.7, 0.6, 0.4), false, 1.0), Vector3(0, 0.42, 0), Vector3.ZERO, g)
		_:
			# ящик: светлые доски, тёмные рёбра по углам, обвязка сверху и снизу, диагональные распорки
			var body := Tex.mat("planks", Color(1.0, 0.85, 0.62), true, 1.6)
			var batten := Tex.mat("planks", Color(0.6, 0.43, 0.28), true, 1.6)
			bx.call(Vector3(0.96, 0.68, 0.66), Vector3(0, 0.36, 0), body, Vector3.ZERO)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.08, 0.72, 0.08), Vector3(sx * 0.46, 0.36, sz * 0.31), batten, Vector3.ZERO)
			for y in [0.04, 0.68]:
				for sz in [-1.0, 1.0]:
					bx.call(Vector3(0.96, 0.07, 0.04), Vector3(0, y, sz * 0.34), batten, Vector3.ZERO)
				for sx in [-1.0, 1.0]:
					bx.call(Vector3(0.04, 0.07, 0.7), Vector3(sx * 0.49, y, 0), batten, Vector3.ZERO)
			var da := atan2(0.56, 0.84)
			for sz in [-1.0, 1.0]:
				bx.call(Vector3(1.0, 0.07, 0.03), Vector3(0, 0.36, sz * 0.345), batten, Vector3(0, 0, da * sz))
			for sx in [-1.0, 1.0]:
				bx.call(Vector3(0.03, 0.07, 0.76), Vector3(sx * 0.495, 0.36, 0), batten, Vector3(PI / 4.0 * sx, 0, 0))
	if not parts.is_empty():
		var mi := MeshInstance3D.new()
		mi.mesh = merge(parts)
		g.add_child(mi)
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
			st.append_from(mesh, int(p[4]) if p.size() > 4 else 0, p[1])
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
