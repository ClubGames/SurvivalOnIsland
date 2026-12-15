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
# 0.27: здоровье (присылает владелец), реплика над головой, звуки жестов
var net_hp := 100
var bubble: Label3D
var bubble_t := 0.0
var snd_t := 0.0
var _lbl_key := ""

func setup_net(g, pid: int, nm: String, pos: Vector3, lk: Dictionary = {}) -> void:
	var opts := {"hp": 100.0}
	if not lk.is_empty():
		opts["look"] = lk
	setup(g, "player", pos, opts)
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
		refresh_label()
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

## 0.36: игрок сменил внешность (редактор персонажа, зеркало) — модель собирается заново
func set_look(lk: Dictionary) -> void:
	if model == null or not is_instance_valid(model):
		return
	var old := model
	var g := String(old.gesture)
	var gt := float(old.gesture_t)
	model = Humanoid.new()
	model.app = lk
	model.build("player", weapon_id)
	add_child(model)
	model.gesture = g
	model.gesture_t = gt
	if not alive:
		model.animate(phase, 0.0, pose, 0.0, maxf(dead_t, 2.0), false)
	remove_child(old)
	old.queue_free()

## Урон по другому игроку считает его владелец (с учётом брони); здесь только кровь и отправка
func take_damage(amount: float, source: Object, dir: Vector3) -> void:
	if not alive:
		return
	# 0.27: по своим из команды урона нет
	if source == game.player and game.net.is_mate(self):
		game.hud.hint_once("ff", "%s — ваш товарищ по команде: урона нет" % net_name)
		return
	game.fx.blood(chest_pos(), dir, 8, false)
	var from := position - dir * 3.0
	if source != null and is_instance_valid(source) and source is Node3D:
		from = (source as Node3D).global_position
	game.net.send_hit(peer_id, amount, from, game.net.name_of(source))

func net_tick(dt: float) -> void:
	_bubble_tick(dt)
	if not alive:
		dead_t += dt
		update_model(dt)
		return
	_gesture_sounds()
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
	if not alive or downed or (sitting and Gestures.is_body(id)):
		id = ""
	model.play_gesture(id)
	snd_t = 0.0
	if id != "":
		game.gesture_reply(position, id)

## 0.27: звуки жеста (хлопки, свист, «эй!») — громкость по расстоянию до нас
func _gesture_sounds() -> void:
	var g := String(model.gesture)
	var t := float(model.gesture_t)
	if g == "":
		snd_t = 0.0
		return
	if t < snd_t:
		snd_t = 0.0
	if game.player != null:
		for nm in Gestures.sounds_between(g, snd_t, t):
			game.sfx.at(nm, position.distance_to(game.player.position), 0.05, 0.9)
	snd_t = t

## 0.27: здоровье от владельца — товарищам по команде видно в подписи и на карте
func set_net_hp(v: int) -> void:
	net_hp = clampi(v, 0, 100)
	refresh_label()

## Подпись над головой: имя; ранен — красным; товарищ по команде — зелёным, со здоровьем, видно издалека и сквозь стены
func refresh_label() -> void:
	if label == null:
		return
	var mate: bool = game.net.is_mate(self)
	var key := "%s|%s|%s|%d" % [net_name, downed, mate, int(ceil(net_hp / 5.0)) if mate else 0]
	if key == _lbl_key:
		return
	_lbl_key = key
	if downed:
		label.text = "%s — ранен" % net_name
		label.modulate = Color(1.0, 0.45, 0.4)
	elif mate:
		label.text = "%s · %d%%" % [net_name, net_hp]
		label.modulate = Color(0.62, 1.0, 0.55)
	else:
		label.text = net_name
		label.modulate = Color(1.0, 0.95, 0.8)
	label.no_depth_test = mate
	label.visibility_range_end = 120.0 if mate else 45.0

## 0.27: сообщение в чате — облачко над головой на несколько секунд
func say(text: String) -> void:
	if bubble == null:
		bubble = Label3D.new()
		bubble.position.y = 2.55
		bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		bubble.font_size = 34
		bubble.pixel_size = 0.0055
		bubble.outline_size = 9
		bubble.outline_modulate = Color(0.05, 0.05, 0.06, 0.9)
		bubble.modulate = Color(1, 1, 1)
		bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bubble.width = 520.0
		bubble.visibility_range_end = 40.0
		add_child(bubble)
	bubble.text = text
	bubble.visible = true
	bubble_t = clampf(3.0 + text.length() * 0.06, 3.5, 9.0)

func _bubble_tick(dt: float) -> void:
	if bubble == null or not bubble.visible:
		return
	bubble_t -= dt
	var a := clampf(bubble_t / 0.6, 0.0, 1.0)
	bubble.modulate.a = a
	bubble.outline_modulate.a = 0.9 * a
	if bubble_t <= 0.0:
		bubble.visible = false
