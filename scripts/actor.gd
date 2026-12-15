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
# тела (0.18): убитый остаётся лежать, у тела свой инвентарь (контейнер в world.interactables)
var arrows_in := 0          # хозяин: сколько стрел игроков попало — после смерти они в инвентаре тела
var body_it: Dictionary = {}   # контейнер тела; пусто — тела нет, убитый уходит под землю, как раньше
var corpse := false         # тело: уже не NPC (убрано из Main.actors), но лежит на месте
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
const POSES := ["normal", "zombie", "captive", "sit", "crouch"]
# движение (0.19): инерция, склоны, ступеньки
var hv := Vector3.ZERO        # фактическая горизонтальная скорость: к желаемой (mv) — с разгоном и торможением
var accel := 14.0             # разгон, м/с² (звери резвее — Animal задаёт своё)
var step_off := 0.0           # модель догоняет тело плавно, когда NPC шагнул на ступеньку или с неё
var lean := 0.0               # наклон корпуса вбок (уворот), рад
var lean_to := 0.0
const NPC_STEP := 0.5
var step_hold := 0.0
var col_shape: CollisionShape3D   # присел — и попасть в него труднее (капсула ниже)
const CROUCH_H := 1.25
# лестницы и сходни (Main.climb_links): цель выше или ниже — идём к низу/верху и лезем
var can_climb := true
var route: Dictionary = {}      # {link, up, i, t}
var route_cd := 0.0
var climbing := false
var climb_vel := Vector3.ZERO
var climb_idle := 0.0
const CLIMB_SPEED := 2.4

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
	floor_max_angle = deg_to_rad(48.0)
	floor_constant_speed = true
	safe_margin = 0.02
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	col_shape = cs
	model = _make_model()
	if opts.has("look"):
		model.app = opts["look"]     # 0.36: внешность другого игрока из его редактора персонажа
	model.build("trader" if k == "trader" else k, opts.get("weapon", ""))
	add_child(model)
	game.actors_root.add_child(self)
	var gy: float = Caves.ground_y(game.world, pos)   # 0.34: в пещере — её пол, а не земля над ней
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
	return position + Vector3(0, head_h() + y_offset, 0)

func chest_pos() -> Vector3:
	return position + Vector3(0, (0.85 if pose == "crouch" else 1.25) + y_offset, 0)

## Высота головы над ногами: присевший — ниже
func head_h() -> float:
	return 1.2 if pose == "crouch" else 1.75

## Попадание в голову: точка выше шеи
func is_head_hit(point: Vector3) -> bool:
	return point.y - position.y > head_h() - 0.23

func dist_to(p: Vector3) -> float:
	return Vector2(p.x - position.x, p.z - position.z).length()

## Дистанция для удара: по горизонтали, но цель на другом этаже (вышка, лестница) — недосягаема
func reach_d(p: Vector3) -> float:
	var d := dist_to(p)
	if absf(p.y - position.y) > 1.8:
		d += 50.0
	return d

static func wrap_angle(a: float) -> float:
	return wrapf(a, -PI, PI)

func face_to(p: Vector3, dt: float, rate: float = 8.0) -> void:
	var want := atan2(p.x - position.x, p.z - position.z)
	yaw += wrap_angle(want - yaw) * minf(1.0, dt * rate)

## Движение к точке с обходом препятствий и воды. Возвращает true, если дошли.
## Цель заметно выше или ниже (вышка, маяк, второй этаж) — путь через лестницу или сходни.
func move_to(p: Vector3, speed: float, dt: float, stop_dist: float = 0.5, avoid_water: bool = true) -> bool:
	if can_climb and not net_puppet:
		if not route.is_empty():
			if _route_still_needed(p):
				_follow_route(speed, dt)
				return false
			_end_route()
		route_cd -= dt
		if route_cd <= 0.0 and absf(p.y - position.y) > 1.6:
			route_cd = 0.6
			var R := _route_for(p)
			if not R.is_empty():
				route = R
				_follow_route(speed, dt)
				return false
	return _steer(p, speed, dt, stop_dist, avoid_water)

static func _hd(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Подходящий путь наверх/вниз к цели p (пусто — нет)
func _route_for(p: Vector3) -> Dictionary:
	var dy := p.y - position.y
	var best: Dictionary = {}
	var bd := 1.0e9
	var up := dy > 0.0
	for L in game.climb_links():
		var bot: Vector3 = L["bot"]
		var top: Vector3 = L["top"]
		var r: float = L["r"]
		var d := 0.0
		if up:
			if absf(position.y - bot.y) > 1.6 or p.y < top.y - 1.4 or _hd(p, top) > r:
				continue
			d = _hd(position, bot)
			if d > 70.0:
				continue
		else:
			if absf(position.y - top.y) > 1.6 or _hd(position, top) > r + 1.0 or p.y > top.y - 1.6:
				continue
			d = _hd(position, top) + _hd(bot, p) * 0.3
		if d < bd:
			bd = d
			best = L
	if best.is_empty():
		return {}
	return {"link": best, "up": up, "i": 0, "t": 0.0}

## Цель всё ещё там, куда ведёт путь? (пока NPC на лестнице — путь не бросаем)
func _route_still_needed(p: Vector3) -> bool:
	if climbing:
		return true
	var L: Dictionary = route["link"]
	var top: Vector3 = L["top"]
	if bool(route["up"]):
		return p.y > top.y - 1.4 or int(route["i"]) >= 2
	return p.y < top.y - 1.0 or int(route["i"]) >= 2

func _end_route() -> void:
	route = {}
	climbing = false
	route_cd = 0.3

## Шаг по пути: точки пути по очереди; у приставной лестницы отрезок 1→2 — лазанье
func _follow_route(speed: float, dt: float) -> void:
	var L: Dictionary = route["link"]
	var pts: Array = L["path"]
	var up: bool = route["up"]
	var i: int = route["i"]
	route["t"] = float(route["t"]) + dt
	climb_idle = 0.0
	if float(route["t"]) > 45.0:
		_end_route()
		route_cd = 6.0
		return
	if i >= pts.size():
		_end_route()
		return
	var q: Vector3 = pts[i if up else pts.size() - 1 - i]
	if String(L["kind"]) == "ladder" and i >= 1:
		var line: Vector3 = L["line"]
		var hh: float = L["h"]
		var nn: Vector3 = L["n"]
		if i == 1:
			# подойти к лестнице (сверху — встать над люком) и взяться за неё
			if up:
				_steer(q, minf(speed, 2.5), dt, 0.35, false)
				if _hd(position, line) < 0.4 and absf(position.y - line.y) < 0.8:
					route["i"] = 2
					climbing = true
			else:
				_steer(q, minf(speed, 2.0), dt, 0.3, false)
				if _hd(position, line) < 0.45:
					route["i"] = 2
					climbing = true
			return
		if i == 2:
			climbing = true
			mv = Vector3.ZERO
			speed_now = 0.6
			var pull := Vector3(line.x - position.x, 0, line.z - position.z) * 6.0
			pull = pull.limit_length(2.0)
			var ty := line.y + hh if up else line.y
			if up:
				climb_vel = pull + Vector3.UP * CLIMB_SPEED
				if position.y >= ty - 0.35:
					route["i"] = 3
			else:
				climb_vel = pull + Vector3.DOWN * CLIMB_SPEED
				if position.y <= ty + 0.05 or (is_on_floor() and position.y < ty + 0.8):
					climbing = false
					route["i"] = 3
			yaw = atan2(nn.x, nn.z) if up else atan2(nn.x, nn.z)
			return
		if i == 3 and up:
			# перешагнуть на площадку: сначала выше края, потом вперёд
			climbing = true
			mv = Vector3.ZERO
			var top: Vector3 = L["top"]
			var fwd := Vector3(top.x - position.x, 0, top.z - position.z)
			climb_vel = Vector3.UP * (CLIMB_SPEED if position.y < line.y + hh + 0.12 else 0.0)
			if position.y >= line.y + hh - 0.1:
				climb_vel += fwd.normalized() * 2.0
			if _hd(position, top) < 0.4 or (is_on_floor() and position.y > line.y + hh - 0.2 and _hd(position, line) > 0.6):
				_end_route()
			return
	# обычная ходьба по точкам (сходни, ступени маяка, низ лестницы)
	if _steer(q, speed, dt, 0.45, false) or _hd(position, q) < 0.5 and absf(position.y - q.y) < 1.2:
		route["i"] = i + 1
		if i + 1 >= pts.size():
			_end_route()

## Само движение к точке по горизонтали (без лестниц)
func _steer(p: Vector3, speed: float, dt: float, stop_dist: float = 0.5, avoid_water: bool = true) -> bool:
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
	# у цели — заранее притормаживаем (инерция), чтобы не проскочить её
	var sp := minf(speed, dist / maxf(dt, 0.001))
	sp = minf(sp, sqrt(2.0 * accel * 1.4 * maxf(dist - stop_dist * 0.5, 0.0)) + 0.4)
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

## Убитый становится телом: остаётся в сцене (стрелы в нём, инвентарь — в body_it), но выходит из списка NPC.
## Тело лежит на земле: если умер в прыжке или на склоне — опускаем до поверхности
func to_corpse() -> void:
	if corpse:
		return
	corpse = true
	removed = true
	alive = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	if game != null and game.game3d != null:
		var q := PhysicsRayQueryParameters3D.create(position + Vector3(0, 1.0, 0), position + Vector3(0, -6.0, 0), 1)
		q.exclude = [get_rid()]
		var r: Dictionary = game.game3d.get_world_3d().direct_space_state.intersect_ray(q)
		if not r.is_empty():
			position.y = (r["position"] as Vector3).y
		else:
			position.y = maxf(position.y - 6.0, game.world.h(position.x, position.z))
	model.position.y = 0.0
	y_offset = 0.0
	model.animate(phase, 0.0, pose, 0.0, 2.0, false)
	set_process(false)
	set_physics_process(false)
	if not body_it.is_empty() and game != null:
		body_it["pos"] = game.body_pos(self)

func set_pending(t: float, fn: Callable) -> void:
	pending_t = t
	pending = fn

func update_model(dt: float) -> void:
	phase += dt * (speed_now * 2.4 + 0.5)
	attack_anim = maxf(0.0, attack_anim - dt * 4.0)
	step_off = move_toward(step_off, 0.0, dt * (0.5 + absf(step_off) * 10.0))
	model.position.y = y_offset + step_off
	lean = move_toward(lean, lean_to if alive else 0.0, dt * 3.5)
	lean_to = move_toward(lean_to, 0.0, dt * 1.5)
	model.rotation.z = lean
	var ps := pose if alive or pose != "crouch" else "normal"
	model.gesture_tick(dt)
	model.animate(phase, speed_now, ps, attack_anim, 0.0 if alive else dead_t, aiming)

## Шаг ИИ + физика. scale > 1 для дальних NPC, обновляемых реже
func tick(dt: float, scale: float = 1.0) -> void:
	if not alive:
		dead_t += dt
		if not body_it.is_empty():
			update_model(dt)
			if dead_t > 1.5:
				to_corpse()
			return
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
	climb_vel = Vector3.ZERO
	if pose == "crouch":
		pose = "normal"      # присед держится, только пока ИИ его подтверждает каждый шаг
	ai(dt)
	_fit_shape()
	if climbing:
		climb_idle += dt
		if climb_idle > 1.5:
			# ИИ забыл про лестницу (цель пропала) — отпускаем
			_end_route()
	if not alive or removed:
		return
	physics_step(dt, scale)
	update_model(dt)

func physics_step(dt: float, scale: float) -> void:
	if climbing:
		vy = 0.0
		hv = Vector3.ZERO
		velocity = climb_vel * scale
		move_and_slide()
		sep = Vector3.ZERO
		return
	var on_f := is_on_floor()
	if step_hold > 0.0:
		step_hold -= dt
	if on_f:
		vy = -1.0
	elif step_hold > 0.0:
		vy = 0.0
	else:
		vy -= GRAV * dt
	# в колючках (Building.tick_spikes) все еле продираются
	var want := mv
	if slow_t > 0.0:
		slow_t -= dt
		want *= Building.SPIKE_SLOW
	# в гору — медленнее
	if on_f and want.length() > 0.1:
		want *= slope_k(get_floor_normal(), want, 0.6)
	# инерция: разгон и торможение (тормозить — резче), в воздухе почти без управления
	var a := accel if want.length() >= hv.length() - 0.05 else accel * 1.6
	if not on_f:
		a *= 0.25
	hv = hv.move_toward(Vector3(want.x, 0, want.z), a * dt)
	velocity = Vector3(hv.x * scale + sep.x, vy, hv.z * scale + sep.z)
	var y0 := position.y
	move_and_slide()
	if is_on_wall():
		# ступенька — шагаем на неё; упёрлись в стену — скорость гасится (иначе после препятствия NPC «выстреливает» вперёд)
		var stepped := on_f and want.length() > 0.5 and _step_up(want)
		var vh := Vector3(velocity.x - sep.x, 0, velocity.z - sep.z) / maxf(scale, 0.001)
		if not stepped and vh.length() < hv.length():
			hv = vh
	# сошёл с края ступеньки — сразу на следующую (не летит)
	if step_hold <= 0.0 and not is_on_floor() and vy <= 0.0 and vy > -3.5:
		var cd := KinematicCollision3D.new()
		if test_move(global_transform, Vector3(0, -NPC_STEP - 0.05, 0), cd) and cd.get_normal().y > 0.5:
			global_position += cd.get_travel()
	var dy := position.y - y0
	if on_f and dy < -0.12 * maxf(scale, 1.0):
		step_off -= dy          # сошёл со ступеньки — модель опускается плавно
	step_off = clampf(step_off, -0.5, 0.5)
	speed_now = Vector2(hv.x, hv.z).length() if mv.length() > 0.05 or hv.length() > 0.3 else 0.0
	sep = Vector3.ZERO
	if position.y < -20.0:
		position.y = game.world.h(position.x, position.z) + 1.0

## Капсула под позу: присел — ниже
func _fit_shape() -> void:
	if col_shape == null or not (col_shape.shape is CapsuleShape3D):
		return
	var cap := col_shape.shape as CapsuleShape3D
	var h := CROUCH_H if pose == "crouch" else 1.8
	if absf(cap.height - h) > 0.01:
		cap.height = h
		col_shape.position.y = h * 0.5

## Множитель скорости на склоне: в гору — медленнее (k — насколько), под гору — чуть быстрее
static func slope_k(n: Vector3, dir: Vector3, k: float) -> float:
	var h := Vector3(dir.x, 0, dir.z)
	if h.length() < 0.01 or n.y > 0.995:
		return 1.0
	var grade := -Vector3(n.x, 0, n.z).dot(h.normalized()) / maxf(n.y, 0.2)   # подъём на метр пути
	if grade > 0.0:
		return clampf(1.0 - grade * k, 0.45, 1.0)
	return clampf(1.0 - grade * 0.15, 1.0, 1.1)

## Ступенька: отвесный край не выше NPC_STEP и ровно наверху — шагаем на неё (модель догоняет плавно)
func _step_up(want: Vector3) -> bool:
	var dir := want.normalized()
	var xf := global_transform
	var up := Vector3(0, NPC_STEP, 0)
	if test_move(xf, up):
		return false
	xf.origin += up
	if test_move(xf, dir * 0.4):
		return false
	var colf := KinematicCollision3D.new()
	if not test_move(xf.translated(dir * 0.4), Vector3(0, -NPC_STEP - 0.05, 0), colf) or colf.get_normal().y < 0.6:
		return false
	var col := KinematicCollision3D.new()
	if not test_move(xf.translated(dir * 0.1), Vector3(0, -NPC_STEP - 0.05, 0), col):
		return false
	var rise := NPC_STEP - col.get_travel().length()
	if rise < 0.03:
		return false
	global_position += Vector3(0, rise + 0.005, 0)
	step_hold = 0.15
	vy = 0.0
	step_off -= rise
	return true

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
	if kind == "villager" and alive and (self.get("state") == "caged" or self.get("state") == "abandoned"):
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
		if dead_t > 1.5 and body_it.is_empty():
			y_offset -= dt * 0.3
		update_model(dt)
		return
	_fit_shape()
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
## Без типа у аргумента: уже удалённый объект нельзя передать в параметр типа Object (ошибка скрипта)
static func ok(t) -> bool:
	return is_instance_valid(t) and (t as Object).get("alive") == true
