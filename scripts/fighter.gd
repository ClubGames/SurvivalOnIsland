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
# тактика (0.19): уворот от прицела и выстрела, стрельба с колена, укрытие за деревом/камнем/стеной
var dodge_skill := 0.55   # насколько охотно уворачивается (0 — никогда)
var dodge_t := 0.0        # идёт рывок в сторону
var dodge_dir := Vector3.ZERO
var dodge_cd := 0.0
var crouch_shoot := false # лучник стреляет с колена (не бегает — но и попасть в него труднее)
var cover_state := ""     # "" | "run" — бежит к укрытию | "hide" — сидит за укрытием
var cover_pt := Vector3.ZERO
var cover_via := Vector3.INF  # обход укрытия: сначала сюда, потом за него
var cover_t := 0.0
var cover_cd := 0.0
var cover_chk := 0.0
var hp_seen := -1.0
var zig := 0.0
var dodges := 0           # для автотеста
var covers := 0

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
	if _tactics(dt, t, tp, d):
		return
	if w["melee"]:
		if reach_d(tp) > w["range"]:
			# к стрелку бегут не по прямой, а зигзагом — так в них труднее попасть
			var goal := tp
			if d > 5.0 and Fighter.is_ranged(t):
				zig += dt
				var side := Vector3(tp.z - position.z, 0, position.x - tp.x).normalized()
				goal += side * sin(zig * 2.3) * minf(3.5, d * 0.3)
			move_to(goal, run_speed, dt, w["range"] * 0.8)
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
			# то перебегает боком, то стреляет с колена
			crouch_shoot = randf() < 0.45
		if crouch_shoot:
			stop()
			pose = "crouch"
		else:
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
			if pose == "crouch":
				acc *= 1.25    # с колена — точнее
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

## Оружие цели стреляет издалека (лук, огнестрел)
static func is_ranged(t) -> bool:
	if not is_instance_valid(t):
		return false
	if t is Player:
		return not bool(Items.WEAPONS.get(t.weapon, {}).get("melee", true))
	if t is NetPlayer:
		return not bool(Items.WEAPONS.get(t.weapon_id, {}).get("melee", true))
	if t is Fighter:
		return not bool(t.w["melee"])
	return false

## Игрок целится прямо в нас (ПКМ, оружие дальнего боя, мы в узком конусе и на виду)
func under_aim(t) -> bool:
	if not (t is Player) or not t.alive or t.ads_k < 0.5 or not Fighter.is_ranged(t):
		return false
	var eye: Vector3 = t.eye_pos()
	var to := chest_pos() - eye
	var dd := to.length()
	if dd < 2.0 or dd > 120.0:
		return false
	var fw: Vector3 = t.forward()
	var lat := (to - fw * to.dot(fw)).length()
	if to.dot(fw) <= 0.0 or lat > 1.3:
		return false
	return game.line_of_sight(eye, chest_pos())

## Рывок в сторону — поперёк линии огня
func start_dodge(from: Vector3) -> bool:
	if dodge_skill <= 0.0 or dodge_cd > 0.0 or climbing or not alive:
		return false
	var away := position - from
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(away.z, 0, -away.x).normalized() * (1.0 if randf() < 0.5 else -1.0)
	# в ту сторону стена или вода — в другую
	for i in 2:
		var p := position + side * 2.5
		var blocked := test_move(global_transform.translated(Vector3(0, 0.3, 0)), side * 2.0)
		if not blocked and game.world.h(p.x, p.z) > 0.25:
			break
		side = -side
	dodge_dir = side
	dodge_t = randf_range(0.4, 0.6)
	dodge_cd = randf_range(1.6, 3.2) / dodge_skill
	crouch_shoot = false
	dodges += 1
	return true

## Выстрел пролетел рядом (или в нас) — шанс увернуться от следующего
func shot_near(from: Vector3) -> void:
	if alive and randf() < 0.75 * dodge_skill:
		start_dodge(from)

## Путь к точке за укрытием: Vector3.INF — по прямой, точка — через неё в обход, (0, -1e9, 0) — не добраться
func _cover_path(p: Vector3) -> Vector3:
	var g = game
	var up := Vector3(0, 0.9, 0)
	var me := position + up
	if _wide_clear(me, p + up):
		return Vector3.INF
	var to := p - position
	to.y = 0.0
	var side := Vector3(to.z, 0, -to.x).normalized()
	# из всех годных точек обхода — самый короткий путь (а не первая попавшаяся: обход дальнего конца стены
	# бывает вдвое длиннее, и пока бежишь — тебя подстрелят)
	var best := Vector3(0, -1e9, 0)
	var best_len := INF
	for k in [2.5, -2.5, 4.5, -4.5, 6.5, -6.5, 8.5, -8.5]:
		var v := position + to * 0.5 + side * float(k)
		var dn: Dictionary = g._ray(v + Vector3(0, 2.6, 0), v - Vector3(0, 3.0, 0), 1)
		if dn.is_empty():
			continue
		v.y = (dn["position"] as Vector3).y
		if absf(v.y - position.y) > 1.2:
			continue
		var plen := position.distance_to(v) + v.distance_to(p)
		if plen >= best_len:
			continue
		if _wide_clear(me, v + up) and _wide_clear(v + up, p + up):
			best = v
			best_len = plen
	return best

## Пройти по прямой: свободен не только луч по центру, но и полоса шириной с тело (иначе NPC цепляется
## плечом за угол стены и застревает, хотя «видит» точку)
func _wide_clear(a: Vector3, b: Vector3) -> bool:
	var g = game
	if not g.line_of_sight(a, b):
		return false
	var d := b - a
	d.y = 0.0
	if d.length() < 0.05:
		return true
	var side := Vector3(d.z, 0, -d.x).normalized() * 0.65
	return g.line_of_sight(a + side, b + side) and g.line_of_sight(a - side, b - side)

## Точка за укрытием от глаз противника: дерево, камень, стена, бугор — недалеко и не навстречу ему
func find_cover(threat_eye: Vector3) -> Vector3:
	var g = game
	var my_d := Vector2(position.x - threat_eye.x, position.z - threat_eye.z).length()
	var best := Vector3.INF
	var bd := INF
	var base := randf() * TAU
	for r in [2.5, 5.0, 8.0, 12.0]:
		for i in 12:
			var a: float = base + TAU * float(i) / 12.0
			var p := position + Vector3(sin(a), 0, cos(a)) * float(r)
			# не бежим навстречу
			var pd := Vector2(p.x - threat_eye.x, p.z - threat_eye.z).length()
			if pd < my_d - 1.5 or pd < 6.0:
				continue
			# земля (или пол) под точкой: не обрыв, не вода, не на крыше
			var down: Dictionary = g._ray(p + Vector3(0, 2.6, 0), p - Vector3(0, 3.0, 0), 1)
			if down.is_empty():
				continue
			p.y = (down["position"] as Vector3).y
			if p.y > position.y + 1.2 or p.y < 0.0:
				continue
			# укрыт: присевшего не видно ни по груди, ни по голове — и с запасом в полметра вбок
			# (у края стены иначе хватит чуть не дойти, чтобы торчать из-за угла)
			var tv := Vector3(p.x - threat_eye.x, 0, p.z - threat_eye.z)
			var sd := Vector3(tv.z, 0, -tv.x).normalized() * 0.5
			var seen := false
			for o: Vector3 in [Vector3.ZERO, sd, -sd]:
				if g.line_of_sight(threat_eye, p + o + Vector3(0, 0.85, 0)) or g.line_of_sight(threat_eye, p + o + Vector3(0, 1.2, 0)):
					seen = true
					break
			if seen:
				continue
			var score: float = float(r) - (pd - my_d) * 0.15
			if score >= bd:
				continue
			# добежать: по прямой или в обход (укрытие обычно как раз между нами и точкой за ним)
			var via := _cover_path(p)
			if via == Vector3(0, -1e9, 0):
				continue
			bd = score
			best = p
			cover_via = via
		if best != Vector3.INF:
			break
	return best

func _threat_eye(t) -> Vector3:
	if t is Player or t is NetPlayer:
		return t.eye_pos()
	return t.head_pos()

## Тактика до обычного боя: уворот, укрытие. true — этот шаг уже занят (бой не нужен)
func _tactics(dt: float, t, tp: Vector3, d: float) -> bool:
	dodge_cd -= dt
	cover_cd -= dt
	# ранили — решаем, прятаться или увернуться
	var hurt := hp_seen >= 0.0 and hp < hp_seen - 0.5
	hp_seen = hp
	if hurt and cover_state == "" and cover_cd <= 0.0 and d > 7.0 and Fighter.is_ranged(t) and (hp < max_hp * 0.6 or not w["melee"]):
		var cp := find_cover(_threat_eye(t))
		cover_cd = randf_range(10.0, 16.0)
		if cp != Vector3.INF:
			cover_pt = cp
			cover_state = "run"
			# время на перебежку — по длине пути (с обходом), с запасом на разгон и повороты
			var plen := position.distance_to(cp) if cover_via == Vector3.INF else position.distance_to(cover_via) + cover_via.distance_to(cp)
			cover_t = 3.0 + plen / maxf(run_speed, 1.0) * 1.6
			covers += 1
			dodge_t = 0.0
	elif hurt and cover_state == "" and dodge_t <= 0.0 and randf() < 0.5 * dodge_skill:
		start_dodge(_threat_eye(t))
	# игрок взял нас на прицел — рывок в сторону (не каждый раз: реакция и характер)
	if dodge_t <= 0.0 and cover_state != "hide" and dodge_cd <= 0.0 and under_aim(t) and randf() < dt * 2.2 * dodge_skill:
		start_dodge(t.eye_pos())
	if dodge_t > 0.0:
		dodge_t -= dt
		aiming = false
		move_to(position + dodge_dir * 3.0, run_speed * 1.3, dt, 0.1)
		face_to(tp, dt, 10.0)
		# корпус кренится в сторону рывка
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		lean_to = clampf(-dodge_dir.dot(right) * 0.35, -0.35, 0.35)
		return true
	if cover_state == "run":
		cover_t -= dt
		aiming = false
		if d < 4.0 or cover_t <= 0.0:
			cover_state = ""
			return false
		if cover_via != Vector3.INF:
			# точку обхода проходим почти точно: срезав угол на метр, можно упереться в ту же стену.
			# Но если от неё до укрытия уже свободно (полоса шириной с тело) — бежим прямо
			var up := Vector3(0, 0.9, 0)
			if position.distance_to(cover_via) < 1.6 and _wide_clear(position + up, cover_pt + up):
				cover_via = Vector3.INF
			elif move_to(cover_via, run_speed, dt, 0.3):
				cover_via = Vector3.INF
			return true
		if move_to(cover_pt, run_speed, dt, 0.35):
			cover_state = "hide"
			cover_t = randf_range(2.5, 5.0)
			cover_chk = 0.4
			stop()
			pose = "crouch"
		return true
	if cover_state == "hide":
		cover_t -= dt
		cover_chk -= dt
		stop()
		pose = "crouch"
		face_to(tp, dt, 6.0)
		aiming = false
		if d < 5.0 or cover_t <= 0.0:
			# подошёл вплотную или пересидели — выходим (лучник постреляет из-за укрытия стоя, ближний — в атаку)
			cover_state = ""
			return false
		if cover_chk <= 0.0:
			cover_chk = 0.5
			if game.line_of_sight(_threat_eye(t), chest_pos()):
				# укрытие больше не прячет (противник обошёл) — лучник отстреливается с колена, ближний ищет другое
				if w["melee"]:
					cover_state = ""
					return false
				crouch_shoot = true
				return false
		return true
	return false
