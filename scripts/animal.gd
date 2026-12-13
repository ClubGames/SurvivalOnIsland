class_name Animal
extends Actor
## Дикие животные острова:
##  олень — пугливый, убегает от игрока (присядьте, чтобы подойти ближе);
##  кабан — мирный, пока не подойдёшь вплотную или не ранишь: тогда бросается в атаку;
##  волк — ходит стаями по 2–3, охотится на игроков (ночью злее и видит дальше);
##  пещерник (0.33) — слепой хищник больших пещер: слышит шаги в темноте, боится огня и ламп, из пещеры не уходит.
## Убитое животное остаётся тушей: её разделывают [E] режущим инструментом — мясо, шкура, жир (0.18).

const SPECIES := {
	"deer": {"name": "Олень", "hp": 70.0, "walk": 1.5, "run": 7.4, "meat": [4, 6], "hide": [3, 5], "fat": [1, 3], "r": 0.3, "len": 1.05, "h": 1.0},
	"boar": {"name": "Кабан", "hp": 110.0, "walk": 1.3, "run": 6.4, "meat": [5, 8], "hide": [2, 4], "fat": [3, 5], "dmg": 15.0, "reach": 1.7, "r": 0.33, "len": 0.95, "h": 0.72},
	"wolf": {"name": "Волк", "hp": 75.0, "walk": 2.1, "run": 7.1, "meat": [2, 3], "hide": [3, 4], "fat": [1, 2], "dmg": 11.0, "reach": 1.6, "r": 0.28, "len": 0.92, "h": 0.74},
	"lurker": {"name": "Пещерник", "hp": 110.0, "walk": 1.7, "run": 7.4, "meat": [2, 4], "hide": [2, 3], "fat": [2, 3], "dmg": 17.0, "reach": 1.7, "r": 0.28, "len": 1.05, "h": 0.68},
}

var species := "deer"
var spec: Dictionary = {}
var home := Vector3.ZERO      # центр участка, где животное бродит
var goal = null
var wait_t := 0.0
var flee_from = null          # Vector3 — откуда убегаем
var flee_t := 0.0
var alert_t := 0.0
var pack: Array = []          # волки: общая стая (один массив на всех членов)
var sound_t := 0.0
var frozen := false           # для скриншотов автотеста: стоит на месте

func _make_model() -> Humanoid:
	var b := Beast.new()
	b.species = species
	return b

func setup_animal(g, sp: String, pos: Vector3, yw: float = INF) -> void:
	species = sp if SPECIES.has(sp) else "deer"
	spec = SPECIES[species]
	var opts := {"hp": float(spec["hp"])}
	if yw != INF:
		opts["yaw"] = yw
	setup(g, species, pos, opts)
	faction = "animal"
	accel = 24.0        # звери срываются с места резко
	can_climb = false   # звери по лестницам не лазают
	home = position
	wait_t = randf_range(0.0, 6.0)
	sound_t = randf_range(5.0, 25.0)
	# коллизия — коробка по размерам тела, от земли до спины (иначе зверь «тонет» в земле)
	for c in get_children():
		if c is CollisionShape3D:
			var bx := BoxShape3D.new()
			var hh := float(spec["h"])
			bx.size = Vector3(float(spec["r"]) * 2.0, hh - 0.06, float(spec["len"]) + 0.15)
			(c as CollisionShape3D).shape = bx
			(c as CollisionShape3D).position = Vector3(0, hh * 0.5 + 0.04, 0.05)

func head_pos() -> Vector3:
	return position + Vector3(sin(yaw) * 0.55, float(spec.get("h", 0.8)) + 0.15 + y_offset, cos(yaw) * 0.55)

func chest_pos() -> Vector3:
	return position + Vector3(0, float(spec.get("h", 0.8)) * 0.65 + y_offset, 0)

func is_pack_leader() -> bool:
	for m in pack:
		if is_instance_valid(m) and m.alive:
			return m == self
	return true

func pack_leader():
	for m in pack:
		if is_instance_valid(m) and m.alive:
			return m
	return self

func on_hurt(src: Object) -> void:
	if src == null or not is_instance_valid(src):
		return
	match species:
		"deer":
			_flee(src.position, 9.0)
		_:
			if hp < max_hp * 0.25:
				_flee(src.position, 8.0)
				return
			target = src
			alert_t = 14.0
			if species == "boar":
				game.sound_at("grunt", position, 0.06)
			else:
				for m in pack:
					if is_instance_valid(m) and m.alive and m != self:
						m.target = src
						m.alert_t = 14.0

func _flee(from: Vector3, t: float) -> void:
	flee_from = from
	flee_t = t
	target = null
	alert_t = 0.0
	goal = null

func die(src: Object) -> void:
	super.die(src)
	pack.erase(self)
	game.on_kill(self, src)

## Добыча с туши (лучшим инструментом)
func carcass() -> Dictionary:
	return butcher_yield(species, 1.0)

## Разделка туши вида sp инструментом с множителем k (булыжник 0.6 … мачете/меч 1.0): мясо, шкура, жир
static func butcher_yield(sp: String, k: float) -> Dictionary:
	var spec_: Dictionary = SPECIES.get(sp, SPECIES["deer"])
	var out := {}
	for pair in [["raw_meat", "meat"], ["hide", "hide"], ["fat", "fat"]]:
		var r: Array = spec_[pair[1]]
		var n := maxi(1, roundi(randi_range(int(r[0]), int(r[1])) * k))
		out[pair[0]] = n
	# 0.22: травоядные дают и навоз — удобрение для грядок
	if sp == "deer" or sp == "boar":
		out["manure"] = maxi(1, roundi(randi_range(1, 2) * k))
	return out

## Кого животное замечает: игроков с учётом приседа и ночи
func _see_player(rng: float):
	var g = game
	var best = null
	var bd := INF
	var night: bool = g.is_night()
	for p in g.all_players():
		if not p.alive:
			continue
		var r := rng * (0.55 if p.crouching else 1.0) * (0.75 if night and species == "deer" else 1.0)
		if species == "wolf" and night:
			r = rng * 1.35 * (0.7 if p.crouching else 1.0)
		var d := dist_to(p.position)
		if d < r and d < bd:
			bd = d
			best = p
	return best

func ai(dt: float) -> void:
	var g = game
	if frozen:
		stop()
		return
	sound_t -= dt
	if sound_t <= 0.0:
		sound_t = randf_range(12.0, 30.0)
		if species == "wolf" and g.is_night() and is_pack_leader():
			g.sound_at("howl", position, 0.015, 0.9)
		elif species == "boar":
			g.sound_at("grunt", position, 0.08, 0.6)
		elif species == "lurker":
			g.sound_at("growl", position, 0.1, 0.5)
	# бегство
	if flee_t > 0.0:
		flee_t -= dt
		var fv: Vector3 = flee_from if flee_from is Vector3 else position
		var away := position - fv
		away.y = 0
		if away.length() < 0.1:
			away = Vector3(sin(yaw), 0, cos(yaw))
		move_to(position + away.normalized() * 12.0, float(spec["run"]), dt, 0.3)
		if flee_t <= 0.0 and species != "lurker":
			home = position
		return
	if think <= 0.0:
		think = randf_range(0.35, 0.55)
		match species:
			"deer":
				var p = _see_player(24.0)
				if p != null:
					_flee(p.position, randf_range(5.0, 8.0))
					return
				var z = g.find_target(self, ["zombie", "bandit"], 14.0)
				if z != null:
					_flee(z.position, 5.0)
					return
				# волк рядом
				for a in g.actors:
					if a is Animal and a.alive and a.species == "wolf" and dist_to(a.position) < 16.0:
						_flee(a.position, 6.0)
						return
			"boar":
				if not Actor.ok(target) or alert_t <= 0.0:
					var p2 = _see_player(5.5)
					if p2 != null:
						target = p2
						alert_t = 10.0
						g.sound_at("grunt", position, 0.06)
			"lurker":
				if not Actor.ok(target) or alert_t <= 0.0:
					# слепой: слышит шаги (присевшего — вдвое ближе), нападает только в темноте своей пещеры
					var p5 = _see_player(15.0)
					if p5 != null:
						var cv := Caves.cave_at(g.world, home)
						var in_cave := cv.is_empty() or Caves.inside_cave(cv, p5.position) or dist_to(p5.position) < 6.0
						if in_cave and Caves.light_near(g, p5.position) == Vector3.INF:
							target = p5
							alert_t = 12.0
							g.sound_at("growl", position, 0.06, 1.1)
			"wolf":
				if not Actor.ok(target) or alert_t <= 0.0:
					var p3 = _see_player(26.0)
					# из-за кустов волк всё равно чует добычу вблизи; дальше нужна прямая видимость
					if p3 != null and (dist_to(p3.position) < 12.0 or g.line_of_sight(head_pos() + Vector3(0, 0.8, 0), p3.eye_pos())):
						for m in pack:
							if is_instance_valid(m) and m.alive:
								m.target = p3
								m.alert_t = 18.0
						if pack.is_empty():
							target = p3
							alert_t = 18.0
						g.sound_at("growl", position, 0.06)
	alert_t -= dt
	if Actor.ok(target) and alert_t > 0.0 and species != "deer":
		_attack(dt)
		return
	target = null
	_wander(dt)

func _attack(dt: float) -> void:
	var g = game
	var t = target
	var tp: Vector3 = t.position
	var d := dist_to(tp)
	if d > 34.0 or (t.get("swimming") == true):
		target = null
		alert_t = 0.0
		return
	var reach := float(spec["reach"])
	if species == "lurker":
		# свет у добычи или у самого зверя — отступает в темноту и шипит; из пещеры не уходит
		var lt := Caves.light_near(g, tp)
		if lt == Vector3.INF:
			lt = Caves.light_near(g, position, Caves.LIGHT_R - 1.5)
		if lt != Vector3.INF:
			_flee(lt, 2.5)
			if randf() < 0.5:
				g.sound_at("growl", position, 0.06, 0.8)
			return
		if dist_to(home) > 26.0:
			target = null
			alert_t = 0.0
			goal = home
			return
	if species == "wolf":
		# волки боятся огня: к игроку у горящего костра не подходят, кружат поодаль
		var fire := _fire_near(tp, 7.0)
		if fire != Vector3.INF:
			if dist_to(fire) < 10.0:
				_flee(fire, 2.5)
				return
			stop()
			face_to(tp, dt, 4.0)
			if randf() < dt * 0.15:
				g.sound_at("growl", position, 0.06, 0.7)
			return
	if reach_d(tp) > reach:
		var side := 0.0
		if species == "wolf" and d > 4.0:
			# волки заходят с разных сторон
			side = (float(id % 3) - 1.0) * 0.5
		var a := atan2(tp.x - position.x, tp.z - position.z) + side
		var dest := tp if side == 0.0 else position + Vector3(sin(a), 0, cos(a)) * minf(d, 6.0)
		move_to(dest, float(spec["run"]), dt, reach * 0.8)
	else:
		stop()
		face_to(tp, dt, 10.0)
		if cool <= 0.0:
			cool = 1.25 if species == "boar" else 0.95
			attack_anim = 1.0
			g.sound_at("grunt" if species == "boar" else "growl", position, 0.06, 0.8)
			var dmg := float(spec["dmg"])
			set_pending(0.22, func():
				if alive and Actor.ok(t) and reach_d(t.position) < reach + 0.7:
					g.damage_actor(t, dmg, self, Vector3.ZERO)
			)

func _wander(dt: float) -> void:
	var g = game
	var spd := float(spec["walk"])
	if species == "wolf" and not pack.is_empty() and not is_pack_leader():
		# стая держится за вожаком
		var L = pack_leader()
		var i := pack.find(self)
		var off := Vector3(cos(i * 2.1) * 2.5, 0, sin(i * 2.1) * 2.5)
		var dst: Vector3 = L.position + off
		if dist_to(dst) > 1.5:
			move_to(dst, spd * (1.6 if dist_to(dst) > 8.0 else 1.1), dt, 1.0)
		else:
			stop()
			face_to(L.position + Vector3(sin(L.yaw), 0, cos(L.yaw)) * 5.0, dt, 2.0)
		return
	if goal == null:
		wait_t -= dt
		stop()
		if wait_t <= 0.0 and species == "lurker":
			goal = Caves.wander_point(g.world, home)
			wait_t = randf_range(4.0, 12.0)
		elif wait_t <= 0.0:
			var rr := 30.0 if species == "wolf" else 18.0
			for k in 6:
				var a := randf() * TAU
				var r := randf_range(5.0, rr)
				var p := home + Vector3(cos(a) * r, 0, sin(a) * r)
				var hh: float = g.world.h(p.x, p.z)
				if hh > 0.8 and g.world.near_monument(p.x, p.z, 4.0).is_empty():
					goal = p
					break
			wait_t = randf_range(3.0, 10.0)
	elif move_to(goal, spd, dt, 0.8):
		goal = null

## Ближайший огонь (костёр, печь, кострища деревень) в радиусе r от точки
func _fire_near(p: Vector3, r: float) -> Vector3:
	for f in game.torch_points():
		var tv: Vector3 = f
		if Vector2(tv.x - p.x, tv.z - p.z).length() < r:
			return tv
	for f in game.world.fires:
		var fv: Vector3 = f
		if Vector2(fv.x - p.x, fv.z - p.z).length() < r:
			return fv
	return Vector3.INF
