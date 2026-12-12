class_name Shark
extends Actor
## Акула (0.20): кружит в глубокой воде у островков и в открытом море. Пловца атакует, лодку таранит
## (плот разбивается быстрее). Раненая (меньше трети здоровья) уходит на глубину. На мель не заплывает.

const SWIM_Y := -0.95          # глубина: над водой торчит только плавник
const SPEED := 3.2
const RUSH := 7.0
const SEE := 46.0
const BITE := 24.0             # укус пловца
const RAM := 14.0              # удар в борт лодки
const DEEP := -2.6             # мельче — не заплывает

var home := Vector3.ZERO
var goal := Vector3.ZERO
var prey = null                # игрок в воде
var prey_boat: Dictionary = {}
var flee_t := 0.0
var circle_a := 0.0
var look_t := 0.0

func _make_model() -> Humanoid:
	return SharkModel.new()

func setup_shark(g, pos: Vector3, yw: float = INF) -> void:
	var opts := {"hp": 160.0}
	if yw != INF:
		opts["yaw"] = yw
	setup(g, "shark", pos, opts)
	faction = "shark"
	display_name = "Акула"
	can_climb = false
	opens_doors = false
	position = Vector3(pos.x, SWIM_Y, pos.z)
	home = position
	goal = home
	circle_a = randf() * TAU
	for c in get_children():
		if c is CollisionShape3D:
			var bx := BoxShape3D.new()
			bx.size = Vector3(0.8, 0.9, 2.6)
			(c as CollisionShape3D).shape = bx
			(c as CollisionShape3D).position = Vector3(0, 0.15, 0)

func head_pos() -> Vector3:
	return position + Vector3(sin(yaw) * 1.1, 0.2, cos(yaw) * 1.1)

func chest_pos() -> Vector3:
	return position + Vector3(0, 0.2, 0)

func head_h() -> float:
	return 0.5

func is_head_hit(point: Vector3) -> bool:
	return Vector2(point.x - head_pos().x, point.z - head_pos().z).length() < 0.5

## Присед у акулы не меняет коллизию
func _fit_shape() -> void:
	pass

func on_hurt(src: Object) -> void:
	if hp < max_hp * 0.33:
		flee_t = 12.0
		prey = null
		prey_boat = {}
	elif src != null and is_instance_valid(src) and src is Node3D:
		look_t = 0.0

func die(src: Object) -> void:
	super.die(src)
	game.on_kill(self, src)

## Глубоко ли тут для акулы
func _deep(p: Vector3) -> bool:
	return float(game.world.h(p.x, p.z)) < DEEP

## Своя физика: плывёт по горизонтали на постоянной глубине, разворачивается от мели
func tick(dt: float, _scale: float = 1.0) -> void:
	if not alive:
		dead_t += dt
		y_offset -= dt * 0.5
		update_model(dt)
		if dead_t > 6.0:
			remove()
		return
	cool -= dt
	think -= dt
	if pending_t >= 0.0:
		pending_t -= dt
		if pending_t < 0.0:
			var fn := pending
			pending = Callable()
			if fn.is_valid():
				fn.call()
	ai(dt)
	update_model(dt)

func _swim_to(p: Vector3, spd: float, dt: float) -> void:
	var to := Vector3(p.x - position.x, 0, p.z - position.z)
	if to.length() < 0.3:
		speed_now = move_toward(speed_now, 0.0, dt * 4.0)
		return
	var ang := atan2(to.x, to.z)
	yaw += wrap_angle(ang - yaw) * minf(1.0, dt * 2.5)
	speed_now = move_toward(speed_now, spd, dt * 5.0)
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var np := position + fwd * speed_now * dt
	if not _deep(np + fwd * 2.0):
		# впереди мель: разворот вдоль берега
		yaw += dt * 3.0
		speed_now *= 0.5
		return
	position = Vector3(np.x, SWIM_Y + sin(phase * 0.5) * 0.06, np.z)

func ai(dt: float) -> void:
	var g = game
	if think <= 0.0:
		think = 0.4
		_pick_prey()
	if flee_t > 0.0:
		flee_t -= dt
		var away := (position - home)
		if away.length() < 1.0:
			away = Vector3(cos(circle_a), 0, sin(circle_a))
		_swim_to(position + away.normalized() * 10.0, RUSH, dt)
		if flee_t <= 0.0:
			hp = minf(max_hp, hp + max_hp * 0.3)
		return
	# лодка: таранит борт
	if not prey_boat.is_empty():
		if prey_boat.get("removed", false) or String(prey_boat.get("rider", "")) == "":
			prey_boat = {}
			return
		var bp: Vector3 = prey_boat["base"]
		var d := dist_to(bp)
		_swim_to(bp, RUSH if d > 4.0 else SPEED, dt)
		if d < 3.0 and cool <= 0.0:
			cool = randf_range(3.5, 6.0)
			attack_anim = 1.0
			g.sound_at("hit_wood", bp, 0.08, 0.9)
			g.fx_net("impact", [bp + Vector3(0, 0.2, 0), Color(0.85, 0.92, 1.0), 10])
			var raft := String(prey_boat["kind"]) == "raft"
			g.boat_damage(prey_boat, RAM * (1.5 if raft else 1.0), "Акула разбила %s" % ("плот" if raft else "лодку"))
			g.shark_warn(prey_boat)
		return
	# пловец: укус
	if Actor.ok(prey):
		var tp: Vector3 = prey.position
		if not _in_water(prey):
			prey = null
			return
		var d2 := dist_to(tp)
		_swim_to(tp, RUSH, dt)
		if d2 < 2.0 and cool <= 0.0:
			cool = 1.6
			attack_anim = 1.0
			var t = prey
			set_pending(0.2, func():
				if alive and Actor.ok(t) and dist_to(t.position) < 2.6:
					g.damage_actor(t, BITE, self, Vector3.ZERO)
			)
		return
	# кружит возле дома
	circle_a += dt * 0.12
	goal = home + Vector3(cos(circle_a), 0, sin(circle_a)) * 18.0
	if not _deep(goal):
		circle_a += 0.6
	_swim_to(goal, SPEED, dt)

## Игрок в воде (не в лодке)
func _in_water(p) -> bool:
	if p == game.player and game.player.riding():
		return false
	var pp: Vector3 = p.position
	return pp.y < -0.5 and float(game.world.h(pp.x, pp.z)) < -1.4

func _pick_prey() -> void:
	prey = null
	prey_boat = {}
	var best := SEE
	for p in game.all_players():
		if not p.alive:
			continue
		var d := dist_to(p.position)
		if d < best and _in_water(p):
			best = d
			prey = p
	if prey != null:
		return
	# лодки с седоком — акулы тянутся к ним (особенно к плоту)
	var bb := SEE * 0.7
	for dp in game.deploys:
		if not Deploy.is_boat(String(dp["kind"])) or String(dp.get("rider", "")) == "":
			continue
		var d2 := dist_to(dp["base"])
		if String(dp["kind"]) == "raft":
			d2 *= 0.8
		if d2 < bb:
			bb = d2
			prey_boat = dp

## Клиент: кукла плывёт за снимками хозяина
func net_tick(dt: float) -> void:
	if not alive:
		dead_t += dt
		y_offset -= dt * 0.5
		update_model(dt)
		return
	var k := minf(1.0, dt * 8.0)
	position = position.lerp(net_pos, k)
	yaw += wrap_angle(net_yaw - yaw) * k
	attack_anim = maxf(0.0, attack_anim - dt * 4.0)
	phase += dt * (speed_now * 1.2 + 1.0)
	model.animate(phase, speed_now, pose, attack_anim, dead_t if not alive else 0.0, false)
