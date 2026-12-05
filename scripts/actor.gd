class_name Actor
extends CharacterBody3D
## Базовый NPC: модель, движение с обходом препятствий, урон, смерть

static var _next_id := 1
const GRAV := 20.0

var id := 0
var game  # Main
var kind := ""
var faction := ""
var model: Humanoid
var max_hp := 60.0
var slow_t := 0.0             # сколько ещё секунд замедлен (колючки)
var hp := 60.0
var alive := true
var dead_t := 0.0
var phase := 0.0
var speed_now := 0.0
var attack_anim := 0.0
var cool := 0.0
var think := 0.0
var target: Object = null
var avoid := 0.0
var avoid_t := 0.0
var stuck_t := 0.0
var last_pos := Vector3.ZERO
var pose := "normal"
var y_offset := 0.0
var aiming := false
var pending_t := -1.0
var pending: Callable
var removed := false
var vy := 0.0
var mv := Vector3.ZERO      # желаемая горизонтальная скорость
var sep := Vector3.ZERO     # расталкивание соседей (считает Main)
var burning := false
var display_name := ""
var opens_doors := false   # люди открывают незапертые двери; зомби их ломают
var door_t := 0.0
# клиент сетевой игры: NPC — «кукла», которая повторяет состояние от хозяина
var net_puppet := false
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_seen := false
const POSES := ["normal", "zombie", "captive", "sit"]

func setup(g, k: String, pos: Vector3, opts: Dictionary = {}) -> void:
	id = _next_id
	_next_id += 1
	game = g
	kind = k
	opens_doors = k == "villager" or k == "bandit" or k == "trader" or k == "guard"
	max_hp = opts.get("hp", 60.0)
	hp = max_hp
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(55.0)
	safe_margin = 0.02
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	model = _make_model()
	model.build("trader" if k == "trader" else k, opts.get("weapon", ""))
	add_child(model)
	game.actors_root.add_child(self)
	var gy: float = game.world.h(pos.x, pos.z)
	position = Vector3(pos.x, maxf(gy, pos.y) + 0.05, pos.z)
	rotation.y = opts.get("yaw", randf() * TAU)
	phase = randf() * 10.0
	think = randf() * 0.5
	last_pos = position

## Модель NPC: человек; животные подменяют её на четвероногую (Beast)
func _make_model() -> Humanoid:
	return Humanoid.new()

var yaw: float:
	get: return rotation.y
	set(v): rotation.y = v

func pos() -> Vector3:
	return position

func head_pos() -> Vector3:
	return position + Vector3(0, 1.75 + y_offset, 0)

func chest_pos() -> Vector3:
	return position + Vector3(0, 1.25 + y_offset, 0)

func dist_to(p: Vector3) -> float:
	return Vector2(p.x - position.x, p.z - position.z).length()

static func wrap_angle(a: float) -> float:
	return wrapf(a, -PI, PI)

func face_to(p: Vector3, dt: float, rate: float = 8.0) -> void:
	var want := atan2(p.x - position.x, p.z - position.z)
	yaw += wrap_angle(want - yaw) * minf(1.0, dt * rate)

## Движение к точке с обходом препятствий и воды. Возвращает true, если дошли.
func move_to(p: Vector3, speed: float, dt: float, stop_dist: float = 0.5, avoid_water: bool = true) -> bool:
	var dx := p.x - position.x
	var dz := p.z - position.z
	var dist := sqrt(dx * dx + dz * dz)
	if dist < stop_dist:
		speed_now = 0.0
		mv = Vector3.ZERO
		return true
	var ang := atan2(dx, dz)
	if avoid_t > 0.0:
		avoid_t -= dt
		ang += avoid
	var W = game.world
	if avoid_water:
		if W.h(position.x + sin(ang) * 2.5, position.z + cos(ang) * 2.5) <= 0.25:
			for off in [0.6, -0.6, 1.2, -1.2, 2.0, -2.0]:
				if W.h(position.x + sin(ang + off) * 2.5, position.z + cos(ang + off) * 2.5) > 0.25:
					ang += off
					break
		var nx := position.x + sin(ang) * 0.6
		var nz := position.z + cos(ang) * 0.6
		if W.h(nx, nz) < 0.15 and W.h(position.x, position.z) >= 0.15:
			speed_now = 0.0
			mv = Vector3.ZERO
			return false
	if opens_doors and not net_puppet:
		door_t -= dt
		if door_t <= 0.0:
			door_t = 0.3
			game.npc_try_door(self, ang)
	var sp := minf(speed, dist / maxf(dt, 0.001))
	mv = Vector3(sin(ang), 0, cos(ang)) * sp
	speed_now = speed
	stuck_t += dt
	if stuck_t > 0.8:
		var moved := Vector2(position.x - last_pos.x, position.z - last_pos.z).length()
		if moved < speed * 0.8 * 0.25:
			avoid = (1.0 if randf() < 0.5 else -1.0) * randf_range(0.9, 1.8)
			avoid_t = randf_range(1.0, 2.0)
		last_pos = position
		stuck_t = 0.0
	yaw += wrap_angle(ang - yaw) * minf(1.0, dt * 8.0)
	return false

func stop() -> void:
	mv = Vector3.ZERO
	speed_now = 0.0

func take_damage(amount: float, source: Object, dir: Vector3) -> void:
	if not alive:
		return
	hp -= amount
	game.fx_net("blood", [chest_pos(), dir, 8, kind == "zombie"])
	if hp <= 0.0:
		die(source)
	else:
		on_hurt(source)

func on_hurt(_src: Object) -> void:
	pass

func die(_src: Object) -> void:
	alive = false
	dead_t = 0.0
	collision_layer = 0
	mv = Vector3.ZERO

func remove() -> void:
	removed = true
	queue_free()

func set_pending(t: float, fn: Callable) -> void:
	pending_t = t
	pending = fn

func update_model(dt: float) -> void:
	phase += dt * (speed_now * 2.4 + 0.5)
	attack_anim = maxf(0.0, attack_anim - dt * 4.0)
	model.position.y = y_offset
	model.animate(phase, speed_now, pose, attack_anim, 0.0 if alive else dead_t, aiming)

## Шаг ИИ + физика. scale > 1 для дальних NPC, обновляемых реже
func tick(dt: float, scale: float = 1.0) -> void:
	if not alive:
		dead_t += dt
		if dead_t > 1.5:
			y_offset -= dt * 0.3
		update_model(dt)
		if dead_t > 8.0:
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
	mv = Vector3.ZERO
	ai(dt)
	if not alive or removed:
		return
	update_model(dt)
	physics_step(dt, scale)

func physics_step(dt: float, scale: float) -> void:
	if is_on_floor():
		vy = -1.0
	else:
		vy -= GRAV * dt
	# в колючках (Building.tick_spikes) все еле продираются
	var k := scale
	if slow_t > 0.0:
		slow_t -= dt
		k *= Building.SPIKE_SLOW
	velocity = Vector3(mv.x * k + sep.x, vy, mv.z * k + sep.z)
	move_and_slide()
	sep = Vector3.ZERO
	if position.y < -20.0:
		position.y = game.world.h(position.x, position.z) + 1.0

func ai(_dt: float) -> void:
	pass

# ---------------- сетевая игра ----------------
## Флаги снимка: 1 — жив, 2 — целится, 4 — горит, 8 — пленник ждёт освобождения
func net_flags() -> int:
	var f := 0
	if alive:
		f |= 1
	if aiming:
		f |= 2
	if burning:
		f |= 4
	if is_interactable() and kind == "villager":
		f |= 8
	return f

## Клиент: состояние NPC из снимка хозяина
func net_apply(p: Vector3, yw: float, spd: float, yoff: float, att: float, flags: int, pose_i: int) -> void:
	if not net_seen or p.distance_to(position) > 8.0:
		position = p
		rotation.y = yw
	net_seen = true
	net_pos = p
	net_yaw = yw
	speed_now = spd
	y_offset = yoff
	attack_anim = maxf(attack_anim, att)
	aiming = (flags & 2) != 0
	pose = POSES[clampi(pose_i, 0, POSES.size() - 1)]
	var now_alive := (flags & 1) != 0
	if alive and not now_alive:
		alive = false
		dead_t = 0.0
		collision_layer = 0
	elif alive:
		collision_layer = 2 if y_offset > -0.6 else 0
	var b := (flags & 4) != 0
	if b and not burning:
		burning = true
		on_burn_fx()
	net_flag_state(flags)

## Клиент: особые состояния (пленник у жителя)
func net_flag_state(_flags: int) -> void:
	pass

func on_burn_fx() -> void:
	pass

func net_tick(dt: float) -> void:
	if not alive:
		dead_t += dt
		if dead_t > 1.5:
			y_offset -= dt * 0.3
		update_model(dt)
		return
	var k := minf(1.0, dt * 10.0)
	position = position.lerp(net_pos, k)
	yaw += wrap_angle(net_yaw - yaw) * k
	attack_anim = maxf(0.0, attack_anim - dt * 4.0)
	if burning:
		game.fx.fire(position, 2)
	if y_offset < -0.05 and randf() < 0.5:
		game.fx.dirt(position, 2)
	phase += dt * (speed_now * 2.4 + 0.5)
	model.position.y = y_offset
	model.animate(phase, speed_now, pose, attack_anim, 0.0, aiming)

func is_interactable() -> bool:
	return false

## Цель жива и существует
static func ok(t: Object) -> bool:
	return t != null and is_instance_valid(t) and t.get("alive") == true
