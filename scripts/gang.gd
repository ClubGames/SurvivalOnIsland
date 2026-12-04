class_name Gang
extends RefCounted
## Банда из 3–7 бандитов: патруль, охота на жителей, доставка пленников на базу

var game
var base: Dictionary
var members: Array = []
var captives: Array = []
var speed := 2.6
var state := "patrol"
var wp := Vector3.ZERO
var wp_is_gate := false
var timer := 0.0
var hunt_target = null
var hunt_cool := 0.0

func _init(g, b: Dictionary, size: int) -> void:
	game = g
	base = b
	for i in size:
		var p: Vector3 = b["gate"] + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
		var m := Bandit.new()
		m.setup_bandit(g, p, self)
		members.append(m)
		g.actors.append(m)
	pick_waypoint()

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
	if r < 0.35 and not vill.is_empty():
		var v: Dictionary = vill[randi() % vill.size()]
		var a := randf() * TAU
		p = Vector3(v["x"] + cos(a) * 45.0, 0, v["z"] + sin(a) * 45.0)
	elif r < 0.6 and g.random_player() != null:
		var a := randf() * TAU
		p = g.random_player().position + Vector3(cos(a) * 70.0, 0, sin(a) * 70.0)
	else:
		var mons: Array = g.world.monuments
		var m: Dictionary = mons[randi() % mons.size()]
		p = Vector3(m["x"] + 30.0, 0, m["z"] + 30.0)
	for i in 20:
		if g.world.h(p.x, p.z) >= 1.0:
			break
		p *= 0.9
	wp = p
	wp_is_gate = false
	timer = 70.0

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
	if state == "patrol":
		if L.dist_to(wp) < 4.0 or timer <= 0.0:
			if captives.size() >= 1 + randi() % 2:
				state = "return"
				wp = base["gate"]
				wp_is_gate = true
				timer = 200.0
			else:
				pick_waypoint()
		hunt_cool -= dt
		if hunt_cool <= 0.0 and randf() < dt * 0.5 and captives.size() < 3:
			for a in g.actors:
				if a is Villager and a.alive and (a.state == "wander" or a.state == "returning" or a.state == "abandoned") and a.dist_to(L.position) < 45.0:
					state = "hunt"
					hunt_target = a
					timer = 40.0
					break
	elif state == "hunt":
		var v = hunt_target
		if not Actor.ok(v) or v.state == "captive" or v.state == "caged" or timer <= 0.0:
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
	elif state == "return":
		if L.dist_to(wp) < 5.0 and wp_is_gate:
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
			state = "patrol"
			pick_waypoint()
		if timer <= 0.0:
			state = "patrol"
			pick_waypoint()
