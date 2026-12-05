class_name Terrain
extends RefCounted
## Карта высот острова, меш, коллизия, вода, изображение карты

const WORLD_SIZE := 1100.0
const GRID := 256
const CELL := WORLD_SIZE / GRID
const ISLAND_RADIUS := 430.0
const N := GRID + 1

var seed_v: int
var h := PackedFloat32Array()
var noise := FastNoiseLite.new()
var noise2 := FastNoiseLite.new()
var forest_noise := FastNoiseLite.new()

func _init(s: int) -> void:
	seed_v = s
	noise.seed = s
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise2.seed = s * 7 + 13
	noise2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise2.frequency = 1.0
	noise2.fractal_type = FastNoiseLite.FRACTAL_NONE
	forest_noise.seed = s + 99
	forest_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	forest_noise.frequency = 0.008
	h.resize(N * N)
	generate()

func _fbm(n: FastNoiseLite, x: float, y: float, oct: int) -> float:
	var a := 0.5
	var f := 1.0
	var s := 0.0
	var norm := 0.0
	for i in oct:
		s += n.get_noise_2d(x * f, y * f) * a
		norm += a
		a *= 0.5
		f *= 2.0
	return s / norm

static func smoothstep_f(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func base_height(x: float, z: float) -> float:
	var d := sqrt(x * x + z * z) / ISLAND_RADIUS
	var coast := _fbm(noise, x * 0.004, z * 0.004, 4) * 0.22 + noise2.get_noise_2d(x * 0.012, z * 0.012) * 0.05
	var land := 1.0 - smoothstep_f(0.62, 1.02, d + coast)
	var hills := pow(_fbm(noise, x * 0.0055 + 40.0, z * 0.0055 - 17.0, 5) * 0.5 + 0.5, 1.7) * 34.0
	var pk := maxf(0.0, 1.0 - Vector2(x - 60.0, z + 40.0).length() / 260.0)
	var peak := pk * pk * 26.0
	var detail := _fbm(noise2, x * 0.03, z * 0.03, 3) * 1.4
	var hh := lerpf(-14.0, 2.2 + hills * land + peak + detail, land)
	if land > 0.05 and land < 0.6:
		hh = lerpf(hh, minf(hh, 1.6 + (land - 0.05) * 8.0), 0.5)
	return hh

func generate() -> void:
	for j in N:
		for i in N:
			var x := -WORLD_SIZE / 2.0 + i * CELL
			var z := -WORLD_SIZE / 2.0 + j * CELL
			h[j * N + i] = base_height(x, z)

func flatten(cx: float, cz: float, radius: float, target: float, blend: float = 14.0) -> void:
	var r2 := radius + blend
	var i0 := maxi(0, floori((cx - r2 + WORLD_SIZE / 2.0) / CELL))
	var i1 := mini(GRID, ceili((cx + r2 + WORLD_SIZE / 2.0) / CELL))
	var j0 := maxi(0, floori((cz - r2 + WORLD_SIZE / 2.0) / CELL))
	var j1 := mini(GRID, ceili((cz + r2 + WORLD_SIZE / 2.0) / CELL))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var x := -WORLD_SIZE / 2.0 + i * CELL
			var z := -WORLD_SIZE / 2.0 + j * CELL
			var d := Vector2(x - cx, z - cz).length()
			var w := 1.0 - smoothstep_f(radius, r2, d)
			var k := j * N + i
			h[k] = lerpf(h[k], target, w)

## Высота, точно совпадающая с треугольниками меша
func height(x: float, z: float) -> float:
	var gx := (x + WORLD_SIZE / 2.0) / CELL
	var gz := (z + WORLD_SIZE / 2.0) / CELL
	if gx < 0.0 or gz < 0.0 or gx >= GRID or gz >= GRID:
		return -14.0
	var i := floori(gx)
	var j := floori(gz)
	var fx := gx - i
	var fz := gz - j
	var ha := h[j * N + i]
	var hb := h[j * N + i + 1]
	var hc := h[(j + 1) * N + i]
	var hd := h[(j + 1) * N + i + 1]
	if fx + fz <= 1.0:
		return ha + (hb - ha) * fx + (hc - ha) * fz
	return hd + (hc - hd) * (1.0 - fx) + (hb - hd) * (1.0 - fz)

func normal(x: float, z: float) -> Vector3:
	var e := 1.0
	var hx := height(x + e, z) - height(x - e, z)
	var hz := height(x, z + e) - height(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()

func slope(x: float, z: float) -> float:
	return 1.0 - normal(x, z).y

func forest(x: float, z: float) -> float:
	return forest_noise.get_noise_2d(x, z) * 0.5 + 0.5

func color_at(x: float, z: float, hh: float, sl: float) -> Color:
	var v := noise2.get_noise_2d(x * 0.02, z * 0.02) * 0.5 + 0.5
	var c: Color
	if hh < -1.0:
		c = Color(0.55, 0.5, 0.36).lerp(Color(0.3, 0.32, 0.28), clampf(-hh / 12.0, 0.0, 1.0))
	elif hh < 2.0:
		c = Color(0.76, 0.68, 0.48) * (0.92 + v * 0.1)
	elif hh < 2.8:
		c = Color(0.76, 0.68, 0.48).lerp(Color(0.42, 0.58, 0.24), (hh - 2.0) / 0.8)
	else:
		c = Color(0.36 + v * 0.1, 0.55 + v * 0.06, 0.2)
		c = c.lerp(Color(0.22, 0.4, 0.15), forest(x, z) * 0.6)
		if hh > 26.0:
			c = c.lerp(Color(0.5, 0.5, 0.45), clampf((hh - 26.0) / 10.0, 0.0, 1.0))
	if sl > 0.22 and hh > 1.0:
		c = c.lerp(Color(0.45, 0.43, 0.4), clampf((sl - 0.22) * 4.0, 0.0, 1.0))
	c.a = 1.0
	return c

func _grid_normal(i: int, j: int) -> Vector3:
	var il := maxi(0, i - 1)
	var ir := mini(GRID, i + 1)
	var jd := maxi(0, j - 1)
	var ju := mini(GRID, j + 1)
	var dhdx := (h[j * N + ir] - h[j * N + il]) / (CELL * float(ir - il))
	var dhdz := (h[ju * N + i] - h[jd * N + i]) / (CELL * float(ju - jd))
	return Vector3(-dhdx, 1.0, -dhdz).normalized()

## Возвращает MeshInstance3D рельефа и StaticBody3D коллизии
func build(parent: Node3D) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(N * N)
	norms.resize(N * N)
	cols.resize(N * N)
	for j in N:
		for i in N:
			var k := j * N + i
			var x := -WORLD_SIZE / 2.0 + i * CELL
			var z := -WORLD_SIZE / 2.0 + j * CELL
			verts[k] = Vector3(x, h[k], z)
			var nn := _grid_normal(i, j)
			norms[k] = nn
			cols[k] = color_at(x, z, h[k], 1.0 - nn.y)
	var idx := PackedInt32Array()
	idx.resize(GRID * GRID * 6)
	var faces := PackedVector3Array()
	faces.resize(GRID * GRID * 6)
	var p := 0
	for j in GRID:
		for i in GRID:
			var a := j * N + i
			var b := a + 1
			var c := a + N
			var d := c + 1
			idx[p] = a; idx[p + 1] = b; idx[p + 2] = c
			idx[p + 3] = b; idx[p + 4] = d; idx[p + 5] = c
			faces[p] = verts[a]; faces[p + 1] = verts[b]; faces[p + 2] = verts[c]
			faces[p + 3] = verts[b]; faces[p + 4] = verts[d]; faces[p + 5] = verts[c]
			p += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("tex_grass", Tex.get_tex("grass")["albedo"])
	mat.set_shader_parameter("tex_sand", Tex.get_tex("sand")["albedo"])
	mat.set_shader_parameter("tex_rock", Tex.get_tex("rock")["albedo"])
	mat.set_shader_parameter("nrm_rock", Tex.get_tex("rock")["normal"])
	mat.set_shader_parameter("nrm_grass", Tex.get_tex("grass")["normal"])
	mat.set_shader_parameter("nrm_sand", Tex.get_tex("sand")["normal"])
	mat.set_shader_parameter("mean_grass", Tex.mean_linear("grass"))
	mat.set_shader_parameter("mean_sand", Tex.mean_linear("sand"))
	mat.set_shader_parameter("mean_rock", Tex.mean_linear("rock"))
	# процедурные текстуры грубее — их детали слабее
	mat.set_shader_parameter("detail_k", 0.6 if Tex.get_tex("grass").has("file") else 0.4)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = "Terrain"
	parent.add_child(mi)

	var body := StaticBody3D.new()
	body.set_meta("terrain", true)
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)

func build_water(parent: Node3D) -> ShaderMaterial:
	var plane := PlaneMesh.new()
	plane.size = Vector2(6000, 6000)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	for nm in ["wave_a", "wave_b"]:
		var nt := NoiseTexture2D.new()
		nt.width = 256
		nt.height = 256
		nt.seamless = true
		nt.as_normal_map = true
		nt.bump_strength = 6.0
		var fn := FastNoiseLite.new()
		fn.seed = seed_v + (1 if nm == "wave_a" else 2)
		fn.frequency = 0.02 if nm == "wave_a" else 0.012
		fn.fractal_octaves = 3
		nt.noise = fn
		mat.set_shader_parameter(nm, nt)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Water"
	parent.add_child(mi)
	return mat

## Изображение карты для миникарты/большой карты
func build_map_image(size: int = 512) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var wx := -WORLD_SIZE / 2.0 + (float(x) / size) * WORLD_SIZE
			var wz := -WORLD_SIZE / 2.0 + (float(y) / size) * WORLD_SIZE
			var hh := height(wx, wz)
			var c: Color
			if hh < 0.0:
				var t := clampf(-hh / 14.0, 0.0, 1.0)
				c = Color(lerpf(70, 20, t) / 255.0, lerpf(160, 70, t) / 255.0, lerpf(190, 120, t) / 255.0)
			else:
				var c2 := color_at(wx, wz, hh, slope(wx, wz))
				var shade := 0.8 + clampf(hh / 40.0, 0.0, 0.4)
				c = Color(minf(1.0, c2.r * shade), minf(1.0, c2.g * shade), minf(1.0, c2.b * shade))
			img.set_pixel(x, y, c)
	return img
