class_name Gang
extends RefCounted
## Отряд бандитов. Три вида:
##  scout  — разведка (3–6): у одного лук, у другого дубина. Обходит остров, а заметив игрока —
##           бежит на базу и докладывает главарю. Тот высылает банду туда, где видели игрока.
##  raid   — банда (4–6): все с луками и мечами. Патрулирует, ловит жителей, приходит на доклады разведки.
##  gather — добытчики (2–4): рубят деревья и колют камень у базы, носят добычу на базу —
##           на неё бандиты изучают новое снаряжение (см. Main.BANDIT_TECH).

const TYPES := {
	"scout": {"name": "Разведка", "member": "Разведчик", "min": 3, "max": 6, "speed": 3.2},
	"raid": {"name": "Банда", "member": "Налётчик", "min": 4, "max": 6, "speed": 2.6},
	"gather": {"name": "Добытчики", "member": "Добытчик", "min": 2, "max": 4, "speed": 2.4},
}

var game
var base: Dictionary
var type := "raid"
var members: Array = []
var captives: Array = []
var speed := 2.6
var state := "patrol"
var wp := Vector3.ZERO
var wp_is_gate := false
var timer := 0.0
var hunt_target = null
var hunt_cool := 0.0
# разведка
var spot_pos = null          # где заметили игрока
var searching := false       # банда прочёсывает место доклада
var report_cool := 0.0
# добытчики
var res: Dictionary = {}     # ресурс, который сейчас добывают
# налёт
var absent := false          # хозяев нет дома: банда обчищает ящики, а не ломает стены (WorldEvents.ABSENT_*)

static func rand_size(t: String) -> int:
	return randi_range(int(TYPES[t]["min"]), int(TYPES[t]["max"]))

## Оружие i-го бойца из n
static func loadout(t: String, i: int, n: int) -> String:
	match t:
		"scout":
			if i == 0:
				return "bow"
			if i == 1:
				return "club"
			return ["club", "machete", "bow"][randi() % 3]
		"gather":
			if i == 0 and n >= 3:
				return "bow"
			return ["club", "machete"][randi() % 2]
	return "sword" if i % 2 == 0 else "bow"

func _init(g, b: Dictionary, size: int, t: String = "raid") -> void:
	game = g
	base = b
	type = t if TYPES.has(t) else "raid"
	speed = float(TYPES[type]["speed"])
	for i in size:
		var p: Vector3 = b["gate"] + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
		var m := Bandit.new()
		m.setup_bandit(g, p, self, null, loadout(type, i, size))
		members.append(m)
		g.actors.append(m)
	if size > 0:
		start()

func start() -> void:
	if type == "gather":
		go_gather()
	else:
		pick_waypoint()

func member_title() -> String:
	return String(TYPES[type]["member"])

func leader():
	for m in members:
		if is_instance_valid(m) and m.alive:
			return m
	return null

func is_alive() -> bool:
	return leader() != null

func alert(t: Object) -> void:
	for m in members:
		if is_instance_valid(m) and m.alive:
			if not Actor.ok(m.target) or m.alert_t <= 0.0:
				m.target = t
			m.alert_t = 15.0

func pick_waypoint() -> void:
	var g = game
	var r := randf()
	var vill: Array = g.world.monuments_of("village")
	var p: Vector3
	var near_pl := 0.6 if type == "scout" else 0.25
	if type == "raid" and r < 0.35 and not vill.is_empty():
		var v: Dictionary = vill[randi() % vill.size()]
		var a := randf() * TAU
		p = Vector3(v["x"] + cos(a) * 45.0, 0, v["z"] + sin(a) * 45.0)
	elif r < near_pl + (0.35 if type == "raid" else 0.0) and g.random_player() != null:
		# разведка ходит кругами вокруг игроков — ищет их и их дома
		var a := randf() * TAU
		var d := randf_range(30.0, 60.0) if type == "scout" else 70.0
		p = g.random_player().position + Vector3(cos(a) * d, 0, sin(a) * d)
	else:
		var mons: Array = g.world.monuments
		var m: Dictionary = mons[randi() % mons.size()]
		p = Vector3(m["x"] + 30.0, 0, m["z"] + 30.0)
	p = _on_land(p)
	wp = p
	wp_is_gate = false
	timer = 70.0

func _on_land(p: Vector3) -> Vector3:
	for i in 20:
		if game.world.h(p.x, p.z) >= 1.0:
			break
		p *= 0.9
	return p

## Разведчик заметил игрока
func spotted(p: Object) -> void:
	if type != "scout" or state == "report" or report_cool > 0.0:
		return
	spot_pos = p.position
	state = "report"
	wp = base["gate"]
	wp_is_gate = true
	timer = 260.0
	game.on_scout_spotted(self, p)

## Банда идёт туда, где разведка видела игрока (или к сброшенному грузу)
func send_to(p: Vector3, t: float = 160.0) -> void:
	state = "attack"
	searching = false
	spot_pos = p
	wp = _on_land(p)
	wp_is_gate = false
	timer = t

## Налёт: банда идёт ломать базу игроков (см. WorldEvents.start_raid)
func send_siege(p: Vector3) -> void:
	state = "siege"
	searching = false
	absent = false
	spot_pos = p
	wp = p          # база стоит там, где её построили (хоть у самой воды) — не сдвигаем точку вглубь острова
	wp_is_gate = false
	timer = 360.0

# ---------------- добытчики ----------------
func go_gather() -> void:
	res = game.pick_bandit_resource(base)
	if res.is_empty():
		state = "haul"
		wp = base["gate"]
		wp_is_gate = true
		timer = 120.0
		return
	state = "go"
	var rp: Vector3 = res["pos"]
	wp = rp
	wp_is_gate = false
	timer = 120.0

## Сколько стопок вынесли из ящиков игроков
func stolen_count() -> int:
	var n := 0
	for m in members:
		if is_instance_valid(m) and m.alive:
			n += (m.stolen as Array).size()
	return n

func carried() -> int:
	var n := 0
	for m in members:
		if is_instance_valid(m) and m.alive:
			for k in m.carry:
				n += int(m.carry[k])
	return n

## Место i-го добытчика вокруг ресурса
func work_spot(m) -> Vector3:
	var i := maxi(0, members.find(m))
	var rp: Vector3 = res["pos"]
	var r := float(res["r"]) + 0.85
	var a := float(i) * TAU / maxf(1.0, float(members.size())) + float(res.get("hi", 0)) * 0.7
	return Vector3(rp.x + cos(a) * r, 0, rp.z + sin(a) * r)

func slot_for(m):
	var L = leader()
	if L == null:
		return null
	if m == L:
		return hunt_target.position if state == "hunt" and Actor.ok(hunt_target) else wp
	var i := members.find(m)
	var row := ceili(i / 2.0)
	var side := 1.0 if i % 2 else -1.0
	var ly: float = L.yaw
	var bx := -sin(ly) * row * 1.8
	var bz := -cos(ly) * row * 1.8
	var sx := cos(ly) * side * 1.6
	var sz := -sin(ly) * side * 1.6
	return Vector3(L.position.x + bx + sx, 0, L.position.z + bz + sz)

func update(dt: float) -> void:
	var g = game
	var L = leader()
	if L == null:
		for c in captives:
			if is_instance_valid(c) and c.alive:
				c.state = "abandoned"
				c.captor = null
		captives.clear()
		return
	timer -= dt
	report_cool -= dt
	match state:
		"patrol":
			if L.dist_to(wp) < 4.0 or timer <= 0.0:
				if captives.size() >= 1 + randi() % 2:
					state = "return"
					wp = base["gate"]
					wp_is_gate = true
					timer = 200.0
				else:
					pick_waypoint()
			if type == "raid":
				_try_hunt(dt, L)
		"report":
			if L.dist_to(wp) < 6.0:
				var pos: Vector3 = spot_pos if spot_pos is Vector3 else L.position
				g.on_scout_report(self, pos)
				spot_pos = null
				report_cool = 150.0
				state = "patrol"
				pick_waypoint()
			elif timer <= 0.0:
				state = "patrol"
				pick_waypoint()
		"attack":
			if timer <= 0.0:
				state = "patrol"
				searching = false
				pick_waypoint()
			elif L.dist_to(wp) < 5.0:
				# на месте прочёсываем округу, потом обычный патруль
				if not searching:
					searching = true
					timer = 60.0
				var a := randf() * TAU
				var c: Vector3 = spot_pos if spot_pos is Vector3 else wp
				wp = _on_land(c + Vector3(cos(a) * 14.0, 0, sin(a) * 14.0))
		"siege":
			if timer <= 0.0:
				searching = false
				var had_loot := stolen_count() > 0
				absent = false
				if had_loot:
					# с добычей — домой, на базу разбойников (там украденное пропадёт)
					state = "return"
					wp = base["gate"]
					wp_is_gate = true
					timer = 260.0
				else:
					state = "patrol"
					pick_waypoint()
			elif not searching and L.dist_to(wp) < 18.0:
				# дошли: каждый ломает ближайшую к себе деталь базы (Bandit._siege),
				# а если хозяев нет поблизости — обчищает ящики и через пару минут уходит
				searching = true
				absent = g.nearest_player_dist(wp) > WorldEvents.ABSENT_R
				timer = WorldEvents.ABSENT_TIME if absent else 150.0
				if g.events != null:
					g.events.on_raid_arrived(self)
			elif searching and absent and g.nearest_player_dist(wp) < WorldEvents.BACK_R:
				# хозяин вернулся — теперь бандиты взялись за стены всерьёз
				absent = false
				timer = maxf(timer, 120.0)
				if g.events != null:
					g.events.on_owner_back(self)
		"hunt":
			var v = hunt_target
			if not Actor.ok(v) or v.state == "captive" or v.state == "caged" or v.state == "hidden" or timer <= 0.0:
				state = "patrol"
				hunt_target = null
				hunt_cool = 45.0
				pick_waypoint()
			else:
				for m in members:
					if is_instance_valid(m) and m.alive and m.dist_to(v.position) < 1.7:
						v.state = "captive"
						v.captor = self
						v.pose = "captive"
						captives.append(v)
						g.hud.message("Бандиты схватили жителя %s!" % v.display_name, "warn")
						state = "patrol"
						hunt_target = null
						pick_waypoint()
						break
		"return":
			if L.dist_to(wp) < 5.0 and wp_is_gate:
				_cage_captives(g)
				for m in members:
					if is_instance_valid(m) and m.alive:
						m.stolen = []
				state = "patrol"
				pick_waypoint()
			if timer <= 0.0:
				state = "patrol"
				pick_waypoint()
		"go":
			if res.is_empty() or int(res["left"]) <= 0:
				go_gather()
			elif L.dist_to(wp) < float(res["r"]) + 3.0:
				state = "work"
				timer = 45.0
			elif timer <= 0.0:
				go_gather()
		"work":
			var full := carried() >= 160
			if full or timer <= 0.0 or res.is_empty() or int(res["left"]) <= 0:
				if full or timer <= 0.0:
					state = "haul"
					wp = base["gate"]
					wp_is_gate = true
					timer = 200.0
				else:
					go_gather()
		"haul":
			if L.dist_to(wp) < 6.0 or timer <= 0.0:
				var got := {}
				for m in members:
					if is_instance_valid(m) and m.alive:
						for k in m.carry:
							got[k] = int(got.get(k, 0)) + int(m.carry[k])
						m.carry = {}
				if L.dist_to(wp) < 6.0:
					g.bandit_deliver(got)
				go_gather()
		_:
			state = "patrol"
			pick_waypoint()

func _try_hunt(dt: float, L) -> void:
	hunt_cool -= dt
	if hunt_cool <= 0.0 and randf() < dt * 0.5 and captives.size() < 3:
		for a in game.actors:
			if a is Villager and a.alive and (a.state == "wander" or a.state == "returning" or a.state == "abandoned") and a.dist_to(L.position) < 45.0:
				state = "hunt"
				hunt_target = a
				timer = 40.0
				break

func _cage_captives(g) -> void:
	for c in captives:
		if is_instance_valid(c) and c.alive:
			var slot: int = g.cage_used.find(false)
			c.state = "caged"
			c.captor = null
			if slot >= 0:
				g.cage_used[slot] = true
				c.cage_slot = slot
				c.cage_pos = base["cage"][slot]
			else:
				c.cage_pos = base["cage"][4]
			c.path = [base["gateIn"], base["cageDoor"]]
	captives.clear()
