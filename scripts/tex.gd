@tool
class_name Tex
extends RefCounted
## Текстуры и материалы: файлы из assets/textures (если есть), иначе процедурные — генерируются в коде

static var _tex := {}
static var _mats := {}

static func _noise(size: int, freq: float, seed_v: int, octaves: int = 4) -> PackedFloat32Array:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	var img := n.get_seamless_image(size, size, false, false, 0.1, true)
	img.convert(Image.FORMAT_L8)
	var data := img.get_data()
	var out := PackedFloat32Array()
	out.resize(size * size)
	for i in size * size:
		out[i] = data[i] / 255.0
	return out

static func _paint(size: int, freq: float, seed_v: int, kind: String) -> Image:
	var nz := _noise(size, freq, seed_v)
	var bytes := PackedByteArray()
	bytes.resize(size * size * 4)
	for y in size:
		for x in size:
			var i := y * size + x
			var h := fposmod(sin(float(x) * 12.9898 + float(y) * 78.233 + float(seed_v)) * 43758.5453, 1.0)
			var c := _px(kind, x, y, nz[i], h)
			bytes[i * 4] = clampi(int(c.r * 255.0), 0, 255)
			bytes[i * 4 + 1] = clampi(int(c.g * 255.0), 0, 255)
			bytes[i * 4 + 2] = clampi(int(c.b * 255.0), 0, 255)
			bytes[i * 4 + 3] = clampi(int(c.a * 255.0), 0, 255)
	return Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes)

## Цвет пикселя для текстуры kind; n — шум 0..1, h — хеш 0..1
static func _px(kind: String, x: int, y: int, n: float, h: float) -> Color:
	var c := Color.WHITE
	match kind:
		"grass":
			c = Color(0.36, 0.55, 0.2).lerp(Color(0.24, 0.42, 0.14), n).lerp(Color(0.5, 0.65, 0.3), h * 0.25)
		"sand":
			c = Color(0.86, 0.78, 0.56).lerp(Color(0.74, 0.65, 0.45), n * 0.8).lerp(Color(1, 0.95, 0.85), h * 0.15)
		"rock":
			c = Color(0.52, 0.5, 0.47).lerp(Color(0.32, 0.31, 0.29), n)
			if fposmod(n * 9.0, 1.0) < 0.06:
				c = c.darkened(0.3)
			c = c.lerp(Color(0.6, 0.6, 0.58), h * 0.12)
		"bark":
			var stripe := 0.5 + 0.5 * sin(float(x) * 0.6 + n * 6.0)
			c = Color(0.36, 0.26, 0.17).lerp(Color(0.2, 0.14, 0.09), stripe * 0.7)
			if y % 11 == 0:
				c = c.darkened(0.3)
		"planks":
			var board := y / 32
			var shade := 0.85 + 0.15 * sin(float(board) * 7.3)
			var grain := 0.5 + 0.5 * sin(float(x) * 0.08 + n * 10.0 + float(board))
			c = Color(0.48, 0.33, 0.2).lerp(Color(0.33, 0.22, 0.13), grain * 0.6) * shade
			if y % 32 < 2:
				c = Color(0.12, 0.08, 0.05)
			if (x == 10 or x == 11 or x == 244 or x == 245) and y % 32 > 14 and y % 32 < 18:
				c = Color(0.15, 0.15, 0.15)
		"crate":
			c = Color(0.56, 0.4, 0.22).lerp(Color(0.42, 0.28, 0.15), n * 0.7)
			if y % 32 < 2:
				c = c.darkened(0.4)
			if x < 12 or x > 115 or y < 12 or y > 115 or absi(x - y) < 7:
				c = Color(0.32, 0.2, 0.1).lerp(Color(0.22, 0.13, 0.06), n)
		"military":
			c = Color(0.3, 0.36, 0.2).lerp(Color(0.22, 0.27, 0.14), n * 0.7)
			if x < 5 or x > 122 or y < 5 or y > 122:
				c = Color(0.16, 0.2, 0.1)
			if y > 100 and y < 110 and x % 18 < 9 and x > 12 and x < 116:
				c = Color(0.8, 0.7, 0.05)
			if y > 50 and y < 62 and x > 34 and x < 94 and x % 12 < 8:
				c = Color(0.85, 0.82, 0.62)
		"rust":
			c = Color(0.5, 0.3, 0.17).lerp(Color(0.66, 0.36, 0.14), n)
			if n > 0.72:
				c = c.lerp(Color(0.42, 0.44, 0.46), (n - 0.72) * 3.0)
			c = c.lerp(Color(0.2, 0.1, 0.05), h * 0.2)
		"metal":
			c = Color(0.48, 0.5, 0.53).lerp(Color(0.36, 0.38, 0.4), n)
			if n > 0.78:
				c = c.lerp(Color(0.5, 0.28, 0.12), 0.6)
		"concrete":
			c = Color(0.64, 0.63, 0.6).lerp(Color(0.5, 0.5, 0.47), n).lerp(Color(0.4, 0.42, 0.33), maxf(0.0, n - 0.7) * 2.0)
			if y % 128 < 2 or x < 2:
				c = c.darkened(0.25)
			c = c.lerp(Color(0.7, 0.7, 0.68), h * 0.1)
		"brick":
			var row := y / 16
			var bx := (x + (20 if row % 2 == 0 else 0)) % 40
			c = Color(0.55, 0.3, 0.22).lerp(Color(0.42, 0.22, 0.16), n)
			c = c * (0.9 + 0.2 * sin(float(row * 13 + ((x + row * 20) / 40) * 7)))
			if y % 16 < 2 or bx < 2:
				c = Color(0.48, 0.45, 0.42)
		"thatch":
			var s := 0.5 + 0.5 * sin(float(x) * 1.7 + n * 8.0)
			c = Color(0.66, 0.54, 0.3).lerp(Color(0.45, 0.35, 0.18), s * 0.8).lerp(Color(0.8, 0.7, 0.45), h * 0.2)
		"canvas":
			c = Color(0.62, 0.55, 0.42).lerp(Color(0.5, 0.43, 0.3), n)
			if x % 4 == 0 or y % 4 == 0:
				c = c.darkened(0.06)
		"cloth":
			c = Color(0.78, 0.78, 0.78).lerp(Color(0.6, 0.6, 0.6), n)
			if x % 3 == 0:
				c = c.darkened(0.07)
		"logwall":
			var lx := fposmod(float(x), 32.0) / 32.0
			var round_v := sin(lx * PI)
			c = Color(0.42, 0.29, 0.17).lerp(Color(0.2, 0.13, 0.07), (1.0 - round_v) * 0.8)
			c = c.lerp(Color(0.15, 0.1, 0.05), n * 0.3)
		"sandbag":
			var row2 := y / 21
			var bx2 := fposmod(float(x + (20 if row2 % 2 == 1 else 0)), 40.0) - 20.0
			var by2 := fposmod(float(y), 21.0) - 10.5
			var e := (bx2 * bx2) / 400.0 + (by2 * by2) / 110.0
			c = Color(0.55, 0.5, 0.36).lerp(Color(0.42, 0.38, 0.26), n)
			if e > 1.0:
				c = Color(0.25, 0.22, 0.15)
			else:
				c = c * (1.0 - e * 0.3)
		"leather":
			# запасной вариант на случай, если файл assets/textures/leather.jpg не загрузился
			c = Color(0.48, 0.33, 0.2).lerp(Color(0.36, 0.24, 0.14), n).lerp(Color(0.55, 0.4, 0.26), h * 0.12)
		"fur", "hair", "skin", "paint", "wood":
			c = Color(0.8, 0.8, 0.8).lerp(Color(0.7, 0.7, 0.7), n)
		"rubber":
			c = Color(0.32, 0.32, 0.32).lerp(Color(0.22, 0.22, 0.22), n)
		"soil":
			c = Color(0.36, 0.27, 0.19).lerp(Color(0.24, 0.17, 0.11), n)
		"shingles":
			c = Color(0.45, 0.4, 0.35).lerp(Color(0.3, 0.27, 0.24), n)
			if y % 16 == 0 or (x + (y / 16) * 8) % 16 == 0:
				c = c.darkened(0.35)
		"cobble":
			c = Color(0.55, 0.53, 0.5).lerp(Color(0.38, 0.36, 0.33), n)
			if fposmod(n * 7.0, 1.0) < 0.08:
				c = Color(0.3, 0.28, 0.25)
		"cactus":
			var rib := 0.5 + 0.5 * cos(float(x) * TAU / 16.0)
			c = Color(0.24, 0.42, 0.2).lerp(Color(0.38, 0.58, 0.3), rib).lerp(Color(0.3, 0.48, 0.22), n * 0.3)
			if x % 16 == 0 and y % 12 < 2:
				c = Color(0.85, 0.82, 0.68)
		"leaves":
			c = Color(0.2, 0.42, 0.14).lerp(Color(0.38, 0.6, 0.22), n).lerp(Color(0.1, 0.25, 0.08), h * 0.35)
		"palmleaf":
			var cx := absf(float(x) - 64.0) / 64.0
			var t := float(y) / 128.0
			var width := sin(t * PI) * 0.95
			var serr := fposmod(float(y), 8.0) / 8.0
			c = Color(0.25, 0.52, 0.18).lerp(Color(0.35, 0.62, 0.22), n)
			if cx < 0.04:
				c = Color(0.62, 0.72, 0.35)
			c.a = 1.0 if cx < width * (0.75 + 0.25 * serr) else 0.0
			return c
	c.a = 1.0
	return c

static func _finish(name: String, img: Image, normal_strength: float = 0.0) -> Dictionary:
	var res := {}
	var albedo := img.duplicate() as Image
	albedo.generate_mipmaps()
	res["albedo"] = ImageTexture.create_from_image(albedo)
	if normal_strength > 0.0:
		var nimg := img.duplicate() as Image
		nimg.bump_map_to_normal_map(normal_strength)
		nimg.generate_mipmaps()
		res["normal"] = ImageTexture.create_from_image(nimg)
	_tex[name] = res
	return res

## Сгенерированные текстуры-файлы (assets/textures/<имя>.jpg и <имя>_n.jpg — нормали), см. art/build_textures.py.
## Если файла нет — текстура рисуется процедурно, как раньше.
const FILE_DIR := "res://assets/textures/"
## Максимальный размер файловых текстур (на «низком» качестве — 512)
static var max_size := 1024

static func _load_img(path: String) -> Image:
	if not ResourceLoader.exists(path):
		return null
	var t := load(path) as Texture2D
	if t == null:
		return null
	var img := t.get_image()
	if img == null or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	if img.has_mipmaps():
		img.clear_mipmaps()
	img.convert(Image.FORMAT_RGB8)
	if img.get_width() > max_size:
		img.resize(max_size, max_size, Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return img

static func _file_tex(name: String) -> Dictionary:
	var img := _load_img(FILE_DIR + name + ".jpg")
	if img == null:
		return {}
	var res := {"albedo": ImageTexture.create_from_image(img), "file": true}
	var nimg := _load_img(FILE_DIR + name + "_n.jpg")
	if nimg != null:
		res["normal"] = ImageTexture.create_from_image(nimg)
	return res

## Средний цвет текстуры в линейном пространстве (для шейдера рельефа: текстура / средний = детали)
static func mean_linear(name: String) -> Vector3:
	var t: Texture2D = get_tex(name)["albedo"]
	var img := t.get_image()
	if img == null or img.is_empty():
		return Vector3(0.5, 0.5, 0.5)
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if img.has_mipmaps():
		img.clear_mipmaps()
	img.convert(Image.FORMAT_RGB8)
	img.resize(16, 16, Image.INTERPOLATE_BILINEAR)
	var acc := Vector3.ZERO
	for y in 16:
		for x in 16:
			var c := img.get_pixel(x, y).srgb_to_linear()
			acc += Vector3(c.r, c.g, c.b)
	return acc / 256.0

const TEX_PARAMS := {
	"grass": [256, 0.03, 11, 2.0], "sand": [256, 0.05, 12, 1.5], "rock": [256, 0.02, 13, 6.0], "bark": [128, 0.04, 14, 5.0],
	"planks": [256, 0.02, 15, 3.0], "crate": [128, 0.04, 16, 3.0], "military": [128, 0.05, 17, 2.0], "rust": [256, 0.03, 18, 4.0],
	"metal": [128, 0.05, 19, 1.5], "concrete": [256, 0.04, 20, 2.5], "brick": [256, 0.06, 21, 4.0], "thatch": [128, 0.08, 22, 3.0],
	"canvas": [128, 0.04, 23, 1.0], "cloth": [64, 0.08, 24, 0.0], "logwall": [128, 0.04, 25, 5.0], "sandbag": [128, 0.06, 26, 4.0],
	"leaves": [128, 0.12, 27, 2.0], "palmleaf": [128, 0.1, 28, 0.0],
	"leather": [128, 0.05, 29, 2.0], "cactus": [128, 0.05, 30, 3.0],
	# 0.30: мех, волосы, кожа, краска, резина, гладкое дерево, земля грядок, гонт, бутовый камень (файлы — art/build_textures.py)
	"fur": [64, 0.1, 31, 1.0], "hair": [64, 0.1, 32, 1.0], "skin": [64, 0.1, 33, 0.5], "paint": [64, 0.1, 34, 0.5],
	"rubber": [64, 0.1, 35, 1.0], "wood": [64, 0.1, 36, 0.5], "soil": [128, 0.06, 37, 3.0], "shingles": [128, 0.05, 38, 3.0],
	"cobble": [128, 0.05, 39, 3.0],
}

## Средняя яркость серых (обесцвеченных) текстур: оттенок задаётся цветом материала (см. tint)
const GRAY_MEAN := {"fur": 0.8, "hair": 0.75, "skin": 0.85, "paint": 0.8, "rubber": 0.3, "wood": 0.75}

## Материал из серой текстуры с точным средним цветом c (цвет делится на среднюю яркость текстуры)
static func tint(tex_name: String, c: Color, scale: float = 2.0, extra: Dictionary = {}) -> StandardMaterial3D:
	var k: float = 1.0 / float(GRAY_MEAN.get(tex_name, 1.0))
	return mat(tex_name, Color(c.r * k, c.g * k, c.b * k, 1.0), false, scale, extra)

static func get_tex(name: String) -> Dictionary:
	if _tex.has(name):
		return _tex[name]
	var from_file := _file_tex(name)
	if not from_file.is_empty():
		_tex[name] = from_file
		return from_file
	if not TEX_PARAMS.has(name):
		var bad := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		bad.fill(Color.MAGENTA)
		return _finish(name, bad)
	var p: Array = TEX_PARAMS[name]
	var img := _paint(int(p[0]), float(p[1]), int(p[2]), name)
	return _finish(name, img, float(p[3]))

## Лица персонажей (16x16, пиксель-арт)
static func face(kind: String) -> ImageTexture:
	var key := "face_" + kind
	if _tex.has(key):
		return _tex[key]["albedo"]
	var skins := {"villager": Color(0.77, 0.55, 0.36), "bandit": Color(0.82, 0.63, 0.48), "zombie": Color(0.44, 0.56, 0.35), "trader": Color(0.69, 0.48, 0.3), "guard": Color(0.74, 0.52, 0.34)}
	var skin: Color = skins.get(kind, Color(0.8, 0.6, 0.45))
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(skin)
	for i in 30:
		img.set_pixel(randi() % 16, randi() % 16, skin.darkened(randf() * 0.12))
	if kind == "zombie":
		img.fill_rect(Rect2i(3, 5, 3, 2), Color(1, 0.95, 0.2))
		img.fill_rect(Rect2i(10, 5, 3, 2), Color(1, 0.95, 0.2))
		img.set_pixel(4, 6, Color(1, 0.1, 0)); img.set_pixel(11, 6, Color(1, 0.1, 0))
		img.fill_rect(Rect2i(4, 10, 8, 3), Color(0.16, 0.05, 0.05))
		for i in 4:
			img.set_pixel(4 + i * 2, 10, Color(0.9, 0.88, 0.75))
		img.fill_rect(Rect2i(1, 2, 3, 2), Color(0.4, 0.1, 0.1))
		img.fill_rect(Rect2i(12, 11, 2, 3), Color(0.4, 0.1, 0.1))
	else:
		img.fill_rect(Rect2i(3, 6, 3, 2), Color.WHITE)
		img.fill_rect(Rect2i(10, 6, 3, 2), Color.WHITE)
		img.fill_rect(Rect2i(4, 6, 2, 2), Color(0.17, 0.11, 0.06))
		img.fill_rect(Rect2i(11, 6, 2, 2), Color(0.17, 0.11, 0.06))
		img.fill_rect(Rect2i(3, 4, 3, 1), Color(0.23, 0.14, 0.07))
		img.fill_rect(Rect2i(10, 4, 3, 1), Color(0.23, 0.14, 0.07))
		img.fill_rect(Rect2i(7, 8, 2, 2), skin.darkened(0.15))
		img.fill_rect(Rect2i(6, 11, 4, 1), Color(0.48, 0.23, 0.17))
		if kind == "bandit":
			img.fill_rect(Rect2i(0, 9, 16, 7), Color(0.56, 0.1, 0.1))
			for i in 6:
				img.set_pixel(randi() % 16, 10 + randi() % 6, Color(0.9, 0.8, 0.8))
		elif kind == "trader" or kind == "villager":
			for i in 8:
				img.set_pixel(4 + randi() % 8, 12 + randi() % 4, skin.darkened(0.35))
	var t := ImageTexture.create_from_image(img)
	_tex[key] = {"albedo": t}
	return t

## Материал. world=true — мировая трипланарная проекция (для статичных построек)
static func mat(tex_name: String, color: Color = Color.WHITE, world: bool = true, scale: float = 0.5, extra: Dictionary = {}) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%s" % [tex_name, color.to_html(), world, scale, str(extra)]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if tex_name != "":
		var t := get_tex(tex_name)
		m.albedo_texture = t["albedo"]
		if t.has("normal"):
			m.normal_enabled = true
			m.normal_texture = t["normal"]
			m.normal_scale = 0.8
		if world:
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(scale, scale, scale)
			m.uv1_triplanar_sharpness = 4.0
	m.roughness = float(extra.get("roughness", 0.9))
	m.metallic = float(extra.get("metallic", 0.0))
	if extra.get("double", false):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if extra.has("emission"):
		m.emission_enabled = true
		m.emission = extra["emission"]
		m.emission_energy_multiplier = float(extra.get("emission_energy", 1.0))
	if extra.get("alpha_scissor", false):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# по этим данным материал восстанавливается в сцене монумента (редактор не сохраняет текстуры в .tscn)
	m.set_meta("tex", [tex_name, color, world, scale, extra])
	_mats[key] = m
	return m

## Материал по данным из метаданных "tex" (см. mat)
static func from_meta(a: Array) -> StandardMaterial3D:
	if a.size() < 5:
		return color_mat(Color.MAGENTA)
	return mat(String(a[0]), a[1], bool(a[2]), float(a[3]), a[4])

static func color_mat(color: Color, extra: Dictionary = {}) -> StandardMaterial3D:
	return mat("", color, false, 1.0, extra)
