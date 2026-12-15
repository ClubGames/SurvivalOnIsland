class_name Terrain
extends RefCounted
## Карта высот острова, меш, коллизия, вода, изображение карты

const WORLD_SIZE := 1640.0
const GRID := 384
const CELL := WORLD_SIZE / GRID
const ISLAND_RADIUS := 640.0
const N := GRID + 1

# ---- биомы ----
const B_BEACH := 0
const B_JUNGLE := 1
const B_FOREST := 2
const B_PLAINS := 3
const B_MOUNT := 4
const B_DESERT := 5
const B_SNOW := 6
const BIOME_NAMES := ["Пляж", "Джунгли", "Лес", "Равнины", "Горы", "Пустыня", "Снега"]
const BIOME_COLORS := [Color(0.95, 0.85, 0.55), Color(0.35, 0.85, 0.3), Color(0.45, 0.75, 0.35), Color(0.8, 0.85, 0.4),
	Color(0.75, 0.72, 0.68), Color(1.0, 0.75, 0.4), Color(0.85, 0.93, 1.0)]
const BEACH_H := 2.6       # ниже — пляж (кроме снежного берега)
const BLEND := 34.0        # ширина перехода между биомами, м

var seed_v: int
var h := PackedFloat32Array()
var noise := FastNoiseLite.new()
var noise2 := FastNoiseLite.new()
var forest_noise := FastNoiseLite.new()
var warp := FastNoiseLite.new()
var centers: Array[Vector2] = []   # центры биомов 1..6 (индекс = биом − 1)
var bw := PackedFloat32Array()     # веса шести биомов в каждой вершине сетки
var dom := PackedByteArray()       # преобладающий биом вершины (1..6)
var vcols := PackedColorArray()    # цвета вершин рельефа (для карты)
## Островки (0.20): Vector3(x, z, радиус). Лежат дальше, чем можно доплыть (нужна лодка), и вне зоны
## расстановки объектов основного острова — поэтому мир старых сохранений не меняется
var islets: Array = []
const ISLET_N := 3
## Версия рельефа (0.21). 1 — прежний (старые сохранения остаются на нём), 2 — горный массив с гребнями,
## столовые горы и дюны в пустыне, карстовые башни в джунглях, холмы в лесу, скальные берега
const GEN := 2
var gen := GEN
var ridge_n: FastNoiseLite
var ridge2_n: FastNoiseLite
var hills_n: FastNoiseLite
var det_n: FastNoiseLite
var wp2_n: FastNoiseLite
var cell_n: FastNoiseLite
var mesa_n: FastNoiseLite
var coast2_n: FastNoiseLite

static func _mk(sd: int, freq: float, frac: FastNoiseLite.FractalType, oct: int = 3, gain: float = 0.5, lac: float = 2.0, ws: float = 0.0) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = frac
	n.fractal_octaves = oct
	n.fractal_gain = gain
	n.fractal_lacunarity = lac
	n.fractal_weighted_strength = ws
	return n

func _init(s: int, g: int = GEN) -> void:
	seed_v = s
	gen = clampi(g, 1, GEN)
	if gen >= 2:
		var fbm := FastNoiseLite.FRACTAL_FBM
		ridge_n = _mk(s + 1201, 0.0042, FastNoiseLite.FRACTAL_RIDGED, 6, 0.5, 2.05, 0.65)
		ridge2_n = _mk(s + 1301, 0.011, FastNoiseLite.FRACTAL_RIDGED, 4, 0.5, 2.1, 0.5)
		hills_n = _mk(s + 1401, 0.0038, fbm, 5)
		det_n = _mk(s + 1501, 0.035, fbm, 3)
		wp2_n = _mk(s + 1601, 0.006, fbm, 3)
		cell_n = _mk(s + 1701, 0.016, FastNoiseLite.FRACTAL_NONE)
		cell_n.noise_type = FastNoiseLite.TYPE_CELLULAR
		cell_n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		cell_n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		cell_n.cellular_jitter = 0.85
		mesa_n = _mk(s + 1801, 0.0062, fbm, 4)
		coast2_n = _mk(s + 1901, 0.006, fbm, 3)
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
	warp.seed = s + 501
	warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	warp.frequency = 0.0026
	warp.fractal_octaves = 3
	h.resize(N * N)
	bw.resize(N * N * 6)
	dom.resize(N * N)
	_plan_biomes()
	_plan_islets()
	generate()

## Горы — в середине острова, остальные пять биомов — кольцом вокруг них.
## Порядок кольца постоянный, чтобы снега не соседствовали с пустыней и джунглями
func _plan_biomes() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v * 31 + 7
	var ring := [B_SNOW, B_FOREST, B_JUNGLE, B_DESERT, B_PLAINS]
	if r.randf() < 0.5:
		ring.reverse()
	centers.resize(6)
	var base := r.randf() * TAU
	for i in 5:
		var a := base + i * TAU / 5.0 + r.randf_range(-0.25, 0.25)
		centers[int(ring[i]) - 1] = Vector2(cos(a), sin(a)) * ISLAND_RADIUS * r.randf_range(0.5, 0.62)
	var ma := r.randf() * TAU
	centers[B_MOUNT - 1] = Vector2(cos(ma), sin(ma)) * ISLAND_RADIUS * r.randf_range(0.0, 0.14)

## Веса биомов 1..6 в точке (сумма 1): ближайший центр с изломанной границей и плавным переходом
func weights(x: float, z: float) -> PackedFloat32Array:
	var wx := x + warp.get_noise_2d(x, z) * 150.0
	var wz := z + warp.get_noise_2d(x + 917.0, z - 311.0) * 150.0
	var d := PackedFloat32Array()
	d.resize(6)
	var mn := INF
	for i in 6:
		var c: Vector2 = centers[i]
		var dd := Vector2(wx - c.x, wz - c.y).length()
		if i == B_MOUNT - 1:
			dd *= 1.25
		d[i] = dd
		mn = minf(mn, dd)
	var s := 0.0
	for i in 6:
		var w := exp(-(d[i] - mn) / BLEND)
		d[i] = w
		s += w
	for i in 6:
		d[i] /= s
	return d

func _grid_k(x: float, z: float) -> int:
	var i := clampi(roundi((x + WORLD_SIZE / 2.0) / CELL), 0, GRID)
	var j := clampi(roundi((z + WORLD_SIZE / 2.0) / CELL), 0, GRID)
	return j * N + i

## Биом в точке: B_BEACH у воды, иначе преобладающий
func biome(x: float, z: float) -> int:
	var b := int(dom[_grid_k(x, z)])
	if b != B_SNOW and height(x, z) < BEACH_H:
		return B_BEACH
	return b

## Биом без учёта пляжа
func biome_dom(x: float, z: float) -> int:
	return int(dom[_grid_k(x, z)])

## Вес биома b (1..6) в точке, 0..1
func wt(x: float, z: float, b: int) -> float:
	if b < 1 or b > 6:
		return 0.0
	return bw[_grid_k(x, z) * 6 + b - 1]

static func biome_name(b: int) -> String:
	return String(BIOME_NAMES[clampi(b, 0, BIOME_NAMES.size() - 1)])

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

func base_height(x: float, z: float, w: PackedFloat32Array) -> float:
	if gen >= 2:
		return _height_v2(x, z, w)
	var d := sqrt(x * x + z * z) / ISLAND_RADIUS
	var coast := _fbm(noise, x * 0.0032, z * 0.0032, 4) * 0.18 + noise2.get_noise_2d(x * 0.01, z * 0.01) * 0.05
	var land := 1.0 - smoothstep_f(0.64, 1.0, d + coast)
	if land <= 0.0:
		return -14.0
	var hills := _fbm(noise, x * 0.0045 + 40.0, z * 0.0045 - 17.0, 5) * 0.5 + 0.5
	var detail := _fbm(noise2, x * 0.03, z * 0.03, 3) * 1.4
	# у каждого биома свой рельеф; на стыках высоты смешиваются по весам
	var top := 0.0
	top += w[B_JUNGLE - 1] * (3.0 + pow(hills, 1.5) * 20.0)
	top += w[B_FOREST - 1] * (4.0 + pow(hills, 1.6) * 26.0)
	top += w[B_PLAINS - 1] * (2.5 + hills * 7.0)
	if w[B_MOUNT - 1] + w[B_SNOW - 1] > 0.003:
		var ridge := 1.0 - absf(_fbm(noise2, x * 0.0055 + 7.0, z * 0.0055 + 3.0, 4))
		top += w[B_MOUNT - 1] * (12.0 + pow(ridge, 2.2) * 52.0 + hills * 12.0)
		top += w[B_SNOW - 1] * (9.0 + hills * 16.0 + pow(ridge, 2.0) * 30.0)
	if w[B_DESERT - 1] > 0.003:
		var dunes := 1.0 - absf(noise.get_noise_2d(x * 0.014 + 90.0, z * 0.009))
		top += w[B_DESERT - 1] * (3.0 + dunes * 5.0 + hills * 6.0)
	var hh := lerpf(-14.0, 2.2 + top * land + detail, land)
	if land > 0.05 and land < 0.6:
		hh = lerpf(hh, minf(hh, 1.6 + (land - 0.05) * 8.0), 0.5)
	return hh

## Рельеф 0.21: у каждого биома свои формы, на стыках высоты смешиваются по весам
func _height_v2(x: float, z: float, w: PackedFloat32Array) -> float:
	var d := sqrt(x * x + z * z) / ISLAND_RADIUS
	var coast := _fbm(noise, x * 0.0032, z * 0.0032, 4) * 0.18 + noise2.get_noise_2d(x * 0.01, z * 0.01) * 0.05
	var land := 1.0 - smoothstep_f(0.64, 1.0, d + coast)
	if land <= 0.0:
		return -14.0
	var hills := hills_n.get_noise_2d(x, z) * 0.5 + 0.5
	var det := det_n.get_noise_2d(x, z)
	var wj := w[B_JUNGLE - 1]
	var wf := w[B_FOREST - 1]
	var wp := w[B_PLAINS - 1]
	var wm := w[B_MOUNT - 1]
	var wd := w[B_DESERT - 1]
	var ws := w[B_SNOW - 1]
	var top := 0.0
	if wm + ws > 0.003:
		# гребни — ridged-шум по искривлённым координатам: острые хребты, между ними долины и кулуары
		var wx := x + wp2_n.get_noise_2d(x, z) * 45.0
		var wz := z + wp2_n.get_noise_2d(x + 531.0, z - 277.0) * 45.0
		var r := clampf((ridge_n.get_noise_2d(wx, wz) + 1.0) * 0.5, 0.0, 1.0)
		if wm > 0.003:
			# горный массив: к центру гор выше и круче, вершины в снегу
			var mc: Vector2 = centers[B_MOUNT - 1]
			var dm := Vector2(x - mc.x, z - mc.y).length() + wp2_n.get_noise_2d(x * 0.5 + 77.0, z * 0.5) * 70.0
			var massif := 1.0 - smoothstep_f(40.0, 340.0, dm)
			top += wm * (10.0 + massif * 16.0 + pow(r, 1.6) * (26.0 + 30.0 * massif) + hills * 9.0)
		if ws > 0.003:
			var r2 := clampf((ridge2_n.get_noise_2d(wx, wz) + 1.0) * 0.5, 0.0, 1.0)
			top += ws * (8.0 + hills * 14.0 + r * r * 26.0 + smoothstep_f(0.6, 0.92, r2) * 9.0)
	if wf > 0.003:
		# лес: пологие холмы
		top += wf * (4.0 + pow(hills, 1.5) * 22.0 + (noise2.get_noise_2d(x * 0.012 + 33.0, z * 0.012) * 0.5 + 0.5) * 4.0)
	if wj > 0.003:
		# джунгли: холмы и группы карстовых башен
		var cone := clampf(1.0 - (cell_n.get_noise_2d(x, z) + 1.0) / 0.75, 0.0, 1.0)
		var km := smoothstep_f(-0.25, 0.25, mesa_n.get_noise_2d(x * 1.4 + 100.0, z * 1.4 - 50.0))
		top += wj * (3.0 + pow(hills, 1.5) * 13.0 + pow(cone, 1.4) * 24.0 * km)
	if wd > 0.003:
		# пустыня: гряды дюн и столовые горы с обрывами в два яруса
		var dunes := pow(1.0 - absf(noise.get_noise_2d(x * 0.017 + 90.0, z * 0.0075)), 2.2)
		var mv := mesa_n.get_noise_2d(x, z) + det * 0.02
		var pl := smoothstep_f(0.24, 0.3, mv)
		var pl2 := smoothstep_f(0.46, 0.5, mv)
		top += wd * (3.0 + dunes * 6.0 * (1.0 - pl) + hills * 4.0 + pl * 14.0 + pl2 * 7.0)
	if wp > 0.003:
		top += wp * (2.5 + hills * 6.0 + (1.0 - absf(noise2.get_noise_2d(x * 0.006, z * 0.006))) * 2.0)
	var hh := lerpf(-14.0, 2.2 + top * land + det * 1.1, land)
	# берег: пляжи, местами скальные обрывы к воде
	var beach := hh
	if land > 0.05 and land < 0.6:
		beach = lerpf(hh, minf(hh, 1.6 + (land - 0.05) * 8.0), 0.5)
	var ck := smoothstep_f(0.12, 0.42, coast2_n.get_noise_2d(x, z)) * (1.0 - wd * 0.6)
	if ck <= 0.0:
		return beach
	var cliff := hh
	if land > 0.1:
		cliff = maxf(hh, -14.0 + (23.0 + det * 2.0) * smoothstep_f(0.1, 0.2, land))
	return lerpf(beach, cliff, ck)

## Где берег основного острова по направлению a (радиус, за которым дальше только море)
func _coast_r(a: float) -> float:
	var last_land := 0.0
	var r := 300.0
	while r < 880.0:
		var x := cos(a) * r
		var z := sin(a) * r
		if base_height(x, z, weights(x, z)) > -4.0:
			last_land = r
		r += 8.0
	return last_land

func _plan_islets() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v * 53 + 11
	var base := r.randf() * TAU
	var tries := 0
	while islets.size() < ISLET_N and tries < 60:
		tries += 1
		var a := base + float(islets.size()) * TAU / ISLET_N + r.randf_range(-0.5, 0.5) + float(tries / ISLET_N) * 0.37
		var rad := r.randf_range(20.0, 26.0)
		var cr := _coast_r(a)
		var lo := maxf(cr + 75.0 + rad, ISLAND_RADIUS * 1.1 + rad * 1.45)
		var hi := 845.0 - rad - 14.0
		if lo > hi:
			continue
		var rc := r.randf_range(lo, minf(hi, lo + 40.0))
		var c := Vector2(cos(a), sin(a)) * rc
		if absf(c.x) > WORLD_SIZE / 2.0 - rad * 1.6 - 8.0 or absf(c.y) > WORLD_SIZE / 2.0 - rad * 1.6 - 8.0:
			continue
		var ok := true
		for e in islets:
			if Vector2(e.x, e.y).distance_to(c) < 160.0:
				ok = false
		if ok:
			islets.append(Vector3(c.x, c.y, rad))

## Высота островка в точке (−100 — далеко от всех островков)
func islet_h(x: float, z: float) -> float:
	var best := -100.0
	for e in islets:
		var dx: float = x - e.x
		var dz: float = z - e.y
		var R: float = e.z
		var dd := sqrt(dx * dx + dz * dz)
		if dd > R * 1.7:
			continue
		var t := dd / R + noise2.get_noise_2d(x * 0.045, z * 0.045) * 0.18
		var land := 1.0 - smoothstep_f(0.45, 1.25, t)
		var top := 2.4 + (1.0 - smoothstep_f(0.0, 0.7, t)) * 3.2 + noise.get_noise_2d(x * 0.06, z * 0.06) * 0.7
		best = maxf(best, lerpf(-13.0, top, land))
	return best

func generate() -> void:
	for j in N:
		for i in N:
			var x := -WORLD_SIZE / 2.0 + i * CELL
			var z := -WORLD_SIZE / 2.0 + j * CELL
			var k := j * N + i
			var w := weights(x, z)
			var best := 0
			for b in 6:
				bw[k * 6 + b] = w[b]
				if w[b] > w[best]:
					best = b
			dom[k] = best + 1
			h[k] = base_height(x, z, w)
			if not islets.is_empty() and absf(x) + absf(z) > 680.0:
				var ih := islet_h(x, z)
				if ih > h[k]:
					h[k] = ih
					# островки — тропические (пальмы, песок), а не продолжение ближайшего биома (снега, пустыни)
					if ih > -4.0:
						for b in 6:
							bw[k * 6 + b] = 1.0 if b == B_JUNGLE - 1 else 0.0
						dom[k] = B_JUNGLE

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

## Цвет вершины k: смесь цветов биомов по весам, пляж у воды, скалы на склонах.
## Альфа — доля «песчаной» фактуры (0 — песок/снег, 1 — трава)
var _snow := 0.0     # доля снежной фактуры последней вершины color_at (0.21: для шейдера, через UV.x)
func color_at(k: int, x: float, z: float, hh: float, sl: float) -> Color:
	var v := noise2.get_noise_2d(x * 0.02, z * 0.02) * 0.5 + 0.5
	var c: Color
	_snow = 0.0
	if hh < -1.0:
		c = Color(0.55, 0.5, 0.36).lerp(Color(0.3, 0.32, 0.28), clampf(-hh / 12.0, 0.0, 1.0))
		c.a = 0.0
		return c
	var wj := bw[k * 6 + B_JUNGLE - 1]
	var wf := bw[k * 6 + B_FOREST - 1]
	var wp := bw[k * 6 + B_PLAINS - 1]
	var wm := bw[k * 6 + B_MOUNT - 1]
	var wd := bw[k * 6 + B_DESERT - 1]
	var ws := bw[k * 6 + B_SNOW - 1]
	var cj := Color(0.2 + v * 0.06, 0.42 + v * 0.06, 0.12)
	var cf := Color(0.33 + v * 0.1, 0.52 + v * 0.06, 0.19).lerp(Color(0.22, 0.4, 0.15), forest(x, z) * 0.6)
	var cp := Color(0.52 + v * 0.1, 0.6 + v * 0.05, 0.27)
	var cm := Color(0.4, 0.5, 0.26).lerp(Color(0.47 + v * 0.06, 0.46 + v * 0.05, 0.42), clampf((hh - 10.0) / 14.0, 0.0, 1.0))
	var snow_h := 56.0 if gen < 2 else 62.0 + v * 8.0
	var cap := 0.0
	if hh > snow_h:
		# снег держится на вершинах, но не на отвесных стенах
		cap = clampf((hh - snow_h) / 7.0, 0.0, 1.0) * (1.0 - clampf((sl - 0.35) * 4.0, 0.0, 1.0))
		cm = cm.lerp(Color(0.92, 0.94, 0.97), cap)
	_snow = clampf(ws + wm * cap, 0.0, 1.0)
	var cd := Color(0.84, 0.72, 0.49) * (0.92 + v * 0.12)
	var cs := Color(0.9 + v * 0.06, 0.93 + v * 0.05, 0.97 + v * 0.03)
	c = cj * wj + cf * wf + cp * wp + cm * wm + cd * wd + cs * ws
	# впадины темнее и сочнее, гребни светлее — рельеф читается и без теней
	var conc := clampf(_laplace(k) * 6.0, -1.0, 1.0)
	var green := wj + wf + wp + wm * (1.0 - clampf((hh - 10.0) / 14.0, 0.0, 1.0))
	c = Color(c.r * (1.0 - 0.12 * conc * green), c.g * (1.0 - 0.12 * conc * green) + 0.03 * maxf(conc, 0.0) * green, c.b * (1.0 - 0.12 * conc * green))
	var sand := clampf(wd + ws * 0.85, 0.0, 1.0)
	# берег: песок, у снегов — серая галька
	var beach := (Color(0.76, 0.68, 0.48) * (0.92 + v * 0.1)).lerp(Color(0.62, 0.63, 0.64), ws)
	if hh < 2.0:
		c = beach
		sand = 1.0
		_snow = 0.0
	elif hh < 2.8:
		var t := (hh - 2.0) / 0.8
		c = beach.lerp(c, t)
		sand = lerpf(1.0, sand, t)
		_snow *= t
	if sl > 0.22 and hh > 1.0:
		var rock := Color(0.45, 0.43, 0.4).lerp(Color(0.7, 0.46, 0.3), wd).lerp(Color(0.42, 0.44, 0.48), ws)
		# слои породы на обрывах
		rock *= 0.88 + 0.14 * sin(hh * 1.7 + v * 5.0)
		var rt := clampf((sl - 0.22) * 4.0, 0.0, 1.0)
		c = c.lerp(rock, rt)
		sand *= 1.0 - rt
		_snow *= 1.0 - rt
	c.a = 1.0 - sand
	return c

## Кривизна сетки в вершине k: > 0 — впадина, < 0 — гребень
func _laplace(k: int) -> float:
	var i := k % N
	var j := k / N
	if i < 1 or j < 1 or i >= GRID or j >= GRID:
		return 0.0
	return (h[k - 1] + h[k + 1] + h[k - N] + h[k + N] - 4.0 * h[k]) / (CELL * CELL)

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
	var uvs := PackedVector2Array()
	verts.resize(N * N)
	norms.resize(N * N)
	cols.resize(N * N)
	uvs.resize(N * N)
	for j in N:
		for i in N:
			var k := j * N + i
			var x := -WORLD_SIZE / 2.0 + i * CELL
			var z := -WORLD_SIZE / 2.0 + j * CELL
			verts[k] = Vector3(x, h[k], z)
			var nn := _grid_normal(i, j)
			norms[k] = nn
			cols[k] = color_at(k, x, z, h[k], 1.0 - nn.y)
			uvs[k] = Vector2(_snow, 0.0)
	vcols = cols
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
	arrays[Mesh.ARRAY_TEX_UV] = uvs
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
	# снег (0.21): своя фактура, если есть файл; иначе — песчаная, как раньше
	var snow_name := "snow" if Tex.get_tex("snow").has("file") else "sand"
	mat.set_shader_parameter("tex_snow", Tex.get_tex(snow_name)["albedo"])
	if Tex.get_tex(snow_name).has("normal"):
		mat.set_shader_parameter("nrm_snow", Tex.get_tex(snow_name)["normal"])
	mat.set_shader_parameter("mean_snow", Tex.mean_linear(snow_name))
	# процедурные текстуры грубее — их детали слабее
	mat.set_shader_parameter("detail_k", 0.6 if Tex.get_tex("grass").has("file") else 0.4)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.name = "Terrain"
	parent.add_child(mi)
	_mesh = mesh
	_arrays = arrays
	_idx0 = idx
	_faces0 = faces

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
	_shape = shape

## 0.34: дыры в рельефе (спуски в пещеры). cells — клетки сетки Vector2i(i, j): их треугольники убираются
## из меша и коллизии; края дыры закрывают стены спуска (Caves)
var holes := {}
var _mesh: ArrayMesh
var _arrays: Array
var _idx0 := PackedInt32Array()
var _faces0 := PackedVector3Array()
var _shape: ConcavePolygonShape3D

func punch(cells: Array) -> void:
	for c in cells:
		holes[c] = true
	if _mesh == null or holes.is_empty():
		return
	var ps: Array = []
	for c in holes.keys():
		var cv: Vector2i = c
		if cv.x >= 0 and cv.y >= 0 and cv.x < GRID and cv.y < GRID:
			ps.append((cv.y * GRID + cv.x) * 6)
	ps.sort()
	var idx := PackedInt32Array()
	var faces := PackedVector3Array()
	var prev := 0
	for p in ps:
		var pk: int = p
		if pk > prev:
			idx.append_array(_idx0.slice(prev, pk))
			faces.append_array(_faces0.slice(prev, pk))
		prev = pk + 6
	idx.append_array(_idx0.slice(prev))
	faces.append_array(_faces0.slice(prev))
	var mat := _mesh.surface_get_material(0)
	_arrays[Mesh.ARRAY_INDEX] = idx
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
	_mesh.surface_set_material(0, mat)
	_shape.set_faces(faces)

## Клетка сетки, в которой лежит точка
static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x + WORLD_SIZE / 2.0) / CELL), floori((z + WORLD_SIZE / 2.0) / CELL))

## Мировые координаты вершины сетки
static func vert_xz(i: int, j: int) -> Vector2:
	return Vector2(-WORLD_SIZE / 2.0 + i * CELL, -WORLD_SIZE / 2.0 + j * CELL)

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

## Изображение карты для миникарты/большой карты (цвета берутся из вершин рельефа)
func build_map_image(size: int = 512) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var wx := -WORLD_SIZE / 2.0 + (float(x) + 0.5) / size * WORLD_SIZE
			var wz := -WORLD_SIZE / 2.0 + (float(y) + 0.5) / size * WORLD_SIZE
			var hh := height(wx, wz)
			var c: Color
			if hh < 0.0:
				var t := clampf(-hh / 14.0, 0.0, 1.0)
				c = Color(lerpf(70, 20, t) / 255.0, lerpf(160, 70, t) / 255.0, lerpf(190, 120, t) / 255.0)
			else:
				var c2 := _vcol(wx, wz)
				var shade := 0.8 + clampf(hh / 60.0, 0.0, 0.35)
				c = Color(minf(1.0, c2.r * shade), minf(1.0, c2.g * shade), minf(1.0, c2.b * shade))
			img.set_pixel(x, y, c)
	return img

## Цвет рельефа в точке — билинейно по вершинам
func _vcol(x: float, z: float) -> Color:
	var gx := clampf((x + WORLD_SIZE / 2.0) / CELL, 0.0, GRID - 0.001)
	var gz := clampf((z + WORLD_SIZE / 2.0) / CELL, 0.0, GRID - 0.001)
	var i := floori(gx)
	var j := floori(gz)
	var fx := gx - i
	var fz := gz - j
	var a := vcols[j * N + i].lerp(vcols[j * N + i + 1], fx)
	var b := vcols[(j + 1) * N + i].lerp(vcols[(j + 1) * N + i + 1], fx)
	return a.lerp(b, fz)
