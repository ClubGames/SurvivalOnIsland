class_name Arrows
extends Node3D
## Стрелы (0.18) — настоящие снаряды, а не луч: летят по баллистике (скорость + тяжесть), каждый шаг
## проверяют лучом отрезок пути и втыкаются туда, куда попали: в землю, дерево, стену или тело.
##  · урон считает тот, кто выстрелил (auth): игрок — у себя (клиент шлёт попадание хозяину), NPC — хозяин;
##    у остальных стрела летит только для вида;
##  · в живых и убитых стрела остаётся торчать: стрелы NPC исчезают через 5 минут, стрелы игроков —
##    вместе с телом; их можно вынуть из инвентаря тела (Main.on_body_arrow);
##  · промахи торчат из земли минуту, в воде тонут.

const SPEED := 70.0            # м/с — лук игрока
const NPC_SPEED := 52.0        # NPC натягивают слабее
const GRAV := 7.0              # «тяжесть» стрелы: на 40 м падает примерно на метр
const FLY_MAX := 5.0           # дольше не летит (улетела в небо или за край)
const NPC_STUCK := 300.0       # стрелы NPC в телах — 5 минут
const GROUND_STUCK := 60.0     # промах в землю или стену
const CAP_FLY := 48
const CAP_STUCK := 220
const WATER_Y := -1.25

var game
## Летящие: {node, pos, vel, t, src, dmg, player, auth, wid}
var flying: Array = []
## Воткнувшиеся: {node, t (−1 — пока цел носитель), player, actor}
var stuck: Array = []
var _free: Array = []

func setup(g) -> void:
	game = g

## Скорость, чтобы стрела со скоростью spd попала из from в to с учётом падения (для NPC)
static func aim_vel(from: Vector3, to: Vector3, spd: float) -> Vector3:
	var d := to - from
	var t := d.length() / spd
	d.y += 0.5 * GRAV * t * t
	return d.normalized() * spd

## Пустить стрелу. opts: src (кто стрелял), dmg, player (стрела игрока), auth (этот компьютер считает урон), wid
func shoot(from: Vector3, vel: Vector3, opts: Dictionary = {}) -> Dictionary:
	if flying.size() >= CAP_FLY:
		_drop(flying.pop_front())
	var n := _node()
	var e := {"node": n, "pos": from, "vel": vel, "t": 0.0, "src": opts.get("src"), "dmg": float(opts.get("dmg", 0.0)),
		"player": bool(opts.get("player", false)), "auth": bool(opts.get("auth", false)), "wid": String(opts.get("wid", "bow"))}
	flying.append(e)
	_place(n, from, vel)
	return e

func tick(dt: float) -> void:
	var i := flying.size() - 1
	while i >= 0:
		var e: Dictionary = flying[i]
		if _step(e, dt):
			flying.remove_at(i)
		i -= 1
	i = stuck.size() - 1
	while i >= 0:
		var s: Dictionary = stuck[i]
		var n = s["node"]
		var gone := not is_instance_valid(n)
		if not gone and float(s["t"]) >= 0.0:
			s["t"] = float(s["t"]) - dt
			gone = float(s["t"]) <= 0.0
		if not gone and s["actor"] != null and not is_instance_valid(s["actor"]):
			gone = true
		if gone:
			if is_instance_valid(n):
				(n as Node).queue_free()
			stuck.remove_at(i)
		i -= 1

## Шаг полёта; true — стрела больше не летит
func _step(e: Dictionary, dt: float) -> bool:
	e["t"] = float(e["t"]) + dt
	var p0: Vector3 = e["pos"]
	var v0: Vector3 = e["vel"]
	var v1 := v0 + Vector3(0, -GRAV * dt, 0)
	var p1 := p0 + (v0 + v1) * 0.5 * dt
	var hit := _ray(p0, p1, e)
	if not hit.is_empty():
		_hit(e, hit, (p1 - p0).normalized())
		return true
	e["pos"] = p1
	e["vel"] = v1
	if p1.y < WATER_Y - 0.2 or float(e["t"]) > FLY_MAX:
		_drop(e)
		return true
	_place(e["node"], p1, v1)
	return false

func _ray(a: Vector3, b: Vector3, e: Dictionary) -> Dictionary:
	if game == null or game.game3d == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(a, b, 1 | 2 | 4)
	var ex: Array[RID] = []
	var src = e["src"]
	if src != null and is_instance_valid(src) and src is CollisionObject3D:
		ex.append((src as CollisionObject3D).get_rid())
	q.exclude = ex
	q.hit_from_inside = false
	return game.game3d.get_world_3d().direct_space_state.intersect_ray(q)

## Попадание: урон (если считаем его мы) и стрела торчит в цели
func _hit(e: Dictionary, r: Dictionary, dir: Vector3) -> void:
	var col = r["collider"]
	var point: Vector3 = r["position"]
	var n: Node3D = e["node"]
	var src = e["src"]
	if not is_instance_valid(src):
		src = null     # стрелок погиб или исчез, пока стрела летела
	if col is Actor and not (col is NetPlayer):
		var a: Actor = col
		var dmg_ok := bool(e["auth"]) and a.alive and not a.removed
		if dmg_ok and bool(e["player"]) and (a.faction == "villager" or a.faction == "trader" or a.faction == "guard"):
			game.hud.message("Житель: «Эй! Не стреляй в своих!»", "warn")
			_drop(e)
			return
		if dmg_ok and not bool(e["player"]) and _friendly(src, a):
			dmg_ok = false
		if dmg_ok:
			var head := point.y - a.position.y > 1.52 and not (a is Animal)
			var dmg := float(e["dmg"]) * (2.0 if head else 1.0)
			if bool(e["player"]) and src == game.player:
				game.hud.hit_marker(head)
				game.sfx.play("hit")
				game.on_player_arrow_in(a)
			game.damage_actor(a, dmg, (src if is_instance_valid(src) else null), dir)
		_stick_actor(n, a, point, dir, bool(e["player"]))
		return
	if col == game.player or col is NetPlayer:
		# в игрока: урон, стрела ломается (в своём экране торчащих стрел не видно)
		if bool(e["auth"]) and col.get("alive") == true:
			game.damage_actor(col, float(e["dmg"]), (src if is_instance_valid(src) else null), dir)
		_drop(e)
		return
	# земля, дерево, постройка
	game.fx.impact(point, Color(0.5, 0.45, 0.38), 3)
	if bool(e["auth"]) and bool(e["player"]) and col is Node and (col as Node).has_meta("build"):
		var bb: Dictionary = (col as Node).get_meta("build")
		game.build_op(bb, "damage", float(e["dmg"]) * 0.5 * Building.armor_of(bb))
	n.position = point + dir * 0.18
	_orient(n, dir)
	_add_stuck(n, GROUND_STUCK, false, null)

## Союзник стрелка — NPC не ранят своих шальной стрелой
func _friendly(src, a: Actor) -> bool:
	if src == null or not is_instance_valid(src) or not (src is Actor):
		return false
	var sf := String(src.faction)
	var af := String(a.faction)
	if sf == af:
		return true
	var town := ["villager", "trader", "guard"]
	return town.has(sf) and town.has(af)

## Стрела торчит в теле: прикреплена к туловищу модели и падает вместе с ним
func _stick_actor(n: Node3D, a: Actor, point: Vector3, dir: Vector3, by_player: bool) -> void:
	var holder: Node3D = a
	if a.model != null and is_instance_valid(a.model) and a.model.body != null:
		holder = a.model.body
	n.position = point + dir * 0.24
	_orient(n, dir)
	var gt := n.global_transform
	remove_child(n)
	holder.add_child(n)
	n.global_transform = gt
	n.set_meta("parrow", by_player)
	_add_stuck(n, -1.0 if by_player else NPC_STUCK, by_player, a)

func _add_stuck(n: Node3D, t: float, by_player: bool, a) -> void:
	stuck.append({"node": n, "t": t, "player": by_player, "actor": a})
	if stuck.size() > CAP_STUCK:
		# самые старые временные стрелы уходят первыми
		for k in stuck.size():
			var s: Dictionary = stuck[k]
			if float(s["t"]) >= 0.0:
				if is_instance_valid(s["node"]):
					(s["node"] as Node).queue_free()
				stuck.remove_at(k)
				break

## Стрелы игроков, торчащие в теле (видимые)
static func player_arrows_in(a: Node) -> Array:
	var out: Array = []
	if a == null or not is_instance_valid(a):
		return out
	for c in a.find_children("*", "Node3D", true, false):
		if c.has_meta("parrow") and bool(c.get_meta("parrow")):
			out.append(c)
	return out

## Из тела вынули стрелы: лишние торчащие стрелы игроков убираем, чтобы их было столько же, сколько в инвентаре тела
func sync_body(a: Node, n_items: int) -> void:
	var list := player_arrows_in(a)
	var extra := list.size() - maxi(0, n_items)
	for k in maxi(0, extra):
		var nd: Node3D = list[k]
		nd.set_meta("parrow", false)
		nd.queue_free()

func _drop(e: Dictionary) -> void:
	var n = e["node"]
	if is_instance_valid(n):
		(n as Node3D).visible = false
		if (n as Node).get_parent() == self:
			_free.append(n)
		else:
			(n as Node).queue_free()

func _place(n: Node3D, p: Vector3, v: Vector3) -> void:
	n.position = p
	_orient(n, v)

func _orient(n: Node3D, v: Vector3) -> void:
	if v.length() > 0.001:
		var d := v.normalized()
		n.basis = Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.999 else Vector3.FORWARD)

func _node() -> Node3D:
	while not _free.is_empty():
		var f = _free.pop_back()
		if is_instance_valid(f):
			(f as Node3D).visible = true
			return f
	var n := make_arrow()
	add_child(n)
	return n

## Модель стрелы: древко, наконечник, оперение. Смотрит наконечником в −Z
static func make_arrow() -> Node3D:
	var n := Node3D.new()
	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.008
	cm.bottom_radius = 0.008
	cm.height = 0.72
	cm.radial_segments = 5
	cm.rings = 1
	shaft.mesh = cm
	shaft.rotation.x = PI / 2.0
	shaft.material_override = Tex.color_mat(Color(0.55, 0.4, 0.25))
	n.add_child(shaft)
	var tip := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.0
	tm.bottom_radius = 0.02
	tm.height = 0.07
	tm.radial_segments = 4
	tm.rings = 1
	tip.mesh = tm
	tip.rotation.x = -PI / 2.0
	tip.position.z = -0.39
	tip.material_override = Tex.color_mat(Color(0.35, 0.35, 0.37))
	n.add_child(tip)
	for k in 2:
		var f := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(0.05, 0.002, 0.11) if k == 0 else Vector3(0.002, 0.05, 0.11)
		f.mesh = fb
		f.position.z = 0.3
		f.material_override = Tex.color_mat(Color(0.92, 0.9, 0.85))
		n.add_child(f)
	for c in n.get_children():
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

## Убрать всё (новая игра, загрузка)
func clear() -> void:
	for e in flying:
		_drop(e)
	flying.clear()
	for s in stuck:
		if is_instance_valid(s["node"]):
			(s["node"] as Node).queue_free()
	stuck.clear()
