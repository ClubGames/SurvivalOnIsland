class_name Zombie
extends Actor
## Зомби: вылезает из земли ночью, сгорает на солнце

var speed := 3.0
var damage := 6.0
var state := "rising"
var rise_t := 0.0
var groan_t := 3.0
var burn_mat: StandardMaterial3D
var wall: Dictionary = {}     # постройка, которую ломает зомби
var wall_chk := 0.0
var brute := false          # громила: медленный, живучий, ломает даже камень
var fire_t := 0.0           # подожжён факелом (секунды)
var siege_t := 0.0          # сколько бьёт одну прочную стену
var detour_t := 0.0         # обходит дом в поисках слабого места
var detour_dir := 1.0
var horde := false            # орда кровавой луны
var horde_goal = null         # Vector3: идёт ломать базу игроков, пока рядом нет живых целей
var goal_b: Dictionary = {}   # деталь базы, за которую взялась орда

func setup_zombie(g, pos: Vector3, day: int) -> void:
	setup(g, "zombie", pos, {"hp": 55.0 + day * 6.0})
	faction = "zombie"
	speed = 2.6 + randf() * 0.9 + minf(1.2, day * 0.12)
	damage = 6.0 + mini(8, floori(day * 0.8))
	y_offset = -1.9
	pose = "zombie"
	groan_t = randf_range(2.0, 8.0)
	collision_layer = 0
	game.sound_at("rise", position, 0.06)

## Громила: в 3 раза живучее, медленнее, бьёт сильнее, а по постройкам — в BRUTE_SIEGE раз
func make_brute() -> void:
	brute = true
	max_hp *= 3.2
	hp = max_hp
	speed *= 0.72
	damage *= 1.5
	model.scale = Vector3(1.42, 1.32, 1.42)

## Удар факелом поджигает мертвеца
func ignite(t: float) -> void:
	if not alive:
		return
	fire_t = maxf(fire_t, t)
	if not burning:
		burning = true
		on_burn_fx()
	game.sound_at("burn", position, 0.05)

func ai(dt: float) -> void:
	var g = game
	if state == "rising":
		rise_t += dt
		y_offset = -1.9 + minf(1.0, rise_t / 2.2) * 1.9
		if randf() < 0.5:
			g.fx.dirt(position, 2)
		if rise_t >= 2.2:
			state = "hunt"
			y_offset = 0.0
			collision_layer = 2
		return
	# солнце сжигает зомби; подожжённый факелом горит несколько секунд
	fire_t = maxf(0.0, fire_t - dt)
	if g.sky.daylight > 0.3 or fire_t > 0.0:
		if not burning:
			burning = true
			on_burn_fx()
			g.sound_at("burn", position, 0.05)
		g.fx.fire(position, 2)
		hp -= dt * (10.0 + maxf(g.sky.daylight, 0.0) * 18.0 if g.sky.daylight > 0.3 else 9.0)
		if hp <= 0.0:
			die(null)
			return
	groan_t -= dt
	if groan_t <= 0.0:
		groan_t = randf_range(4.0, 12.0)
		g.sound_at("groan", position, 0.08, 0.5)
	if think <= 0.0:
		think = randf_range(0.4, 0.7)
		var march: bool = horde_goal is Vector3
		target = g.find_target(self, ["player", "villager", "bandit", "guard"], 22.0 if march else 45.0)
		if target == null and not march:
			target = g.find_target(self, ["player"], 200.0 if horde else 90.0)
	if not Actor.ok(target) and horde_goal is Vector3:
		_march(dt)
		return
	if Actor.ok(target):
		var t = target
		var tp: Vector3 = t.position
		var d := reach_d(tp)
		var hd := dist_to(tp)   # по горизонтали: постройку на пути ломаем, даже если цель на втором этаже
		# обход: каменная стена не поддалась — идём вдоль дома искать дверь, окно или деревянную стену
		if detour_t > 0.0:
			detour_t -= dt
			var to := Vector3(tp.x - position.x, 0, tp.z - position.z).normalized()
			var side := Vector3(-to.z, 0, to.x) * detour_dir
			move_to(position + side * 3.0 + to * 0.6, speed, dt, 0.3, true)
			return
		# дорогу преграждает постройка — ломаем её
		wall_chk -= dt
		if hd > 1.3 and hd < 40.0 and wall_chk <= 0.0:
			wall_chk = 0.3
			var nw: Dictionary = g.build_in_way(self, tp)
			if not is_same(nw, wall):
				siege_t = 0.0
			wall = nw
		if hd > 1.3 and not wall.is_empty() and not wall.get("removed", false):
			stop()
			face_to(tp, dt)
			siege_t += dt
			# обычный мертвец у камня долго не стоит, у дерева — дольше; громила ломает до конца
			var patience := 1.0e9
			if not brute:
				if Building.is_stone_like(wall):
					patience = 14.0 + float(id % 5) * 2.0
				elif String(wall["tier"]) == "wood" and String(wall["piece"]) != "door":
					patience = 45.0 + float(id % 4) * 5.0
			if siege_t > patience:
				siege_t = 0.0
				detour_t = randf_range(4.0, 7.0)
				detour_dir = -detour_dir if randf() < 0.5 else detour_dir
				wall = {}
				return
			if cool <= 0.0:
				cool = 1.7 if brute else 1.5
				attack_anim = 1.0
				var wb: Dictionary = wall
				set_pending(0.3, func():
					if alive and not wb.get("removed", false):
						g.damage_build(wb, damage, brute, "", position)
				)
			return
		if d > 1.3:
			move_to(tp, speed * 1.2 if burning else speed, dt, 1.2, true)
		else:
			stop()
			face_to(tp, dt)
			if cool <= 0.0:
				cool = 1.3
				attack_anim = 1.0
				set_pending(0.25, func():
					if alive and Actor.ok(t) and reach_d(t.position) < 1.9:
						g.damage_actor(t, damage, self, Vector3.ZERO)
				)
	else:
		stop()

## Орда кровавой луны идёт к базе: ломает всё на пути, у цели берётся за ближайшую деталь
func _march(dt: float) -> void:
	var g = game
	var hg: Vector3 = horde_goal
	if dist_to(hg) < 3.0:
		# у цели: берёмся за ближайшую деталь базы, сломали — за следующую
		if goal_b.is_empty() or goal_b.get("removed", false):
			goal_b = g.nearest_build(position, 30.0)
			if goal_b.is_empty():
				horde_goal = null     # базы больше нет — охотимся на игроков
				return
			var np: Vector3 = goal_b.get("pos", goal_b["base"])
			horde_goal = Vector3(np.x, position.y, np.z)
			hg = horde_goal
		if dist_to(hg) < 3.0:
			wall = goal_b
	else:
		wall_chk -= dt
		if wall_chk <= 0.0:
			wall_chk = 0.3
			wall = g.build_in_way(self, hg)
	if not wall.is_empty() and not wall.get("removed", false):
		stop()
		face_to(hg, dt)
		if cool <= 0.0:
			cool = 1.7 if brute else 1.5
			attack_anim = 1.0
			var wb: Dictionary = wall
			set_pending(0.3, func():
				if alive and not wb.get("removed", false):
					g.damage_build(wb, damage, brute, "", position)
			)
		return
	move_to(hg, speed * 1.2 if burning else speed, dt, 1.0, true)

func die(src: Object) -> void:
	super.die(src)
	game.sound_at("groan", position, 0.08, 0.5, 5.0)
	game.on_kill(self, src)

func on_burn_fx() -> void:
	burn_mat = StandardMaterial3D.new()
	burn_mat.albedo_color = Color(1, 0.3, 0, 0.35)
	burn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	burn_mat.emission_enabled = true
	burn_mat.emission = Color(1, 0.35, 0)
	burn_mat.emission_energy_multiplier = 1.5
	model.set_overlay(burn_mat)
