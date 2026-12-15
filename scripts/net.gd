class_name Net
extends Node
## Сетевая игра по локальной сети (до 4 игроков, PvP).
## Хозяин (host) ведёт мир: NPC, сундуки, ресурсы, постройки, время суток — и сохраняет партию.
## Клиент генерирует тот же остров по сиду, получает состояние мира и снимки NPC 20 раз в секунду.
## Своего персонажа (движение, инвентарь, голод) каждый игрок ведёт сам и рассылает остальным позицию.
## Урон по другому игроку считает его владелец (с учётом брони). Поиск игр — широковещательный UDP.

const PORT := 47777
const DISCOVERY_PORT := 47778
const MAX_PLAYERS := 4
const PROTO := 23   # 23 — внешность игроков из редактора персонажа (p_look, looks в мире); 22 — пещеры 0.35: жаровни и алтарь (c_brazier, печать и порядок в состоянии алтаря); 21 — машины и мотоциклы (езда, сигнал), нефть, перегонный куб, нефтекачалка; 20 — чат, быстрые фразы, команды, здоровье в состоянии игрока, жесты для зашедших позже; 19 — эмоции игроков (p_gesture); 18 — фермерство: грядки, компостер, поля деревень; 17 — версия рельефа в приветствии, наклон предметов по склону; 16 — погода, сюжет, лодки, акулы, островки; 15 — NPC приседают (поза crouch), уворачиваются; 14 — бананы на растениях, плоды на кактусах, смола на стволах, кокосы с пальм; 13 — настоящие стрелы, тела с инвентарём, разделка, светильники; 12 — большой остров с биомами; 11 — задания жителей, репутация, стражник-компаньон; 10 — шкаф строителя, дым перед налётом; 9 — ранение и подъём товарища, сброс груза, кровавая луна, налёт на базу; 8 — исчезающие ящики (ящики в глуши переезжают), модули на оружии; 7 — двери с ключ-картами, рубильники и взлом на монументах; 6 — колючки на земле, поджог факелом от гостя, сцены монументов; 5 — колючки на стенах, сундуки
const SNAP_DT := 0.05
const STATE_DT := 0.05
const STASH_DT := 10.0
const DISC_DT := 1.0

signal found_changed
signal status_changed

var game
var mode := ""            # "" — одиночная игра, "host" — хозяин, "client" — подключились к хозяину
var peer: ENetMultiplayerPeer
var my_name := "Игрок"
var host_name := ""
var host_ip := ""
var ready_local := false  # клиент получил мир и играет
var players := {}         # peer_id -> {"name": String, "ready": bool}
var puppets := {}         # peer_id -> NetPlayer
var looks := {}           # 0.36: peer_id -> внешность (Appearance) — для кукол и зашедших позже
var known := {}           # хозяин: id NPC, о которых клиенты уже знают
var client_actors := {}   # клиент: id NPC -> Actor
var stash := {}           # хозяин: имя -> состояние игрока (вещи, позиция); пишется в сохранение
var busy := {}            # ключ объекта -> peer_id игрока, который его сейчас обыскивает
var snap_t := 0.0
var state_t := 0.0
var stash_t := STASH_DT
var disc_t := 0.0
var disc_send: PacketPeerUDP
var disc_recv: PacketPeerUDP
var found := {}           # "ip:port" -> {name, ip, port, n, max, day, t}
var status := ""
var snaps_got := 0
var test_replies := {}    # автотест: ответы хозяина на проверки
# 0.27: команда и чат
const CHAT_MAX := 140
const INVITE_MS := 90000
var teams := {}           # имя игрока -> номер команды (одинаково у всех; меняет только хозяин, пишется в сохранение)
var invites := {}         # хозяин: кого позвали -> [кто позвал, время, мс]
var invite_from := ""     # меня позвали в команду (и когда)
var invite_t := 0
var chat_last := {}       # хозяин: peer -> время последнего сообщения (защита от потока)

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

static func game_version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "0"))

func my_id() -> int:
	return multiplayer.get_unique_id() if mode != "" else 1

func is_host() -> bool:
	return mode == "host"

func is_client() -> bool:
	return mode == "client"

func _set_status(s: String) -> void:
	status = s
	status_changed.emit()

## Ключ интерактивного объекта, одинаковый у всех игроков: uid объектов острова или nid сумок и построек
static func key_of(it: Dictionary) -> int:
	if it.has("uid"):
		return int(it["uid"])
	return int(it.get("nid", -1))

func find_it(key: int) -> Dictionary:
	if game.world == null:
		return {}
	for it in game.world.interactables:
		if key_of(it) == key:
			return it
	return {}

func puppet_list() -> Array:
	var out: Array = []
	for pid in puppets:
		var p = puppets[pid]
		if is_instance_valid(p):
			out.append(p)
	return out

func player_count() -> int:
	return players.size() if mode != "" else 1

func name_of(o: Object) -> String:
	if o == null or not is_instance_valid(o):
		return ""
	if o == game.player:
		return my_name
	if o is NetPlayer:
		return (o as NetPlayer).display_name
	if o is Zombie:
		return "зомби"
	if o is Bandit:
		return "главарь бандитов" if o.boss else "бандит"
	return ""

## Адреса этого компьютера в локальной сети (их хозяин сообщает друзьям)
static func local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		var s := String(a)
		if s.count(".") == 3 and not s.begins_with("127.") and not s.begins_with("169.254."):
			out.append(s)
	return out

# ================= запуск и остановка =================
func host() -> bool:
	if mode == "host":
		return true
	stop()
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		peer = null
		_set_status("Не удалось открыть порт %d: %s" % [PORT, error_string(err)])
		return false
	multiplayer.multiplayer_peer = peer
	mode = "host"
	ready_local = true
	players = {1: {"name": my_name, "ready": true}}
	looks = {1: game.my_look()}
	known.clear()
	busy.clear()
	if game.world != null:
		game.world.net_track = true
	disc_send = PacketPeerUDP.new()
	disc_send.set_broadcast_enabled(true)
	disc_t = 0.0
	_set_status("Сервер запущен на порту %d" % PORT)
	print("[net] сервер запущен, порт %d, адреса %s" % [PORT, str(local_ips())])
	return true

func join(ip: String, port: int = PORT) -> bool:
	stop()
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		peer = null
		_set_status("Не удалось подключиться к %s: %s" % [ip, error_string(err)])
		return false
	multiplayer.multiplayer_peer = peer
	mode = "client"
	host_ip = ip
	ready_local = false
	_set_status("Подключение к %s..." % ip)
	print("[net] подключение к %s:%d" % [ip, port])
	return true

func stop() -> void:
	if mode == "client":
		teams = {}        # команды живут в мире хозяина; у себя он их хранит в сохранении
	invite_from = ""
	invites.clear()
	chat_last.clear()
	if peer != null:
		peer.close()
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer = null
	peer = null
	mode = ""
	ready_local = false
	players.clear()
	looks.clear()
	for p in puppet_list():
		p.queue_free()
	puppets.clear()
	client_actors.clear()
	known.clear()
	busy.clear()
	disc_send = null
	if game != null and game.world != null:
		game.world.net_track = false
		game.world.other_pos = []

## Клиент уходит сам: сначала отдаём хозяину свои вещи, потом отключаемся
func leave() -> void:
	if mode == "client" and ready_local:
		send_stash()
		await get_tree().create_timer(0.3).timeout
	stop()

# ================= поиск игр в локальной сети =================
func start_listen() -> void:
	if disc_recv != null:
		return
	disc_recv = PacketPeerUDP.new()
	var err := disc_recv.bind(DISCOVERY_PORT)
	if err != OK:
		disc_recv = null
		print("[net] поиск игр недоступен: порт %d занят" % DISCOVERY_PORT)

func stop_listen() -> void:
	if disc_recv != null:
		disc_recv.close()
	disc_recv = null

func _process(dt: float) -> void:
	if disc_recv != null:
		var changed := false
		while disc_recv.get_available_packet_count() > 0:
			var pkt := disc_recv.get_packet()
			var ip := disc_recv.get_packet_ip()
			var data = JSON.parse_string(pkt.get_string_from_utf8())
			if typeof(data) != TYPE_DICTIONARY or String(data.get("g", "")) != "SOI":
				continue
			var port := int(data.get("port", PORT))
			var key := "%s:%d" % [ip, port]
			if not found.has(key):
				changed = true
			found[key] = {"name": String(data.get("name", "?")), "ip": ip, "port": port, "n": int(data.get("n", 1)), "max": int(data.get("max", MAX_PLAYERS)),
				"day": int(data.get("day", 1)), "v": String(data.get("v", "")), "t": Time.get_ticks_msec()}
		var now := Time.get_ticks_msec()
		for k in found.keys():
			if now - int(found[k]["t"]) > 4000:
				found.erase(k)
				changed = true
		if changed:
			found_changed.emit()
	if mode == "host" and disc_send != null:
		disc_t -= dt
		if disc_t <= 0.0:
			disc_t = DISC_DT
			var msg := JSON.stringify({"g": "SOI", "v": game_version(), "name": my_name, "port": PORT, "n": players.size(), "max": MAX_PLAYERS, "day": game.day})
			for addr in ["255.255.255.255", "127.0.0.1"]:
				disc_send.set_dest_address(addr, DISCOVERY_PORT)
				disc_send.put_packet(msg.to_utf8_buffer())

# ================= подключение =================
func _on_peer_connected(id: int) -> void:
	if mode == "host":
		print("[net] подключился пир %d" % id)
		_long_timeout(id)

## Гость генерирует большой остров несколько секунд и в это время не отвечает — связь не рвём (до 60 с тишины)
func _long_timeout(id: int) -> void:
	if peer == null:
		return
	var pp := peer.get_peer(id)
	if pp != null:
		pp.set_timeout(64, 30000, 60000)

func _on_connected() -> void:
	_long_timeout(1)
	_set_status("Соединение установлено, ждём ответа хозяина...")
	rpc_id(1, "c_hello", my_name, PROTO, game_version())

func _on_connection_failed() -> void:
	_set_status("Не удалось подключиться к %s" % host_ip)
	print("[net] не удалось подключиться")
	stop()
	game.net_lost("")

func _on_server_disconnected() -> void:
	print("[net] хозяин отключился")
	var was := ready_local
	stop()
	_set_status("Хозяин игры отключился")
	game.net_lost("Хозяин игры отключился" if was else "")

func _on_peer_disconnected(id: int) -> void:
	if mode == "host":
		var nm := String(players.get(id, {}).get("name", "Игрок"))
		var was_ready: bool = players.get(id, {}).get("ready", false)
		players.erase(id)
		looks.erase(id)
		_remove_puppet(id)
		_clear_busy(id)
		print("[net] отключился %s (%d)" % [nm, id])
		if was_ready:
			_to_ready("h_leave", [id])
			announce("%s покинул игру" % nm, "info")
	elif mode == "client":
		players.erase(id)
		_remove_puppet(id)
		_clear_busy(id)

func _kick(id: int) -> void:
	if peer != null and mode == "host":
		peer.disconnect_peer(id)

## Вызов на всех клиентах, которые уже получили мир
func _to_ready(method: String, args: Array, except: int = 0) -> void:
	for pid in players:
		if pid == 1 or pid == except or not players[pid]["ready"]:
			continue
		callv("rpc_id", [pid, method] + args)

func _add_puppet(pid: int, nm: String) -> void:
	if puppets.has(pid) and is_instance_valid(puppets[pid]):
		return
	if game.world == null:
		return
	var np := NetPlayer.new()
	var sp: Vector3 = game.player.position if game.player != null else Vector3.ZERO
	np.setup_net(game, pid, nm, sp + Vector3(0, -50, 0), looks.get(pid, {}))
	np.has_state = false
	np.visible = false
	puppets[pid] = np

## 0.36: своя внешность — всем (после входа и после зеркала). Хозяин помнит внешность каждого для зашедших позже
func send_look() -> void:
	if mode == "" or not ready_local:
		return
	var lk: Dictionary = game.my_look()
	looks[my_id()] = lk
	rpc("p_look", lk)

@rpc("any_peer", "call_remote", "reliable")
func p_look(lk: Dictionary) -> void:
	var sid := multiplayer.get_remote_sender_id()
	var d := Appearance.clean(lk)
	looks[sid] = d
	var p = puppets.get(sid)
	if p != null and is_instance_valid(p):
		p.set_look(d)

func _remove_puppet(pid: int) -> void:
	if puppets.has(pid):
		var p = puppets[pid]
		if is_instance_valid(p):
			p.queue_free()
		puppets.erase(pid)

func _clear_busy(pid: int) -> void:
	for k in busy.keys():
		if int(busy[k]) == pid:
			busy.erase(k)

# --- клиент -> хозяин: знакомство ---
@rpc("any_peer", "call_remote", "reliable")
func c_hello(nm: String, proto: int, ver: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode != "host":
		return
	nm = nm.strip_edges().left(20)
	if nm == "":
		nm = "Игрок %d" % (players.size() + 1)
	var reason := ""
	if proto != PROTO or ver != game_version():
		reason = "Другая версия игры (у хозяина v%s, у вас v%s)" % [game_version(), ver]
	elif players.size() >= MAX_PLAYERS:
		reason = "Сервер заполнен (%d из %d)" % [players.size(), MAX_PLAYERS]
	else:
		for pid in players:
			if String(players[pid]["name"]).to_lower() == nm.to_lower():
				reason = "Имя «%s» уже занято — смените имя игрока" % nm
	if reason != "":
		rpc_id(id, "h_reject", reason)
		get_tree().create_timer(0.5).timeout.connect(_kick.bind(id))
		return
	players[id] = {"name": nm, "ready": false}
	print("[net] %s (%d) загружает остров" % [nm, id])
	rpc_id(id, "h_welcome", int(game.seed_v), my_name, int(game.world.uid_sig), int(game.world.harvest_sig), int(game.world.terrain.gen))

@rpc("authority", "call_remote", "reliable")
func h_reject(reason: String) -> void:
	_set_status(reason)
	print("[net] отказ: %s" % reason)
	stop()
	game.net_lost(reason)

@rpc("authority", "call_remote", "reliable")
func h_welcome(sd: int, hname: String, uid_sig: int, harvest_sig: int, tgen: int) -> void:
	host_name = hname
	_set_status("Генерация острова...")
	_client_generate(sd, uid_sig, harvest_sig, tgen)

func _client_generate(sd: int, uid_sig: int, harvest_sig: int, tgen: int) -> void:
	await game.client_start(sd, tgen)
	if mode != "client":
		return
	if int(game.world.uid_sig) != uid_sig or int(game.world.harvest_sig) != harvest_sig:
		var why := "Остров у хозяина отличается от вашего — обновите игру до той же версии"
		print("[net] " + why)
		stop()
		game.net_lost(why)
		return
	rpc_id(1, "c_loaded")

# --- клиент загрузил остров: хозяин отдаёт состояние мира ---
@rpc("any_peer", "call_remote", "reliable")
func c_loaded() -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode != "host" or not players.has(id):
		return
	var nm := String(players[id]["name"])
	var data := SaveGame.collect_world(game, true)
	data["hour"] = float(game.hour)
	data["day"] = int(game.day)
	data["elapsed"] = float(game.elapsed)
	data["weather"] = game.weather.save_state() if game.weather != null else {}
	data["you"] = stash.get(nm, {})
	var roster := {}
	for pid in players:
		if pid != id and players[pid]["ready"]:
			roster[pid] = String(players[pid]["name"])
	data["players"] = roster
	data["busy"] = busy.duplicate()
	data["teams"] = teams.duplicate()
	data["gest"] = _gesture_states(id)
	data["looks"] = looks.duplicate(true)
	rpc_id(id, "h_world", data)
	var all: Array = []
	for a in game.actors:
		if is_instance_valid(a) and not a.removed:
			all.append(_spawn_info(a))
	rpc_id(id, "h_spawn", all)
	_to_ready("h_join", [id, nm], id)
	players[id]["ready"] = true
	_add_puppet(id, nm)
	announce("%s присоединился к игре" % nm, "good")

@rpc("authority", "call_remote", "reliable")
func h_world(data: Dictionary) -> void:
	SaveGame.apply_world(game, data, true)
	game.hour = float(data["hour"])
	game.day = int(data["day"])
	game.elapsed = float(data["elapsed"])
	game.was_night = game.is_night()
	if game.weather != null:
		game.weather.load_state(data.get("weather", {}))
	players = {my_id(): {"name": my_name, "ready": true}}
	looks = {}
	var lks: Dictionary = data.get("looks", {})
	for lp in lks:
		looks[int(lp)] = Appearance.clean(lks[lp])
	var roster: Dictionary = data["players"]
	for pid in roster:
		players[int(pid)] = {"name": String(roster[pid]), "ready": true}
		_add_puppet(int(pid), String(roster[pid]))
	var bz: Dictionary = data.get("busy", {})
	busy = bz.duplicate()
	var tm: Dictionary = data.get("teams", {})
	teams = tm.duplicate()
	_apply_gesture_states(data.get("gest", {}))
	game.on_teams_changed()
	var you: Dictionary = data.get("you", {})
	if not you.is_empty() and bool(you.get("alive", true)):
		apply_player_state(you)
	ready_local = true
	send_look()
	_set_status("Подключено к %s" % host_name)
	print("[net] мир получен: объектов %d, игроков %d" % [game.world.interactables.size(), players.size()])
	game.hud.message("Вы в игре у %s. Игроков: %d из %d" % [host_name, players.size(), MAX_PLAYERS], "good")

@rpc("authority", "call_remote", "reliable")
func h_join(pid: int, nm: String) -> void:
	players[pid] = {"name": nm, "ready": true}
	_add_puppet(pid, nm)

@rpc("authority", "call_remote", "reliable")
func h_leave(pid: int) -> void:
	players.erase(pid)
	looks.erase(pid)
	_remove_puppet(pid)
	_clear_busy(pid)

# ================= игровой цикл =================
func tick(dt: float) -> void:
	if mode == "":
		return
	for p in puppet_list():
		p.net_tick(dt)
		p.visible = p.has_state
	state_t -= dt
	if state_t <= 0.0 and ready_local and game.player != null:
		state_t = STATE_DT
		var p: Player = game.player
		var gun := not bool(Items.WEAPONS.get(p.weapon, {}).get("melee", true))
		var fl := (1 if p.alive else 0) | (2 if p.crouching else 0) | (4 if gun else 0) | (8 if p.downed else 0) | (16 if p.seated() or p.driving() else 0)
		rpc("p_state", p.position, p.body_yaw() + PI, p.speed_now, fl, p.weapon, int(ceil(p.hp)))
	if mode == "host":
		var op: Array = []
		for p in puppet_list():
			if p.has_state and p.alive:
				op.append(p.position)
		game.world.other_pos = op
		_sync_actors()
		_flush_world()
		snap_t -= dt
		if snap_t <= 0.0:
			snap_t = SNAP_DT
			_send_snaps()
	elif ready_local:
		stash_t -= dt
		if stash_t <= 0.0:
			stash_t = STASH_DT
			send_stash()

@rpc("any_peer", "call_remote", "unreliable_ordered")
func p_state(p: Vector3, yw: float, spd: float, flags: int, wid: String, hp: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	var pp = puppets.get(id)
	if pp != null and is_instance_valid(pp):
		pp.apply_state(p, yw, spd, flags, wid)
		pp.set_net_hp(hp)

# --- NPC: появление, исчезновение, снимки ---
func _spawn_info(a) -> Dictionary:
	var d := {"id": int(a.id), "c": String(a.kind), "pos": a.position, "yaw": a.rotation.y, "alive": bool(a.alive), "yo": float(a.y_offset)}
	if a is Fighter:
		d["w"] = String(a.wid)
		d["ti"] = String(a.title)
		if a is Bandit and a.boss:
			d["boss"] = true
	if a is Zombie and a.brute:
		d["brute"] = true
	if a is Companion:
		d["comp"] = String(a.owner_name)
		d["name"] = String(a.display_name)
	if a is Villager:
		d["name"] = String(a.display_name)
	elif a is Trader:
		d["shop"] = String(a.shop)
		d["home"] = a.home
		d["hy"] = float(a.home_yaw)
	return d

func _sync_actors() -> void:
	var cur := {}
	var spawn: Array = []
	for a in game.actors:
		if not is_instance_valid(a) or a.removed:
			continue
		cur[int(a.id)] = true
		if not known.has(int(a.id)):
			spawn.append(_spawn_info(a))
	var gone: Array = []
	for id in known:
		if not cur.has(id):
			gone.append(id)
	known = cur
	if not spawn.is_empty():
		_to_ready("h_spawn", [spawn])
	if not gone.is_empty():
		_to_ready("h_despawn", [gone])

## Снимок NPC: id, x, y, z, поворот, скорость, сдвиг по высоте, удар, флаги, поза, доля здоровья
const SNAP_STRIDE := 11

func _send_snaps() -> void:
	var has_ready := false
	for pid in players:
		if pid != 1 and players[pid]["ready"]:
			has_ready = true
	if not has_ready:
		return
	var arr := PackedFloat32Array()
	for a in game.actors:
		if not is_instance_valid(a) or a.removed:
			continue
		var pi_: int = Actor.POSES.find(a.pose)
		arr.append_array(PackedFloat32Array([float(a.id), a.position.x, a.position.y, a.position.z, a.rotation.y, float(a.speed_now),
			float(a.y_offset), float(a.attack_anim), float(a.net_flags()), float(maxi(0, pi_)), clampf(float(a.hp) / maxf(1.0, float(a.max_hp)), 0.0, 1.0)]))
	_to_ready("h_snap", [float(game.hour), int(game.day), arr])

@rpc("authority", "call_remote", "reliable")
func h_spawn(list: Array) -> void:
	if game.world == null:
		return
	for d in list:
		_make_actor(d)

func _make_actor(d: Dictionary) -> void:
	var id := int(d["id"])
	if client_actors.has(id) and is_instance_valid(client_actors[id]):
		return
	var pos: Vector3 = d["pos"]
	var yw := float(d["yaw"])
	var a: Actor = null
	match String(d["c"]):
		"zombie":
			var z := Zombie.new()
			z.setup(game, "zombie", pos, {"yaw": yw, "hp": 60.0})
			z.faction = "zombie"
			z.pose = "zombie"
			z.state = "hunt"
			if bool(d.get("brute", false)):
				z.make_brute()
			a = z
		"bandit":
			var w := Fighter.fix_wid(String(d.get("w", "club")), "club")
			var b := Bandit.new()
			b.setup(game, "bandit", pos, {"yaw": yw, "hp": 85.0, "weapon": w})
			b.faction = "bandit"
			b.set_wid(w)
			b.title = String(d.get("ti", ""))
			b.boss = bool(d.get("boss", false))
			if b.boss:
				b.model.scale = Vector3.ONE * 1.12
			a = b
		"guard":
			var gw := Fighter.fix_wid(String(d.get("w", "bow")))
			if d.has("comp"):
				var cp := Companion.new()
				cp.setup_companion(game, pos, gw, String(d["comp"]), String(d.get("name", "")), "")
				cp.rotation.y = yw
				cp.own_puppet = String(d["comp"]) == my_name
				a = cp
			else:
				var gd := Guard.new()
				gd.setup(game, "guard", pos, {"yaw": yw, "hp": 110.0, "weapon": gw})
				gd.faction = "guard"
				gd.set_wid(gw)
				gd.title = String(d.get("ti", ""))
				a = gd
		"shark":
			var sk := Shark.new()
			sk.setup_shark(game, pos, yw)
			a = sk
		"deer", "boar", "wolf", "lurker":
			var an := Animal.new()
			an.setup_animal(game, String(d["c"]), pos, yw)
			a = an
		"villager":
			var v := Villager.new()
			v.setup(game, "villager", pos, {"yaw": yw, "hp": 50.0})
			v.faction = "villager"
			v.display_name = String(d.get("name", ""))
			a = v
		"trader":
			var t := Trader.new()
			t.setup_trader(game, {"pos": d["home"], "facing": float(d["hy"]), "shop": String(d["shop"])})
			a = t
	if a == null:
		return
	a.id = id
	a.net_puppet = true
	a.net_pos = a.position
	a.net_yaw = a.rotation.y
	a.y_offset = float(d.get("yo", 0.0))
	a.collision_layer = 2 if a.y_offset > -0.6 else 0
	if not bool(d.get("alive", true)):
		a.alive = false
		a.collision_layer = 0
		a.dead_t = 2.0
	game.actors.append(a)
	client_actors[id] = a

@rpc("authority", "call_remote", "reliable")
func h_despawn(ids: Array) -> void:
	for id in ids:
		var a = client_actors.get(int(id))
		if a != null and is_instance_valid(a):
			# убитый с телом остаётся лежать (его инвентарь — контейнер тела); остальных убираем
			if not a.alive and not a.body_it.is_empty() and game.world.interactables.has(a.body_it):
				a.to_corpse()
			else:
				a.remove()
		client_actors.erase(int(id))

@rpc("authority", "call_remote", "unreliable_ordered")
func h_snap(hour: float, day: int, arr: PackedFloat32Array) -> void:
	if not ready_local or game.world == null:
		return
	snaps_got += 1
	var dh := absf(hour - float(game.hour))
	if dh > 0.04 and dh < 23.9:
		game.hour = hour
	game.day = day
	var n := arr.size()
	var i := 0
	while i + SNAP_STRIDE - 1 < n:
		var a = client_actors.get(int(arr[i]))
		if a != null and is_instance_valid(a) and not a.removed:
			a.net_apply(Vector3(arr[i + 1], arr[i + 2], arr[i + 3]), arr[i + 4], arr[i + 5], arr[i + 6], arr[i + 7], int(arr[i + 8]), int(arr[i + 9]))
			a.hp = arr[i + 10] * float(a.max_hp)   # здоровье — долей, чтобы показывать полоску над NPC
		i += SNAP_STRIDE

# --- эффекты и звуки NPC у клиентов ---
const FX_OK := ["blood", "flash", "tracer", "impact", "dirt", "arrow"]

func send_fx(method: String, args: Array) -> void:
	_to_ready("h_fx", [method, args])

@rpc("authority", "call_remote", "unreliable")
func h_fx(method: String, args: Array) -> void:
	if game.fx != null and FX_OK.has(method):
		game.fx.callv(method, args)

func send_sound(nm: String, pos: Vector3, k: float, gain: float, extra: float) -> void:
	_to_ready("h_sfx", [nm, pos, k, gain, extra])

@rpc("authority", "call_remote", "unreliable")
func h_sfx(nm: String, pos: Vector3, k: float, gain: float, extra: float) -> void:
	if game.player != null:
		game.sfx.at(nm, pos.distance_to(game.player.position) + extra, k, gain)

# --- выстрелы и удары игроков ---
func send_shot(muzzle: Vector3, ends: PackedVector3Array, wid: String) -> void:
	if mode != "" and ready_local:
		rpc("p_shot", muzzle, ends, wid)

@rpc("any_peer", "call_remote", "unreliable")
func p_shot(muzzle: Vector3, ends: PackedVector3Array, wid: String) -> void:
	if game.world == null or game.player == null:
		return
	var id := multiplayer.get_remote_sender_id()
	# «|s» — выстрел с глушителем: без вспышки, тише и без тревоги для банд
	var sup := wid.ends_with("|s")
	wid = wid.trim_suffix("|s")
	var silent := bool(Items.WEAPONS.get(wid, {}).get("silent", false))
	if silent:
		# лук: в ends — скорость стрелы; у нас она летит для вида и втыкается туда же (мимо куклы стрелка)
		var shooter = puppets.get(id)
		for e in ends:
			game.fx.arrow(muzzle, e, true, shooter if shooter != null and is_instance_valid(shooter) else null)
	else:
		if not sup:
			game.fx.flash(muzzle)
		for e in ends:
			game.fx.tracer(muzzle, e)
	game.sfx.at(wid, muzzle.distance_to(game.player.position), 0.08 if silent or sup else 0.03, 0.35 if sup else 1.0)
	var pp = puppets.get(id)
	if mode == "host" and pp != null and is_instance_valid(pp) and not silent and not sup:
		game.noise_alert(pp, pp.position)

## 0.26: эмоция игрока — всем остальным (сообщения гостя другим гостям передаёт сервер)
func send_gesture(id: String) -> void:
	if mode != "" and ready_local:
		rpc("p_gesture", id)

@rpc("any_peer", "call_remote", "reliable")
func p_gesture(id: String) -> void:
	var pp = puppets.get(multiplayer.get_remote_sender_id())
	if pp != null and is_instance_valid(pp):
		pp.play_gesture(id if Gestures.has(id) else "")

## 0.27: жесты, которые идут прямо сейчас (позы «сидит», «лежит» могут длиться долго) — для зашедшего игрока.
## {peer_id: [жест, сколько уже идёт]}; свой жест хозяин тоже кладёт (peer 1)
func _gesture_states(except: int) -> Dictionary:
	var out := {}
	var me: Player = game.player
	if me != null and me.gesture != "":
		out[1] = [String(me.gesture), float(me.gesture_t)]
	for pid in puppets:
		var pp = puppets[pid]
		if pid == except or not is_instance_valid(pp) or pp.model == null:
			continue
		if String(pp.model.gesture) != "":
			out[int(pid)] = [String(pp.model.gesture), float(pp.model.gesture_t)]
	return out

func _apply_gesture_states(gs: Dictionary) -> void:
	for k in gs:
		var pp = puppets.get(int(k))
		var e: Array = gs[k]
		if pp == null or not is_instance_valid(pp) or e.size() < 2 or not Gestures.has(String(e[0])):
			continue
		pp.model.play_gesture(String(e[0]))
		pp.model.gesture_t = float(e[1])
		pp.snd_t = float(e[1])     # звуки, что уже прозвучали, не повторяем

# ================= чат и быстрые фразы (0.27) =================
## Отправить сообщение: всем или только своей команде. ping — значок места (быстрые фразы «Помогите!», «Враги!»)
func send_chat(text: String, team_only: bool, ping: String = "") -> void:
	text = text.strip_edges().replace("\n", " ").left(CHAT_MAX)
	if text == "":
		return
	var at: Vector3 = game.player.position if game.player != null else Vector3.ZERO
	if mode == "":
		game.on_chat(1, my_name, text, false, ping, at)
	elif mode == "host":
		_route_chat(1, my_name, text, team_only, ping, at)
	elif ready_local:
		rpc_id(1, "c_chat", text, team_only, ping, at)

@rpc("any_peer", "call_remote", "reliable")
func c_chat(text: String, team_only: bool, ping: String, at: Vector3) -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode != "host" or not players.has(id) or not players[id]["ready"]:
		return
	var now := Time.get_ticks_msec()
	if now - int(chat_last.get(id, -100000)) < 350:
		return
	chat_last[id] = now
	_route_chat(id, String(players[id]["name"]), text.strip_edges().left(CHAT_MAX), team_only, ping.left(12), at)

## Хозяин рассылает: всем готовым игрокам или только товарищам отправителя (и ему самому — эхо)
func _route_chat(from: int, nm: String, text: String, team_only: bool, ping: String, at: Vector3) -> void:
	if team_of(nm) == 0:
		team_only = false
	for pid in players:
		if not players[pid]["ready"]:
			continue
		if team_only and not allies(nm, String(players[pid]["name"])):
			continue
		if pid == 1:
			game.on_chat(from, nm, text, team_only, ping, at)
		else:
			rpc_id(int(pid), "h_chat", from, nm, text, team_only, ping, at)

@rpc("authority", "call_remote", "reliable")
func h_chat(from: int, nm: String, text: String, team_only: bool, ping: String, at: Vector3) -> void:
	game.on_chat(from, nm, text, team_only, ping, at)

# ================= команда (0.27) =================
## Номер команды игрока (0 — не в команде)
func team_of(nm: String) -> int:
	return int(teams.get(nm, 0))

## Свои: тот же игрок или одна команда
func allies(a: String, b: String) -> bool:
	if a == b:
		return true
	var ta := team_of(a)
	return ta != 0 and ta == team_of(b)

## Можно ли пользоваться вещью хозяина owner: дверью с его замком, спальником, сносом его постройки
func can_use(owner: String, who: String) -> bool:
	return owner == "" or allies(owner, who)

## Другой игрок — мой товарищ по команде
func is_mate(pp) -> bool:
	if pp == null or not is_instance_valid(pp) or not (pp is NetPlayer):
		return false
	var nm := String(pp.net_name)
	return nm != my_name and team_of(my_name) != 0 and allies(my_name, nm)

## Имена в команде (по номеру), по алфавиту
func team_members(t: int) -> Array:
	var out: Array = []
	if t == 0:
		return out
	for nm in teams:
		if int(teams[nm]) == t:
			out.append(String(nm))
	out.sort()
	return out

func pid_of(nm: String) -> int:
	for pid in players:
		if String(players[pid]["name"]) == nm and players[pid]["ready"]:
			return int(pid)
	return 0

## Меня позвали в команду, и приглашение ещё в силе
func has_invite() -> bool:
	return invite_from != "" and Time.get_ticks_msec() - invite_t < INVITE_MS and pid_of(invite_from) != 0

## Значки товарищей для карты, компаса и экрана: имя и здоровье; вблизи их видно и так (подпись над головой)
func team_marks() -> Array:
	var out: Array = []
	if mode == "" or team_of(my_name) == 0:
		return out
	for pp in puppet_list():
		if not pp.has_state or not pp.alive or pp.downed or not is_mate(pp):
			continue
		out.append({"x": pp.position.x, "z": pp.position.z, "y": pp.position.y, "shape": "mate", "col": 3,
			"name": "%s · %d%%" % [pp.net_name, int(pp.net_hp)], "ev": true, "near": 22.0})
	return out

## Игрок просит: "invite" (позвать arg), "accept" (вступить к arg), "leave" (выйти). Решает хозяин
func team_request(op: String, arg: String = "") -> void:
	if mode == "":
		game.hud.message("Команда собирается только в сетевой игре", "warn")
		return
	if mode == "host":
		_team_op(my_name, op, arg)
	elif ready_local:
		rpc_id(1, "c_team", op, arg.left(20))

@rpc("any_peer", "call_remote", "reliable")
func c_team(op: String, arg: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode != "host" or not players.has(id) or not players[id]["ready"]:
		return
	_team_op(String(players[id]["name"]), op, arg.left(20))

func _team_op(who: String, op: String, arg: String) -> void:
	match op:
		"invite":
			if arg == who or pid_of(arg) == 0:
				msg_to_name(who, "Игрока «%s» нет в игре" % arg, "warn")
				return
			if allies(who, arg):
				msg_to_name(who, "%s уже в вашей команде" % arg, "info")
				return
			if team_of(arg) != 0:
				msg_to_name(who, "%s уже в другой команде — пусть сначала выйдет из неё" % arg, "warn")
				return
			invites[arg] = [who, Time.get_ticks_msec()]
			msg_to_name(who, "Вы позвали %s в команду — ждём ответа" % arg, "info")
			msg_to_name(arg, "%s зовёт вас в команду: подойдите и нажмите [E] или примите в меню паузы" % who, "good")
			var tp := pid_of(arg)
			if tp == 1:
				_got_invite(who)
			elif tp != 0:
				rpc_id(tp, "h_invite", who)
		"accept":
			var inv: Array = invites.get(who, [])
			if inv.is_empty() or String(inv[0]) != arg or Time.get_ticks_msec() - int(inv[1]) > INVITE_MS:
				msg_to_name(who, "Приглашение устарело — попросите позвать ещё раз", "warn")
				return
			invites.erase(who)
			if allies(who, arg):
				return
			if team_of(who) != 0:
				_team_op(who, "leave", "")
			var t := team_of(arg)
			if t == 0:
				t = 1
				for nm in teams:
					t = maxi(t, int(teams[nm]) + 1)
				teams[arg] = t
			teams[who] = t
			_team_changed()
			var all := team_members(t)
			for nm in all:
				msg_to_name(nm, ("Вы в команде: %s. Свои двери, спальники и постройки теперь общие, урона друг по другу нет" % ", ".join(PackedStringArray(all))) if nm == who else ("%s теперь в вашей команде" % who), "good")
		"leave":
			var t2 := team_of(who)
			if t2 == 0:
				msg_to_name(who, "Вы не в команде", "info")
				return
			teams.erase(who)
			var rest := team_members(t2)
			if rest.size() == 1:
				teams.erase(rest[0])     # один в команде не остаётся
			_team_changed()
			msg_to_name(who, "Вы вышли из команды", "info")
			for nm in rest:
				msg_to_name(nm, "%s вышел из команды%s" % [who, " — команда распалась" if rest.size() == 1 else ""], "warn")

func _team_changed() -> void:
	_to_ready("h_teams", [teams])
	game.on_teams_changed()

@rpc("authority", "call_remote", "reliable")
func h_teams(t: Dictionary) -> void:
	teams = t.duplicate()
	game.on_teams_changed()

@rpc("authority", "call_remote", "reliable")
func h_invite(from: String) -> void:
	_got_invite(from)

func _got_invite(from: String) -> void:
	invite_from = from
	invite_t = Time.get_ticks_msec()
	game.sfx.play("bell", 0.35)
	game.on_teams_changed()

func send_swing() -> void:
	if mode != "" and ready_local:
		rpc("p_swing")

@rpc("any_peer", "call_remote", "unreliable")
func p_swing() -> void:
	var pp = puppets.get(multiplayer.get_remote_sender_id())
	if pp != null and is_instance_valid(pp) and game.player != null:
		pp.attack_anim = 1.0
		game.sfx.at("swing", pp.position.distance_to(game.player.position), 0.1)

## Урон другому игроку: его владелец сам учтёт броню и покажет, откуда стреляли
func send_hit(pid: int, amount: float, from: Vector3, attacker: String) -> void:
	if mode == "" or pid == my_id():
		return
	rpc_id(pid, "n_hit", amount, from, attacker)

@rpc("any_peer", "call_remote", "reliable")
func n_hit(amount: float, from: Vector3, attacker: String) -> void:
	var p: Player = game.player
	if p == null or not p.alive:
		return
	# 0.27: свои по команде друг друга не ранят (имя совпадает с отправителем — бил игрок, а не NPC хозяина)
	var sid := multiplayer.get_remote_sender_id()
	if attacker != "" and attacker != my_name and players.has(sid) and String(players[sid]["name"]) == attacker and allies(attacker, my_name):
		return
	if attacker != "":
		p.last_attacker = attacker
	var d := from - p.position
	d.y = 0.0
	p.damage(amount, d.normalized() if d.length() > 0.01 else Vector3.ZERO)

## Поднять раненого товарища (by == "" — второе дыхание: раненый убил врага, считает хозяин)
func send_revive(pid: int, by: String) -> void:
	if mode == "" or pid == my_id():
		return
	rpc_id(pid, "n_revive", by)

@rpc("any_peer", "call_remote", "reliable")
func n_revive(by: String) -> void:
	var p: Player = game.player
	if p == null or not p.alive or not p.downed:
		return
	if by == "":
		p.get_up(Player.DOWN_HP, "Второе дыхание! Вы убили врага и поднялись на ноги")
	else:
		p.get_up(Player.DOWN_HP, "")
		announce("%s поднял на ноги игрока %s" % [by, my_name], "good")

## События мира у гостей: самолёт, парашют с грузом (хозяин рассылает надёжно — это не мелкие частицы)
func send_event_fx(kind: String, args: Array) -> void:
	if mode == "host":
		_to_ready("h_event_fx", [kind, args])

## Погода (0.20): хозяин рассылает при смене и раз в 30 секунд (поправка хода времени)
func send_weather() -> void:
	if mode == "host" and game.weather != null:
		_to_ready("h_weather", [game.weather.kind, float(game.weather.t_left), float(game.weather.t_total)])

@rpc("authority", "call_remote", "reliable")
func h_weather(kd: String, left: float, total: float) -> void:
	if game.weather != null:
		game.weather.set_state(kd, left, total)

@rpc("authority", "call_remote", "reliable")
func h_event_fx(kind: String, args: Array) -> void:
	if game.events != null:
		game.events.play_fx(kind, args)

## Клиент попал по NPC — урон считает хозяин
func send_hit_actor(a: Actor, amount: float, dir: Vector3) -> void:
	rpc_id(1, "c_hit_actor", int(a.id), amount, dir)

@rpc("any_peer", "call_remote", "reliable")
func c_hit_actor(id: int, amount: float, dir: Vector3) -> void:
	if mode != "host":
		return
	var src = puppets.get(multiplayer.get_remote_sender_id())
	for a in game.actors:
		if is_instance_valid(a) and int(a.id) == id:
			if a.alive and not a.removed:
				game.damage_actor(a, amount, src, dir)
			return

## Стрела клиента попала в NPC: хозяин запоминает её — после смерти она будет в инвентаре тела
func send_arrow_in(a: Actor) -> void:
	rpc_id(1, "c_arrow_in", int(a.id))

@rpc("any_peer", "call_remote", "reliable")
func c_arrow_in(id: int) -> void:
	if mode != "host":
		return
	for a in game.actors:
		if is_instance_valid(a) and int(a.id) == id:
			a.arrows_in += 1
			return

## Клиент поджёг зомби факелом — горит он у хозяина (а флаг «горит» приходит всем в снимках)
func send_ignite(a: Actor, t: float) -> void:
	rpc_id(1, "c_ignite", int(a.id), t)

@rpc("any_peer", "call_remote", "reliable")
func c_ignite(id: int, t: float) -> void:
	if mode != "host":
		return
	for a in game.actors:
		if is_instance_valid(a) and int(a.id) == id:
			if a.alive and not a.removed and a is Zombie:
				(a as Zombie).ignite(clampf(t, 0.0, 6.0))
			return

# ================= объекты мира =================
static func obj_state(it: Dictionary) -> Dictionary:
	var st := {}
	match String(it["type"]):
		"container":
			st = {"items": Inv.copy(it["items"]), "empty": bool(it["empty"]), "looted": bool(it.get("looted", false))}
			if it.has("butcher"):
				st["bu"] = String(it["butcher"])
			if it.has("at"):
				st["at"] = (it["at"] as Array).duplicate()
				st["model"] = String(it["model"])
			if it.has("hack"):
				st["hs"] = int(it["hack_state"])
				st["ht"] = float(it["hack_t"])
			if it.has("sealed"):
				st["sealed"] = bool(it["sealed"])
				st["seq"] = Caves.puzzle_seq(it)
		"mondoor":
			st = {"open": bool(it.get("open", false)), "timer": float(it.get("timer", 0.0))}
		"switch":
			st = {"on": bool(it["on"]), "timer": float(it["timer"])}
		"deploy":
			if it.has("items"):
				st["items"] = Inv.copy(it["items"])
			st["lit"] = bool(it.get("lit", false))
			if it.has("plants"):
				st["farm"] = Farm.pack(it)
		"bush", "plant", "collect":
			st = {"has": bool(it["has"])}
	return st

func _flush_world() -> void:
	var W = game.world
	if not (W.net_dirty as Array).is_empty():
		var seen := {}
		var states: Array = []
		var gone: Array = []
		for it in W.net_dirty:
			var k := key_of(it)
			if k < 0 or seen.has(k):
				continue
			seen[k] = true
			if it.get("removed", false):
				gone.append(k)
			else:
				states.append([k, obj_state(it)])
		W.net_dirty.clear()
		if not states.is_empty():
			_to_ready("h_objs", [states])
		if not gone.is_empty():
			_to_ready("h_remove", [gone])
	if not (W.net_dirty_h as Dictionary).is_empty():
		var list: Array = []
		for hi in W.net_dirty_h:
			var e: Dictionary = W.harvest_all[hi]
			var fr: Vector3 = e.get("from", Vector3.INF)
			list.append([int(hi), int(e["left"]), bool(e.get("gone", false)), fr])
		W.net_dirty_h.clear()
		_to_ready("h_harvest", [list])

@rpc("authority", "call_remote", "reliable")
func h_objs(states: Array) -> void:
	if game.world == null:
		return
	for v in states:
		var it := find_it(int(v[0]))
		if it.is_empty():
			continue
		var st: Dictionary = v[1]
		var tp := String(it["type"])
		# ящик, который мы сами сейчас перекладываем, не перезаписываем своим же эхом (печь — да: она горит у хозяина)
		if int(busy.get(int(v[0]), 0)) == my_id() and not Deploy.burns(String(it.get("kind", ""))):
			continue
		match tp:
			"container":
				it["items"] = Inv.copy(st["items"])
				it["empty"] = bool(st["empty"])
				it["looted"] = bool(st["looted"])
				if st.has("bu"):
					it["butcher"] = String(st["bu"])
				game.sync_body_arrows(it)
				if it.has("hack") and st.has("hs"):
					it["hack_state"] = int(st["hs"])
					it["hack_t"] = float(st["ht"])
				if it.has("sealed") and st.has("sealed"):
					Caves.apply_puzzle(game, it, bool(st["sealed"]), st.get("seq", []), true)
				if st.has("at") and it.get("loose", false) and str(st["at"]) != str(it.get("at", [])):
					var at: Array = st["at"]
					game.world.place_loose(it, float(at[0]), float(at[1]), float(at[2]), String(st["model"]))
				game.world.apply_container(it)
			"mondoor":
				if not it.has("exit_of"):
					it["open"] = bool(st["open"])
					it["timer"] = float(st["timer"])
					Monuments.apply_door(it)
			"switch":
				it["on"] = bool(st["on"])
				it["timer"] = float(st["timer"])
				Monuments.apply_switch(it)
			"deploy":
				if st.has("items") and it.has("items"):
					it["items"] = Inv.copy(st["items"])
				var lit := bool(st.get("lit", false))
				if lit != bool(it.get("lit", false)):
					Deploy.set_lit(game, it, lit, true)
				if st.has("farm") and it.has("plants"):
					Farm.unpack(it, st["farm"])
					game.hud.farm_changed(it)
			"bush":
				var has := bool(st["has"])
				it["has"] = has
				game.world.set_berries(it, has)
			"plant", "collect":
				game.world.set_plant(it, bool(st["has"]))
		game.hud.container_changed(it)

@rpc("authority", "call_remote", "reliable")
func h_remove(keys: Array) -> void:
	if game.world == null:
		return
	for k in keys:
		var it := find_it(int(k))
		if not it.is_empty():
			game.remove_local(it)

@rpc("authority", "call_remote", "reliable")
func h_harvest(list: Array) -> void:
	if game.world == null:
		return
	for v in list:
		game.world.net_apply_harvest(v)

func on_new_bag(it: Dictionary) -> void:
	if mode != "host":
		return
	var node: Node3D = it["node"]
	var d := {"nid": int(it["nid"]), "pos": node.position, "items": Inv.copy(it["items"]), "name": String(it["name"]), "life": float(it.get("life", 300.0)), "kind": String(it.get("kind", "bag"))}
	if it.has("anid"):
		d["anid"] = int(it["anid"])
	if it.has("butcher"):
		d["bu"] = String(it["butcher"])
	_to_ready("h_bag", [d])

@rpc("authority", "call_remote", "reliable")
func h_bag(d: Dictionary) -> void:
	if game.world == null or not find_it(int(d["nid"])).is_empty():
		return
	# тело NPC: инвентарь привязывается к нашей кукле этого NPC (она тоже остаётся лежать)
	if String(d.get("kind", "")) == "body":
		var a = client_actors.get(int(d.get("anid", -1)))
		if a != null and is_instance_valid(a):
			var bi: Dictionary = game.body_local(a, Inv.copy(d["items"]), String(d["name"]), int(d["nid"]), String(d.get("bu", "")))
			bi["life"] = float(d["life"])
			return
		if String(d.get("bu", "")) != "" and Inv.is_empty(d["items"]):
			return     # неразделанная туша, которой у нас нет
	var it: Dictionary = game.drop_bag_local(d["pos"], Inv.copy(d["items"]), String(d["name"]), int(d["nid"]), String(d.get("kind", "bag")))
	if not it.is_empty():
		it["life"] = float(d["life"])

func on_new_deploy(dp: Dictionary) -> void:
	if mode != "host":
		return
	_to_ready("h_deploy", [{"nid": int(dp["nid"]), "kind": String(dp["kind"]), "pos": dp["base"], "rot": float(dp["rot"]),
		"items": Inv.copy(dp["items"]) if dp.has("items") else [], "lit": bool(dp.get("lit", false)), "owner": String(dp.get("owner", "")),
		"hp": float(dp.get("hp", 0.0)), "fuel": float(dp.get("fuel", 0.0)), "farm": Farm.pack(dp) if dp.has("plants") else {}}])

@rpc("authority", "call_remote", "reliable")
func h_deploy(d: Dictionary) -> void:
	if game.world == null or not find_it(int(d["nid"])).is_empty():
		return
	var dp: Dictionary = game.spawn_deploy_local(String(d["kind"]), d["pos"], float(d["rot"]), int(d["nid"]))
	dp["owner"] = String(d.get("owner", ""))
	if dp.has("items") and not (d["items"] as Array).is_empty():
		dp["items"] = Inv.copy(d["items"])
	if dp.has("plants"):
		Farm.unpack(dp, d.get("farm", {}))
	if bool(d.get("lit", false)):
		Deploy.set_lit(game, dp, true, true)
	if Deploy.is_ride(String(d["kind"])):
		dp["hp"] = float(d.get("hp", dp["hp"]))
		dp["fuel"] = float(d.get("fuel", 0.0))

## Лодки (0.20): кто правит, тот и двигает лодку; хозяин запоминает положение и пересылает остальным
func send_boat(d: Dictionary, reliable: bool) -> void:
	if mode == "":
		return
	var args := [key_of(d), d["base"], float(d["rot"]), String(d.get("rider", "")), float(d.get("fuel", 0.0)), float(d.get("hp", 0.0))]
	if mode == "host":
		_to_ready("h_boat" if reliable else "h_boat_u", args)
	elif reliable:
		rpc_id(1, "c_boat", args[0], args[1], args[2], args[3], args[4], args[5])
	else:
		rpc_id(1, "c_boat_u", args[0], args[1], args[2], args[3], args[4], args[5])

func _apply_boat(key: int, pos: Vector3, rot: float, rider: String, fuel: float, hp: float) -> Dictionary:
	var d := find_it(key)
	if d.is_empty() or not Deploy.is_ride(String(d.get("kind", ""))):
		return {}
	# своей лодкой правлю я сам — чужие сообщения о ней не применяем
	if game.player != null and is_same(game.player.boat, d):
		return d
	if Deploy.is_vehicle(String(d["kind"])):
		# 0.28: машина едет быстро — не прыгаем в новую точку, а плавно доезжаем (main._tick_vehicles)
		d["net_to"] = pos
		d["net_rot"] = rot
		if rider == "" or (d["base"] as Vector3).distance_to(pos) > 12.0:
			game.snap_vehicle(d, pos, rot)
	else:
		Deploy.move_boat(d, pos, rot)
	d["rider"] = rider
	d["fuel"] = fuel
	d["hp"] = hp
	return d

@rpc("any_peer", "call_remote", "reliable")
func c_boat(key: int, pos: Vector3, rot: float, rider: String, fuel: float, hp: float) -> void:
	if mode != "host":
		return
	var d := _apply_boat(key, pos, rot, rider.left(40), fuel, hp)
	if not d.is_empty():
		game.world.mark(d)
		_to_ready("h_boat", [key, pos, rot, rider.left(40), fuel, hp], multiplayer.get_remote_sender_id())
		if hp <= 0.0:
			game.boat_wreck_host(d)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func c_boat_u(key: int, pos: Vector3, rot: float, rider: String, fuel: float, hp: float) -> void:
	if mode != "host":
		return
	var d := _apply_boat(key, pos, rot, rider.left(40), fuel, hp)
	if not d.is_empty():
		_to_ready("h_boat_u", [key, pos, rot, rider.left(40), fuel, hp], multiplayer.get_remote_sender_id())

## 0.28: сигнал машины — слышат все рядом
func send_horn(pos: Vector3, kind: String) -> void:
	var nm := "horn_bike" if kind == "motorbike" else "horn"
	if mode == "host":
		_to_ready("h_sfx", [nm, pos, 0.03, 1.0, 0.0])
	elif mode == "client":
		rpc_id(1, "c_horn", pos, nm)

@rpc("any_peer", "call_remote", "unreliable")
func c_horn(pos: Vector3, nm: String) -> void:
	if mode != "host" or (nm != "horn" and nm != "horn_bike"):
		return
	if game.player != null:
		game.sfx.at(nm, pos.distance_to(game.player.position), 0.03, 1.0)
	_to_ready("h_sfx", [nm, pos, 0.03, 1.0, 0.0], multiplayer.get_remote_sender_id())

## Хозяин: по лодке гостя ударила акула — прочность считает тот, кто правит
func send_boat_hit(d: Dictionary, amount: float, why: String) -> void:
	var rider := String(d.get("rider", ""))
	for pid in players:
		if pid != 1 and String(players[pid]["name"]) == rider:
			rpc_id(int(pid), "h_boat_hit", key_of(d), amount, why)
			return

@rpc("authority", "call_remote", "reliable")
func h_boat_hit(key: int, amount: float, why: String) -> void:
	var d := find_it(key)
	if not d.is_empty() and game.player != null and is_same(game.player.boat, d):
		game.boat_damage(d, amount, why)

@rpc("authority", "call_remote", "reliable")
func h_boat(key: int, pos: Vector3, rot: float, rider: String, fuel: float, hp: float) -> void:
	_apply_boat(key, pos, rot, rider, fuel, hp)

@rpc("authority", "call_remote", "unreliable_ordered")
func h_boat_u(key: int, pos: Vector3, rot: float, rider: String, fuel: float, hp: float) -> void:
	_apply_boat(key, pos, rot, rider, fuel, hp)

# --- постройки (Building): хозяин рассылает изменения ---
func on_build_add(b: Dictionary) -> void:
	if mode == "host":
		_to_ready("h_build_add", [Building.data_of(b)])

func on_build_set(b: Dictionary) -> void:
	if mode == "host":
		_to_ready("h_build_set", [Building.data_of(b)])

func on_build_del(nids: Array) -> void:
	if mode == "host":
		_to_ready("h_build_del", [nids])

@rpc("authority", "call_remote", "reliable")
func h_build_add(d: Dictionary) -> void:
	if game.world == null or not Building.find(game, int(d["nid"])).is_empty():
		return
	Building.spawn(game, d)

@rpc("authority", "call_remote", "reliable")
func h_build_set(d: Dictionary) -> void:
	if game.world == null:
		return
	var b := Building.find(game, int(d["nid"]))
	if b.is_empty():
		Building.spawn(game, d)
	else:
		Building.apply_data(game, b, d)

@rpc("authority", "call_remote", "reliable")
func h_build_del(nids: Array) -> void:
	if game.world == null:
		return
	for n in nids:
		var b := Building.find(game, int(n))
		if not b.is_empty():
			Building.remove(game, b)

func send_build(piece: String, pos: Vector3, rot: float) -> void:
	rpc_id(1, "c_build", piece, pos, rot)

@rpc("any_peer", "call_remote", "reliable")
func c_build(piece: String, pos: Vector3, rot: float) -> void:
	if mode != "host" or not Building.PIECES.has(piece):
		return
	var s := multiplayer.get_remote_sender_id()
	var why := Building.check(game, piece, pos, rot, false)
	if why != "":
		rpc_id(s, "h_got", Building.refund_of(piece), "")
		rpc_id(s, "h_msg", why, "warn")
		return
	var b := Building.spawn(game, {"piece": piece, "pos": pos, "rot": rot, "owner": String(players.get(s, {}).get("name", ""))})
	on_build_add(b)

func send_build_op(nid: int, op: String, arg: Variant, paid: Dictionary) -> void:
	rpc_id(1, "c_build_op", nid, op, arg, paid)

@rpc("any_peer", "call_remote", "reliable")
func c_build_op(nid: int, op: String, arg: Variant, paid: Dictionary) -> void:
	if mode != "host":
		return
	var s := multiplayer.get_remote_sender_id()
	var b := Building.find(game, nid)
	var err := "Постройки уже нет"
	if not b.is_empty():
		err = Building.apply_op(game, b, op, arg, String(players.get(s, {}).get("name", "")))
	if err != "":
		if not paid.is_empty():
			rpc_id(s, "h_got", paid, "")
		if op != "damage":
			rpc_id(s, "h_msg", err, "warn")

# --- запросы клиента к хозяину ---
func send_take(it: Dictionary) -> void:
	rpc_id(1, "c_take", key_of(it))

@rpc("any_peer", "call_remote", "reliable")
func c_take(key: int) -> void:
	if mode != "host":
		return
	var s := multiplayer.get_remote_sender_id()
	var it := find_it(key)
	if it.is_empty() or (it.has("has") and not bool(it["has"])):
		rpc_id(s, "h_msg", "Кто-то успел забрать раньше", "info")
		return
	var got: Dictionary = game.take_obj(it)
	rpc_id(s, "h_got", got, "pickup")

## 0.35: гость зажигает жаровню у алтаря в пещере — решает хозяин, сообщение — гостю, состояние алтаря — всем
func send_brazier(it: Dictionary) -> void:
	rpc_id(1, "c_brazier", key_of(it))

@rpc("any_peer", "call_remote", "reliable")
func c_brazier(key: int) -> void:
	if mode != "host":
		return
	var s := multiplayer.get_remote_sender_id()
	var it := find_it(key)
	if it.is_empty() or String(it.get("type", "")) != "cave_brazier":
		return
	var res := Caves.light_brazier(game, it)
	if String(res.get("msg", "")) != "":
		rpc_id(s, "h_msg", String(res["msg"]), String(res["kind"]))

## Монументы: дверь с картой, рубильник, взлом ящика. card — гость уже отдал карту (вернём, если не вышло)
func send_monop(it: Dictionary, card: String) -> void:
	rpc_id(1, "c_monop", key_of(it), card)

@rpc("any_peer", "call_remote", "reliable")
func c_monop(key: int, card: String) -> void:
	if mode != "host":
		return
	var s := multiplayer.get_remote_sender_id()
	var it := find_it(key)
	if it.is_empty():
		return
	var r: Dictionary = game.mon_op(it, puppets.get(s), card != "")
	if card != "" and not bool(r.get("used", false)) and Items.ITEMS.has(card):
		rpc_id(s, "h_got", {card: 1}, "")
	if String(r.get("msg", "")) != "":
		rpc_id(s, "h_msg", String(r["msg"]), String(r.get("kind", "info")))

func send_harvest(e: Dictionary, gather: Dictionary, from: Vector3) -> void:
	rpc_id(1, "c_harvest", int(e["hi"]), gather, from)

@rpc("any_peer", "call_remote", "reliable")
func c_harvest(hi: int, gather: Dictionary, from: Vector3) -> void:
	if mode != "host" or hi < 0 or hi >= (game.world.harvest_all as Array).size():
		return
	var s := multiplayer.get_remote_sender_id()
	var e: Dictionary = game.world.harvest_all[hi]
	if int(e["left"]) <= 0 or bool(e.get("gone", false)):
		return
	var got: Dictionary = game.world.hit_harvest(e, gather, from)
	rpc_id(s, "h_got", got, "")
	if int(e["left"]) <= 0:
		rpc_id(s, "h_msg", game.harvest_msg(e["kind"] == "tree"), "info")

func send_cont(it: Dictionary) -> void:
	var k := key_of(it)
	if k >= 0:
		rpc_id(1, "c_cont", k, Inv.copy(it["items"]))

@rpc("any_peer", "call_remote", "reliable")
func c_cont(key: int, items: Array) -> void:
	if mode != "host":
		return
	var it := find_it(key)
	if it.is_empty() or not it.has("items"):
		return
	if bool(it.get("sealed", false)):
		# 0.35: запечатанный алтарь у хозяина — гость со старым состоянием его не опустошит
		game.world.mark(it)
		return
	it["items"] = Inv.copy(items)
	if String(it.get("butcher", "")) != "" and not Inv.is_empty(it["items"]):
		it["butcher"] = ""     # клиент разделал тушу
	if String(it["type"]) == "container":
		it["empty"] = false
		game.on_container_changed(it)
	game.world.mark(it)
	game.hud.container_changed(it)

func send_drop_bag(pos: Vector3, items: Array, nm: String, kind: String = "bag") -> void:
	rpc_id(1, "c_drop_bag", pos, Inv.copy(items), nm, kind)

@rpc("any_peer", "call_remote", "reliable")
func c_drop_bag(pos: Vector3, items: Array, nm: String, kind: String) -> void:
	if mode == "host":
		game.drop_bag(pos, Inv.copy(items), nm, "corpse" if kind == "corpse" else "bag")

func send_deploy(kind: String, pos: Vector3, rot: float) -> void:
	rpc_id(1, "c_deploy", kind, pos, rot)

@rpc("any_peer", "call_remote", "reliable")
func c_deploy(kind: String, pos: Vector3, rot: float) -> void:
	if mode != "host" or not Deploy.SIZES.has(kind):
		return
	var s := multiplayer.get_remote_sender_id()
	var pp = puppets.get(s)
	var who: String = String(pp.display_name) if pp != null and is_instance_valid(pp) else "?"
	if not game.place_deploy(kind, pos, rot, true, who):
		rpc_id(s, "h_got", {kind: 1}, "")
		rpc_id(s, "h_msg", "Здесь уже нельзя поставить — место заняли", "warn")

func send_pickup_deploy(d: Dictionary) -> void:
	rpc_id(1, "c_pickup_deploy", key_of(d))

@rpc("any_peer", "call_remote", "reliable")
func c_pickup_deploy(key: int) -> void:
	if mode != "host":
		return
	var s := multiplayer.get_remote_sender_id()
	var d := find_it(key)
	if d.is_empty() or String(d["type"]) != "deploy":
		return
	if Deploy.is_ride(String(d["kind"])) and (String(d.get("rider", "")) != "" or is_same(game.player.boat, d)):
		rpc_id(s, "h_msg", "%s: внутри кто-то есть" % String(d["name"]), "warn")
		return
	if d.has("items") and not Inv.is_empty(d["items"]):
		rpc_id(s, "h_msg", "Сначала освободите %s" % String(d["name"]).to_lower(), "warn")
		return
	var kind := String(d["kind"])
	game.remove_deploy(d)
	rpc_id(s, "h_got", {kind: 1}, "")

## Гость работает с грядкой: посадить, полить, удобрить, собрать, выкопать. Потраченное уже списано у него;
## хозяин выполняет действие и отдаёт урожай и «сдачу» (пустое ведро), а при отказе возвращает потраченное
func send_farm(d: Dictionary, what: String, arg, cost: Dictionary, swap: Dictionary) -> void:
	rpc_id(1, "c_farm", key_of(d), what, arg, cost, swap)

@rpc("any_peer", "call_remote", "reliable")
func c_farm(key: int, what: String, arg, cost: Dictionary, swap: Dictionary) -> void:
	if mode != "host":
		return
	var s := multiplayer.get_remote_sender_id()
	var d := find_it(key)
	var res := {"ok": false, "msg": "Грядки уже нет"}
	if not d.is_empty() and d.has("plants"):
		res = Farm.op(game, d, what, arg)
	if not bool(res["ok"]):
		if not cost.is_empty():
			rpc_id(s, "h_got", cost, "")
		if String(res["msg"]) != "":
			rpc_id(s, "h_msg", String(res["msg"]), "warn")
		return
	var got: Dictionary = (res.get("got", {}) as Dictionary).duplicate()
	for id in swap:
		got[id] = int(got.get(id, 0)) + int(swap[id])
	if not got.is_empty():
		rpc_id(s, "h_got", got, "pickup")
	if String(res["msg"]) != "":
		rpc_id(s, "h_msg", String(res["msg"]), "good")
	game.world.mark(d)
	Farm.refresh(d)
	game.hud.farm_changed(d)

func send_lit(d: Dictionary, on: bool) -> void:
	rpc_id(1, "c_lit", key_of(d), on)

@rpc("any_peer", "call_remote", "reliable")
func c_lit(key: int, on: bool) -> void:
	if mode != "host":
		return
	var d := find_it(key)
	if not d.is_empty() and Deploy.burns(String(d.get("kind", ""))):
		Deploy.set_lit(game, d, on, true)
		game.world.mark(d)
		game.hud.container_changed(d)

func send_free(a: Actor) -> void:
	rpc_id(1, "c_free", int(a.id))

@rpc("any_peer", "call_remote", "reliable")
func c_free(id: int) -> void:
	if mode != "host":
		return
	var s := multiplayer.get_remote_sender_id()
	for a in game.actors:
		if is_instance_valid(a) and int(a.id) == id and a is Villager and a.alive and a.is_interactable():
			var res: Dictionary = game.free_villager(a)
			rpc_id(s, "h_got", res["got"], "coin")
			rpc_id(s, "h_msg", res["msg"], "good")
			rpc_id(s, "h_rescue", String(res["v"]))
			return

@rpc("authority", "call_remote", "reliable")
func h_got(got: Dictionary, snd: String) -> void:
	if game.player == null:
		return
	game.give_got(got, snd)

@rpc("authority", "call_remote", "reliable")
func h_msg(text: String, kind: String) -> void:
	if game.hud != null:
		game.hud.message(text, kind)

## Сообщение всем игрокам (вход, выход, гибель)
func announce(text: String, kind: String = "info") -> void:
	if mode == "host":
		game.hud.message(text, kind)
		_to_ready("h_msg", [text, kind])
	elif mode == "client":
		rpc_id(1, "c_announce", text, kind)

## Хозяин: сообщение игроку по имени
func msg_to_name(nm: String, text: String, kind: String) -> void:
	if nm == my_name:
		game.hud.message(text, kind)
		return
	for pid in players:
		if pid != 1 and String(players[pid]["name"]) == nm:
			msg_to(int(pid), text, kind)
			return

## Хозяин: выдать гостю вещи (добыча с акулы и т. п.)
func give_to(pid: int, got: Dictionary, text: String = "") -> void:
	if mode != "host":
		return
	rpc_id(pid, "h_got", got, "")
	if text != "":
		rpc_id(pid, "h_msg", text, "good")

func msg_to(pid: int, text: String, kind: String) -> void:
	if pid == my_id():
		game.hud.message(text, kind)
	elif mode == "host":
		rpc_id(pid, "h_msg", text, kind)

## Хозяин: сообщение гостям, которые рядом с точкой (0.20: «дождь залил костёр»)
func announce_near(pos: Vector3, r: float, text: String, kind: String = "warn") -> void:
	if mode != "host":
		return
	for pid in puppets:
		var p = puppets[pid]
		if is_instance_valid(p) and (p as Node3D).global_position.distance_to(pos) < r:
			rpc_id(int(pid), "h_msg", text, kind)

@rpc("any_peer", "call_remote", "reliable")
func c_announce(text: String, kind: String) -> void:
	if mode == "host":
		announce(text.left(200), kind)

# --- кто обыскивает ящик ---
func set_busy(it: Dictionary, on: bool) -> void:
	if mode == "" or not ready_local:
		return
	var k := key_of(it)
	if k < 0:
		return
	if on:
		busy[k] = my_id()
	elif int(busy.get(k, 0)) == my_id():
		busy.erase(k)
	else:
		return
	rpc("n_busy", k, on)

@rpc("any_peer", "call_remote", "reliable")
func n_busy(k: int, on: bool) -> void:
	var s := multiplayer.get_remote_sender_id()
	if on:
		busy[k] = s
	elif int(busy.get(k, 0)) == s:
		busy.erase(k)

## Имя того, кто уже обыскивает этот ящик (пусто — свободен)
func busy_by_other(it: Dictionary) -> String:
	if mode == "":
		return ""
	var who := int(busy.get(key_of(it), 0))
	if who == 0 or who == my_id():
		return ""
	return String(players.get(who, {}).get("name", "Другой игрок"))

# --- вещи игрока: хозяин хранит их по имени (переподключение, сохранение партии) ---
func player_state() -> Dictionary:
	var p: Player = game.player
	return {"pos": p.position, "yaw": p.yaw, "hp": p.hp, "food": p.food, "water": p.water,
		"main": Inv.copy(p.main), "belt": Inv.copy(p.belt), "wear": Inv.copy(p.wear), "sel": p.sel,
		"known": p.known.duplicate(), "alive": p.alive, "markers": (game.markers as Array).duplicate(true),
		"quests": game.quests.to_dict() if game.quests != null else {}}

func apply_player_state(st: Dictionary) -> void:
	var p: Player = game.player
	p.position = st["pos"]
	p.velocity = Vector3.ZERO
	p.yaw = float(st["yaw"])
	p.rotation.y = p.yaw
	p.hp = clampf(float(st["hp"]), 10.0, 100.0)
	p.food = float(st["food"])
	p.water = float(st["water"])
	p.main = Inv.copy(st["main"])
	p.belt = Inv.copy(st["belt"])
	p.wear = Inv.wear_copy(st["wear"])
	p.sel = int(st["sel"])
	p.known = (st["known"] as Array).duplicate()
	if st.has("markers"):
		game.markers = (st["markers"] as Array).duplicate(true)
	if st.has("quests") and game.quests != null:
		game.quests.from_dict(st["quests"])
	p.weapon = ""
	p.held_id = "-"
	p.changed()

# --- задания и стражник-компаньон (0.16) ---
@rpc("authority", "call_remote", "reliable")
func h_rescue(vname: String) -> void:
	if game.quests != null:
		game.quests.on_rescue(vname)

## Хозяин: гость (или его стражник) убил цель — засчитать в задания гостя
func send_quest_kill(pid: int, keys: Array, pos: Vector3) -> void:
	if mode == "host" and pid != my_id():
		rpc_id(pid, "h_quest_kill", keys, pos)

@rpc("authority", "call_remote", "reliable")
func h_quest_kill(keys: Array, pos: Vector3) -> void:
	if game.quests != null and game.player != null:
		game.quests.on_kill(keys, pos)

## Гость нанял стражника (компоненты уже списаны у него; при отказе хозяин их вернёт)
func send_hire(vname: String, wid: String, cost: int) -> void:
	rpc_id(1, "c_hire", vname, wid, cost)

@rpc("any_peer", "call_remote", "reliable")
func c_hire(vname: String, wid: String, cost: int) -> void:
	if mode != "host":
		return
	var s := multiplayer.get_remote_sender_id()
	var pp = puppets.get(s)
	var nm := String(players.get(s, {}).get("name", ""))
	if pp == null or not is_instance_valid(pp) or nm == "":
		return
	var err: String = game.spawn_companion(nm, vname, Fighter.fix_wid(wid), pp.position)
	if err != "":
		rpc_id(s, "h_got", {"scrap": maxi(0, cost)}, "")
		rpc_id(s, "h_msg", err, "warn")

## Гость отдаёт приказ своему стражнику
func send_order(a: Actor) -> void:
	rpc_id(1, "c_order", int(a.id))

@rpc("any_peer", "call_remote", "reliable")
func c_order(id: int) -> void:
	if mode != "host":
		return
	var nm := String(players.get(multiplayer.get_remote_sender_id(), {}).get("name", ""))
	for a in game.actors:
		if is_instance_valid(a) and int(a.id) == id and a is Companion and a.alive and a.owner_name == nm:
			a.order()
			return

## Гость распускает своего стражника
func send_dismiss() -> void:
	rpc_id(1, "c_dismiss")

@rpc("any_peer", "call_remote", "reliable")
func c_dismiss() -> void:
	if mode != "host":
		return
	var c = game.companion_of(String(players.get(multiplayer.get_remote_sender_id(), {}).get("name", "")))
	if c != null:
		c.remove()

func send_stash() -> void:
	if mode == "client" and ready_local and game.player != null:
		rpc_id(1, "c_stash", player_state())

@rpc("any_peer", "call_remote", "reliable")
func c_stash(st: Dictionary) -> void:
	var s := multiplayer.get_remote_sender_id()
	if mode == "host" and players.has(s):
		stash[String(players[s]["name"])] = st

# --- автотест: клиент спрашивает хозяина о его состоянии ---
func ask(what: String, arg: int = 0) -> void:
	rpc_id(1, "c_test", what, arg)

@rpc("any_peer", "call_remote", "reliable")
func c_test(what: String, arg: int) -> void:
	if mode != "host":
		return
	var s := multiplayer.get_remote_sender_id()
	var res: Variant = null
	match what:
		"hp":
			res = float(game.player.hp)
		"cont_empty":
			var it := find_it(arg)
			res = (not it.is_empty()) and Inv.is_empty(it["items"])
		"deploys":
			res = (game.deploys as Array).size()
		"builds":
			res = (game.builds as Array).size()
		"stash":
			res = stash.has(String(players.get(s, {}).get("name", "")))
		"harvest_left":
			res = int(game.world.harvest_all[arg]["left"])
		"actor_alive":
			res = false
			for a in game.actors:
				if is_instance_valid(a) and int(a.id) == arg:
					res = bool(a.alive)
		"hit_me":
			var pp = puppets.get(s)
			if pp != null and is_instance_valid(pp):
				game.damage_actor(pp, float(arg), game.player, Vector3.ZERO)
			res = pp != null
		"puppet_downed":
			var pd = puppets.get(s)
			res = pd != null and is_instance_valid(pd) and bool(pd.downed)
		"revive_me":
			# хозяин «удерживает E» над раненым гостем
			var pr = puppets.get(s)
			res = pr != null and is_instance_valid(pr) and bool(pr.downed)
			if res:
				send_revive(s, my_name)
		"chat_last":
			# 0.27: последняя строка чата у хозяина
			var hist: Array = game.hud.chat_ui.history
			res = String(hist.back()) if not hist.is_empty() else ""
		"host_chat":
			send_chat("Привет, гость", false)
			res = true
		"accept_invite":
			if has_invite():
				team_request("accept", invite_from)
			res = team_of(my_name)
		"gest_states":
			var gst := _gesture_states(0)
			res = String((gst[s] as Array)[0]) if gst.has(s) else ""
		"puppet_gesture":
			# какую эмоцию гостя сейчас видит хозяин
			var pg = puppets.get(s)
			res = String(pg.model.gesture) if pg != null and is_instance_valid(pg) else "нет куклы"
		"host_gesture":
			# хозяин показывает эмоцию — гость проверит её на кукле хозяина
			game.player.play_gesture(String(Gestures.LIST[clampi(int(arg), 0, Gestures.LIST.size() - 1)]["id"]))
			res = String(game.player.gesture)
		"puppet_pos":
			var pq = puppets.get(s)
			res = pq.position if pq != null and is_instance_valid(pq) else Vector3.INF
		"puppet_torch":
			# что у гостя в руке, как его видит хозяин: "оружие|пламя видно|свет включён"
			var pt = puppets.get(s)
			res = "нет"
			if pt != null and is_instance_valid(pt):
				var wn: Node3D = pt.model.weapon
				var fl: Node3D = wn.get_node_or_null("Flame") if wn != null else null
				var li: OmniLight3D = wn.get_node_or_null("Light") if wn != null else null
				res = "%s|%s|%s" % [String(pt.weapon_id), fl != null and fl.is_visible_in_tree(), li != null and li.is_visible_in_tree() and li.light_energy > 0.1]
		"spawn_zombie":
			# мертвец в паре метров перед гостем
			var pz = puppets.get(s)
			res = -1
			if pz != null and is_instance_valid(pz):
				var zp: Vector3 = pz.position + Vector3(2.0, 0, 0)
				var z := Zombie.new()
				z.setup_zombie(game, Vector3(zp.x, game.world.h(zp.x, zp.z), zp.z), int(game.day))
				z.state = "hunt"
				z.y_offset = 0.0
				z.collision_layer = 2
				z.damage = 0.0
				game.actors.append(z)
				res = int(z.id)
		"remove_actor":
			res = false
			for a in game.actors:
				if is_instance_valid(a) and int(a.id) == arg:
					a.remove()
					game.actors.erase(a)   # сразу из списка: иначе следующий тик NPC наткнётся на удалённого
					res = true
					break
		"veh":
			# 0.28: [водитель, где машина (куда доезжает), сидит ли кукла гостя]
			var pv = puppets.get(s)
			res = []
			for dv in game.deploys:
				if Deploy.is_vehicle(String(dv["kind"])):
					res = [String(dv.get("rider", "")), dv.get("net_to", dv["base"]), pv != null and is_instance_valid(pv) and bool(pv.sitting)]
		"altar":
			# 0.35: состояние алтаря в пещере у хозяина: "запечатан|сколько жаровен горит по порядку"
			res = "нет"
			for it in game.world.interactables:
				if String(it.get("type", "")) == "container" and String(it.get("kind", "")) == "altar":
					res = "%s|%d" % [bool(it["sealed"]), Caves.puzzle_seq(it).size()]
		"puppet_look":
			# 0.36: как хозяин видит гостя: "причёска|очки|головной убор"
			var pl = puppets.get(s)
			res = "нет"
			if pl != null and is_instance_valid(pl):
				var lk: Dictionary = pl.model.look
				res = "%s|%s|%s" % [String(lk.get("hairstyle", "")), String(lk.get("glasses", "")), String(lk.get("head", ""))]
		"host_look":
			var hl: Dictionary = game.my_look()
			res = "%s|%s|%s" % [String(hl["hair"]), String(hl["glasses"]), String(hl["head"])]
		"burning":
			res = false
			for a in game.actors:
				if is_instance_valid(a) and int(a.id) == arg:
					res = bool(a.burning)
	rpc_id(s, "h_test", what, res)

@rpc("authority", "call_remote", "reliable")
func h_test(what: String, res: Variant) -> void:
	test_replies[what] = res
