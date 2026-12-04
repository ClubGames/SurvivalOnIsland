class_name Villager
extends Actor
## Житель деревни: бродит, убегает от угроз, может попасть в плен к бандитам

const NAMES := ["Ману", "Кеони", "Лейла", "Тамаш", "Ной", "Аро", "Мия", "Кай", "Тевита", "Луа", "Ранги", "Иоа"]

var village: Dictionary
var state := "wander"
var goal = null
var wait_t := 0.0
var speed := 1.6
var captor = null      # Gang
var threat: Object = null
var path: Array = []
var cage_pos = null
var cage_slot := -1

func setup_villager(g, v: Dictionary, pos: Vector3) -> void:
	setup(g, "villager", pos, {"hp": 50.0})
	village = v
	faction = "villager"
	wait_t = randf() * 3.0
	display_name = NAMES[randi() % NAMES.size()]

func is_interactable() -> bool:
	return alive and (state == "caged" or state == "abandoned")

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
		if wait_t <= 0.0:
			var hp_list: Array = village["homePoints"]
			goal = hp_list[randi() % hp_list.size()]
	elif move_to(goal, speed, dt, 0.8):
		goal = null
		wait_t = randf_range(3.0, 11.0)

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
