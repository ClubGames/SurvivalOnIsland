class_name Guard
extends Fighter
## Деревенская стража: лучники и мечники. Стоят на постах и обходят деревню,
## отгоняют зомби и бандитов, по тревоге жители прячутся по домам. Игрока не трогают.

const MAX_CHASE := 42.0     # дальше от центра деревни за врагом не бегут

var village: Dictionary
var post := Vector3.ZERO
var patrol := false          # обходит деревню по кругу
var patrol_goal = null
var patrol_wait := 0.0
var title := ""

func setup_guard(g, v: Dictionary, p: Vector3, weapon_id: String, walks: bool = false) -> void:
	set_wid(weapon_id if WEAPONS.has(weapon_id) else "bow")
	setup(g, "guard", p, {"hp": 110.0, "weapon": wid})
	dodge_skill = 0.5
	village = v
	post = p
	patrol = walks
	faction = "guard"
	speed = 2.8
	run_speed = 5.0
	strafe = 1.0 if randf() < 0.5 else -1.0
	title = "Стражник-лучник" if wid == "bow" else "Стражник-мечник"

func center() -> Vector3:
	return Vector3(float(village["x"]), 0, float(village["z"]))

func on_hurt(src: Object) -> void:
	if src != null and is_instance_valid(src) and src.get("faction") != null and (src.faction == "zombie" or src.faction == "bandit"):
		target = src
		alert_t = 15.0
		game.village_alarm(village, src)

func die(src: Object) -> void:
	super.die(src)
	game.on_kill(self, src)

func ai(dt: float) -> void:
	var g = game
	aiming = false
	if think <= 0.0:
		think = randf_range(0.4, 0.6)
		var night: bool = g.sky.daylight < 0.4
		if not Actor.ok(target) or alert_t <= 0.0:
			var t = g.find_target(self, ["zombie", "bandit"], 22.0 if night else 34.0)
			if t != null and Vector2(t.position.x - village["x"], t.position.z - village["z"]).length() < MAX_CHASE + 8.0 \
					and (dist_to(t.position) < 10.0 or g.line_of_sight(head_pos(), t.chest_pos())):
				target = t
				alert_t = 10.0
				g.village_alarm(village, t)
	alert_t -= dt
	if Actor.ok(target) and alert_t > 0.0:
		var tp: Vector3 = target.position
		if Vector2(tp.x - village["x"], tp.z - village["z"]).length() > MAX_CHASE + 12.0:
			target = null
		else:
			combat(dt)
			return
	target = null
	var goal := post
	if patrol:
		# обход: от поста к посту и между домами
		if patrol_goal == null:
			patrol_wait -= dt
			stop()
			if patrol_wait <= 0.0:
				var pts: Array = (village.get("guardPosts", []) as Array) + (village.get("homePoints", []) as Array)
				if not pts.is_empty():
					patrol_goal = pts[randi() % pts.size()]
		elif move_to(patrol_goal, speed * 0.55, dt, 1.2):
			patrol_goal = null
			patrol_wait = randf_range(3.0, 8.0)
		return
	if move_to(goal, 2.0, dt, 0.8):
		stop()
		# смотрим наружу, от центра деревни
		var c2 := center()
		var out := atan2(position.x - c2.x, position.z - c2.z)
		yaw += Actor.wrap_angle(out + sin(g.elapsed * 0.25 + id) * 0.6 - yaw) * minf(1.0, dt * 2.0)
