class_name Fighter
extends Actor
## Боец с оружием: общая основа бандитов и деревенской стражи.
## Холодное оружие (дубина, мачете, меч) и лук — огнестрела у NPC больше нет.

const WEAPONS := {
	"machete": {"melee": true, "damage": 14.0, "range": 1.8, "rate": 0.9},
	"club": {"melee": true, "damage": 11.0, "range": 1.8, "rate": 0.8},
	"sword": {"melee": true, "damage": 17.0, "range": 2.0, "rate": 0.95},
	"bow": {"melee": false, "damage": 13.0, "range": 42.0, "rate": 1.9, "acc": 0.5, "sound": "bow", "arrow": true},
}

var wid := "club"
var w: Dictionary = WEAPONS["club"]
var speed := 3.0
var run_speed := 5.2
var alert_t := 0.0
var strafe := 1.0
var strafe_t := 0.0
var dmg_k := 1.0          # множитель урона (исследования бандитов)
var range_k := 1.0        # множитель дальности лука

## Оружие из старых сохранений (пистолеты и т. п.) заменяется на лук
static func fix_wid(id: String, fallback: String = "bow") -> String:
	return id if WEAPONS.has(id) else fallback

func set_wid(id: String) -> void:
	wid = fix_wid(id)
	w = WEAPONS[wid]

func wrange() -> float:
	return float(w["range"]) * (range_k if not w["melee"] else 1.0)

## Бой с текущей целью: ближний — подбегаем и бьём; лук — держим дистанцию, стрейфим и стреляем
func combat(dt: float) -> void:
	var g = game
	var t = target
	var tp: Vector3 = t.position
	var d := dist_to(tp)
	if w["melee"]:
		if reach_d(tp) > w["range"]:
			move_to(tp, run_speed, dt, w["range"] * 0.8)
		else:
			stop()
			face_to(tp, dt)
			if cool <= 0.0:
				cool = w["rate"]
				attack_anim = 1.0
				g.sound_at("swing", position, 0.1)
				set_pending(0.22, func():
					if alive and Actor.ok(t) and reach_d(t.position) < float(w["range"]) + 0.6:
						g.damage_actor(t, float(w["damage"]) * dmg_k, self, Vector3.ZERO)
				)
		return
	var rng := wrange()
	var ideal := minf(rng * 0.55, 18.0)
	var eye := head_pos()
	var is_pl: bool = t is Player or t is NetPlayer
	var t_eye: Vector3 = t.eye_pos() if is_pl else t.chest_pos()
	var los: bool = g.line_of_sight(eye, t_eye)
	if d > rng * 0.9 or not los:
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
		move_to(Vector3(position.x + sin(a) * 3.0, position.y, position.z + cos(a) * 3.0), speed * 0.6, dt, 0.2)
		face_to(tp, dt, 12.0)
	if los and d < rng:
		aiming = true
		if cool <= 0.0:
			cool = float(w["rate"]) * randf_range(0.8, 1.4)
			var muzzle := chest_pos() + Vector3(sin(yaw) * 0.6, 0.25, cos(yaw) * 0.6)
			g.sound_at(w["sound"], position, 0.06)
			var acc: float = float(w["acc"]) * (1.0 - d / (rng * 1.3))
			if is_pl:
				if t.speed_now > 5.0:
					acc *= 0.6
				if t.crouching:
					acc *= 0.8
			var hit := randf() < acc
			var miss := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.5), randf_range(-1, 1)) * (0.9 + d * 0.03)
			var aim_at := t_eye + Vector3(0, -0.3, 0)
			if not hit:
				aim_at += miss
			elif t is CharacterBody3D:
				# упреждение: стрела летит заметное время — целимся туда, где цель будет
				var tv: Vector3 = (t as CharacterBody3D).velocity
				aim_at += Vector3(tv.x, 0.0, tv.z) * (muzzle.distance_to(aim_at) / Arrows.NPC_SPEED)
			# настоящая стрела (Arrows): летит по дуге, урон — при попадании. Клиентам — такая же стрела для вида
			var vel := Arrows.aim_vel(muzzle, aim_at, Arrows.NPC_SPEED)
			var dmg := float(w["damage"]) * dmg_k * randf_range(0.8, 1.2)
			g.arrows.shoot(muzzle, vel, {"src": self, "dmg": dmg, "auth": true})
			if g.net.mode == "host":
				g.net.send_fx("arrow", [muzzle, vel, false])
			if not hit and t == g.player and d < 30.0:
				g.hud.flash_near_miss()
