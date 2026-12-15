class_name WorldEvents
extends RefCounted
## События мира (0.15) — чтобы каждый день на острове шёл по-своему:
##  • сброс груза — над островом пролетает самолёт и сбрасывает на парашюте ящик с дымовой шашкой;
##    к месту падения идут банды. Ящик лежит 15 минут.
##  • кровавая луна — каждую BLOOD_EVERY-ю ночь луна краснеет: мертвецов больше, громил больше,
##    а орда идёт прямо на базу игроков (нет базы — на самих игроков).
##  • налёт бандитов — днём, с 3-го дня, банда приходит ломать базу игроков.
## 0.15.2: за RAID_WARN секунд до налёта над лагерем бандитов поднимается дым, на карте — метка
## «Банда собирается»; за минуту до кровавой луны слышен вой. Если хозяев нет у базы, налётчики
## не ломают стены, а обчищают ящики и через пару минут уходят с добычей.
## Решения принимает хозяин (или одиночная игра); гости видят самолёт, парашют и небо сами.

const BLOOD_EVERY := 4
const DROP_MIN := 780.0          # между самолётами, секунд (сутки ≈ 1200 с: день 900, ночь 300)
const DROP_MAX := 1260.0
const RAID_MIN := 1000.0
const RAID_MAX := 1700.0
const RAID_MIN_PIECES := 4       # меньше деталей — это ещё не база
const PLANE_ALT := 95.0
const PLANE_SPEED := 55.0
const PLANE_PATH := 1000.0
const CHUTE_T := 14.0
const DROP_LIFE := 900.0
const SIEGE_DMG_K := 3.0         # бандиты ломают постройки сильнее мертвецов (у них топоры)
const RAID_WARN := 90.0          # за сколько секунд до налёта — дым над лагерем и предупреждение
const BLOOD_WARN := 60.0         # за сколько секунд до кровавой луны — вой
const ABSENT_R := 70.0           # дальше этого от базы — «хозяев нет дома»
const BACK_R := 45.0             # хозяин подошёл ближе — налёт становится настоящим
const ABSENT_TIME := 170.0       # сколько бандиты хозяйничают на пустой базе, потом уходят
const ABSENT_DMG_K := 0.25       # без хозяев стены рубят вполсилы (лениво, ради прохода к ящикам)

var game
var enabled := true              # автотесты старых версий выключают события
var drop_t := 700.0              # до следующего самолёта
var raid_t := 1300.0             # до следующего налёта на базу
var horde_day := -1              # в какую ночь уже выпустили орду кровавой луны
var warned_day := -1             # о какой кровавой луне уже предупредили
var blood_msg_day := -1
var raid_gang = null
var raid_pending := false        # о налёте уже предупредили — он будет, даже если начнёт темнеть
var warn_smoke: Array = []       # у всех: [точка лагеря, осталось секунд, узел столба дыма]
var warned2_day := -1            # вой за минуту до кровавой луны
var rob_msg_t := 0.0
var raid_loot_msg := 0
var planes: Array = []           # [узел, откуда, куда, время, прошло, звук]
var chutes: Array = []           # [узел, сверху, земля, время, прошло]
var smoke_t := 0.0
var marks_t := 0.0
var _marks: Array = []
var heart_t := 0.0

func _init(g) -> void:
	game = g

static func blood_night(day: int) -> bool:
	return day >= BLOOD_EVERY and day % BLOOD_EVERY == 0

## Сейчас ночь кровавой луны (день не меняется до 6:00, а ночь кончается в 5:36)
func is_blood_moon() -> bool:
	return enabled and game.is_night() and blood_night(int(game.day))

# ---------------- хозяин: расписание ----------------
func tick(dt: float) -> void:
	if not enabled:
		return
	var g = game
	drop_t -= dt
	if drop_t <= 0.0:
		drop_t = randf_range(DROP_MIN, DROP_MAX)
		if g.random_player() != null:
			start_drop()
	raid_t -= dt
	if not raid_pending and raid_t <= RAID_WARN and raid_t > 0.0:
		# заранее: соберётся ли банда (день, 3-й день и позже, база есть, налёта сейчас нет)
		if raid_ready():
			raid_pending = true
			warn_raid()
		else:
			raid_t = randf_range(RAID_MIN, RAID_MAX)
	if raid_t <= 0.0:
		raid_t = randf_range(RAID_MIN, RAID_MAX)
		if raid_pending:
			raid_pending = false
			start_raid()
	if is_blood_moon() and horde_day != int(g.day):
		horde_day = int(g.day)
		spawn_horde()
	if raid_gang != null:
		if not raid_gang.is_alive():
			if raid_gang.state == "siege":
				_say("Налёт отбит — банда, что ломала вашу базу, перебита!", "good")
			raid_gang = null
		elif raid_gang.state != "siege":
			var ns: int = raid_gang.stolen_count()
			if ns > 0:
				_say("Бандиты ушли от вашей базы и унесли из ящиков вещей: %d. Догоните их — украденное выпадет из сумок!" % ns, "warn")
			else:
				_say("Бандиты ушли от вашей базы.", "info")
			raid_gang = null

# ---------------- все: небо, дым, сердце, предупреждения ----------------
func tick_visual(dt: float) -> void:
	var g = game
	var day := int(g.day)
	var hr := float(g.hour)
	# кровавая луна: предупреждение вечером, красное небо ночью
	if enabled and blood_night(day) and hr >= 17.0 and hr < 20.3 and warned_day != day:
		warned_day = day
		g.hud.message("Луна наливается кровью... Этой ночью орда мертвецов придёт к вашему дому — укрепите стены!", "warn")
		g.sfx.play("howl", 0.5)
	# за минуту до темноты — вой: орда вот-вот выйдет
	var to_night: float = (20.3 - hr) * DayNight.DAY_SEC / 14.7
	if enabled and blood_night(day) and hr < 20.3 and to_night <= BLOOD_WARN and warned2_day != day:
		warned2_day = day
		g.hud.message("Над островом разносится вой... Через минуту кровавая луна — орда выйдет к вашему дому!", "warn")
		g.sfx.play("howl", 1.0, 0.02)
		g.after(1.4, func(): g.sfx.play("howl", 0.7, 0.1))
		g.after(3.0, func(): g.sfx.play("growl", 0.6))
	if is_blood_moon() and blood_msg_day != day:
		blood_msg_day = day
		g.hud.message("КРОВАВАЯ ЛУНА! Мертвецов вдвое больше, и они идут прямо на вашу базу!", "warn")
		g.sfx.play("growl", 0.8)
	var want := 0.0
	if enabled and blood_night(day):
		if g.is_night():
			want = 1.0
		elif hr >= 17.0:
			want = clampf((hr - 17.0) / 3.3, 0.0, 1.0) * 0.6
	g.sky.blood = move_toward(g.sky.blood, want, dt * 0.25)
	_tick_planes(dt)
	_tick_chutes(dt)
	_tick_warn_smoke(dt)
	# дым над сброшенным грузом
	smoke_t -= dt
	if smoke_t <= 0.0:
		smoke_t = 0.12
		var pp: Vector3 = g.player.position
		for it in g.world.interactables:
			if String(it.get("kind", "")) == "airdrop":
				var p: Vector3 = it["pos"]
				if p.distance_to(pp) < 600.0:
					g.fx.smoke(p + Vector3(0.6, 0.4, 0.2))
	# раненый: стук сердца, чем ближе конец — тем чаще
	var pl = g.player
	if pl != null and pl.alive and pl.downed:
		heart_t -= dt
		if heart_t <= 0.0:
			var k: float = clampf(float(pl.bleed_t) / maxf(1.0, float(pl.bleed_max)), 0.0, 1.0)
			heart_t = lerpf(0.45, 1.2, k)
			g.sfx.play("heart", 0.9, 0.0)
	marks_t -= dt
	if marks_t <= 0.0:
		marks_t = 0.5
		_marks = _collect_marks()

# ---------------- сброс груза ----------------
## Куда сбросить: суша в 90–220 м от случайного игрока, подальше от монументов, воды и баз
func pick_drop_spot() -> Vector3:
	var g = game
	var W = g.world
	var c: Vector3 = Vector3.ZERO
	var rp = g.random_player()
	if rp != null:
		c = rp.position
	for t in 60:
		var a := randf() * TAU
		var d := randf_range(90.0, 220.0) if t < 40 else randf_range(20.0, Terrain.ISLAND_RADIUS * 0.7)
		var x := (c.x + cos(a) * d) if t < 40 else cos(a) * d
		var z := (c.z + sin(a) * d) if t < 40 else sin(a) * d
		var hh: float = W.h(x, z)
		if hh < 1.5 or hh > 40.0:
			continue
		if not W.near_monument(x, z, 12.0).is_empty():
			continue
		var p := Vector3(x, hh, z)
		if not g.nearest_build(p, 30.0).is_empty():
			continue
		# склон не слишком крутой — ящик не укатится
		if absf(W.h(x + 2.0, z) - hh) > 1.6 or absf(W.h(x, z + 2.0) - hh) > 1.6:
			continue
		return p
	var wreck: Dictionary = W.monuments_of("wreck")[0]
	return Vector3(float(wreck["x"]) + 25.0, W.h(float(wreck["x"]) + 25.0, float(wreck["z"])), float(wreck["z"]))

## Хозяин: запустить самолёт. Возвращает точку, куда упадёт груз
func start_drop(spot = null) -> Vector3:
	var p: Vector3 = spot if spot is Vector3 else pick_drop_spot()
	var ang := randf() * TAU
	var d3 := Vector3(cos(ang), 0, sin(ang))
	var a := Vector3(p.x, PLANE_ALT, p.z) - d3 * PLANE_PATH * 0.5
	var b := Vector3(p.x, PLANE_ALT, p.z) + d3 * PLANE_PATH * 0.5
	var dur := PLANE_PATH / PLANE_SPEED
	_fx_all("plane", [a, b, dur])
	_say("Слышен гул самолёта — он сбросит груз над островом!", "warn")
	game.after(dur * 0.5, func(): _release(p))
	return p

func _release(p: Vector3) -> void:
	if game.world == null:
		return
	_fx_all("chute", [Vector3(p.x, PLANE_ALT - 4.0, p.z), p, CHUTE_T])
	_say("Груз сброшен на парашюте! Место отмечено на карте и компасе — туда уже идут бандиты.", "warn")
	send_gangs(p)
	game.after(CHUTE_T, func(): land_drop(p))

## Ящик коснулся земли: появляется контейнер с хорошей добычей
func land_drop(p: Vector3) -> Dictionary:
	var g = game
	if g.world == null:
		return {}
	var it: Dictionary = g.drop_bag(p, Items.roll_loot("airdrop"), "Сброшенный груз", "airdrop")
	g.sound_at("thud", p, 0.03, 1.0)
	return it

## Банды (налётчики и разведка) идут к месту сброса; если никого нет — база высылает новую банду
func send_gangs(p: Vector3) -> int:
	var g = game
	var n := 0
	for gg in g.gangs:
		if not gg.is_alive() or (gg.type != "raid" and gg.type != "scout"):
			continue
		if gg.state == "return" or gg.state == "report" or gg.state == "siege" or not gg.captives.is_empty():
			continue
		gg.send_to(p, 320.0)
		n += 1
	if n == 0 and g.gangs.size() < 5:
		var ng = g.spawn_gang("raid")
		if ng != null:
			ng.send_to(p, 360.0)
			n = 1
	return n

# ---------------- кровавая луна ----------------
## Орда кровавой луны: кольцом вокруг базы игроков (если игрок рядом с ней) или вокруг игрока
func spawn_horde() -> int:
	var g = game
	var rp = g.random_player()
	if rp == null:
		return 0
	var goal = g.base_center()
	var around: Vector3 = rp.position
	if goal is Vector3 and g.nearest_player_dist(goal) < 120.0:
		around = goal
	else:
		goal = null
	var np: int = maxi(1, g.all_players().size())
	var n: int = mini(8 + int(g.day), 22) + (np - 1) * 3
	var brutes: int = 1 + floori(float(g.day) / 8.0)
	var made := 0
	for i in n:
		for t in 10:
			var a := randf() * TAU
			var d := randf_range(48.0, 72.0)
			var x := around.x + cos(a) * d
			var z := around.z + sin(a) * d
			var hh: float = g.world.h(x, z)
			if hh < 0.8 or g.nearest_player_dist(Vector3(x, 0, z)) < 25.0:
				continue
			var mn: Dictionary = g.world.near_monument(x, z, -4.0)
			if not mn.is_empty() and mn["type"] != "ruins":
				continue
			var zb := Zombie.new()
			zb.setup_zombie(g, Vector3(x, hh, z), int(g.day))
			if made < brutes:
				zb.make_brute()
			zb.horde_goal = goal
			zb.horde = true
			g.actors.append(zb)
			made += 1
			break
	return made

# ---------------- налёт на базу ----------------
## Может ли сейчас собраться налёт (проверка за RAID_WARN секунд до него)
func raid_ready() -> bool:
	var g = game
	if int(g.day) < 3 or g.is_night() or g.base_mon.is_empty():
		return false
	if raid_gang != null and raid_gang.is_alive():
		return false
	var c = g.base_center()
	return c is Vector3 and g.builds_near(c, 25.0) >= RAID_MIN_PIECES

## Предупреждение о налёте: дым над лагерем бандитов у всех, сообщение со стороной света, метка на карте
func warn_raid() -> void:
	var g = game
	var bm: Dictionary = g.base_mon
	if bm.is_empty():
		return
	var camp := Vector3(float(bm["x"]), g.world.h(float(bm["x"]), float(bm["z"])), float(bm["z"]))
	_fx_all("raid_warn", [camp, RAID_WARN + 30.0])
	var dir := ""
	var c = g.base_center()
	if c is Vector3:
		dir = ", со стороны: %s" % _dir_name(camp - (c as Vector3))
	_say("Над лагерем бандитов поднялся дым — банда собирается в набег на вашу базу! Будут примерно через полторы минуты%s. Метка на карте." % dir, "warn")

func start_raid():
	var g = game
	if g.base_mon.is_empty():
		return null
	var c = g.base_center()
	if not (c is Vector3) or g.builds_near(c, 25.0) < RAID_MIN_PIECES:
		return null
	if raid_gang != null and raid_gang.is_alive():
		return null
	var free: Array = g.gangs_of("raid").filter(func(r): return r.state != "attack" and r.state != "return" and r.captives.is_empty())
	var gang = free[0] if not free.is_empty() else (g.spawn_gang("raid") if g.gangs.size() < 6 else null)
	if gang == null:
		return null
	gang.send_siege(c)
	raid_gang = gang
	var dir := ""
	var pl = g.player
	if pl != null:
		var base_mon: Dictionary = g.base_mon
		if not base_mon.is_empty():
			dir = " Они идут со стороны лагеря бандитов (%s)." % _dir_name(Vector3(base_mon["x"], 0, base_mon["z"]) - c)
	_say("Бандиты идут грабить вашу базу!%s" % dir, "warn")
	return gang

## Банда налёта дошла до базы
func on_raid_arrived(gang) -> void:
	if gang != null and gang.absent:
		_say("Бандиты хозяйничают на вашей базе, пока вас нет, — обчищают ящики! Через пару минут уйдут с добычей.", "warn")
	else:
		_say("Бандиты у вашей базы — ломают стены и двери!", "warn")

## Хозяин вернулся на базу во время налёта без него
func on_owner_back(_gang) -> void:
	_say("Бандиты заметили хозяина — теперь они ломают стены всерьёз!", "warn")

## Бандит вынес стопку из ящика базы
func on_box_robbed(_box) -> void:
	if game.elapsed < rob_msg_t:
		return
	rob_msg_t = game.elapsed + 30.0
	_say("Бандиты выносят вещи из вашего ящика!", "warn")

static func _dir_name(v: Vector3) -> String:
	var a := fposmod(rad_to_deg(atan2(v.x, -v.z)), 360.0)
	var names := ["север", "северо-восток", "восток", "юго-восток", "юг", "юго-запад", "запад", "северо-запад"]
	return names[int(round(a / 45.0)) % 8]

# ---------------- метки на карте и компасе ----------------
func marks() -> Array:
	return _marks

func _collect_marks() -> Array:
	var g = game
	var out: Array = []
	for c in chutes:
		var p: Vector3 = c[2]
		out.append({"x": p.x, "z": p.z, "shape": "star", "col": 1, "name": "Груз падает", "ev": true})
	for it in g.world.interactables:
		if String(it.get("kind", "")) == "airdrop":
			var p: Vector3 = it["pos"]
			out.append({"x": p.x, "z": p.z, "shape": "star", "col": 1, "name": "Сброшенный груз", "ev": true})
	for pp in g.net.puppet_list():
		if pp.has_state and pp.alive and pp.downed:
			out.append({"x": pp.position.x, "z": pp.position.z, "shape": "cross", "col": 0, "name": "Ранен: %s" % pp.net_name, "ev": true})
	for w in warn_smoke:
		var wp: Vector3 = w[0]
		out.append({"x": wp.x, "z": wp.z, "shape": "danger", "col": 0, "name": "Банда собирается в набег", "ev": true})
	if raid_gang != null and raid_gang.is_alive() and raid_gang.state == "siege":
		var L = raid_gang.leader()
		if L != null:
			out.append({"x": L.position.x, "z": L.position.z, "shape": "danger", "col": 0, "name": "Налёт бандитов", "ev": true})
	return out

# ---------------- самолёт и парашют (у всех) ----------------
func _fx_all(kind: String, args: Array) -> void:
	play_fx(kind, args)
	game.net.send_event_fx(kind, args)

func play_fx(kind: String, args: Array) -> void:
	var g = game
	if g.game3d == null:
		return
	match kind:
		"plane":
			var n := _plane_model()
			g.game3d.add_child(n)
			planes.append([n, args[0], args[1], float(args[2]), 0.0, false])
		"raid_warn":
			var sm := _smoke_column()
			g.game3d.add_child(sm)
			sm.position = args[0]
			warn_smoke.append([args[0], float(args[1]), sm])
			marks_t = 0.0
			g.sfx.play("bell", 0.55, 0.0)
		"chute":
			var n := _chute_model()
			g.game3d.add_child(n)
			n.position = args[0]
			chutes.append([n, args[0], args[1], float(args[2]), 0.0])
			marks_t = 0.0

func _tick_planes(dt: float) -> void:
	var i := planes.size() - 1
	while i >= 0:
		var e: Array = planes[i]
		e[4] = float(e[4]) + dt
		var t := float(e[4]) / float(e[3])
		var n: Node3D = e[0]
		if t >= 1.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			planes.remove_at(i)
		else:
			var a: Vector3 = e[1]
			var b: Vector3 = e[2]
			n.position = a.lerp(b, t)
			var fwd := (b - a).normalized()
			n.look_at(n.position + fwd, Vector3.UP)
			n.rotate_object_local(Vector3.FORWARD, sin(float(e[4]) * 0.7) * 0.05)
			for pr in n.get_children():
				if pr.name.begins_with("Prop"):
					(pr as Node3D).rotate_object_local(Vector3.FORWARD, dt * 40.0)
			# гул: включаем, когда самолёт подлетает (слышно метров за 450)
			if not bool(e[5]) and game.player != null and n.position.distance_to(game.player.position) < 470.0:
				e[5] = true
				game.sfx.play("plane", 0.9, 0.02)
		i -= 1

func _tick_chutes(dt: float) -> void:
	var i := chutes.size() - 1
	while i >= 0:
		var e: Array = chutes[i]
		e[4] = float(e[4]) + dt
		var t := float(e[4]) / float(e[3])
		var n: Node3D = e[0]
		if t >= 1.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			chutes.remove_at(i)
			marks_t = 0.0
		else:
			var a: Vector3 = e[1]
			var b: Vector3 = e[2]
			n.position = a.lerp(b, t)
			var sw := float(e[4])
			n.rotation = Vector3(sin(sw * 0.9) * 0.08, sw * 0.15, cos(sw * 0.7) * 0.08)
			if randf() < dt * 8.0:
				game.fx.smoke(n.position + Vector3(0, 0.3, 0))
		i -= 1

## Столб дыма над лагерем бандитов: виден издалека, медленно клубится, через RAID_WARN+30 с тает
func _tick_warn_smoke(dt: float) -> void:
	var i := warn_smoke.size() - 1
	while i >= 0:
		var e: Array = warn_smoke[i]
		e[1] = float(e[1]) - dt
		var n: Node3D = e[2]
		if float(e[1]) <= 0.0 or not is_instance_valid(n):
			if is_instance_valid(n):
				n.queue_free()
			warn_smoke.remove_at(i)
			marks_t = 0.0
		else:
			var fade := clampf(float(e[1]) / 15.0, 0.0, 1.0)
			var k := 0
			for c in n.get_children():
				var mi := c as MeshInstance3D
				if mi == null:
					continue
				var t: float = float(game.elapsed) * 0.35 + float(k) * 0.9
				var y0 := 4.0 + float(k) * 5.5
				mi.position = Vector3(sin(t) * (1.0 + k * 0.5) + k * 1.2, y0 + fmod(game.elapsed * 0.8, 5.5), cos(t * 0.8) * (1.0 + k * 0.4))
				mi.scale = Vector3.ONE * (1.0 + 0.12 * sin(t * 1.7)) * fade
				k += 1
			if game.player != null and n.position.distance_to(game.player.position) < 250.0 and randf() < dt * 6.0:
				game.fx.smoke(n.position + Vector3(0, 1.5, 0), Color(0.3, 0.29, 0.28))
		i -= 1

static func _smoke_column() -> Node3D:
	var n := Node3D.new()
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.22, 0.21, 0.2, 0.55)
	for k in 9:
		var sp := SphereMesh.new()
		sp.radius = 2.2 + k * 0.55
		sp.height = sp.radius * 1.7
		sp.radial_segments = 10
		sp.rings = 5
		_mesh(n, sp, m, Vector3(0, 4.0 + k * 5.5, 0))
	return n

static func _mesh(parent: Node3D, m: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, nm: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if nm != "":
		mi.name = nm
	parent.add_child(mi)
	return mi

static func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b

static func _cyl(rt: float, rb: float, h: float, seg: int = 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

## Транспортный самолёт: фюзеляж, крылья с двумя моторами, хвост. Нос смотрит в -Z
static func _plane_model() -> Node3D:
	var n := Node3D.new()
	var body := Tex.color_mat(Color(0.34, 0.37, 0.29), {"roughness": 0.7})
	var dark := Tex.color_mat(Color(0.12, 0.13, 0.12), {"roughness": 0.6})
	var glass := Tex.color_mat(Color(0.15, 0.2, 0.25), {"metallic": 0.5, "roughness": 0.2})
	_mesh(n, _cyl(1.25, 1.25, 15.0), body, Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
	_mesh(n, _cyl(0.35, 1.25, 4.0), body, Vector3(0, 0.25, 9.5), Vector3(-PI / 2.0, 0, 0))
	var nose := SphereMesh.new()
	nose.radius = 1.25
	nose.height = 2.6
	_mesh(n, nose, body, Vector3(0, 0, -7.5))
	_mesh(n, _box(Vector3(1.6, 0.5, 0.9)), glass, Vector3(0, 0.75, -7.4), Vector3(0.35, 0, 0))
	_mesh(n, _box(Vector3(26.0, 0.32, 3.0)), body, Vector3(0, 0.75, -1.0))
	_mesh(n, _box(Vector3(8.0, 0.22, 1.8)), body, Vector3(0, 0.6, 10.6))
	_mesh(n, _box(Vector3(0.25, 3.2, 2.4)), body, Vector3(0, 2.0, 10.4), Vector3(-0.25, 0, 0))
	for sx in [-4.6, 4.6]:
		_mesh(n, _cyl(0.55, 0.45, 3.4), body, Vector3(sx, 0.5, -1.9), Vector3(PI / 2.0, 0, 0))
		var pr := Node3D.new()
		pr.name = "Prop%d" % int(sx)
		pr.position = Vector3(sx, 0.5, -3.75)
		n.add_child(pr)
		_mesh(pr, _box(Vector3(3.2, 0.25, 0.08)), dark, Vector3.ZERO)
		_mesh(pr, _box(Vector3(0.25, 3.2, 0.08)), dark, Vector3.ZERO)
	# опознавательные звёзды на крыльях
	var red := Tex.color_mat(Color(0.75, 0.12, 0.1), {"roughness": 0.6})
	for sx in [-9.0, 9.0]:
		_mesh(n, _cyl(0.8, 0.8, 0.05, 10), red, Vector3(sx, 0.93, -1.0))
	return n

## Ящик на парашюте: купол в красно-белую полоску, стропы, под ними груз
static func _chute_model() -> Node3D:
	var n := Node3D.new()
	var crate := Models.crate("airdrop")
	n.add_child(crate)
	var red := Tex.color_mat(Color(0.85, 0.2, 0.15), {"roughness": 0.9, "double": true})
	var white := Tex.color_mat(Color(0.92, 0.9, 0.85), {"roughness": 0.9, "double": true})
	var segs := 8
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var pnl := SphereMesh.new()
		pnl.radius = 3.2
		pnl.height = 2.4
		pnl.is_hemisphere = true
		pnl.radial_segments = 4
		pnl.rings = 4
		var mi := _mesh(n, pnl, red if i % 2 == 0 else white, Vector3(0, 6.2, 0), Vector3(0, a0, 0))
		mi.scale = Vector3(1.0, 1.0, 0.42)
	var rope := Tex.color_mat(Color(0.8, 0.78, 0.7))
	for i in 6:
		var a := TAU * float(i) / 6.0
		var top := Vector3(cos(a) * 2.9, 6.2, sin(a) * 2.9)
		var bot := Vector3(0, 0.9, 0)
		var mid := (top + bot) * 0.5
		var r := _mesh(n, _cyl(0.02, 0.02, top.distance_to(bot), 4), rope, mid)
		r.basis = Basis(Quaternion(Vector3.UP, (top - bot).normalized()))
	return n

func _say(text: String, kind: String) -> void:
	var g = game
	if g.net.mode == "host":
		g.net.announce(text, kind)
	else:
		g.hud.message(text, kind)

# ---------------- сохранение ----------------
func save_state() -> Dictionary:
	return {"drop_t": drop_t, "raid_t": raid_t, "horde_day": horde_day, "warned_day": warned_day, "blood_msg_day": blood_msg_day,
		"raid_pending": raid_pending, "warned2_day": warned2_day}

func load_state(d: Dictionary) -> void:
	drop_t = float(d.get("drop_t", drop_t))
	raid_t = float(d.get("raid_t", raid_t))
	horde_day = int(d.get("horde_day", -1))
	warned_day = int(d.get("warned_day", -1))
	blood_msg_day = int(d.get("blood_msg_day", -1))
	warned2_day = int(d.get("warned2_day", -1))
	raid_pending = bool(d.get("raid_pending", false))
