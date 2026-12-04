class_name Bandit
extends Actor
## Бандит: в банде патрулирует остров или охраняет базу. Стреляет/бьёт игрока, жителей и зомби.

const WEAPONS := {
	"machete": {"melee": true, "damage": 14.0, "range": 1.8, "rate": 0.9},
	"club": {"melee": true, "damage": 11.0, "range": 1.8, "rate": 0.8},
	"pistol": {"melee": false, "damage": 9.0, "range": 38.0, "rate": 1.2, "acc": 0.42, "sound": "pistol"},
	"shotgun": {"melee": false, "damage": 22.0, "range": 16.0, "rate": 2.0, "acc": 0.55, "sound": "shotgun"},
	"rifle": {"melee": false, "damage": 20.0, "range": 70.0, "rate": 2.6, "acc": 0.5, "sound": "rifle"},
}
const POOL := ["machete", "machete", "club", "pistol", "pistol", "pistol", "shotgun", "rifle"]

var wid := "pistol"
var w: Dictionary
var gang = null       # Gang
var guard_pos = null
var speed := 3.0
var run_speed := 5.2
var alert_t := 0.0
var strafe := 1.0
var strafe_t := 0.0

func setup_bandit(g, pos: Vector3, gng, guard = null, force_wid: String = "") -> void:
	wid = force_wid if WEAPONS.has(force_wid) else POOL[randi() % POOL.size()]
	w = WEAPONS[wid]
	setup(g, "bandit", pos, {"hp": 85.0, "weapon": wid})
	gang = gng
	guard_pos = guard
	faction = "bandit"
	strafe = 1.0 if randf() < 0.5 else -1.0

func on_hurt(src: Object) -> void:
	if src != null:
		target = src
		alert_t = 20.0
		if gang != null:
			gang.alert(src)
		else:
			game.alert_guards(src)

func die(src: Object) -> void:
	super.die(src)
	if gang != null:
		gang.members.erase(self)
	game.on_kill(self, src)

func ai(dt: float) -> void:
	var g = game
	aiming = false
	if think <= 0.0:
		think = randf_range(0.45, 0.65)
		var night: bool = g.sky.daylight < 0.4
		for p in g.all_players():
			if not p.alive or (Actor.ok(target) and alert_t > 0.0):
				continue
			var d := dist_to(p.position)
			var rng := (20.0 if night else 38.0) * (0.6 if p.crouching else 1.0)
			if d < rng and g.line_of_sight(head_pos(), p.eye_pos()):
				target = p
				alert_t = 15.0
				if gang != null:
					gang.alert(p)
				else:
					g.alert_guards(p)
		if not Actor.ok(target):
			target = g.find_target(self, ["zombie"], 22.0)
			if target != null:
				alert_t = 8.0
	alert_t -= dt
	if Actor.ok(target) and alert_t > 0.0:
		combat(dt)
		return
	target = null
	if gang != null:
		var slot = gang.slot_for(self)
		var hunting: bool = gang.state == "hunt"
		if slot != null:
			var spd: float = run_speed if hunting else (gang.speed if self == gang.leader() else gang.speed * 1.25)
			move_to(slot, spd, dt, 0.3 if hunting else 0.7)
		else:
			stop()
	elif guard_pos != null:
		if move_to(guard_pos, 2.0, dt, 1.0):
			stop()
			yaw += sin(g.elapsed * 0.3 + id) * dt * 0.4

func combat(dt: float) -> void:
	var g = game
	var t = target
	var tp: Vector3 = t.position
	var d := dist_to(tp)
	if w["melee"]:
		if d > w["range"]:
			move_to(tp, run_speed, dt, w["range"] * 0.8)
		else:
			stop()
			face_to(tp, dt)
			if cool <= 0.0:
				cool = w["rate"]
				attack_anim = 1.0
				g.sound_at("swing", position, 0.1)
				set_pending(0.22, func():
					if alive and Actor.ok(t) and dist_to(t.position) < float(w["range"]) + 0.6:
						g.damage_actor(t, w["damage"], self, Vector3.ZERO)
				)
		return
	var ideal := minf(float(w["range"]) * 0.55, 18.0)
	var eye := head_pos()
	var is_pl: bool = t is Player or t is NetPlayer
	var t_eye: Vector3 = t.eye_pos() if is_pl else t.chest_pos()
	var los: bool = g.line_of_sight(eye, t_eye)
	if d > float(w["range"]) * 0.9 or not los:
		move_to(tp, run_speed, dt, 3.0)
	elif d < ideal * 0.5:
		var away := position - tp
		away.y = 0
		move_to(position + away.normalized() * 5.0, speed, dt, 0.3)
		face_to(tp, dt)
	else:
		strafe_t -= dt
		if strafe_t <= 0.0:
			strafe *= -1.0
			strafe_t = randf_range(1.5, 3.5)
		var a := atan2(tp.x - position.x, tp.z - position.z) + PI / 2.0 * strafe
		move_to(Vector3(position.x + sin(a) * 3.0, 0, position.z + cos(a) * 3.0), speed * 0.6, dt, 0.2)
		face_to(tp, dt, 12.0)
	if los and d < float(w["range"]):
		aiming = true
		if cool <= 0.0:
			cool = float(w["rate"]) * randf_range(0.8, 1.4)
			var muzzle := chest_pos() + Vector3(sin(yaw) * 0.6, 0.2, cos(yaw) * 0.6)
			g.fx_net("flash", [muzzle])
			g.sound_at(w["sound"], position, 0.04)
			var acc: float = float(w["acc"]) * (1.0 - d / (float(w["range"]) * 1.3))
			if is_pl:
				if t.speed_now > 5.0:
					acc *= 0.6
				if t.crouching:
					acc *= 0.8
			var hit := randf() < acc
			var miss := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.7), randf_range(-1, 1))
			var end := t_eye + Vector3(0, -0.3, 0) if hit else t_eye + miss
			g.fx_net("tracer", [muzzle, end])
			if hit:
				g.damage_actor(t, float(w["damage"]) * randf_range(0.8, 1.2), self, Vector3.ZERO)
			elif t == g.player and d < 30.0:
				g.hud.flash_near_miss()
