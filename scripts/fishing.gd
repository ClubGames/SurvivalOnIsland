class_name Fishing
extends RefCounted
## Рыбалка удочкой: ЛКМ, глядя на воду, — заброс; поплавок качается на волнах, иногда «дёргается» (ложная поклёвка).
## Когда поплавок уходит под воду — клюёт: ЛКМ в течение ~1,3 с — подсечка и улов, иначе рыба срывается.
## ЛКМ до поклёвки сматывает леску. В глубокой воде, на рассвете и на закате клюёт чаще и попадается ценнее.

const MAX_CAST := 20.0
const MIN_CAST := 3.0
const BITE_WINDOW := 1.3
const SURF := 0.0            # видимая поверхность моря (плоскость воды на y = 0)

var player
var game
var state := "idle"          # idle | cast | wait | bite
var pos := Vector3.ZERO      # где поплавок
var from := Vector3.ZERO
var t := 0.0
var wait_t := 0.0
var bite_t := 0.0
var nibble_t := 0.0
var dip := 0.0
var deep := false
var cave_lake := false       # 0.33: заброс в подземное озеро — там ловится слепая рыба
var bobber: Node3D
var line: MeshInstance3D
var imesh: ImmediateMesh

func _init(p) -> void:
	player = p
	game = p.game

func _ensure_nodes() -> void:
	if bobber != null:
		return
	bobber = Node3D.new()
	var red := Tex.color_mat(Color(0.9, 0.12, 0.08), {"roughness": 0.4})
	var white := Tex.color_mat(Color(0.95, 0.95, 0.92), {"roughness": 0.4})
	var top := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.08
	sm.height = 0.16
	top.mesh = sm
	top.material_override = red
	top.position.y = 0.05
	bobber.add_child(top)
	var bot := MeshInstance3D.new()
	var sm2 := SphereMesh.new()
	sm2.radius = 0.07
	sm2.height = 0.12
	bot.mesh = sm2
	bot.material_override = white
	bot.position.y = -0.02
	bobber.add_child(bot)
	var stick := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.01
	cm.bottom_radius = 0.01
	cm.height = 0.14
	stick.mesh = cm
	stick.material_override = red
	stick.position.y = 0.16
	bobber.add_child(stick)
	bobber.visible = false
	game.game3d.add_child(bobber)
	imesh = ImmediateMesh.new()
	line = MeshInstance3D.new()
	line.mesh = imesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.95, 0.95, 0.92, 0.9)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	line.material_override = lm
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.visible = false
	game.game3d.add_child(line)

## Кончик удилища в мире (у вьюмодели есть маркер Tip)
func tip_pos() -> Vector3:
	if player.vm != null and player.vm.item != null:
		var tip: Node3D = player.vm.item.find_child("Tip", true, false)
		if tip != null:
			return tip.global_position
	return player.eye_pos() + player.forward() * 1.4 + Vector3(0, 0.3, 0)

## Точка заброса: где луч взгляда встречает воду (или до 12 м вперёд, если смотрим вдаль)
func aim_point() -> Vector3:
	var eye: Vector3 = player.eye_pos()
	var fwd: Vector3 = player.forward()
	var wy: float = SURF
	var p := Vector3.INF
	# 0.33: подземное озеро в пещере — своя поверхность воды выше моря
	if fwd.y < -0.04:
		for c in game.world.caves:
			var lk: Dictionary = c.get("lake", {})
			if lk.is_empty():
				continue
			var kl := (float(lk["y"]) - eye.y) / fwd.y
			if kl <= 0.0 or eye.y - float(lk["y"]) > 4.0:      # 0.34: озеро под землёй — с поверхности над ним не забросить
				continue
			var lp := eye + fwd * kl
			var ld := Vector2(lp.x - eye.x, lp.z - eye.z).length()
			if Vector2(lp.x - float(lk["x"]), lp.z - float(lk["z"])).length() < float(lk["r"]) - 0.3 and ld >= 1.2 and ld <= MAX_CAST:
				return Vector3(lp.x, float(lk["y"]), lp.z)
	if fwd.y < -0.04:
		var k := (wy - eye.y) / fwd.y
		if k > 0.0:
			p = eye + fwd * k
	if p == Vector3.INF or Vector2(p.x - eye.x, p.z - eye.z).length() > MAX_CAST:
		var flat := Vector3(fwd.x, 0, fwd.z).normalized()
		p = Vector3(eye.x, wy, eye.z) + flat * 12.0
	var d := Vector2(p.x - eye.x, p.z - eye.z).length()
	if d < MIN_CAST or d > MAX_CAST + 0.5:
		return Vector3.INF
	if game.world.h(p.x, p.z) > wy - 0.6:
		return Vector3.INF
	return Vector3(p.x, wy, p.z)

func click() -> void:
	match state:
		"idle":
			try_cast()
		"bite":
			_catch()
		_:
			game.hud.message("Вы смотали леску", "info")
			cancel()

func try_cast() -> bool:
	if player.swimming:
		game.hud.message("Рыбачить можно только с берега или причала", "warn")
		return false
	var p := aim_point()
	if p == Vector3.INF:
		game.hud.message("Забросьте в воду: посмотрите на воду не дальше %d м" % int(MAX_CAST), "warn")
		return false
	cast_to(p)
	return true

func cast_to(p: Vector3) -> void:
	_ensure_nodes()
	from = tip_pos()
	pos = p
	t = 0.0
	state = "cast"
	deep = game.world.h(p.x, p.z) < SURF - 3.5
	cave_lake = p.y > SURF + 0.5 and not Caves.lake_at(game.world, p.x, p.z).is_empty()
	player.vm.play("swing", 0.7)
	game.sfx.play("swing", 0.6)
	bobber.visible = true
	line.visible = true
	bobber.global_position = from

func _new_wait() -> void:
	var w := randf_range(5.0, 15.0)
	if deep:
		w *= 0.75
	var h: float = game.hour
	if (h >= 5.0 and h < 8.5) or (h >= 18.0 and h < 21.0):
		w *= 0.7
	wait_t = w
	nibble_t = randf_range(1.5, 4.0)
	state = "wait"

func cancel() -> void:
	state = "idle"
	if bobber != null:
		bobber.visible = false
		line.visible = false

func _catch() -> void:
	var loot: Dictionary = Items.roll_loot("fish_cave" if cave_lake else ("fish_deep" if deep else "fish"))
	var names: Array = []
	var spill := {}
	for id in loot:
		var left: int = player.give(String(id), int(loot[id]), true)
		if left > 0:
			spill[id] = left
		names.append("%s ×%d" % [Items.item_name(String(id)), int(loot[id])])
		game.hud.pickup(String(id), int(loot[id]))
	if loot.has("raw_fish") or loot.has("cave_fish"):
		game.stats["fish"] = int(game.stats.get("fish", 0)) + 1
	game.sfx.play("reel")
	player.wear_held(2.0)   # удочка изнашивается: ~40 уловов
	game.sfx.play("splash", 0.7)
	game.fx.impact(pos, Color(0.75, 0.88, 0.95), 10)
	game.hud.message("Улов: " + ", ".join(names), "good")
	if not spill.is_empty():
		game.drop_bag(player.position, spill, "Улов")
		game.hud.message("Инвентарь полон — улов лежит в сумке у ваших ног", "warn")
	player.vm.play("use", 0.6)
	cancel()

func tick(dt: float) -> void:
	if state == "idle":
		return
	if not player.alive or player.held_id != "fishing_rod" or player.swimming \
			or Vector2(pos.x - player.position.x, pos.z - player.position.z).length() > MAX_CAST + 6.0:
		cancel()
		return
	var tip := tip_pos()
	var bp := pos
	match state:
		"cast":
			t += dt / 0.55
			var k := minf(1.0, t)
			bp = from.lerp(pos, k) + Vector3(0, sin(k * PI) * 2.2, 0)
			if k >= 1.0:
				game.sfx.play("splash", 0.5)
				game.fx.impact(pos, Color(0.75, 0.88, 0.95), 6)
				_new_wait()
		"wait":
			wait_t -= dt
			nibble_t -= dt
			dip = maxf(0.0, dip - dt * 3.0)
			if nibble_t <= 0.0:
				# ложная поклёвка: поплавок дёргается, но рано
				nibble_t = randf_range(2.0, 5.0)
				dip = 0.35
			if wait_t <= 0.0:
				state = "bite"
				bite_t = BITE_WINDOW
				game.sfx.play("splash", 0.9)
				game.fx.impact(pos, Color(0.75, 0.88, 0.95), 12)
				game.hud.message("Клюёт! Жмите ЛКМ, чтобы подсечь!", "good")
				player.vm.kick = 0.6
			bp = pos + Vector3(0, sin(game.elapsed * 2.2) * 0.025 - dip * 0.06, 0)
		"bite":
			bite_t -= dt
			bp = pos + Vector3(sin(game.elapsed * 30.0) * 0.03, -0.12, 0)
			if bite_t <= 0.0:
				game.hud.message("Рыба сорвалась…", "warn")
				_new_wait()
	bobber.global_position = bp
	_draw_line(tip, bp + Vector3(0, 0.15, 0))

## Леса — тонкая лента, развёрнутая к камере (линия в 1 пиксель почти не видна), с провисом
func _draw_line(a: Vector3, b: Vector3) -> void:
	imesh.clear_surfaces()
	imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var sag := 0.25 if state != "bite" else 0.02
	var cam: Vector3 = player.eye_pos()
	var n := 16
	for i in n + 1:
		var k := float(i) / float(n)
		var p := a.lerp(b, k) + Vector3(0, -sin(k * PI) * sag * a.distance_to(b) * 0.08, 0)
		var along := (b - a).normalized()
		var side := along.cross(p - cam).normalized()
		var w := lerpf(0.0025, 0.012, k)     # у камеры тоньше, вдали шире — на экране толщина почти одна
		imesh.surface_add_vertex(p - side * w)
		imesh.surface_add_vertex(p + side * w)
	imesh.surface_end()
