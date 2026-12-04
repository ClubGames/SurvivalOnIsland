class_name Zombie
extends Actor
## Зомби: вылезает из земли ночью, сгорает на солнце

var speed := 3.0
var damage := 6.0
var state := "rising"
var rise_t := 0.0
var groan_t := 3.0
var burn_mat: StandardMaterial3D

func setup_zombie(g, pos: Vector3, day: int) -> void:
	setup(g, "zombie", pos, {"hp": 55.0 + day * 6.0})
	faction = "zombie"
	speed = 2.6 + randf() * 0.9 + minf(1.2, day * 0.12)
	damage = 6.0 + mini(8, floori(day * 0.8))
	y_offset = -1.9
	pose = "zombie"
	groan_t = randf_range(2.0, 8.0)
	collision_layer = 0
	game.sfx.at("rise", dist_to(game.player.position), 0.06)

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
			burn_mat = StandardMaterial3D.new()
			burn_mat.albedo_color = Color(1, 0.3, 0, 0.35)
			burn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			burn_mat.emission_enabled = true
			burn_mat.emission = Color(1, 0.35, 0)
			burn_mat.emission_energy_multiplier = 1.5
			model.set_overlay(burn_mat)
			g.sfx.at("burn", dist_to(g.player.position), 0.05)
		g.fx.fire(position, 2)
		hp -= dt * (10.0 + g.sky.daylight * 18.0)
		if hp <= 0.0:
			die(null)
			return
	groan_t -= dt
	if groan_t <= 0.0:
		groan_t = randf_range(4.0, 12.0)
		g.sfx.at("groan", dist_to(g.player.position), 0.08, 0.5)
	if think <= 0.0:
		think = randf_range(0.4, 0.7)
		target = g.find_target(self, ["player", "villager", "bandit"], 45.0)
		if target == null and dist_to(g.player.position) < 90.0 and g.player.alive:
			target = g.player
	if Actor.ok(target):
		var t = target
		var tp: Vector3 = t.position
		var d := dist_to(tp)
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
	game.sfx.at("groan", dist_to(game.player.position) + 5.0, 0.08, 0.5)
	game.on_kill(self, src)
