class_name Companion
extends Fighter
## Стражник-компаньон (0.16): нанимается в деревне, где вас считают «Другом» или «Героем».
## Ходит за хозяином, бьёт зомби, бандитов и зверей, которые на него нападают, а если хозяин ранен
## и врагов рядом нет — поднимает его на ноги. По [E] — «стой здесь» / «за мной».
## Вне боя понемногу лечится. Отстал больше чем на 80 м — догоняет (появляется за спиной).
## Живёт у хозяина партии (или в одиночной игре); хозяин стражника — игрок по имени.

const HP := 130.0
const FOLLOW_D := 3.2
const TELEPORT_D := 80.0
const GUARD_R := 28.0        # с врагами дальше этого от хозяина (или точки «стой») не связывается
const REVIVE_T := 4.0
const HEAL := 2.0            # здоровья в секунду вне боя

var owner_name := ""
var mode := "follow"         # follow | stay
var stay_pos := Vector3.ZERO
var title := ""
var vname := ""              # деревня, где нанят
var calm_t := 0.0
var revive_t := 0.0
var own_puppet := false      # у гостя: это мой стражник

func setup_companion(g, pos: Vector3, weapon_id: String, owner: String, nm: String, village_name: String) -> void:
	set_wid(weapon_id)
	setup(g, "guard", pos, {"hp": HP, "weapon": wid})
	faction = "guard"
	dodge_skill = 0.4
	speed = 3.4
	run_speed = 6.6
	strafe = 1.0 if randf() < 0.5 else -1.0
	owner_name = owner
	vname = village_name
	display_name = nm
	stay_pos = position
	title = "Стражник %s" % nm

## Игрок, которому служит (свой игрок, гость по имени или null, если хозяин не в игре)
func leader():
	return game.player_by_name(owner_name)

func is_interactable() -> bool:
	if not alive:
		return false
	if net_puppet:
		return own_puppet
	var L = leader()
	return L != null and L == game.player

## Флаг снимка 16 — стоит на месте («стой здесь»)
func net_flags() -> int:
	var f := super.net_flags()
	if mode == "stay":
		f |= 16
	return f

func net_flag_state(flags: int) -> void:
	mode = "stay" if (flags & 16) != 0 else "follow"

## Приказ хозяина: стоять или идти следом. Возвращает текст ответа
func order() -> String:
	if mode == "follow":
		mode = "stay"
		stay_pos = position
		return "%s: «Стою здесь, никого не пропущу.»" % display_name
	mode = "follow"
	return "%s: «Иду за тобой.»" % display_name

func on_hurt(src: Object) -> void:
	if src != null and is_instance_valid(src) and src.get("faction") != null and src.faction != "guard" and src.faction != "villager" and src.faction != "trader":
		if src is Player or src is NetPlayer:
			return
		target = src
		alert_t = 10.0
		calm_t = 0.0

func take_damage(amount: float, source: Object, dir: Vector3) -> void:
	# игроки своего стражника не ранят
	if source is Player or source is NetPlayer:
		return
	super.take_damage(amount, source, dir)

func die(src: Object) -> void:
	super.die(src)
	game.on_kill(self, src)

func _horiz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Зверь, который нападает на хозяина или на меня
func _hostile_animal(anchor: Vector3, L) -> Object:
	var best: Object = null
	var bd := GUARD_R
	for a in game.actors:
		if not is_instance_valid(a) or not (a is Animal) or not a.alive or a.removed or a.species == "deer":
			continue
		if not Actor.ok(a.target) or a.alert_t <= 0.0:
			continue
		if a.target != self and a.target != L:
			continue
		var d := _horiz(a.position, anchor)
		if d < bd:
			bd = d
			best = a
	return best

func ai(dt: float) -> void:
	var g = game
	aiming = false
	var L = leader()
	if L != null and not L.alive:
		L = null
	var follow: bool = mode == "follow" and L != null
	var anchor: Vector3 = L.position if follow else stay_pos
	if think <= 0.0:
		think = randf_range(0.3, 0.5)
		if not Actor.ok(target) or alert_t <= 0.0:
			var t = g.find_target(self, ["zombie", "bandit"], 30.0)
			if t != null and _horiz(t.position, anchor) > GUARD_R:
				t = null
			if t == null:
				t = _hostile_animal(anchor, L)
			if t != null and (dist_to(t.position) < 10.0 or g.line_of_sight(head_pos(), t.chest_pos())):
				target = t
				alert_t = 8.0
	alert_t -= dt
	if Actor.ok(target) and alert_t > 0.0:
		if _horiz(target.position, anchor) > GUARD_R + 12.0:
			target = null
		else:
			calm_t = 0.0
			revive_t = 0.0
			combat(dt)
			return
	target = null
	calm_t += dt
	if calm_t > 6.0 and hp < max_hp:
		hp = minf(max_hp, hp + HEAL * dt)
	# хозяин ранен — поднимаем
	if L != null and L.downed and dist_to(L.position) < 40.0:
		if reach_d(L.position) > 1.3:
			revive_t = 0.0
			move_to(L.position, run_speed, dt, 1.0)
			return
		stop()
		face_to(L.position, dt)
		pose = "sit"     # присел над раненым
		revive_t += dt
		if revive_t >= REVIVE_T:
			revive_t = 0.0
			pose = "normal"
			g.companion_revive(self, L)
		return
	revive_t = 0.0
	pose = "normal"
	if not follow:
		if dist_to(stay_pos) > 1.2:
			move_to(stay_pos, speed if dist_to(stay_pos) < 12.0 else run_speed, dt, 1.0)
		else:
			stop()
			if L != null:
				face_to(L.position, dt, 1.5)
		return
	var d := dist_to(L.position)
	if d > TELEPORT_D:
		# отстал (хозяин уплыл, очнулся в спальнике…) — появляется рядом за спиной
		var back := Vector3(sin(float(L.rotation.y)), 0, cos(float(L.rotation.y))) * 2.5
		var np: Vector3 = L.position + back
		position = Vector3(np.x, maxf(g.world.h(np.x, np.z), L.position.y) + 0.1, np.z)
		velocity = Vector3.ZERO
		return
	if d > FOLLOW_D:
		# идём чуть позади и сбоку
		var side := Vector3(cos(float(L.rotation.y)), 0, -sin(float(L.rotation.y))) * (1.2 if id % 2 == 0 else -1.2)
		var back2 := Vector3(sin(float(L.rotation.y)), 0, cos(float(L.rotation.y))) * 1.8
		move_to(L.position + back2 + side, run_speed if d > 9.0 else speed, dt, 1.0)
	else:
		stop()
		face_to(L.position, dt, 2.0)
