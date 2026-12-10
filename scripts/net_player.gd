class_name NetPlayer
extends Actor
## Другой игрок в сетевой игре: модель человека, которая повторяет присланные владельцем
## позицию, поворот и оружие. В неё можно стрелять — урон уходит владельцу по сети.

var peer_id := 0
var crouching := false
var sitting := false           # 0.25: сидит на стуле или скамье
var net_target := Vector3.ZERO
var net_yaw_t := 0.0
var has_state := false
var weapon_id := ""
var label: Label3D
var downed := false     # ранен: лежит и ждёт помощи
var net_name := ""

func setup_net(g, pid: int, nm: String, pos: Vector3) -> void:
	setup(g, "player", pos, {"hp": 100.0})
	peer_id = pid
	faction = "player"
	display_name = nm
	net_name = nm
	net_target = position
	net_yaw_t = rotation.y
	label = Label3D.new()
	label.text = nm
	label.position.y = 2.15
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 42
	label.pixel_size = 0.006
	label.outline_size = 10
	label.modulate = Color(1.0, 0.95, 0.8)
	label.visibility_range_end = 45.0
	label.no_depth_test = false
	add_child(label)

func eye_pos() -> Vector3:
	if downed:
		return position + Vector3(0, 0.45, 0)
	return position + Vector3(0, 1.2 if sitting else (1.05 if crouching else 1.65), 0)

func head_pos() -> Vector3:
	return eye_pos() + Vector3(0, 0.1, 0)

func chest_pos() -> Vector3:
	if downed:
		return position + Vector3(0, 0.3, 0)
	return position + Vector3(0, 0.9 if sitting else (0.85 if crouching else 1.25), 0)

## Состояние от владельца: позиция, поворот, скорость, флаги (1 — жив, 2 — присел, 4 — целится, 8 — ранен, 16 — сидит), оружие
func apply_state(p: Vector3, yw: float, spd: float, flags: int, wid: String) -> void:
	var now_alive := (flags & 1) != 0
	if not has_state or p.distance_to(position) > 6.0 or (now_alive and not alive):
		position = p
		rotation.y = yw
	has_state = true
	net_target = p
	net_yaw_t = yw
	speed_now = spd
	aiming = (flags & 4) != 0
	var dn := (flags & 8) != 0 and now_alive
	crouching = (flags & 2) != 0 and not dn
	sitting = (flags & 16) != 0 and not dn
	if dn != downed:
		downed = dn
		model.play_gesture("")
		pose = "downed" if dn else "normal"
		label.text = ("%s — ранен" % net_name) if dn else net_name
		label.modulate = Color(1.0, 0.45, 0.4) if dn else Color(1.0, 0.95, 0.8)
	var w := "" if wid == "fists" else wid
	if w != weapon_id:
		weapon_id = w
		model.set_weapon(w)
	if now_alive != alive:
		alive = now_alive
		model.play_gesture("")
		dead_t = 0.0
		collision_layer = 2 if alive else 0
		if alive:
			hp = max_hp
			model.body.rotation.x = 0.0
			model.body.position.y = 0.0

## Урон по другому игроку считает его владелец (с учётом брони); здесь только кровь и отправка
func take_damage(amount: float, source: Object, dir: Vector3) -> void:
	if not alive:
		return
	game.fx.blood(chest_pos(), dir, 8, false)
	var from := position - dir * 3.0
	if source != null and is_instance_valid(source) and source is Node3D:
		from = (source as Node3D).global_position
	game.net.send_hit(peer_id, amount, from, game.net.name_of(source))

func net_tick(dt: float) -> void:
	if not alive:
		dead_t += dt
		update_model(dt)
		return
	var k := minf(1.0, dt * 12.0)
	position = position.lerp(net_target, k)
	rotation.y += Actor.wrap_angle(net_yaw_t - rotation.y) * k
	# присел — настоящая поза на корточках (колени, 0.19), а не сплющенная модель
	if not downed:
		pose = "sit" if sitting else ("crouch" if crouching else "normal")
	_fit_shape()
	update_model(dt)

func tick(dt: float, _scale: float = 1.0) -> void:
	net_tick(dt)

## 0.26: игрок показал эмоцию ("" — прервал)
func play_gesture(id: String) -> void:
	if not alive or downed:
		id = ""
	model.play_gesture(id)
	if id != "":
		game.gesture_reply(position, id)
