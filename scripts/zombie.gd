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
	# солнце сжигает зомби
	if g.sky.daylight > 0.3:
		if not burning:
			burning = true
			on_burn_fx()
			g.sound_at("burn", position, 0.05)
		g.fx.fire(position, 2)
		hp -= dt * (10.0 + g.sky.daylight * 18.0)
		if hp <= 0.0:
			die(null)
			return
	groan_t -= dt
	if groan_t <= 0.0:
		groan_t = randf_range(4.0, 12.0)
		g.sound_at("groan", position, 0.08, 0.5)
	if think <= 0.0:
		think = randf_range(0.4, 0.7)
		target = g.find_target(self, ["player", "villager", "bandit", "guard"], 45.0)
		if target == null:
			target = g.find_target(self, ["player"], 90.0)
	if Actor.ok(target):
		var t = target
		var tp: Vector3 = t.position
		var d := dist_to(tp)
		# дорогу преграждает постройка — ломаем её
		wall_chk -= dt
		if d > 1.3 and d < 40.0 and wall_chk <= 0.0:
			wall_chk = 0.3
			wall = g.build_in_way(self, tp)
		if d > 1.3 and not wall.is_empty() and not wall.get("removed", false):
			stop()
			face_to(tp, dt)
			if cool <= 0.0:
				cool = 1.5
				attack_anim = 1.0
				var wb: Dictionary = wall
				set_pending(0.3, func():
					if alive and not wb.get("removed", false):
						g.damage_build(wb, damage)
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
					if alive and Actor.ok(t) and dist_to(t.position) < 1.9:
						g.damage_actor(t, damage, self, Vector3.ZERO)
				)
	else:
		stop()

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
