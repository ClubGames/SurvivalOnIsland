class_name Story
extends RefCounted
## Сюжет (0.20) «Сигнал бедствия»: журнал капитана на обломках → передатчик на радиовышке →
## радиолампы с метеостанции островка (только на лодке) → починка и сеанс связи под натиском мародёров →
## спасательный катер у обломков на рассвете → титры. Дальше — остаться на острове или «Новая игра+».
## Прогресс у каждого игрока свой (хранится вместе с заданиями: сохранение и сеть — как у них).

const TX_TIME := 150.0          # сколько секунд держать связь
const TX_RANGE := 40.0          # не отходить от вышки дальше
const WAVE_T := 30.0            # мародёры подходят волнами
const RESCUE_FROM := 6.0        # катер ждёт у обломков с 6 до 10 утра
const RESCUE_TO := 10.0

## Этапы
const S_LOG := 0          # найти журнал на обломках
const S_RADIO := 1        # добраться до передатчика в серверной
const S_TUBES := 2        # найти радиолампы на островке
const S_REPAIR := 3       # починить передатчик
const S_TX := 4           # держать связь
const S_RESCUE := 5       # встретить катер
const S_DONE := 6         # спасён (остался на острове)

const LOG_TEXT := "«День 3. Шторм не стихает. Радиорубку залило, рация мертва. Если мы сядем на мель — к северу от курса есть остров с военной радиовышкой: с её передатчика можно вызвать береговую охрану, частота дежурная.\n\nВышку бросили давно. Серверную запирают на зелёную карту, а считыватель без генератора не работает — генератор стоит за бункером.\n\nСтарпом говорил: лампы в том передатчике сгорели ещё при прежних хозяевах, а запасные увезли на метеостанцию на островке у побережья. Вплавь туда не добраться — в проливах акулы. Нужна лодка.\n\nЕсли кто-то это читает — мы, видно, не дошли. Удачи».\n\n— запись капитана, последняя страница журнала"

var game
var stage := S_LOG
var tx_left := TX_TIME
var wave_t := 10.0
var warn_t := 0.0
var ng := 0                     # номер «Новой игры+» (0 — первое прохождение)
var spots := {}                 # где лежат вещи сюжета: log, tx, tubes, rescue (Vector3)
var its := {}                   # интерактивные объекты сюжета
var boat_node: Node3D = null
var boat_shown := false
var gen = null                  # генератор радиовышки (рубильник монумента)
var islet_name := "островке"

func _init(g) -> void:
	game = g

# ---------------- мир: журнал, передатчик, шкаф с лампами, катер ----------------
## Вызывается после генерации острова (у хозяина и у клиентов — одинаково)
func setup_world() -> void:
	var W = game.world
	var ss: Dictionary = W.story_spots
	gen = ss.get("radio_gen")
	# журнал — на столе в рубке капитана; если обломков нет (не бывает) — у места высадки
	var wr: Array = W.monuments_of("wreck")
	if ss.has("log"):
		spots["log"] = ss["log"]
	elif not wr.is_empty():
		spots["log"] = Vector3(float(wr[0]["x"]), float(wr[0]["baseY"]) + 1.0, float(wr[0]["z"]))
	if ss.has("tx"):
		spots["tx"] = ss["tx"]
	# лампы: метеостанция «Птичьего утёса»; нет такого островка — любой другой; нет островков — военная база
	if ss.has("tubes"):
		spots["tubes"] = ss["tubes"]
		islet_name = String(ss.get("tubes_name", islet_name))
	elif not (W.islets as Array).is_empty():
		var m: Dictionary = W.islets[0]
		var x := float(m["x"]) + 1.5
		var z := float(m["z"]) + 1.5
		spots["tubes"] = Vector3(x, float(W.h(x, z)) + 0.6, z)
		islet_name = String(m.get("name", "островок"))
	else:
		var mil: Array = W.monuments_of("military")
		if not mil.is_empty():
			spots["tubes"] = Vector3(float(mil[0]["x"]), float(mil[0]["baseY"]) + 0.8, float(mil[0]["z"]))
			islet_name = String(mil[0].get("name", "военной базе"))
	for k in ["log", "tx", "tubes"]:
		if spots.has(k):
			_add_it(k)
	if not wr.is_empty():
		spots["rescue"] = _rescue_spot(wr[0])
		_build_boat()

func _add_it(k: String) -> void:
	var p: Vector3 = spots[k]
	var nd: Node3D = null
	var nm := ""
	match k:
		"log":
			nm = "Журнал капитана"
			nd = _book(p)
		"tx":
			nm = "Передатчик"
		"tubes":
			nm = "Шкаф метеостанции"
	var it := {"type": "story", "sid": k, "name": nm, "pos": p, "node": nd}
	its[k] = it
	game.world.interactables.append(it)

## Книжка на столе — видно, что её можно взять
func _book(p: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = p + Vector3(0, -0.1, 0)
	n.rotation.y = 0.4
	var cover := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.24, 0.05, 0.32)
	cover.mesh = bx
	cover.material_override = Tex.color_mat(Color(0.35, 0.12, 0.08), {"roughness": 0.7})
	n.add_child(cover)
	var pages := MeshInstance3D.new()
	var bp := BoxMesh.new()
	bp.size = Vector3(0.22, 0.052, 0.3)
	pages.mesh = bp
	pages.position = Vector3(0.012, 0.0, 0)
	pages.material_override = Tex.color_mat(Color(0.92, 0.88, 0.76), {"roughness": 0.9})
	n.add_child(pages)
	game.world.root.add_child(n)
	return n

## Где встанет катер: вода глубиной 1.6–3 м ближе всего к обломкам
## Над водой ничего нет (корпус обломков, скалы монумента) — в радиусе катера
func _open_water(q: Vector3) -> bool:
	for o in [Vector3.ZERO, Vector3(3, 0, 0), Vector3(-3, 0, 0), Vector3(0, 0, 3), Vector3(0, 0, -3)]:
		var p: Vector3 = q + o
		var hit: Dictionary = game._ray(p + Vector3(0, 20, 0), p - Vector3(0, 6, 0), 1)
		if not hit.is_empty() and (hit["position"] as Vector3).y > 0.0:
			return false
	return true

func _rescue_spot(wr: Dictionary) -> Vector3:
	var W = game.world
	var c := Vector3(float(wr["x"]), 0, float(wr["z"]))
	var r := 14.0
	while r < 120.0:
		var n := maxi(16, int(r * 0.6))
		for i in n:
			var a := float(i) / n * TAU
			var q := c + Vector3(cos(a), 0, sin(a)) * r
			var hh: float = W.h(q.x, q.z)
			if hh < -1.6 and hh > -3.5 and _open_water(q):
				return Vector3(q.x, 0.05, q.z)
		r += 4.0
	return c + Vector3(30, 0.05, 0)

func _build_boat() -> void:
	var p: Vector3 = spots["rescue"]
	boat_node = Deploy.model("motor_boat")
	boat_node.scale = Vector3.ONE * 2.2
	boat_node.position = p
	var wr: Array = game.world.monuments_of("wreck")
	if not wr.is_empty():
		# нос — к берегу
		boat_node.rotation.y = atan2(-(float(wr[0]["x"]) - p.x), -(float(wr[0]["z"]) - p.z))
	# флаг береговой охраны на корме
	var pole := MeshInstance3D.new()
	pole.mesh = Models.cyl(0.015, 0.015, 1.2, 6)
	pole.position = Vector3(0, 1.1, 1.9)
	pole.material_override = Tex.color_mat(Color(0.8, 0.8, 0.8), {"metallic": 0.6})
	boat_node.add_child(pole)
	var flag := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(0.01, 0.3, 0.45)
	flag.mesh = fb
	flag.position = Vector3(0, 1.55, 2.15)
	flag.material_override = Tex.color_mat(Color(0.95, 0.45, 0.1), {"emission": Color(0.6, 0.2, 0.0), "emission_energy": 0.4})
	boat_node.add_child(flag)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.85, 0.6)
	lamp.omni_range = 9.0
	lamp.light_energy = 1.2
	lamp.position = Vector3(0, 1.2, 0)
	boat_node.add_child(lamp)
	boat_node.visible = false
	game.world.root.add_child(boat_node)
	its["rescue"] = {"type": "story", "sid": "rescue", "name": "Спасательный катер", "pos": p + Vector3(0, 0.9, 0), "node": boat_node}

func _set_boat(on: bool) -> void:
	if boat_node == null or on == boat_shown:
		return
	boat_shown = on
	boat_node.visible = on
	var it: Dictionary = its["rescue"]
	if on:
		game.world.interactables.append(it)
	else:
		game.world.interactables.erase(it)

# ---------------- E у вещей сюжета ----------------
func prompt(it: Dictionary) -> String:
	match String(it["sid"]):
		"log":
			return "[E] Прочитать: журнал капитана"
		"tx":
			if stage >= S_RESCUE:
				return "Передатчик — сигнал принят, катер идёт к обломкам"
			if stage == S_TX:
				return "Передатчик — идёт сеанс связи, ещё %d с" % ceili(tx_left)
			if not _powered():
				return "Передатчик — нет питания (запустите генератор за бункером)"
			if game.player.count("radio_tubes") > 0:
				return "[E] Вставить радиолампы и вызвать спасателей"
			return "[E] Осмотреть передатчик"
		"tubes":
			if stage >= S_TX or game.player.count("radio_tubes") > 0:
				return "Шкаф метеостанции — пусто"
			return "[E] Открыть шкаф метеостанции"
		"rescue":
			return "[E] Подняться на борт спасательного катера"
	return ""

func use(it: Dictionary) -> void:
	var hud = game.hud
	match String(it["sid"]):
		"log":
			game.sfx.play("open", 0.6)
			hud.show_note("Журнал капитана", LOG_TEXT)
			if stage == S_LOG:
				_to(S_RADIO)
		"tx":
			if stage >= S_TX:
				return
			if not _powered():
				hud.message("Передатчик без питания — запустите генератор за бункером.", "warn")
				return
			if game.player.count("radio_tubes") <= 0:
				hud.message("Передатчик цел, но гнёзда ламп пусты: лампы сгорели. Запасные — на метеостанции (%s). Туда — только на лодке." % islet_name, "warn")
				if stage < S_TUBES:
					_to(S_TUBES)
				return
			game.player.take("radio_tubes", 1)
			hud.inventory_changed()
			game.sfx.play("craft")
			tx_left = TX_TIME
			wave_t = 8.0
			_to(S_TX)
			hud.message("Лампы встали на место, передатчик ожил! Держите связь %d с — шум и свет привлекут мародёров." % int(TX_TIME), "warn")
		"tubes":
			if stage >= S_TX or game.player.count("radio_tubes") > 0:
				hud.message("В шкафу пусто.", "info")
				return
			game.player.give("radio_tubes", 1, true)
			hud.pickup("radio_tubes", 1)
			game.sfx.play("pickup")
			hud.message("Радиолампы в ящике с ватой — целые! Теперь — к передатчику на радиовышке.", "good")
			if stage < S_REPAIR:
				_to(S_REPAIR)
		"rescue":
			_to(S_DONE)
			game.story_rescued()

func _powered() -> bool:
	if gen == null:
		return true
	return bool(gen.get("on", false))

# ---------------- ход сюжета ----------------
func _to(s: int) -> void:
	stage = s
	_update_marker()
	match s:
		S_RADIO:
			game.hud.message("Новая цель: радиовышка (⚡ на карте). Нужны зелёная ключ-карта и генератор.", "info")
		S_TUBES:
			game.hud.message("Новая цель: радиолампы на метеостанции (%s). Постройте плот или моторку." % islet_name, "info")
		S_RESCUE:
			game.hud.message("Сигнал принят! «Говорит береговая охрана. Ждите катер у обломков вашего судна на рассвете». Встречайте его с 6 до 10 утра.", "good")
			game.sfx.play("coin")

func tick(dt: float) -> void:
	warn_t -= dt
	if stage == S_TX:
		var tx: Vector3 = spots.get("tx", game.player.position)
		var p: Vector3 = game.player.position
		if not game.player.alive:
			return
		if Vector2(p.x - tx.x, p.z - tx.z).length() > TX_RANGE:
			if warn_t <= 0.0:
				warn_t = 6.0
				game.hud.message("Связь прервётся: вернитесь к радиовышке!", "warn")
			return
		if not _powered():
			if warn_t <= 0.0:
				warn_t = 6.0
				game.hud.message("Генератор заглох — передатчик молчит. Запустите генератор снова!", "warn")
			return
		tx_left -= dt
		wave_t -= dt
		if wave_t <= 0.0:
			wave_t = WAVE_T
			if game.net.mode != "client":
				game._mon_raid(tx, 1 + (1 if game.is_night() else 0) + mini(ng, 2), game.player)
		if tx_left <= 0.0:
			_to(S_RESCUE)
	# катер у обломков — только утром
	if boat_node != null:
		_set_boat(stage == S_RESCUE and game.hour >= RESCUE_FROM and game.hour < RESCUE_TO)

func tracker_text() -> String:
	match stage:
		S_LOG:
			return "★ Обыщите обломки корабля: в рубке капитана мог уцелеть судовой журнал"
		S_RADIO:
			return "★ Найдите передатчик в серверной радиовышки (зелёная карта, генератор)"
		S_TUBES:
			return "★ Добудьте радиолампы на метеостанции (%s) — нужна лодка" % islet_name
		S_REPAIR:
			return "★ Вставьте лампы в передатчик на радиовышке (нужно питание)"
		S_TX:
			return "★ Держите связь у радиовышки: ещё %d с" % ceili(tx_left)
		S_RESCUE:
			if game.hour >= RESCUE_FROM and game.hour < RESCUE_TO:
				return "★ Катер у обломков корабля! Подплывите и поднимитесь на борт (до 10:00)"
			return "★ Встречайте спасательный катер у обломков корабля утром (6:00–10:00)"
	return ""

## Метка цели на карте и компасе (одна, сюжетная)
func _update_marker() -> void:
	var ms: Array = game.markers
	for i in range(ms.size() - 1, -1, -1):
		if (ms[i] as Dictionary).get("story", false):
			ms.remove_at(i)
	var key := ""
	match stage:
		S_LOG: key = "log"
		S_RADIO, S_REPAIR, S_TX: key = "tx"
		S_TUBES: key = "tubes"
		S_RESCUE: key = "rescue"
	if key == "" or not spots.has(key):
		return
	var p: Vector3 = spots[key]
	var nm := {"log": "Журнал капитана", "tx": "Передатчик", "tubes": "Радиолампы", "rescue": "Катер спасателей"}
	ms.append({"name": String(nm[key]), "x": p.x, "z": p.z, "col": 2, "shape": "star", "story": true})

# ---------------- сохранение (вместе с заданиями) ----------------
func to_dict() -> Dictionary:
	return {"stage": stage, "tx": tx_left, "ng": ng}

func from_dict(d: Dictionary) -> void:
	stage = clampi(int(d.get("stage", S_LOG)), S_LOG, S_DONE)
	tx_left = float(d.get("tx", TX_TIME))
	ng = int(d.get("ng", 0))
	# прерванный сеанс связи начинается заново (генератор после загрузки мог быть выключен)
	if stage == S_TX:
		tx_left = maxf(tx_left, TX_TIME * 0.5)
	_update_marker()
