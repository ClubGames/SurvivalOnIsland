class_name Villager
extends Actor
## Житель деревни: бродит, убегает от угроз, может попасть в плен к бандитам

const NAMES := ["Ману", "Кеони", "Лейла", "Тамаш", "Ной", "Аро", "Мия", "Кай", "Тевита", "Луа", "Ранги", "Иоа"]

var village: Dictionary
var state := "wander"
var at_field := false      # 0.22: житель работает на огороде деревни
var field_goal := false
var goal = null
var wait_t := 0.0
var speed := 1.6
var captor = null      # Gang
var threat: Object = null
var path: Array = []
var cage_pos = null
var cage_slot := -1
var house_i := -1      # дом, в котором прячется
var scare_t := 0.0
var calm_t := 0.0
var talk_t := 0.0      # говорит с игроком (0.16): стоит и смотрит на него

func setup_villager(g, v: Dictionary, pos: Vector3) -> void:
	setup(g, "villager", pos, {"hp": 50.0})
	village = v
	faction = "villager"
	wait_t = randf() * 3.0
	display_name = NAMES[randi() % NAMES.size()]

func is_interactable() -> bool:
	return alive and (state == "caged" or state == "abandoned" or state == "wander")

## Пленник ждёт освобождения (иначе — житель, с которым можно поговорить о заданиях)
func is_captive() -> bool:
	return alive and (state == "caged" or state == "abandoned")

## Игрок заговорил: житель останавливается и поворачивается к нему
func talk() -> void:
	talk_t = 8.0
	goal = null

func ai(dt: float) -> void:
	var g = game
	if state == "captive":
		var leader = captor.leader() if captor != null else null
		if leader == null:
			state = "abandoned"
			pose = "captive"
			return
		var ly: float = leader.yaw
		var tp := Vector3(leader.position.x - sin(ly) * 2.2 + (id % 3 - 1), 0, leader.position.z - cos(ly) * 2.2)
		move_to(tp, captor.speed * 1.15, dt, 0.8)
		pose = "captive"
		return
	if state == "caged" or state == "abandoned":
		stop()
		pose = "sit" if state == "caged" else "captive"
		if not path.is_empty():
			pose = "captive"
			if move_to(path[0], 1.6, dt, 0.5):
				path.pop_front()
		elif cage_pos != null and dist_to(cage_pos) > 0.4:
			pose = "captive"
			move_to(cage_pos, 1.2, dt, 0.3)
		return
	pose = "normal"
	if think <= 0.0:
		think = 0.5
		threat = g.find_target(self, ["zombie", "bandit"], 16.0)
		if Actor.ok(threat):
			scare_t = 25.0
			if state != "hidden":
				g.village_alarm(village, threat)
	scare_t -= dt
	if talk_t > 0.0 and state == "wander" and not Actor.ok(threat):
		talk_t -= dt
		stop()
		var tp = g.nearest_player(position, 6.0)
		if tp != null:
			face_to(tp.position, dt, 5.0)
		if not wants_hide():
			return
	if state == "wander" or state == "hiding" or state == "hidden" or state == "leaving":
		if _house_ai(dt):
			return
	if Actor.ok(threat):
		var away: Vector3 = (position - threat.position)
		away.y = 0
		move_to(position + away.normalized() * 10.0, 4.2, dt, 0.3)
		return
	if state == "returning":
		if not path.is_empty():
			if move_to(path[0], 3.0, dt, 0.8):
				path.pop_front()
			return
		if move_to(Vector3(village["x"], 0, village["z"]), 3.2, dt, 10.0):
			state = "wander"
		return
	if goal == null:
		wait_t -= dt
		stop()
		if at_field:
			pose = "crouch"     # работает на огороде: пропалывает, сажает, собирает урожай
		if wait_t <= 0.0:
			at_field = false
			var spots: Array = village.get("field_spots", [])
			if not spots.is_empty() and randf() < 0.4:
				goal = spots[randi() % spots.size()]
				field_goal = true
			else:
				var hp_list: Array = village["homePoints"]
				goal = hp_list[randi() % hp_list.size()]
				field_goal = false
	elif move_to(goal, speed, dt, 0.8):
		goal = null
		at_field = field_goal
		wait_t = randf_range(8.0, 18.0) if at_field else randf_range(3.0, 11.0)

## Прятаться ли сейчас: ночь, рядом угроза или в деревне тревога
func wants_hide() -> bool:
	if (village.get("houses", []) as Array).is_empty():
		return false
	if dist_to(Vector3(village["x"], 0, village["z"])) > 36.0:
		return false
	return game.is_night() or scare_t > 0.0 or game.elapsed < float(village.get("alarm_until", -1.0))

## Свободный дом поближе (в доме — не больше двух жителей)
func pick_house() -> int:
	var hs: Array = village["houses"]
	var used := {}
	for a in game.actors:
		if a is Villager and a != self and a.alive and is_same(a.village, village) and a.house_i >= 0:
			used[a.house_i] = int(used.get(a.house_i, 0)) + 1
	var best := -1
	var bd := INF
	for i in hs.size():
		var d := dist_to(hs[i]["out"]) + float(used.get(i, 0)) * 12.0
		if int(used.get(i, 0)) < 2 and d < bd:
			bd = d
			best = i
	return best if best >= 0 else randi() % hs.size()

func _house_spot() -> Vector3:
	var h: Dictionary = village["houses"][house_i]
	var inside: Vector3 = h["in"]
	var door: Vector3 = h["door"]
	var side := (inside - door).cross(Vector3.UP).normalized()
	return inside + side * (0.55 if id % 2 == 0 else -0.55)

## Дома: бежим в дом, сидим там, выходим, когда всё спокойно. true — шаг ИИ сделан.
func _house_ai(dt: float) -> bool:
	var want_hide := wants_hide()
	var urgent: bool = scare_t > 0.0 or game.elapsed < float(village.get("alarm_until", -1.0))
	match state:
		"wander":
			if not want_hide:
				return false
			house_i = pick_house()
			var hw: Dictionary = village["houses"][house_i]
			path = [hw["out"], hw["door"], _house_spot()]
			state = "hiding"
			goal = null
			return true
		"hiding":
			# опасность миновала (утро, угроз нет), а до двери ещё не дошли — домой больше не нужно
			if not want_hide and path.size() > 1:
				state = "wander"
				house_i = -1
				path.clear()
				goal = null
				wait_t = randf_range(1.0, 4.0)
				return false
			# угроза вплотную и дверь ещё далеко — сначала уворачиваемся
			if Actor.ok(threat) and threat.dist_to(position) < 4.0 and path.size() > 2:
				return false
			if path.is_empty():
				state = "hidden"
				calm_t = 0.0
				return true
			if move_to(path[0], 4.2 if urgent else 2.2, dt, 0.35 if path.size() == 1 else 0.6):
				path.pop_front()
			return true
		"hidden":
			stop()
			if not want_hide:
				calm_t += dt
				if calm_t > 6.0 + float(id % 5):
					var hl: Dictionary = village["houses"][house_i]
					path = [hl["door"], hl["out"]]
					state = "leaving"
			else:
				calm_t = 0.0
				yaw += sin(game.elapsed * 0.2 + id) * dt * 0.2
			return true
		"leaving":
			if want_hide:
				house_i = -1
				state = "wander"
				return false
			if path.is_empty():
				state = "wander"
				house_i = -1
				wait_t = randf_range(1.0, 4.0)
				return false
			if move_to(path[0], speed, dt, 0.6):
				path.pop_front()
			return true
	return false

func net_flag_state(flags: int) -> void:
	state = "caged" if (flags & 8) != 0 else "wander"

func free_captive() -> void:
	var b = game.base_mon
	path = [b["cageDoor"], b["gateIn"], b["gate"]] if (state == "caged" and not b.is_empty()) else []
	state = "returning"
	captor = null
	pose = "normal"
	if cage_slot >= 0:
		game.cage_used[cage_slot] = false
	cage_pos = null
	cage_slot = -1

func die(src: Object) -> void:
	super.die(src)
	if captor != null:
		captor.captives.erase(self)
	game.on_kill(self, src)
