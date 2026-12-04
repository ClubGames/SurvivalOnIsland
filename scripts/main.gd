extends Node
## Точка входа: меню, игровой цикл, директор событий (зомби, банды, жители), бой и взаимодействие

var settings := {"sens": 1.0, "vol": 0.6, "quality": "med"}
var sfx: Sfx
var hud: Hud
var game3d: Node3D
var world: World
var sky: DayNight
var fx: Fx
var player: Player
var actors_root: Node3D
var actors: Array = []
var gangs: Array = []
var stats := {"zombies": 0, "bandits": 0, "rescued": 0}
var hour := 8.0
var day := 1
var elapsed := 0.0
var was_night := false
var zombie_timer := 0.0
var gang_timer := 30.0
var vill_timer := 0.0
var guard_timer := 0.0
var base_mon: Dictionary = {}
var cage_used: Array = [false, false, false, false]
var fire_lights: Array = []
var running := false
var seed_v := 0
var autotest := false
var last_save_t := 0.0     # elapsed на момент последнего сохранения
var save_msg_t := 0.0
var save_slot := ""           # слот текущей партии (user://saves/<слот>.sav); автосохранение пишет сюда
var save_name := ""           # имя партии в списке сохранений
var shots_dir := ""
var deploys: Array = []       # постройки игрока (ящики, печи, верстаки)
const LIVE_PANELS := ["", "death", "inventory", "craft"]   # окна, при которых мир не останавливается (как в Rust)
var _menu_loading := false

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	print("Запуск: Godot %s, рендер %s" % [Engine.get_version_info()["string"], DisplayServer.get_name()])
	_setup_input()
	_load_settings()
	sfx = Sfx.new()
	add_child(sfx)
	print("Звук синтезирован: %d мс" % (Time.get_ticks_msec() - t0))
	sfx.set_volume(settings["vol"])
	hud = Hud.new(self)
	add_child(hud)
	print("Интерфейс: %d мс" % (Time.get_ticks_msec() - t0))
	hud.menu_sens.set_value_no_signal(settings["sens"])
	hud.menu_vol.set_value_no_signal(settings["vol"])
	hud.menu_quality.select(["low", "med", "high"].find(settings["quality"]))
	var args := OS.get_cmdline_user_args()
	var has_seed := false
	for a in args:
		if a == "--autotest":
			autotest = true
		elif a.begins_with("--shots="):
			shots_dir = a.substr(8)
		elif a.begins_with("--seed="):
			hud.menu_seed.text = a.substr(7)
			has_seed = true
	if autotest or shots_dir != "":
		# сторож: если сценарий оборвался из-за ошибки — выходим с кодом 3
		get_tree().create_timer(300.0).timeout.connect(_watchdog)
		if not hud.menu_seed.text.is_valid_int() or not has_seed:
			hud.menu_seed.text = "12345"
		_begin_autotest()
	else:
		hud.open_panel("menu")

# ---------------- ввод ----------------
func _add_action(name: String, keys: Array, mouse: int = -1) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(name, e)
	if mouse >= 0:
		var m := InputEventMouseButton.new()
		m.button_index = mouse
		InputMap.action_add_event(name, m)

func _setup_input() -> void:
	_add_action("move_forward", [KEY_W, KEY_UP])
	_add_action("move_back", [KEY_S, KEY_DOWN])
	_add_action("move_left", [KEY_A, KEY_LEFT])
	_add_action("move_right", [KEY_D, KEY_RIGHT])
	_add_action("sprint", [KEY_SHIFT])
	_add_action("crouch", [KEY_CTRL, KEY_C])
	_add_action("jump", [KEY_SPACE])
	_add_action("fire", [], MOUSE_BUTTON_LEFT)
	_add_action("interact", [KEY_E])
	_add_action("reload", [KEY_R])
	_add_action("flashlight", [KEY_F])
	_add_action("heal", [KEY_H])
	_add_action("eat", [KEY_G])
	_add_action("craft", [KEY_Q])
	_add_action("drink", [KEY_V])
	_add_action("inventory", [KEY_TAB, KEY_I])
	_add_action("map", [KEY_M])
	_add_action("pause", [KEY_ESCAPE])
	_add_action("quicksave", [KEY_F5])
	_add_action("quickload", [KEY_F9])
	for i in range(1, 7):
		_add_action("weapon_%d" % i, [KEY_0 + i])

func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		settings["sens"] = cf.get_value("game", "sens", 1.0)
		settings["vol"] = cf.get_value("game", "vol", 0.6)
		settings["quality"] = cf.get_value("game", "quality", "med")

func save_settings() -> void:
	settings["sens"] = hud.menu_sens.value
	settings["vol"] = hud.menu_vol.value
	settings["quality"] = ["low", "med", "high"][maxi(0, hud.menu_quality.selected)]
	sfx.set_volume(settings["vol"])
	var cf := ConfigFile.new()
	for k in settings:
		cf.set_value("game", k, settings[k])
	cf.save("user://settings.cfg")

func _apply_quality() -> void:
	var vp := get_viewport()
	match settings["quality"]:
		"low":
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.scaling_3d_scale = 0.75
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		"high":
			vp.msaa_3d = Viewport.MSAA_4X
			vp.scaling_3d_scale = 1.0
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		_:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.scaling_3d_scale = 1.0
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

func _unhandled_input(event: InputEvent) -> void:
	if not running or player == null:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var mm := event as InputEventMouseMotion
	if mm != null:
		if captured and hud.panel == "" and player.alive:
			player.look(mm.relative, settings["sens"])
		return
	var mb := event as InputEventMouseButton
	if mb != null:
		if not mb.pressed:
			return
		if hud.panel == "" and not captured and player.alive:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if hud.panel == "" and captured:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				player.press_fire()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				player.cycle_weapon(1)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				player.cycle_weapon(-1)
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var p := hud.panel
	if p == "death" or p == "menu":
		if p == "death" and event.is_action("quickload"):
			continue_game()
		return
	if p != "":
		if p == "inventory" and event.is_action("inventory"):
			hud.close_panel()
		elif p == "inventory" and event.is_action("craft"):
			hud.open_craft()
		elif p == "craft" and (event.is_action("craft") or event.is_action("pause")):
			hud.close_panel()
		elif p == "craft" and event.is_action("inventory"):
			hud.open_inventory()
		elif p == "inventory" and event.is_action("interact") and not hud.inv_ui.cont.is_empty():
			hud.inv_ui.take_all()
		elif p == "map" and event.is_action("map"):
			hud.close_panel()
		elif p == "loot" and event.is_action("interact"):
			hud.loot_all()
		elif p == "trade" and event.is_action("interact"):
			hud.close_panel()
		elif p == "saves" and event.is_action("pause"):
			hud.saves_close()
		elif event.is_action("pause"):
			hud.close_panel()
		return
	if event.is_action("quickload"):
		continue_game()
		return
	if not player.alive:
		return
	if event.is_action("quicksave"):
		save_game(true)
	elif event.is_action("pause"):
		hud.open_panel("pause")
	elif event.is_action("interact"):
		interact()
	elif event.is_action("reload"):
		if player.ghost != null:
			player.place_rot += PI / 2.0
		else:
			player.reload()
	elif event.is_action("flashlight"):
		player.flash_on = not player.flash_on
		sfx.play("click")
	elif event.is_action("heal"):
		player.quick_heal()
	elif event.is_action("eat"):
		player.quick_eat()
	elif event.is_action("drink"):
		player.quick_drink()
	elif event.is_action("inventory"):
		hud.open_inventory()
	elif event.is_action("craft"):
		hud.open_craft()
	elif event.is_action("map"):
		hud.open_map()
	else:
		for i in range(1, 7):
			if event.is_action("weapon_%d" % i):
				player.select_slot(i - 1)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and running and hud.panel == "" and not autotest:
		hud.open_panel("pause")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and not autotest:
		save_game(false)

# ---------------- сохранения ----------------
## Сохраняет партию. Мёртвого игрока не сохраняем — иначе загрузка вернёт на экран смерти.
func save_game(show_msg: bool) -> bool:
	if not running or player == null or not player.alive:
		return false
	if save_slot == "":
		save_slot = SaveGame.new_slot_id()
	if save_name == "":
		save_name = "Остров %d" % seed_v
	var ok := SaveGame.write_slot(save_slot, SaveGame.collect(self))
	last_save_t = elapsed
	if show_msg:
		hud.message("Игра сохранена" if ok else "Не удалось сохранить игру", "info" if ok else "warn")
	elif ok:
		save_msg_t = 2.5
	print("Сохранение: %s (день %d, %.1f ч)" % ["ok" if ok else "ОШИБКА", day, hour])
	return ok

## Автосохранение только когда рядом нет врагов — чтобы не загрузиться посреди драки
func _safe_to_save() -> bool:
	if not player.alive or player.hp < 25.0:
		return false
	for a in actors:
		if not is_instance_valid(a) or not a.alive or a.removed:
			continue
		if a.faction == "zombie" and a.state != "rising" and a.dist_to(player.position) < 30.0:
			return false
		if a.faction == "bandit" and a.target == player and a.alert_t > 0.0:
			return false
	return true

## Новое сохранение рядом со старыми; дальше автосохранение пишет уже в него
func save_as_new(name: String) -> bool:
	if not running or player == null or not player.alive:
		return false
	var nm := name.strip_edges()
	save_slot = SaveGame.new_slot_id()
	save_name = nm if nm != "" else "Остров %d · день %d" % [seed_v, day]
	return save_game(true)

## Перезаписать выбранное сохранение текущей партией (партия продолжает писать в него)
func save_over(slot: String) -> bool:
	if not running or player == null or not player.alive:
		return false
	var meta := SaveGame.read_slot(slot)
	save_slot = slot
	if not meta.is_empty():
		save_name = String(meta.get("name", save_name))
	return save_game(true)

func load_slot(slot: String) -> void:
	if _menu_loading:
		return
	var data := SaveGame.read_slot(slot)
	if data.is_empty():
		hud.message("Сохранение не читается", "warn")
		return
	_menu_loading = true
	hud.loading_lbl.text = "Загрузка сохранения..."
	await get_tree().process_frame
	await get_tree().process_frame
	_init_game(int(data["seed"]), data)
	save_slot = slot
	save_name = String(data.get("name", "Остров %d" % int(data["seed"])))
	_menu_loading = false
	hud.loading_lbl.text = ""

func quit_game() -> void:
	save_game(false)
	get_tree().quit()

## «Продолжить» / F9 / «Загрузить» после смерти: последнее сохранение текущей партии, иначе самое свежее
func continue_game() -> void:
	if _menu_loading:
		return
	var slot := save_slot if SaveGame.slot_exists(save_slot) else SaveGame.latest_slot()
	if slot == "":
		hud.message("Сохранений нет", "warn")
		return
	load_slot(slot)

# ---------------- запуск ----------------
func start_game() -> void:
	if _menu_loading:
		return
	_menu_loading = true
	hud.loading_lbl.text = "Генерация острова..."
	await get_tree().process_frame
	await get_tree().process_frame
	var s := hud.menu_seed.text.strip_edges()
	var sd := 0
	if s.is_valid_int():
		sd = s.to_int()
	else:
		for ch in s.to_utf8_buffer():
			sd = (sd * 31 + ch) % 2147483647
	_init_game(sd)
	# новая партия — новое сохранение, старые остаются
	save_slot = SaveGame.new_slot_id()
	save_name = "Остров %s" % (s if s != "" else str(sd))
	_menu_loading = false
	hud.loading_lbl.text = ""

func _clear_game() -> void:
	running = false
	if game3d:
		game3d.queue_free()
	game3d = null
	actors.clear()
	gangs.clear()
	fire_lights.clear()
	player = null

func back_to_menu() -> void:
	save_game(false)
	_clear_game()
	hud.hud_root.visible = false
	hud.open_panel("menu")

func restart_random() -> void:
	_clear_game()
	hud.hud_root.visible = false
	hud.menu_seed.text = str(randi() % 99999)
	hud.close_panel(true)
	hud.open_panel("menu")
	start_game()

func _init_game(sd: int, save: Dictionary = {}) -> void:
	var loading := not save.is_empty()
	var t0 := Time.get_ticks_msec()
	print("Старт генерации, сид %d" % sd)
	_clear_game()
	deploys.clear()
	seed_v = sd
	_apply_quality()
	game3d = Node3D.new()
	game3d.name = "Game3D"
	add_child(game3d)
	sky = DayNight.new(game3d, settings["quality"])
	print("Небо: %d мс" % (Time.get_ticks_msec() - t0))
	world = World.new(game3d, sd)
	print("Мир: %d мс" % (Time.get_ticks_msec() - t0))
	hud.map_tex = ImageTexture.create_from_image(world.map_image)
	fx = Fx.new()
	game3d.add_child(fx)
	actors_root = Node3D.new()
	actors_root.name = "Actors"
	game3d.add_child(actors_root)
	player = Player.new()
	game3d.add_child(player)
	player.setup(self)
	print("Игрок: %d мс" % (Time.get_ticks_msec() - t0))
	stats = {"zombies": 0, "bandits": 0, "rescued": 0}
	hour = 8.0
	day = 1
	elapsed = 0.0
	was_night = false
	zombie_timer = 0.0
	gang_timer = 30.0
	vill_timer = 0.0
	guard_timer = 0.0
	cage_used = [false, false, false, false]

	var wreck: Dictionary = world.monuments_of("wreck")[0]
	var sp: Vector3 = wreck.get("spawn", Vector3(wreck["x"], 2, wreck["z"]))
	player.position = Vector3(sp.x, world.h(sp.x, sp.z) + 0.3, sp.z)
	player.yaw = atan2(-(float(wreck["x"]) - sp.x), -(float(wreck["z"]) - sp.z))
	if not loading:
		player.give("rock", 1, true)
		player.give("bandage", 1, true)
		player.give("water", 1, true)
		player.sel = 0
		player.changed()

	for v in world.monuments_of("village"):
		for t in v["traders"]:
			var tr := Trader.new()
			tr.setup_trader(self, t)
			actors.append(tr)
		for i in (0 if loading else 5):
			var hp_list: Array = v["homePoints"]
			var vl := Villager.new()
			vl.setup_villager(self, v, hp_list[i % hp_list.size()])
			actors.append(vl)
	var bases := world.monuments_of("bandit_base")
	base_mon = bases[0] if not bases.is_empty() else {}
	if not base_mon.is_empty() and not loading:
		for gp in base_mon["guards"]:
			var b := Bandit.new()
			b.setup_bandit(self, gp, null, gp)
			actors.append(b)
		var vill := world.monuments_of("village")
		if not vill.is_empty():
			for i in 2:
				var vl := Villager.new()
				vl.setup_villager(self, vill[0], base_mon["cage"][i])
				vl.state = "caged"
				vl.cage_pos = base_mon["cage"][i]
				vl.cage_slot = i
				cage_used[i] = true
				actors.append(vl)
		spawn_gang()
	if loading:
		SaveGame.apply(self, save)
	last_save_t = elapsed

	for i in 3:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.6, 0.25)
		l.omni_range = 22.0
		l.omni_attenuation = 1.4
		l.light_energy = 0.0
		l.shadow_enabled = false
		game3d.add_child(l)
		fire_lights.append(l)

	hud.hud_root.visible = true
	hud.close_panel(true)
	hud.update_hotbar()
	running = true
	sky.update(hour)
	sfx.start_ambient()
	if not autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("Остров сгенерирован за %d мс (сид %d). Монументов: %d, растительность: %s" % [Time.get_ticks_msec() - t0, sd, world.monuments.size(), str(world.veg_counts)])
	if loading:
		hud.message("Игра загружена: день %d, %02d:%02d" % [day, int(hour), int(fmod(hour, 1.0) * 60.0)], "good")
		return
	hud.message("Вы очнулись на берегу после кораблекрушения...", "info")
	hud.message("Обыщите обломки корабля — там может быть что-то полезное.", "info")
	hud.message("Найдите деревню жителей (⌂ на карте, клавиша M), чтобы торговать.", "info")
	hud.message("Игра сохраняется автоматически каждые 2 минуты и на рассвете. F5 — сохранить, F9 — загрузить.", "info")
	if autotest or shots_dir != "":
		_run_autotest()

func is_night() -> bool:
	return hour >= DayNight.NIGHT_START or hour < DayNight.NIGHT_END

# ---------------- бой ----------------
func find_target(me: Object, factions: Array, rng: float) -> Object:
	var best: Object = null
	var bd := rng
	var mp: Vector3 = me.position
	if factions.has("player") and player.alive:
		var d := Vector2(player.position.x - mp.x, player.position.z - mp.z).length()
		if d < bd:
			bd = d
			best = player
	for a in actors:
		if a == me or not is_instance_valid(a) or not a.alive or a.removed or not factions.has(a.faction):
			continue
		if a.faction == "zombie" and a.state == "rising":
			continue
		if a.faction == "villager" and a.state == "caged":
			continue
		var d := Vector2(a.position.x - mp.x, a.position.z - mp.z).length()
		if d < bd:
			bd = d
			best = a
	return best

func damage_actor(t: Object, amount: float, source: Object, dir: Vector3) -> void:
	if t == player:
		var d := Vector3.ZERO
		if source != null and is_instance_valid(source):
			d = (source.position - player.position).normalized()
		player.damage(amount, d)
	elif is_instance_valid(t) and t.has_method("take_damage"):
		t.take_damage(amount, source, dir)

func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.exclude = [player.get_rid()]
	return game3d.get_world_3d().direct_space_state.intersect_ray(q)

func line_of_sight(a: Vector3, b: Vector3) -> bool:
	return _ray(a, b, 1).is_empty()

func player_shoot(def: Dictionary, id: String) -> void:
	var o := player.eye_pos()
	var fwd := player.forward()
	var muzzle := player.muzzle_world()
	fx.flash(muzzle)
	sfx.play(id)
	var spread: float = def["spread"] * (2.2 if player.speed_now > 5.0 else (1.4 if player.speed_now > 0.0 else 1.0)) * (0.6 if player.crouching else 1.0)
	var any_hit := false
	var head := false
	var warned := false
	for i in int(def["pellets"]):
		var d := (fwd + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var r := _ray(o, o + d * float(def["range"]), 1 | 2)
		var point: Vector3 = r["position"] if not r.is_empty() else o + d * float(def["range"])
		if i < 3:
			fx.tracer(muzzle, point)
		if r.is_empty():
			continue
		var col = r["collider"]
		if col is Actor:
			var a: Actor = col
			var is_head := point.y - a.position.y > 1.52
			var dmg: float = def["damage"] * (2.0 if is_head else 1.0)
			if id == "shotgun":
				dmg *= maxf(0.3, 1.0 - o.distance_to(point) / float(def["range"]))
			if a.faction == "villager" or a.faction == "trader":
				if not warned:
					hud.message("Житель: «Эй! Не стреляй в своих!»", "warn")
					warned = true
				continue
			damage_actor(a, dmg, player, d)
			any_hit = true
			head = head or is_head
		else:
			fx.impact(point)
	if any_hit:
		hud.hit_marker(head)
		sfx.play("hit")
	for gg in gangs:
		var L = gg.leader()
		if L != null and L.dist_to(player.position) < 70.0:
			gg.alert(player)
	if not base_mon.is_empty() and Vector2(base_mon["x"] - player.position.x, base_mon["z"] - player.position.z).length() < 80.0:
		alert_guards(player)

func player_melee(def: Dictionary) -> void:
	var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var best: Actor = null
	var bd: float = def["range"] + 0.4
	for a in actors:
		if not is_instance_valid(a) or not a.alive or a.removed or a.faction == "trader" or a.faction == "villager":
			continue
		var dx: float = a.position.x - player.position.x
		var dz: float = a.position.z - player.position.z
		var d := sqrt(dx * dx + dz * dz)
		if d > bd or absf(a.position.y - player.position.y) > 2.0:
			continue
		if (dx * fwd.x + dz * fwd.z) / maxf(d, 0.001) < 0.55:
			continue
		best = a
		bd = d
	if best:
		damage_actor(best, def["damage"] * randf_range(0.9, 1.1), player, fwd)
		player.vm.hit_kick(1.0)
		sfx.play("hit")
		hud.hit_marker(false)
		return
	_try_gather(def)

## Добыча: удар по дереву или рудной глыбе
func _try_gather(def: Dictionary) -> void:
	var o := player.eye_pos()
	var r := _ray(o, o + player.forward() * (float(def["range"]) + 0.6), 1)
	if r.is_empty():
		return
	var point: Vector3 = r["position"]
	var e: Dictionary = {}
	var col = r["collider"]
	if col is Node and (col as Node).has_meta("harvest"):
		e = (col as Node).get_meta("harvest")
	else:
		e = world.harvest_near(point, 0.7)
	var is_tree: bool = not e.is_empty() and e["kind"] == "tree"
	if e.is_empty():
		fx.impact(point)
	elif is_tree:
		fx.impact(point, Color(0.62, 0.45, 0.25), 10)
	else:
		fx.impact(point, Color(0.9, 0.78, 0.3) if e["ore"] == "sulfur" else (Color(0.7, 0.5, 0.35) if e["ore"] == "metal" else Color(0.62, 0.6, 0.57)), 10)
	player.vm.hit_kick(0.6 if e.is_empty() else 0.9)
	if e.is_empty():
		sfx.play("hit", 0.4)
		return
	var gather: Dictionary = def.get("gather", {})
	sfx.play("chop" if is_tree else "mine")
	if int(gather.get("wood" if is_tree else "ore", 0)) <= 0:
		hud.message("Нужен инструмент: булыжник, %s" % ("топор" if is_tree else "кирка"), "warn")
		return
	var got := world.hit_harvest(e, gather, player.position)
	for id in got:
		player.give(id, int(got[id]), true)
		hud.pickup(id, int(got[id]))
	if int(e["left"]) <= 0:
		hud.message("Дерево срублено — вырастет снова минут через 10" if is_tree else "Глыба разбита — появится снова минут через 7", "info")
		if is_tree:
			sfx.play("timber", 0.8)

## Звуки и пыль от ресурсов: упавшее дерево, разбитая глыба
func _world_events() -> void:
	for ev in world.events:
		var p: Vector3 = ev["pos"]
		var d := p.distance_to(player.position)
		match String(ev["t"]):
			"thud":
				var b: Vector3 = ev["base"]
				for k in 4:
					fx.dirt(b.lerp(p, k / 3.0), 4)
				sfx.at("thud", d, 0.05)
			"rubble":
				fx.impact(p + Vector3(0, 0.6, 0), Color(0.6, 0.58, 0.55), 24)
				fx.dirt(p, 8)
				sfx.at("thud", d, 0.05, 0.6)
	world.events.clear()

## Подобрать мелкий ресурс с земли (камни, хворост, руда, грибы, кокосы)
func take_collect(it: Dictionary) -> void:
	var am: Array = it["amount"]
	var n := randi_range(int(am[0]), int(am[1]))
	player.give(it["item"], n, true)
	hud.pickup(it["item"], n)
	sfx.play("pickup")
	it["timer"] = float(it["respawn"]) * randf_range(0.8, 1.2)
	world.set_plant(it, false)

func alert_guards(t: Object) -> void:
	for a in actors:
		if a is Bandit and a.gang == null and a.alive:
			a.target = t
			a.alert_t = 20.0

func on_kill(actor, src: Object) -> void:
	var by_player := src == player
	if actor.faction == "zombie":
		if by_player:
			stats["zombies"] += 1
		var loot := Items.roll_loot("zombie")
		if not loot.is_empty() and not actor.burning:
			drop_bag(actor.position, loot, "Останки зомби")
	elif actor.faction == "bandit":
		if by_player:
			stats["bandits"] += 1
			hud.message("Бандит убит", "good")
		drop_bag(actor.position, Items.roll_loot("bandit"), "Сумка бандита")
	elif actor.faction == "villager":
		hud.message("Житель %s погиб" % actor.display_name, "warn")
		if actor.cage_slot >= 0:
			cage_used[actor.cage_slot] = false

func drop_bag(pos: Vector3, items_in: Variant, nm: String) -> void:
	var items: Array = Inv.from_dict(items_in, 6) if items_in is Dictionary else items_in
	if Inv.is_empty(items):
		return
	var node := Models.crate("bag")
	var y := world.h(pos.x, pos.z)
	var hit := _ray(pos + Vector3(0, 1.5, 0), pos + Vector3(0, -3, 0), 1)
	if not hit.is_empty():
		y = hit["position"].y
	node.position = Vector3(pos.x, y, pos.z)
	game3d.add_child(node)
	world.interactables.append({"type": "container", "kind": "bag", "name": nm, "node": node, "pos": node.position + Vector3(0, 0.3, 0), "items": items, "respawn": 0.0, "remove_on_empty": true, "life": 300.0, "empty": false, "timer": 0.0})

func on_container_changed(cont: Dictionary) -> void:
	if cont.get("type", "") != "container":
		return
	if not Inv.is_empty(cont["items"]):
		# сундук начали обыскивать — запускаем таймер обновления лута
		if float(cont.get("respawn", 0.0)) > 0.0 and not cont["empty"] and not cont.get("looted", false):
			cont["looted"] = true
			cont["timer"] = cont["respawn"]
		return
	if not cont.get("looted", false):
		cont["timer"] = cont.get("respawn", 0.0)
	cont["empty"] = true
	if cont.get("remove_on_empty", false):
		remove_interactable(cont)

func remove_interactable(it: Dictionary) -> void:
	if it.has("node") and is_instance_valid(it["node"]) and it["type"] != "bush":
		it["node"].queue_free()
	world.interactables.erase(it)

func on_player_death() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.close_panel(true)
	var me := player
	await get_tree().create_timer(1.2).timeout
	# за это время могли загрузить сохранение (F9) — тогда экран смерти не нужен
	if player == null or player != me or player.alive:
		return
	hud.death_stats.text = "Вы продержались %d дн. и %d ч.\nЗомби убито: %d · Бандитов: %d · Спасено жителей: %d" % [day - 1, int(hour), stats["zombies"], stats["bandits"], stats["rescued"]]
	hud.open_panel("death")

# ---------------- взаимодействие ----------------
func find_interact():
	var eye := player.eye_pos()
	var fwd := player.forward()
	var best = null
	var bs := -INF
	for it in world.interactables:
		var p: Vector3 = it["pos"]
		if absf(p.x - eye.x) > 4.0 or absf(p.z - eye.z) > 4.0:
			continue
		if (it["type"] == "bush" or it["type"] == "plant" or it["type"] == "collect") and not it["has"]:
			continue
		var s := _score(p, eye, fwd, 2.6)
		if s > bs:
			bs = s
			best = it
	for a in actors:
		if is_instance_valid(a) and a.alive and not a.removed and a.is_interactable() and a.dist_to(eye) < 4.0:
			var s := _score(a.chest_pos(), eye, fwd, 3.0)
			if s > bs:
				bs = s
				best = a
	return best

func _score(p: Vector3, eye: Vector3, fwd: Vector3, max_d: float) -> float:
	var d := p.distance_to(eye)
	if d > max_d:
		return -INF
	var dot := (p - eye).normalized().dot(fwd)
	if dot < 0.75 and d > 1.3:
		return -INF
	return dot * 2.0 - d * 0.4

func prompt_for(it) -> String:
	if it == null:
		return ""
	if it is Trader:
		return "[E] Торговать: %s" % it.display_name
	if it is Villager:
		return "[E] Освободить пленника (%s)" % it.display_name
	match String(it["type"]):
		"container":
			if it["empty"] or Inv.is_empty(it["items"]):
				return "%s — пусто" % it["name"]
			return "[E] Обыскать: %s" % it["name"]
		"plant":
			return "[E] Собрать: %s" % it["name"]
		"collect":
			return "[E] Подобрать: %s" % it["name"]
		"deploy":
			match String(it["kind"]):
				"box":
					return "[E] Открыть: %s" % it["name"]
				"furnace":
					return "[E] Печь%s" % (" — горит" if it.get("lit", false) else "")
				_:
					return "[E] %s — крафт" % it["name"]
		"pickup":
			return "[E] Подобрать: %s" % it["name"]
		"bush":
			return "[E] Собрать ягоды"
	return ""

func interact() -> void:
	var it = find_interact()
	if it == null:
		return
	if it is Trader:
		hud.open_trade(it)
		return
	if it is Villager:
		it.free_captive()
		stats["rescued"] += 1
		var reward := randi_range(12, 29)
		player.give("scrap", reward)
		sfx.play("coin")
		var bonus: String = ["bandage", "canned", "water", "ammo_pistol"][randi() % 4]
		player.give(bonus, 6 if bonus == "ammo_pistol" else 1)
		hud.message("%s: «Спасибо, что освободил! Возьми это.» (+%d ⚙, %s)" % [it.display_name, reward, Items.item_name(bonus)], "good")
		return
	match String(it["type"]):
		"container":
			if it["empty"] or Inv.is_empty(it["items"]):
				if float(it.get("respawn", 0.0)) > 0.0:
					hud.message("Пусто. Новый лут появится примерно через %d мин." % maxi(1, ceili(float(it["timer"]) / 60.0)), "info")
				else:
					hud.message("Пусто.", "info")
				return
			hud.open_loot(it)
		"plant":
			var n := randi_range(8, 12)
			player.give(it["item"], n, true)
			hud.pickup(it["item"], n)
			sfx.play("pickup")
			it["timer"] = 300.0
			world.set_plant(it, false)
		"collect":
			take_collect(it)
		"deploy":
			if String(it["kind"]).begins_with("workbench"):
				hud.open_craft(it)
			else:
				hud.open_loot(it)
		"pickup":
			player.give(it["item"], it["count"])
			sfx.play("pickup")
			hud.message("+%d %s" % [it["count"], Items.item_name(it["item"])], "good")
			remove_interactable(it)
		"bush":
			var n := randi_range(2, 4)
			player.give("berries", n)
			sfx.play("pickup")
			hud.message("+%d Ягоды" % n, "good")
			it["has"] = false
			it["timer"] = 300.0
			world.set_berries(it, false)

# ---------------- постройки ----------------
func deploy_space_free(pos: Vector3, kind: String) -> bool:
	var r: float = (Deploy.SIZES[kind] as Vector3).x * 0.5 + 0.4
	for d in deploys:
		if (d["base"] as Vector3).distance_to(pos) < r + 0.6:
			return false
	if Vector2(pos.x - player.position.x, pos.z - player.position.z).length() < r * 0.8:
		return false
	for a in actors:
		if is_instance_valid(a) and a.alive and Vector2(a.position.x - pos.x, a.position.z - pos.z).length() < r:
			return false
	return true

func place_deploy(kind: String, pos: Vector3, rot: float) -> bool:
	if not deploy_space_free(pos, kind):
		return false
	var d := Deploy.spawn(self, kind, pos, rot)
	deploys.append(d)
	world.interactables.append(d)
	sfx.play("place")
	hud.message("Установлено: %s" % d["name"], "good")
	return true

func pickup_deploy(d: Dictionary) -> void:
	if d.has("items") and not Inv.is_empty(d["items"]):
		hud.message("Сначала освободите %s" % String(d["name"]).to_lower(), "warn")
		return
	if d.get("lit", false):
		Deploy.set_lit(self, d, false)
	deploys.erase(d)
	world.interactables.erase(d)
	(d["node"] as Node).queue_free()
	player.give(String(d["kind"]), 1, true)
	hud.pickup(String(d["kind"]), 1)

## Уровень ближайшего верстака (0 — рядом нет)
func workbench_level() -> int:
	var lvl := 0
	if player == null:
		return 0
	for d in deploys:
		if (d["base"] as Vector3).distance_to(player.position) < 4.5:
			lvl = maxi(lvl, Deploy.wb_level(d["kind"]))
	return lvl

func _tick_crafting(dt: float) -> void:
	for d in deploys:
		if d["kind"] == "furnace" and Deploy.tick_furnace(self, d, dt):
			hud.container_changed(d)
	if player.alive:
		var done := Crafting.tick(player, dt)
		if done != "":
			sfx.play("craft")
			hud.pickup(done, int(Crafting.RECIPES[done]["out"]))
			hud.craft_changed()

# ---------------- директор ----------------
func spawn_gang() -> void:
	if base_mon.is_empty():
		return
	var g := Gang.new(self, base_mon, randi_range(3, 7))
	gangs.append(g)

func spawn_zombie() -> bool:
	for t in 12:
		var a := randf() * TAU
		var d := randf_range(22.0, 60.0)
		var x := player.position.x + cos(a) * d
		var z := player.position.z + sin(a) * d
		var hh := world.h(x, z)
		if hh < 0.8:
			continue
		if not world.near_monument(x, z, -4.0).is_empty() and world.near_monument(x, z, -4.0)["type"] != "ruins":
			continue
		if not base_mon.is_empty() and Vector2(x - base_mon["x"], z - base_mon["z"]).length() < 24.0:
			continue
		var zb := Zombie.new()
		zb.setup_zombie(self, Vector3(x, hh, z), day)
		actors.append(zb)
		return true
	return false

func director(dt: float) -> void:
	var night := is_night()
	if night and not was_night:
		hud.message("Наступила ночь %d. Из земли лезут мертвецы!" % day, "warn")
		sfx.play("groan", 0.6)
	if not night and was_night:
		hud.message("Рассвет! Мертвецы сгорают на солнце.", "good")
	was_night = night
	var zcount := 0
	for a in actors:
		if a.faction == "zombie" and a.alive:
			zcount += 1
			if a.dist_to(player.position) > 150.0:
				a.remove()
	if night:
		var mx := mini(30, 7 + day * 3)
		zombie_timer -= dt
		if zombie_timer <= 0.0 and zcount < mx and player.alive:
			zombie_timer = maxf(1.5, 5.0 - day * 0.4) * randf_range(0.6, 1.4)
			spawn_zombie()
	gangs = gangs.filter(func(g): return g.is_alive())
	if gangs.size() < 2:
		gang_timer -= dt
		if gang_timer <= 0.0:
			spawn_gang()
			gang_timer = randf_range(200.0, 320.0)
	for g in gangs:
		g.update(dt)
	if not base_mon.is_empty():
		var guards := 0
		for a in actors:
			if a is Bandit and a.gang == null and a.alive:
				guards += 1
		if guards < 4:
			guard_timer -= dt
			if guard_timer <= 0.0 and Vector2(player.position.x - base_mon["x"], player.position.z - base_mon["z"]).length() > 90.0:
				var gl: Array = base_mon["guards"]
				var gp: Vector3 = gl[randi() % gl.size()]
				var b := Bandit.new()
				b.setup_bandit(self, gp, null, gp)
				actors.append(b)
				guard_timer = 120.0
	vill_timer -= dt
	if vill_timer <= 0.0:
		vill_timer = 90.0
		for v in world.monuments_of("village"):
			var n := 0
			for a in actors:
				if a is Villager and a.village == v and a.alive and a.state != "caged" and a.state != "captive":
					n += 1
			if n < 5 and Vector2(player.position.x - v["x"], player.position.z - v["z"]).length() > 60.0:
				var vl := Villager.new()
				vl.setup_villager(self, v, v["homePoints"][0])
				actors.append(vl)
	for it in world.interactables.duplicate():
		if it.has("life"):
			it["life"] -= dt
			if it["life"] <= 0.0:
				remove_interactable(it)
	actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)

func update_fires() -> void:
	var pp := player.position
	var near := []
	for f in world.fires:
		near.append([f, f.distance_to(pp)])
	near.sort_custom(func(a, b): return a[1] < b[1])
	var night_k := 1.0 - sky.daylight * 0.8
	for i in fire_lights.size():
		var l: OmniLight3D = fire_lights[i]
		if i < near.size() and near[i][1] < 90.0:
			l.position = near[i][0] + Vector3(0, 1.0, 0)
			l.light_energy = randf_range(2.6, 3.4) * night_k
		else:
			l.light_energy = 0.0
	for n in near:
		if n[1] < 80.0:
			fx.campfire(n[0])

# ---------------- цикл ----------------
func _physics_process(dt: float) -> void:
	if not running or autotest:
		return
	var active: bool = LIVE_PANELS.has(hud.panel)
	if active:
		update(dt, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and hud.panel == "")

func update(dt: float, input_active: bool) -> void:
	elapsed += dt
	var rate := 9.3 / 240.0 if is_night() else 14.7 / 430.0
	var prev := hour
	hour += dt * rate
	if hour >= 24.0:
		hour -= 24.0
	if hour >= 6.0 and prev < 6.0:
		day += 1
		if player.alive and not autotest:
			save_game(false)
	if elapsed - last_save_t > 120.0 and not autotest:
		if _safe_to_save():
			save_game(false)
		else:
			last_save_t = elapsed - 100.0   # попробуем ещё раз через 20 с
	if save_msg_t > 0.0:
		save_msg_t -= dt
	player.tick(dt, input_active)
	_tick_crafting(dt)
	sky.update(hour)
	world.player_pos = player.position
	world.update(dt, elapsed, sky.daylight)
	_world_events()
	world.water_mat.set_shader_parameter("sky_color", sky.horizon)
	world.water_mat.set_shader_parameter("light_k", lerpf(0.25, 1.0, sky.daylight))
	director(dt)
	var pp := player.position
	# расталкивание NPC
	var n := actors.size()
	for i in n:
		var a: Actor = actors[i]
		if not a.alive:
			continue
		for j in range(i + 1, n):
			var b: Actor = actors[j]
			if not b.alive:
				continue
			var dx := b.position.x - a.position.x
			var dz := b.position.z - a.position.z
			var d2 := dx * dx + dz * dz
			if d2 < 0.56 and d2 > 0.000001:
				var d := sqrt(d2)
				var push := (0.75 - d) * 4.0
				a.sep -= Vector3(dx / d, 0, dz / d) * push
				b.sep += Vector3(dx / d, 0, dz / d) * push
		if player.alive:
			var dx := pp.x - a.position.x
			var dz := pp.z - a.position.z
			var d2 := dx * dx + dz * dz
			if d2 < 0.55 and d2 > 0.000001:
				var d := sqrt(d2)
				a.sep -= Vector3(dx / d, 0, dz / d) * (0.74 - d) * 8.0
	var frame := Engine.get_physics_frames()
	for i in actors.size():
		var a: Actor = actors[i]
		if not is_instance_valid(a) or a.removed:
			continue
		var d := a.dist_to(pp)
		var far := d > 160.0
		a.visible = not far
		if far:
			if (frame + a.id) % 4 != 0:
				continue
			a.tick(dt * 4.0, 4.0)
		else:
			a.tick(dt, 1.0)
	update_fires()
	if hud.panel == "inventory" and not hud.inv_ui.cont.is_empty():
		var cp: Vector3 = hud.inv_ui.cont["pos"]
		if cp.distance_to(pp) > 4.5 or not world.interactables.has(hud.inv_ui.cont):
			hud.close_panel()
	if hud.panel == "":
		hud.set_prompt(prompt_for(find_interact()))
	hud.update_hud(dt)
	sfx.set_sea(maxf(0.0, 1.0 - maxf(0.0, world.h(pp.x, pp.z)) / 10.0))

# ---------------- автотест (CI) ----------------
func _log(msg: String) -> void:
	print("[autotest] " + msg)

func _shot(name: String) -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shots_dir)
	img.save_jpg(shots_dir.path_join(name + "_full.jpg"), 0.85)
	img.resize(640, 360, Image.INTERPOLATE_LANCZOS)
	img.save_jpg(shots_dir.path_join(name + ".jpg"), 0.7)
	_log("скриншот " + name)

## Скриншот правой нижней части экрана крупнее — для проверки рук и предметов
func _shot_vm(name: String) -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	var crop := img.get_region(Rect2i(int(w * 0.3), int(h * 0.3), int(w * 0.7), int(h * 0.7)))
	crop.resize(800, 450, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(shots_dir)
	crop.save_jpg(shots_dir.path_join(name + ".jpg"), 0.62)
	_log("скриншот " + name)

## Руки с разными предметами и в разных фазах анимации (фаза замораживается)
func _vm_shots() -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	player.alive = true
	player.hp = 100000.0
	hud.close_panel(true)
	hour = 12.0
	var wreck: Dictionary = world.monuments_of("wreck")[0]
	var base := Vector3(wreck["x"] + 30.0, 0, wreck["z"] + 30.0)
	player.position = Vector3(base.x, world.h(base.x, base.z) + 0.3, base.z)
	await _frames(3)
	_look_at(player.position + Vector3(0, 1.0, -40.0))
	var specs := [["club", "", 0.0], ["club", "swing", 0.3], ["stone_hatchet", "swing", 0.47], ["pickaxe", "", 0.0], ["machete", "swing", 0.6],
		["rock", "smash", 0.46], ["fists", "punch", 0.42], ["pistol", "", 0.0], ["shotgun", "", 0.0], ["rifle", "reload", 0.5], ["water", "", 0.0], ["medkit", "use", 0.5], ["furnace", "", 0.0]]
	var n := 11
	for sp in specs:
		var id: String = sp[0]
		if id != "fists" and player.count(id) == 0:
			player.give(id, 1, true)
		player.set_weapon(id)
		await _frames(2)
		player.vm.draw_t = 0.0
		var an: String = sp[1]
		if an == "reload":
			player.reloading = float(Items.WEAPONS[id]["reload"]) * (1.0 - float(sp[2]))
		elif an != "":
			player.vm.play(an, 1.0)
			player.vm.anim_t = float(sp[2])
			player.vm.anim_dur = 100000.0
		await _frames(4)
		await _shot_vm("%02d_vm_%s%s" % [n, id, ("_" + an) if an != "" else ""])
		player.vm.anim = ""
		player.reloading = 0.0
		n += 1
	player.hp = 100.0

## Скриншоты добычи: падающее дерево и мелочь на земле
## Скриншоты монументов с высоты под углом (+ деревня рыбаков со стороны моря и ночью)
func _mon_shot_at(m: Dictionary, local_eye: Vector3, local_target: Vector3, name: String) -> void:
	var rot := float(m["rot"])
	var base := Vector3(float(m["x"]), float(m.get("baseY", m.get("target", 2.0))), float(m["z"]))
	var e := base + local_eye.rotated(Vector3.UP, rot)
	var t := base + local_target.rotated(Vector3.UP, rot)
	e.y = maxf(e.y, world.h(e.x, e.z) + (1.7 if local_eye.y < 3.0 else 5.0))
	e.y = maxf(e.y, 0.8)
	player.velocity = Vector3.ZERO
	player.position = e - Vector3(0, 1.6, 0)
	await _frames(2)
	player.position += e - player.eye_pos()
	_look_at(t)
	await _frames(12)
	await _shot(name)

func _mon_shots() -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	player.alive = true
	player.hp = 100000.0
	hour = 12.5
	player.set_physics_process(false)
	if player.vm != null:
		player.vm.visible = false
	var n := 30
	var done := {}
	for m in world.monuments:
		var tp := String(m["type"])
		if tp == "loose":
			continue
		var key := tp + ("_fish" if m.get("fishing", false) else "")
		if done.has(key):
			continue
		done[key] = true
		var r := float(m["r"])
		if m.get("fishing", false):
			await _mon_shot_at(m, Vector3(-r * 1.1, r * 0.75, -r * 0.9), Vector3(0, 0, 6), "%d_mon_%s_land" % [n, key])
			n += 1
			await _mon_shot_at(m, Vector3(-22, 9, 78), Vector3(0, 0, 18), "%d_mon_%s_sea" % [n, key])
			n += 1
			await _mon_shot_at(m, Vector3(5.5, 1.7, 30), Vector3(1, 0, -4), "%d_mon_%s_pier" % [n, key])
			n += 1
			hour = 22.5
			await _frames(6)
			await _mon_shot_at(m, Vector3(-r * 0.9, r * 0.5, r * 0.9), Vector3(0, 0, 0), "%d_mon_%s_night" % [n, key])
			n += 1
			hour = 12.5
			await _frames(4)
			continue
		await _mon_shot_at(m, Vector3(r * 0.95, r * 0.75, r * 0.95), Vector3(0, 1.0, 0), "%d_mon_%s" % [n, key])
		n += 1
		await _mon_shot_at(m, Vector3(-r * 0.15, 2.4, r * 1.05), Vector3(0, 1.6, 0), "%d_mon_%s_close" % [n, key])
		n += 1
	player.set_physics_process(true)
	if player.vm != null:
		player.vm.visible = true
	var wr: Dictionary = world.monuments_of("wreck")[0]
	player.position = Vector3(wr["x"], world.h(wr["x"], wr["z"]) + 1.0, wr["z"])
	await _frames(3)
	_log("монументов: %d, фонарей: %d, деревня рыбаков у моря: %s" % [world.monuments.filter(func(mm): return mm["type"] != "loose").size(), world.lamps.size(), str(world.monuments.any(func(mm): return mm.get("fishing", false)))])

func _res_shots() -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	player.alive = true
	player.hp = 100000.0
	hour = 12.0
	player.set_weapon("hatchet" if player.count("hatchet") > 0 else "fists")
	# лиственное дерево подальше от монументов
	var tree: Dictionary = {}
	for e in world.harvest_all:
		if e["kind"] == "tree" and e["type"] == "tree" and not e.get("gone", false) and world.near_monument((e["pos"] as Vector3).x, (e["pos"] as Vector3).z, 20).is_empty():
			tree = e
			break
	if not tree.is_empty():
		var tp: Vector3 = tree["pos"]
		var cp := tp + Vector3(10.0, 0, 0.0)
		player.position = Vector3(cp.x, world.h(cp.x, cp.z) + 0.3, cp.z)
		await _frames(3)
		_look_at(tp + Vector3(0, 2.2, -1.5))
		await _frames(5)
		while int(tree["left"]) > 0:
			world.hit_harvest(tree, {"wood": 1000}, tp + Vector3(0, 0, 5.0))
		await get_tree().create_timer(0.75).timeout
		await _shot("24_tree_fall")
		await get_tree().create_timer(2.6).timeout
		await _shot("25_stump")
	# мелочь на земле: несколько штук рядом
	var col: Dictionary = {}
	for it in world.interactables:
		if it["type"] == "collect" and it["kind"] == "metal_ore" and it["has"]:
			col = it
			break
	if not col.is_empty():
		var c: Vector3 = col["pos"]
		var n := 0
		for k in ["stones", "wood", "mushroom", "sulfur_ore"]:
			n += 1
			var a := n * 1.2
			world.add_collect(k, c.x + cos(a) * 1.4, c.z + sin(a) * 1.4)
		var cp2 := c + Vector3(0, 0, 3.2)
		player.position = Vector3(cp2.x, world.h(cp2.x, cp2.z) + 0.3, cp2.z)
		await _frames(3)
		_look_at(c + Vector3(0, -0.2, 0))
		await _frames(10)
		await _shot("26_collectibles")
	player.hp = 100.0

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _look_at(target: Vector3) -> void:
	var e := player.eye_pos()
	var d := target - e
	player.yaw = atan2(-d.x, -d.z)
	player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	player.rotation.y = player.yaw
	player.camera.rotation.x = player.pitch

func _begin_autotest() -> void:
	if shots_dir != "":
		hud.open_panel("menu")
		await _frames(30)
		await _shot("00_menu")
	start_game()

func _watchdog() -> void:
	print("[autotest] WATCHDOG: сценарий не завершился за 300 с")
	get_tree().quit(3)


func _sim(seconds: float, step: float = 0.05) -> void:
	var steps := int(seconds / step)
	var done := 0
	var t0 := Time.get_ticks_usec()
	while done < steps:
		for k in mini(40, steps - done):
			update(step, false)
		done += 40
		if done % 400 == 0:
			_log("  шаг %d/%d, %.2f мс/шаг, NPC %d, час %.1f" % [done, steps, (Time.get_ticks_usec() - t0) / 1000.0 / done, actors.size(), hour])
		await get_tree().physics_frame

static func _actor_census(d: Dictionary) -> String:
	var counts := {}
	var vstates: Array = []
	for e in d["actors"]:
		counts[e["t"]] = int(counts.get(e["t"], 0)) + 1
		if e["t"] == "villager":
			vstates.append(String(e["state"]))
	vstates.sort()
	var members := 0
	for gd in d["gangs"]:
		members += (gd["members"] as Array).size()
	return "zombie=%d villager=%d guard=%d gangs=%d members=%d states=%s" % [int(counts.get("zombie", 0)), int(counts.get("villager", 0)), int(counts.get("guard", 0)), (d["gangs"] as Array).size(), members, ",".join(vstates)]

func _test_save_load() -> bool:
	_log("проверка сохранения... (игрок жив: %s, hp %.0f, running %s)" % [player.alive, player.hp, running])
	if not player.alive:
		player.alive = true
		hud.close_panel(true)
	# меняем мир, чтобы было что восстанавливать: сумка, сорванный куст, пустой сундук, новое оружие
	drop_bag(player.position + Vector3(2, 0, 0), {"scrap": 7, "bandage": 1}, "Тестовая сумка")
	var bpos := player.position + Vector3(-3, 0, 2)
	bpos.y = world.h(bpos.x, bpos.z)
	place_deploy("box", bpos, 0.0)
	if not deploys.is_empty():
		Inv.add(deploys.back()["items"], "wood", 321)
	for it in world.interactables:
		if it["type"] == "bush" and it["has"]:
			it["has"] = false
			it["timer"] = 300.0
			world.set_berries(it, false)
			break
	var n_res := 0
	for e in world.harvest_all:
		if n_res >= 2:
			break
		if not e.get("gone", false) and int(e["left"]) == int(e["max"]):
			if n_res == 0:
				while int(e["left"]) > 0:
					world.hit_harvest(e, {"wood": 1000, "ore": 1000})
			else:
				world.hit_harvest(e, {"wood": 5, "ore": 5})
			n_res += 1
	for it in world.interactables:
		if it["type"] == "collect" and it["has"]:
			take_collect(it)
			break
	player.give("rifle", 1, true)
	player.give("ammo_rifle", 12, true)
	player.set_weapon("rifle")
	player.hp = 77.0
	if not save_game(false):
		_log("не удалось записать файл")
		return false
	var data := SaveGame.read_slot(save_slot)
	if data.is_empty():
		_log("файл сохранения не читается")
		return false
	_log("сохранено: %s, %s" % [SaveGame.summary(data), _actor_census(data)])
	var t0 := Time.get_ticks_msec()
	_init_game(int(data["seed"]), data)
	# снимок сразу после загрузки: в режиме скриншотов игра идёт в реальном времени и таймеры успевают натикать
	var after := SaveGame.collect(self)
	_log("загрузка заняла %d мс" % (Time.get_ticks_msec() - t0))
	await _frames(3)
	var errs: Array = []
	if absf(float(after["hour"]) - float(data["hour"])) > 0.01 or after["day"] != data["day"]:
		errs.append("время %s/%s -> %s/%s" % [data["day"], data["hour"], after["day"], after["hour"]])
	var pa: Dictionary = data["player"]
	var pb: Dictionary = after["player"]
	if (pa["pos"] as Vector3).distance_to(pb["pos"]) > 0.05:
		errs.append("позиция игрока %s -> %s" % [pa["pos"], pb["pos"]])
	if str(data.get("deploys", [])) != str(after.get("deploys", [])):
		errs.append("постройки: %s -> %s" % [str(data.get("deploys", [])), str(after.get("deploys", []))])
	for k in ["main", "belt", "wear", "sel", "known", "queue", "hp"]:
		if str(pa[k]) != str(pb[k]):
			errs.append("игрок.%s: %s -> %s" % [k, str(pa[k]), str(pb[k])])
	if (data["present"] as Array).size() != (after["present"] as Array).size():
		errs.append("объекты мира: %d -> %d" % [(data["present"] as Array).size(), (after["present"] as Array).size()])
	if str(data["objs"]) != str(after["objs"]):
		errs.append("состояние сундуков/кустов отличается")
	if str(data.get("harvest", [])) != str(after.get("harvest", [])) or (data.get("harvest", []) as Array).size() < 2:
		errs.append("деревья/глыбы: %s -> %s" % [str(data.get("harvest", [])), str(after.get("harvest", []))])
	if (data["bags"] as Array).size() != (after["bags"] as Array).size():
		errs.append("сумки: %d -> %d" % [(data["bags"] as Array).size(), (after["bags"] as Array).size()])
	if str(data["cage_used"]) != str(after["cage_used"]):
		errs.append("клетка %s -> %s" % [str(data["cage_used"]), str(after["cage_used"])])
	if _actor_census(data) != _actor_census(after):
		errs.append("NPC: %s -> %s" % [_actor_census(data), _actor_census(after)])
	# несколько сохранений рядом и перенос старого единственного save.dat
	var slot_a := save_slot
	if not save_as_new("автотест Б"):
		errs.append("новое сохранение не записалось")
	var slot_b := save_slot
	var listed: Array = SaveGame.list_slots().map(func(m): return m["slot"])
	if slot_a == slot_b or not listed.has(slot_a) or not listed.has(slot_b):
		errs.append("слоты: %s / %s в %s" % [slot_a, slot_b, str(listed)])
	var legacy := SaveGame.collect(self)
	legacy["version"] = 2
	for k in ["name", "uid_sig", "harvest_sig", "saved_unix"]:
		legacy.erase(k)
	(legacy["player"] as Dictionary)["known"] = []
	var lf := FileAccess.open("user://save.dat", FileAccess.WRITE)
	lf.store_var(legacy, false)
	lf.close()
	var leg := ""
	for m in SaveGame.list_slots():
		if String(m["name"]) == "Старое сохранение":
			leg = String(m["slot"])
	if leg == "" or FileAccess.file_exists("user://save.dat"):
		errs.append("старое сохранение не перенесено")
	else:
		var ld := SaveGame.read_slot(leg)
		_init_game(int(ld["seed"]), ld)
		save_slot = leg
		await _frames(2)
		for rid in Crafting.WERE_FREE:
			if not player.known.has(rid):
				errs.append("старое сохранение: нет рецепта " + rid)
		var lpos: Vector3 = (ld["player"] as Dictionary)["pos"]
		if Vector2(player.position.x - lpos.x, player.position.z - lpos.z).length() > 0.1:
			errs.append("старое сохранение: позиция %s -> %s" % [lpos, player.position])
		_log("старое сохранение загружено: %s" % SaveGame.summary(ld))
		SaveGame.delete_slot(leg)
		if SaveGame.slot_exists(leg):
			errs.append("сохранение не удаляется")
		save_slot = slot_b
	_log("сохранений в списке: %d" % SaveGame.list_slots().size())
	for e in errs:
		_log("  РАСХОЖДЕНИЕ: " + str(e))
	_log("после загрузки: %s" % _actor_census(after))
	player.hp = 100000.0
	await _sim(20.0)
	player.hp = 100.0
	_log("сохранение/загрузка: %s" % ("OK" if errs.is_empty() else "ОШИБКИ (%d)" % errs.size()))
	return errs.is_empty()

## Проверка добычи до конца и восстановления: деревья, глыбы, мелочь на земле, лут в сундуках
func _test_resources() -> bool:
	var errs: Array = []
	var far := Vector3(1e6, 0, 1e6)
	var tree: Dictionary = {}
	var ore: Dictionary = {}
	for e in world.harvest_all:
		if e.get("gone", false) or int(e["left"]) < int(e["max"]):
			continue
		if tree.is_empty() and e["kind"] == "tree":
			tree = e
		if ore.is_empty() and e["kind"] == "ore":
			ore = e
	if tree.is_empty() or ore.is_empty():
		_log("ресурсы: нет дерева или глыбы для проверки")
		return false
	# дерево рубится до конца, падает, остаётся пень
	var wood := 0
	var hits := 0
	while int(tree["left"]) > 0 and hits < 200:
		var got := world.hit_harvest(tree, Items.WEAPONS["hatchet"]["gather"], player.position)
		wood += int(got.get("wood", 0))
		hits += 1
	if not tree.get("gone", false) or not world.depleted.has(tree) or not tree.has("stump"):
		errs.append("дерево не срублено до конца")
	if wood < int(tree["max"]):
		errs.append("за дерево мало древесины: %d из %d" % [wood, int(tree["max"])])
	world.player_pos = tree["pos"]
	world.update(2000.0, elapsed, 1.0)
	if not tree.get("gone", false):
		errs.append("дерево выросло на глазах у игрока")
	world.player_pos = far
	world.update(0.1, elapsed, 1.0)
	world.update(7.0, elapsed, 1.0)
	if tree.get("gone", true) or int(tree["left"]) != int(tree["max"]) or tree.has("stump"):
		errs.append("дерево не восстановилось")
	# глыба разбивается и появляется снова
	var stones := 0
	hits = 0
	while int(ore["left"]) > 0 and hits < 200:
		var got2 := world.hit_harvest(ore, Items.WEAPONS["pickaxe"]["gather"], player.position)
		stones += int(got2.get("stones", 0))
		hits += 1
	if not ore.get("gone", false) or (ore["node"] as Node3D).visible:
		errs.append("глыба не разбита до конца")
	world.player_pos = far
	world.update(2000.0, elapsed, 1.0)
	world.update(7.0, elapsed, 1.0)
	if ore.get("gone", true) or not (ore["node"] as Node3D).visible or absf((ore["mesh"] as Node3D).scale.x - float(ore["s"])) > 0.01:
		errs.append("глыба не восстановилась")
	# недобитый ресурс восстанавливается, если его не трогать
	world.hit_harvest(ore, Items.WEAPONS["pickaxe"]["gather"], player.position)
	if int(ore["left"]) >= int(ore["max"]):
		errs.append("удар по глыбе ничего не дал")
	world.update(World.REGEN_IDLE + 1.0, elapsed, 1.0)
	if int(ore["left"]) != int(ore["max"]):
		errs.append("недобитая глыба не восстановилась")
	# мелочь на земле
	var col: Dictionary = {}
	for it in world.interactables:
		if it["type"] == "collect" and it["kind"] == "stones" and it["has"]:
			col = it
			break
	if col.is_empty():
		errs.append("нет камней на земле")
	else:
		var st0 := player.count("stones")
		take_collect(col)
		if player.count("stones") <= st0 or col["has"]:
			errs.append("камни с земли не подбираются")
		world.player_pos = col["pos"]
		world.update(2000.0, elapsed, 1.0)
		if col["has"]:
			errs.append("камни появились на глазах у игрока")
		world.player_pos = far
		world.update(0.1, elapsed, 1.0)
		if not col["has"]:
			errs.append("камни на земле не появились снова")
	# сундук: начали обыскивать — через время лут обновляется
	var cont: Dictionary = {}
	for it in world.interactables:
		if it["type"] == "container" and float(it.get("respawn", 0.0)) > 0.0 and not it["empty"] and not it.get("looted", false) and not Inv.is_empty(it["items"]):
			cont = it
			break
	if cont.is_empty():
		errs.append("нет сундука для проверки")
	else:
		var dct := Inv.to_dict(cont["items"])
		Inv.remove(cont["items"], String(dct.keys()[0]), 1)
		on_container_changed(cont)
		if not cont.get("looted", false) and not cont["empty"]:
			errs.append("таймер сундука не запустился")
		world.player_pos = far
		world.update(float(cont["respawn"]) + 1.0, elapsed, 1.0)
		if cont.get("looted", false) or cont["empty"] or Inv.is_empty(cont["items"]):
			errs.append("лут в сундуке не обновился")
	world.player_pos = player.position
	_log("ресурсы: дерево (запас %d) → %d дерева, глыба → %d камня, мелочь на земле %s" % [int(tree["max"]), wood, stones, str(world.veg_counts.get("collect", {}))])
	for e in errs:
		_log("  ОШИБКА РЕСУРСОВ: " + str(e))
	_log("восстановление ресурсов: %s" % ("OK" if errs.is_empty() else "ОШИБКИ (%d)" % errs.size()))
	return errs.is_empty()

## Проверка добычи, крафта, построек и печи
func _test_crafting() -> bool:
	var errs: Array = []
	if not player.alive:
		player.alive = true
	player.hp = 100000.0
	# добыча: ближайшее дерево и глыба
	var tree: Dictionary = {}
	var ore: Dictionary = {}
	for e in world.harvest_all:
		if tree.is_empty() and e["kind"] == "tree":
			tree = e
		if ore.is_empty() and e["kind"] == "ore" and e["ore"] == "metal":
			ore = e
	var wood0 := player.count("wood")
	if not tree.is_empty():
		var got := world.hit_harvest(tree, Items.WEAPONS["stone_hatchet"]["gather"])
		for id in got:
			player.give(id, int(got[id]), true)
	if player.count("wood") <= wood0:
		errs.append("дерево не добывается")
	var ore0 := player.count("metal_ore")
	if not ore.is_empty():
		var got2 := world.hit_harvest(ore, Items.WEAPONS["pickaxe"]["gather"])
		for id in got2:
			player.give(id, int(got2[id]), true)
	if player.count("metal_ore") <= ore0:
		errs.append("руда не добывается")
	_log("ресурсы: деревьев %d, глыб %d, хлопка %d" % [world.harvest_all.filter(func(e): return e["kind"] == "tree").size(), int(world.veg_counts.get("ore", 0)), int(world.veg_counts.get("cotton", 0))])
	# крафт: ресурсы на всё
	for id in ["wood", "stones", "cloth", "metal_frag", "scrap"]:
		player.give(id, 1000, true)
	player.give("metal_ore", 40, true)
	var n0 := player.count("stone_hatchet")
	if not Crafting.enqueue(player, "stone_hatchet", 1, 0):
		errs.append("каменный топор не ставится в очередь")
	Crafting.enqueue(player, "bandage", 3, 0)
	Crafting.enqueue(player, "furnace", 1, 0)
	Crafting.enqueue(player, "workbench1", 1, 0)
	if Crafting.enqueue(player, "hatchet", 1, 0):
		errs.append("топор скрафтился без верстака")
	if Crafting.enqueue(player, "pistol", 1, 2):
		errs.append("пистолет скрафтился без чертежа")
	for i in 600:
		_tick_crafting(0.1)
		if player.queue.is_empty():
			break
	if player.count("stone_hatchet") != n0 + 1 or player.count("furnace") < 1 or player.count("workbench1") < 1:
		errs.append("очередь крафта не выдала предметы: %s" % str(Inv.to_dict(player.main)))
	# постройки: верстак и печь рядом с игроком
	var base := player.position
	var p1 := base + Vector3(3, 0, 0)
	var p2 := base + Vector3(-3, 0, -2)
	p1.y = world.h(p1.x, p1.z)
	p2.y = world.h(p2.x, p2.z)
	var ok1 := place_deploy("workbench1", p1, 0.0)
	var ok2 := place_deploy("furnace", p2, 0.0)
	player.take("workbench1", 1)
	player.take("furnace", 1)
	if not ok1 or not ok2:
		errs.append("не удалось поставить постройки")
	var wb := 0
	for d in deploys:
		wb = maxi(wb, Deploy.wb_level(d["kind"]))
	if wb < 1:
		errs.append("верстак не найден")
	# ветка изучений: топор закрыт чертежом, дробовик — только после пистолета и патронов
	if Crafting.enqueue(player, "hatchet", 1, wb):
		errs.append("топор скрафтился без чертежа")
	if Crafting.tech_unlock(player, 1, "shotgun", wb):
		errs.append("дробовик изучен в обход ветки")
	var sc0 := player.count("scrap")
	if not Crafting.tech_unlock(player, 1, "hatchet", wb) or player.count("scrap") != sc0 - 25:
		errs.append("ветка изучений: топор не открылся")
	if not Crafting.enqueue(player, "hatchet", 1, wb):
		errs.append("топор не крафтится у верстака")
	if Crafting.tech_unlock(player, 2, "gears", wb):
		errs.append("ветка ур. 2 открылась у верстака ур. 1")
	for rid in ["gunpowder", "ammo_pistol"]:
		if not Crafting.tech_unlock(player, 1, rid, wb):
			errs.append("ветка изучений: не открылся " + rid)
	# продажа: дешёвое — партиями, четверть цены
	if Items.sell_lot("wood") < 40 or Items.sell_price_of("wood", Items.sell_lot("wood")) != 1 or Items.sell_price_of("rifle", 1) != 70:
		errs.append("цены продажи: дерево %d за %d, винтовка %d" % [Items.sell_price_of("wood", Items.sell_lot("wood")), Items.sell_lot("wood"), Items.sell_price_of("rifle", 1)])
	player.give("pistol", 1, true)
	if not Crafting.research(player, "pistol", wb):
		errs.append("не удалось изучить пистолет")
	# печь: дерево + руда
	for d in deploys:
		if d["kind"] == "furnace":
			Inv.add(d["items"], "wood", 30)
			Inv.add(d["items"], "metal_ore", 40)
			Deploy.set_lit(self, d, true)
			for i in 100:
				_tick_crafting(0.5)
			var frags := Inv.count(d["items"], "metal_frag")
			_log("печь: фрагментов %d, угля %d, дров осталось %d" % [frags, Inv.count(d["items"], "charcoal"), Inv.count(d["items"], "wood")])
			if frags <= 0:
				errs.append("печь не плавит")
			Inv.add(d["items"], "sulfur_ore", 10)
	# слоты: перенос и разделение
	var tmp := Inv.make(4)
	Inv.add(tmp, "wood", 1500)
	if Inv.count(tmp, "wood") != 1500 or Inv.used(tmp) != 2:
		errs.append("стопки работают неверно")
	player.hp = 100.0
	for e in errs:
		_log("  КРАФТ: " + str(e))
	_log("крафт и добыча: %s" % ("OK" if errs.is_empty() else "ОШИБКИ (%d)" % errs.size()))
	return errs.is_empty()

func _run_autotest() -> void:
	_log("старт, сид %d" % seed_v)
	var types := []
	for m in world.monuments:
		types.append(m["type"])
	_log("монументы: " + ", ".join(types))
	_log("NPC: %d, банд: %d, интерактивных объектов: %d" % [actors.size(), gangs.size(), world.interactables.size()])
	await _frames(10)
	# стартовый вид у корабля
	var wreck: Dictionary = world.monuments_of("wreck")[0]
	_look_at(Vector3(wreck["x"], world.h(wreck["x"], wreck["z"]) + 2.0, wreck["z"]))
	await _frames(30)
	await _shot("01_wreck_day")
	# деревня
	var vill := world.monuments_of("village")
	if not vill.is_empty():
		var v: Dictionary = vill[0]
		var vp := Vector3(v["x"] + 14.0, 0, v["z"] + 18.0)
		player.position = Vector3(vp.x, world.h(vp.x, vp.z) + 0.2, vp.z)
		await _frames(5)
		_look_at(Vector3(v["x"], world.h(v["x"], v["z"]) + 1.5, v["z"]))
		await _frames(30)
		await _shot("02_village")
	# база бандитов
	if not base_mon.is_empty():
		var bp: Vector3 = base_mon["gate"] + Vector3(0, 0, 0)
		var dirv := (bp - Vector3(base_mon["x"], bp.y, base_mon["z"])).normalized()
		var cam := bp + dirv * 25.0
		player.position = Vector3(cam.x, world.h(cam.x, cam.z) + 6.0, cam.z)
		await _frames(3)
		_look_at(Vector3(base_mon["x"], base_mon["baseY"] + 1.0, base_mon["z"]))
		await _frames(20)
		await _shot("03_bandit_base")
	# симуляция суток
	var errors_before := 0
	player.position = Vector3(wreck["x"], world.h(wreck["x"], wreck["z"]) + 1.0, wreck["z"])
	player.hp = 100000.0
	_log("симуляция дня...")
	await _sim(120.0)
	_log("час %.1f, день %d, NPC %d, банд %d, статистика %s" % [hour, day, actors.size(), gangs.size(), str(stats)])
	hour = 21.0
	_log("симуляция ночи...")
	await _sim(90.0)
	var zc := actors.filter(func(a): return a.faction == "zombie" and a.alive).size()
	_log("ночью зомби: %d, час %.1f" % [zc, hour])
	player.hp = 100.0
	_look_at(player.position + Vector3(10, 1, 10))
	if zc > 0:
		var z = actors.filter(func(a): return a.faction == "zombie" and a.alive)[0]
		_look_at(z.position + Vector3(0, 1.4, 0))
	await _frames(20)
	await _shot("04_night")
	hour = 5.4
	await _sim(40.0)
	zc = actors.filter(func(a): return a.faction == "zombie" and a.alive).size()
	_log("после рассвета зомби: %d, час %.1f" % [zc, hour])
	# торговля и лут
	var cont = null
	for it in world.interactables:
		if it["type"] == "container" and not it["empty"]:
			cont = it
			break
	if cont != null:
		hud.open_loot(cont)
		hud.loot_all()
		hud.close_panel(true)
	for a in actors:
		if a is Trader:
			player.give("scrap", 500, true)
			hud.open_trade(a)
			hud.buy("pistol", 1, Items.price_of("pistol"))
			hud.close_panel(true)
			break
	_log("пояс: %s" % str(player.belt))
	_log("инвентарь: %s" % str(Inv.to_dict(player.main)))
	var craft_ok: bool = await _test_crafting()
	if not craft_ok:
		_log("CRAFT FAIL")
		await _frames(2)
		get_tree().quit(5)
		return
	if not _test_resources():
		_log("RESOURCES FAIL")
		await _frames(2)
		get_tree().quit(6)
		return
	# окна с иконками — для проверки скриншотами
	if not player.alive:
		player.alive = true
	player.hp = 100.0
	hud.close_panel(true)
	for a in actors:
		if a is Trader:
			hud.open_trade(a)
			await _frames(8)
			await _shot("05_trade")
			hud.close_panel(true)
			break
	hud.open_inventory()
	await _frames(8)
	await _shot("06_inventory")
	hud.close_panel(true)
	hud.open_craft()
	hud.inv_ui.select_recipe("pistol")
	await _frames(8)
	await _shot("09_craft")
	hud.close_panel(true)
	# ветка изучений у верстака
	for d in deploys:
		if String(d["kind"]).begins_with("workbench"):
			var keep := player.position
			player.position = (d["base"] as Vector3) + Vector3(1.5, 0.3, 1.5)
			hud.open_craft(d)
			hud.inv_ui.set_craft_mode("tech")
			hud.inv_ui._select_tech("shotgun")
			await _frames(8)
			await _shot("09_tech")
			hud.close_panel(true)
			player.position = keep
			break
	save_game(false)
	hud.open_saves("pause")
	await _frames(8)
	await _shot("09_saves")
	hud.close_panel(true)
	for d in deploys:
		if d["kind"] == "furnace":
			hud.open_loot(d)
			await _frames(8)
			await _shot("10_furnace")
			hud.close_panel(true)
			break
	hud.open_map()
	await _frames(8)
	await _shot("07_map")
	hud.close_panel(true)
	await _frames(4)
	await _shot("08_hud")
	await _vm_shots()
	await _res_shots()
	await _mon_shots()
	var save_ok: bool = await _test_save_load()
	if not save_ok:
		_log("SAVE/LOAD FAIL")
		await _frames(2)
		get_tree().quit(4)
		return
	_log("AUTOTEST OK %d" % errors_before)
	await _frames(5)
	get_tree().quit(0)
