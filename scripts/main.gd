extends Node
## Точка входа: меню, игровой цикл, директор событий (зомби, банды, жители), бой и взаимодействие

var settings := {"sens": 1.0, "vol": 0.6, "quality": "med", "name": "", "last_ip": "", "look": {}}
var look := {}               # 0.36: внешность своего выжившего (редактор персонажа, Appearance)
var sfx: Sfx
var hud: Hud
var game3d: Node3D
var world: World
var sky: DayNight
var fx: Fx
var arrows: Arrows      # летящие и воткнувшиеся стрелы (0.18)
var player: Player
var actors_root: Node3D
var actors: Array = []
var gangs: Array = []
var stats := {"zombies": 0, "bandits": 0, "rescued": 0, "animals": 0, "fish": 0}
var hour := 8.0
var day := 1
var elapsed := 0.0
var was_night := false
var zombie_timer := 0.0
var gang_timer := 30.0
var vill_timer := 0.0
var guard_timer := 0.0
var vguard_timer := 0.0
var animal_timer := 5.0
# 0.33: пещеры — под сводом ли камера (0..1), капель, пещерники
var cave_roof := 0.0
var cave_drip_t := 3.0
var cave_timer := 6.0
var _cave_was := ""
var shark_timer := 6.0
var boss_timer := 0.0
# бандиты: добыча, которую принесли добытчики, и изученное на неё снаряжение
var bandit_supplies := 0
var bandit_tech := 0
var after_list: Array = []      # отложенные действия [время, Callable] (полёт стрелы)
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
var mon_only := false        # --mon-only: только обзорные снимки монументов (CI)
var mon_types := PackedStringArray()   # --mon-types=a,b: каких монументов
var deploys: Array = []       # постройки игрока (ящики, печи, верстаки)
var builds: Array = []        # детали домов (Building): фундаменты, стены, двери…
var markers: Array = []       # метки игрока на карте (MarkerUI)
var net: Net                  # сетевая игра по локальной сети
var spawn_cool := {}         # nid спального места -> elapsed, когда на нём снова можно возродиться
var npc_doors: Array = []     # двери, открытые NPC: [запись, когда закрыть]
var next_nid := 1000000       # номера сумок и построек (совпадают у всех игроков сетевой игры)
var client_world := false     # мир получен от хозяина (NPC — марионетки), даже если связь уже закрыта
var net_test := ""            # автотест сети: "host" или "client"
var sharks_off := false       # автотест: акулы не появляются (старые сценарии у воды)
var weather_test := false     # автотест погоды: смена погоды включена
var climate_off := false      # автотест: старые сценарии идут при ровных 22 °C (холод и жара проверяются отдельно)
var events: WorldEvents       # сброс груза, кровавая луна, налёт на базу
var weather: Weather          # погода (0.20): дождь, гроза, туман, бури
var weather_sync_t := 0.0
var downed_ok := true         # можно упасть раненым вместо гибели (автотесты старых версий выключают)
var revive_t := 0.0           # сколько уже держим E над раненым товарищем
var revive_pid := -1
var quests: Quests            # задания жителей и репутация в деревнях (0.16)
var story: Story              # сюжет «Сигнал бедствия» (0.20)
var _ng_carry := {}           # «Новая игра+»: что переносится на новый остров
var test_hold := false        # автотест: «держим E»
const REVIVE_TIME := 4.0      # секунд удерживать E, чтобы поднять товарища
const SELF_REVIVE_TIME := 4.0 # лёжа: подняться аптечкой
const GIVEUP_TIME := 2.5      # лёжа без аптечки: сдаться
const LIVE_PANELS := ["", "death", "inventory", "craft"]   # окна, при которых мир не останавливается; в сетевой игре мир идёт всегда
const WALK_PANELS := ["", "inventory", "craft"]   # окна, в которых персонаж может ходить
const CRAFT_PANELS := ["inventory", "craft"]   # на паузе в этих окнах продолжается только крафт и печи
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
	net = Net.new()
	net.name = "Net"
	net.game = self
	add_child(net)
	if String(settings["name"]).strip_edges() == "":
		settings["name"] = "Выживший %d" % randi_range(100, 999)
	net.my_name = String(settings["name"])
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
			Monuments.probe_on = true
		elif a.begins_with("--shots="):
			shots_dir = a.substr(8)
		elif a == "--mon-only":
			mon_only = true
		elif a.begins_with("--mon-types="):
			mon_types = a.substr(12).split(",", false)
		elif a.begins_with("--seed="):
			hud.menu_seed.text = a.substr(7)
			has_seed = true
		elif a.begins_with("--net-test="):
			net_test = a.substr(11)
		elif a.begins_with("--name="):
			net.my_name = a.substr(7)
	if net_test != "":
		get_tree().create_timer(300.0).timeout.connect(_watchdog)
		_net_test_begin()
		return
	if autotest or shots_dir != "":
		Monuments.probe_on = true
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
	_add_action("gesture", [KEY_B])
	_add_action("phrases", [KEY_T])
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
		settings["name"] = cf.get_value("game", "name", "")
		settings["last_ip"] = cf.get_value("game", "last_ip", "")
		var lk = cf.get_value("game", "look", {})
		settings["look"] = Appearance.clean(lk) if lk is Dictionary and not (lk as Dictionary).is_empty() else {}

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
	Tex.max_size = 512 if settings["quality"] == "low" else 1024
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
		if hud.gesture_ui.open:
			hud.gesture_ui.move(mm.relative)     # колесо эмоций: мышь выбирает жест, камера стоит
		elif hud.phrase_ui.open:
			hud.phrase_ui.move(mm.relative)
		elif captured and hud.panel == "" and player.alive:
			player.look(mm.relative, settings["sens"])
		return
	var mb := event as InputEventMouseButton
	if mb != null:
		if not mb.pressed:
			return
		if hud.panel == "" and not captured and player.alive:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if hud.gesture_ui.open:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_gesture_pick()
			return
		if hud.phrase_ui.open:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_phrase_pick()
			return
		if hud.chat_ui.open:
			return      # пишем в чат — не стреляем
		if hud.panel == "" and captured:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				player.press_fire()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_right_click()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				player.cycle_weapon(1)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				player.cycle_weapon(-1)
		return
	var key := event as InputEventKey
	if key != null and not key.pressed and event.is_action("gesture") and hud.gesture_ui.open:
		_gesture_pick()
		return
	if key != null and not key.pressed and event.is_action("phrases") and hud.phrase_ui.open:
		_phrase_pick()
		return
	if key == null or not key.pressed or key.echo:
		return
	# консоль разработчика: Ё (` на английской раскладке) или F1
	if DevConsole.is_toggle_key(key) and running and (hud.panel == "" or hud.panel == "pause" or hud.panel == "console"):
		hud.console.toggle()
		get_viewport().set_input_as_handled()
		return
	var p := hud.panel
	if p == "death" or p == "menu" or p == "credits":
		if p == "death" and event.is_action("quickload") and net.mode == "":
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
		elif p == "map" and event.is_action("pause") and hud.markers_ui.on_escape():
			pass
		elif p == "loot" and event.is_action("interact"):
			hud.loot_all()
		elif (p == "trade" or p == "village" or p == "note" or p == "farm") and event.is_action("interact"):
			hud.close_panel()
		elif p == "saves" and event.is_action("pause"):
			hud.saves_close()
		elif event.is_action("pause"):
			hud.close_panel()
		return
	if event.is_action("quickload"):
		if net.mode != "":
			hud.message("В сетевой игре загрузка недоступна — выйдите в меню", "warn")
		else:
			continue_game()
		return
	# 0.27: чат — [Enter] (можно и раненым, пока ждёте помощи)
	if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		if not hud.gesture_ui.open and not hud.phrase_ui.open:
			hud.chat_ui.open_chat()
		return
	if not player.alive:
		return
	if event.is_action("quicksave"):
		save_game(true)
	elif event.is_action("pause"):
		hud.open_panel("pause")
	elif event.is_action("interact"):
		# рядом раненый товарищ — E держат, чтобы поднять его, а не открыть что-то за ним
		if player.riding():
			player.leave_boat()
		elif player.seated():
			player.stand_up()
		elif not player.downed and revive_target() == null:
			interact()
	elif player.downed and (event.is_action("inventory") or event.is_action("craft") or event.is_action("heal") or event.is_action("eat") or event.is_action("drink")):
		hud.message("Вы ранены: можно только ползти и стрелять. Удерживайте [E], чтобы %s" % ("подняться с аптечкой" if player.count("medkit") > 0 else "сдаться"), "warn")
	elif event.is_action("crouch") and player.driving():
		player.drive_tp = not player.drive_tp     # 0.28: вид из кабины или сзади
	elif event.is_action("reload") and player.driving():
		player.horn()
	elif event.is_action("reload"):
		if player.ghost != null or player.bghost != null:
			player.place_rot += PI / 2.0
		else:
			player.reload()
	elif event.is_action("flashlight"):
		if player.weapon == "oil_lamp":
			player.flash_on = not player.flash_on
			sfx.play("click")
			if player.flash_on and player.lamp_fuel <= 0.0 and player.count("lamp_oil") <= 0:
				hud.message("В лампе нет масла: сделайте ламповое масло (жир + скипидар)", "warn")
		elif not player.can_flash():
			hud.message("Нечем светить: возьмите в руки фонарик или поставьте фонарь на оружие", "info")
		else:
			player.flash_on = not player.flash_on
			sfx.play("click")
	elif event.is_action("heal"):
		player.quick_heal()
	elif event.is_action("eat"):
		player.quick_eat()
	elif event.is_action("drink"):
		player.quick_drink()
	elif event.is_action("inventory"):
		if player.riding() and player.boat.has("items"):
			hud.open_loot(player.boat)     # в лодке Tab открывает её груз рядом с рюкзаком
		else:
			hud.open_inventory()
	elif event.is_action("craft"):
		hud.open_craft()
	elif event.is_action("map"):
		hud.open_map()
	elif event.is_action("gesture"):
		if player.downed or player.swimming or player.climbing or player.riding():
			hud.message("Сейчас не до эмоций", "warn")
		elif not hud.phrase_ui.open:
			hud.gesture_ui.show_wheel()
	elif event.is_action("phrases"):
		if not hud.gesture_ui.open:
			hud.phrase_ui.show_wheel()
	else:
		for i in range(1, 7):
			if event.is_action("weapon_%d" % i):
				player.select_slot(i - 1)

## 0.26: кто-то рядом помахал — ближайший мирный житель машет в ответ. Вызывается на каждом компьютере
## (у себя и при эмоции другого игрока), поэтому все видят один и тот же ответ без лишних сообщений по сети
func gesture_reply(at: Vector3, id: String) -> void:
	if id != "wave" and id != "friendly" and id != "hey":
		return
	var best = null
	var bd := 10.0
	for a in actors:
		if not is_instance_valid(a) or not (a is Actor):
			continue
		if a.faction != "villager" and a.faction != "trader" and a.faction != "guard":
			continue
		if not a.alive or a.model == null or a.model.gesture != "" or a.target != null:
			continue
		var d: float = a.position.distance_to(at)
		if d < bd:
			bd = d
			best = a
	if best != null:
		best.model.play_gesture("wave")

## Колесо эмоций закрыто: показать выбранный жест (его увидят и другие игроки)
func _gesture_pick() -> void:
	var id := hud.gesture_ui.close()
	if id != "" and not player.play_gesture(id):
		hud.message("Сначала встаньте со стула" if player.seated() and Gestures.is_body(id) else "Сейчас не до эмоций", "warn")

## 0.27: колесо быстрых фраз закрыто — фраза уходит в чат (команде, если она есть)
func _phrase_pick() -> void:
	_phrase_pick_id(hud.phrase_ui.close())

## 0.27: пришло сообщение чата (сеть уже решила, кому оно)
func on_chat(from: int, nm: String, text: String, team_only: bool, ping: String, at: Vector3) -> void:
	if hud == null or hud.chat_ui == null:
		return
	hud.chat_ui.add(from, nm, text, team_only, ping, at)

## 0.27: состав команд изменился — подписи над товарищами, меню паузы
func on_teams_changed() -> void:
	for pp in net.puppet_list():
		pp.refresh_label()
	if hud != null and hud.panel == "pause":
		hud.refresh_team_box()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and running and hud.panel == "" and not autotest and net_test == "":
		hud.open_panel("pause")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and not autotest:
		save_game(false)
		if net.mode == "client":
			net.send_stash()

# ---------------- сохранения ----------------
## Сохраняет партию. Мёртвого игрока не сохраняем — иначе загрузка вернёт на экран смерти.
func save_game(show_msg: bool) -> bool:
	if net.mode == "client":
		if show_msg:
			hud.message("В сетевой игре партию сохраняет хозяин (%s). Ваши вещи хранятся у него." % net.host_name, "info")
		return false
	if not running or player == null or not player.alive or player.downed:
		if show_msg and player != null and player.downed:
			hud.message("Раненым сохраниться нельзя", "warn")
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
	if not player.alive or player.downed or player.hp < 25.0:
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
	if net.mode != "":
		hud.message("В сетевой игре загрузка недоступна — выйдите в меню", "warn")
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
	if net.mode == "client":
		await net.leave()
	net.stop()
	get_tree().quit()

## «Продолжить» / F9 / «Загрузить» после смерти: последнее сохранение текущей партии, иначе самое свежее
func continue_game() -> void:
	if _menu_loading or net.mode != "":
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
	net.teams = {}
	_init_game(sd)
	# новая партия — новое сохранение, старые остаются
	save_slot = SaveGame.new_slot_id()
	save_name = "Остров %s" % (s if s != "" else str(sd))
	_menu_loading = false
	hud.loading_lbl.text = ""

# ---------------- 0.36: внешность (редактор персонажа) ----------------
## Внешность из профиля игрока; в первый раз — случайный выживший
func profile_look() -> Dictionary:
	var d = settings.get("look", {})
	if not (d is Dictionary) or (d as Dictionary).is_empty():
		d = Appearance.random()
		settings["look"] = d
	return Appearance.clean(d)

func my_look() -> Dictionary:
	if look.is_empty():
		look = profile_look()
	return look

## Новая внешность: своё тело и руки, профиль (live — из редактора: запомнить и показать другим игрокам)
func set_look(lk: Dictionary, live: bool = true) -> void:
	look = Appearance.clean(lk)
	if player != null and is_instance_valid(player):
		player.refresh_look()
	if live:
		settings["look"] = look.duplicate()
		save_settings()
		net.send_look()

## «Начать» в карточке нового острова: сначала редактор персонажа, «На остров!» — генерация
func new_game_flow() -> void:
	if _menu_loading:
		return
	hud.open_char("new")

# ---------------- сетевая игра ----------------
func set_player_name(nm: String) -> void:
	nm = nm.strip_edges().left(20)
	if nm == "":
		return
	settings["name"] = nm
	net.my_name = nm
	save_settings()

## «Создать сервер»: новый остров с сидом из меню, сразу открытый для сети
func host_new_game() -> void:
	if _menu_loading:
		return
	await start_game()
	if running:
		host_current()

## Открыть текущую партию для игроков локальной сети
func host_current() -> void:
	if not running or net.mode != "":
		return
	if net.host():
		var ips := Net.local_ips()
		hud.message("Сервер открыт. Друзья подключаются по адресу %s (порт %d) или находят игру в списке «Сетевая игра»." % [", ".join(ips) if not ips.is_empty() else "этого компьютера", Net.PORT], "good")
		hud.message("Если друзья не видят игру — разрешите её в брандмауэре Windows.", "info")
	else:
		hud.message(net.status, "warn")

func join_game(ip: String) -> void:
	ip = ip.strip_edges()
	if ip == "":
		hud.set_net_status("Введите адрес хозяина игры, например 192.168.1.5")
		return
	settings["last_ip"] = ip
	save_settings()
	net.join(ip)

## Клиент: хозяин прислал сид — генерируем тот же остров
func client_start(sd: int, tgen: int = Terrain.GEN) -> void:
	_menu_loading = true
	hud.loading_lbl.text = "Генерация острова..."
	await get_tree().process_frame
	await get_tree().process_frame
	_init_game(sd, {}, tgen)
	client_world = true
	save_slot = ""
	save_name = ""
	_menu_loading = false
	hud.loading_lbl.text = ""

## Связь потеряна (или не установилась): назад в меню с объяснением
func net_lost(reason: String) -> void:
	if running:
		_clear_game()
		hud.hud_root.visible = false
		hud.close_panel(true)
		hud.open_panel("menu")
	_menu_loading = false
	hud.loading_lbl.text = ""
	hud.show_net_card(reason if reason != "" else net.status)
	if net_test == "client":
		_log("СЕТЬ: ОШИБКА — связь потеряна: %s" % reason)

func _clear_game() -> void:
	running = false
	client_world = false
	if game3d:
		game3d.queue_free()
	game3d = null
	actors.clear()
	gangs.clear()
	fire_lights.clear()
	player = null

func back_to_menu() -> void:
	save_game(false)
	if net.mode == "client":
		await net.leave()
	net.stop()
	_clear_game()
	hud.hud_root.visible = false
	hud.open_panel("menu")

func restart_random() -> void:
	net.stop()
	_clear_game()
	hud.hud_root.visible = false
	hud.menu_seed.text = str(randi() % 99999)
	hud.close_panel(true)
	hud.open_panel("menu")
	start_game()

func _init_game(sd: int, save: Dictionary = {}, tgen: int = -1) -> void:
	# сохранение с прежнего маленького острова: остров создаётся заново, переносится только прогресс игрока
	var legacy := {}
	if SaveGame.legacy_world(save):
		legacy = save
		save = {}
	var loading := not save.is_empty()
	# рельеф: сохранения до 0.21 остаются на прежнем (иначе постройки повиснут в воздухе), новые миры — на новом
	if tgen < 0:
		tgen = int(save.get("tgen", 1)) if loading else Terrain.GEN
	var t0 := Time.get_ticks_msec()
	print("Старт генерации, сид %d" % sd)
	_clear_game()
	deploys.clear()
	builds.clear()
	markers.clear()
	spawn_cool.clear()
	npc_doors.clear()
	seed_v = sd
	look = profile_look()     # 0.36: сохранение потом может вернуть своего выжившего (SaveGame.apply)
	_apply_quality()
	game3d = Node3D.new()
	game3d.name = "Game3D"
	add_child(game3d)
	sky = DayNight.new(game3d, settings["quality"])
	print("Небо: %d мс" % (Time.get_ticks_msec() - t0))
	_mon_objs = null
	world = World.new(game3d, sd, tgen)
	print("Рельеф версии %d" % tgen)
	print("Мир: %d мс" % (Time.get_ticks_msec() - t0))
	hud.map_tex = ImageTexture.create_from_image(world.map_image)
	fx = Fx.new()
	fx.game = self
	game3d.add_child(fx)
	arrows = Arrows.new()
	arrows.name = "Arrows"
	arrows.setup(self)
	game3d.add_child(arrows)
	actors_root = Node3D.new()
	actors_root.name = "Actors"
	game3d.add_child(actors_root)
	player = Player.new()
	game3d.add_child(player)
	player.setup(self)
	print("Игрок: %d мс" % (Time.get_ticks_msec() - t0))
	stats = {"zombies": 0, "bandits": 0, "rescued": 0, "animals": 0, "fish": 0}
	hour = 8.0
	day = 1
	elapsed = 0.0
	was_night = false
	zombie_timer = 0.0
	gang_timer = 30.0
	vill_timer = 0.0
	guard_timer = 0.0
	vguard_timer = 0.0
	animal_timer = 5.0
	boss_timer = 0.0
	bandit_supplies = 0
	bandit_tech = 0
	after_list.clear()
	cage_used = [false, false, false, false]
	events = WorldEvents.new(self)
	weather = Weather.new()
	game3d.add_child(weather)
	weather.setup(self)
	weather.enabled = not (autotest or shots_dir != "") or weather_test
	quests = Quests.new(self)
	story = Story.new(self)
	story.setup_world()
	revive_t = 0.0
	revive_pid = -1
	var client := net.mode == "client"
	world.net_track = net.mode == "host"

	var wreck: Dictionary = world.monuments_of("wreck")[0]
	var sp: Vector3 = wreck.get("spawn", Vector3(wreck["x"], 2, wreck["z"]))
	if client:
		sp += Vector3(randf_range(-3.0, 3.0), 0, randf_range(-3.0, 3.0))
	player.position = Vector3(sp.x, world.h(sp.x, sp.z) + 0.3, sp.z)
	player.yaw = atan2(-(float(wreck["x"]) - sp.x), -(float(wreck["z"]) - sp.z))
	if not loading:
		player.give("rock", 1, true)
		player.give("torch", 1, true)
		player.give("bandage", 1, true)
		player.give("water", 1, true)
		player.sel = 0
		if not _ng_carry.is_empty():
			_apply_ng_carry()
		story._update_marker()
		player.changed()

	for v in ([] if client else world.monuments_of("village")):
		for t in v["traders"]:
			var tr := Trader.new()
			tr.setup_trader(self, t)
			actors.append(tr)
		for i in (0 if loading else 5):
			var hp_list: Array = v["homePoints"]
			var vl := Villager.new()
			vl.setup_villager(self, v, hp_list[i % hp_list.size()])
			actors.append(vl)
		if not loading:
			for i in (v.get("guardPosts", []) as Array).size():
				spawn_village_guard(v, i)
	var bases := world.monuments_of("bandit_base")
	base_mon = bases[0] if not bases.is_empty() else {}
	if not base_mon.is_empty() and not loading and not client:
		for gp in base_mon["guards"]:
			var b := Bandit.new()
			b.setup_bandit(self, gp, null, gp)
			actors.append(b)
		spawn_boss()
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
		spawn_gang("raid")
		spawn_gang("scout")
		spawn_gang("gather")
	if not loading and not client:
		_fill_animals(40.0)
	if loading:
		SaveGame.apply(self, save)
	if not legacy.is_empty():
		SaveGame.apply_progress(self, legacy)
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
	if not autotest and net_test == "":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	print("Остров сгенерирован за %d мс (сид %d). Монументов: %d, растительность: %s" % [Time.get_ticks_msec() - t0, sd, world.monuments.size(), str(world.veg_counts)])
	if loading:
		hud.message("Игра загружена: день %d, %02d:%02d" % [day, int(hour), int(fmod(hour, 1.0) * 60.0)], "good")
		return
	if client:
		return
	if not legacy.is_empty():
		hud.message("Остров стал больше — теперь на нём семь биомов! Сохранение было со старого острова: день, вещи, изучения и репутация перенесены, а постройки и метки остались на старом острове.", "warn")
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
	if factions.has("player"):
		# 0.20: в тумане, грозу и дождь игрока замечают с меньшего расстояния (вплотную — как обычно)
		var sk: float = weather.sight_k() if weather != null else 1.0
		for p in all_players():
			if not p.alive:
				continue
			var d := Vector2(p.position.x - mp.x, p.position.z - mp.z).length()
			if d > 6.0 and sk < 0.999:
				d = 6.0 + (d - 6.0) / maxf(sk, 0.3)
			if p.downed:
				d *= 1.8     # лежачий — не первая цель, но его добивают, если рядом никого
			if d < bd:
				bd = d
				best = p
	for a in actors:
		if a == me or not is_instance_valid(a) or not a.alive or a.removed or not factions.has(a.faction):
			continue
		if a.faction == "zombie" and a.state == "rising":
			continue
		if a.faction == "villager" and (a.state == "caged" or a.state == "hidden"):
			continue
		var d := Vector2(a.position.x - mp.x, a.position.z - mp.z).length()
		if d < bd:
			bd = d
			best = a
	return best

## Все игроки: свой и (у хозяина сетевой игры) остальные — для ИИ, спавна и проверок расстояния
func all_players() -> Array:
	var out: Array = []
	if player != null:
		out.append(player)
	if net.mode != "":
		for p in net.puppet_list():
			if p.has_state:
				out.append(p)
	return out

func random_player():
	var alive: Array = all_players().filter(func(p): return p.alive)
	return null if alive.is_empty() else alive[randi() % alive.size()]

func nearest_player(p: Vector3, max_d: float = INF):
	var best = null
	var bd := max_d
	for pl in all_players():
		if not pl.alive:
			continue
		var d := Vector2(pl.position.x - p.x, pl.position.z - p.z).length()
		if d < bd:
			bd = d
			best = pl
	return best

## Расстояние до ближайшего игрока (живого или нет) — для спавна и «дальних» NPC
func nearest_player_dist(p: Vector3) -> float:
	var bd := INF
	for pl in all_players():
		bd = minf(bd, Vector2(pl.position.x - p.x, pl.position.z - p.z).length())
	return bd

## Звук в точке мира: у себя и (у хозяина) у клиентов, каждый слышит со своего расстояния
func sound_at(nm: String, pos: Vector3, k: float = 0.04, gain: float = 1.0, extra: float = 0.0) -> void:
	if player != null:
		sfx.at(nm, pos.distance_to(player.position) + extra, k, gain)
	if net.mode == "host":
		net.send_sound(nm, pos, k, gain, extra)

## Эффект от NPC: у себя и у клиентов
func fx_net(method: String, args: Array) -> void:
	fx.callv(method, args)
	if net.mode == "host":
		net.send_fx(method, args)

func damage_actor(t: Object, amount: float, source: Object, dir: Vector3) -> void:
	if net.mode == "client" and t is Actor and not (t is NetPlayer):
		net.send_hit_actor(t, amount, dir)
		return
	if t == player:
		var d := Vector3.ZERO
		if source != null and is_instance_valid(source):
			d = (source.position - player.position).normalized()
			if source is Actor and not (source is NetPlayer):
				player.last_attacker = {"zombie": "зомби", "bandit": "бандит", "trader": "торговец", "villager": "житель", "boar": "кабан", "wolf": "волк", "shark": "акула", "lurker": "пещерник"}.get(String(source.kind), "")
		player.damage(amount, d)
	elif is_instance_valid(t) and t.has_method("take_damage"):
		t.take_damage(amount, source, dir)

func _ray(from: Vector3, to: Vector3, mask: int, inside: bool = false) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.exclude = [player.get_rid()]
	q.hit_from_inside = inside
	return game3d.get_world_3d().direct_space_state.intersect_ray(q)

## Цель в упор: игрок и NPC не сталкиваются, и при выстреле вплотную глаз оказывается внутри чужой капсулы —
## луч изнутри её не видит. Ближайший враг в узком конусе перед стволом (до 1.6 м) получает пулю наверняка
func point_blank_target(fwd: Vector3) -> Actor:
	var eye := player.eye_pos()
	var best: Actor = null
	var bd := 1.6
	for a in actors + net.puppet_list():
		if not is_instance_valid(a) or not a.alive or a.removed:
			continue
		var c: Vector3 = a.chest_pos()
		var dx: float = a.position.x - eye.x
		var dz: float = a.position.z - eye.z
		var d := sqrt(dx * dx + dz * dz)
		if d > bd or eye.y < a.position.y - 0.3 or eye.y > a.position.y + 2.6:
			continue
		var fl := Vector2(fwd.x, fwd.z)
		if fl.length() > 0.05 and d > 0.25 and (dx * fl.x + dz * fl.y) / (d * fl.length()) < 0.6:
			continue
		# взгляд вниз/вверх: прицел должен быть примерно на высоте тела
		var aim_y := eye.y + fwd.y / maxf(0.2, fl.length()) * d
		if aim_y < a.position.y - 0.2 or aim_y > c.y + 1.0:
			continue
		if blocked_view(eye, c, a):
			continue
		best = a
		bd = d
	return best

func line_of_sight(a: Vector3, b: Vector3) -> bool:
	return _ray(a, b, 1).is_empty()

func player_shoot(def: Dictionary, id: String) -> void:
	var o := player.eye_pos()
	var fwd := player.forward()
	var muzzle := player.muzzle_world()
	var silent := bool(def.get("silent", false))
	var held = player.held()
	# глушитель: нет вспышки, выстрел тише, банды его не слышат
	var suppressed := Items.has_att(held, "att_silencer")
	if not silent and not suppressed:
		fx.flash(muzzle)
	sfx.play(id, 0.35 if suppressed else 1.0, 0.04)
	# механика после выстрела: затвор винтовки, гильза на землю
	if id == "rifle":
		sfx.play_later("bolt", 0.42, 0.8)
		sfx.play_later("shell", 0.85, 0.45)
	elif id == "pistol":
		sfx.play_later("shell", 0.35, 0.4)
	var spread: float = def["spread"] * (2.2 if player.speed_now > 5.0 else (1.4 if player.speed_now > 0.0 else 1.0)) * (0.6 if player.crouching else 1.0)
	# прицеливание (ПКМ) сужает разброс, коллиматор — ещё сильнее; лазер помогает при стрельбе от бедра
	if player.ads_k > 0.7:
		spread *= 0.3 if Items.has_att(held, "att_holo") else 0.45
	elif Items.has_att(held, "att_laser"):
		spread *= 0.6
	var pb := point_blank_target(fwd)
	shot_warn(o, fwd, float(def["range"]))
	if silent:
		_shoot_arrow(def, id, o, fwd, muzzle, spread, pb)
		return
	var any_hit := false
	var head := false
	var warned := false
	var ends := PackedVector3Array()
	for i in int(def["pellets"]):
		var d := (fwd + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
		var r := _ray(o, o + d * float(def["range"]), 1 | 2, true)
		if not r.is_empty() and (r["normal"] as Vector3) == Vector3.ZERO:
			r["position"] = o + d * 0.3    # луч начался внутри цели
		if pb != null and (r.is_empty() or not is_same(r["collider"], pb)):
			var hp_: Vector3 = o + fwd * maxf(0.1, Vector2(pb.position.x - o.x, pb.position.z - o.z).length())
			r = {"collider": pb, "position": hp_, "normal": -fwd}
		var point: Vector3 = r["position"] if not r.is_empty() else o + d * float(def["range"])
		if i < 3:
			fx.tracer(muzzle, point)
			ends.append(point)
		if r.is_empty():
			continue
		var col = r["collider"]
		if col is Actor:
			var a: Actor = col
			var is_head := a.is_head_hit(point)
			var dmg: float = def["damage"] * (2.0 if is_head else 1.0)
			if id == "shotgun":
				dmg *= maxf(0.3, 1.0 - o.distance_to(point) / float(def["range"]))
			if a.faction == "villager" or a.faction == "trader" or a.faction == "guard":
				if not warned:
					hud.message("Житель: «Эй! Не стреляй в своих!»", "warn")
					warned = true
				continue
			damage_actor(a, dmg, player, d)
			any_hit = true
			head = head or is_head
		else:
			fx.impact(point)
			if col is Node and (col as Node).has_meta("build"):
				var bb: Dictionary = (col as Node).get_meta("build")
				build_op(bb, "damage", float(def["damage"]) * 0.5 * Building.armor_of(bb))
	if any_hit:
		hud.hit_marker(head)
		sfx.play("hit")
	net.send_shot(muzzle, ends, id + ("|s" if suppressed else ""))
	if net.mode != "client" and not silent and not suppressed:
		noise_alert(player, player.position)

## Лук (0.18): настоящая стрела. Летит от видимого лука в точку прицела и падает по дуге; урон — при попадании (Arrows)
func _shoot_arrow(def: Dictionary, id: String, o: Vector3, fwd: Vector3, muzzle: Vector3, spread: float, pb: Actor) -> void:
	var d := (fwd + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
	var r := _ray(o, o + d * float(def["range"]), 1 | 2)
	var aim: Vector3 = r["position"] if not r.is_empty() else o + d * float(def["range"])
	var from := muzzle
	# лук упёрся в стену или цель вплотную — стрела летит прямо из глаза
	if not _ray(o, muzzle, 1).is_empty() or o.distance_to(aim) < 3.0:
		from = o + d * 0.3
	var dir := (aim - from).normalized()
	if dir.dot(d) < 0.8:
		dir = d
	var vel := dir * Arrows.SPEED
	if pb != null:
		# в упор: попадание сразу, стрела остаётся в цели
		if pb.faction == "villager" or pb.faction == "trader" or pb.faction == "guard":
			hud.message("Житель: «Эй! Не стреляй в своих!»", "warn")
		else:
			var e := arrows.shoot(o, vel, {"src": player, "dmg": float(def["damage"]), "player": true, "auth": true, "wid": id})
			arrows.flying.erase(e)
			arrows._hit(e, {"collider": pb, "position": pb.chest_pos() - d * 0.3}, d)
	else:
		arrows.shoot(from, vel, {"src": player, "dmg": float(def["damage"]), "player": true, "auth": true, "wid": id})
	net.send_shot(from, PackedVector3Array([vel]), id)

## Стрела игрока попала в NPC: у хозяина счётчик растёт — после смерти стрелы лежат в инвентаре тела
func on_player_arrow_in(a: Actor) -> void:
	if net.mode == "client":
		net.send_arrow_in(a)
		return
	a.arrows_in += 1

## Выстрел прошёл рядом с бойцом (или он видел, что в него целятся) — он может рвануть в сторону
func shot_warn(o: Vector3, fwd: Vector3, rng: float) -> void:
	for a in actors:
		if not is_instance_valid(a) or not (a is Fighter) or not a.alive or a.net_puppet:
			continue
		var to: Vector3 = a.chest_pos() - o
		var along := to.dot(fwd)
		if along < 2.0 or along > rng:
			continue
		if (to - fwd * along).length() < 2.5:
			(a as Fighter).shot_near(o)

## Выстрел слышат банды и охрана базы поблизости
func noise_alert(src: Object, p: Vector3) -> void:
	for gg in gangs:
		var L = gg.leader()
		if L != null and L.dist_to(p) < 70.0:
			gg.alert(src)
	if not base_mon.is_empty() and Vector2(base_mon["x"] - p.x, base_mon["z"] - p.z).length() < 80.0:
		alert_guards(src)

func player_melee(def: Dictionary) -> void:
	var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var best: Actor = null
	var bd: float = def["range"] + 0.4
	for a in actors + net.puppet_list():
		if not is_instance_valid(a) or not a.alive or a.removed or a.faction == "trader" or a.faction == "villager" or a.faction == "guard":
			continue
		var dx: float = a.position.x - player.position.x
		var dz: float = a.position.z - player.position.z
		var d := sqrt(dx * dx + dz * dz)
		if d > bd or absf(a.position.y - player.position.y) > 2.0:
			continue
		if (dx * fwd.x + dz * fwd.z) / maxf(d, 0.001) < 0.55:
			continue
		if blocked_view(player.eye_pos(), a.chest_pos(), a):
			continue
		best = a
		bd = d
	if best:
		damage_actor(best, def["damage"] * randf_range(0.9, 1.1), player, fwd)
		if float(def.get("fire", 0.0)) > 0.0 and String(best.kind) == "zombie":
			# поджог считает хозяин: клиент просит его об этом отдельным сообщением
			if net.mode == "client":
				net.send_ignite(best, float(def["fire"]))
			elif best is Zombie:
				(best as Zombie).ignite(float(def["fire"]))
		player.vm.hit_kick(1.0)
		sfx.play("hit")
		hud.hit_marker(false)
		player.wear_held(1.0)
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
	if col is Node and (col as Node).has_meta("build"):
		Building.melee_hit(self, (col as Node).get_meta("build"), def, player.weapon, point)
		player.wear_held(1.0)
		return
	if col is Node and (col as Node).has_meta("deploy") and player.weapon == "hammer":
		var vd := Deploy.from_node(deploys, col as Node)
		if not vd.is_empty() and Deploy.is_vehicle(String(vd["kind"])):
			repair_vehicle(vd, point)
			return
	if col is Node and (col as Node).has_meta("harvest"):
		e = (col as Node).get_meta("harvest")
	else:
		e = world.harvest_near(point, 0.7)
	var is_tree: bool = not e.is_empty() and e["kind"] == "tree"
	if e.is_empty() and _hit_cactus(point):
		return
	if e.is_empty():
		fx.impact(point)
	elif is_tree:
		fx.impact(point, Color(0.62, 0.45, 0.25), 10)
	else:
		fx.impact(point, Color(0.9, 0.78, 0.3) if e["ore"] == "sulfur" else (Color(0.7, 0.5, 0.35) if e["ore"] == "metal" else (Color(0.6, 0.88, 1.0) if e["ore"] == "crystal" else Color(0.62, 0.6, 0.57))), 10)
	player.vm.hit_kick(0.6 if e.is_empty() else 0.9)
	if e.is_empty():
		sfx.play("hit", 0.4)
		return
	var gather: Dictionary = def.get("gather", {})
	sfx.play("chop" if is_tree else "mine")
	if int(gather.get("wood" if is_tree else "ore", 0)) <= 0:
		hud.message("Нужен инструмент: булыжник, %s" % ("топор" if is_tree else "кирка"), "warn")
		return
	player.wear_held(1.0)
	if net.mode == "client":
		net.send_harvest(e, gather, player.position)
		return
	var got := world.hit_harvest(e, gather, player.position)
	give_got(got, "")
	if int(e["left"]) <= 0:
		hud.message(harvest_msg(is_tree), "info")
		if is_tree:
			sfx.play("timber", 0.8)

## Удар по кактусу (0.18.1): он не рубится. Голой рукой — уколоться; плоды собирают клавишей E
func _hit_cactus(point: Vector3) -> bool:
	var c := world.cactus_near(point, 0.35)
	if c.is_empty():
		return false
	fx.impact(point, Color(0.35, 0.55, 0.28), 8)
	player.vm.hit_kick(0.7)
	sfx.play("hit", 0.4)
	if player.weapon == "fists":
		player.damage(3.0, (player.position - point).normalized())
		hud.message("Колючки! Голой рукой кактус лучше не трогать", "warn")
	else:
		hud.message("Кактус не рубится. Спелые плоды собирают руками (E)", "info")
	return true

func harvest_msg(is_tree: bool) -> String:
	return "Дерево срублено — вырастет снова минут через 10" if is_tree else "Глыба разбита — появится снова минут через 7"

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
				if String(ev.get("type", "")) == "palm" and net.mode != "client":
					drop_palm_coconuts(b, ev.get("crown", p))
			"rubble":
				fx.impact(p + Vector3(0, 0.6, 0), Color(0.6, 0.58, 0.55), 24)
				fx.dirt(p, 8)
				sfx.at("thud", d, 0.05, 0.6)
	world.events.clear()

## Срубленная пальма роняет кокосы из кроны: они лежат кучкой там, куда упала верхушка (5–10 мин)
func drop_palm_coconuts(base: Vector3, crown: Vector3) -> Dictionary:
	var at := Vector3(crown.x, 0, crown.z)
	# верхушка упала в море — кокосы выкатываются ближе к берегу
	for k in 6:
		if world.h(at.x, at.z) > 0.3:
			break
		at = at.lerp(Vector3(base.x, 0, base.z), 0.3)
	at.y = world.h(at.x, at.z)
	return drop_bag(at, {"coconut": randi_range(2, 4)}, "Кокосы", "coconuts")

## Забрать объект мира (растение, мелкий ресурс, ягоды, предмет на земле): меняет мир, возвращает {id: количество}.
## У хозяина сетевой игры вызывается и для запросов клиентов.
func take_obj(it: Dictionary) -> Dictionary:
	var got := {}
	match String(it["type"]):
		"plant":
			got[it["item"]] = randi_range(8, 12)
			it["timer"] = 300.0
			world.set_plant(it, false)
		"collect":
			var am: Array = it["amount"]
			got[it["item"]] = randi_range(int(am[0]), int(am[1]))
			it["timer"] = float(it["respawn"]) * randf_range(0.8, 1.2)
			world.set_plant(it, false)
		"bush":
			got["berries"] = randi_range(2, 4)
			it["has"] = false
			it["timer"] = 300.0
			world.set_berries(it, false)
		"pickup":
			got[it["item"]] = int(it["count"])
			remove_interactable(it)
	world.mark(it)
	return got

## Положить полученное себе: всплывающие значки и звук
func give_got(got: Dictionary, snd: String) -> void:
	for id in got:
		var n := int(got[id])
		if n <= 0:
			continue
		player.give(String(id), n, true)
		hud.pickup(String(id), n)
	if snd != "" and not got.is_empty():
		sfx.play(snd)

## 0.31: камера под водой — туман толщи, оттенок экрана, приглушённый звук
func _under_tick(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var u := cam != null and cam.global_position.y < Player.WATER_Y
	sky.under = 1.0 if u else 0.0
	sky.under_clear = move_toward(sky.under_clear, 1.0 if player.has_worn("diving_mask") else 0.0, dt * 4.0)
	if hud.under_fx != null:
		hud.under_fx.visible = u
	sfx.muffle(u)

## Подобрать мелкий ресурс с земли (камни, хворост, руда, грибы, кокосы)
func take_collect(it: Dictionary) -> void:
	_take_or_request(it)

func _take_or_request(it: Dictionary) -> void:
	if net.mode == "client":
		# сразу прячем у себя, хозяин пришлёт добычу (или скажет, что кто-то успел раньше)
		match String(it["type"]):
			"plant", "collect":
				world.set_plant(it, false)
			"bush":
				it["has"] = false
				world.set_berries(it, false)
		net.send_take(it)
		sfx.play("pickup", 0.5)
		return
	give_got(take_obj(it), "pickup")

func alert_guards(t: Object) -> void:
	for a in actors:
		if a is Bandit and a.gang == null and a.alive:
			if a.mon_post and t is Node3D and a.position.distance_to((t as Node3D).position) > 70.0:
				continue
			a.target = t
			a.alert_t = 20.0

## Тревога в деревне: жители прячутся по домам, стража идёт на врага
func village_alarm(v: Dictionary, src: Object) -> void:
	if v.is_empty():
		return
	var was := elapsed < float(v.get("alarm_until", -1.0))
	v["alarm_until"] = elapsed + 30.0
	for a in actors:
		if a is Guard and a.alive and is_same(a.village, v) and (not Actor.ok(a.target) or a.alert_t <= 0.0) and Actor.ok(src):
			if a.dist_to(src.position) < 45.0:
				a.target = src
				a.alert_t = 10.0
	if not was and player != null and player.alive and player.position.distance_to(Vector3(v["x"], player.position.y, v["z"])) < 70.0:
		hud.message("%s: тревога! Жители прячутся по домам" % String(v.get("villageName", "Деревня")), "warn")
		sound_at("bell", Vector3(v["x"], world.h(v["x"], v["z"]) + 3.0, v["z"]), 0.02, 0.8)

func on_kill(actor, src: Object) -> void:
	# задания: убийство засчитывается игроку, а убитое его стражником — хозяину стражника
	var credit = src
	if src is Companion:
		credit = src.leader()
	var keys := kill_keys(actor)
	if not keys.is_empty() and credit != null:
		if credit == player:
			quests.on_kill(keys, actor.position)
		elif credit is NetPlayer:
			net.send_quest_kill(credit.peer_id, keys, actor.position)
	var by_player := src == player
	# второе дыхание: раненый убил врага (не жителя и не стражника) — встаёт
	var foe: bool = actor.faction == "zombie" or actor.faction == "bandit" or (actor.faction == "animal" and str(actor.get("species")) != "deer")
	if foe:
		if by_player and player.downed:
			player.get_up(Player.DOWN_HP, "Второе дыхание! Вы убили врага и поднялись на ноги")
		elif src is NetPlayer and src.downed:
			net.send_revive(src.peer_id, "")
	if src is NetPlayer and actor.faction == "bandit":
		net.msg_to(src.peer_id, "Бандит убит", "good")
	if actor.faction == "zombie":
		if by_player:
			stats["zombies"] += 1
		# сгоревший на солнце зомби рассыпается (если в нём нет стрел игроков); убитый — остаётся лежать с лутом
		if not (actor.burning and src == null and actor.arrows_in == 0):
			make_body(actor, {} if actor.burning else Items.roll_loot("zombie"), "Тело зомби")
	elif actor.faction == "bandit":
		if by_player:
			stats["bandits"] += 1
			hud.message("Главарь бандитов убит!" if actor.boss else "Бандит убит", "good")
		var loot := Items.roll_loot("boss" if actor.boss else "bandit")
		# добытчик бросает то, что нёс на базу
		for k in actor.carry:
			loot[k] = int(loot.get(k, 0)) + int(actor.carry[k])
		var stolen: Array = actor.stolen
		if stolen.is_empty():
			make_body(actor, loot, "Тело главаря банды" if actor.boss else "Тело бандита")
		else:
			# налётчик, обчистивший ваш ящик, несёт украденное вместе со своей добычей
			var arr := Inv.from_dict(loot, BODY_SLOTS)
			for st in stolen:
				var fi := arr.find(null)
				if fi >= 0:
					arr[fi] = st
				else:
					arr.append(st)
			actor.stolen = []
			make_body(actor, arr, "Тело бандита (с вашими вещами)")
	elif actor.faction == "animal":
		if by_player:
			stats["animals"] = int(stats.get("animals", 0)) + 1
			hud.message("%s убит — разделайте тушу [E]" % String(NPC_NAMES.get(actor.kind, "Зверь")), "good")
		elif src is NetPlayer:
			net.msg_to(src.peer_id, "%s убит — разделайте тушу [E]" % String(NPC_NAMES.get(actor.kind, "Зверь")), "good")
		make_body(actor, {}, "Туша: %s" % String(NPC_NAMES.get(actor.kind, "зверь")).to_lower(), String(actor.kind))
	elif actor.faction == "shark":
		# акула уходит на дно; убившему — филе и жир (как с разделки)
		var got := {"fish_meat": randi_range(5, 8), "fat": randi_range(2, 4)}
		if by_player:
			stats["animals"] = int(stats.get("animals", 0)) + 1
			player.give("fish_meat", int(got["fish_meat"]), true)
			player.give("fat", int(got["fat"]), true)
			hud.message("Акула убита! Вы вырезали филе ×%d и жир ×%d" % [int(got["fish_meat"]), int(got["fat"])], "good")
			hud.inventory_changed()
		elif src is NetPlayer:
			net.give_to(src.peer_id, got, "Акула убита! Филе и жир — ваши")
	elif actor is Companion:
		make_body(actor, {}, "Тело: %s" % String(actor.title))
		var L = actor.leader()
		var txt := "%s погиб. Нового стражника можно нанять в деревне" % actor.title
		if L == player:
			hud.message(txt, "warn")
		elif L is NetPlayer:
			net.msg_to(L.peer_id, txt, "warn")
	elif actor.faction == "guard":
		make_body(actor, {}, "Тело стражника")
		if player != null and player.position.distance_to(actor.position) < 80.0:
			hud.message("Погиб деревенский стражник", "warn")
	elif actor.faction == "villager":
		make_body(actor, {}, "Тело: %s" % actor.display_name)
		hud.message("Житель %s погиб" % actor.display_name, "warn")
		if actor.cage_slot >= 0:
			cage_used[actor.cage_slot] = false

func new_nid() -> int:
	next_nid += 1
	return next_nid

## Сумка с вещами на земле. Клиент сетевой игры просит хозяина, хозяин рассылает её всем.
func drop_bag(pos: Vector3, items_in: Variant, nm: String, kind: String = "bag") -> Dictionary:
	if net.mode == "client":
		var items: Array = Inv.from_dict(items_in, 6) if items_in is Dictionary else items_in
		if not Inv.is_empty(items) or kind == "corpse":
			net.send_drop_bag(pos, items, nm, kind)
		return {}
	var it := drop_bag_local(pos, items_in, nm, -1, kind)
	if not it.is_empty():
		net.on_new_bag(it)
	return it

func drop_bag_local(pos: Vector3, items_in: Variant, nm: String, nid: int = -1, kind: String = "bag") -> Dictionary:
	var items: Array = Inv.from_dict(items_in, 6) if items_in is Dictionary else items_in
	if Inv.is_empty(items) and kind != "corpse":
		return {}
	if kind == "body":
		kind = "corpse"     # тело без NPC (из сохранения или у опоздавшего клиента)
	var node := corpse_model() if kind == "corpse" else Models.crate(kind)
	var y := world.h(pos.x, pos.z)
	var hit := _ray(pos + Vector3(0, 1.5, 0), pos + Vector3(0, -3, 0), 1)
	if not hit.is_empty():
		y = hit["position"].y
	node.position = Vector3(pos.x, y, pos.z)
	game3d.add_child(node)
	if kind != "bag":
		node.rotation.y = randf() * TAU
	var low := kind == "bag" or kind == "coconuts"
	var it := {"type": "container", "kind": kind, "name": nm, "node": node, "pos": node.position + Vector3(0, 0.25 if low else 0.6, 0), "items": items, "respawn": 0.0, "remove_on_empty": kind != "corpse",
		"life": WorldEvents.DROP_LIFE if kind == "airdrop" else (BODY_LIFE if kind == "corpse" else (600.0 if kind == "coconuts" else 300.0)), "empty": false, "timer": 0.0,
		"nid": nid if nid >= 0 else new_nid()}
	if kind == "corpse":
		it["pos"] = node.global_transform * Vector3(0, 0.35, -0.75)
		it["t0"] = elapsed
	if nid >= next_nid:
		next_nid = nid
	world.interactables.append(it)
	return it

# ---------------- тела (0.18) ----------------
const BODY_LIFE := 1500.0     # тело лежит 25 минут
const BODY_CAP := 40          # больше тел — самые старые исчезают
const BODY_SLOTS := 12

## Модель тела игрока (или NPC без своей модели): человек лежит на спине
func corpse_model() -> Node3D:
	var root := Node3D.new()
	var h := Humanoid.new()
	h.build("player")
	root.add_child(h)
	h.animate(0.0, 0.0, "normal", 0.0, 2.0, false)
	return root

## Где у тела «середина» для [E]: человек падает на спину (голова — в −Z модели), зверь — на бок
func body_pos(a: Node3D) -> Vector3:
	if a is Animal:
		return a.position + Vector3(0, 0.45, 0)
	return a.global_transform * Vector3(0, 0.35, -0.75)

## Тело убитого NPC: остаётся лежать, лут — в его инвентаре. butcher — тушу надо разделать (вид зверя)
func make_body(a: Actor, items_in: Variant, nm: String, butcher: String = "") -> Dictionary:
	if net.mode == "client" or not is_instance_valid(a):
		return {}
	var items: Array = Inv.from_dict(items_in, BODY_SLOTS) if items_in is Dictionary else items_in
	while items.size() < BODY_SLOTS:
		items.append(null)
	if a.arrows_in > 0:
		Inv.add(items, "arrow", a.arrows_in)
	var it := body_local(a, items, nm, -1, butcher)
	net.on_new_bag(it)
	_cap_bodies()
	return it

func body_local(a: Actor, items: Array, nm: String, nid: int, butcher: String) -> Dictionary:
	var it := {"type": "container", "kind": "body", "name": nm, "node": a, "pos": body_pos(a), "items": items, "respawn": 0.0,
		"remove_on_empty": false, "life": BODY_LIFE, "empty": false, "timer": 0.0, "nid": nid if nid >= 0 else new_nid(), "anid": int(a.id), "t0": elapsed}
	if nid >= next_nid:
		next_nid = nid
	if butcher != "":
		it["butcher"] = butcher
	if a is Animal:
		it["animal"] = true
	a.body_it = it
	world.interactables.append(it)
	sync_body_arrows(it)
	return it

## Тел слишком много — убираем самые старые (кроме открытого сейчас)
func _cap_bodies() -> void:
	var list: Array = world.interactables.filter(func(x): return String(x.get("kind", "")) == "body" or String(x.get("kind", "")) == "corpse")
	if list.size() <= BODY_CAP:
		return
	list.sort_custom(func(x, y): return float(x.get("t0", 0.0)) < float(y.get("t0", 0.0)))
	for k in list.size() - BODY_CAP:
		var it: Dictionary = list[k]
		if hud.inv_ui.cont == it:
			continue
		remove_interactable(it)

## Стрел в инвентаре тела стало меньше — убираем столько же торчащих
func sync_body_arrows(it: Dictionary) -> void:
	if String(it.get("kind", "")) != "body" or arrows == null:
		return
	var a = it.get("node")
	if a == null or not is_instance_valid(a):
		return
	arrows.sync_body(a, Inv.count(it["items"], "arrow"))

## Чем разделать тушу или рыбу: множитель добычи (0 — нечем). Лучший режущий инструмент из инвентаря
func cut_tool_k() -> float:
	var best := 0.0
	for id in CUT_TOOLS:
		if player.count(String(id)) > 0:
			best = maxf(best, float(CUT_TOOLS[id]))
	return best

const CUT_TOOLS := {"rock": 0.6, "stone_hatchet": 0.75, "stone_pickaxe": 0.6, "hatchet": 0.9, "pickaxe": 0.7, "machete": 1.0, "sword": 1.0}

## Разделать тушу: мясо, шкура, жир — в инвентарь туши (её можно потом обыскать)
func butcher_body(it: Dictionary) -> bool:
	var sp := String(it.get("butcher", ""))
	if sp == "":
		return false
	var k := cut_tool_k()
	if k <= 0.0:
		hud.message("Нечем разделать тушу — нужен булыжник, топор, мачете или меч", "warn")
		return false
	var got: Dictionary = Animal.butcher_yield(sp, k)
	var items: Array = it["items"]
	for id in got:
		Inv.add(items, String(id), int(got[id]))
	it["butcher"] = ""
	it["empty"] = false
	sfx.play("hit", 0.6)
	fx_net("blood", [it["pos"], Vector3.UP, 10, false])
	hud.message("Туша разделана: %s" % ", ".join(got.keys().map(func(x): return "%s ×%d" % [Items.item_name(String(x)), int(got[x])])), "good")
	if net.mode == "client":
		net.send_cont(it)
	else:
		world.mark(it)
	return true

## Игрок переложил вещи в ящике/печи: хозяин рассылает новое содержимое, клиент отправляет его хозяину
func net_container_edit(cont: Dictionary) -> void:
	if net.mode == "host":
		world.mark(cont)
	elif net.mode == "client" and cont.has("items"):
		net.send_cont(cont)

func on_container_changed(cont: Dictionary) -> void:
	if cont.get("type", "") != "container":
		return
	sync_body_arrows(cont)
	if not Inv.is_empty(cont["items"]):
		# сундук начали обыскивать — запускаем таймер обновления лута
		if float(cont.get("respawn", 0.0)) > 0.0 and not cont["empty"] and not cont.get("looted", false):
			cont["looted"] = true
			cont["timer"] = cont["respawn"]
		world.apply_container(cont)
		return
	if not cont.get("looted", false):
		cont["timer"] = cont.get("respawn", 0.0)
	cont["empty"] = true
	if cont.get("remove_on_empty", false):
		remove_interactable(cont)
		return
	# опустошённый ящик исчезает до обновления лута (в глуши — появится в другом месте)
	world.apply_container(cont)

func remove_interactable(it: Dictionary) -> void:
	if it.has("node") and is_instance_valid(it["node"]) and it["type"] != "bush":
		var nd = it["node"]
		if nd is Actor:
			# тело NPC убирают раньше, чем оно успело «лечь»: сначала выводим из списка NPC, потом удаляем
			(nd as Actor).removed = true
			actors.erase(nd)
		nd.queue_free()
	world.interactables.erase(it)
	it["removed"] = true
	world.mark(it)

## Клиент: хозяин сообщил, что объекта больше нет
func remove_local(it: Dictionary) -> void:
	if String(it["type"]) == "deploy":
		if it.get("lit", false):
			Deploy.set_lit(self, it, false, true)
		deploys.erase(it)
	remove_interactable(it)

## Игрок упал раненым
func on_player_downed() -> void:
	if hud.panel == "inventory" or hud.panel == "craft":
		hud.close_panel()
	revive_t = 0.0
	if net.mode != "":
		var who := player.last_attacker
		net.announce("%s тяжело ранен%s — подойдите и удерживайте [E], чтобы поднять!" % [net.my_name, (" (%s)" % who) if who != "" else ""], "warn")
	hud.message("Вы тяжело ранены! Убейте врага — второе дыхание поднимет вас на ноги%s." % (", или ждите помощи товарища или стражника" if has_rescuer() else ""), "warn")
	if player.count("medkit") > 0:
		hud.message("Удерживайте [E], чтобы подняться с аптечкой.", "info")

## Есть ли кому поднять раненого: живой и не раненый товарищ в сетевой игре
func has_rescuer() -> bool:
	# стражник-компаньон рядом тоже поднимет (0.16)
	var mc := my_companion()
	if mc != null and player != null and mc.dist_to(player.position) < 60.0:
		return true
	if net.mode == "":
		return false
	for pp in net.puppet_list():
		if pp.has_state and pp.alive and not pp.downed:
			return true
	return false

## Раненый товарищ прямо перед нами (в паре метров)
func revive_target():
	if net.mode == "" or player == null or not player.alive or player.downed:
		return null
	var eye := player.eye_pos()
	var fwd := player.forward()
	var best = null
	var bs := -INF
	for pp in net.puppet_list():
		if not (pp.has_state and pp.alive and pp.downed):
			continue
		var c: Vector3 = pp.chest_pos()
		var d := eye.distance_to(c)
		if d > 2.8:
			continue
		var dot := (c - eye).normalized().dot(fwd)
		if dot < 0.55 and d > 1.4:
			continue
		var sc := dot * 2.0 - d * 0.4
		if sc > bs:
			bs = sc
			best = pp
	return best

## Удержание E: поднять товарища; лёжа — подняться с аптечкой или сдаться
func _tick_holds(dt: float, input_active: bool) -> void:
	var holding := input_active and Input.is_action_pressed("interact")
	if autotest or (shots_dir != "" and test_hold):
		holding = test_hold
	if player.alive and player.downed:
		revive_t = 0.0
		if holding:
			player.hold_t += dt
			var med := player.count("medkit") > 0
			if med and player.hold_t >= SELF_REVIVE_TIME:
				player.take("medkit", 1)
				player.get_up(Player.DOWN_HP + 15.0, "Вы перевязали раны аптечкой и поднялись")
				if net.mode != "":
					net.send_stash()
			elif not med and player.hold_t >= GIVEUP_TIME:
				player.hold_t = 0.0
				player._die()
		else:
			player.hold_t = 0.0
		return
	var rt = revive_target()
	if rt == null or not holding:
		revive_t = 0.0
		revive_pid = -1
		return
	if revive_pid != rt.peer_id:
		revive_pid = rt.peer_id
		revive_t = 0.0
	revive_t += dt
	if revive_t >= REVIVE_TIME:
		revive_t = 0.0
		revive_pid = -1
		net.send_revive(rt.peer_id, net.my_name)
		hud.message("Вы подняли игрока %s" % rt.net_name, "good")

## Подсказка и полоска удержания для раненого/спасателя (пусто — обычная подсказка)
func hold_prompt() -> String:
	if player == null or not player.alive:
		return ""
	if player.downed:
		if player.count("medkit") > 0:
			return "[E] Удерживайте — подняться с аптечкой"
		return "[E] Удерживайте — сдаться"
	var rt = revive_target()
	if rt != null:
		return "[E] Удерживайте — поднять: %s" % rt.net_name
	return ""

## Сколько из нужного уже удержано (0..1), -1 — ничего не держим
func hold_progress() -> float:
	if player == null or not player.alive:
		return -1.0
	if player.downed:
		if player.hold_t <= 0.0:
			return -1.0
		return player.hold_t / (SELF_REVIVE_TIME if player.count("medkit") > 0 else GIVEUP_TIME)
	if revive_t <= 0.0:
		return -1.0
	return revive_t / REVIVE_TIME

func on_player_death() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.close_panel(true)
	var me := player
	if net.mode != "":
		_net_death()
		return
	await get_tree().create_timer(1.2).timeout
	# за это время могли загрузить сохранение (F9) — тогда экран смерти не нужен
	if player == null or player != me or player.alive:
		return
	hud.death_stats.text = "Вы продержались %d дн. и %d ч.\nЗомби убито: %d · Бандитов: %d · Спасено жителей: %d · Зверей: %d · Рыбы: %d" % [day - 1, int(hour), stats["zombies"], stats["bandits"], stats["rescued"], int(stats.get("animals", 0)), int(stats.get("fish", 0))]
	if player.sea_death:
		hud.death_stats.text = player.death_cause + ". Тело с вещами выбросило на берег.\n" + hud.death_stats.text
	elif player.death_cause != "":
		hud.death_stats.text = player.death_cause + ". Тело с вещами осталось на месте гибели.\n" + hud.death_stats.text
	hud.open_panel("death")

## Гибель в сетевой игре: все вещи остаются в рюкзаке на месте смерти (их может забрать кто угодно)
func _net_death() -> void:
	_drop_all_to_bag("Тело: %s" % net.my_name)
	var who := player.last_attacker
	if who != "":
		net.announce("%s погиб (%s)" % [net.my_name, who], "warn")
	else:
		net.announce("%s погиб" % net.my_name, "warn")
	net.send_stash()
	var me := player
	await get_tree().create_timer(1.2).timeout
	if player == null or player != me or player.alive:
		return
	hud.death_stats.text = "Ваши вещи остались на теле на месте гибели — успейте забрать их, пока это не сделал кто-то другой."
	if player.sea_death:
		hud.death_stats.text = player.death_cause + ". Тело с вещами выбросило на берег — успейте забрать их."
	elif player.death_cause != "":
		hud.death_stats.text = player.death_cause + ". " + hud.death_stats.text
	hud.open_panel("death")

## Все вещи игрока — в рюкзак на месте гибели
func _drop_all_to_bag(nm: String) -> Dictionary:
	var all: Array = []
	for arr in [player.belt, player.main, player.wear]:
		for st in arr:
			if st != null:
				all.append(st)
	var bag_items := Inv.make(maxi(12, all.size()))
	for i in all.size():
		bag_items[i] = all[i]
	player.main = Inv.make(24)
	player.belt = Inv.make(6)
	player.wear = Inv.make_wear()
	player.queue.clear()
	player.changed()
	# тело игрока остаётся лежать (0.18) — вещи в его инвентаре, даже если их не было
	return drop_bag(player.drop_pos(), bag_items, nm, "corpse")

## Спальное место принадлежит этому игроку или его команде (в одиночной игре — все)
func owns_spawn(d: Dictionary) -> bool:
	if net.mode == "":
		return true
	return net.can_use(String(d.get("owner", "")), net.my_name)

## Спальные места, на которых можно возродиться: [{nid, name, dist, left}], ближние к месту гибели — первыми
func spawn_points() -> Array:
	var res: Array = []
	if player == null:
		return res
	for d in deploys:
		if not Deploy.is_spawn(String(d["kind"])) or not owns_spawn(d):
			continue
		var nid := int(d.get("nid", -1))
		res.append({"nid": nid, "kind": String(d["kind"]), "name": String(d["name"]), "dist": (d["base"] as Vector3).distance_to(player.position),
			"left": maxf(0.0, float(spawn_cool.get(nid, 0.0)) - elapsed)})
	res.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
	return res

## Возрождение на спальнике или кровати. В одиночной игре вещи остаются в рюкзаке на месте гибели
func respawn_at(nid: int) -> void:
	if player == null or player.alive:
		return
	var d: Dictionary = {}
	for dd in deploys:
		if int(dd.get("nid", -1)) == nid and Deploy.is_spawn(String(dd["kind"])) and owns_spawn(dd):
			d = dd
			break
	if d.is_empty():
		hud.message("Этого спального места больше нет", "warn")
		hud.refresh_death()
		return
	if float(spawn_cool.get(nid, 0.0)) > elapsed:
		return
	var kind := String(d["kind"])
	if net.mode == "":
		_drop_all_to_bag("Ваше тело")
	var base: Vector3 = d["base"]
	var rot := float(d["rot"])
	# встаём рядом со спальным местом (сбоку), а не внутри него
	var side := Vector3(sin(rot), 0, cos(rot)) * ((Deploy.SIZES[kind] as Vector3).z * 0.5 + 0.45)
	var pos := base + side
	var hit := _ray(pos + Vector3(0, 2.0, 0), pos + Vector3(0, -2.0, 0), 1)
	pos.y = (hit["position"].y if not hit.is_empty() else maxf(base.y, world.h(pos.x, pos.z))) + 0.3
	spawn_cool[nid] = elapsed + float(Deploy.SPAWN_COOL[kind])
	_revive(pos)
	player.yaw = rot + PI
	hud.message("Вы проснулись: %s. Ваши вещи остались в рюкзаке там, где вы погибли." % String(d["name"]).to_lower(), "info")

## Оживить игрока в точке: немного здоровья, булыжник и бинт
func _revive(pos: Vector3) -> void:
	player.position = pos
	player.velocity = Vector3.ZERO
	player.alive = true
	player.downed = false
	player.downs = 0
	player.hp = 60.0
	player.food = maxf(player.food, 50.0)
	player.water = maxf(player.water, 50.0)
	player.stamina = 100.0
	player.air = 100.0
	player.last_attacker = ""
	player.death_cause = ""
	player.sea_death = false
	player.cure_poison()
	player.temp = 22.0
	player.shore_d = 0.0
	player.give("rock", 1, true)
	player.give("torch", 1, true)
	player.give("bandage", 1, true)
	player.sel = 0
	player.changed()
	hud.close_panel(true)
	if not autotest:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if net.mode != "":
		net.send_stash()

## Возрождение в сетевой игре: случайный берег, с собой только булыжник и бинт
func respawn_net() -> void:
	if player == null or player.alive:
		return
	var pos := Vector3.ZERO
	var ok := false
	for t in 60:
		var a := randf() * TAU
		var r := randf_range(Terrain.ISLAND_RADIUS * 0.55, Terrain.ISLAND_RADIUS * 1.05)
		var x := cos(a) * r
		var z := sin(a) * r
		var hh := world.h(x, z)
		if hh > 0.4 and hh < 4.0 and world.near_monument(x, z, 6.0).is_empty():
			pos = Vector3(x, hh + 0.3, z)
			ok = true
			break
	if not ok:
		var wreck: Dictionary = world.monuments_of("wreck")[0]
		var sp: Vector3 = wreck.get("spawn", Vector3(wreck["x"], 2, wreck["z"]))
		pos = Vector3(sp.x, world.h(sp.x, sp.z) + 0.3, sp.z)
	_revive(pos)
	hud.message("Вы очнулись на берегу. Ваш рюкзак остался там, где вы погибли.", "info")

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
		if it["type"] == "container" and it.has("uid") and it["empty"]:
			continue
		var s := _score(p, eye, fwd, 2.6)
		if s > bs and not blocked_view(eye, p, it.get("node")):
			bs = s
			best = it
	for a in actors:
		if is_instance_valid(a) and a.alive and not a.removed and a.is_interactable() and a.dist_to(eye) < 4.0:
			var s := _score(a.chest_pos(), eye, fwd, 3.0)
			if s > bs and not blocked_view(eye, a.chest_pos(), a):
				bs = s
				best = a
	# 0.27: другой игрок — позвать в команду
	if net.mode != "":
		for pp in net.puppet_list():
			if pp.has_state and pp.alive and not pp.downed and not net.is_mate(pp) and pp.position.distance_to(eye) < 4.0:
				var s3 := _score(pp.chest_pos(), eye, fwd, 3.2)
				if s3 > bs and not blocked_view(eye, pp.chest_pos(), pp):
					bs = s3
					best = pp
	# 0.25: стулья, скамьи, кресла — у них приоритет ниже ящиков и людей рядом
	if not player.seated() and not player.riding():
		for st in world.seats:
			var sp: Vector3 = st["pos"]
			if absf(sp.x - eye.x) > 3.0 or absf(sp.z - eye.z) > 3.0 or absf(sp.y - eye.y) > 3.0:
				continue
			var s2 := _score(sp, eye, fwd, 2.4) - 0.35
			if s2 > bs and not blocked_view(eye, sp):
				bs = s2
				best = st
	return best

## Есть ли между глазом и точкой стена: сквозь постройки (и стены монументов) нельзя бить,
## подбирать и открывать. Свой коллайдер цели не считается; у построек допуск 10 см, у прочего — 60 см
## (ящик или куст ловят луч чуть раньше своей середины).
func blocked_view(eye: Vector3, p: Vector3, target = null) -> bool:
	var d := eye.distance_to(p)
	if d < 0.3:
		return false
	var r := _ray(eye, p, 1)
	if r.is_empty():
		return false
	var col = r["collider"]
	var hd := eye.distance_to(r["position"])
	if col is Node and target is Node and is_instance_valid(target):
		var n: Node = col
		for i in 4:
			if n == null:
				break
			if n == target or (target as Node).is_ancestor_of(n):
				return false
			n = n.get_parent()
	if col is Node and (col as Node).has_meta("build"):
		return hd < d - 0.1
	return hd < d - 0.6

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
	if it is NetPlayer:
		if net.has_invite() and net.invite_from == String(it.net_name):
			return "[E] Вступить в команду %s" % it.net_name
		if net.team_of(String(it.net_name)) != 0:
			return "%s — в другой команде" % it.net_name
		return "[E] Позвать в команду: %s" % it.net_name
	if it is Trader:
		return "[E] Торговать: %s" % it.display_name
	if it is Villager:
		if it.is_captive():
			return "[E] Освободить пленника (%s)" % it.display_name
		return "[E] Поговорить: %s (задания, репутация)" % it.display_name
	if it is Companion:
		return "[E] %s: %s" % [it.title, "за мной" if it.mode == "stay" else "стой здесь"]
	match String(it["type"]):
		"container":
			if String(it.get("butcher", "")) != "":
				if cut_tool_k() <= 0.0:
					return "%s — нечем разделать (нужен булыжник, топор, мачете или меч)" % it["name"]
				return "[E] Разделать: %s" % String(it["name"]).to_lower()
			if bool(it.get("sealed", false)):
				return "%s запечатан: тяжёлую крышку не сдвинуть. Перед ним — три жаровни со знаками" % it["name"]
			if it.has("hack") and int(it["hack_state"]) < 2 and not it["empty"]:
				if int(it["hack_state"]) == 1:
					return "%s — идёт взлом, ещё %d с" % [it["name"], ceili(float(it["hack_t"]))]
				return "[E] Взломать замок: %s (%d с, на шум придут мародёры)" % [it["name"], int(it["hack"])]
			if it["empty"] or Inv.is_empty(it["items"]):
				return "%s — пусто" % it["name"]
			if String(it.get("kind", "")) == "coconuts":
				return "[E] Подобрать: кокосы ×%d" % Inv.count(it["items"], "coconut")
			return "[E] Обыскать: %s" % it["name"]
		"mondoor", "switch":
			return mon_prompt(it)
		"story":
			return story.prompt(it)
		"cave_note":
			return "[E] Прочитать: %s" % String(it["name"]).to_lower()
		"cave_brazier":
			return Caves.brazier_prompt(self, it)
		"seat":
			return "[E] Сесть: %s" % String(it["name"])
		"plant":
			return "[E] Собрать: %s" % it["name"]
		"collect":
			if String(it.get("kind", "")) == "oil_seep":
				return "[E] Набрать нефть: %s" % String(it["name"]).to_lower()
			if it.get("grown", false):
				return "[E] Собрать: %s" % String(it["name"]).to_lower()
			return "[E] Подобрать: %s" % it["name"]
		"deploy":
			match String(it["kind"]):
				"box":
					return "[E] Открыть: %s" % it["name"]
				"furnace":
					return "[E] Печь%s" % (" — горит" if it.get("lit", false) else "")
				"campfire":
					return "[E] Костёр%s" % (" — горит" if it.get("lit", false) else "")
				"wall_lamp":
					return "[E] Светильник — %s" % ("горит" if it.get("lit", false) else ("погашен" if Inv.count(it["items"], "lamp_oil") > 0 else "заправьте ламповым маслом"))
				"cupboard":
					if Deploy.cup_has_res(it):
						return "[E] Шкаф строителя — чинит дом в радиусе %d м" % int(Deploy.CUP_R)
					return "[E] Шкаф строителя — пуст: положите дерево, камень или металл"
				"raft", "motor_boat":
					var rd := String(it.get("rider", ""))
					if rd != "":
						return "%s — правит %s" % [it["name"], rd]
					var bhp := roundi(float(it.get("hp", 0.0)) / float(Deploy.BOAT_HP[String(it["kind"])]) * 100.0)
					return "[E] Сесть: %s (%d%%%s)" % [String(it["name"]).to_lower(), bhp,
						(", топливо %d с" % ceili(float(it.get("fuel", 0.0)))) if String(it["kind"]) == "motor_boat" else ""]
				"car", "motorbike":
					var vr := String(it.get("rider", ""))
					if vr != "":
						return "%s — за рулём %s" % [it["name"], vr]
					var vhp := roundi(float(it.get("hp", 0.0)) / Deploy.ride_hp(String(it["kind"])) * 100.0)
					return "[E] Сесть за руль: %s (%d%%, бензин %d с)%s" % [String(it["name"]).to_lower(), vhp, ceili(float(it.get("fuel", 0.0))),
						" · киянкой — ремонт" if vhp < 100 else ""]
				"refinery":
					return "[E] Перегонный куб%s" % (" — работает" if it.get("lit", false) else " — нефть в бензин")
				"pumpjack":
					return "[E] Нефтекачалка — нефти: %d%s" % [Inv.count(it["items"], "crude_oil"), "" if bool(it.get("oil_ok", true)) else " (нефти под ней нет)"]
				"rain_barrel":
					return "[E] Бочка для дождя — воды: %d" % Inv.count(it["items"], "water")
				"planter":
					return Farm.prompt(it)
				"composter":
					return "[E] Компостер — компоста: %d" % Inv.count(it["items"], "compost")
				"crystal_lamp":
					return "[E] Забрать: хрустальный светильник (светит сам, без масла)"
				"mirror":
					return "[E] Зеркало — сменить внешность"
				"sleeping_bag", "bed":
					if not owns_spawn(it):
						return "%s игрока %s" % [it["name"], it["owner"]]
					return "[E] Подобрать: %s (место возрождения)" % String(it["name"]).to_lower()
				_:
					return "[E] %s — крафт" % it["name"]
		"pickup":
			return "[E] Подобрать: %s" % it["name"]
		"bush":
			return "[E] Собрать ягоды"
		"door":
			var lk := String(it["lock"])
			if not net.can_use(lk, net.my_name):
				return "Дверь заперта (%s)" % lk
			return "[E] %s дверь" % ("Закрыть" if it["open"] else "Открыть")
	return ""

func interact() -> void:
	interact_with(find_interact())

## Действие с объектом (E): торговец, житель, ящик, растение, дверь…
func interact_with(it) -> void:
	if it == null:
		return
	if it is NetPlayer:
		var nm := String(it.net_name)
		if net.has_invite() and net.invite_from == nm:
			net.team_request("accept", nm)
			net.invite_from = ""
		elif net.team_of(nm) == 0:
			net.team_request("invite", nm)
		return
	if it is Trader:
		hud.open_trade(it)
		return
	if it is Companion:
		if net.mode == "client":
			net.send_order(it)
			it.mode = "follow" if it.mode == "stay" else "stay"
			hud.message("%s: «%s»" % [it.display_name, "Стою здесь." if it.mode == "stay" else "Иду за тобой."], "info")
			return
		hud.message(it.order(), "info")
		return
	if it is Villager and not it.is_captive():
		var vt := village_at(it.position, 90.0)
		if vt.is_empty():
			return
		if net.mode != "client":
			it.talk()
		hud.open_village(vt, it.display_name)
		return
	if it is Villager:
		if net.mode == "client":
			net.send_free(it)
			return
		var res := free_villager(it)
		give_got(res["got"], "coin")
		hud.message(res["msg"], "good")
		quests.on_rescue(String(res["v"]))
		return
	match String(it["type"]):
		"mondoor", "switch":
			_mon_use(it)
		"story":
			story.use(it)
		"cave_note":
			hud.show_note(String(it["title"]), String(it["text"]))
		"cave_brazier":
			Caves.use_brazier(self, it)
		"seat":
			player.sit_on(it)
		"container":
			if String(it.get("butcher", "")) != "":
				if cut_tool_k() <= 0.0:
					butcher_body(it)
					return
				if net.busy_by_other(it) != "":
					_open_busy_check(it)
					return
				butcher_body(it)
			if bool(it.get("sealed", false)):
				hud.message("Крышка алтаря не поддаётся. Может, дело в жаровнях перед ним?", "info")
				return
			if it.has("hack") and int(it["hack_state"]) < 2 and not it["empty"]:
				_mon_use(it)
				return
			if it["empty"] or Inv.is_empty(it["items"]):
				if float(it.get("respawn", 0.0)) > 0.0 and net.mode != "client":
					hud.message("Пусто. Новый лут появится примерно через %d мин." % maxi(1, ceili(float(it["timer"]) / 60.0)), "info")
				else:
					hud.message("Пусто.", "info")
				return
			if not _open_busy_check(it):
				return
			hud.open_loot(it)
			if String(it.get("kind", "")) == "coconuts":
				# кокосы с земли подбираются сразу, без окна обыска
				hud.loot_all()
				if hud.panel != "":
					hud.close_panel(true)
		"plant", "collect", "bush", "pickup":
			_take_or_request(it)
		"door":
			build_op(it, "toggle", "")
		"deploy":
			if Deploy.is_ride(String(it["kind"])):
				player.mount(it)
			elif String(it["kind"]).begins_with("workbench"):
				hud.open_craft(it)
			elif Farm.is_planter(String(it["kind"])):
				hud.open_farm(it)
			elif Deploy.is_spawn(String(it["kind"])):
				if owns_spawn(it):
					pickup_deploy(it)
			elif String(it["kind"]) == "crystal_lamp":
				pickup_deploy(it)
			elif String(it["kind"]) == "mirror":
				hud.open_char("mirror")
			else:
				if not _open_busy_check(it):
					return
				hud.open_loot(it)

# ---------------- монументы: двери с картами, рубильники, взлом ----------------
var _mon_objs = null      # интерактивные объекты монументов (двери, рубильники, запертые ящики)
var _mon_dir_t := 0.0

func mon_prompt(it: Dictionary) -> String:
	if String(it["type"]) == "switch":
		var on := bool(it["on"])
		if String(it["kind"]) == "generator":
			if on:
				return "Генератор работает — питание ещё %d с" % ceili(float(it["timer"]))
			return "[E] Запустить генератор (питание дверей на 5 мин; шум привлечёт мародёров)"
		return "[E] %s: %s" % [it["name"], "погасить" if on else "зажечь"]
	if it.has("exit_of"):
		var d: Dictionary = it["exit_of"]
		return "Дверь открыта" if bool(d["open"]) else "[E] Кнопка выхода — открыть дверь"
	if bool(it["open"]):
		return "%s открыта · закроется через %d с" % [it["name"], ceili(float(it["timer"]))]
	var need := String(it["need"])
	var cn := String(Monuments.CARD_NAMES.get(need, need))
	if not Monuments.door_powered(it):
		return "%s — считыватель без питания (запусти генератор)" % it["name"]
	if player.count(need) <= 0:
		return "%s заперта — нужна %s" % [it["name"], cn]
	return "[E] %s: приложить %s" % [it["name"], cn]

## Игрок нажал E у двери / рубильника / запертого ящика монумента
func _mon_use(it: Dictionary) -> void:
	var card := ""
	if String(it["type"]) == "mondoor" and not it.has("exit_of"):
		var need := String(it["need"])
		if bool(it["open"]):
			return
		if not Monuments.door_powered(it):
			hud.message("Считыватель без питания — найди и запусти генератор.", "warn")
			return
		if player.count(need) <= 0:
			hud.message("Нужна %s." % String(Monuments.CARD_NAMES.get(need, need)), "warn")
			return
		card = need
	if net.mode == "client":
		if card != "":
			player.take(card, 1)
		net.send_monop(it, card)
		return
	var r := mon_op(it, player, card != "")
	if card != "" and bool(r.get("used", false)):
		player.take(card, 1)
	if String(r.get("msg", "")) != "":
		hud.message(String(r["msg"]), String(r.get("kind", "info")))

## Действие у хозяина (или в одиночной игре). who — кто нажал; card — карта у него есть (и будет отдана при used)
func mon_op(it: Dictionary, who, card: bool) -> Dictionary:
	match String(it["type"]):
		"mondoor":
			var d: Dictionary = it.get("exit_of", it)
			if bool(d["open"]):
				return {"msg": "Дверь уже открыта"}
			var by_card := not it.has("exit_of")
			if by_card:
				if not Monuments.door_powered(d):
					return {"msg": "Считыватель без питания — запусти генератор", "kind": "warn"}
				if not card:
					return {"msg": "Нужна %s" % String(Monuments.CARD_NAMES.get(String(d["need"]), "ключ-карта")), "kind": "warn"}
			d["open"] = true
			d["timer"] = Monuments.DOOR_OPEN_TIME
			Monuments.apply_door(d)
			world.mark(d)
			sound_at("door_open", d["center"], 0.05)
			sound_at("click", d["pos"], 0.08, 0.7)
			if by_card:
				return {"msg": "Карта принята — %s открыта на 10 минут" % String(d["name"]).to_lower(), "kind": "good", "used": true}
			return {"msg": "Дверь открыта"}
		"switch":
			if String(it["kind"]) == "generator":
				if bool(it["on"]):
					return {"msg": "Генератор уже работает (ещё %d с)" % ceili(float(it["timer"]))}
				it["on"] = true
				it["timer"] = 300.0
				Monuments.apply_switch(it)
				world.mark(it)
				sound_at("rise", it["pos"], 0.03)
				_mon_raid(it["pos"], 2, who)
				return {"msg": "Генератор запущен: питание есть на 5 минут. Шум услышали мародёры!", "kind": "warn"}
			it["on"] = not bool(it["on"])
			Monuments.apply_switch(it)
			world.mark(it)
			sound_at("click", it["pos"], 0.05)
			return {"msg": "%s %s" % [it["name"], "зажжён" if it["on"] else "погашен"], "kind": "info"}
		"container":
			if not it.has("hack"):
				return {}
			if int(it["hack_state"]) == 1:
				return {"msg": "Идёт взлом — ещё %d с" % ceili(float(it["hack_t"]))}
			if int(it["hack_state"]) == 0:
				it["hack_state"] = 1
				it["hack_t"] = float(it["hack"])
				it["hack_wave"] = 0
				world.mark(it)
				sound_at("tick", it["pos"], 0.05)
				_mon_raid(it["pos"], 3, who)
				return {"msg": "Взлом начат: %d с. Держи оборону — мародёры уже идут!" % int(it["hack"]), "kind": "warn"}
	return {}

## Отряд мародёров идёт к точке монумента и нападает на игрока
func _mon_raid(at: Vector3, n: int, tgt) -> void:
	var made := 0
	for t in 30:
		if made >= n:
			break
		var a := randf() * TAU
		var dd := randf_range(30.0, 42.0)
		var x := at.x + cos(a) * dd
		var z := at.z + sin(a) * dd
		var hh := world.h(x, z)
		if hh < 0.8 or nearest_player_dist(Vector3(x, 0, z)) < 22.0:
			continue
		var b := _spawn_post_bandit(Vector3(x, hh, z), at)
		if tgt != null and is_instance_valid(tgt):
			b.target = tgt
			b.alert_t = 90.0
		made += 1

func _spawn_post_bandit(pos: Vector3, post: Vector3) -> Bandit:
	var b := Bandit.new()
	b.setup_bandit(self, pos, null, post)
	b.mon_post = true
	b.title = "Мародёр"
	b.max_hp *= 1.3
	b.hp = b.max_hp
	actors.append(b)
	return b

## Таймеры: дверь закрывается сама, генератор глохнет, идёт взлом (переходы — только у хозяина)
func _mon_tick(dt: float, authority: bool) -> void:
	if _mon_objs == null:
		_mon_objs = []
		for it in world.interactables:
			var tp := String(it["type"])
			if (tp == "mondoor" and not it.has("exit_of")) or tp == "switch" or it.has("hack"):
				_mon_objs.append(it)
	for it in _mon_objs:
		match String(it["type"]):
			"mondoor":
				if not bool(it["open"]):
					continue
				it["timer"] = maxf(0.0, float(it["timer"]) - dt)
				if authority and float(it["timer"]) <= 0.0:
					# в проёме кто-то стоит — подождём
					var c: Vector3 = it["center"]
					var busy := false
					for p in all_players():
						if p.alive and Vector2(p.position.x - c.x, p.position.z - c.z).length() < 1.1:
							busy = true
					if busy:
						it["timer"] = 2.0
						continue
					it["open"] = false
					Monuments.apply_door(it)
					world.mark(it)
					sound_at("door_close", c, 0.05)
			"switch":
				if not bool(it["on"]) or String(it["kind"]) != "generator":
					continue
				it["timer"] = maxf(0.0, float(it["timer"]) - dt)
				if authority and float(it["timer"]) <= 0.0:
					it["on"] = false
					Monuments.apply_switch(it)
					world.mark(it)
			"container":
				if int(it["hack_state"]) != 1:
					continue
				it["hack_t"] = maxf(0.0, float(it["hack_t"]) - dt)
				if not authority:
					continue
				if int(it.get("hack_wave", 0)) == 0 and float(it["hack_t"]) < float(it["hack"]) * 0.5:
					it["hack_wave"] = 1
					_mon_raid(it["pos"], 2, nearest_player(it["pos"], 80.0))
					if net.mode != "":
						net.announce("К взламываемому ящику идёт вторая волна мародёров!", "warn")
					else:
						hud.message("К ящику идёт вторая волна мародёров!", "warn")
				if float(it["hack_t"]) <= 0.0:
					it["hack_state"] = 2
					world.mark(it)
					sound_at("open", it["pos"], 0.05)
					if net.mode != "":
						net.announce("%s взломан!" % it["name"], "good")
					else:
						hud.message("%s взломан — забирай добычу!" % it["name"], "good")

## Жизнь монументов (у хозяина): мародёры на постах, мертвецы из могил у руин ночью
func _mon_director(dt: float) -> void:
	_mon_dir_t -= dt
	if _mon_dir_t > 0.0:
		return
	_mon_dir_t = 4.0
	for a in actors:
		if a is Bandit and a.mon_post and a.alive and nearest_player_dist(a.position) > 230.0:
			a.remove()
	for m in world.monuments:
		var c := Vector3(m["x"], m["baseY"], m["z"])
		var pd := nearest_player_dist(c)
		if m.has("graves") and is_night() and pd < 32.0:
			var near := 0
			for a in actors:
				if a is Zombie and a.alive and a.position.distance_to(c) < 40.0:
					near += 1
			if near < 3 and randf() < 0.45:
				var gl: Array = m["graves"]
				var gp: Vector3 = gl[randi() % gl.size()]
				var zb := Zombie.new()
				zb.setup_zombie(self, gp, day)
				actors.append(zb)
				sound_at("groan", gp, 0.04)
		if m.has("guards") and not is_same(m, base_mon) and pd > 75.0 and pd < 170.0 and elapsed > float(m.get("guard_t", 0.0)):
			var alive := 0
			for a in actors:
				if a is Bandit and a.mon_post and a.alive and a.guard_pos is Vector3 and (a.guard_pos as Vector3).distance_to(c) < 30.0:
					alive += 1
			if alive == 0:
				m["guard_t"] = elapsed + 480.0
				for gp in m["guards"]:
					_spawn_post_bandit(gp, gp)

## Сетевая игра: ящик одновременно обыскивает только один игрок
func _open_busy_check(it: Dictionary) -> bool:
	var who := net.busy_by_other(it)
	if who != "":
		hud.message("%s уже обыскивает это" % who, "warn")
		return false
	net.set_busy(it, true)
	return true

## Освобождение пленника: награда тому, кто открыл клетку
func free_villager(vl) -> Dictionary:
	vl.free_captive()
	stats["rescued"] += 1
	var reward := randi_range(12, 29)
	var bonus: String = ["bandage", "canned", "water", "ammo_pistol"][randi() % 4]
	var got := {"scrap": reward}
	got[bonus] = 6 if bonus == "ammo_pistol" else 1
	var vn := String((vl.village as Dictionary).get("villageName", "")) if vl.village is Dictionary else ""
	return {"got": got, "v": vn, "msg": "%s: «Спасибо, что освободил! Возьми это.» (+%d ⚙, %s)" % [vl.display_name, reward, Items.item_name(bonus)]}

# ---------------- задания, репутация, стражник-компаньон (0.16) ----------------
## Деревня, в радиусе r от которой точка p (или {})
func village_at(p: Vector3, r: float) -> Dictionary:
	if world == null:
		return {}
	var best: Dictionary = {}
	var bd := r
	for v in world.monuments_of("village"):
		var d := Vector2(float(v["x"]) - p.x, float(v["z"]) - p.z).length()
		if d < bd:
			bd = d
			best = v
	return best

func village_name(v: Dictionary) -> String:
	return String(v.get("villageName", "Деревня"))

## Игрок по имени: в одиночной игре — всегда свой; у хозяина — свой или гость; иначе null
func player_by_name(nm: String):
	if player != null and (net.mode == "" or nm == net.my_name):
		return player
	if net.mode == "host":
		for pp in net.puppet_list():
			if is_instance_valid(pp) and pp is NetPlayer and String(net.players.get(pp.peer_id, {}).get("name", "")) == nm:
				return pp
	return null

## Стражник игрока по имени (у хозяина и в одиночной игре)
func companion_of(nm: String) -> Companion:
	for a in actors:
		if is_instance_valid(a) and a is Companion and a.alive and not a.removed and (a.owner_name == nm or net.mode == "") and not a.net_puppet:
			return a
	return null

## Есть ли у меня стражник (у гостя — марионетка с пометкой «мой»)
func my_companion() -> Companion:
	for a in actors:
		if is_instance_valid(a) and a is Companion and a.alive and not a.removed:
			if a.net_puppet and a.own_puppet:
				return a
			if not a.net_puppet and (net.mode == "" or a.owner_name == net.my_name):
				return a
	return null

## Нанять стражника (хозяин или одиночная игра). Возвращает "" или причину отказа
func spawn_companion(owner: String, vname: String, wid: String, near: Vector3) -> String:
	if companion_of(owner) != null:
		return "У вас уже есть стражник"
	var v := {}
	for vv in world.monuments_of("village"):
		if village_name(vv) == vname:
			v = vv
	var c := Companion.new()
	var a := randf() * TAU
	var p := near + Vector3(cos(a), 0, sin(a)) * 2.0
	if not v.is_empty() and Vector2(near.x - float(v["x"]), near.z - float(v["z"])).length() > 120.0:
		p = Vector3(float(v["x"]), 0, float(v["z"]))
	c.setup_companion(self, p, wid, owner, String(Villager.NAMES[randi() % Villager.NAMES.size()]), vname)
	actors.append(c)
	return ""

## Стражник поднял раненого хозяина
func companion_revive(c: Companion, L) -> void:
	if L == player:
		player.get_up(Player.DOWN_HP, "")
		hud.message("%s поднял вас на ноги!" % c.title, "good")
	elif L is NetPlayer:
		net.send_revive(L.peer_id, c.title)

## Ключи цели для заданий: зомби/громила, бандит/главарь, вид зверя
func kill_keys(actor) -> Array:
	match String(actor.faction):
		"zombie":
			return ["zombie", "brute"] if bool(actor.get("brute")) else ["zombie"]
		"bandit":
			return ["bandit", "boss"] if bool(actor.get("boss")) else ["bandit"]
		"animal":
			return [String(actor.get("species"))]
	return []

# ---------------- постройки ----------------
## Можно ли поставить предмет: его прямоугольник (с поворотом) не задевает другие предметы, стены, людей и игрока
func deploy_space_free(pos: Vector3, kind: String, remote: bool = false, rot: float = 0.0) -> bool:
	return deploy_block_reason(pos, kind, remote, rot) == ""

func deploy_block_reason(pos: Vector3, kind: String, remote: bool = false, rot: float = 0.0) -> String:
	if Deploy.is_lamp(kind):
		# светильник висит на стене: мешают только другие светильники рядом
		for d in deploys:
			if Deploy.is_lamp(String(d["kind"])) and (d["base"] as Vector3).distance_to(pos) < 0.6:
				return "Мешает: другой светильник"
		return ""
	var half := Deploy.half_size(kind)
	var hgt: float = (Deploy.SIZES[kind] as Vector3).y
	var c2 := Vector2(pos.x, pos.z)
	var gap := Vector2(0.04, 0.04)      # щёлочка между предметами
	for d in deploys:
		var db: Vector3 = d["base"]
		var dk := String(d["kind"])
		# машины длинные: с ними пересечение возможно и дальше трёх метров между центрами
		if c2.distance_to(Vector2(db.x, db.z)) > maxf(3.0, half.length() + Deploy.half_size(dk).length() + 0.1):
			continue
		var dh: float = (Deploy.SIZES[dk] as Vector3).y
		if db.y + dh <= pos.y + 0.05 or pos.y + hgt <= db.y + 0.05:
			continue      # на другом этаже
		if Deploy.rects_overlap(c2, half + gap, rot, Vector2(db.x, db.z), Deploy.half_size(dk), float(d["rot"])):
			return "Мешает: %s" % String(d["name"]).to_lower()
	if not remote and absf(player.position.y - pos.y) < 1.6:
		# игрок не должен оказаться внутри (капсула ~0.35 м)
		var lp: Vector3 = Basis(Vector3.UP, rot).inverse() * (player.position - pos)
		if absf(lp.x) < half.x + 0.3 and absf(lp.z) < half.y + 0.3:
			return "Отойдите — вы стоите на этом месте"
	if Building.blocks_deploy(self, pos, rot, half, hgt):
		return "Мешает стена"
	for a in actors:
		if is_instance_valid(a) and a.alive and absf(a.position.y - pos.y) < 1.6:
			var la: Vector3 = Basis(Vector3.UP, rot).inverse() * (a.position - pos)
			if absf(la.x) < half.x + 0.35 and absf(la.z) < half.y + 0.35:
				return "Мешает: %s" % String(a.display_name if a.display_name != "" else "кто-то")
	return ""

## remote — ставит другой игрок (у хозяина): без звука и сообщения
## owner — кто поставил (для спальников: возрождаться на нём может только хозяин)
func place_deploy(kind: String, pos: Vector3, rot: float, remote: bool = false, owner: String = "") -> bool:
	if not deploy_space_free(pos, kind, remote, rot):
		return false
	if net.mode == "client":
		net.send_deploy(kind, pos, rot)
		sfx.play("place")
		return true
	var d := spawn_deploy_local(kind, pos, rot)
	d["owner"] = owner if owner != "" else net.my_name
	net.on_new_deploy(d)
	if not remote:
		sfx.play("place")
		if Deploy.is_spawn(kind):
			hud.message("Установлено: %s — теперь после смерти можно очнуться здесь" % d["name"], "good")
		else:
			hud.message("Установлено: %s" % d["name"], "good")
	return true

func spawn_deploy_local(kind: String, pos: Vector3, rot: float, nid: int = -1) -> Dictionary:
	var d := Deploy.spawn(self, kind, pos, rot)
	d["nid"] = nid if nid >= 0 else new_nid()
	d["owner"] = ""
	if nid >= next_nid:
		next_nid = nid
	deploys.append(d)
	world.interactables.append(d)
	return d

# ---------------- строительство (Building) ----------------
## Поставить деталь (стоимость игрок уже заплатил). У клиента — запрос хозяину
func place_build(piece: String, pos: Vector3, rot: float) -> void:
	sfx.play("place")
	if net.mode == "client":
		net.send_build(piece, pos, rot)
		return
	var b := Building.spawn(self, {"piece": piece, "pos": pos, "rot": rot, "owner": net.my_name})
	net.on_build_add(b)

## Действие с деталью (улучшить, починить, повернуть, снести, открыть дверь…). paid — что вернуть при отказе
func build_op(b: Dictionary, op: String, arg: Variant, paid: Dictionary = {}) -> void:
	if net.mode == "client":
		net.send_build_op(int(b["nid"]), op, arg, paid)
		return
	var err := Building.apply_op(self, b, op, arg, net.my_name)
	if err != "":
		if op != "damage":
			hud.message(err, "warn")
		if not paid.is_empty():
			give_got(paid, "")

## NPC (люди) открывают незапертую дверь у себя на пути; через пару секунд она закрывается сама (хозяин)
func npc_try_door(a: Actor, ang: float) -> void:
	if builds.is_empty() or net.mode == "client" or client_world:
		return
	var from := a.position + Vector3(0, 1.0, 0)
	var r := _ray(from, from + Vector3(sin(ang), 0, cos(ang)) * 1.7, 1)
	if r.is_empty():
		return
	var col = r["collider"]
	if not (col is Node) or not (col as Node).has_meta("build"):
		return
	var b: Dictionary = (col as Node).get_meta("build")
	if b.get("removed", false) or String(b["piece"]) != "door" or bool(b["open"]) or String(b["lock"]) != "":
		return
	if Building.apply_op(self, b, "toggle", "", "") != "":
		return
	for e in npc_doors:
		if is_same(e[0], b):
			e[1] = elapsed + 2.5
			return
	npc_doors.append([b, elapsed + 2.5])

func _tick_npc_doors() -> void:
	for i in range(npc_doors.size() - 1, -1, -1):
		var e: Array = npc_doors[i]
		var b: Dictionary = e[0]
		if b.get("removed", false) or not bool(b["open"]):
			npc_doors.remove_at(i)
			continue
		if elapsed < float(e[1]):
			continue
		# не захлопываем дверь, пока кто-то стоит в проёме
		var dp: Vector3 = b["pos"]
		var busy: bool = player != null and player.alive and Vector2(player.position.x - dp.x, player.position.z - dp.z).length() < 1.8
		for a in actors:
			if busy:
				break
			if is_instance_valid(a) and a.alive and Vector2(a.position.x - dp.x, a.position.z - dp.z).length() < 1.8:
				busy = true
		if busy:
			e[1] = elapsed + 1.0
			continue
		npc_doors.remove_at(i)
		if String(b["lock"]) == "":
			Building.apply_op(self, b, "toggle", "", "")

## Урон постройке от мертвецов (хозяин). Своя таблица осады (Building.SIEGE): дерево держит обычных
## зомби почти всю ночь, камень ломает только громила. Звук удара по материалу, треск на последних
## трети прочности и предупреждение хозяину дома.
var _siege_msg_t := 0.0
## from — откуда бьют (для сильной и слабой стороны стены, см. Building.side_k); null — не учитывать
func damage_build(b: Dictionary, amount: float, brute: bool = false, who_txt: String = "", from = null) -> void:
	if b.get("removed", false):
		return
	var k := Building.siege_k(b) * (Building.BRUTE_SIEGE if brute else 1.0) * Building.side_k(self, b, from)
	var mx := Building.max_hp(String(b["piece"]), String(b["tier"]))
	var before := float(b["hp"])
	var pos: Vector3 = b.get("pos", b["base"])
	var stone := Building.is_stone_like(b)
	sound_at("hit_stone" if stone else "hit_wood", pos, 0.06, 1.0 if brute else 0.7)
	fx_net("dirt", [pos + Vector3(0, 0.8, 0), 6 if brute else 3])
	Building.apply_op(self, b, "damage", amount * k, "")
	if b.get("removed", false):
		return
	var after := float(b["hp"])
	if after < mx * 0.35 and before >= mx * 0.35:
		sound_at("crack", pos, 0.05)
	if elapsed > _siege_msg_t and nearest_player_dist(pos) < 90.0:
		_siege_msg_t = elapsed + 25.0
		var who := who_txt if who_txt != "" else ("Громила ломает" if brute else "Мертвецы ломают")
		var txt := "%s постройку: %s (%s), прочность %d%%" % [who, Building.piece_name(b), Building.tier_name(String(b["tier"])) if Building.has_tier(String(b["piece"])) else ("дверь" if String(b["piece"]) == "door" else "колья"), int(100.0 * after / mx)]
		if net.mode == "host":
			net.announce(txt, "warn")
		else:
			hud.message(txt, "warn")

## Ближайшая деталь дома в радиусе r (по горизонтали)
func nearest_build(p: Vector3, r: float) -> Dictionary:
	var best: Dictionary = {}
	var bd := r * r
	for b in builds:
		if b.get("removed", false):
			continue
		var q: Vector3 = b.get("pos", b["base"])
		var d := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
		if d < bd:
			bd = d
			best = b
	return best

func builds_near(p: Vector3, r: float) -> int:
	var n := 0
	for b in builds:
		if b.get("removed", false):
			continue
		var q: Vector3 = b.get("pos", b["base"])
		if Vector2(q.x - p.x, q.z - p.z).length() < r:
			n += 1
	return n

## Центр базы игроков: деталь с наибольшим числом соседей в 20 м и среднее их положение.
## null — построек нет
func base_center():
	var list: Array = builds.filter(func(b): return not b.get("removed", false))
	if list.is_empty():
		return null
	var step := maxi(1, floori(list.size() / 120.0))
	var best_n := -1
	var best_c := Vector3.ZERO
	for i in range(0, list.size(), step):
		var q: Vector3 = list[i].get("pos", list[i]["base"])
		var n := 0
		var sum := Vector3.ZERO
		for b in list:
			var q2: Vector3 = b.get("pos", b["base"])
			if Vector2(q2.x - q.x, q2.z - q.z).length() < 20.0:
				n += 1
				sum += q2
		if n > best_n:
			best_n = n
			best_c = sum / float(n)
	best_c.y = world.h(best_c.x, best_c.z)
	return best_c

## Постройка между NPC и его целью (зомби ломают стены)
func build_in_way(a: Actor, target: Vector3) -> Dictionary:
	if builds.is_empty():
		return {}
	var dir := Vector3(target.x - a.position.x, 0, target.z - a.position.z)
	if dir.length() < 0.1:
		return {}
	var from := a.position + Vector3(0, 1.0, 0)
	var r := _ray(from, from + dir.normalized() * 1.5, 1)
	if r.is_empty():
		return {}
	var col = r["collider"]
	if col is Node and (col as Node).has_meta("build"):
		var b: Dictionary = (col as Node).get_meta("build")
		if not b.get("removed", false):
			return b
	return {}

## ПКМ: меню плана строительства или киянки
func _right_click() -> void:
	if not player.alive:
		return
	if player.held_id == "building_plan":
		hud.build_ui.open_pieces()
	elif player.weapon == "hammer":
		var b := Building.look_target(self)
		if b.is_empty():
			hud.message("Наведите киянку на постройку", "info")
		else:
			hud.build_ui.open_hammer(b)

func pickup_deploy(d: Dictionary) -> void:
	if Deploy.is_ride(String(d["kind"])):
		var car := Deploy.is_vehicle(String(d["kind"]))
		if is_same(player.boat, d):
			hud.message("Сначала выйдите из машины" if car else "Сначала сойдите на берег, потом забирайте лодку", "warn")
			return
		if String(d.get("rider", "")) != "":
			hud.message("%s: внутри %s" % [String(d["name"]), String(d["rider"])], "warn")
			return
		if player.position.distance_to(d["base"]) > 6.0:
			hud.message("Подойдите ближе", "warn")
			return
	if d.has("items") and not Inv.is_empty(d["items"]):
		hud.message("Сначала освободите %s" % String(d["name"]).to_lower(), "warn")
		return
	if Farm.is_planter(String(d["kind"])) and Farm.has_plants(d):
		hud.message("Сначала соберите урожай или выкопайте растения", "warn")
		return
	if net.mode == "client":
		net.send_pickup_deploy(d)
		return
	remove_deploy(d)
	player.give(String(d["kind"]), 1, true)
	hud.pickup(String(d["kind"]), 1)

func remove_deploy(d: Dictionary) -> void:
	if d.get("lit", false):
		Deploy.set_lit(self, d, false)
	if player != null and is_same(player.boat, d):
		player.dismount(false)
	deploys.erase(d)
	remove_interactable(d)

## Лодка (0.20): есть ли рядом берег, куда сойти
func _boat_near_land(d: Dictionary) -> bool:
	var base: Vector3 = d["base"]
	for r in [2.4, 4.2, 5.5]:
		for i in 12:
			var a := float(i) * TAU / 12.0
			if world.h(base.x + cos(a) * float(r), base.z + sin(a) * float(r)) >= 0.15:
				return true
	return false

## Урон лодке: о берег, от волн в шторм, от акул. Правит сам игрок — считает он, иначе хозяин
func boat_damage(d: Dictionary, amount: float, why: String = "") -> void:
	if d.is_empty() or d.get("removed", false):
		return
	var rider := String(d.get("rider", ""))
	if net.mode == "host" and rider != "" and rider != net.my_name and not is_same(player.boat, d):
		net.send_boat_hit(d, amount, why)
		return
	d["hp"] = maxf(0.0, float(d.get("hp", 0.0)) - amount)
	if float(d["hp"]) > 0.0:
		if amount >= 5.0 and is_same(player.boat, d):
			hud.message("%s: прочность %d%%" % [String(d["name"]), roundi(float(d["hp"]) / Deploy.ride_hp(String(d["kind"])) * 100.0)], "warn")
		return
	# лодка разбита: седок — в воду, груз — в мешок на ближайшем берегу (машина: груз — рядом с обломками)
	var mine := is_same(player.boat, d)
	if mine:
		if Deploy.is_vehicle(String(d["kind"])):
			player.dismount(true)
			hud.message("%s! Машина разбита — груз остался в обломках" % (why if why != "" else String(d["name"])), "warn")
			sfx.play("break_stone")
			fx.impact((d["base"] as Vector3) + Vector3(0, 0.8, 0), Color(0.3, 0.3, 0.3), 16)
		else:
			player.dismount(false)
			hud.message("%s! Плывите к берегу" % (why if why != "" else "Лодка разбита"), "warn")
			sfx.play("break_wood")
	if net.mode == "client":
		net.send_boat(d, true)        # хозяин увидит прочность 0 и уберёт лодку
		return
	boat_wreck_host(d)

## Хозяин: лодка разбита — убрать её, груз выбросить на берег
func boat_wreck_host(d: Dictionary) -> void:
	if d.get("removed", false) or not deploys.has(d):
		return
	var base: Vector3 = d["base"]
	if d.has("items") and not Inv.is_empty(d["items"]):
		var shore := _nearest_shore(base) if Deploy.is_boat(String(d["kind"])) else base + Vector3(0, 0.2, 0)
		drop_bag(shore, Inv.copy(d["items"]), "Обломки: %s" % String(d["name"]).to_lower())
	remove_deploy(d)

## 0.28: ремонт машины киянкой — 20% прочности за удар, металлолом по 10 (пикап) или 6 (мотоцикл)
func repair_vehicle(d: Dictionary, point: Vector3) -> void:
	var mx := Deploy.ride_hp(String(d["kind"]))
	var hp := float(d.get("hp", 0.0))
	if String(d.get("rider", "")) != "":
		hud.message("%s в пути — чинят на стоянке" % String(d["name"]), "warn")
		return
	if hp >= mx - 0.5:
		fx.impact(point, Color(0.9, 0.9, 0.85), 4)
		sfx.play("hit", 0.35)
		hud.message("%s цел" % String(d["name"]), "info")
		return
	var cost := 10 if String(d["kind"]) == "car" else 6
	if player.count("metal_frag") < cost:
		hud.message("Для ремонта нужно: металлолом ×%d" % cost, "warn")
		return
	player.take("metal_frag", cost)
	hud.inventory_changed()
	d["hp"] = minf(mx, hp + mx * 0.2)
	fx.impact(point, Color(1.0, 0.9, 0.6), 8)
	sfx.play("repair", 0.8)
	player.vm.hit_kick(0.7)
	player.wear_held(1.0)
	hud.message("%s: прочность %d%%" % [String(d["name"]), roundi(float(d["hp"]) / mx * 100.0)], "good")
	net.send_boat(d, true)
	world.mark(d)

## Машина по сети: сразу в точку (стоит на месте или слишком далеко от прежней)
func snap_vehicle(d: Dictionary, pos: Vector3, rot: float) -> void:
	var gr := Vehicles.ground(self, String(d["kind"]), pos, rot)
	Vehicles.move(d, pos, rot, float(gr["pitch"]), float(gr["roll"]))
	d["net_to"] = pos
	d["net_rot"] = rot

## Каждый кадр: чужие машины плавно доезжают до присланной точки, крутят колёсами, ночью светят фарами;
## мотор чужой машины слышно рядом. Нефтекачалки качают (нефть кладёт хозяин)
func _tick_vehicles(dt: float) -> void:
	var host := net.mode != "client" and not client_world
	var night := is_night() or sky.daylight < 0.3
	var near_motor := 0.0
	var near_pitch := 1.0
	for d in deploys:
		var kind := String(d["kind"])
		if kind == "pumpjack":
			if Vehicles.tick_pump(self, d, dt, host):
				hud.container_changed(d)
				world.mark(d)
			continue
		if not Deploy.is_vehicle(kind):
			continue
		var mine := player != null and is_same(player.boat, d)
		var rider := String(d.get("rider", ""))
		Vehicles.set_lights(d, rider != "" and night)
		if mine or not d.has("net_to"):
			continue
		var to: Vector3 = d["net_to"]
		var base: Vector3 = d["base"]
		var rot := float(d["rot"])
		var k := minf(1.0, dt * 10.0)
		var np := base.lerp(to, k)
		var nr := rot + Actor.wrap_angle(float(d["net_rot"]) - rot) * k
		var moved := Vector2(np.x - base.x, np.z - base.z)
		var fwd := Vector2(-sin(nr), -cos(nr))
		var dist := moved.dot(fwd)
		if moved.length() > 0.0005 or absf(nr - rot) > 0.0005:
			var gr := Vehicles.ground(self, kind, np, nr)
			Vehicles.move(d, np, nr, float(gr["pitch"]), float(gr["roll"]))
			Vehicles.spin_wheels(d, dist, clampf(Actor.wrap_angle(float(d["net_rot"]) - rot) * 4.0, -0.45, 0.45))
		if rider != "" and player != null:
			var pd := player.position.distance_to(np)
			if pd < 45.0:
				var spd := moved.length() / maxf(dt, 0.001)
				var g := (1.0 - pd / 45.0) * (0.22 + clampf(spd / 18.0, 0.0, 1.0) * 0.3)
				if g > near_motor:
					near_motor = g
					near_pitch = (0.75 if kind == "car" else 1.05) + clampf(spd / 18.0, 0.0, 1.0) * 0.8
	if player != null and not player.riding():
		sfx.set_motor(near_motor, near_pitch)

## Ближайшая к точке суша (кольцами до 120 м); нет — сама точка
func _nearest_shore(p: Vector3) -> Vector3:
	var r := 4.0
	while r <= 120.0:
		for i in 24:
			var a := float(i) * TAU / 24.0
			var q := p + Vector3(cos(a), 0, sin(a)) * r
			var hh := world.h(q.x, q.z)
			if hh > 0.3:
				return Vector3(q.x, hh, q.z)
		r += 6.0
	return p

## Зажечь или потушить печь (в сетевой игре печь горит у хозяина)
func set_furnace_lit(d: Dictionary, on: bool) -> void:
	if net.mode == "client":
		if on and Inv.count(d["items"], Deploy.fuel_of(String(d["kind"]))) <= 0:
			hud.message("Заправьте светильник ламповым маслом" if Deploy.is_lamp(String(d["kind"])) else "В печи нет дров", "warn")
			return
		net.send_lit(d, on)
		return
	Deploy.set_lit(self, d, on)
	world.mark(d)

## Все пути наверх для NPC: лестницы и сходни монументов + лестницы построек
func climb_links() -> Array:
	var out: Array = world.climbs.duplicate()
	for b in builds:
		if String(b["piece"]) == "stairs" and not b.get("removed", false):
			out.append(Building.stair_link(b))
	return out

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
	if net.mode != "client":
		for d in deploys:
			if Deploy.is_fire(String(d["kind"])) and Deploy.tick_furnace(self, d, dt):
				hud.container_changed(d)
				world.mark(d)
			elif Deploy.is_lamp(String(d["kind"])) and Deploy.tick_lamp(self, d, dt):
				hud.container_changed(d)
				world.mark(d)
			elif Deploy.is_cupboard(String(d["kind"])) and Deploy.tick_cupboard(self, d, dt) > 0:
				hud.container_changed(d)
				world.mark(d)
			elif String(d["kind"]) == "composter" and Farm.tick_composter(d, dt):
				hud.container_changed(d)
				world.mark(d)
		Farm.tick_all(self, dt)
	# лампочка шкафа строителя: горит, пока в нём есть материалы для ремонта (у всех — по содержимому)
	for d in deploys:
		if Deploy.is_cupboard(String(d["kind"])):
			var lamp: Node3D = (d["model"] as Node3D).get_node_or_null("Glow")
			if lamp != null:
				lamp.visible = Deploy.cup_has_res(d)
		elif String(d["kind"]) == "rain_barrel":
			var wtr: Node3D = (d["model"] as Node3D).get_node_or_null("Water")
			if wtr != null:
				var nw := Inv.count(d["items"], "water")
				wtr.visible = nw > 0
				wtr.position.y = 0.3 + 0.16 * nw
	if player.alive:
		var done := Crafting.tick(player, dt)
		if done != "":
			sfx.play("craft")
			hud.pickup(Crafting.out_id(done), int(Crafting.RECIPES[done]["out"]))
			hud.craft_changed()

# ---------------- директор ----------------
func spawn_gang(type: String = "raid") -> Gang:
	if base_mon.is_empty():
		return null
	var g := Gang.new(self, base_mon, Gang.rand_size(type), type)
	gangs.append(g)
	return g

func gangs_of(type: String) -> Array:
	return gangs.filter(func(g): return g.is_alive() and g.type == type)

## Главарь стоит у костра в центре базы
func spawn_boss() -> void:
	if base_mon.is_empty() or find_boss() != null:
		return
	var gl: Array = base_mon["guards"]
	var bp: Vector3 = base_mon.get("bossPos", gl[4 % gl.size()])
	var b := Bandit.new()
	b.setup_bandit(self, bp, null, bp, "sword", true)
	actors.append(b)

func find_boss():
	for a in actors:
		if a is Bandit and a.boss and a.alive and not a.removed:
			return a
	return null

# ---------------- животные ----------------
## Сколько животных держать на острове (волки — стаями)
const ANIMAL_TARGET := {"deer": 16, "boar": 11, "wolf": 3}
## Любимые биомы зверей: олени — равнины и лес, кабаны — джунгли и лес, волки — лес, горы и снега
const ANIMAL_BIOMES := {"deer": [Terrain.B_PLAINS, Terrain.B_FOREST], "boar": [Terrain.B_JUNGLE, Terrain.B_FOREST],
	"wolf": [Terrain.B_FOREST, Terrain.B_MOUNT, Terrain.B_SNOW]}

func animals_of(sp: String) -> Array:
	return actors.filter(func(a): return a is Animal and a.alive and not a.removed and a.species == sp)

func wolf_packs() -> int:
	var seen := {}
	for a in animals_of("wolf"):
		seen[a.pack] = true
	return seen.size()

## Место для зверя: суша, не у монументов, не ближе min_d к игрокам
func _animal_spot(min_d: float, sp: String = "") -> Vector3:
	var R := Terrain.ISLAND_RADIUS
	var pref: Array = ANIMAL_BIOMES.get(sp, [])
	for t in 60:
		var a := randf() * TAU
		var r := randf_range(R * 0.12, R * 1.0)
		var x := cos(a) * r
		var z := sin(a) * r
		var hh := world.h(x, z)
		if hh < 1.5 or hh > 40.0:
			continue
		if not pref.is_empty() and t < 45 and not pref.has(world.terrain.biome(x, z)):
			continue
		if not world.near_monument(x, z, 20.0).is_empty():
			continue
		if nearest_player_dist(Vector3(x, 0, z)) < min_d:
			continue
		return Vector3(x, hh + 0.2, z)
	return Vector3.INF

func spawn_animal(sp: String, pos: Vector3) -> Animal:
	var an := Animal.new()
	an.setup_animal(self, sp, pos)
	actors.append(an)
	return an

## Сюжет пройден: катер забирает игрока — титры
func story_rescued() -> void:
	sfx.play("coin")
	if not autotest and shots_dir == "":
		save_game(false)
	hud.open_credits({"days": day, "zombies": int(stats.get("zombies", 0)), "bandits": int(stats.get("bandits", 0)),
		"animals": int(stats.get("animals", 0)), "rescued": int(stats.get("rescued", 0)), "ng": story.ng})

## «Остаться на острове» после титров: игра продолжается, сюжет пройден
func story_stay() -> void:
	hud.close_panel(true)
	hud.message("Катер ушёл без вас — вы решили остаться. Остров ваш: стройте, исследуйте, выживайте.", "good")

## «Новая игра+»: новый остров, изученные рецепты остаются, мертвецы — крепче
func new_game_plus() -> void:
	_ng_carry = {"known": player.known.duplicate(), "ng": story.ng + 1}
	save_game(false)
	restart_random()

func _apply_ng_carry() -> void:
	for r in _ng_carry.get("known", []):
		if not player.known.has(r):
			player.known.append(r)
	story.ng = int(_ng_carry.get("ng", 1))
	player.give("bandage", 2, true)
	player.give("canned", 2, true)
	_ng_carry = {}
	hud.message("Новая игра+ (%d): изученные рецепты при вас, но мертвецы здесь крепче." % story.ng, "good")

func spawn_shark(pos: Vector3) -> Shark:
	var sh := Shark.new()
	sh.setup_shark(self, pos)
	actors.append(sh)
	return sh

## Акулы (0.20): появляются в глубокой воде вокруг тех, кто плывёт или в лодке далеко от берега, и у островков
func _shark_director(dt: float) -> void:
	shark_timer -= dt
	if shark_timer > 0.0:
		return
	shark_timer = 7.0
	var sharks: Array = actors.filter(func(a): return a is Shark and a.alive)
	for sh in sharks:
		if nearest_player_dist(sh.position) > 220.0:
			sh.remove()
	if sharks_off:
		return
	sharks = actors.filter(func(a): return a is Shark and a.alive and not a.removed)
	if sharks.size() >= 6:
		return
	for p in all_players():
		if not p.alive:
			continue
		var pp: Vector3 = p.position
		var gh := world.h(pp.x, pp.z)
		if gh > -4.0:
			continue
		var islet := world.islet_near(pp, 120.0)
		var want := 2 if not islet.is_empty() else 1
		if gh < -10.0 or (p == player and player.riding() and String(player.boat.get("kind", "")) == "raft"):
			want += 1
		var near := 0
		for sh in sharks:
			if (sh.position as Vector3).distance_to(pp) < 120.0:
				near += 1
		if near >= want:
			continue
		for t in 20:
			var a := randf() * TAU
			var q := pp + Vector3(cos(a), 0, sin(a)) * randf_range(45.0, 75.0)
			if world.h(q.x, q.z) < -5.0:
				spawn_shark(q)
				return

## Хозяин: акула ударила в лодку — седоку предупреждение
func shark_warn(d: Dictionary) -> void:
	var rider := String(d.get("rider", ""))
	if rider == net.my_name or rider == "":
		hud.message("Акула бьёт в борт! Отстреливайтесь или уходите к берегу", "warn")
		hud.flash_near_miss()
	else:
		net.msg_to_name(rider, "Акула бьёт в борт! Отстреливайтесь или уходите к берегу", "warn")

func spawn_wolf_pack(pos: Vector3, n: int = -1) -> Array:
	var pk: Array = []
	for i in (n if n > 0 else randi_range(2, 3)):
		var w := spawn_animal("wolf", pos + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5)))
		w.pack = pk
		pk.append(w)
	return pk

## Довести число животных до нормы (min_d — не ближе к игрокам)
func _fill_animals(min_d: float) -> void:
	for sp in ["deer", "boar"]:
		var need := int(ANIMAL_TARGET[sp]) - animals_of(sp).size()
		for i in need:
			var p := _animal_spot(min_d, sp)
			if p != Vector3.INF:
				spawn_animal(sp, p)
	for i in int(ANIMAL_TARGET["wolf"]) - wolf_packs():
		var p2 := _animal_spot(min_d + 20.0, "wolf")
		if p2 != Vector3.INF:
			spawn_wolf_pack(p2)

func _animal_director(dt: float) -> void:
	animal_timer -= dt
	if animal_timer > 0.0:
		return
	animal_timer = 25.0
	var total := actors.filter(func(a): return a is Animal and a.alive).size()
	if total == 0:
		_fill_animals(60.0)    # старое сохранение без животных — заселяем остров сразу
		return
	# по одному зверю за раз, подальше от игроков
	for sp in ["deer", "boar"]:
		if animals_of(sp).size() < int(ANIMAL_TARGET[sp]):
			var p := _animal_spot(80.0, sp)
			if p != Vector3.INF:
				spawn_animal(sp, p)
			return
	if wolf_packs() < int(ANIMAL_TARGET["wolf"]):
		var p3 := _animal_spot(110.0, "wolf")
		if p3 != Vector3.INF:
			spawn_wolf_pack(p3)

func spawn_village_guard(v: Dictionary, i: int) -> void:
	var posts: Array = v.get("guardPosts", [])
	if posts.is_empty():
		return
	var gd := Guard.new()
	# два лучника на постах у ворот, мечник обходит деревню
	var walks := i == 2
	gd.setup_guard(self, v, posts[i % posts.size()], "sword" if walks else "bow", walks)
	actors.append(gd)

## Разведчики заметили игрока
func on_scout_spotted(_g, p) -> void:
	if p == player:
		hud.message("Вас заметили разведчики бандитов — они бегут докладывать главарю!", "warn")
	elif p is NetPlayer:
		net.msg_to(p.peer_id, "Вас заметили разведчики бандитов — они бегут докладывать главарю!", "warn")

## Разведка добежала до базы: главарь высылает банду
func on_scout_report(_g, pos: Vector3) -> void:
	if find_boss() == null:
		return
	var raids := gangs_of("raid")
	var free: Array = raids.filter(func(r): return r.state != "attack" and r.captives.is_empty())
	var gang = free[0] if not free.is_empty() else (spawn_gang("raid") if gangs.size() < 5 else null)
	if gang == null:
		return
	gang.send_to(pos)
	var msg := "Разведка доложила главарю — банда идёт туда, где вас видели!"
	if player != null and player.alive and player.position.distance_to(pos) < 120.0:
		hud.message(msg, "warn")
	if net.mode == "host":
		for pp in net.puppet_list():
			if pp.position.distance_to(pos) < 120.0:
				net.msg_to(pp.peer_id, msg, "warn")

func on_boss_killed(_src) -> void:
	boss_timer = 600.0
	if player != null:
		hud.message("Главарь банды повержен: доклады разведки теперь некому принимать", "good")

## Бандитское снаряжение, которое изучается на добычу добытчиков
const BANDIT_TECH := [
	[350, "закалённые клинки — мечи и мачете бьют сильнее"],
	[900, "стёганые доспехи — бандиты стали живучее"],
	[1800, "составные луки — стрелы летят дальше и больнее"],
]

func bandit_deliver(got: Dictionary) -> void:
	var n := 0
	for k in got:
		n += int(got[k])
	if n <= 0:
		return
	bandit_supplies += n
	while bandit_tech < BANDIT_TECH.size() and bandit_supplies >= int(BANDIT_TECH[bandit_tech][0]):
		var what: String = BANDIT_TECH[bandit_tech][1]
		bandit_tech += 1
		if net.mode == "host":
			net.announce("Бандиты изучили: %s" % what, "warn")
		else:
			hud.message("Бандиты изучили: %s" % what, "warn")

## Ресурс для добытчиков: дерево или глыба в 40–170 м от базы
func pick_bandit_resource(base: Dictionary) -> Dictionary:
	var c := Vector2(float(base["x"]), float(base["z"]))
	var cand: Array = []
	for e in world.harvest_all:
		if int(e["max"]) <= 0 or int(e["left"]) < int(e["max"]) / 2:
			continue
		var ep: Vector3 = e["pos"]
		var d := Vector2(ep.x, ep.z).distance_to(c)
		if d > 40.0 and d < 170.0 and ep.y > 0.8:
			cand.append([d + randf() * 60.0, e])
	if cand.is_empty():
		return {}
	cand.sort_custom(func(a, b): return a[0] < b[0])
	return cand[randi() % mini(12, cand.size())][1]

## Отложенное действие (урон от летящей стрелы)
func after(t: float, fn: Callable) -> void:
	after_list.append([elapsed + t, fn])

func _tick_after() -> void:
	if after_list.is_empty():
		return
	var keep: Array = []
	var due: Array = []
	for e in after_list:
		if float(e[0]) <= elapsed:
			due.append(e[1])
		else:
			keep.append(e)
	after_list = keep
	for fn in due:
		var cb: Callable = fn
		if cb.is_valid():
			cb.call()

var _brute_msg_t := 0.0
func brute_count() -> int:
	var n := 0
	for a in actors:
		if a is Zombie and a.alive and a.brute:
			n += 1
	return n

func spawn_zombie() -> bool:
	var around = random_player()
	if around == null:
		return false
	var c: Vector3 = around.position
	for t in 12:
		var a := randf() * TAU
		var d := randf_range(22.0, 60.0)
		var x := c.x + cos(a) * d
		var z := c.z + sin(a) * d
		if nearest_player_dist(Vector3(x, 0, z)) < 20.0:
			continue
		var hh := world.h(x, z)
		if hh < 0.8:
			continue
		if not world.near_monument(x, z, -4.0).is_empty() and world.near_monument(x, z, -4.0)["type"] != "ruins":
			continue
		if not base_mon.is_empty() and Vector2(x - base_mon["x"], z - base_mon["z"]).length() < 24.0:
			continue
		var zb := Zombie.new()
		zb.setup_zombie(self, Vector3(x, hh, z), day + (story.ng * 6 if story != null else 0))   # «Новая игра+» — мертвецы крепче
		# с 3-й ночи среди мертвецов попадается громила (один, с 8-й ночи — до двух)
		var bm := events != null and events.is_blood_moon()
		if day >= 3 and randf() < (0.1 + minf(0.1, float(day) * 0.01)) * (2.0 if bm else 1.0) and brute_count() < (1 if day < 8 else 2) + (2 if bm else 0):
			zb.make_brute()
			if elapsed > _brute_msg_t:
				_brute_msg_t = elapsed + 200.0
				hud.message("Среди мертвецов громила — он ломает даже каменные стены!", "warn")
				sound_at("growl", zb.position, 0.02, 0.9)
		actors.append(zb)
		return true
	return false

func _night_messages() -> void:
	var night := is_night()
	if night and not was_night:
		hud.message("Наступила ночь %d. Из земли лезут мертвецы!" % day, "warn")
		sfx.play("groan", 0.6)
	if not night and was_night:
		hud.message("Рассвет! Мертвецы сгорают на солнце.", "good")
	was_night = night

func director(dt: float) -> void:
	_night_messages()
	var night := is_night()
	var np := maxi(1, all_players().size())
	var zcount := 0
	for a in actors:
		if a.faction == "zombie" and a.alive:
			zcount += 1
			if nearest_player_dist(a.position) > 150.0:
				a.remove()
	if night:
		# каждому игроку — своя порция мертвецов (до 45 на всех); в кровавую луну — больше и чаще
		var bm := events.is_blood_moon()
		var mx := mini(30 + (np - 1) * 5, 7 + day * 3 + (np - 1) * 4)
		if bm:
			mx = mini(45 + (np - 1) * 6, int(mx * 1.6) + 4)
		zombie_timer -= dt
		if zombie_timer <= 0.0 and zcount < mx and random_player() != null:
			zombie_timer = maxf(1.5, 5.0 - day * 0.4) * randf_range(0.6, 1.4) / sqrt(float(np)) * (0.5 if bm else 1.0)
			spawn_zombie()
	events.tick(dt)
	weather_sync_t -= dt
	if weather.tick_host(dt) or weather_sync_t <= 0.0:
		weather_sync_t = 30.0
		net.send_weather()
	weather.tick_world(dt)
	_tick_after()
	gangs = gangs.filter(func(g): return g.is_alive())
	if gangs.size() < 4:
		gang_timer -= dt
		if gang_timer <= 0.0:
			# каких отрядов не хватает: одна банда, одна разведка, одни добытчики
			var need: Array = []
			for t in ["raid", "scout", "gather"]:
				if gangs_of(t).is_empty():
					need.append(t)
			spawn_gang(need[randi() % need.size()] if not need.is_empty() else ["raid", "scout", "gather"][randi() % 3])
			gang_timer = randf_range(200.0, 320.0)
	for g in gangs:
		g.update(dt)
	if not base_mon.is_empty():
		var guards := 0
		for a in actors:
			if a is Bandit and a.gang == null and a.alive and not a.boss and not a.mon_post:
				guards += 1
		if find_boss() == null:
			boss_timer -= dt
			if boss_timer <= 0.0 and nearest_player_dist(Vector3(base_mon["x"], 0, base_mon["z"])) > 100.0:
				spawn_boss()
		if guards < 4:
			guard_timer -= dt
			if guard_timer <= 0.0 and nearest_player_dist(Vector3(base_mon["x"], 0, base_mon["z"])) > 90.0:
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
				if a is Villager and is_same(a.village, v) and a.alive and a.state != "caged" and a.state != "captive":
					n += 1
			if n < 5 and nearest_player_dist(Vector3(v["x"], 0, v["z"])) > 60.0:
				var vl := Villager.new()
				vl.setup_villager(self, v, v["homePoints"][0])
				actors.append(vl)
	_animal_director(dt)
	_shark_director(dt)
	_mon_director(dt)
	_cave_director(dt)
	# стража деревень пополняется, пока игрок далеко
	vguard_timer -= dt
	if vguard_timer <= 0.0:
		vguard_timer = 150.0
		for v in world.monuments_of("village"):
			var posts: Array = v.get("guardPosts", [])
			if posts.is_empty() or nearest_player_dist(Vector3(v["x"], 0, v["z"])) < 70.0:
				continue
			var have := {}
			for a in actors:
				if a is Guard and a.alive and is_same(a.village, v):
					have[posts.find(a.post)] = true
			for i in posts.size():
				if not have.has(i):
					spawn_village_guard(v, i)
					break
	for it in world.interactables.duplicate():
		if it.has("life"):
			it["life"] -= dt
			if it["life"] <= 0.0 or (String(it.get("kind", "")) == "body" and not is_instance_valid(it.get("node"))):
				remove_interactable(it)
	actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)

## Где сейчас горят факелы в руках у игроков (волки боятся их, как костра)
func torch_points() -> Array:
	var out: Array = []
	if player != null and player.alive and player.weapon == "torch":
		out.append(player.position)
	for pp in net.puppet_list():
		if pp.alive and String(pp.weapon_id) == "torch":
			out.append(pp.position)
	return out

## 0.33: всё, что светит и пугает зверей пещер: факелы, лампы и фонарики в руках, хрустальные и горящие светильники
func light_points() -> Array:
	var out: Array = torch_points()
	if player != null and player.alive and (player.light_on() or player.lamp_lit() or player.weapon == "crystal_lamp"):
		out.append(player.position)
	for pp in net.puppet_list():
		var wid := String(pp.weapon_id)
		if pp.alive and (wid == "oil_lamp" or wid == "flashlight" or wid == "crystal_lamp"):
			out.append(pp.position)
	for d in deploys:
		var k := String(d.get("kind", ""))
		if k == "crystal_lamp" or (k == "wall_lamp" and bool(d.get("lit", false))):
			out.append(d["pos"])
	return out

## 0.33: камера в пещере — темнота, нет дождя; летучие мыши, рыбы и капель (у каждого свои)
func _cave_tick(dt: float) -> void:
	if world == null or world.caves.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	var cp: Vector3 = cam.global_position if cam != null else player.position
	var dk := Caves.darkness(world, cp)
	sky.cave = move_toward(sky.cave, dk, dt * 1.2)
	cave_roof = 1.0 if not Caves.cave_in(world, cp).is_empty() else 0.0
	Caves.tick(self, dt)
	# первый раз в пещере без света — подсказка
	var here := Caves.cave_in(world, player.position)
	var nm := String(here.get("name", ""))
	if nm != _cave_was:
		_cave_was = nm
		if nm != "" and not autotest and shots_dir == "":
			if Caves.light_near(self, player.position, 3.0) == Vector3.INF:
				hud.message("%s: темно — нужен факел, лампа или фонарик. Звери пещер боятся света" % nm, "warn")
			else:
				hud.message("%s: богатые жилы руды и хрусталь" % nm, "info")

## 0.33: в каждой большой пещере живёт пещерник; убитого сменяет новый через 5 минут, если рядом никого нет
func _cave_director(dt: float) -> void:
	cave_timer -= dt
	if cave_timer > 0.0:
		return
	cave_timer = 20.0
	for c in world.caves:
		if String(c["type"]) != "cave":
			continue
		var have := false
		for a in actors:
			if a is Animal and a.alive and not a.removed and a.species == "lurker" and is_same(Caves.cave_at(world, a.home), c):
				have = true
				break
		if have:
			continue
		c["lurk_cd"] = float(c.get("lurk_cd", 0.0)) - 20.0
		if float(c["lurk_cd"]) > 0.0 or nearest_player_dist(c["lair"]) < 40.0:
			continue
		spawn_animal("lurker", c["lair"])
		c["lurk_cd"] = 300.0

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
	if shots_dir != "":
		_shots_beat()
	var active: bool = LIVE_PANELS.has(hud.panel) or net.mode != ""
	if active:
		if CRAFT_PANELS.has(hud.panel):
			# пробел/Enter не должны «нажимать» кнопку инвентаря, на которой остался фокус после клика
			var fo := get_viewport().gui_get_focus_owner()
			if fo is BaseButton:
				fo.release_focus()
		update(dt, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and hud.panel == "" and not hud.chat_ui.open)
	elif hud.panel != "menu":
		# одиночная игра на паузе (карта, меню паузы, торговля и т.п.): мир стоит, интерфейс живёт
		if CRAFT_PANELS.has(hud.panel):
			_tick_crafting(dt)
		hud.update_hud(dt)

func update(dt: float, input_active: bool) -> void:
	var client := net.mode == "client" or client_world
	elapsed += dt
	var rate := 9.3 / DayNight.NIGHT_SEC if is_night() else 14.7 / DayNight.DAY_SEC
	var prev := hour
	hour += dt * rate
	if hour >= 24.0:
		hour -= 24.0
	if hour >= 6.0 and prev < 6.0 and not client:
		day += 1
		if player.alive and not autotest:
			save_game(false)
	if elapsed - last_save_t > 120.0 and not autotest and not client:
		if _safe_to_save():
			save_game(false)
		else:
			last_save_t = elapsed - 100.0   # попробуем ещё раз через 20 с
	if save_msg_t > 0.0:
		save_msg_t -= dt
	var fo2 := get_viewport().gui_get_focus_owner()
	var can_walk: bool = WALK_PANELS.has(hud.panel) and not (fo2 is LineEdit) and get_window().has_focus()
	player.tick(dt, input_active, can_walk and not autotest)
	story.tick(dt)
	_biome_tick(dt)
	_tick_crafting(dt)
	_tick_vehicles(dt)
	Farm.tick_fields(self, dt)
	weather.tick_local(dt, player.camera, player.position)
	_under_tick(dt)
	_cave_tick(dt)
	sky.update(hour)
	world.player_pos = player.position
	world.update(dt, elapsed, sky.daylight, not client)
	_mon_tick(dt, not client)
	_world_events()
	world.water_mat.set_shader_parameter("sky_color", sky.horizon)
	world.water_mat.set_shader_parameter("light_k", lerpf(0.25, 1.0, sky.daylight))
	world.water_mat.set_shader_parameter("storm", weather.sea_k)
	var pp := player.position
	net.tick(dt)
	if client:
		_night_messages()
		_update_puppet_npcs(dt, pp)
	else:
		director(dt)
		_update_npcs(dt, pp)
		if not npc_doors.is_empty():
			_tick_npc_doors()
	if not builds.is_empty():
		Building.tick_spikes(self, dt)
	arrows.tick(dt)
	update_fires()
	if hud.panel == "inventory" and not hud.inv_ui.cont.is_empty():
		var cp: Vector3 = hud.inv_ui.cont["pos"]
		if cp.distance_to(pp) > 4.5 or not world.interactables.has(hud.inv_ui.cont):
			hud.close_panel()
	if hud.panel == "farm" and not autotest:
		var fd: Dictionary = hud.farm_ui.d
		if fd.is_empty() or (fd["pos"] as Vector3).distance_to(pp) > 5.0 or not world.interactables.has(fd):
			hud.close_panel()
	_tick_holds(dt, input_active)
	events.tick_visual(dt)
	if hud.panel == "":
		var hp_txt := hold_prompt()
		if player.driving():
			hp_txt = "[E] Выйти · [Tab] %s · [R] Сигнал · [C] Вид · пробел — тормоз" % ("Кузов" if String(player.boat["kind"]) == "car" else "Сумка")
		elif player.riding():
			hp_txt = "[E] Сойти %s · [Tab] Груз" % ("на берег" if _boat_near_land(player.boat) else "в воду")
		elif player.seated() and hp_txt == "":
			hp_txt = "[E] Встать (или прыжок, шаг) · сидя быстрее восстанавливаются силы и здоровье"
		hud.set_prompt(hp_txt if hp_txt != "" else ("" if player.downed else prompt_for(find_interact())))
		_update_look_target()
	else:
		hud.set_target("")
	hud.update_hud(dt)
	sfx.set_sea(maxf(0.0, 1.0 - maxf(0.0, world.h(pp.x, pp.z)) / 10.0))
	sfx.set_daylight(sky.daylight)
	# треск огня: факел в руке или ближайший костёр/печь
	var fire_prox := 0.55 if player.alive and player.weapon == "torch" else 0.0
	for f in world.fires:
		var fd: float = (f as Vector3).distance_to(pp)
		if fd < 12.0:
			fire_prox = maxf(fire_prox, 1.0 - fd / 12.0)
	sfx.set_fire(fire_prox)

## Сообщение при входе в другой биом (после пары секунд в нём — чтобы не мигало на границе)
var biome_shown := -1
var biome_t := 0.0
func _biome_tick(dt: float) -> void:
	var b: int = player.biome
	if b < 0 or b == Terrain.B_BEACH or b == biome_shown or not player.alive:
		biome_t = 0.0
		return
	biome_t += dt
	if biome_t < 2.0:
		return
	biome_t = 0.0
	biome_shown = b
	var hint := String(BIOME_HINTS.get(b, ""))
	hud.message("Биом: %s%s" % [Terrain.biome_name(b), (" — " + hint) if hint != "" else ""], "warn" if hint != "" else "info")

const BIOME_HINTS := {Terrain.B_DESERT: "днём жажда мучает почти вдвое сильнее, берите воду", Terrain.B_SNOW: "холод: без костра или факела голод растёт быстрее",
	Terrain.B_MOUNT: "здесь больше металлической руды", Terrain.B_JUNGLE: "кокосы, ягоды и кабаны"}

const NPC_NAMES := {"zombie": "Зомби", "bandit": "Бандит", "villager": "Житель", "trader": "Торговец", "guard": "Стражник",
	"deer": "Олень", "boar": "Кабан", "wolf": "Волк", "shark": "Акула", "lurker": "Пещерник"}

## Полоска здоровья над прицелом: постройка, спальное место, NPC, другой игрок, дерево или глыба
func _update_look_target() -> void:
	var info := look_info()
	if info.is_empty():
		hud.set_target("")
	else:
		hud.set_target(String(info["name"]), float(info.get("hp", 0.0)), float(info.get("max", 0.0)), String(info.get("unit", "")))

func look_info() -> Dictionary:
	if player == null or not player.alive:
		return {}
	var eye := player.eye_pos()
	var r := _ray(eye, eye + player.forward() * 60.0, 1 | 2)
	if r.is_empty():
		return {}
	var col = r["collider"]
	var dist := eye.distance_to(r["position"])
	if col is Actor:
		var a: Actor = col
		if not a.alive or a.removed:
			return {}
		if a is NetPlayer:
			return {"name": a.display_name}
		var nm := String(NPC_NAMES.get(a.kind, a.kind))
		if a is Fighter and String(a.get("title")) != "":
			nm = String(a.get("title"))
		if a.kind == "trader":
			return {"name": "Торговец · " + a.display_name}
		elif a.display_name != "":
			nm += " " + a.display_name
		return {"name": nm, "hp": a.hp, "max": a.max_hp}
	if dist > 8.0 or not (col is Node):
		return {}
	var n: Node = col
	if n.has_meta("build"):
		var b: Dictionary = n.get_meta("build")
		if b.get("removed", false):
			return {}
		var nm2 := Building.piece_name(b)
		if Building.has_tier(String(b["piece"])):
			nm2 += " · " + Building.tier_name(String(b["tier"]))
		elif String(b.get("lock", "")) != "":
			nm2 += " · с замком"
		return {"name": nm2, "hp": float(b["hp"]), "max": Building.max_hp(String(b["piece"]), String(b["tier"]))}
	var d := Deploy.from_node(deploys, n)
	if not d.is_empty() and Deploy.is_spawn(String(d["kind"])):
		# спальное место: чьё оно и когда снова можно на нём возродиться
		var dn := String(d["name"])
		var left := float(spawn_cool.get(int(d.get("nid", -1)), 0.0)) - elapsed
		if net.mode != "" and String(d.get("owner", "")) != "":
			dn += " · " + String(d["owner"])
		dn += (" · перезарядка %d с" % ceili(left)) if left > 0.0 else " · место возрождения"
		return {"name": dn}
	if dist > 5.0:
		return {}
	var e: Dictionary = {}
	if n.has_meta("harvest"):
		e = n.get_meta("harvest")
	else:
		e = world.harvest_near(r["position"], 0.7)
	if e.is_empty() or int(e["max"]) <= 0 or int(e["left"]) <= 0:
		return {}
	if e["kind"] == "tree":
		return {"name": "Дерево", "hp": float(e["left"]), "max": float(e["max"]), "unit": "дерева"}
	var ore_names := {"stone": "Каменная глыба", "metal": "Металлическая руда", "sulfur": "Серная руда", "crystal": "Хрустальная жила"}
	return {"name": String(ore_names.get(String(e["ore"]), "Глыба")), "hp": float(e["left"]), "max": float(e["max"])}

## Клиент: NPC повторяют снимки хозяина
func _update_puppet_npcs(dt: float, pp: Vector3) -> void:
	for a in actors:
		if not is_instance_valid(a) or a.removed:
			continue
		var far: bool = a.dist_to(pp) > 160.0
		a.visible = not far
		a.net_tick(dt)
	actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)

func _update_npcs(dt: float, pp: Vector3) -> void:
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
	var multi := net.mode == "host"
	for i in actors.size():
		var a: Actor = actors[i]
		if not is_instance_valid(a) or a.removed:
			continue
		var d := a.dist_to(pp)
		a.visible = d <= 160.0
		if multi:
			d = minf(d, nearest_player_dist(a.position))
		if d > 160.0:
			if (frame + a.id) % 4 != 0:
				continue
			a.tick(dt * 4.0, 4.0)
		else:
			a.tick(dt, 1.0)
	actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)

# ---------------- автотест (CI) ----------------
func _log(msg: String) -> void:
	print("[autotest] " + msg)

func _shot(name: String, width: int = 640) -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shots_dir)
	img.save_jpg(shots_dir.path_join(name + "_full.jpg"), 0.85)
	img.resize(width, width * 9 / 16, Image.INTERPOLATE_LANCZOS)
	# в check run влезает ~48 КБ jpeg: крупные снимки жмём сильнее
	img.save_jpg(shots_dir.path_join(name + ".jpg"), 0.7 if width <= 640 else 0.45)
	_log("скриншот %s (%d с, %d к/с)" % [name, Time.get_ticks_msec() / 1000, Engine.get_frames_per_second()])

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
		["rock", "smash", 0.46], ["fists", "punch", 0.42], ["pistol", "", 0.0], ["shotgun", "", 0.0], ["rifle", "reload", 0.5], ["water", "", 0.0], ["medkit", "use", 0.5], ["furnace", "", 0.0],
		["sword", "", 0.0], ["sword", "swing", 0.45], ["bow", "", 0.0], ["arrow", "", 0.0],
		["fishing_rod", "", 0.0], ["raw_meat", "", 0.0], ["quiver", "", 0.0], ["campfire", "", 0.0],
		["torch", "", 0.0], ["torch", "swing", 0.45], ["wristwatch", "", 0.0], ["hatchet", "", 0.0], ["rock", "", 0.0], ["bandage", "", 0.0]]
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
			player.reload_total = float(Items.WEAPONS[id]["reload"])
			player.reloading = player.reload_total * (1.0 - float(sp[2]))
		elif an != "":
			player.vm.play(an, 1.0)
			player.vm.anim_t = float(sp[2])
			player.vm.anim_dur = 100000.0
		await _frames(4)
		await _shot_vm("%02d_vm_%s%s" % [n, id, ("_" + an) if an != "" else ""])
		player.vm.anim = ""
		player.reloading = 0.0
		n += 1
	# 0.21.1: витрина моделей в руках — целиком и сбоку (в руке от первого лица видна только рукоять)
	await _gallery_shot("37_held_melee", ["hammer", "club", "machete", "sword", "stone_hatchet", "hatchet", "stone_pickaxe", "pickaxe"], false)
	await _gallery_shot("38_held_guns", ["pistol", "shotgun", "rifle", "bow"], true)
	await _gallery_shot("39_held_light", ["torch", "oil_lamp", "flashlight", "rock", "fishing_rod"], true)
	await _gallery_shot("40_held_items", ["water", "medkit", "bandage", "wristwatch", "building_plan"], false)
	await _gallery_shot("41_held_farm", ["bucket_fresh", "seed_corn", "potato", "corn", "pumpkin", "compost"], false)
	player.hp = 100.0

## Витрина: модели в ряд перед камерой, повёрнуты боком. merged — слить детали, как у NPC (проверка Models.flatten)
func _gallery_shot(name: String, ids: Array, merged: bool) -> void:
	var cam: Camera3D = player.camera
	var row := Node3D.new()
	cam.add_child(row)
	player.vm.visible = false
	var guns := name.ends_with("guns")
	var d := 1.25 if guns else 1.0
	for i in ids.size():
		var id: String = ids[i]
		var m: Node3D
		if Items.WEAPONS.has(id) or id == "torch":
			m = Models.weapon(id)
			if merged:
				Models.flatten(m)
		else:
			m = Models.held_item(id)
			m.scale = Vector3.ONE * 2.5
		row.add_child(m)
		if guns:
			# огнестрел — столбиком, стволом влево
			m.position = Vector3(0.1 if id != "bow" else -0.6, 0.36 - i * 0.3, -d)
			m.rotation = Vector3(0, PI / 2.0 - 0.3, 0) if id != "bow" else Vector3(0, PI / 2.0 - 0.3, 0)
		else:
			var span := 2.1 if ids.size() > 5 else 1.6
			var x := -span * 0.5 + span * (float(i) + 0.5) / float(ids.size())
			var low := id in ["oil_lamp"]
			m.position = Vector3(x, 0.1 if low else (-0.3 if Items.WEAPONS.has(id) or id == "torch" else -0.15), -d)
			m.rotation = Vector3(0, PI / 2.0 - 0.45, 0) if Items.WEAPONS.has(id) or id == "torch" else Vector3(0.25, 0.4, 0)
			if id == "fishing_rod":
				m.scale = Vector3.ONE * 0.6
				m.position.y = -0.45
	await _frames(4)
	await _shot(name, 800)
	row.queue_free()
	player.vm.visible = true
	await _frames(1)

## v0.9: факел и часы, звуки из файлов, дуло там, где его видно, осада, стены не пропускают удары и подбор
func _test_v9() -> bool:
	var errs: Array = []
	_revive(player.position)
	player.alive = true
	player.hp = 100000.0
	hud.close_panel(true)
	for i in player.main.size():
		player.main[i] = null
	for i in player.belt.size():
		player.belt[i] = null
	player.changed()
	# 1. предметы, рецепты, иконки
	for id in ["torch", "wristwatch"]:
		if not Items.ITEMS.has(id) or not Crafting.RECIPES.has(id) or not Icons.has(id):
			errs.append("нет предмета/рецепта/иконки: " + id)
	if int(Crafting.RECIPES["wristwatch"]["wb"]) != 1 or int(Crafting.RECIPES["torch"]["wb"]) != 0:
		errs.append("часы — с верстака 1, факел — без верстака")
	# 2. часы: без них время только на глаз
	var t_no := Hud.clock_text(player, 3, 13.5)
	player.give("wristwatch", 1, true)
	var t_yes := Hud.clock_text(player, 3, 13.5)
	if t_no.find(":") >= 0 or t_yes.find("13:30") < 0:
		errs.append("часы: без часов «%s», с часами «%s»" % [t_no, t_yes])
	if hud.get("scrap_lbl") != null:
		errs.append("счётчик компонентов остался на экране")
	# 3. звуки из файлов
	_log("звуков из файлов: %d" % sfx.file_count())
	if sfx.file_count() < 50:
		errs.append("загружено мало звуков: %d" % sfx.file_count())
	# 4. факел: в руке, свет, волки боятся
	player.give("torch", 1, true)
	player.set_weapon("torch")
	await _frames(2)
	if player.weapon != "torch" or player.vm.item == null or player.vm.item.get_node_or_null("Light") == null:
		errs.append("факел не в руке или без света")
	if torch_points().size() != 1:
		errs.append("факел не считается огнём для волков")
	# 5. дуло: нарисованная точка и точка трассера совпадают на экране, ствол смотрит в прицел
	player.give("rifle", 1, true)
	player.set_weapon("rifle")
	await _frames(2)
	player.vm.draw_t = 0.0
	player.vm.recoil = 0.0
	await _frames(3)
	var cam: Camera3D = player.camera
	var inv := cam.global_transform.affine_inverse()
	if player.vm.muzzle == null:
		errs.append("у винтовки нет дула")
	else:
		var loc: Vector3 = inv * player.vm.muzzle.global_position
		var ndc_vm := Vector2(loc.x, loc.y) / (-loc.z) / tan(deg_to_rad(ViewModel.VM_FOV * 0.5))
		var q: Vector3 = inv * player.muzzle_world()
		var ndc_cam := Vector2(q.x, q.y) / (-q.z) / tan(deg_to_rad(cam.fov * 0.5))
		var bd: Vector3 = inv.basis * (-player.vm.muzzle.global_transform.basis.z)
		var vanish := Vector2(bd.x, bd.y) / maxf(0.001, -bd.z)
		_log("дуло: на экране %s / %s, ствол смотрит в %s" % [str(ndc_vm), str(ndc_cam), str(vanish)])
		if ndc_vm.distance_to(ndc_cam) > 0.002:
			errs.append("трассер вылетает не из нарисованного дула: %s vs %s" % [str(ndc_vm), str(ndc_cam)])
		if vanish.length() > 0.06:
			errs.append("ствол смотрит мимо прицела: %s" % str(vanish))
	# 6. стена: сквозь неё нельзя открыть ящик и ударить зомби
	var spot := _flat_spot(Vector3(-150, 0, 150), 320.0)
	if spot == Vector3.INF:
		errs.append("нет места для проверки стен")
	else:
		var p := Vector3(spot.x, 0, spot.z)
		p.y = Building._ground_top(self, p, 0.0)
		player.give("wood", 2000, true)
		_bcheck(errs, "foundation", p, 0.0)
		await get_tree().physics_frame
		_bcheck(errs, "wall", p + Vector3(0, 0, -1.5), 0.0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var wall := _build_at(p + Vector3(0, 0, -1.5), "wall")
		var bz := p.z - 2.5
		var box := spawn_deploy_local("box", Vector3(p.x, world.h(p.x, bz), bz), 0.0)
		player.velocity = Vector3.ZERO
		player.position = p + Vector3(0, 0.1, -0.7)
		await get_tree().physics_frame
		_look_at((box["pos"] as Vector3))
		await _frames(2)
		var eye := player.eye_pos()
		if not blocked_view(eye, box["pos"], box["node"]):
			errs.append("стена не закрывает ящик")
		var seen = find_interact()
		if seen is Dictionary and is_same(seen, box):
			errs.append("ящик открывается сквозь стену")
		var z := Zombie.new()
		z.setup_zombie(self, Vector3(p.x, world.h(p.x, p.z - 2.2), p.z - 2.2), day)
		z.state = "hunt"
		z.y_offset = 0.0
		z.collision_layer = 2
		actors.append(z)
		_look_at(z.chest_pos())
		var zhp := z.hp
		player_melee(Items.WEAPONS["torch"])
		if z.hp < zhp:
			errs.append("удар прошёл сквозь стену")
		# без стены — и ящик, и удар (факел поджигает)
		if not wall.is_empty():
			build_op(wall, "demolish", "")
		await get_tree().physics_frame
		await get_tree().physics_frame
		_look_at((box["pos"] as Vector3))
		if blocked_view(player.eye_pos(), box["pos"], box["node"]):
			errs.append("без стены ящик всё равно закрыт")
		_look_at(z.chest_pos())
		player_melee(Items.WEAPONS["torch"])
		if z.hp >= zhp or z.fire_t <= 0.0:
			errs.append("факел не ударил/не поджёг зомби: %.0f → %.0f, огонь %.1f" % [zhp, z.hp, z.fire_t])
		# громила
		var z2 := Zombie.new()
		z2.setup_zombie(self, Vector3(p.x + 3.0, world.h(p.x + 3.0, p.z - 4.0), p.z - 4.0), day)
		var hp1 := z2.max_hp
		z2.make_brute()
		if absf(z2.max_hp - hp1 * 3.2) > 0.1 or not z2.brute:
			errs.append("громила: %.0f → %.0f" % [hp1, z2.max_hp])
		actors.append(z2)
		# кадры: ночь, факел, громила рядом с обычным мертвецом
		z.fire_t = 0.0
		z2.state = "hunt"
		z2.y_offset = 0.0
		var keep_h := hour
		hour = 23.0
		player.set_weapon("torch")
		player.position = p + Vector3(1.2, 0.1, 2.5)
		_look_at(p + Vector3(1.5, 1.0, -4.0))
		await _frames(25)
		await _shot("43_torch_night")
		hour = 12.0
		player.vm.visible = false
		# громила целиком в кадре: отходим на 6 м
		var bp2 := z2.position + Vector3(-2.5, 0, 5.6)
		player.position = Vector3(bp2.x, world.h(bp2.x, bp2.z) + 0.1, bp2.z)
		player.velocity = Vector3.ZERO
		_look_at(z2.chest_pos() + Vector3(0, -0.3, 0))
		await _frames(8)
		await _shot("44_brute")
		player.vm.visible = true
		hour = keep_h
		for zz in [z, z2]:
			if is_instance_valid(zz):
				zz.remove()
		actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
		remove_deploy(box)
		var f := _build_at(p, "foundation")
		if not f.is_empty():
			build_op(f, "demolish", "")
	player.hp = 100.0
	if errs.is_empty():
		_log("v0.9 (факел, часы, звук, дуло, стены): OK")
		return true
	_log("V9 ошибки: " + "; ".join(errs))
	return false

## v0.10–0.11: колючки на земле (ранят и замедляют), контейнеры разной ценности и вида
static func _loot_value(items: Dictionary) -> float:
	var v := 0.0
	for id in items:
		v += float(Items.ITEMS[id]["price"]) * int(items[id])
	return v

func _test_v10() -> bool:
	var errs: Array = []
	_revive(player.position)
	player.alive = true
	player.hp = 100000.0
	hud.close_panel(true)
	for i in player.main.size():
		player.main[i] = null
	for i in player.belt.size():
		player.belt[i] = null
	player.changed()
	# 1. предмет, рецепт, иконки
	if not Items.ITEMS.has("wall_spikes") or not Crafting.RECIPES.has("wall_spikes") or not Icons.has("wall_spikes"):
		errs.append("нет предмета/рецепта/иконки колючек")
	for ic in ["cont_barrel", "cont_crate", "cont_chest", "cont_military"]:
		if not Icons.has(ic):
			errs.append("нет иконки " + ic)
	if Building.refund_of("spikes") != {"wall_spikes": 1} or Building.refund_of("door") != {"door_wood": 1}:
		errs.append("возврат при отказе: %s / %s" % [str(Building.refund_of("spikes")), str(Building.refund_of("door"))])
	# 2. ценность лута: бочка < ящик < сундук < военный ящик
	var avgs: Array = []
	for k in Items.CONTAINER_TIERS:
		var sum := 0.0
		for i in 400:
			sum += _loot_value(Items.roll_loot(String(k)))
		avgs.append(sum / 400.0)
	_log("лут, средняя цена: бочка %.1f, ящик %.1f, сундук %.1f, военный %.1f" % [avgs[0], avgs[1], avgs[2], avgs[3]])
	for i in range(1, avgs.size()):
		if float(avgs[i]) <= float(avgs[i - 1]) * 1.15:
			errs.append("лут %s не ценнее %s: %.1f vs %.1f" % [Items.CONTAINER_TIERS[i], Items.CONTAINER_TIERS[i - 1], avgs[i], avgs[i - 1]])
	# 3. в монументах есть все четыре типа, у каждого своя модель
	var kinds := {}
	for it in world.interactables:
		if String(it["type"]) == "container" and it.has("uid"):
			kinds[String(it["kind"])] = int(kinds.get(String(it["kind"]), 0)) + 1
			var nd = it.get("node")
			if nd == null or not is_instance_valid(nd) or (nd as Node).find_children("*", "MeshInstance3D", true, false).is_empty():
				errs.append("контейнер без модели: " + String(it["name"]))
				break
	_log("контейнеры в монументах: %s" % str(kinds))
	for k in Items.CONTAINER_TIERS:
		if int(kinds.get(String(k), 0)) == 0:
			errs.append("в монументах нет контейнера " + String(k))
	# 4. колючки на земле
	var spot := _flat_spot(Vector3(150, 0, -150), 320.0)
	if spot == Vector3.INF:
		errs.append("нет места для колючек")
	else:
		var p := Vector3(spot.x, 0, spot.z)
		p.y = world.h(p.x, p.z)
		player.give("wood", 4000, true)
		# забредших NPC отводим в сторону, иначе «Мешает кто-то рядом»
		for a in actors:
			if is_instance_valid(a) and Vector2(a.position.x - p.x, a.position.z - p.z).length() < 8.0:
				var away := Vector3(a.position.x - p.x, 0, a.position.z - p.z)
				away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
				var np := p + away * 25.0
				a.position = Vector3(np.x, world.h(np.x, np.z) + 0.3, np.z)
				a.velocity = Vector3.ZERO
		# призрак: смотрим на землю — колья ложатся туда, поперёк взгляда
		player.velocity = Vector3.ZERO
		player.position = p + Vector3(0, 0, 4.0)
		player.position.y = world.h(player.position.x, player.position.z) + 0.05
		_look_at(p)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var res := Building.find_placement(self, "spikes", player.eye_pos(), player.forward(), player.yaw, 0.0)
		var sp: Vector3 = res["pos"]
		if not bool(res["ok"]) or Vector2(sp.x - p.x, sp.z - p.z).length() > 0.6 or absf(sp.y - world.h(sp.x, sp.z)) > 0.05:
			errs.append("колючки не ставятся на землю: %s" % str(res))
		else:
			place_build("spikes", sp, float(res["rot"]))
		await get_tree().physics_frame
		var sb := _build_at(sp, "spikes")
		if sb.is_empty():
			errs.append("колючки на земле не появились")
		else:
			if Building.check(self, "spikes", sp + Vector3(0.4, 0, 0.3), float(sb["rot"]), false) == "":
				errs.append("колючки ставятся друг в друга")
			if (sb["node"] as CollisionObject3D).collision_layer != Building.SPIKE_LAYER:
				errs.append("колючки твёрдые (слой %d)" % (sb["node"] as CollisionObject3D).collision_layer)
			_look_at(sp + Vector3(0, 0.4, 0))
			await get_tree().physics_frame
			await get_tree().physics_frame
			if not is_same(Building.look_target(self), sb):
				errs.append("киянка не наводится на колючки")
			var r0 := float(sb["rot"])
			if Building.apply_op(self, sb, "rotate", "", net.my_name) != "" or absf(wrapf(float(sb["rot"]) - r0 - PI / 2.0, -PI, PI)) > 0.01:
				errs.append("колючки не поворачиваются")
			Building.apply_op(self, sb, "rotate", "", net.my_name)
			Building.apply_op(self, sb, "rotate", "", net.my_name)
			Building.apply_op(self, sb, "rotate", "", net.my_name)
			if Building.has_tier("spikes") or Building.apply_op(self, sb, "upgrade", "stone", net.my_name) == "":
				errs.append("колючки улучшаются")
			# мертвец в кольях и мертвец в стороне
			var B := Basis(Vector3.UP, float(sb["rot"]))
			var zin := Zombie.new()
			var zp := sp + B * Vector3(0.5, 0, 0.6)
			zin.setup_zombie(self, Vector3(zp.x, world.h(zp.x, zp.z), zp.z), day)
			var zout := Zombie.new()
			var zq := sp + B * Vector3(0.3, 0, -3.2)
			zout.setup_zombie(self, Vector3(zq.x, world.h(zq.x, zq.z), zq.z), day)
			for zz in [zin, zout]:
				zz.y_offset = 0.0
				zz.collision_layer = 2
				actors.append(zz)
			player.position = sp + B * Vector3(-0.9, 0, -0.5)
			player.position.y = world.h(player.position.x, player.position.z) + 0.05
			var hp_in := zin.hp
			var hp_out := zout.hp
			var php := player.hp
			var ohp := float(sb["hp"])
			Building.tick_spikes(self, Building.SPIKE_TICK)
			_log("колючки: зомби %.1f → %.1f, в стороне %.1f → %.1f, игрок %.1f → %.1f, прочность %.1f → %.1f" % [hp_in, zin.hp, hp_out, zout.hp, php, player.hp, ohp, float(sb["hp"])])
			if zin.hp >= hp_in or zin.slow_t <= 0.0:
				errs.append("колючки не ранят/не замедляют зомби")
			if zout.hp < hp_out or zout.slow_t > 0.0:
				errs.append("колючки достают зомби в стороне")
			if player.hp >= php or player.slow_t <= 0.0:
				errs.append("колючки не ранят/не замедляют игрока")
			if float(sb["hp"]) >= ohp:
				errs.append("колючки не изнашиваются")
			zin.mv = Vector3(2.0, 0, 0)
			zin.slow_t = 0.5
			zin.physics_step(0.02, 1.0)
			var v_slow := Vector2(zin.velocity.x, zin.velocity.z).length()
			if v_slow > 2.0 * Building.SPIKE_SLOW + 0.15:
				errs.append("зомби в колючках не замедлен: %.2f м/с" % v_slow)
			var rc := Building.repair_cost(sb, 50.0)
			if not rc.has("wood"):
				errs.append("ремонт колючек: %s" % str(rc))
			Building.apply_op(self, sb, "repair", 1000.0, net.my_name)
			if absf(float(sb["hp"]) - Building.SPIKES_HP) > 0.1:
				errs.append("колючки не чинятся до %d" % int(Building.SPIKES_HP))
			# кадр: колючки на земле и мертвец в них
			zin.position = sp + B * Vector3(-0.3, 0, 0.35)
			zin.position.y = world.h(zin.position.x, zin.position.z)
			zin.rotation.y = float(sb["rot"])
			zout.position = sp + B * Vector3(1.0, 0, -0.5)
			zout.position.y = world.h(zout.position.x, zout.position.z)
			var keep_h := hour
			hour = 11.0
			player.slow_t = 0.0
			player.position = sp + B * Vector3(3.0, 0, 3.6)
			player.position.y = world.h(player.position.x, player.position.z) + 0.05
			player.vm.visible = false
			_look_at(sp + Vector3(0, 0.3, 0))
			await _frames(12)
			await _shot("45_spikes")
			player.vm.visible = true
			hour = keep_h
			for zz in [zin, zout]:
				if is_instance_valid(zz):
					zz.remove()
			actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
			build_op(sb, "demolish", "")
		# на стену — нельзя, на фундамент — можно, и без фундамента они падают
		var fp := p + Vector3(9.0, 0, 0)
		fp.y = Building._ground_top(self, fp, 0.0)
		_bcheck(errs, "foundation", fp, 0.0)
		await get_tree().physics_frame
		var wp := fp + Vector3(0, 0, -1.5)
		_bcheck(errs, "wall", wp, 0.0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		player.position = fp + Vector3(0.3, 0.1, 0.9)
		_look_at(wp + Vector3(0.3, 1.2, 0))
		await get_tree().physics_frame
		await get_tree().physics_frame
		var rw := Building.find_placement(self, "spikes", player.eye_pos(), player.forward(), player.yaw, 0.0)
		if bool(rw["ok"]):
			errs.append("колючки ставятся на стену: %s" % str(rw))
		player.position = fp + Vector3(0, 0, 5.0)
		player.position.y = world.h(player.position.x, player.position.z) + 0.05
		if Building.check(self, "spikes", fp, 0.0, false) != "":
			errs.append("колючки не ставятся на фундамент: %s" % Building.check(self, "spikes", fp, 0.0, false))
		else:
			place_build("spikes", fp, 0.0)
		# старые колючки со стены (сохранение 0.10) переезжают на землю перед стеной
		var old := Building.spawn(self, {"piece": "spikes", "pos": wp, "rot": PI, "hp": 200.0, "old_wall": true})
		var ob: Vector3 = old["base"]
		if Vector2(ob.x - wp.x, ob.z - (wp.z - 1.05)).length() > 0.05 or absf(ob.y - world.h(ob.x, ob.z)) > 0.05 or not Building.data_of(old).get("gs", false):
			errs.append("старые колючки не перенесены: %s" % str(ob))
		Building.remove(self, old)
		var wall := _build_at(wp, "wall")
		if not wall.is_empty():
			build_op(wall, "demolish", "")
		var f := _build_at(fp, "foundation")
		if not f.is_empty():
			build_op(f, "demolish", "")
		await get_tree().physics_frame
		if not _build_at(fp, "spikes").is_empty():
			errs.append("колючки остались без фундамента")
		# 5. кадр: все контейнеры в ряд
		var row: Array = []
		var specs := [["barrel", 0], ["barrel", 1], ["wood", 0], ["chest", 0], ["military", 0]]
		for i in specs.size():
			var nd := Models.crate(String(specs[i][0]), int(specs[i][1]))
			var x := p.x - 3.0 + i * 1.5
			nd.position = Vector3(x, world.h(x, p.z), p.z)
			nd.rotation.y = 0.25
			game3d.add_child(nd)
			row.append(nd)
		hour = 12.0
		player.position = Vector3(p.x, 0, p.z + 4.2)
		player.position.y = world.h(player.position.x, player.position.z) + 0.1
		player.vm.visible = false
		_look_at(Vector3(p.x, world.h(p.x, p.z) + 0.4, p.z))
		await _frames(12)
		await _shot("46_containers")
		player.vm.visible = true
		for nd in row:
			(nd as Node).queue_free()
	player.hp = 100.0
	player.slow_t = 0.0
	if errs.is_empty():
		_log("v0.10 (колючки, контейнеры): OK")
		return true
	_log("V10 ошибки: " + "; ".join(errs))
	return false

## Сборка монумента в мире-заглушке (не трогает настоящий остров): [Monuments, PreviewWorld]
func _stub_monument(t: String, layout: Node, holder: Node3D) -> Array:
	var w := MonumentScene.PreviewWorld.new()
	w.root = holder
	w.rng.seed = 12345   # как preview_seed у сцены: случайные мелочи совпадут
	var mon := {"type": t, "x": 0.0, "z": 0.0, "rot": 0.0, "baseY": 0.0, "r": 30.0}
	var m := Monuments.new(w, mon)
	m.build(layout)
	return [m, w]

static func _conts(list: Array) -> Array:
	return list.filter(func(it): return String(it["type"]) == "container")

static func _mesh_verts(root: Node) -> int:
	var n := 0
	for c in root.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is ArrayMesh:
			var am := (c as MeshInstance3D).mesh as ArrayMesh
			for s in am.get_surface_count():
				n += am.surface_get_array_len(s)
	return n

## v0.12: монументы — двери с ключ-картами, генератор, взлом ящика, фонарь маяка, мародёры, обзорные точки
func _test_v12() -> bool:
	var errs: Array = []
	if not player.alive:
		player.alive = true
	player.hp = 100.0
	var doors: Array = []
	var gens: Array = []
	var lamp_sw: Array = []
	var hacks: Array = []
	var exits := 0
	for it in world.interactables:
		match String(it["type"]):
			"mondoor":
				if it.has("exit_of"):
					exits += 1
				else:
					doors.append(it)
			"switch":
				if String(it["kind"]) == "generator":
					gens.append(it)
				else:
					lamp_sw.append(it)
			"container":
				if it.has("hack"):
					hacks.append(it)
	_log("монументы v12: дверей %d (кнопок выхода %d), генераторов %d, фонарей %d, запертых ящиков %d" % [doors.size(), exits, gens.size(), lamp_sw.size(), hacks.size()])
	if exits != doors.size():
		errs.append("кнопок выхода %d при %d дверях" % [exits, doors.size()])
	# 1. цепочка карт: радиовышка (зелёная) → блокпост (синяя) → база бандитов (красная)
	var need_of := {"radio": "keycard_green", "military": "keycard_blue", "bandit_base": "keycard_red"}
	for t in need_of:
		var ml := world.monuments_of(String(t))
		if ml.is_empty():
			continue
		var found := false
		for d in doors:
			if is_same(d["mon"], ml[0]) and String(d["need"]) == String(need_of[t]):
				found = true
		if not found:
			errs.append("%s: нет двери под %s" % [t, need_of[t]])
	for k in ["green", "blue", "red"]:
		var id := "keycard_" + String(k)
		if not Items.ITEMS.has(id) or not ResourceLoader.exists("res://assets/icons/%s.png" % id):
			errs.append("нет предмета или иконки " + id)
		if not Items.roll_loot("card_" + String(k)).has(id):
			errs.append("в кейсе card_%s нет карты" % k)
	var el := Items.roll_loot("elite")
	if int(el.get("scrap", 0)) < 40 or el.size() < 4:
		errs.append("бедный лут запертого ящика: " + str(el))
	# 2. дверь серверной: без питания и без карты закрыта; генератор → карта → открыта → сама закрывается
	var rd: Dictionary = {}
	for d in doors:
		if d.has("power"):
			rd = d
	if not world.monuments_of("radio").is_empty() and rd.is_empty():
		errs.append("у двери радиовышки нет питания от генератора")
	if not rd.is_empty():
		var gen: Dictionary = rd["power"]
		while player.count("keycard_green") > 0:
			player.take("keycard_green", 1)
		mon_op(rd, player, false)
		if bool(rd["open"]):
			errs.append("дверь открылась без карты")
		player.give("keycard_green", 1, true)
		_mon_use(rd)
		if bool(rd["open"]) or player.count("keycard_green") != 1:
			errs.append("дверь открылась без питания или карта пропала")
		if not prompt_for(rd).contains("питания"):
			errs.append("подсказка двери без питания: " + prompt_for(rd))
		var na := actors.size()
		mon_op(gen, player, false)
		if not bool(gen["on"]) or not Monuments.door_powered(rd):
			errs.append("генератор не дал питание")
		if actors.size() - na < 1:
			errs.append("на шум генератора никто не пришёл")
		if not prompt_for(rd).contains("приложить"):
			errs.append("подсказка двери с картой: " + prompt_for(rd))
		_mon_use(rd)
		if not bool(rd["open"]) or player.count("keycard_green") != 0:
			errs.append("карта не открыла дверь или не потратилась")
		await _frames(2)
		if not (rd["shape"] as CollisionShape3D).disabled:
			errs.append("коллизия открытой двери не отключилась")
		var wd := SaveGame.collect_world(self, false)
		var so: Dictionary = (wd["objs"] as Dictionary).get(int(rd["uid"]), {})
		if not bool(so.get("open", false)):
			errs.append("открытая дверь не попала в сохранение")
		var far := player.position
		player.position = Vector3(rd["center"]) + Vector3(0, 0, 40)
		_mon_tick(Monuments.DOOR_OPEN_TIME + 1.0, true)
		player.position = far
		if bool(rd["open"]):
			errs.append("дверь не закрылась сама через 10 минут")
		if bool(gen["on"]):
			errs.append("генератор не заглох")
		var ex: Dictionary = {}
		for it in world.interactables:
			if it.has("exit_of") and is_same(it["exit_of"], rd):
				ex = it
		if ex.is_empty():
			errs.append("нет кнопки выхода у серверной")
		else:
			mon_op(ex, player, false)
			if not bool(rd["open"]):
				errs.append("кнопка выхода не открыла дверь без питания")
			rd["timer"] = 0.01
			_mon_tick(0.1, true)
	# 3. взлом ящика у самолёта: мародёры идут волнами, после таймера ящик открыт
	if not hacks.is_empty():
		var hc: Dictionary = hacks[0]
		var na2 := actors.size()
		var r := mon_op(hc, player, false)
		if int(hc["hack_state"]) != 1 or actors.size() - na2 < 2:
			errs.append("взлом не начался или никто не пришёл: %s, мародёров %d" % [str(r), actors.size() - na2])
		if not prompt_for(hc).contains("взлом"):
			errs.append("подсказка взлома: " + prompt_for(hc))
		_mon_tick(float(hc["hack"]) * 0.6, true)
		if int(hc.get("hack_wave", 0)) != 1:
			errs.append("вторая волна мародёров не пришла")
		_mon_tick(float(hc["hack"]), true)
		if int(hc["hack_state"]) != 2:
			errs.append("ящик не взломался")
	elif not world.monuments_of("plane").is_empty():
		errs.append("у самолёта нет запертого ящика")
	# 4. фонарь маяка гасится и зажигается
	for sw in lamp_sw:
		var bd: Dictionary = sw["beam"]
		mon_op(sw, player, false)
		var off := not bool(bd["on"])
		world.update(0.1, elapsed, 0.0, true)
		var hidden_beam := not (bd["node"] as Node3D).visible
		mon_op(sw, player, false)
		world.update(0.1, elapsed, 0.0, true)
		if not off or not hidden_beam or not bool(bd["on"]) or not (bd["node"] as Node3D).visible:
			errs.append("фонарь маяка не переключается")
	# 5. мародёры занимают блокпост, когда игрок подходит
	var mil := world.monuments_of("military")
	if not mil.is_empty():
		for a in actors:
			if a is Bandit and a.mon_post:
				a.remove()
		actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
		var keep := player.position
		var mp := Vector3(mil[0]["x"], 0, mil[0]["z"])
		player.position = mp + Vector3(100, 0, 0)
		player.position.y = world.h(player.position.x, player.position.z) + 1.0
		mil[0]["guard_t"] = 0.0
		_mon_dir_t = 0.0
		_mon_director(0.1)
		var posts := 0
		for a in actors:
			if a is Bandit and a.mon_post and a.alive:
				posts += 1
		player.position = keep
		if posts != (mil[0]["guards"] as Array).size():
			errs.append("на блокпосту %d мародёров вместо %d" % [posts, (mil[0]["guards"] as Array).size()])
	# 6. виды изнутри для обзора и мертвецы из могил у руин
	for t in ["wreck", "lighthouse", "radio", "military", "plane", "bandit_base"]:
		var ml := world.monuments_of(t)
		if not ml.is_empty() and (ml[0].get("views", []) as Array).is_empty():
			errs.append("у монумента %s нет видов изнутри" % t)
	var ru := world.monuments_of("ruins")
	if not ru.is_empty() and (ru[0].get("graves", []) as Array).is_empty():
		errs.append("у руин нет могил")
	for a in actors:
		if a is Bandit and a.mon_post:
			a.remove()
	actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
	for e in errs:
		_log("  ОШИБКА V12: " + str(e))
	_log("монументы v0.12: %s" % ("OK" if errs.is_empty() else "ОШИБКИ (%d)" % errs.size()))
	return errs.is_empty()

## v0.13: лестницы для игрока и NPC, прочность вещей, баланс оружия и добыча
func _test_v13() -> bool:
	var errs: Array = []
	if not player.alive:
		player.alive = true
	player.hp = 100000.0
	var keep_pos := player.position
	# 1. лестницы и сходни монументов
	var ladders: Array = []
	var stairs := 0
	for L in world.climbs:
		if String(L["kind"]) == "ladder":
			ladders.append(L)
		else:
			stairs += 1
	_log("лестницы v13: приставных %d, сходней и ступеней %d" % [ladders.size(), stairs])
	if not world.monuments_of("radio").is_empty() and ladders.is_empty():
		errs.append("у радиовышки нет лестницы")
	if not world.monuments_of("military").is_empty() and stairs == 0:
		errs.append("у вышек блокпоста нет сходней в списке путей")
	if not ladders.is_empty():
		var L: Dictionary = ladders[0]
		for l2 in ladders:
			if float(l2["h"]) > float(L["h"]):
				L = l2
		var line: Vector3 = L["line"]
		var nn: Vector3 = L["n"]
		var hh: float = L["h"]
		# игрок: W у лестницы — наверх, на площадку
		player.position = line - nn * 0.35 + Vector3(0, 0.05, 0)
		player.velocity = Vector3.ZERO
		player.yaw = atan2(-nn.x, -nn.z)
		player.pitch = 0.3
		player.climbing = false
		await get_tree().physics_frame
		Input.action_press("move_forward")
		var t := 0.0
		var max_y := player.position.y
		while t < 45.0:
			player.tick(0.05, true)
			max_y = maxf(max_y, player.position.y)
			t += 0.05
			if int(t / 0.05) % 4 == 0:
				await get_tree().physics_frame
			if not player.climbing and player.position.y > line.y + hh - 0.3 and player.is_on_floor():
				break
		Input.action_release("move_forward")
		_log("  игрок на лестнице: высота %.1f из %.1f за %.1f с" % [player.position.y - line.y, hh, t])
		if player.position.y < line.y + hh - 0.4:
			errs.append("игрок не поднялся по лестнице: %.1f из %.1f (макс. %.1f)" % [player.position.y - line.y, hh, max_y - line.y])
		else:
			# и вниз: шаг назад в люк — хватается за лестницу и спускается по S
			Input.action_press("move_back")
			t = 0.0
			var hp0: float = player.hp
			while t < 45.0:
				player.tick(0.05, true)
				t += 0.05
				if int(t / 0.05) % 4 == 0:
					await get_tree().physics_frame
				if player.position.y < line.y + 0.8 and player.is_on_floor():
					break
			Input.action_release("move_back")
			_log("  спуск: высота %.1f за %.1f с, урон %.1f" % [player.position.y - line.y, t, hp0 - player.hp])
			if player.position.y > line.y + 1.0:
				errs.append("игрок не спустился по лестнице: %.1f" % (player.position.y - line.y))
			if hp0 - player.hp > 1.0:
				errs.append("спуск по лестнице ранил игрока: %.1f" % (hp0 - player.hp))
		player.climbing = false
		# NPC: мертвец лезет наверх к цели на площадке и спускается обратно
		var z := Zombie.new()
		z.setup(self, "zombie", line + nn * -2.5, {"hp": 60.0})
		var top: Vector3 = L["top"]
		var ok_up := await _npc_go(z, top, 30.0)
		_log("  NPC вверх по лестнице: %s, высота %.1f" % [str(ok_up), z.position.y - line.y])
		if not ok_up:
			errs.append("NPC не поднялся по лестнице: высота %.1f из %.1f" % [z.position.y - line.y, hh])
		else:
			var down: Vector3 = line - nn * 3.0
			down.y = world.h(down.x, down.z)
			var ok_dn := await _npc_go(z, down, 30.0)
			_log("  NPC вниз по лестнице: %s, высота %.1f, до цели %.1f м, путь %s" % [str(ok_dn), z.position.y - line.y, Actor._hd(z.position, down), str(z.route.get("i", "-"))])
			# главное — слез вниз (при 1 к/с в режиме скриншотов он может не дойти до самой точки за отведённое время)
			if not ok_dn and z.position.y - line.y > 1.0:
				errs.append("NPC не спустился по лестнице: высота %.1f" % (z.position.y - line.y))
		z.remove()
	# сходни и трапы (блокпост, база, корабль): мародёр возвращается на пост
	for L in world.climbs:
		var bt: Vector3 = L["bot"]
		var tp: Vector3 = L["top"]
		if String(L["kind"]) == "stair" and (L["path"] as Array).size() == 2 and tp.y - bt.y > 2.5:
			var z2 := Zombie.new()
			# старт у самого низа: позади сходней бывают стены и будки
			var start: Vector3 = bt + Vector3(0, 0.1, 0)
			z2.setup(self, "zombie", start, {"hp": 60.0})
			var ok_st := await _npc_go(z2, tp, 40.0)
			_log("  NPC по сходням (%s): %s, высота %.1f из %.1f, до верха %.1f м, путь %s" % [String((L["mon"] as Dictionary).get("type", "?")),
				str(ok_st), z2.position.y - bt.y, tp.y - bt.y, Actor._hd(z2.position, tp), str(z2.route.get("i", "-"))])
			if not ok_st:
				errs.append("NPC не поднялся по сходням (%s)" % String((L["mon"] as Dictionary).get("type", "?")))
			z2.remove()
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	# 2. прочность
	player.main = Inv.make(24)
	player.belt = Inv.make(6)
	player.wear = Inv.make_wear()
	player.belt[0] = Inv.new_stack("hatchet", 1)
	player.sel = 0
	player.changed()
	player.wear_held(10.0)
	if absf(Items.dur_of(player.belt[0]) - (Items.max_dur("hatchet") - 10.0)) > 0.01:
		errs.append("топор не изнашивается: %.1f" % Items.dur_of(player.belt[0]))
	player.belt[0]["dur"] = 0.5
	player.wear_held(1.0)
	if player.belt[0] != null:
		errs.append("сломанный топор не пропал")
	player.wear[1] = Inv.new_stack("armor", 1)
	player.damage(20.0, Vector3.ZERO)
	if Items.dur_of(player.wear[1]) >= Items.max_dur("armor"):
		errs.append("броня не изнашивается от урона")
	player.belt[1] = Inv.new_stack("hatchet", 1)
	player.belt[1]["dur"] = 100.0
	var rc := Player.repair_cost(player.belt[1])
	_log("  ремонт топора 100/%d: %s" % [int(Items.max_dur("hatchet")), Building.cost_text(rc)])
	if rc.is_empty() or rc.has("pipe"):
		errs.append("неверная цена ремонта: %s" % str(rc))
	for r in rc:
		player.give(String(r), int(rc[r]), true)
	if player.repair_blocker(player.belt[1], 0) == "":
		errs.append("ремонт без верстака разрешён")
	if not player.repair_slot(player.belt, 1, 1) or Items.dur_of(player.belt[1]) < Items.max_dur("hatchet"):
		errs.append("ремонт у верстака не сработал")
	for r in rc:
		if player.count(String(r)) != 0:
			errs.append("ремонт не списал %s" % r)
	for id in Items.DURABILITY:
		if not Items.ITEMS.has(id):
			errs.append("прочность у неизвестной вещи " + String(id))
	for id in Items.WEAPONS:
		if id != "fists" and not Items.DURABILITY.has(id):
			errs.append("у оружия %s нет прочности" % id)
	# 3. баланс: меч > мачете > дубина по урону в секунду, винтовка валит бандита одним выстрелом в корпус
	var dps := func(id: String) -> float: return float(Items.WEAPONS[id]["damage"]) / float(Items.WEAPONS[id]["rate"])
	if not (dps.call("sword") > dps.call("machete") and dps.call("machete") > dps.call("club") and dps.call("club") > dps.call("rock")):
		errs.append("баланс ближнего боя: меч %.0f, мачете %.0f, дубина %.0f" % [dps.call("sword"), dps.call("machete"), dps.call("club")])
	if float(Items.WEAPONS["rifle"]["damage"]) < 85.0:
		errs.append("винтовка слабее бандита")
	# 4. добыча: глыба камня — на печь с запасом, дерево — на деревянную стену
	var best_stone := 0
	var best_tree := 0
	for e in world.harvest_all:
		if e["kind"] == "ore" and e["ore"] == "stone":
			best_stone = maxi(best_stone, int(e["max"]))
		elif e["kind"] == "tree":
			best_tree = maxi(best_tree, int(e["max"]))
	_log("  добыча: глыба камня %d, дерево до %d, топор %d/удар, кирка %d/удар" % [best_stone, best_tree, int(Items.WEAPONS["hatchet"]["gather"]["wood"]), int(Items.WEAPONS["pickaxe"]["gather"]["ore"])])
	if best_stone < 500 or best_tree < 250:
		errs.append("ресурсов мало: камень %d, дерево %d" % [best_stone, best_tree])
	player.main = Inv.make(24)
	player.belt = Inv.make(6)
	player.wear = Inv.make_wear()
	player.sel = -1
	player.changed()
	player.hp = 100.0
	for e in errs:
		_log("  ОШИБКА V13: " + str(e))
	_log("лестницы, прочность, баланс v0.13: %s" % ("OK" if errs.is_empty() else "ОШИБКИ (%d)" % errs.size()))
	return errs.is_empty()

## v0.14: ключ-карты, исчезающие ящики, фонарик, прицеливание, выстрел в упор, модули на оружии
func _test_v14() -> bool:
	var errs: Array = []
	if not player.alive:
		player.alive = true
	player.hp = 100000.0
	var keep_pos := player.position
	# 1–2. картинки — квадратные, у ключ-карт есть модель
	for id in ["keycard_green", "keycard_blue", "keycard_red", "flashlight", "att_silencer", "att_laser", "att_flashlight", "att_holo", "att_extmag"]:
		var tx := Icons.tex(id)
		if tx == null:
			errs.append("нет картинки " + id)
		elif tx.get_width() != tx.get_height():
			errs.append("картинка %s не квадратная: %dx%d" % [id, tx.get_width(), tx.get_height()])
	for id in ["keycard_green", "keycard_blue", "keycard_red", "att_holo", "att_silencer"]:
		var hm := Models.held_item(id)
		var n := hm.find_children("*", "MeshInstance3D", true, false).size()
		if n < 3:
			errs.append("у %s нет модели в руке (%d деталей)" % [id, n])
		hm.free()
	# 3. контейнеры: вид по ценности, пустые исчезают, ящики в глуши переезжают
	var models := {}
	var loose: Dictionary = {}
	var fixed: Dictionary = {}
	for it in world.interactables:
		if String(it.get("type", "")) != "container" or not it.has("uid"):
			continue
		var mk := String(it.get("model", ""))
		models[mk] = int(models.get(mk, 0)) + 1
		if it.get("loose", false):
			if loose.is_empty() and float(it["respawn"]) > 0.0:
				loose = it
		elif fixed.is_empty() and float(it["respawn"]) > 0.0 and not it.has("hack") and mk == "military":
			fixed = it
	_log("  контейнеры v14: %s" % str(models))
	for mk in ["case_green", "case_blue", "case_red", "elite"]:
		if not models.has(mk):
			errs.append("нет контейнеров вида " + mk)
	var bb := world.monuments_of("bandit_base")
	if not bb.is_empty():
		var bm: Dictionary = bb[0]
		var elites := 0
		for it in world.interactables:
			if String(it.get("type", "")) == "container" and str(it.get("model", "")) == "elite" and Vector2(it["pos"].x - bm["x"], it["pos"].z - bm["z"]).length() < 40.0:
				elites += 1
		if elites < 2:
			errs.append("в казне банды меньше двух ценных ящиков: %d" % elites)
	if fixed.is_empty() or loose.is_empty():
		errs.append("нет ящика для проверки: монумент %s, глушь %s" % [str(not fixed.is_empty()), str(not loose.is_empty())])
	else:
		for c in [fixed, loose]:
			var p0: Vector3 = c["pos"]
			c["items"] = Inv.make(12)
			on_container_changed(c)
			await get_tree().physics_frame
			var nd: Node3D = c["node"]
			if not c["empty"] or nd.visible or not (c["cs"] as CollisionShape3D).disabled:
				errs.append("опустошённый ящик (%s) не исчез" % String(c["model"]))
			# время прошло, игрок далеко — лут появился снова
			c["timer"] = 0.0
			world.player_pos = Vector3(p0.x + 300.0, p0.y, p0.z)
			world._update_regrowth(0.05)
			world.player_pos = player.position
			await get_tree().physics_frame
			nd = c["node"]
			if c["empty"] or not nd.visible or Inv.is_empty(c["items"]):
				errs.append("ящик (%s) не обновился" % String(c["model"]))
			if is_same(c, loose):
				_log("  ящик в глуши переехал на %.0f м: %s" % [p0.distance_to(c["pos"]), String(c["model"])])
				if p0.distance_to(c["pos"]) < 5.0 or not c.has("at"):
					errs.append("ящик в глуши не переехал")
	# 4. фонарик — отдельная вещь
	player.main = Inv.make(24)
	player.belt = Inv.make(6)
	player.wear = Inv.make_wear()
	player.sel = -1
	player.changed()
	if player.can_flash() or player.light_on():
		errs.append("фонарь светит без фонарика")
	player.belt[0] = Inv.new_stack("flashlight", 1)
	player.sel = 0
	player.flash_on = true
	player.changed()
	player.tick(0.05, true)
	if not player.light_on() or not player.flashlight.visible:
		errs.append("фонарик в руках не светит")
	# 5–6. прицеливание и модули
	player.pitch = 0.0
	player.camera.rotation.x = 0.0
	player.belt[0] = Inv.new_stack("pistol", 1)
	player.belt[0]["mag"] = 10
	player.main[0] = Inv.new_stack("att_silencer", 1)
	player.main[1] = Inv.new_stack("att_extmag", 1)
	player.main[2] = Inv.new_stack("att_laser", 1)
	player.main[3] = Inv.new_stack("att_holo", 1)
	player.changed()
	for k in 4:
		var e: String = player.attach(player.main, k, player.belt, 0)
		if e != "":
			errs.append("модуль не встал: " + e)
	var wrong := Inv.new_stack("att_holo", 1)
	if player.attach([wrong], 0, [Inv.new_stack("rifle", 1)], 0) == "":
		errs.append("коллиматор встал на винтовку")
	var att := Items.att_of(player.belt[0])
	_log("  модули на пистолете: %s, магазин %d" % [str(att), Items.mag_of(player.belt[0])])
	if att.size() != 4 or Items.mag_of(player.belt[0]) != 15:
		errs.append("модули на пистолете: %s, магазин %d" % [str(att), Items.mag_of(player.belt[0])])
	for t in 20:
		player.tick(0.05, true)
	if player.vm.item == null or player.vm.item.get_node_or_null("Att_muzzle") == null or player.vm.item.get_node_or_null("Att_sight") == null:
		errs.append("модули не видны на оружии в руках")
	if player.laser_beam == null or not player.laser_beam.visible:
		errs.append("лазер не светит")
	player.force_ads = true
	for t in 12:
		player.tick(0.05, true)
	var vs := game3d.get_viewport().get_visible_rect().size
	if player.ads_k < 0.99 or player.camera.fov > 55.0:
		errs.append("прицеливание не сработало: k %.2f, обзор %.0f" % [player.ads_k, player.camera.fov])
	elif player.vm.sight != null:
		var sp := player.camera.unproject_position(player.vm.node_global(player.vm.sight))
		var off := (sp - vs / 2.0).length() / vs.y
		_log("  прицел коллиматора от центра экрана: %.3f высоты" % off)
		if off > 0.03:
			errs.append("в прицеле мушка не по центру: %.3f" % off)
	else:
		errs.append("у пистолета нет точки прицеливания")
	# в упор: глаз внутри капсулы мертвеца — пуля всё равно попадает
	var fwd := player.forward()
	var zp := player.position + Vector3(fwd.x, 0, fwd.z).normalized() * 0.25
	var z := Zombie.new()
	z.setup(self, "zombie", zp, {"hp": 500.0})
	actors.append(z)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hp0 := z.hp
	player_shoot(Items.WEAPONS["pistol"], "pistol")
	_log("  выстрел в упор: урон %.0f" % (hp0 - z.hp))
	if z.hp >= hp0:
		errs.append("выстрел в упор не попал")
	actors.erase(z)
	z.remove()
	# винтовка: оптика
	player.belt[0] = Inv.new_stack("rifle", 1)
	player.changed()
	for t in 12:
		player.tick(0.05, true)
	if not player.scoped or player.camera.fov > 30.0:
		errs.append("у винтовки нет оптики: %s, обзор %.0f" % [str(player.scoped), player.camera.fov])
	player.force_ads = false
	for t in 12:
		player.tick(0.05, true)
	if player.scoped or absf(player.camera.fov - Player.FOV) > 0.5:
		errs.append("после прицеливания обзор не вернулся: %.0f" % player.camera.fov)
	# снятие модуля возвращает его в инвентарь
	player.belt[1] = Inv.new_stack("pistol", 1)
	player.belt[1]["att"] = {"mag": "att_extmag"}
	player.belt[1]["mag"] = 15
	player.detach(player.belt, 1, "mag")
	if player.count("att_extmag") != 1 or int(player.belt[1]["mag"]) != 10 or player.count("ammo_pistol") != 5 or player.belt[1].has("att"):
		errs.append("снятие модуля: модулей %d, магазин %d, патронов %d" % [player.count("att_extmag"), int(player.belt[1]["mag"]), player.count("ammo_pistol")])
	player.main = Inv.make(24)
	player.belt = Inv.make(6)
	player.wear = Inv.make_wear()
	player.sel = -1
	player.changed()
	player.tick(0.05, true)
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	player.hp = 100.0
	for e in errs:
		_log("  ОШИБКА V14: " + str(e))
	_log("ящики, фонарик, прицел, модули v0.14: %s" % ("OK" if errs.is_empty() else "ОШИБКИ (%d)" % errs.size()))
	return errs.is_empty()

## NPC идёт к точке (с лестницами); true — дошёл по высоте и почти по месту
func _npc_go(a: Actor, goal: Vector3, limit: float) -> bool:
	var t := 0.0
	var k := 0
	while t < limit:
		a.mv = Vector3.ZERO
		a.climb_vel = Vector3.ZERO
		a.move_to(goal, 3.0, 0.05, 0.6)
		# move_and_slide берёт шаг физики (1/60 с), а не 0.05 — подгоняем скорость
		a.physics_step(0.05, 0.05 * Engine.physics_ticks_per_second)
		t += 0.05
		k += 1
		if k % 4 == 0:
			await get_tree().physics_frame
		if absf(a.position.y - goal.y) < 0.7 and Actor._hd(a.position, goal) < 1.2 and not a.climbing:
			return true
	return false

## Диагностика: заметные детали монументов, в которых нет никакой коллизии (сквозь них можно пройти)
func _probe_nocol() -> void:
	var space := game3d.get_world_3d().direct_space_state
	var found: Array = []
	for e in Monuments.probe:
		var t: Transform3D = e[0]
		var sz: Vector3 = e[1]
		var hx := maxf(sz.x, sz.z)
		if sz.y < 0.5 or hx < 0.4 or minf(sz.x, sz.z) < 0.04:
			continue
		var hit := false
		for k in [Vector3.ZERO, Vector3(0.35, 0, 0), Vector3(-0.35, 0, 0), Vector3(0, 0, 0.35), Vector3(0, 0, -0.35), Vector3(0, 0.3, 0), Vector3(0, -0.3, 0)]:
			var q := PhysicsPointQueryParameters3D.new()
			q.position = t * (sz * k)
			q.collision_mask = 1
			if not space.intersect_point(q, 1).is_empty():
				hit = true
				break
		if not hit:
			found.append(e)
	found.sort_custom(func(a, b): return (a[1] as Vector3).x * (a[1] as Vector3).y * (a[1] as Vector3).z > (b[1] as Vector3).x * (b[1] as Vector3).y * (b[1] as Vector3).z)
	_log("[diag] детали без коллизии: %d из %d" % [found.size(), Monuments.probe.size()])
	var seen := {}
	for e in found:
		var key := "%s %s" % [e[2], str((e[1] as Vector3).snapped(Vector3.ONE * 0.01))]
		if seen.has(key):
			seen[key] += 1
			continue
		seen[key] = 1
		if seen.size() <= 70:
			var lo: Vector3 = e[3]
			_log("  NOCOL %s размер %s в (%.1f, %.1f, %.1f)" % [e[2], str((e[1] as Vector3).snapped(Vector3.ONE * 0.01)), lo.x, lo.y, lo.z])

## v0.15: ранение и второе дыхание, подъём аптечкой, сброс груза, кровавая луна, налёт бандитов на базу
func _test_v15() -> bool:
	var errs: Array = []
	if not player.alive:
		player.alive = true
	player.downed = false
	downed_ok = true
	var keep_pos := player.position
	var keep_day := day
	var keep_hour := hour
	while player.count("medkit") > 0:
		player.take("medkit", 1)
	player.wear = Inv.make_wear()     # без брони — урон считаем как есть
	# 1. одиночная игра: удар, который убил бы, — игрок падает раненым
	player.downs = 0
	player.hp = 40.0
	player.damage(70.0, Vector3.ZERO)
	if not player.alive or not player.downed:
		errs.append("не упал раненым: alive=%s downed=%s" % [player.alive, player.downed])
	elif absf(player.bleed_max - Player.BLEED_SOLO) > 0.01:
		errs.append("время до гибели в одиночке %.1f, а не %.1f" % [player.bleed_max, Player.BLEED_SOLO])
	var b0 := player.bleed_t
	player.damage(20.0, Vector3.ZERO)
	var b1 := player.bleed_t
	if player.alive and player.bleed_t > b0 - 3.0:
		errs.append("добивание лежачего не ускоряет гибель: %.1f → %.1f" % [b0, player.bleed_t])
	# лёжа нельзя бить — только стрелять
	player.tick(0.05, false)
	if player.crouching == false:
		errs.append("раненый не лежит (crouching=false)")
	# 2. второе дыхание: убил врага лёжа — встал
	var fwd := player.forward()
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var zp := player.position + fwd * 3.0
	var z := Zombie.new()
	z.setup_zombie(self, Vector3(zp.x, world.h(zp.x, zp.z), zp.z), 1)
	actors.append(z)
	damage_actor(z, 99999.0, player, fwd)
	if player.downed or absf(player.hp - Player.DOWN_HP) > 0.01:
		errs.append("второе дыхание не подняло: downed=%s hp=%.1f" % [player.downed, player.hp])
	_log("  ранение: упал, добивание %.1f → %.1f с, второе дыхание → hp %.0f" % [b0, b1, player.hp])
	# 3. второе падение короче; аптечка поднимает удержанием E
	player.hp = 5.0
	player.damage(30.0, Vector3.ZERO)
	if not player.downed or absf(player.bleed_max - Player.BLEED_SOLO / 2.0) > 0.01:
		errs.append("второе падение: downed=%s, время %.1f (ждали %.1f)" % [player.downed, player.bleed_max, Player.BLEED_SOLO / 2.0])
	player.give("medkit", 1, true)
	test_hold = true
	for i in 10:
		_tick_holds(0.5, false)
	test_hold = false
	if player.downed or player.count("medkit") != 0:
		errs.append("аптечка не подняла: downed=%s аптечек %d" % [player.downed, player.count("medkit")])
	# 4. без аптечки удержание E — сдаться; истечь кровью — гибель
	player.downs = 0
	player.hp = 5.0
	player.damage(30.0, Vector3.ZERO)
	test_hold = true
	for i in 8:
		_tick_holds(0.5, false)
	test_hold = false
	if player.alive:
		errs.append("«сдаться» не сработало")
	_revive(keep_pos)
	player.hp = 5.0
	player.damage(30.0, Vector3.ZERO)
	player._bleed(Player.BLEED_SOLO + 1.0)
	if player.alive:
		errs.append("не истёк кровью")
	_revive(keep_pos)
	# огромный удар и вода — сразу гибель
	player.hp = 50.0
	player.damage(Player.DOWN_OVERKILL + 50.0, Vector3.ZERO)
	if player.alive:
		errs.append("огромный удар не убил сразу")
	_revive(keep_pos)
	await _frames(2)
	hud.close_panel(true)
	# 5. товарищ лежит: флаг 8, поза ползком, подпись
	var np := NetPlayer.new()
	var at := keep_pos + fwd * 4.0
	at.y = world.h(at.x, at.z)
	np.setup_net(self, 77, "Друг", at)
	np.apply_state(at, 0.0, 0.0, 1 | 8, "pistol")
	for i in 6:
		np.net_tick(1.0 / 60.0)
		await get_tree().process_frame
	_look_at(np.position + Vector3(0, 0.3, 0))
	await _frames(6)
	await _shot("15_downed")
	if not np.downed or np.pose != "downed" or not np.label.text.contains("ранен"):
		errs.append("товарищ не лежит раненым: downed=%s поза %s подпись «%s»" % [np.downed, np.pose, np.label.text])
	if np.chest_pos().y - np.position.y > 0.5:
		errs.append("у раненого товарища грудь высоко: %.2f" % (np.chest_pos().y - np.position.y))
	np.apply_state(at, 0.0, 0.0, 1, "pistol")
	np.net_tick(0.1)
	if np.downed or np.pose != "normal":
		errs.append("товарищ не встал после подъёма")
	np.queue_free()
	player.hp = 100000.0
	downed_ok = false
	# 6. сброс груза: самолёт, парашют, ящик с дымом и хорошей добычей, банды идут к нему
	events.enabled = true
	events.drop_t = 99999.0
	events.raid_t = 99999.0
	day = 2
	hour = 11.0
	var spot := events.pick_drop_spot()
	if world.h(spot.x, spot.z) < 1.4:
		errs.append("груз падает в воду: h=%.1f" % world.h(spot.x, spot.z))
	spawn_gang("raid")          # свободная банда, которая точно пойдёт к грузу
	events.start_drop(spot)
	if events.planes.size() != 1:
		errs.append("самолёт не вылетел")
	await _sim(WorldEvents.PLANE_PATH / WorldEvents.PLANE_SPEED * 0.5 + 1.0)
	if events.chutes.size() != 1:
		errs.append("парашют не сброшен (%d)" % events.chutes.size())
	else:
		var cn: Node3D = events.chutes[0][0]
		var cam := spot + Vector3(16, 0, 16)
		player.position = Vector3(cam.x, world.h(cam.x, cam.z) + 0.2, cam.z)
		await _frames(2)
		if not events.planes.is_empty():
			_look_at((events.planes[0][0] as Node3D).position)
			await _frames(4)
			await _shot("15_plane")
		_look_at(cn.position + Vector3(0, 3.0, 0))
		await _frames(4)
		await _shot("15_chute")
	var sent := gangs.filter(func(g): return g.is_alive() and g.state == "attack" and (g.wp as Vector3).distance_to(spot) < 30.0).size()
	if sent < 1:
		errs.append("банды не пошли к грузу")
	var mk: Array = events._collect_marks()
	if mk.filter(func(m): return String(m["name"]).contains("Груз")).is_empty():
		errs.append("нет метки падающего груза")
	await _sim(WorldEvents.CHUTE_T + 1.0)
	var drop: Dictionary = {}
	for it in world.interactables:
		if String(it.get("kind", "")) == "airdrop":
			drop = it
	if drop.is_empty():
		errs.append("ящик груза не появился")
	else:
		var dd := Vector2((drop["pos"] as Vector3).x - spot.x, (drop["pos"] as Vector3).z - spot.z).length()
		var ids := Inv.to_dict(drop["items"])
		_log("  груз: %.1f м от точки, %s, живёт %d с" % [dd, str(ids), int(drop["life"])])
		if dd > 1.0 or int(ids.get("medkit", 0)) < 2 or int(ids.get("scrap", 0)) < 50:
			errs.append("груз не там или беден: %.1f м, %s" % [dd, str(ids)])
		if float(drop["life"]) < 600.0:
			errs.append("груз исчезнет слишком быстро: %.0f с" % float(drop["life"]))
		var dp: Vector3 = drop["pos"]
		var cam2 := dp + Vector3(5, 0, 4)
		player.position = Vector3(cam2.x, world.h(cam2.x, cam2.z) + 0.2, cam2.z)
		await _frames(2)
		for i in 12:
			events.smoke_t = 0.0
			events.tick_visual(0.12)
			await get_tree().process_frame
		_look_at(dp + Vector3(0, 1.5, 0))
		await _frames(3)
		await _shot("15_airdrop")
		var wd := SaveGame.collect_world(self, false)
		if (wd["bags"] as Array).filter(func(b): return String(b.get("kind", "")) == "airdrop").is_empty():
			errs.append("груз не попадает в сохранение")
		remove_interactable(drop)
	# 7. кровавая луна: каждая 4-я ночь, орда идёт на базу игроков
	if not WorldEvents.blood_night(4) or WorldEvents.blood_night(5) or WorldEvents.blood_night(0):
		errs.append("неверный график кровавой луны")
	var bc := Vector3.ZERO
	for t in 40:
		var a := randf() * TAU
		var c := keep_pos + Vector3(cos(a), 0, sin(a)) * randf_range(20.0, 60.0)
		var ok := true
		for k in [Vector3(-4.5, 0, 0), Vector3(4.5, 0, 0), Vector3(0, 0, 0), Vector3(0, 0, 4.5), Vector3(0, 0, -4.5)]:
			if world.h(c.x + k.x, c.z + k.z) < 1.2 or not world.near_monument(c.x + k.x, c.z + k.z, 6.0).is_empty() or _near_cave(c.x + k.x, c.z + k.z, 8.0):
				ok = false
		if ok:
			bc = c
			break
	if bc == Vector3.ZERO:
		bc = keep_pos + Vector3(10, 0, 10)
	var old_builds: Array = builds
	builds = []                  # постройки прежних тестов не мешают искать «базу»
	var tb: Array = []
	for k in [Vector3(-3, 0, 0), Vector3(0, 0, 0), Vector3(3, 0, 0), Vector3(0, 0, 3), Vector3(0, 0, -3)]:
		var q: Vector3 = bc + k
		q.y = world.h(q.x, q.z)
		tb.append(Building.spawn(self, {"piece": "foundation", "pos": q, "rot": 0.0, "tier": "twig"}))
	var cen = base_center()
	if not (cen is Vector3) or Vector2((cen as Vector3).x - bc.x, (cen as Vector3).z - bc.z).length() > 2.0:
		errs.append("центр базы найден неверно: %s, ждали %s" % [str(cen), str(bc)])
	player.position = bc + Vector3(0, 6.0, 0)
	day = 8
	hour = 21.5
	sky.update(hour)
	if not events.is_blood_moon():
		errs.append("ночь 8 — не кровавая луна")
	var before := actors.size()
	var made := events.spawn_horde()
	var horde: Array = actors.filter(func(a): return a is Zombie and a.horde)
	var goal_ok := horde.filter(func(a): return a.horde_goal is Vector3 and Vector2((a.horde_goal as Vector3).x - bc.x, (a.horde_goal as Vector3).z - bc.z).length() < 3.0).size()
	var brutes := horde.filter(func(a): return a.brute).size()
	_log("  кровавая луна: орда %d (громил %d), идут на базу %d, NPC %d → %d" % [made, brutes, goal_ok, before, actors.size()])
	if made < 8 or goal_ok < made or brutes < 1:
		errs.append("орда кровавой луны: %d, на базу %d, громил %d" % [made, goal_ok, brutes])
	for i in 20:
		events.tick_visual(0.5)
	if sky.blood < 0.5:
		errs.append("небо не краснеет в кровавую луну: %.2f" % sky.blood)
	sky.update(hour)
	if not horde.is_empty():
		player.position = bc + Vector3(0, 1.0, 0)
		await _frames(2)
		_look_at(horde[0].position + Vector3(0, 6.0, 0))
		await _frames(8)
		await _shot("15_blood_moon")
	var d0 := 0.0
	for zz in horde:
		d0 += zz.dist_to(bc)
	for i in 120:
		for zz in horde:
			if is_instance_valid(zz) and zz.alive:
				zz.state = "hunt"
				zz.y_offset = 0.0
				zz.collision_layer = 2
				zz.tick(0.05, 3.0)
		await get_tree().physics_frame
	var d1 := 0.0
	for zz in horde:
		d1 += zz.dist_to(bc) if is_instance_valid(zz) else 0.0
	if d1 > d0 - float(horde.size()) * 4.0:
		errs.append("орда не идёт к базе: %.0f → %.0f м суммарно" % [d0, d1])
	for zz in horde:
		if is_instance_valid(zz):
			zz.remove()
	actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
	# 8. налёт: банда приходит и ломает базу (игрок далеко)
	day = 5
	hour = 12.0
	sky.update(hour)
	for i in 20:
		events.tick_visual(0.5)
	var far := bc + Vector3(150, 0, 0)
	player.position = Vector3(far.x, maxf(world.h(far.x, far.z), 0.0) + 1.0, far.z)
	spawn_gang("raid")
	var gang = events.start_raid()
	if gang == null:
		errs.append("налёт на базу не начался")
	else:
		var gwd := Vector2((gang.wp as Vector3).x - bc.x, (gang.wp as Vector3).z - bc.z).length()
		if gang.state != "siege" or gwd > 6.0:
			errs.append("банда налёта: состояние %s, цель %.1f м от базы" % [gang.state, gwd])
		var hp0 := 0.0
		for b in tb:
			hp0 += float(b["hp"]) if not b.get("removed", false) else 0.0
		var i0 := 0
		for m in gang.members:
			if is_instance_valid(m) and m.alive:
				var a := TAU * float(i0) / 6.0
				var q: Vector3 = bc + Vector3(cos(a) * 6.5, 0, sin(a) * 6.5)
				m.position = Vector3(q.x, world.h(q.x, q.z) + 0.1, q.z)
				m.target = null
				m.alert_t = 0.0
				i0 += 1
		gang.update(0.1)
		if not gang.searching:
			errs.append("банда у базы не начала ломать")
		if not gang.absent:
			errs.append("игрок в 150 м, а налёт считает, что хозяин дома")
		gang.absent = false     # 0.15.2: без хозяина банда ленится; здесь проверяем настоящую осаду
		for i in 240:
			for m in gang.members.duplicate():
				if is_instance_valid(m) and m.alive:
					m.tick(0.05, 3.0)
			await get_tree().physics_frame
		var hp1 := 0.0
		var gone := 0
		for b in tb:
			if b.get("removed", false):
				gone += 1
			else:
				hp1 += float(b["hp"])
		_log("  налёт: бандитов %d, прочность базы %.0f → %.0f, сломано деталей %d" % [i0, hp0, hp1, gone])
		if hp1 > hp0 - 30.0:
			errs.append("бандиты не ломают базу: %.0f → %.0f" % [hp0, hp1])
		var mk2: Array = events._collect_marks()
		if mk2.filter(func(m): return String(m["name"]).contains("Налёт")).is_empty() and gang.is_alive():
			errs.append("нет метки налёта")
		for m in gang.members.duplicate():
			if is_instance_valid(m):
				m.remove()
		gangs.erase(gang)
		events.raid_gang = null
		actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
	for b in tb:
		if not b.get("removed", false):
			Building.remove(self, b)
	builds = old_builds
	# 10. предметы на фундаменте: спальник, верстак и ящик рядом; встают на верх пола и по сетке дома
	var fr := 0.4
	var fp := bc
	fp.y = Building._ground_top(self, fp, fr)
	var fnd := Building.spawn(self, {"piece": "foundation", "pos": fp, "rot": fr, "tier": "wood"})
	var fb := Basis(Vector3.UP, fr)
	var placed_ok := 0
	var made_d: Array = []
	for e in [["sleeping_bag", Vector3(0, 0, -0.95)], ["workbench1", Vector3(0, 0, 0.05)], ["box", Vector3(0.6, 0, 1.0)]]:
		var q: Vector3 = fp + fb * (e[1] as Vector3)
		var why := deploy_block_reason(q, String(e[0]), true, fr)
		if why == "" and place_deploy(String(e[0]), q, fr, true):
			placed_ok += 1
			made_d.append(deploys[deploys.size() - 1])
		else:
			errs.append("на фундамент не встал %s: %s" % [e[0], why])
	# ещё один спальник впритык к верстаку — уже нельзя
	if deploy_space_free(fp + fb * Vector3(0, 0, -0.3), "sleeping_bag", true, fr):
		errs.append("спальник встаёт внутрь верстака")
	# земля, проткнувшая пол, не мешает: точка на 0.5 м выше пола всё равно находит фундамент
	if not is_same(Building.cell_at(self, fp + Vector3(0.4, 0.5, 0.2), 0.75), fnd):
		errs.append("пол под торчащей землёй не найден")
	# прицел на пол: предмет встаёт ровно на верх и поворачивается по сетке дома
	for d in made_d:
		remove_deploy(d)
	player.position = fp + fb * Vector3(0, 0, 1.2) + Vector3(0, 0.02, 0)
	player.velocity = Vector3.ZERO
	player.place_rot = 0.0
	await _frames(2)
	_look_at(fp + fb * Vector3(0.2, 0, -0.6))
	await get_tree().physics_frame
	var spot2: Dictionary = player.deploy_spot("box")
	var dr := wrapf(float(spot2["rot"]) - fr, -PI, PI)
	var grid_ok := absf(wrapf(dr, -PI / 4.0, PI / 4.0)) < 0.01
	_log("  на фундаменте: поставлено %d из 3; прицел → %s, высота %.2f (пол %.2f), поворот по сетке %s" % [placed_ok, str(spot2["ok"]), (spot2["pos"] as Vector3).y, fp.y, grid_ok])
	if not bool(spot2["ok"]) or absf((spot2["pos"] as Vector3).y - fp.y) > 0.02 or not grid_ok:
		errs.append("ящик на фундамент по прицелу: %s (%s), y %.2f vs %.2f, поворот %.2f" % [str(spot2["ok"]), String(spot2["why"]), (spot2["pos"] as Vector3).y, fp.y, dr])
	Building.remove(self, fnd)
	player.position = keep_pos
	# 9. звуки и сохранение состояния событий
	for snd in ["plane", "heart"]:
		if not sfx.streams.has(snd):
			errs.append("нет звука " + snd)
	events.drop_t = 123.0
	var st := events.save_state()
	events.drop_t = 1.0
	events.load_state(st)
	if absf(events.drop_t - 123.0) > 0.01:
		errs.append("таймер самолёта не сохраняется")
	events.enabled = false
	sky.blood = 0.0
	day = keep_day
	hour = keep_hour
	sky.update(hour)
	player.position = keep_pos
	player.hp = 100000.0
	for e in errs:
		_log("V15 ERR: " + str(e))
	_log("v15: ошибок %d" % errs.size())
	return errs.is_empty()

## v0.15.2 «Крепость»: длинный день, шкаф строителя, сильная и слабая сторона стены,
## предупреждения о налёте и кровавой луне, налёт без хозяина
func _test_v152() -> bool:
	var errs: Array = []
	if not player.alive:
		player.alive = true
	player.downed = false
	var keep_pos := player.position
	var keep_day := day
	var keep_hour := hour
	player.hp = 100000.0
	# 1. день 15 минут, ночь 5 минут (0.16)
	hour = 12.0
	var h0 := hour
	update(0.5, false)
	var day_rate := (hour - h0) / 0.5
	hour = 23.0
	h0 = hour
	update(0.5, false)
	var night_rate := (hour - h0) / 0.5
	_log("  сутки: день %.0f с, ночь %.0f с" % [14.7 / day_rate, 9.3 / night_rate])
	if absf(14.7 / day_rate - DayNight.DAY_SEC) > 5.0 or absf(9.3 / night_rate - DayNight.NIGHT_SEC) > 5.0 or DayNight.DAY_SEC < 850.0 or DayNight.NIGHT_SEC < 280.0 or DayNight.NIGHT_SEC > 320.0:
		errs.append("длина суток: день %.0f с, ночь %.0f с" % [14.7 / day_rate, 9.3 / night_rate])
	# место под базу: ровная суша без монументов
	var bc := Vector3.ZERO
	for t in 60:
		var a := randf() * TAU
		var c := keep_pos + Vector3(cos(a), 0, sin(a)) * randf_range(20.0, 70.0)
		var ok := true
		for k in [Vector3(-4.5, 0, -4.5), Vector3(4.5, 0, 4.5), Vector3(0, 0, 0), Vector3(-4.5, 0, 4.5), Vector3(4.5, 0, -4.5), Vector3(0, 0, 9.0)]:
			if world.h(c.x + k.x, c.z + k.z) < 1.2 or not world.near_monument(c.x + k.x, c.z + k.z, 8.0).is_empty() or _near_cave(c.x + k.x, c.z + k.z, 8.0):
				ok = false
		if ok:
			bc = c
			break
	if bc == Vector3.ZERO:
		bc = keep_pos + Vector3(12, 0, 12)
	var old_builds: Array = builds
	builds = []
	var tb: Array = []
	var fy := Building._ground_top(self, bc, 0.0)
	for k in [Vector3(0, 0, 0), Vector3(3, 0, 0), Vector3(-3, 0, 0), Vector3(0, 0, -3)]:
		tb.append(Building.spawn(self, {"piece": "foundation", "pos": Vector3(bc.x + k.x, fy, bc.z + k.z), "rot": 0.0, "tier": "wood"}))
	var f0: Dictionary = tb[0]
	# наружная стена на краю f0 (+Z — снаружи пусто), внутренняя — между f0 и f(0,0,-3)
	var w_out := Building.spawn(self, {"piece": "wall", "pos": (f0["base"] as Vector3) + Vector3(0, 0, 1.5), "rot": 0.0, "tier": "wood"})
	var w_mid := Building.spawn(self, {"piece": "wall", "pos": (f0["base"] as Vector3) + Vector3(0, 0, -1.5), "rot": 0.0, "tier": "wood"})
	tb.append(w_out)
	tb.append(w_mid)
	# 2. сильная и слабая сторона стены
	var wb: Vector3 = w_out["base"]
	var p_out := wb + Vector3(0, 1.0, 1.2)
	var p_in := wb + Vector3(0, 1.0, -1.2)
	var so := Building.wall_side(self, w_out, p_out)
	var si := Building.wall_side(self, w_out, p_in)
	var sm := Building.wall_side(self, w_mid, (w_mid["base"] as Vector3) + Vector3(0, 1.0, 1.0))
	var hp := float(w_out["hp"])
	damage_build(w_out, 10.0, false, "", p_out)
	var d_out := hp - float(w_out["hp"])
	hp = float(w_out["hp"])
	damage_build(w_out, 10.0, false, "", p_in)
	var d_in := hp - float(w_out["hp"])
	hp = float(w_mid["hp"])
	damage_build(w_mid, 10.0, false, "", (w_mid["base"] as Vector3) + Vector3(0, 1.0, 1.0))
	var d_mid := hp - float(w_mid["hp"])
	# удар топором игрока изнутри и снаружи
	player.position = p_in - Vector3(0, 1.0, 0)
	hp = float(w_out["hp"])
	Building.melee_hit(self, w_out, Items.WEAPONS["hatchet"], "hatchet", wb + Vector3(0, 1.5, -0.1))
	var m_in := hp - float(w_out["hp"])
	player.position = p_out - Vector3(0, 1.0, 0)
	hp = float(w_out["hp"])
	Building.melee_hit(self, w_out, Items.WEAPONS["hatchet"], "hatchet", wb + Vector3(0, 1.5, 0.1))
	var m_out := hp - float(w_out["hp"])
	_log("  стороны стены: снаружи %d, изнутри %d, между клетками %d; зомби %.2f / %.2f / %.2f, топор игрока изнутри %.1f, снаружи %.1f" % [so, si, sm, d_out, d_in, d_mid, m_in, m_out])
	if so != 1 or si != -1 or sm != 0:
		errs.append("стороны стены определены неверно: %d %d %d" % [so, si, sm])
	if absf(d_out - 1.2 * Building.SIDE_OUT_K) > 0.01 or absf(d_in - 1.2 * Building.SIDE_IN_K) > 0.01 or absf(d_mid - 1.2) > 0.01:
		errs.append("урон по сторонам стены: %.2f %.2f %.2f" % [d_out, d_in, d_mid])
	if m_in < m_out * 3.0:
		errs.append("изнутри стена разбирается не быстрее: %.1f против %.1f" % [m_in, m_out])
	# 3. шкаф строителя
	var cup := spawn_deploy_local("cupboard", (f0["base"] as Vector3) + Vector3(0.6, 0, -0.5), 0.0)
	if not cup.has("items") or (cup["items"] as Array).size() != int(Deploy.SLOTS["cupboard"]):
		errs.append("у шкафа нет ячеек")
	w_out["hp"] = 100.0
	w_out["hit_t"] = elapsed - 100.0
	f0["hp"] = 200.0
	f0["hit_t"] = elapsed - 100.0
	var far_f := Building.spawn(self, {"piece": "foundation", "pos": bc + Vector3(40, 0, 0), "rot": 0.0, "tier": "twig"})
	tb.append(far_f)
	far_f["hp"] = 10.0
	# пустой шкаф ничего не чинит
	Deploy.tick_cupboard(self, cup, Deploy.CUP_TICK + 0.1)
	if float(w_out["hp"]) != 100.0:
		errs.append("пустой шкаф починил стену")
	Inv.add(cup["items"], "wood", 1000)
	Deploy.tick_cupboard(self, cup, Deploy.CUP_TICK + 0.1)
	var wood_left := Inv.count(cup["items"], "wood")
	var hp_w1 := float(w_out["hp"])
	var hp_f1 := float(f0["hp"])
	if hp_w1 <= 100.0 or wood_left >= 1000:
		errs.append("шкаф не чинит стену: hp %.1f, дерево %d" % [hp_w1, wood_left])
	if hp_f1 <= 200.0:
		errs.append("шкаф не чинит деревянный фундамент: %.1f" % hp_f1)
	if float(far_f["hp"]) != 10.0:
		errs.append("шкаф чинит деталь в 40 м")
	# по стене только что били — ждёт
	build_op(w_out, "damage", 5.0)
	var hp_w2 := float(w_out["hp"])
	Deploy.tick_cupboard(self, cup, Deploy.CUP_TICK + 0.1)
	if float(w_out["hp"]) > hp_w2 + 0.01:
		errs.append("шкаф чинит стену прямо во время удара")
	# каменную деталь деревом не починить
	f0["tier"] = "stone"
	f0["hp"] = 100.0
	f0["hit_t"] = elapsed - 100.0
	Deploy.tick_cupboard(self, cup, Deploy.CUP_TICK + 0.1)
	var hp_s1 := float(f0["hp"])
	Inv.add(cup["items"], "stones", 500)
	Deploy.tick_cupboard(self, cup, Deploy.CUP_TICK + 0.1)
	_log("  шкаф: стена 100 → %.1f за порцию (дерево 1000 → %d), камень без камней %.1f, с камнями %.1f" % [hp_w1, wood_left, hp_s1, float(f0["hp"])])
	if hp_s1 > 100.01 or float(f0["hp"]) <= 100.0:
		errs.append("ремонт камня: без камней %.1f, с камнями %.1f" % [hp_s1, float(f0["hp"])])
	f0["tier"] = "wood"
	f0["hp"] = Building.max_hp("foundation", "wood")
	# в шкаф кладут только материалы; лампочка горит; шкаф сохраняется
	hud.inv_ui.cont = cup
	if hud.inv_ui._can_place("cont", 0, "pistol") or not hud.inv_ui._can_place("cont", 0, "metal_frag"):
		errs.append("шкаф принимает не те предметы")
	hud.inv_ui.cont = {}
	_tick_crafting(0.01)
	var lamp: Node3D = (cup["model"] as Node3D).get_node_or_null("Glow")
	if lamp == null or not lamp.visible:
		errs.append("лампочка шкафа не горит")
	var wd := SaveGame.collect_world(self, false)
	var saved: Array = (wd["deploys"] as Array).filter(func(x): return String(x["kind"]) == "cupboard")
	if saved.is_empty() or Inv.count(saved[0]["items"], "wood") <= 0:
		errs.append("шкаф не попадает в сохранение")
	if not Crafting.RECIPES.has("cupboard") or not Items.ITEMS.has("cupboard") or not Icons.has("cupboard"):
		errs.append("у шкафа нет рецепта, предмета или иконки")
	if not prompt_for(cup).contains("чинит"):
		errs.append("подсказка шкафа: " + prompt_for(cup))
	remove_deploy(cup)
	# 4. предупреждение о налёте: дым над лагерем, метка, потом сам налёт
	events.enabled = true
	events.drop_t = 99999.0
	events.raid_gang = null
	events.raid_pending = false
	day = 5
	hour = 10.0
	sky.update(hour)
	player.position = bc + Vector3(150, 0, 0)
	player.position.y = maxf(world.h(player.position.x, player.position.z), 0.0) + 1.0
	events.raid_t = WorldEvents.RAID_WARN - 1.0
	events.tick(0.1)
	events.tick_visual(0.6)
	var mk: Array = events._collect_marks()
	var mk_ok := not mk.filter(func(m): return String(m["name"]).contains("собирается")).is_empty()
	_log("  предупреждение о налёте: ждём %s, дым %d, метка %s" % [events.raid_pending, events.warn_smoke.size(), mk_ok])
	if not events.raid_pending or events.warn_smoke.is_empty() or not mk_ok:
		errs.append("нет предупреждения о налёте: %s, дым %d, метка %s" % [events.raid_pending, events.warn_smoke.size(), mk_ok])
	spawn_gang("raid")
	events.raid_t = 0.05
	events.tick(0.1)
	var gang = events.raid_gang
	if gang == null or events.raid_pending:
		errs.append("после предупреждения налёт не начался")
	# 5. хозяина нет дома: банда обчищает ящик и уходит с добычей
	var bxp := bc + Vector3(1.0, 0, 6.0)
	bxp.y = world.h(bxp.x, bxp.z)
	var box := spawn_deploy_local("box", bxp, 0.0)
	Inv.add(box["items"], "scrap", 300)
	Inv.add(box["items"], "cloth", 50)
	Inv.add(box["items"], "medkit", 2)
	var made_bags: Array = []
	if gang != null:
		var i0 := 0
		for m in gang.members:
			if is_instance_valid(m) and m.alive:
				var a := TAU * float(i0) / 6.0
				var q: Vector3 = bc + Vector3(cos(a) * 7.0, 0, 6.0 + sin(a) * 4.0)
				m.position = Vector3(q.x, world.h(q.x, q.z) + 0.1, q.z)
				m.target = null
				m.alert_t = 0.0
				i0 += 1
		gang.wp = bc
		gang.update(0.1)
		if not gang.searching or not gang.absent or absf(gang.timer - WorldEvents.ABSENT_TIME) > 1.0:
			errs.append("налёт без хозяина: searching=%s absent=%s timer=%.0f" % [gang.searching, gang.absent, gang.timer])
		var hp0 := 0.0
		for b in tb:
			hp0 += float(b["hp"]) if not b.get("removed", false) else 0.0
		for i in 260:
			for m in gang.members.duplicate():
				if is_instance_valid(m) and m.alive:
					m.target = null
					m.alert_t = 0.0
					m.tick(0.05, 3.0)
			await get_tree().physics_frame
		var hp1 := 0.0
		for b in tb:
			hp1 += float(b["hp"]) if not b.get("removed", false) else 0.0
		var ns: int = gang.stolen_count()
		_log("  налёт без хозяина: украдено стопок %d, в ящике осталось %d, прочность базы %.0f → %.0f" % [ns, (box["items"] as Array).filter(func(x): return x != null).size(), hp0, hp1])
		if ns < 1:
			errs.append("бандиты не обчищают ящик без хозяина")
		# хозяин вернулся — налёт настоящий
		var keep_p := player.position
		player.position = bc + Vector3(0, 1.0, 20.0)
		gang.update(0.1)
		if gang.absent:
			errs.append("хозяин вернулся, а бандиты всё ещё «без хозяина»")
		player.position = keep_p
		# снова без хозяина и время вышло — уходят с добычей домой
		gang.absent = true
		gang.timer = 0.0
		gang.update(0.1)
		if gang.state != "return":
			errs.append("банда с добычей не ушла домой: %s" % gang.state)
		# убитый налётчик роняет украденное
		var thief = null
		for m in gang.members:
			if is_instance_valid(m) and m.alive and not (m.stolen as Array).is_empty():
				thief = m
		if thief != null:
			var nb := world.interactables.size()
			damage_actor(thief, 99999.0, player, Vector3.FORWARD)
			for it in world.interactables.slice(nb):
				if String(it.get("name", "")).contains("вашими"):
					made_bags.append(it)
			if made_bags.is_empty():
				errs.append("убитый вор не уронил украденное")
		for m in gang.members.duplicate():
			if is_instance_valid(m):
				m.remove()
		gangs.erase(gang)
		events.raid_gang = null
		actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
	for it in made_bags:
		remove_interactable(it)
	remove_deploy(box)
	# 6. за минуту до кровавой луны — вой
	day = 8
	hour = 20.3 - 50.0 * 14.7 / DayNight.DAY_SEC
	events.warned2_day = -1
	events.tick_visual(0.1)
	if events.warned2_day != 8:
		errs.append("нет воя за минуту до кровавой луны")
	var st := events.save_state()
	events.raid_pending = true
	events.load_state(st)
	if events.raid_pending:
		errs.append("ожидание налёта не сохраняется")
	# уборка
	for w in events.warn_smoke:
		if is_instance_valid(w[2]):
			(w[2] as Node3D).queue_free()
	events.warn_smoke.clear()
	events.raid_t = 99999.0
	events.enabled = false
	for b in tb:
		if not b.get("removed", false):
			Building.remove(self, b)
	builds = old_builds
	sky.blood = 0.0
	day = keep_day
	hour = keep_hour
	sky.update(hour)
	player.position = keep_pos
	player.hp = 100000.0
	for e in errs:
		_log("V152 ERR: " + str(e))
	_log("v0.15.2: ошибок %d" % errs.size())
	return errs.is_empty()

## v0.17: биомы и большой остров
func _test_v17() -> bool:
	var errs: Array = []
	if not player.alive:
		player.alive = true
	player.downed = false
	player.hp = 100000.0
	var keep_pos := player.position
	var keep_hour := hour
	var T: Terrain = world.terrain
	# 1. остров больше прежнего, на суше все шесть биомов
	var land := 0
	var cnt := {}
	var step := 8.0
	var x := -Terrain.WORLD_SIZE / 2.0
	while x < Terrain.WORLD_SIZE / 2.0:
		var z := -Terrain.WORLD_SIZE / 2.0
		while z < Terrain.WORLD_SIZE / 2.0:
			if world.h(x, z) > 0.5:
				land += 1
				var b := T.biome(x, z)
				cnt[b] = int(cnt.get(b, 0)) + 1
			z += step
		x += step
	var area := land * step * step
	_log("биомы: суша %.2f км², %s" % [area / 1e6, str(cnt)])
	if area < 420000.0:
		errs.append("остров мал: %.0f м²" % area)
	for b in range(1, 7):
		if float(cnt.get(b, 0)) / maxf(1.0, land) < 0.04:
			errs.append("биома «%s» почти нет: %d" % [Terrain.biome_name(b), int(cnt.get(b, 0))])
	if int(cnt.get(Terrain.B_BEACH, 0)) == 0:
		errs.append("нет пляжей")
	# 2. растительность по биомам
	var trees := {}
	var wrong := {}
	for e in world.harvest_all:
		if e["kind"] != "tree" and e["kind"] != "cactus":
			continue
		var tp := String(e["type"])
		trees[tp] = int(trees.get(tp, 0)) + 1
		var p: Vector3 = e["pos"]
		var bd := T.biome_dom(p.x, p.z)
		var ok := true
		match tp:
			"cactus":
				ok = bd == Terrain.B_DESERT
			"jtree":
				ok = bd == Terrain.B_JUNGLE
			"spine":
				ok = bd == Terrain.B_SNOW or bd == Terrain.B_MOUNT
		if not ok:
			wrong[tp] = int(wrong.get(tp, 0)) + 1
	_log("деревья по видам: %s, не в своём биоме: %s" % [str(trees), str(wrong)])
	for tp in ["palm", "tree", "pine", "jtree", "spine", "cactus"]:
		if int(trees.get(tp, 0)) < 30:
			errs.append("мало деревьев «%s»: %d" % [tp, int(trees.get(tp, 0))])
	for tp in wrong:
		if int(wrong[tp]) > 0:
			errs.append("«%s» растёт не в своём биоме: %d" % [tp, int(wrong[tp])])
	# 3. руда гуще в горах, снегах и пустыне
	var ore_rich := 0
	var ore_all := 0
	for e in world.harvest_all:
		if e["kind"] == "ore":
			ore_all += 1
			var b2 := T.biome((e["pos"] as Vector3).x, (e["pos"] as Vector3).z)
			if b2 == Terrain.B_MOUNT or b2 == Terrain.B_SNOW or b2 == Terrain.B_DESERT:
				ore_rich += 1
	_log("глыб: %d, из них в горах/снегах/пустыне %d" % [ore_all, ore_rich])
	if ore_all < 200 or ore_rich * 2 < ore_all:
		errs.append("руда распределена неверно: %d из %d" % [ore_rich, ore_all])
	# 4. монументы: три деревни в зелёных биомах, вторые руины и самолёт
	var vill := world.monuments_of("village")
	if vill.size() != 3:
		errs.append("деревень %d, нужно 3" % vill.size())
	for v in vill:
		var vb := T.biome_dom(float(v["x"]), float(v["z"]))
		if vb == Terrain.B_SNOW or vb == Terrain.B_MOUNT:
			errs.append("деревня %s в биоме %s" % [String(v["villageName"]), Terrain.biome_name(vb)])
	if world.monuments_of("ruins").size() < 2 or world.monuments_of("plane").size() < 2:
		errs.append("нет вторых руин или самолёта")
	var names: Array = []
	for m in world.monuments:
		names.append("%s (%s)" % [String(m["name"]), Terrain.biome_name(T.biome_dom(float(m["x"]), float(m["z"])))])
	_log("монументы: " + ", ".join(names))
	# 5. климат: пустыня днём сушит, в снегах холодно без огня
	var cen: Array = T.centers
	var spot := func(b: int) -> Vector3:
		var c: Vector2 = cen[b - 1]
		for i in 400:
			var a := randf() * TAU
			var r := randf() * 160.0
			var px := c.x + cos(a) * r
			var pz := c.y + sin(a) * r
			if T.biome(px, pz) == b and world.h(px, pz) > 3.0 and T.slope(px, pz) < 0.3 and world.near_monument(px, pz, 6.0).is_empty() and not _near_cave(px, pz, 8.0):
				return Vector3(px, world.h(px, pz) + 0.3, pz)
		return Vector3.INF
	hour = 12.0
	sky.update(hour)
	var keep_w := player.weapon
	if player.weapon == "torch":
		player.weapon = "fists"
	var ds: Vector3 = spot.call(Terrain.B_DESERT)
	var ss: Vector3 = spot.call(Terrain.B_SNOW)
	var fs: Vector3 = spot.call(Terrain.B_FOREST)
	if ds == Vector3.INF or ss == Vector3.INF or fs == Vector3.INF:
		errs.append("не нашлось точек в пустыне/снегах/лесу")
	else:
		# климат (0.18) считается по ощущаемой температуре: сразу выставляем её равной окружающей
		climate_off = false
		player.wet = 0.0      # 0.20: мокрый мёрзнет на 7 °C — после заплыва в сценариях до этого игрок ещё не обсох
		var keep_wear: Array = player.wear.duplicate(true)
		for wi in player.wear.size():
			player.wear[wi] = null
		var feel := func(p: Vector3) -> Vector2:
			player.position = p
			player.temp = player.env_temp()
			return player._climate()
		var k1: Vector2 = feel.call(ds)
		if k1.y < Player.CLIMATE_DESERT_THIRST - 0.01 or player.biome != Terrain.B_DESERT:
			errs.append("в пустыне днём жажда не сильнее: %s, биом %d, %.1f °C" % [str(k1), player.biome, player.temp])
		if player.temp < Player.TEMP_HOT_BADGE:
			errs.append("в пустыне днём не жарко: %.1f °C" % player.temp)
		var kf: Vector2 = feel.call(fs)
		if kf != Vector2.ONE:
			errs.append("в лесу климат не обычный: %s, %.1f °C" % [str(kf), player.temp])
		var k2: Vector2 = feel.call(ss)
		if not player.cold or k2.x < 1.5 or player.temp >= Player.TEMP_FREEZE:
			errs.append("в снегах не холодно: %s, %.1f °C" % [str(k2), player.temp])
		var t_naked := player.temp
		world.fires.append(ss + Vector3(2, 0, 0))
		var k3: Vector2 = feel.call(ss)
		world.fires.pop_back()
		if player.cold or k3 != Vector2.ONE:
			errs.append("костёр не греет в снегах: %s, %.1f °C" % [str(k3), player.temp])
		# одежда греет: куртка из шкур и шапка
		player.wear[0] = Inv.new_stack("hide_hood", 1)
		player.wear[1] = Inv.new_stack("hide_vest", 1)
		player.wear[2] = Inv.new_stack("hide_pants", 1)
		var t_dressed: float = player.env_temp()
		_log("снега днём: без одежды %.1f °C, в шкурах %.1f °C, у костра %.1f °C" % [t_naked, t_dressed, player.temp])
		if t_dressed < t_naked + 3.0:
			errs.append("одежда не греет: %.1f → %.1f °C" % [t_naked, t_dressed])
		for wi in player.wear.size():
			player.wear[wi] = null
		# голод в снегах за минуту растёт быстрее, чем в лесу
		player.food = 100.0
		player.hp = 100.0
		player.position = ss
		player.temp = player.env_temp()
		for i in 60:
			player.position = ss
			player.velocity = Vector3.ZERO
			player.tick(1.0, false, false)
		var lost_snow := 100.0 - player.food
		if player.hp >= 99.0:
			errs.append("мороз не ранит: здоровье %.1f" % player.hp)
		player.hp = 100.0
		player.food = 100.0
		player.position = fs
		player.temp = player.env_temp()
		for i in 60:
			player.position = fs
			player.velocity = Vector3.ZERO
			player.tick(1.0, false, false)
		var lost_forest := 100.0 - player.food
		_log("голод за минуту: в снегах %.2f, в лесу %.2f" % [lost_snow, lost_forest])
		if lost_snow < lost_forest * 1.4:
			errs.append("в снегах голод не сильнее")
		for wi in player.wear.size():
			player.wear[wi] = keep_wear[wi] if wi < keep_wear.size() else null
		player.hp = 100.0
		player.temp = 22.0
		climate_off = true
		# сообщение о входе в биом
		player.position = ds
		player._climate()
		biome_shown = -1
		_biome_tick(1.0)
		_biome_tick(1.5)
		if biome_shown != Terrain.B_DESERT:
			errs.append("нет сообщения о входе в пустыню")
	# 6. звери держатся своих биомов
	var good := 0
	for i in 20:
		var ap := _animal_spot(0.0, "boar")
		if ap != Vector3.INF and (ANIMAL_BIOMES["boar"] as Array).has(T.biome(ap.x, ap.z)):
			good += 1
	if good < 15:
		errs.append("кабаны появляются не в джунглях и лесу: %d из 20" % good)
	# 7. карта: размер и цвет пустыни
	if world.map_image.get_width() != 512:
		errs.append("карта не 512 px")
	elif ds != Vector3.INF:
		var mp := hud._w2map(ds)
		var mc := world.map_image.get_pixel(int(mp.x), int(mp.y))
		if mc.r < mc.b + 0.1:
			errs.append("пустыня на карте не песочная: %s" % str(mc))
	# виды биомов — для проверки скриншотами
	hud.close_panel(true)
	for b in [Terrain.B_JUNGLE, Terrain.B_DESERT, Terrain.B_SNOW, Terrain.B_MOUNT]:
		var sp: Vector3 = spot.call(b)
		if sp == Vector3.INF:
			continue
		player.position = sp + Vector3(0, 1.5, 0)
		var c2: Vector2 = cen[b - 1]
		_look_at(Vector3(c2.x, world.h(c2.x, c2.y) + 4.0, c2.y))
		await _frames(25)
		await _shot("17_" + String(["", "jungle", "", "", "mountains", "desert", "snow"][b]))
	player.position = keep_pos
	hud.open_map()
	await _frames(8)
	await _shot("17_map")
	hud.close_panel(true)
	hour = keep_hour
	sky.update(hour)
	player.weapon = keep_w
	player.hp = 100000.0
	player.food = 100.0
	player.water = 100.0
	for e in errs:
		_log("V17 ERR: " + str(e))
	_log("v0.17: ошибок %d" % errs.size())
	return errs.is_empty()

## v0.18: стрелы-снаряды, тела с инвентарём, отравление и тошнота, температура, разделка, топливо и светильники, наполнение биомов
func _test_v18() -> bool:
	var errs: Array = []
	if not player.alive:
		player.alive = true
	player.downed = false
	player.hp = 100000.0
	var keep_pos := player.position
	var keep_hour := hour
	hour = 23.0
	sky.update(hour)
	var T: Terrain = world.terrain
	# ровное открытое место (без деревьев между игроком и целью)
	var p0 := Vector3.INF
	for t in 3000:
		var a := randf() * TAU
		var d := sqrt(randf()) * Terrain.ISLAND_RADIUS * 0.85
		var x := cos(a) * d
		var z := sin(a) * d
		var hh := world.h(x, z)
		if hh < 3.0 or T.slope(x, z) > 0.12 or T.slope(x + 12.0, z) > 0.15 or not world.near_monument(x, z, 25.0).is_empty() or _near_cave(x, z, 25.0):
			continue
		var e0 := Vector3(x, hh + 1.6, z)
		var e1 := Vector3(x + 12.0, world.h(x + 12.0, z) + 1.2, z)
		if absf(world.h(x + 12.0, z) - hh) > 1.0 or not line_of_sight(e0, e1) or not world.harvest_near(Vector3(x + 6.0, hh, z), 7.0).is_empty():
			continue
		p0 = Vector3(x, hh + 0.2, z)
		break
	if p0 == Vector3.INF:
		errs.append("нет ровного места для проверки стрел")
		p0 = keep_pos
	player.position = p0
	player.velocity = Vector3.ZERO
	# 1. баллистика: стрела падает по дуге и смотрит по полёту
	var from := p0 + Vector3(0, 45.0, 0)
	var e: Dictionary = arrows.shoot(from, Vector3(0, 0, Arrows.SPEED), {"player": false, "auth": false})
	await _sim(0.8)
	var drop: float = from.y - (e["pos"] as Vector3).y
	var nd: Node3D = e["node"]
	var look: float = (-nd.basis.z).normalized().dot((e["vel"] as Vector3).normalized()) if is_instance_valid(nd) else 0.0
	_log("стрела: за 0.8 с упала на %.2f м, пролетела %.1f м, направление %.3f" % [drop, (e["pos"] as Vector3).z - from.z, look])
	# падение сверяем с пройденным путём: при 1 к/с (снимки) стрела успевает пролететь меньше, но дуга та же
	var ar_flown: float = (e["pos"] as Vector3).z - from.z
	var ar_t: float = ar_flown / Arrows.SPEED
	var ar_want: float = 0.5 * Arrows.GRAV * ar_t * ar_t
	if ar_flown < 20.0 or drop < ar_want * 0.6 or drop > ar_want * 1.6 + 0.2 or look < 0.97:
		errs.append("стрела летит не по баллистике: падение %.2f м (ждём %.2f за %.1f м), направление %.3f" % [drop, ar_want, ar_flown, look])
	if arrows.flying.has(e):
		arrows.flying.erase(e)
		arrows._drop(e)
	# 2. попадание в зомби: урон, стрела торчит в теле
	var z := Zombie.new()
	var zp := p0 + Vector3(12.0, 0, 0)
	z.setup_zombie(self, Vector3(zp.x, world.h(zp.x, zp.z), zp.z), day)
	z.y_offset = 0.0
	z.collision_layer = 2
	z.state = "hunt"
	z.max_hp = 600.0
	z.hp = 600.0
	actors.append(z)
	await get_tree().physics_frame
	var zhp := z.hp
	var eye := player.eye_pos()
	var aim := z.chest_pos()
	var st0 := arrows.stuck.size()
	arrows.shoot(eye, Arrows.aim_vel(eye, aim, Arrows.SPEED), {"src": player, "dmg": 45.0, "player": true, "auth": true, "wid": "bow"})
	await _sim(0.6)
	# стрела NPC — с метра и после первой: идущий мертвец не успевает уйти с её пути
	arrows.shoot(z.chest_pos() + Vector3(0, 0, 1.0), Vector3(0, 0, -Arrows.NPC_SPEED), {"player": false, "auth": false})
	await _sim(0.25)
	var mine: Array = arrows.stuck.filter(func(x): return x["actor"] == z and bool(x["player"]))
	var npcs: Array = arrows.stuck.filter(func(x): return x["actor"] == z and not bool(x["player"]))
	_log("зомби: здоровье %.0f → %.0f, стрел в нём %d, торчит стрел игрока %d, NPC %d" % [zhp, z.hp, z.arrows_in, mine.size(), npcs.size()])
	if z.hp >= zhp or z.arrows_in != 1 or mine.size() != 1:
		errs.append("стрела игрока не попала или не осталась в зомби")
	if npcs.size() != 1 or float(npcs[0]["t"]) <= 0.0 or float(npcs[0]["t"]) > Arrows.NPC_STUCK:
		errs.append("стрела NPC в теле не исчезнет через 5 минут")
	# 3. смерть: тело остаётся лежать, лут и стрела — в его инвентаре
	damage_actor(z, 99999.0, player, Vector3.FORWARD)
	var body: Dictionary = z.body_it
	await _sim(3.0)
	var gy := world.h(z.position.x, z.position.z)
	if body.is_empty() or not world.interactables.has(body) or not z.corpse or not is_instance_valid(z):
		errs.append("убитый зомби не оставил тело")
	else:
		var n_st: int = (body["items"] as Array).filter(func(x): return x != null).size()
		_log("тело зомби: высота над землёй %.2f, стопок %d, стрел %d, «%s»" % [z.position.y - gy, n_st, Inv.count(body["items"], "arrow"), prompt_for(body)])
		if z.position.y < gy - 0.5:
			errs.append("тело проваливается под землю")
		if Inv.count(body["items"], "arrow") != 1:
			errs.append("стрелы игрока нет в инвентаре тела")
		if actors.has(z):
			errs.append("тело осталось в списке NPC")
		# стрелы NPC пропадают через 5 минут, стрела игрока — нет
		arrows.tick(Arrows.NPC_STUCK + 1.0)
		var left_npc: int = arrows.stuck.filter(func(x): return x["actor"] == z and not bool(x["player"])).size()
		if left_npc != 0 or Arrows.player_arrows_in(z).size() != 1:
			errs.append("через 5 минут: стрел NPC %d (нужно 0), игрока %d (нужно 1)" % [left_npc, Arrows.player_arrows_in(z).size()])
		# скриншот: тело со стрелой
		player.position = z.position + Vector3(-2.2, 0.2, 0.6)
		hour = 12.0
		sky.update(hour)
		_look_at(z.position + Vector3(0, 0.3, 0))
		await _frames(10)
		await _shot("18_body_arrow")
		# забираем стрелу: торчащая исчезает
		var ar0 := player.count("arrow")
		Inv.remove(body["items"], "arrow", 1)
		player.give("arrow", 1, true)
		on_container_changed(body)
		if Arrows.player_arrows_in(z).size() != 0 or player.count("arrow") != ar0 + 1:
			errs.append("вынутая из тела стрела всё ещё торчит")
		remove_interactable(body)
		await _frames(2)
		if is_instance_valid(z):
			errs.append("убранное тело не удалено со сцены")
	# 4. отравление и тошнота
	player.hp = 100.0
	player.food = 100.0
	player.water = 100.0
	player.cure_poison()
	player.add_poison()
	player.add_poison()
	hud._update_effects(player)
	var ptxt := hud.effect_text("poison")
	if player.poison != 2 or not ptxt.begins_with("Отравление 2/3"):
		errs.append("отравление не копится: стадия %d, плашка «%s»" % [player.poison, ptxt])
	var f0 := player.food
	player._tick_poison(10.0)
	if player.food > f0 - 3.0 or player.hp >= 100.0:
		errs.append("отравление не тратит сытость/здоровье: %.1f → %.1f, здоровье %.1f" % [f0, player.food, player.hp])
	player.add_poison()
	hud._update_effects(player)
	if player.nausea_t <= 0.0 or player.poison != 0 or hud.effect_text("nausea") == "" or hud.effect_text("poison") != "":
		errs.append("третья стадия не превратилась в тошноту")
	var w0 := player.water
	var fd0 := player.food
	player.vomit_t = 0.0
	player._tick_poison(0.1)
	_log("тошнота: вода %.0f → %.0f, сытость %.0f → %.0f, приступ %.2f" % [w0, player.water, fd0, player.food, player.vomit_fx])
	if player.water > w0 - 8.0 or player.food > fd0 - 6.0 or player.vomit_fx <= 0.0:
		errs.append("рвота не отнимает воду и сытость")
	player._apply_use(Items.ITEMS["herbs"])
	if player.nausea_t > 0.0 or player.poison != 0:
		errs.append("целебные травы не сняли тошноту")
	# 5. температура: плашки и урон
	var tcases := [[2.0, "Холод"], [-4.0, "Мороз"], [33.0, "Жара"], [20.0, ""]]
	for c in tcases:
		player.temp = float(c[0])
		hud._update_effects(player)
		var tt := hud.effect_text("temp")
		if (c[1] == "" and tt != "") or (c[1] != "" and not tt.begins_with(String(c[1]))):
			errs.append("плашка температуры при %.0f °C: «%s»" % [float(c[0]), tt])
	player.hp = 100.0
	player.temp = -8.0
	player.temp_env = -8.0
	player._tick_temp(5.0)
	var hp_cold := player.hp
	player.hp = 100.0
	player.temp = 39.0
	player.temp_env = 39.0
	player._tick_temp(5.0)
	var hp_hot := player.hp
	player.hp = 100.0
	player.temp = 20.0
	player.temp_env = 20.0
	player._tick_temp(5.0)
	_log("температура: мороз −8 °C → здоровье %.1f, жара 39 °C → %.1f, 20 °C → %.1f" % [hp_cold, hp_hot, player.hp])
	if hp_cold >= 99.0 or hp_hot >= 99.0 or player.hp < 100.0:
		errs.append("холод/жара не ранят (или ранит нормальная температура)")
	player.temp = 22.0
	# 6. разделка рыбы: филе, целую рыбу пожарить нельзя
	for i in player.main.size():
		player.main[i] = null
	var keep_belt: Array = player.belt.duplicate(true)
	player.belt = Inv.make(keep_belt.size())
	player.give("raw_fish", 2, true)
	# рыба могла лечь и в пояс, и в рюкзак
	var farr: Array = player.main
	var fi := -1
	for arr_ in [player.belt, player.main]:
		for i in (arr_ as Array).size():
			if arr_[i] != null and String(arr_[i]["id"]) == "raw_fish":
				farr = arr_
				fi = i
	var no_cut := player.butcher_fish(farr, fi) if fi >= 0 else false
	player.give("rock", 1, true)
	var cut := player.butcher_fish(farr, fi) if fi >= 0 else false
	_log("разделка рыбы: без ножа %s, булыжником %s; филе %d, рыбы осталось %d" % [str(no_cut), str(cut), player.count("fish_meat"), player.count("raw_fish")])
	if no_cut or not cut or player.count("fish_meat") != 2 or player.count("raw_fish") != 1:
		errs.append("разделка рыбы работает неверно")
	if Crafting.COOK.has("raw_fish") or Crafting.SMELT.has("raw_fish") or not Crafting.COOK.has("fish_meat"):
		errs.append("целую рыбу всё ещё можно пожарить")
	# 7. топливо: смола → скипидар (печь), жир + скипидар → ламповое масло
	if String(Crafting.SMELT.get("resin", "")) != "turpentine" or Crafting.COOK.has("resin"):
		errs.append("смола не перегоняется в скипидар в печи")
	var lo: Dictionary = Crafting.RECIPES.get("lamp_oil", {})
	if lo.is_empty() or not (lo["cost"] as Dictionary).has("fat") or not (lo["cost"] as Dictionary).has("turpentine"):
		errs.append("нет рецепта лампового масла из жира и скипидара")
	if not Crafting.RECIPES.has("oil_lamp") or not Crafting.RECIPES.has("wall_lamp"):
		errs.append("нет рецептов лампы и светильника")
	# 8. лампа в руке: F, горит на масле, светит
	player.give("oil_lamp", 1, true)
	player.give("lamp_oil", 2, true)
	player.set_weapon("oil_lamp")
	player.flash_on = true
	player.lamp_fuel = 0.0
	player._tick_lamp(1.0)
	var li: OmniLight3D = player.vm.item.get_node_or_null("Light") as OmniLight3D if player.vm.item != null else null
	_log("лампа: в руках %s, горит %s, масла %d, запас %.0f с, свет %s" % [player.weapon, str(player.lamp_lit()), player.count("lamp_oil"), player.lamp_fuel, str(li != null and li.visible)])
	if player.weapon != "oil_lamp" or not player.lamp_lit() or player.count("lamp_oil") != 1 or li == null or not li.visible:
		errs.append("масляная лампа не горит в руках")
	var warm_on := player.env_temp()
	player.flash_on = false
	player._tick_lamp(1.0)
	var warm_off := player.env_temp()
	if li != null and li.visible:
		errs.append("погашенная лампа светит")
	var fire_near: bool = world.fires.any(func(f): return (f as Vector3).distance_to(player.position) < Player.WARM_R)
	if warm_on <= warm_off and warm_off < 30.0 and not fire_near:
		errs.append("горящая лампа не греет: %.1f / %.1f °C" % [warm_on, warm_off])
	player.flash_on = true
	player.set_weapon("fists")
	player.belt = keep_belt
	player.changed()
	# 9. настенный светильник: только на стену, горит на масле, гаснет без него, не греет
	var ws: Dictionary = player._wall_spot("wall_lamp", {"position": p0 + Vector3(0, 1.8, 0), "normal": Vector3(1, 0, 0), "collider": null}, 0.0)
	var fs: Dictionary = player._wall_spot("wall_lamp", {"position": p0, "normal": Vector3.UP, "collider": null}, 0.0)
	if not bool(ws["ok"]) or absf(float(ws["rot"]) - PI / 2.0) > 0.01 or bool(fs["ok"]):
		errs.append("светильник: на стену %s (поворот %.2f), на пол %s" % [str(ws["ok"]), float(ws["rot"]), str(fs["ok"])])
	var wl := spawn_deploy_local("wall_lamp", p0 + Vector3(0, 1.8, 0), PI / 2.0)
	var nf := world.fires.size()
	set_furnace_lit(wl, true)
	if wl["lit"]:
		errs.append("светильник горит без масла")
	Inv.add(wl["items"], "lamp_oil", 2)
	set_furnace_lit(wl, true)
	_tick_crafting(0.5)
	var glow: Node3D = (wl["model"] as Node3D).get_node_or_null("Glow")
	_log("светильник: горит %s, масла %d, огней-костров %d → %d, «%s»" % [str(wl["lit"]), Inv.count(wl["items"], "lamp_oil"), nf, world.fires.size(), prompt_for(wl)])
	if not wl["lit"] or glow == null or not glow.visible or Inv.count(wl["items"], "lamp_oil") != 1 or world.fires.size() != nf:
		errs.append("светильник не зажигается на масле (или считается костром)")
	hour = 22.0
	sky.update(hour)
	player.position = p0 + Vector3(4.0, 0.2, 1.5)
	_look_at(p0 + Vector3(0, 1.6, 0))
	await _frames(10)
	await _shot("18_wall_lamp")
	_tick_crafting(Deploy.LAMP_BURN)
	_tick_crafting(Deploy.LAMP_BURN)
	if wl["lit"] or Inv.count(wl["items"], "lamp_oil") != 0:
		errs.append("светильник не гаснет, когда кончилось масло")
	remove_deploy(wl)
	# 10. наполнение биомов: у каждого биома свои находки
	var finds: Dictionary = world.veg_counts.get("finds", {})
	var want := {"banana": [Terrain.B_JUNGLE], "cactus_fruit": [Terrain.B_DESERT], "pine_nuts": [Terrain.B_SNOW],
		"herbs": [Terrain.B_JUNGLE, Terrain.B_MOUNT, Terrain.B_PLAINS], "resin": [Terrain.B_FOREST, Terrain.B_MOUNT, Terrain.B_SNOW], "driftwood": [Terrain.B_BEACH],
		"resin_drip": [Terrain.B_FOREST, Terrain.B_MOUNT, Terrain.B_SNOW]}
	var wrong := 0
	for it in world.interactables:
		var k := String(it.get("kind", ""))
		if String(it.get("type", "")) == "collect" and want.has(k):
			var pp: Vector3 = it["pos"]
			if it.has("tree_hi"):
				pp = world.harvest_all[int(it["tree_hi"])]["pos"]
			elif it.get("cactus", false):
				pp = it["node"].position
			if not (want[k] as Array).has(T.biome(pp.x, pp.z)):
				wrong += 1
	_log("находки биомов: %s, не на своём месте %d" % [str(finds), wrong])
	for k in want:
		if int(finds.get(k, 0)) < 15:
			errs.append("мало находок «%s»: %d" % [k, int(finds.get(k, 0))])
	if wrong > 0:
		errs.append("находки не в своём биоме: %d" % wrong)
	await _test_v181(errs)
	await _test_v190(errs)
	# уборка
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	hour = keep_hour
	sky.update(hour)
	player.hp = 100000.0
	player.food = 100.0
	player.water = 100.0
	player.cure_poison()
	player.temp = 22.0
	hud._update_effects(player)
	for er in errs:
		_log("V18 ERR: " + str(er))
	_log("v0.18: ошибок %d" % errs.size())
	return errs.is_empty()

## v0.20: погода (дождь мочит, бочка набирает воду), островки с тайниками, лодка (ход, топливо, сойти, разбить),
## акула (кусает пловца, убитая даёт филе), сюжет от журнала до титров
func _test_v200() -> bool:
	var errs: Array = []
	var keep_pos := player.position
	var keep_hour := hour
	climate_off = true
	# 1. островки: есть, суша посреди моря, у каждого тайник; к ним не доплыть с берега
	var T: Terrain = world.terrain
	_log("v0.20 островков: %d, на карте: %d" % [T.islets.size(), world.islets.size()])
	if T.islets.size() < 2 or world.islets.size() != T.islets.size():
		errs.append("островков мало: %d" % T.islets.size())
	for m in world.islets:
		var c := Vector3(float(m["x"]), 0, float(m["z"]))
		var hc := world.h(c.x, c.z)
		var stash := 0
		for it in world.interactables:
			if String(it.get("type", "")) == "container" and String(it.get("kind", "")) == "islet" and (it["pos"] as Vector3).distance_to(c + Vector3(0, hc, 0)) < float(m["r"]) + 2.0:
				stash += 1
		var dir := Vector2(c.x, c.z).normalized()
		var gap := world.h(c.x - dir.x * (float(m["r"]) + 30.0), c.z - dir.y * (float(m["r"]) + 30.0))
		_log("  %s: высота %.1f, тайников %d, глубина в 30 м от берега %.1f, до центра %.0f м" % [String(m["name"]), hc, stash, gap, Vector2(c.x, c.z).length()])
		if hc < 1.0 or stash < 1 or gap > -3.0:
			errs.append("островок %s: высота %.1f, тайников %d, пролив %.1f" % [String(m["name"]), hc, stash, gap])
		if world.islet_near(c + Vector3(30, 0, 0), 20.0).is_empty():
			errs.append("islet_near не находит островок")
	var loot := Items.roll_loot("islet")
	if int(loot.get("scrap", 0)) < 25 or loot.size() < 2:
		errs.append("добыча тайника островка бедная: %s" % str(loot))
	# место у берега: вода глубиной 3–5 м, суша рядом
	var sea := Vector3.INF
	var out := Vector2.ZERO
	for i in 24:
		var a := float(i) / 24.0 * TAU
		var dv := Vector2(cos(a), sin(a))
		var r := 250.0
		while r < 760.0:
			var hh := world.h(dv.x * r, dv.y * r)
			if hh < -3.2:
				if hh > -6.0 and world.h(dv.x * (r - 22.0), dv.y * (r - 22.0)) > 0.3:
					sea = Vector3(dv.x * r, 0, dv.y * r)
					out = dv
				break
			r += 2.0
		if sea != Vector3.INF:
			break
	if sea == Vector3.INF:
		errs.append("не нашлось места у берега для лодки")
	else:
		# 2. лодка: моторка спущена на воду, едет на топливе, в открытом море сойти — только по второму нажатию
		var rot := atan2(-out.x, -out.y)
		player.position = sea + Vector3(-out.x * 3.0, 0.5, -out.y * 3.0)
		var n0 := deploys.size()
		place_deploy("motor_boat", sea, rot, true)
		var d: Dictionary = deploys.back() if deploys.size() > n0 else {}
		if d.is_empty() or not Deploy.is_boat(String(d["kind"])):
			errs.append("моторка не спустилась на воду")
		else:
			player.give("lamp_oil", 3, true)
			var oil0 := player.count("lamp_oil")
			var ok_mount := player.mount(d)
			var b0: Vector3 = d["base"]
			Input.action_press("move_forward")
			for i in 150:
				player.tick(1.0 / 60.0, true)
			Input.action_release("move_forward")
			for i in 60:
				player.tick(1.0 / 60.0, true)
			var moved := Vector2((d["base"] as Vector3).x - b0.x, (d["base"] as Vector3).z - b0.z).length()
			var on_boat := player.position.distance_to(d["base"]) < 2.5
			_log("v0.20 моторка: сел %s, проплыл %.1f м, масла %d → %d, топливо %.1f, игрок в лодке %s, %s" % [str(ok_mount), moved, oil0, player.count("lamp_oil"), float(d.get("fuel", 0.0)), str(on_boat), player.boat_status()])
			if not ok_mount or moved < 8.0 or player.count("lamp_oil") >= oil0 or not on_boat or player.boat_status() == "":
				errs.append("моторка: сел %s, проплыл %.1f, масло %d→%d, в лодке %s" % [str(ok_mount), moved, oil0, player.count("lamp_oil"), str(on_boat)])
			var bb: Vector3 = d["base"]
			if world.h(bb.x, bb.z) < -3.0 and not _boat_near_land(d):
				player.leave_boat()
				var still := player.riding()
				player.leave_boat()
				_log("v0.20 сойти в открытом море: после первого E в лодке %s, после второго %s" % [str(still), str(player.riding())])
				if not still or player.riding():
					errs.append("в открытом море сходят с лодки с первого нажатия (или не сходят вовсе)")
			player.dismount(false)
			# разбить: лодка исчезает, груз — на берег
			Inv.add(d["items"], "wood", 10)
			var bags0 := world.interactables.size()
			boat_damage(d, 99999.0, "тест")
			_log("v0.20 разбитая лодка: убрана %s, мешков +%d" % [str(not deploys.has(d)), world.interactables.size() - bags0 + 1])
			if deploys.has(d) or player.riding():
				errs.append("разбитая лодка осталась")
		# 3. акула: кусает пловца, убитая даёт филе и жир
		var deep := sea + Vector3(out.x * 12.0, 0, out.y * 12.0)
		player.position = Vector3(sea.x, Player.WATER_Y, sea.z)
		player.velocity = Vector3.ZERO
		player.hp = 100.0
		for i in 5:
			player.tick(1.0 / 60.0, true)
		var sh := spawn_shark(deep)
		var hp0 := player.hp
		var bit := false
		for i in 300:
			sh.tick(0.05)
			if player.hp < hp0 - 1.0:
				bit = true
				break
			player.position = Vector3(sea.x, Player.WATER_Y, sea.z)
		var meat0 := player.count("fish_meat")
		damage_actor(sh, 9999.0, player, Vector3(0, 0, 1))
		_log("v0.20 акула: укусила %s (здоровье %.0f → %.0f), убита %s, филе +%d" % [str(bit), hp0, player.hp, str(not sh.alive), player.count("fish_meat") - meat0])
		if not bit or sh.alive or player.count("fish_meat") <= meat0:
			errs.append("акула: укус %s, жива %s, филе %d→%d" % [str(bit), str(sh.alive), meat0, player.count("fish_meat")])
		player.hp = 100000.0
		player.position = keep_pos
		player.velocity = Vector3.ZERO
	# 4. погода: дождь мочит под открытым небом, бочка набирает воду
	# место не в пустыне и не в снегах (там дождя нет — песчаная буря и метель)
	var bp := _flat_spot(keep_pos, 200.0, 4.0)
	for t in 30:
		if T.wt(bp.x, bp.z, Terrain.B_DESERT) + T.wt(bp.x, bp.z, Terrain.B_SNOW) < 0.1:
			break
		bp = _flat_spot(keep_pos if t < 10 else Vector3.ZERO, 200.0 if t < 10 else Terrain.ISLAND_RADIUS * 0.7, 4.0)
	bp.y = world.h(bp.x, bp.z)
	var nb := deploys.size()
	place_deploy("rain_barrel", bp, 0.0, true)
	var barrel: Dictionary = deploys.back() if deploys.size() > nb else {}
	weather.set_state("storm", 300.0, 300.0)
	weather.t_left = 150.0
	player.position = bp + Vector3(2.0, 0.3, 0)
	player.wet = 0.0
	for i in 40:
		weather.tick_world(1.0)
		weather.tick_local(1.0, player.camera, player.position)
		player._tick_wet(1.0)
	var water_n := Inv.count(barrel["items"], "water") if not barrel.is_empty() else -1
	_log("v0.20 гроза: сила %.2f, промок %.2f, воды в бочке %d, на море %.2f" % [weather.strength(), player.wet, water_n, weather.sea_k])
	if player.wet < 0.5 or water_n < 1:
		errs.append("дождь: промок %.2f, бочка %d" % [player.wet, water_n])
	weather.set_state("clear", 600.0, 600.0)
	player.wet = 0.0
	# 5. сюжет: журнал → передатчик → лампы → починка → связь → катер → титры
	var st := story
	_log("v0.20 сюжет: места %s, этап %d" % [str(st.spots.keys()), st.stage])
	for kk in ["log", "tx", "tubes", "rescue"]:
		if not st.spots.has(kk):
			errs.append("сюжет: нет места «%s»" % kk)
	if st.spots.has("log") and st.spots.has("tx") and st.spots.has("tubes"):
		var wr: Dictionary = world.monuments_of("wreck")[0]
		var rd: Array = world.monuments_of("radio")
		if (st.spots["log"] as Vector3).distance_to(Vector3(float(wr["x"]), (st.spots["log"] as Vector3).y, float(wr["z"]))) > 30.0:
			errs.append("журнал далеко от обломков")
		if not rd.is_empty() and (st.spots["tx"] as Vector3).distance_to(Vector3(float(rd[0]["x"]), (st.spots["tx"] as Vector3).y, float(rd[0]["z"]))) > 25.0:
			errs.append("передатчик далеко от радиовышки")
		st.stage = Story.S_LOG
		st.use(st.its["log"])
		var s1 := st.stage
		var note_ok := hud.panel == "note"
		hud.close_panel(true)
		if st.gen != null:
			st.gen["on"] = false
		st.use(st.its["tx"])
		var s_nopower := st.stage
		if st.gen != null:
			st.gen["on"] = true
		player.take("radio_tubes", player.count("radio_tubes"))
		st.use(st.its["tx"])
		var s2 := st.stage
		st.use(st.its["tubes"])
		var s3 := st.stage
		var tubes := player.count("radio_tubes")
		st.use(st.its["tx"])
		var s4 := st.stage
		player.position = (st.spots["tx"] as Vector3) + Vector3(0, -0.5, 1.0)
		st.tx_left = 0.5
		st.tick(1.0)
		var s5 := st.stage
		hour = 7.0
		st.tick(0.1)
		var boat_here: bool = world.interactables.has(st.its.get("rescue", {}))
		var saved := quests.to_dict()
		if boat_here:
			st.use(st.its["rescue"])
		var credits := hud.panel == "credits"
		hud.close_panel(true)
		var s6 := st.stage
		_log("v0.20 сюжет: журнал %d (окно %s), без питания %d, без ламп %d, лампы %d (в сумке %d), починка %d, связь → %d, катер утром %s, титры %s, итог %d" % [s1, str(note_ok), s_nopower, s2, s3, tubes, s4, s5, str(boat_here), str(credits), s6])
		if s1 != Story.S_RADIO or not note_ok or s_nopower != Story.S_RADIO or s2 != Story.S_TUBES or s3 != Story.S_REPAIR or tubes != 1 \
				or s4 != Story.S_TX or s5 != Story.S_RESCUE or not boat_here or not credits or s6 != Story.S_DONE or player.count("radio_tubes") != 0:
			errs.append("сюжет не проходится: %d %d %d %d %d %d %s %s %d" % [s1, s_nopower, s2, s3, s4, s5, str(boat_here), str(credits), s6])
		# сохранение этапа вместе с заданиями
		quests.from_dict(saved)
		if st.stage != Story.S_RESCUE or String(st.tracker_text()) == "":
			errs.append("этап сюжета не сохраняется: %d" % st.stage)
		var nmk := 0
		for mk in markers:
			if (mk as Dictionary).get("story", false):
				nmk += 1
		if nmk != 1:
			errs.append("сюжетных меток на карте %d (нужна одна)" % nmk)
		st.stage = Story.S_LOG
		st._update_marker()
		st.tick(0.1)
		if st.gen != null:
			st.gen["on"] = false
	# уборка
	hour = keep_hour
	sky.update(hour)
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	player.hp = 100000.0
	for er in errs:
		_log("V20 ERR: " + str(er))
	_log("v0.20: ошибок %d" % errs.size())
	return errs.is_empty()

## Скриншоты 0.20: моторка с игроком, акула у плота, гроза, журнал капитана, катер спасателей, титры
func _v20_shots() -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	player.alive = true
	player.hp = 100000.0
	player.wet = 0.0
	hour = 11.0
	var keep := player.position
	# вода у берега: та же, что в автотесте
	var sea := Vector3.INF
	var out := Vector2.ZERO
	for i in 24:
		var a := float(i) / 24.0 * TAU
		var dv := Vector2(cos(a), sin(a))
		var r := 250.0
		while r < 760.0:
			var hh := world.h(dv.x * r, dv.y * r)
			if hh < -3.2:
				if hh > -6.0 and world.h(dv.x * (r - 22.0), dv.y * (r - 22.0)) > 0.3:
					sea = Vector3(dv.x * r, 0, dv.y * r)
					out = dv
				break
			r += 2.0
		if sea != Vector3.INF:
			break
	if sea != Vector3.INF:
		var rot := atan2(-out.x, -out.y)
		place_deploy("motor_boat", sea, rot, true)
		var d: Dictionary = deploys.back()
		var raft_at := sea + Vector3(-out.y * 7.0, 0, out.x * 7.0)
		place_deploy("raft", raft_at, rot + 0.6, true)
		player.mount(d)
		await _frames(10)
		player.yaw = rot + 0.5
		player.pitch = -0.15
		player.camera.rotation.x = player.pitch
		await _frames(10)
		await _shot("60_boat_ride")
		player.dismount(false)
		var sh := spawn_shark(raft_at + Vector3(out.x * 6.0, 0, out.y * 6.0))
		sh.set_process(false)
		player.position = raft_at + Vector3(-out.x * 9.0, 3.0, -out.y * 9.0) + Vector3(0, 0, 0)
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
		await _frames(2)
		_look_at(sh.position + Vector3(0, -0.3, 0))
		await _frames(10)
		await _shot("61_shark")
		weather.enabled = true
		weather.set_state("storm", 200.0, 200.0)
		weather.t_left = 100.0
		await _frames(40)
		await _shot("62_storm_sea")
		weather.set_state("clear", 600.0, 600.0)
		weather.enabled = weather_test
		sh.remove()
		player.set_physics_process(true)
	# журнал капитана и катер спасателей
	if story.spots.has("log"):
		var lp: Vector3 = story.spots["log"]
		# место у стола: пол рядом с журналом, без стены между (рубка может быть повёрнута как угодно)
		var stand := lp + Vector3(0.9, -0.9, 0.9)
		for i in 12:
			var a := float(i) * TAU / 12.0
			var q := lp + Vector3(cos(a), 0, sin(a)) * 1.2
			if not _ray(lp + Vector3(0, 0.25, 0), q + Vector3(0, 0.25, 0), 1).is_empty():
				continue
			var dn := _ray(q + Vector3(0, 0.2, 0), q - Vector3(0, 1.6, 0), 1)
			if dn.is_empty():
				continue
			var fy: float = (dn["position"] as Vector3).y
			if fy < lp.y - 1.2 or fy > lp.y - 0.5:
				continue
			stand = Vector3(q.x, fy + 0.05, q.z)
			break
		player.position = stand
		await _frames(3)
		_look_at(lp)
		await _frames(8)
		await _shot("63_captain_log")
		story.use(story.its["log"])
		await _frames(6)
		await _shot("64_note")
		hud.close_panel(true)
	if story.spots.has("rescue"):
		var keep_stage := story.stage
		story.stage = Story.S_RESCUE
		hour = 7.0
		story.tick(0.1)
		var rp: Vector3 = story.spots["rescue"]
		var wr: Dictionary = world.monuments_of("wreck")[0]
		var to_w := (Vector3(float(wr["x"]), 0, float(wr["z"])) - rp).normalized()
		# с моря: катер на переднем плане, за ним обломки корабля (со стороны обломков камера попадала в корпус)
		player.position = Vector3(rp.x, 0, rp.z) - to_w * 13.0 + Vector3(to_w.z, 0, -to_w.x) * 5.0
		player.position.y = maxf(world.h(player.position.x, player.position.z), 0.0) + 1.2
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
		await _frames(3)
		_look_at(rp + Vector3(0, 1.0, 0))
		await _frames(10)
		await _shot("65_rescue_boat")
		player.set_physics_process(true)
		hud.open_credits({"days": day, "zombies": int(stats.get("zombies", 0)), "bandits": int(stats.get("bandits", 0)), "animals": int(stats.get("animals", 0)), "rescued": 1, "ng": 0})
		await _frames(6)
		await _shot("66_credits")
		hud.close_panel(true)
		story.stage = keep_stage
		hour = 12.0
		story.tick(0.1)
	player.position = keep
	player.velocity = Vector3.ZERO
	await _frames(3)

## v0.21: рельеф второй версии (горный массив с гребнями и обрывами, снег на вершинах, столовые горы, скальные берега),
## версия рельефа в сохранении; предметы ложатся по склону (и призрак тоже); новые текстуры
func _test_v210() -> bool:
	var errs: Array = []
	var keep := player.position
	var keep_climate := climate_off
	climate_off = true
	var T: Terrain = world.terrain
	if T.gen != Terrain.GEN:
		errs.append("новый мир на рельефе версии %d" % T.gen)
	if int(SaveGame.collect(self).get("tgen", 0)) != T.gen:
		errs.append("версия рельефа не попадает в сохранение")
	# 1. статистика рельефа по сетке
	var land := 0
	var steep := 0
	var cliff := 0
	var mount_max := 0.0
	var peak := Vector3.ZERO
	var snow_cap := 0
	var mesa := Vector3.INF
	var mesa_s := 0.0
	for j in range(1, Terrain.GRID, 2):
		for i in range(1, Terrain.GRID, 2):
			var k := j * Terrain.N + i
			var hh: float = T.h[k]
			if hh < 0.5:
				continue
			land += 1
			var sl := 1.0 - T._grid_normal(i, j).y
			if sl > 0.3:
				steep += 1
			if sl > 0.5:
				cliff += 1
			var x := -Terrain.WORLD_SIZE / 2.0 + i * Terrain.CELL
			var z := -Terrain.WORLD_SIZE / 2.0 + j * Terrain.CELL
			if int(T.dom[k]) == Terrain.B_MOUNT:
				if hh > mount_max:
					mount_max = hh
					peak = Vector3(x, hh, z)
				T.color_at(k, x, z, hh, sl)
				if T._snow > 0.5:
					snow_cap += 1
			elif int(T.dom[k]) == Terrain.B_DESERT and T.wt(x, z, Terrain.B_DESERT) > 0.9 and sl > 0.35 and sl > mesa_s and world.near_monument(x, z, 30.0).is_empty():
				mesa_s = sl
				mesa = Vector3(x, hh, z)
	_log("v0.21 рельеф: суша %d, круче 45° %.1f%%, обрывов %.1f%%, высшая точка гор %.1f, снежных вершин %d, обрыв в пустыне %.2f" % [land,
		100.0 * steep / maxf(1.0, land), 100.0 * cliff / maxf(1.0, land), mount_max, snow_cap, mesa_s])
	if mount_max < 55.0:
		errs.append("горы низкие: %.1f" % mount_max)
	if float(steep) / maxf(1.0, land) < 0.025:
		errs.append("мало крутых склонов: %.1f%%" % (100.0 * steep / maxf(1.0, land)))
	if snow_cap < 3:
		errs.append("на вершинах нет снега")
	# 2. радиостанция по-прежнему встаёт на высоте, монументы на ровном
	var radio := world.monuments_of("radio")
	if radio.is_empty() or float(radio[0]["target"]) < 8.0:
		errs.append("радиостанция не на высоте")
	# 3. спальник на склоне ложится по рельефу; печь — вполовину; на полу — ровно
	var spot := Vector3.INF
	for r: int in range(20, 260, 6):
		for a: int in 24:
			var x := keep.x + cos(a * TAU / 24.0) * r
			var z := keep.z + sin(a * TAU / 24.0) * r
			var nn := T.normal(x, z)
			if nn.y > 0.8 and nn.y < 0.93 and T.height(x, z) > 2.0 and world.near_monument(x, z, 8.0).is_empty() \
					and absf(T.normal(x + 1.2, z).y - nn.y) < 0.03 and absf(T.normal(x, z + 1.2).y - nn.y) < 0.03 \
					and Building.cell_at(self, Vector3(x, T.height(x, z), z), 0.75).is_empty() and builds.all(func(bd): return Vector3(bd.get("base", Vector3(1e6, 0, 0))).distance_to(Vector3(x, T.height(x, z), z)) > 8.0) \
					and not Caves.in_hole(world, x, z):
				spot = Vector3(x, T.height(x, z), z)
				break
		if spot != Vector3.INF:
			break
	if spot == Vector3.INF:
		errs.append("не нашлось склона для спальника")
	else:
		var nrm := T.normal(spot.x, spot.z)
		var bag := spawn_deploy_local("sleeping_bag", spot, 0.7)
		var up: Vector3 = (bag["node"] as Node3D).global_transform.basis.y.normalized()
		var fur := spawn_deploy_local("furnace", spot + Vector3(3.5, 0, 0).rotated(Vector3.UP, 0.7), 0.7)
		(fur["node"] as Node3D).position.y = T.height((fur["node"] as Node3D).position.x, (fur["node"] as Node3D).position.z)
		var fb := Deploy.ground_basis(self, "furnace", (fur["node"] as Node3D).position, 0.7)
		_log("  склон %.0f°: спальник наклонён на %.0f°, расхождение с рельефом %.1f°, печь %.0f°, поворот сохранён %s" % [rad_to_deg(Vector3.UP.angle_to(nrm)),
			rad_to_deg(Vector3.UP.angle_to(up)), rad_to_deg(up.angle_to(nrm)), rad_to_deg(Vector3.UP.angle_to(fb.y)), str(absf(float(bag["rot"]) - 0.7) < 0.001)])
		if rad_to_deg(Vector3.UP.angle_to(up)) < 8.0 or rad_to_deg(up.angle_to(nrm)) > 7.0:
			errs.append("спальник не лёг по склону")
		# сравниваем со склоном там, где стоит печь (в 3.5 м от спальника он может быть круче)
		var fpos := (fur["node"] as Node3D).position
		var fn := T.normal(fpos.x, fpos.z)
		if Vector3.UP.angle_to(fb.y) > Vector3.UP.angle_to(fn) * 0.8 + 0.01:
			errs.append("печь наклонена как плоский предмет")
		# призрак в руках тоже лежит по склону
		player.position = spot + Vector3(0, 0.2, 0) - Vector3(sin(0.7), 0, cos(0.7)) * 4.5
		player.position.y = T.height(player.position.x, player.position.z) + 0.2
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
		hour = 12.0
		await _frames(3)
		_look_at(spot + Vector3(0, 0.3, 0))
		await _frames(8)
		await _shot("67_bag_slope")
		var gb := Deploy.ground_basis(self, "sleeping_bag", spot, 0.7)
		if gb.y.angle_to(up) > 0.01:
			errs.append("призрак и предмет наклонены по-разному")
		remove_deploy(bag)
		remove_deploy(fur)
		# на полу — ровно (над землёй)
		var flat := Deploy.ground_basis(self, "sleeping_bag", spot + Vector3(0, 0.8, 0), 0.7)
		if flat.y.angle_to(Vector3.UP) > 0.01:
			errs.append("над землёй (на полу) предмет наклонился")
		player.set_physics_process(true)
	# 4. текстуры
	for tn in ["snow", "crate", "military", "logwall", "sandbag", "leaves"]:
		if not Tex.get_tex(tn).has("file"):
			errs.append("нет текстуры " + tn)
	# 5. виды: горный массив и пустыня
	if mount_max > 0.0:
		var best := Vector3.INF
		for r: float in [260.0, 220.0, 180.0, 300.0]:
			for a: int in 12:
				var dv := Vector2(cos(a * TAU / 12.0), sin(a * TAU / 12.0))
				var p := Vector2(peak.x, peak.z) + dv * r
				var hp := world.h(p.x, p.y)
				if hp > 3.0 and hp < 30.0:
					best = Vector3(p.x, hp, p.y)
					break
			if best != Vector3.INF:
				break
		if best != Vector3.INF:
			player.position = best + Vector3(0, 6.0, 0)
			player.velocity = Vector3.ZERO
			player.set_physics_process(false)
			await _frames(3)
			_look_at(peak * Vector3(1, 0.75, 1))
			await _frames(10)
			await _shot("68_mountains")
			player.set_physics_process(true)
	if mesa != Vector3.INF:
		var dm := Vector2(mesa.x, mesa.z).normalized()
		var p2 := Vector3(mesa.x + dm.x * 45.0, 0, mesa.z + dm.y * 45.0)
		player.position = Vector3(p2.x, maxf(world.h(p2.x, p2.z), 0.0) + 4.0, p2.z)
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
		await _frames(3)
		_look_at(mesa)
		await _frames(10)
		await _shot("69_desert_mesa")
		player.set_physics_process(true)
	player.position = keep
	player.velocity = Vector3.ZERO
	climate_off = keep_climate
	await _frames(3)
	# 0.21.1: модели в руках подробные, у NPC сливаются в один меш, а узлы-маркеры остаются
	for wid: String in ["hammer", "club", "machete", "sword", "bow", "stone_hatchet", "hatchet", "stone_pickaxe", "pickaxe", "pistol", "shotgun", "rifle", "torch", "oil_lamp", "flashlight"]:
		var wm := Models.weapon(wid)
		var parts := wm.find_children("*", "MeshInstance3D", true, false).size()
		if parts < 8:
			errs.append("у «%s» мало деталей в руке: %d" % [wid, parts])
		var verts0 := 0
		for c in wm.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
				var mm: Mesh = (c as MeshInstance3D).mesh
				for si in mm.get_surface_count():
					verts0 += (mm.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		Models.flatten(wm)
		var left := 0
		var verts1 := 0
		for c in wm.get_children():
			if c is MeshInstance3D:
				left += 1
				var mm2: Mesh = (c as MeshInstance3D).mesh
				for si in mm2.get_surface_count():
					verts1 += (mm2.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if verts1 < verts0:
			errs.append("«%s»: при слиянии потерялись детали (вершин %d → %d)" % [wid, verts0, verts1])
		if left > 3:
			errs.append("«%s» у NPC не слился в один меш: %d" % [wid, left])
		if Items.WEAPONS.has(wid) and not bool(Items.WEAPONS[wid].get("melee", true)) and wm.get_node_or_null("Muzzle") == null:
			errs.append("у «%s» после слияния пропало дуло" % wid)
		if wid in ["torch", "oil_lamp"] and (wm.get_node_or_null("Flame") == null or wm.get_node_or_null("Light") == null):
			errs.append("у «%s» после слияния пропали огонь или свет" % wid)
		wm.free()
	for e in errs:
		_log("ОШИБКА v0.21: " + str(e))
	_log("v0.21 проверка: %s" % ("OK" if errs.is_empty() else "FAIL"))
	return errs.is_empty()

## v0.22: фермерство — грядка (посадка, полив, удобрение, рост, скрещивание, урожай), соль и бочка для дождя,
## компостер, сохранение и сеть, поля и лавка фермера в деревнях, навоз с разделки, блюда у огня
func _test_v220() -> bool:
	var errs: Array = []
	var keep := player.position
	_revive(player.position)
	# 1. предметы, рецепты, иконки семян
	for fid: String in ["planter", "composter", "bucket", "bucket_fresh", "bucket_salt", "compost", "manure", "potato", "corn", "pumpkin",
			"flax_fiber", "heal_berry", "sweet_corn", "baked_potato", "grilled_corn", "baked_pumpkin", "veg_stew", "pumpkin_soup", "corn_bread", "berry_mors"]:
		if not Items.ITEMS.has(fid):
			errs.append("нет предмета %s" % fid)
		elif not Icons.has(fid):
			errs.append("нет иконки %s" % fid)
	for c in Farm.CROPS:
		var sid := String(Farm.CROPS[c]["seed"])
		if not Items.ITEMS.has(sid) or Farm.crop_of_seed(sid) != c:
			errs.append("семена %s не связаны с культурой %s" % [sid, c])
		if not Icons.has(sid):
			errs.append("нет иконки %s" % sid)
	for rid: String in ["planter", "composter", "bucket", "rope_flax", "veg_stew", "pumpkin_soup", "corn_bread", "berry_mors"]:
		if not Crafting.RECIPES.has(rid):
			errs.append("нет рецепта %s" % rid)
	# 0.22.1: сезон — несколько игровых дней, созревание — не меньше 20 минут
	if Farm.SEASON_DAYS < 5:
		errs.append("сезон короче 5 дней")
	for c2 in Farm.CROPS:
		if float(Farm.CROPS[c2]["grow"]) < 1200.0:
			errs.append("%s созревает быстрее 20 минут" % c2)
	if Crafting.out_id("rope_flax") != "rope":
		errs.append("верёвка из льна даёт не верёвку")
	for raw: String in ["potato", "corn", "pumpkin"]:
		if not Crafting.COOK.has(raw) or not Crafting.SMELT.has(raw):
			errs.append("%s не готовится в костре/печи" % raw)
	player.give("baked_potato", 2, true)
	player.give("grilled_corn", 1, true)
	player.give("herbs", 1, true)
	player.give("water", 1, true)
	var far_fire := true
	for f in world.fires:
		if (f as Vector3).distance_to(player.position) < 5.0:
			far_fire = false
	if far_fire and Crafting.blocker(player, "veg_stew", 1, 0) == "":
		errs.append("рагу готовится без огня")
	if not Animal.butcher_yield("deer", 1.0).has("manure"):
		errs.append("олень не даёт навоз")
	if Items.SHOPS.get("farmer", {}).is_empty():
		errs.append("нет лавки фермера")
	# 2. грядка на ровном месте
	var sp := _flat_spot(player.position, 60.0)
	if sp == Vector3.INF:
		errs.append("нет ровного места для грядки")
		sp = player.position
	var d := spawn_deploy_local("planter", Vector3(sp.x, world.h(sp.x, sp.z), sp.z), 0.0)
	var mdl: Node3D = d["model"]
	if mdl.get_node_or_null("Soil") == null or mdl.get_node_or_null("Plants/C3") == null:
		errs.append("у грядки нет земли или лунок")
	if not Farm.is_planter(String(d["kind"])) or (d["plants"] as Array).size() != Farm.CELLS:
		errs.append("грядка без состояния")
	_revive(Vector3(sp.x + 2.2, world.h(sp.x + 2.2, sp.z) + 0.1, sp.z))
	player.give("seed_berry", 1, true)
	player.give("seed_herbs", 1, true)
	player.give("seed_corn", 1, true)
	player.give("seed_pumpkin", 1, true)
	player.give("compost", 1, true)
	var c0 := player.count("seed_berry")
	for sid2: String in ["seed_berry", "seed_herbs", "seed_corn", "seed_pumpkin"]:
		if not Farm.player_op(self, d, "plant", [-1, Farm.crop_of_seed(sid2)], {sid2: 1}):
			errs.append("не посадилось: %s" % sid2)
	if player.count("seed_berry") != c0 - 1:
		errs.append("семена не списались при посадке")
	if Farm.player_op(self, d, "plant", [-1, "potato"], {}):
		errs.append("в полную грядку посадилось пятое растение")
	var w0 := float(d["w"])
	Farm.player_op(self, d, "water", "bottle", {"water": 1})
	if float(d["w"]) <= w0:
		errs.append("полив из бутылки не прибавил влажности")
	Farm.player_op(self, d, "fert", "compost", {"compost": 1})
	if float(d["f"]) < 0.45:
		errs.append("компост не удобрил грядку: %.2f" % float(d["f"]))
	# 3. рост в хороших условиях, скрещивание при цветении
	Farm.speed = 40.0
	Farm.force_cross = 1.0
	Farm.force_mut = 0.0
	Farm.force_temp = 22.0
	Farm.force_season = "summer"
	var ticks := 0
	var all_ripe := false
	while ticks < 400 and not all_ripe:
		d["w"] = 0.6
		Farm.tick(self, d, 2.0)
		ticks += 1
		all_ripe = true
		for q in d["plants"]:
			if not Farm.ripe(q):
				all_ripe = false
	Farm.refresh(d)
	if not all_ripe:
		errs.append("растения не созрели за %d шагов" % ticks)
	var crossed := 0
	for q in d["plants"]:
		if q != null and String(q.get("x", "")) != "":
			crossed += 1
		if q != null and Farm.quality(q) < 0.35:
			errs.append("плохое качество при хорошем уходе: %s %.2f" % [String(q["c"]), Farm.quality(q)])
	if crossed < 1:
		errs.append("соседние культуры не скрестились: %d" % crossed)
	var ripe_mesh := (mdl.get_node("Plants/C0") as MeshInstance3D)
	if ripe_mesh.mesh == null:
		errs.append("у спелого растения нет модели")
	_log("v0.22 грядка: созрела за %d шагов, скрещено %d" % [ticks, crossed])
	_look_at(d["base"])
	await _frames(6)
	await _shot("70_planter")
	hud.open_farm(d)
	await _frames(6)
	await _shot("71_farm_window")
	hud.close_panel(true)
	var hyb0 := player.count("seed_healberry") + player.count("seed_sweetcorn")
	var b0 := player.count("berries")
	if not Farm.player_op(self, d, "harvest_all", 0, {}):
		errs.append("урожай не собрался")
	if player.count("berries") <= b0:
		errs.append("ягоды не попали в инвентарь")
	if player.count("seed_healberry") + player.count("seed_sweetcorn") <= hyb0:
		errs.append("скрещивание не дало семян гибрида")
	if Farm.has_plants(d):
		errs.append("после сбора в грядке остались растения")
	# 4. гибрид растёт и даёт свой урожай
	if player.count("seed_healberry") > 0:
		Farm.player_op(self, d, "plant", [0, "healberry"], {"seed_healberry": 1})
		for k in 300:
			d["w"] = 0.6
			Farm.tick(self, d, 2.0)
			if Farm.ripe(d["plants"][0]):
				break
		var hb0 := player.count("heal_berry")
		Farm.player_op(self, d, "harvest", 0, {})
		if player.count("heal_berry") <= hb0:
			errs.append("целебная малина не дала урожая")
	# 5. морская вода губит, пресная смывает соль (рост — с обычной скоростью: росток не должен успеть созреть)
	Farm.speed = 1.0
	player.give("seed_potato", 1, true)
	Farm.player_op(self, d, "plant", [1, "potato"], {"seed_potato": 1})
	player.give("bucket_salt", 1, true)
	Farm.player_op(self, d, "water", "salt", {"bucket_salt": 1}, {"bucket": 1})
	if float(d["salt"]) < 0.4 or player.count("bucket") < 1:
		errs.append("морская вода не засолила грядку или ведро не вернулось: соль %.2f" % float(d["salt"]))
	for k in 30:
		d["w"] = 0.6
		Farm.tick(self, d, 2.0)
	var php := float(d["plants"][1]["hp"]) if d["plants"][1] != null else 0.0
	if php > 0.95:
		errs.append("соль не вредит растению: здоровье %.2f" % php)
	player.give("bucket_fresh", 1, true)
	var s0 := float(d["salt"])
	Farm.player_op(self, d, "water", "fresh", {"bucket_fresh": 1}, {"bucket": 1})
	if float(d["salt"]) >= s0:
		errs.append("пресная вода не смывает соль")
	# 6. бочка для дождя рядом поливает сама
	var bar := spawn_deploy_local("rain_barrel", (d["base"] as Vector3) + Vector3(0, 0, 1.8), 0.0)
	Inv.add(bar["items"], "water", 5)
	d["w"] = 0.1
	d["salt"] = 0.0
	Farm.tick(self, d, 2.0)
	if float(d["w"]) < 0.3 or Inv.count(bar["items"], "water") != 4:
		errs.append("бочка рядом не полила грядку: влажность %.2f, воды в бочке %d" % [float(d["w"]), Inv.count(bar["items"], "water")])
	if (Farm.conditions(self, d)["barrel"] as Dictionary).is_empty():
		errs.append("окно грядки не видит бочку")
	# 7. сохранение и сеть: состояние грядки переживает упаковку
	var pk := Farm.pack(d)
	var dd2 := {"plants": []}
	Farm.init_state(dd2)
	Farm.unpack(dd2, pk)
	if str(Farm.pack(dd2)) != str(pk):
		errs.append("состояние грядки не переживает упаковку")
	var saved := false
	for e in SaveGame.collect(self).get("deploys", []):
		if String(e["kind"]) == "planter" and not (e.get("farm", {}) as Dictionary).is_empty():
			saved = true
	if not saved:
		errs.append("грядка не попадает в сохранение")
	if not Net.obj_state(d).has("farm"):
		errs.append("состояние грядки не уходит гостям")
	# 8. компостер
	var cmp := spawn_deploy_local("composter", (d["base"] as Vector3) + Vector3(2.4, 0, 0), 0.0)
	Inv.add(cmp["items"], "berries", 8)
	for k in 3:
		Farm.tick_composter(cmp, Farm.COMPOST_T / 2.5)
	if Inv.count(cmp["items"], "compost") < 1 or Inv.count(cmp["items"], "berries") > 4:
		errs.append("компостер не сделал компост: компоста %d, ягод %d" % [Inv.count(cmp["items"], "compost"), Inv.count(cmp["items"], "berries")])
	# 9. вещи в руках
	for hid: String in ["bucket", "bucket_fresh", "seed_corn", "potato", "corn", "pumpkin", "compost", "veg_stew"]:
		var hm := Farm.held_model(hid)
		if hm == null or hm.find_children("*", "MeshInstance3D", true, false).size() < 1:
			errs.append("нет модели в руке: %s" % hid)
		if hm != null:
			hm.free()
	Farm.speed = 1.0
	Farm.force_cross = -1.0
	Farm.force_mut = -1.0
	Farm.force_temp = INF
	Farm.force_season = ""
	# 10. деревни: огороды, колодец, фермер
	var vill := world.monuments_of("village")
	var farmer := false
	for a in actors:
		if a is Trader and String(a.shop) == "farmer":
			farmer = true
	if not farmer:
		errs.append("в деревне нет фермера")
	for v in vill:
		if (v.get("plots", []) as Array).size() < 20 or not v.has("well"):
			errs.append("у деревни %s нет огорода или колодца" % village_name(v))
	if not vill.is_empty():
		var v0: Dictionary = vill[0]
		if not Farm.near_well(self, v0["well"]):
			errs.append("колодец деревни не находится")
		var pl0: Array = v0["plots"][0]
		var ppos: Vector3 = pl0[0]
		_revive(ppos + Vector3(0, 0.2, 4.0))
		Farm._fld_t = 0.0
		Farm.tick_fields(self, 1.0)
		var holder = v0.get("field_node")
		if holder == null or (holder as Node3D).get_child_count() != (v0["plots"] as Array).size():
			errs.append("растения огорода деревни не появились")
		var g0 := Farm.plot_g(self, pl0)
		if g0 < 0.0 or g0 > 1.0:
			errs.append("рост огорода вне 0..1: %.2f" % g0)
		player.position = Vector3(ppos.x - 3.5, world.h(ppos.x - 3.5, ppos.z + 5.0) + 1.0, ppos.z + 5.0)
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
		await _frames(3)
		_look_at(ppos)
		await _frames(8)
		await _shot("72_village_field")
		player.set_physics_process(true)
	for k in [cmp, bar, d]:
		remove_deploy(k)
	_revive(keep)
	await _frames(2)
	for e in errs:
		_log("ОШИБКА v0.22: " + str(e))
	_log("v0.22 проверка: %s" % ("OK" if errs.is_empty() else "FAIL"))
	return errs.is_empty()

## 0.23: проходимость дверных проёмов монументов. Цилиндр чуть шире капсулы игрока (r 0.36, от 0.45 до 1.95 м над порогом —
## ниже игрок перешагивает) ведут сквозь проём от 1 м снаружи до 1 м внутри; в самой стене — только по проёму, рядом с ней
## можно чуть сместиться вбок. Двери с ключ-картой на время проверки открыты
var _door_report: Array = []
func _sweep_doors() -> void:
	_door_report.clear()
	var opened: Array = []
	for it in world.interactables:
		if String(it.get("type", "")) == "mondoor" and it.has("shape"):
			var dcs: CollisionShape3D = it["shape"]
			if is_instance_valid(dcs) and not dcs.disabled:
				dcs.disabled = true
				opened.append(dcs)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := game3d.get_world_3d().direct_space_state
	var sh := CylinderShape3D.new()
	sh.radius = 0.36
	sh.height = 1.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = 1
	var n_ok := 0
	for d in Monuments.doors:
		var o: Vector3 = d["o"]
		var a: Vector3 = d["a"]
		var n: Vector3 = d["n"]
		var w: float = d["w"]
		var lim := maxf(0.0, w / 2.0 - 0.37)
		var bad := INF
		for si in 21:
			var sv := -1.0 + si * 0.1
			var mx := lim if absf(sv) < 0.45 else 0.45
			var offs: Array = [0.0]
			for k: float in [0.15, 0.3, 0.45]:
				if k <= mx + 0.001:
					offs.append(k)
					offs.append(-k)
			var free := false
			for off in offs:
				q.transform = Transform3D(Basis.IDENTITY, o + n * sv + a * float(off) + Vector3(0, 0.45 + 0.75, 0))
				if space.intersect_shape(q, 1).is_empty():
					free = true
					break
			if not free:
				bad = sv
				break
		if bad == INF:
			n_ok += 1
		else:
			var lp: Vector3 = d["lp"]
			_door_report.append("%s: проём %.2f × %s, локально (%.1f, %.1f, %.1f) — не пройти в %.1f м от стены" % [String(d["mon"]), w,
				"открыт" if float(d["h"]) > 50.0 else "%.2f" % float(d["h"]), lp.x, lp.y, lp.z, bad])
	for ocs in opened:
		(ocs as CollisionShape3D).disabled = false
	_log("[diag] проёмы монументов: проходимы %d из %d" % [n_ok, Monuments.doors.size()])
	for r in _door_report:
		_log("[diag] DOOR " + String(r))

## Мировая точка по координатам монумента
static func _mon_pt(m: Dictionary, p: Vector3) -> Vector3:
	return Vector3(float(m["x"]), float(m["baseY"]), float(m["z"])) + p.rotated(Vector3.UP, float(m["rot"]))

## Игрок идёт по прямой от a к b (координаты монумента; y — над землёй монумента, 0 — по рельефу). true — дошёл
func _v230_walk(m: Dictionary, a: Vector3, b: Vector3, limit: float = 8.0) -> bool:
	var wa := _mon_pt(m, a)
	var wb := _mon_pt(m, b)
	if a.y <= 0.0:
		wa.y = maxf(world.h(wa.x, wa.z), wa.y) + 0.15
	else:
		wa.y += 0.15
	var dir := Vector3(wb.x - wa.x, 0, wb.z - wa.z).normalized()
	var reached := func() -> bool: return (player.position - wb).dot(dir) > -0.2
	await _v190_walk(wa, atan2(-dir.x, -dir.z), limit, reached)
	var ok: bool = (player.position - wb).dot(dir) > -0.4
	_log("  проход %s: %s, осталось %.1f м" % [String(m.get("name", m["type"])), "OK" if ok else "НЕТ", maxf(0.0, -(player.position - wb).dot(dir))])
	_v230_last = ""
	if not ok:
		# что мешает: коллизии капсулы игрока чуть впереди (координаты монумента)
		var inv := func(wp: Vector3) -> Vector3: return (wp - Vector3(float(m["x"]), float(m["baseY"]), float(m["z"]))).rotated(Vector3.UP, -float(m["rot"]))
		var lp: Vector3 = inv.call(player.position)
		_v230_last = " [стоп в (%.2f, %.2f, %.2f), осталось %.1f м" % [lp.x, lp.y, lp.z, -(player.position - wb).dot(dir)]
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.8
		var cq := PhysicsShapeQueryParameters3D.new()
		cq.shape = cap
		cq.collision_mask = 1
		cq.transform = Transform3D(Basis.IDENTITY, player.position + dir * 0.25 + Vector3(0, 0.95, 0))
		var hits := game3d.get_world_3d().direct_space_state.intersect_shape(cq, 6)
		for hh in hits:
			var co: Object = hh.get("collider")
			var desc := str(co.get_class()) if co != null else "?"
			if co is CollisionObject3D:
				var owner_id: int = (co as CollisionObject3D).shape_find_owner(int(hh.get("shape", 0)))
				var sn := (co as CollisionObject3D).shape_owner_get_owner(owner_id)
				if sn is CollisionShape3D:
					var cs3 := sn as CollisionShape3D
					var sz := ""
					if cs3.shape is BoxShape3D:
						sz = " box %s" % str((cs3.shape as BoxShape3D).size)
					elif cs3.shape is CylinderShape3D:
						sz = " cyl r%.2f h%.2f" % [(cs3.shape as CylinderShape3D).radius, (cs3.shape as CylinderShape3D).height]
					var cl: Vector3 = inv.call(cs3.global_position)
					desc += " %s @(%.2f, %.2f, %.2f)%s" % [(co as Node).name, cl.x, cl.y, cl.z, sz]
			_v230_last += "; " + desc
		_v230_last += "]"
	return ok
var _v230_last := ""

## v0.23: проёмы монументов (игрок проходит в полный рост), новые помещения — колокольня, усадьба, штаб, салон самолёта;
## новые ящики идут после старых номеров объектов мира
## 0.25: на стулья, скамьи и кресла можно сесть — и встать туда же, откуда сел
func _test_v250() -> bool:
	var errs: Array = []
	_revive(player.position)
	player.hp = 100000.0
	var n_seats := world.seats.size()
	_log("V25: мест для сидения: %d" % n_seats)
	if n_seats < 40:
		errs.append("мало мест для сидения: %d" % n_seats)
	# сиденья не утоплены в стены: над сиденьем (грудь сидящего) нет коллизий
	var space := game3d.get_world_3d().direct_space_state
	var bad := 0
	for st in world.seats:
		var q := PhysicsPointQueryParameters3D.new()
		q.position = (st["pos"] as Vector3) + Vector3(0, 0.45, 0)
		q.collision_mask = 1
		if not space.intersect_point(q, 1).is_empty():
			bad += 1
			if bad <= 6:
				_log("  место в стене: %s %s" % [String(st["name"]), str(st["pos"])])
	if float(bad) > float(n_seats) / 6.0:
		errs.append("мест внутри стен: %d из %d" % [bad, n_seats])
	# сесть на стул в деревне и на скамью, потом встать
	var picks: Array = []
	for nm in ["стул", "скамья", "кресло"]:
		for st in world.seats:
			if String(st["name"]) == nm:
				picks.append(st)
				break
	for st in picks:
		var sp: Vector3 = st["pos"]
		var f := Vector3(-sin(float(st["yaw"])), 0, -cos(float(st["yaw"])))
		var stand := Vector3(sp.x, sp.y - 0.4, sp.z) + f * 0.9
		player.position = stand
		player.velocity = Vector3.ZERO
		await get_tree().physics_frame
		var from := player.position
		if not player.sit_on(st):
			errs.append("не сесть: %s" % String(st["name"]))
			continue
		await _sim(1.0)     # кадры игры с тиком игрока (глаза опускаются плавно)
		if not player.seated():
			errs.append("встал сам: %s" % String(st["name"]))
			continue
		var want := sp - Vector3(0, Player.SIT_HIPS, 0)
		if player.position.distance_to(want) > 0.05:
			errs.append("%s: тело не на сиденье (%.2f м)" % [String(st["name"]), player.position.distance_to(want)])
		if absf(player.eye_h - Player.EYE_SIT) > 0.1:
			errs.append("%s: глаза не опустились (%.2f)" % [String(st["name"]), player.eye_h])
		# лицом от спинки (у скамьи — туда, откуда подошли)
		var face := Vector3(-sin(player.sit_yaw), 0, -cos(player.sit_yaw))
		if face.dot(f) < 0.7:
			errs.append("%s: сел не лицом вперёд" % String(st["name"]))
		if String(st["name"]) == "стул":
			await _shot("25_sit")
		player.stand_up()
		await _frames(3)
		if player.seated() or player.position.distance_to(from) > 0.6:
			errs.append("%s: встал не туда (%.2f м от места, где сел)" % [String(st["name"]), player.position.distance_to(from)])
	if picks.size() < 2:
		errs.append("нет стульев или скамеек в мире")
	player.hp = 100.0
	for e in errs:
		_log("V25 ERR " + String(e))
	_log("V25 %s" % ("OK" if errs.is_empty() else "FAIL"))
	return errs.is_empty()

func _test_v260() -> bool:
	var errs: Array = []
	_revive(player.position)
	player.hp = 100000.0
	player.hurt_t = 0.0
	# 1. список эмоций
	var ids := {}
	for g in Gestures.LIST:
		var gid := String(g["id"])
		if ids.has(gid) or Gestures.dur(gid) < 1.0 or not Gestures.target(gid, 1.0).has("ar"):
			errs.append("эмоция с ошибкой: %s" % gid)
		ids[gid] = true
	if ids.size() < 8:
		errs.append("мало эмоций: %d" % ids.size())
	# 2. модель человека: жест меняет позу рук, убирает предмет из руки и сам заканчивается
	var h := Humanoid.new()
	h.build("villager", "spear")
	game3d.add_child(h)
	h.position = player.position + Vector3(0, -50, 0)
	h.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
	var r0: Vector3 = h.arm_r.rotation
	h.play_gesture("wave")
	h.gesture_t = 1.0
	h.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
	if h.arm_r.rotation.distance_to(r0) < 1.5 or h.arm_r.rotation.z > -1.5:
		errs.append("«Привет»: рука не поднялась (%s)" % str(h.arm_r.rotation))
	if h.weapon != null and h.weapon.visible:
		errs.append("в жесте предмет остался в руке")
	h.play_gesture("thumbs_up")
	h.gesture_t = 1.0
	h.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
	if h.thumb == null or not h.thumb.visible:
		errs.append("«Класс»: не виден большой палец")
	h.gesture_tick(5.0)
	h.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
	if h.gesture != "" or (h.thumb != null and h.thumb.visible) or (h.weapon != null and not h.weapon.visible):
		errs.append("жест не закончился сам")
	h.queue_free()
	# 3. колесо: сектор под указателем, выбор отпусканием
	if GestureWheel.sector_at(Vector2(0, -120)) != 0 or GestureWheel.sector_at(Vector2(4, 6)) != -1:
		errs.append("колесо: неверный сектор")
	hud.gesture_ui.show_wheel()
	hud.gesture_ui.move(Vector2(150, -40))
	var want_sel := GestureWheel.sector_at(Vector2(150, -40))
	await _frames(4)
	await _shot("26_wheel")
	var picked := hud.gesture_ui.close()
	if want_sel < 0 or picked != String(Gestures.LIST[want_sel]["id"]):
		errs.append("колесо: выбрано «%s»" % picked)
	# 4. игрок машет жителю: камера сзади, своё тело видно, житель машет в ответ
	var vil = null
	for a in actors:
		if a is Villager and a.alive and a.target == null:
			vil = a
			break
	if vil != null:
		var to: Vector3 = vil.position - player.position
		to.y = 0.0
		var dir := to.normalized() if to.length() > 0.1 else Vector3.FORWARD
		# встаём так, чтобы за спиной было свободно (камера сзади не упиралась в дом или забор)
		for k in 12:
			var dk := dir.rotated(Vector3.UP, float(k) * TAU / 12.0)
			var sp: Vector3 = vil.position - dk * 3.5
			sp.y = world.h(sp.x, sp.z)
			if absf(sp.y - vil.position.y) > 0.8:
				continue
			var eye := sp + Vector3(0, 1.6, 0)
			var rq := PhysicsRayQueryParameters3D.create(eye, eye - dk * (Player.TP_DIST + 0.6) + Vector3(0, 0.4, 0))
			var ex26: Array[RID] = [player.get_rid()]
			rq.exclude = ex26
			if game3d.get_world_3d().direct_space_state.intersect_ray(rq).is_empty():
				dir = dk
				break
		player.position = vil.position - dir * 3.5 + Vector3(0, 0.3, 0)
		player.velocity = Vector3.ZERO
		player.yaw = atan2(-dir.x, -dir.z)
		player.pitch = -0.12
		await get_tree().physics_frame
	else:
		_log("V26: рядом нет жителя — без ответа")
	# забредшие враги рядом могут ударить и прервать эмоцию — убираем
	for a in actors:
		if is_instance_valid(a) and not a.removed and a.alive and String(a.faction) in ["zombie", "bandit", "animal"] and a.dist_to(player.position) < 60.0:
			a.remove()
	actors = actors.filter(func(x): return is_instance_valid(x) and not x.removed)
	player.hurt_t = 0.0
	if not player.play_gesture("wave"):
		errs.append("игрок не смог помахать")
	if vil != null:
		# отвечает ближайший мирный (может оказаться не этот житель, а стражник или сосед)
		var waved := 0
		for a in actors:
			if is_instance_valid(a) and a is Actor and a.model != null and String(a.model.gesture) == "wave":
				waved += 1
		if waved != 1:
			errs.append("в ответ помахали %d (нужен 1)" % waved)
	await _sim(0.7)
	if player.gesture != "wave":
		errs.append("эмоция игрока прервалась сама")
	if player.tp_k < 0.9 or player.self_body == null or not player.self_body.visible or player.camera.position.z < 1.0:
		errs.append("нет вида со стороны (tp %.2f, z %.2f)" % [player.tp_k, player.camera.position.z])
	if player.vm.visible:
		errs.append("руки от первого лица видны во время эмоции")
	await _shot("26_emote")
	await _sim(3.0)
	if player.gesture != "" or player.tp_k > 0.01 or absf(player.camera.position.z) > 0.01 or not player.vm.visible:
		errs.append("после эмоции камера не вернулась (tp %.2f, z %.2f)" % [player.tp_k, player.camera.position.z])
	# урон прерывает эмоцию
	player.play_gesture("dance")
	player.damage(1.0, Vector3.FORWARD)
	await _sim(0.2)
	if player.gesture != "":
		errs.append("урон не прервал эмоцию")
	player.hp = 100.0
	for e in errs:
		_log("V26 ERR " + String(e))
	_log("V26 %s" % ("OK" if errs.is_empty() else "FAIL"))
	return errs.is_empty()

## 0.27: чат и быстрые фразы, команда (общие права, нет урона по своим, подпись со здоровьем),
## звуки эмоций, новые жесты (свист, «эй!», честь, сесть на землю, лечь), жесты для зашедших позже
func _test_v270() -> bool:
	var errs: Array = []
	_log("V27: чат, команда, эмоции со звуком")
	hud.close_panel(true)
	player.hurt_t = 0.0
	for a in actors:
		if is_instance_valid(a) and not a.removed and a.alive and String(a.faction) in ["zombie", "bandit", "animal"] and a.dist_to(player.position) < 60.0:
			a.remove()
	actors = actors.filter(func(x): return is_instance_valid(x) and not x.removed)
	# 1. новые жесты и их звуки
	for gid in ["hey", "whistle", "salute", "sit_ground", "lie"]:
		if not Gestures.has(gid):
			errs.append("нет жеста %s" % gid)
	if not Gestures.is_loop("lie") or Gestures.is_loop("wave"):
		errs.append("поза «лечь» должна держаться, «привет» — нет")
	var claps := Gestures.sounds_between("clap", 0.0, Gestures.dur("clap")).size()
	if claps < 4 or claps > 8:
		errs.append("хлопков за жест: %d" % claps)
	if Gestures.sounds_between("clap", 1.0, 1.0).size() != 0 or Gestures.sounds_between("hey", 0.0, 1.0) != ["hey"] or Gestures.sounds_between("whistle", 0.5, 2.0).size() != 0:
		errs.append("звуки жестов не по времени")
	for snd in ["clap", "whistle", "hey"]:
		if not sfx.streams.has(snd):
			errs.append("нет звука %s" % snd)
	# 2. модель: сидит на земле (бёдра низко, колени согнуты), лежит (тело горизонтально), потом встаёт как было
	var h := Humanoid.new()
	h.build("player", "")
	game3d.add_child(h)
	h.position = player.position + Vector3(0, -50, 0)
	h.play_gesture("sit_ground")
	h.gesture_t = 2.0
	h.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
	if h.hips.position.y > 0.3 or h.knee_l.rotation.x < 1.5 or h.leg_l.position.y > 0.3:
		errs.append("сесть на землю: бёдра %.2f, колено %.2f" % [h.hips.position.y, h.knee_l.rotation.x])
	h.gesture_tick(500.0)
	if h.gesture != "sit_ground":
		errs.append("поза «сесть» закончилась сама")
	h.play_gesture("lie")
	h.gesture_t = 2.0
	h.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
	if h.body.rotation.x > -1.4 or h.body.position.z < 0.5:
		errs.append("лечь: поворот тела %.2f, сдвиг %.2f" % [h.body.rotation.x, h.body.position.z])
	h.play_gesture("")
	h.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
	if absf(h.body.rotation.x) > 0.01 or h.body.position.length() > 0.01 or absf(h.hips.position.y - Humanoid.HIP_Y) > 0.01:
		errs.append("после позы тело не вернулось (%.2f, %s)" % [h.body.rotation.x, str(h.body.position)])
	h.play_gesture("salute")
	h.gesture_t = 1.2
	h.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
	var hand: Vector3 = h.arm_r.global_transform * Vector3(0, -0.62, 0)
	var head: Vector3 = h.head_pivot.global_position
	if hand.y < head.y - 0.05 or hand.distance_to(head) > 0.6:
		errs.append("честь: рука не у головы (%.2f м)" % hand.distance_to(head))
	h.queue_free()
	# 3. колесо эмоций и колесо фраз
	if GestureWheel.sector_at(Vector2(0, -120), ChatUI.PHRASES.size()) != 0:
		errs.append("колесо фраз: неверный сектор")
	hud.gesture_ui.show_wheel()
	hud.gesture_ui.move(Vector2(-160, -60))
	await _frames(4)
	await _shot("27_wheel")
	hud.gesture_ui.close()
	hud.phrase_ui.show_wheel()
	hud.phrase_ui.move(Vector2(0, -150))
	await _frames(4)
	await _shot("27_phrases")
	var ph := hud.phrase_ui.close()
	if ph != "help":
		errs.append("колесо фраз: выбрано «%s»" % ph)
	_phrase_pick_id(ph)
	var last := String(hud.chat_ui.history.back()) if not hud.chat_ui.history.is_empty() else ""
	if last != "%s: Помогите!" % net.my_name:
		errs.append("быстрая фраза не попала в чат («%s»)" % last)
	# 4. чат: Enter открывает строку, сообщение уходит, команды отвечают
	hud.chat_ui.open_chat()
	await _frames(2)
	if not hud.chat_ui.open or not hud.chat_ui.input.has_focus():
		errs.append("чат не открылся или строка без фокуса")
	hud.chat_ui.input.text = "Есть кто на [b]острове[/b]?"
	await _frames(2)
	await _shot("27_chat")
	hud.chat_ui._submit(hud.chat_ui.input.text)
	if hud.chat_ui.open:
		errs.append("чат не закрылся после отправки")
	last = String(hud.chat_ui.history.back()) if not hud.chat_ui.history.is_empty() else ""
	if last != "%s: Есть кто на [b]острове[/b]?" % net.my_name:
		errs.append("сообщение не в чате («%s»)" % last)
	var n_hist: int = hud.chat_ui.history.size()
	hud.chat_ui._submit("/помощь")
	if hud.chat_ui.history.size() != n_hist:
		errs.append("команда чата ушла как сообщение")
	hud.chat_ui._submit("   ")
	if hud.chat_ui.history.size() != n_hist:
		errs.append("пустое сообщение ушло в чат")
	# 5. команда: свои могут сносить, открывать запертое, спать на чужих спальниках; чужие — нет
	var keep_teams: Dictionary = net.teams.duplicate()
	net.teams = {"Аня": 1, "Боря": 1, "Вера": 2}
	if not net.allies("Аня", "Боря") or net.allies("Аня", "Вера") or net.allies("Гена", "Вера") or not net.allies("Гена", "Гена"):
		errs.append("свои/чужие по команде")
	if not net.can_use("Аня", "Боря") or net.can_use("Аня", "Вера") or not net.can_use("", "Вера"):
		errs.append("права команды на постройки")
	if net.team_members(1) != ["Аня", "Боря"]:
		errs.append("состав команды: %s" % str(net.team_members(1)))
	# товарищ: зелёная подпись со здоровьем, урона по нему нет; облачко с репликой гаснет
	var np := NetPlayer.new()
	var fwd := player.forward()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var at := player.position + fwd * 3.0
	at.y = world.h(at.x, at.z)
	net.teams = {net.my_name: 3, "Друг": 3}
	np.setup_net(self, 78, "Друг", at)
	np.apply_state(at, atan2(fwd.x, fwd.z), 0.0, 1, "")
	np.set_net_hp(64)
	if not np.label.text.contains("64%") or np.label.modulate.g < 0.9 or np.label.modulate.r > 0.8:
		errs.append("подпись товарища: «%s»" % np.label.text)
	hud._hint_at.erase("ff")
	np.take_damage(20.0, player, fwd)
	if not hud._hint_at.has("ff"):
		errs.append("удар по товарищу не остановлен")
	np.say("Привет, я тут!")
	if np.bubble == null or not np.bubble.visible or np.bubble.text != "Привет, я тут!":
		errs.append("нет облачка над игроком")
	# жест, который уже идёт, — тем, кто зашёл позже
	net.puppets[78] = np
	np.play_gesture("lie")
	np.model.gesture_t = 40.0
	var gst := net._gesture_states(0)
	if not gst.has(78) or String(gst[78][0]) != "lie":
		errs.append("хозяин не собрал идущие жесты: %s" % str(gst))
	np.model.play_gesture("")
	net._apply_gesture_states({78: ["sit_ground", 12.5]})
	if String(np.model.gesture) != "sit_ground" or absf(float(np.model.gesture_t) - 12.5) > 0.01:
		errs.append("зашедший позже не видит позу: %s %.1f" % [np.model.gesture, float(np.model.gesture_t)])
	for i in 8:
		np.net_tick(1.0 / 30.0)
		await get_tree().process_frame
	_look_at(np.chest_pos())
	await _frames(4)
	await _shot("27_mate")
	np._bubble_tick(30.0)
	if np.bubble.visible:
		errs.append("облачко не погасло")
	net.puppets.erase(78)
	np.queue_free()
	net.teams = {}
	np = NetPlayer.new()
	np.setup_net(self, 79, "Чужой", at)
	np.set_net_hp(50)
	if np.label.text != "Чужой":
		errs.append("у чужого видно здоровье: «%s»" % np.label.text)
	np.queue_free()
	net.teams = keep_teams
	# 6. игрок садится на землю и ложится: вид со стороны, поза держится, урон поднимает
	player.velocity = Vector3.ZERO
	player.hurt_t = 0.0
	if not player.play_gesture("sit_ground"):
		errs.append("игрок не смог сесть на землю")
	await _sim(1.5)
	if player.gesture != "sit_ground" or player.tp_k < 0.9:
		errs.append("сидит на земле: жест «%s», вид %.2f" % [player.gesture, player.tp_k])
	await _shot("27_sit")
	player.play_gesture("lie")
	await _sim(1.5)
	if player.gesture != "lie":
		errs.append("игрок не лёг")
	await _shot("27_lie")
	player.damage(1.0, Vector3.FORWARD)
	await _sim(0.2)
	if player.gesture != "":
		errs.append("урон не поднял лежащего")
	player.hp = 100.0
	for e in errs:
		_log("V27 ERR " + String(e))
	_log("V27 %s" % ("OK" if errs.is_empty() else "FAIL"))
	return errs.is_empty()

func _phrase_pick_id(id: String) -> void:
	if id != "":
		hud.chat_ui.say_phrase(id)

## 0.26.1: расстояние по земле (XZ) от точки до отрезка дороги
static func _flat_seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), Vector2(a.x, a.z), Vector2(b.x, b.z))
	return q.distance_to(Vector2(p.x, p.z))

## 0.26.2: что стоит на дорогах деревни. Твёрдое ищем физикой (коробка 0.4 × 1 м над землёй вдоль каждой дорожки),
## нетвёрдое — по списку деталей без коллизии (Monuments.probe). Площадь и концы дорожек (крыльцо, ворота) не считаем.
## Ответ — список «x, z — размер» в координатах монумента (без повторов)
func _walk_clutter(v: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	var rot := float(v["rot"])
	var base := Vector3(float(v["x"]), 0.0, float(v["z"]))
	var pc: Vector3 = v["plaza"]
	var pr := 5.7 if v.get("fishing", false) else 6.8
	var space := game3d.get_world_3d().direct_space_state
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.4, 1.0, 0.4)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = 1
	var by := float(v.get("baseY", (v["walks"][0][0] as Vector3).y))
	var note := func(wp: Vector3, sz: String) -> void:
		var lp := Vector3(wp.x - base.x, 0, wp.z - base.z).rotated(Vector3.UP, -rot)
		var k := "%.0f,%.0f" % [lp.x * 2.0, lp.z * 2.0]
		if seen.has(k) or out.size() >= 14:
			return
		seen[k] = true
		out.append("(%.1f, %.1f) %s" % [lp.x, lp.z, sz])
	for wk in v["walks"]:
		var a: Vector3 = wk[0]
		var b: Vector3 = wk[1]
		var w := float(wk[2])
		var L := Vector2(b.x - a.x, b.z - a.z).length()
		var dir := Vector3(b.x - a.x, 0, b.z - a.z) / maxf(L, 0.01)
		var side := Vector3(dir.z, 0, -dir.x)
		var lat: Array = [0.0] if w < 1.4 else [0.0, w / 2.0 - 0.3, -(w / 2.0 - 0.3)]
		var t := 1.0
		while t < L - 1.0:
			for o: float in lat:
				var p := a + dir * t + side * o
				if Vector2(p.x - pc.x, p.z - pc.z).length() < pr:
					continue
				var gy := maxf(by, world.h(p.x, p.z))
				q.transform = Transform3D(Basis(), Vector3(p.x, gy + 0.78, p.z))
				for hit in space.intersect_shape(q, 4):
					var col = hit["collider"]
					if col == null or not is_instance_valid(col) or col is CharacterBody3D or col is Actor:
						continue
					var hp := p
					var nm2 := String(col.name)
					var terrain_hit := false
					if col is CollisionObject3D:
						var own = (col as CollisionObject3D).shape_owner_get_owner((col as CollisionObject3D).shape_find_owner(int(hit["shape"])))
						if own is Node3D:
							hp = (own as Node3D).global_position
							var cs := own as CollisionShape3D
							if cs != null and (cs.shape is ConcavePolygonShape3D or cs.shape is HeightMapShape3D):
								terrain_hit = true
							elif cs != null and cs.shape is BoxShape3D:
								var bs: Vector3 = (cs.shape as BoxShape3D).size
								nm2 = "%.1f×%.1f×%.1f" % [bs.x, bs.y, bs.z]
							elif cs != null and cs.shape is CylinderShape3D:
								nm2 = "цил r%.2f h%.1f" % [(cs.shape as CylinderShape3D).radius, (cs.shape as CylinderShape3D).height]
					if not terrain_hit:
						note.call(hp, nm2)
			t += 0.5
		# детали без коллизии (клумбы, грядки, ковры…), если выше 0.25 м над землёй и ниже 2 м
		for e in Monuments.probe:
			var tr: Transform3D = e[0]
			var sz: Vector3 = e[1]
			var c := tr.origin
			if Vector2(c.x - base.x, c.z - base.z).length() > 40.0:
				continue
			if c.y - sz.y / 2.0 > by + 2.0 or c.y + sz.y / 2.0 < by + 0.25:
				continue
			if Vector2(c.x - pc.x, c.z - pc.z).length() < pr:
				continue
			var hit_w := false
			for fx: float in [-0.5, 0.0, 0.5]:
				for fz: float in [-0.5, 0.0, 0.5]:
					var cp: Vector3 = tr * Vector3(fx * sz.x, 0.0, fz * sz.z)
					var cl := Geometry2D.get_closest_point_to_segment(Vector2(cp.x, cp.z), Vector2(a.x, a.z), Vector2(b.x, b.z))
					var along := Vector2(cl.x - a.x, cl.y - a.z).length()
					if along > 1.0 and along < L - 1.0 and cl.distance_to(Vector2(cp.x, cp.z)) < w / 2.0 - 0.1:
						hit_w = true
			if hit_w:
				note.call(c, "без коллизии %.1f×%.1f×%.1f" % [sz.x, sz.y, sz.z])
	return out

## 0.26.1: в деревнях огороды не на дорогах, прилавки открыты к площади и не стоят на улице
## 0.28.1: огонь факела в руке не гаснет; консоль разработчика (команды, дополнение, полёт, бессмертие)
func _test_v281() -> bool:
	var errs: Array = []
	_log("V28.1: факел и консоль разработчика")
	hud.close_panel(true)
	if player.riding():
		player.dismount(false)
	if player.seated():
		player.stand_up()
	player.stop_gesture()
	var keep_pos := player.position
	var keep_main: Array = player.main
	var keep_belt: Array = player.belt
	var keep_sel := int(player.sel)
	var keep_known: Array = player.known.duplicate()
	var keep_hour := hour
	player.main = Inv.make(24)
	player.belt = Inv.make(6)
	player.sel = 0
	player.changed()
	# 1. факел: огонь и свет видны в руке и после нескольких кадров
	player.belt[0] = Inv.new_stack("torch", 1)
	player.belt[1] = Inv.new_stack("oil_lamp", 1)
	player.set_weapon("torch")
	await _frames(2)
	for i in 5:
		player.tick(1.0 / 60.0, false)
	var it: Node3D = player.vm.item
	var fl: Node3D = it.get_node_or_null("Flame") if it != null else null
	var li: Node3D = it.get_node_or_null("Light") if it != null else null
	if fl == null or li == null or not fl.visible or not li.visible:
		errs.append("факел в руке без огня или света (огонь %s, свет %s)" % [str(fl != null and fl.visible), str(li != null and li.visible)])
	# лампа без масла не горит — а факел после неё снова горит
	player.flash_on = false
	player.set_weapon("oil_lamp")
	await _frames(2)
	for i in 3:
		player.tick(1.0 / 60.0, false)
	var lf: Node3D = player.vm.item.get_node_or_null("Flame") if player.vm.item != null else null
	if lf == null or lf.visible:
		errs.append("выключенная лампа горит")
	player.flash_on = true
	player.set_weapon("torch")
	await _frames(2)
	for i in 3:
		player.tick(1.0 / 60.0, false)
	var fl2: Node3D = player.vm.item.get_node_or_null("Flame") if player.vm.item != null else null
	if fl2 == null or not fl2.visible:
		errs.append("факел после лампы без огня")
	# 2. консоль: открывается, команды, ошибки, дополнение
	var con: DevConsole = hud.console
	con.open_console()
	await _frames(2)
	if hud.panel != "console" or not con.input.has_focus():
		errs.append("консоль не открылась или строка без фокуса (%s)" % hud.panel)
	var n0 := con.lines.size()
	con.run("help")
	if con.lines.size() < n0 + DevConsole.CMDS.size():
		errs.append("help: строк %d" % (con.lines.size() - n0))
	var w0 := player.count("wood")
	con.run("give wood 123")
	if player.count("wood") != w0 + 123:
		errs.append("give wood 123: %d → %d" % [w0, player.count("wood")])
	con.run("дать бинт 2")
	if player.count("bandage") != 2:
		errs.append("«дать бинт 2»: бинтов %d" % player.count("bandage"))
	con.run("give чепуха_xyz")
	if not con.last().contains("Нет предмета"):
		errs.append("неизвестный предмет: «%s»" % con.last())
	con.run("абракадабра")
	if not con.last().contains("Нет такой команды"):
		errs.append("неизвестная команда: «%s»" % con.last())
	if con.complete("gi") != "give " or con.complete("give gasol") != "give gasoline " or con.complete("spawn wo") != "spawn wolf ":
		errs.append("дополнение: «%s», «%s», «%s»" % [con.complete("gi"), con.complete("give gasol"), con.complete("spawn wo")])
	# лечение и бессмертие
	player.hp = 30.0
	player.food = 10.0
	con.run("heal")
	if player.hp < 99.0 or player.food < 99.0:
		errs.append("heal: hp %.0f, сытость %.0f" % [player.hp, player.food])
	con.run("god")
	player.hurt_t = 0.0
	player.damage(80.0, Vector3.ZERO)
	var god_hp := float(player.hp)
	con.run("god")
	if not is_equal_approx(god_hp, 100.0) or player.god:
		errs.append("бессмертие: после удара hp %.0f, осталось включено %s" % [god_hp, str(player.god)])
	# время и погода
	con.run("time 22")
	var h22 := hour
	con.run("время день")
	if absf(h22 - 22.0) > 0.01 or absf(hour - 12.0) > 0.01:
		errs.append("время: %.1f и %.1f" % [h22, hour])
	con.run("weather rain")
	if weather.kind != "rain" or weather.strength() < 0.9:
		errs.append("погода: %s, сила %.2f" % [weather.kind, weather.strength()])
	con.run("погода ясно")
	if weather.kind != "clear":
		errs.append("погода не сменилась на ясно")
	# чертежи
	con.run("learn all")
	if player.known.size() < Crafting.RECIPES.size():
		errs.append("learn all: изучено %d из %d" % [player.known.size(), Crafting.RECIPES.size()])
	# телепорт к месту по названию
	var mon: Dictionary = world.monuments[1]
	con.run("tp " + String(mon["name"]))
	var md := Vector2(player.position.x - float(mon["x"]), player.position.z - float(mon["z"])).length()
	if md > float(mon.get("r", 20.0)) + 12.0:
		errs.append("tp к «%s»: до центра %.0f м" % [String(mon["name"]), md])
	# звери и «убить»
	var lane := _vehicle_lane(player.position)
	if not lane.is_empty():
		con.teleport(lane["pos"])
		player.yaw = float(lane["rot"])
		player.rotation.y = player.yaw
	var a0 := actors.size()
	con.run("spawn wolf 2")
	var wolves: Array = actors.slice(a0)
	if wolves.size() != 2 or not wolves.all(func(x): return x is Animal and String(x.species) == "wolf"):
		errs.append("spawn wolf 2: появилось %d" % wolves.size())
	con.run("kill 40")
	if wolves.any(func(x): return is_instance_valid(x) and x.alive):
		errs.append("kill: волки живы")
	# поставить пикап и заправить
	if not lane.is_empty():
		var nd := deploys.size()
		con.run("deploy car")
		if deploys.size() != nd + 1 or String(deploys.back()["kind"]) != "car":
			errs.append("deploy car: «%s»" % con.last())
		else:
			var car: Dictionary = deploys.back()
			con.run("fuel")
			if float(car["fuel"]) < 599.0:
				errs.append("fuel: в баке %.0f" % float(car["fuel"]))
			remove_deploy(car)
	# полёт: вперёд и вверх сквозь всё, после выключения — на земле
	var fp := player.position
	con.run("fly")
	if not player.fly:
		errs.append("полёт не включился")
	player.pitch = 0.5
	Input.action_press("move_forward")
	for i in 60:
		player.tick(1.0 / 60.0, true)
	Input.action_release("move_forward")
	var flown := player.position - fp
	_log("V28.1 полёт: смещение %s" % str(flown))
	if Vector2(flown.x, flown.z).length() < 8.0 or flown.y < 4.0:
		errs.append("полёт: смещение %s" % str(flown))
	con.run("fly")
	player.pitch = 0.0
	if player.fly or player.position.y < world.h(player.position.x, player.position.z) - 0.05:
		errs.append("после полёта: летим %s, под землёй" % str(player.fly))
	# в сетевой игре у гостя читы закрыты
	if con.history.size() < 15:
		errs.append("история команд: %d" % con.history.size())
	con.run("clear")
	con.run("help give")
	con.run("items лук")
	con.run("pos")
	await _frames(3)
	await _shot("28_console")
	con.close()
	if hud.panel != "":
		errs.append("консоль не закрылась")
	# назад
	player.main = keep_main
	player.belt = keep_belt
	player.sel = keep_sel
	player.known = keep_known
	hour = keep_hour
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	player.changed()
	if errs.is_empty():
		_log("V28.1 OK")
		return true
	for e in errs:
		_log("V28.1 ОШИБКА: " + str(e))
	return false

## 0.29: модели людей и животных — пропорции, стопы на земле, пальцы, кэш геометрии, снимки
func _model_box(n: Node3D) -> AABB:
	var bb := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var m := c as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		var b: AABB = m.global_transform * m.get_aabb()
		bb = b if first else bb.merge(b)
		first = false
	return bb

func _model_stats(h: Humanoid) -> Vector2i:
	var verts := 0
	var surf := 0
	for m in h.meshes:
		if is_instance_valid(m) and m.mesh != null:
			surf += m.mesh.get_surface_count()
			if m.mesh is ArrayMesh:
				for i in m.mesh.get_surface_count():
					verts += (m.mesh as ArrayMesh).surface_get_array_len(i)
	return Vector2i(verts, surf)

## v0.30: у каждого предмета свой вид в руке (нет безликой коробки), новые текстуры загружаются из файлов
## 0.31: подводный мир — ныряние и воздух, маска и ласты, затонувшие корабли, рифы и дары моря
func _test_v320() -> bool:
	var errs: Array = []
	_log("V32: детали и заготовки")
	hud.close_panel(true)
	var parts := ["planks", "nails", "tanned_leather", "glue", "metal_sheet", "wire", "blade", "glass", "battery", "circuit"]
	# 1. предметы, иконки, рецепты; микросхему можно только найти
	for id in parts:
		if not Items.ITEMS.has(id):
			errs.append("нет предмета " + id)
		elif not Icons.has(id):
			errs.append("нет иконки " + id)
		if not Items.COMPONENTS.has(id):
			errs.append("%s не в списке деталей" % id)
		var rr := Crafting.recipe_for(id)
		if id == "circuit":
			if rr != "":
				errs.append("микросхема крафтится")
		elif rr == "" or String(Crafting.RECIPES[rr]["cat"]) != "parts":
			errs.append("нет рецепта детали %s" % id)
	if Crafting.out_id("glue_fish") != "glue":
		errs.append("рыбий клей не даёт клей")
	# 2. все составляющие рецептов существуют; каждую деталь можно сделать или найти; без циклов
	var sources := {}
	for t in Items.TABLES:
		for e in Items.TABLES[t]:
			sources[String(e[0])] = true
	for sh in Items.SHOPS:
		for e in Items.SHOPS[sh]["stock"]:
			sources[String(e[0])] = true
	var uses := {}
	for rid in Crafting.RECIPES:
		for id in Crafting.RECIPES[rid]["cost"]:
			if not Items.ITEMS.has(String(id)):
				errs.append("рецепт %s: неизвестная составляющая %s" % [rid, id])
			uses[String(id)] = int(uses.get(String(id), 0)) + 1
	for id in Items.COMPONENTS:
		if Crafting.recipe_for(String(id)) == "" and not sources.has(String(id)):
			errs.append("деталь %s нельзя ни сделать, ни найти" % id)
	for id in parts:
		if int(uses.get(id, 0)) < 2:
			errs.append("деталь %s почти никуда не идёт (%d рецептов)" % [id, int(uses.get(id, 0))])
		if id != "planks" and id != "nails" and not sources.has(id):
			errs.append("деталь %s не попадается в добыче и у торговцев" % id)
	var depth := {}
	var ok_depth := true
	for _pass in 12:
		for rid in Crafting.RECIPES:
			var d := 0
			for id in Crafting.RECIPES[rid]["cost"]:
				var sub := Crafting.recipe_for(String(id))
				if sub != "" and sub != rid:
					d = maxi(d, int(depth.get(sub, 0)) + 1)
			depth[rid] = d
	for rid in depth:
		if int(depth[rid]) > 6:
			ok_depth = false
			errs.append("слишком длинная или зацикленная цепочка: %s (%d)" % [rid, int(depth[rid])])
	_log("V32: глубина цепочек — пикап %d, винтовка %d, верстак 1 %d, ящик %d" % [int(depth["car"]), int(depth["rifle"]), int(depth["workbench1"]), int(depth["box"])])
	if ok_depth and (int(depth["car"]) < 3 or int(depth["box"]) != 1):
		errs.append("цепочки: пикап %d, ящик %d" % [int(depth["car"]), int(depth["box"])])
	# ранняя игра: верстак 1 собирается без верстака из досок и гвоздей
	for id in Crafting.RECIPES["workbench1"]["cost"]:
		var sub := Crafting.recipe_for(String(id))
		if sub != "" and int(Crafting.RECIPES[sub]["wb"]) > 0:
			errs.append("верстак 1 требует деталь с верстака: " + String(id))
	for rid in ["hatchet", "pistol", "box", "workbench1", "car", "armor"]:
		var has_part := false
		for id in Crafting.RECIPES[rid]["cost"]:
			if parts.has(String(id)):
				has_part = true
		if not has_part:
			errs.append("рецепт %s не переделан под детали" % rid)
	# 3. крафт: доски и гвозди сразу, кожа — только у огня
	var keep_main := Inv.copy(player.main)
	var keep_belt := Inv.copy(player.belt)
	player.main = Inv.make(24)
	player.belt = Inv.make(6)
	player.sel = -1
	player.queue.clear()
	player.changed()
	player.give("wood", 60, true)
	player.give("metal_frag", 5, true)
	player.give("hide", 2, true)
	var keep_fires := world.fires.duplicate()
	world.fires.clear()
	if Crafting.blocker(player, "tanned_leather", 1, 0) == "":
		errs.append("кожа выделывается без огня")
	world.fires.append(player.position + Vector3(1.5, 0, 0))
	for rid in ["planks", "nails", "tanned_leather"]:
		if not Crafting.enqueue(player, rid, 1, 0):
			errs.append("не крафтится %s: %s" % [rid, Crafting.blocker(player, rid, 1, 0)])
	if Crafting.enqueue(player, "metal_sheet", 1, 0):
		errs.append("лист железа без верстака")
	for i in 200:
		_tick_crafting(0.1)
		if player.queue.is_empty():
			break
	if player.count("planks") != 2 or player.count("nails") != 10 or player.count("tanned_leather") != 1:
		errs.append("крафт деталей: доски %d, гвозди %d, кожа %d" % [player.count("planks"), player.count("nails"), player.count("tanned_leather")])
	world.fires = keep_fires
	# 4. ремонт: простые детали считаются по сырью, сложные — не нужны
	var ps := Inv.new_stack("pistol", 1)
	ps["dur"] = Items.max_dur("pistol") * 0.5
	var rc := Player.repair_cost(ps)
	_log("V32: ремонт пистолета наполовину: %s" % Building.cost_text(rc))
	if not rc.has("metal_frag") or rc.has("pipe") or rc.has("spring") or rc.has("metal_sheet"):
		errs.append("ремонт пистолета: %s" % str(rc))
	# 5. добыча: микросхемы в военных ящиках и сброшенных грузах
	var circ := 0
	for i in 300:
		circ += int(Items.roll_loot("military").get("circuit", 0))
	if circ < 20:
		errs.append("микросхем в 300 военных ящиках: %d" % circ)
	if int(Items.roll_loot("airdrop").get("circuit", 0)) < 1:
		errs.append("в сброшенном грузе нет микросхемы")
	var has_c := false
	for e in Items.SHOPS["weapons"]["stock"]:
		if String(e[0]) == "circuit":
			has_c = true
	if not has_c:
		errs.append("оружейник не продаёт микросхемы")
	# 6. окно крафта: у пикапа длинный список, у детали — переход к её рецепту
	hud.open_craft()
	hud.inv_ui.cat = "deploy"
	hud.inv_ui.select_recipe("car")
	await _frames(4)
	if hud.inv_ui.sel_recipe != "car":
		errs.append("не выбрался пикап")
	await _shot("32_craft_car")
	hud.inv_ui.jump_recipe("metal_sheet")
	await _frames(2)
	if hud.inv_ui.sel_recipe != "metal_sheet" or hud.inv_ui.cat != "parts":
		errs.append("переход к рецепту детали: %s / %s" % [hud.inv_ui.sel_recipe, hud.inv_ui.cat])
	hud.inv_ui.cat = "parts"
	hud.inv_ui.select_recipe("glue")
	await _frames(4)
	await _shot("32_craft_parts")
	hud.close_panel(true)
	player.main = keep_main
	player.belt = keep_belt
	player.queue.clear()
	player.changed()
	if shots_dir != "":
		await _gallery_shot("32_held", ["planks", "nails", "tanned_leather", "glue", "metal_sheet"], false)
		await _gallery_shot("32_held2", ["wire", "blade", "glass", "battery", "circuit"], false)
	if errs.is_empty():
		_log("V32 OK")
		return true
	for e in errs:
		_log("V32 ОШИБКА: " + str(e))
	return false

## 0.35: глубина пещер. Ошибки дописываются в errs; false — если что-то не так
func _test_v35(errs: Array) -> bool:
	var n0 := errs.size()
	# предметы и переплавка
	if String(Crafting.SMELT.get("metal_nugget", "")) != "metal_frag" or int(Crafting.SMELT_N.get("metal_nugget", 1)) < 10:
		errs.append("самородок не переплавляется в много металла")
	# рамы у входов
	var n_rooms := 0
	var n_niche := 0
	var deep_c := {}
	var deep_r := {}
	for c in world.caves:
		if not c.has("frame"):
			errs.append("%s: нет рамы у входа" % c["name"])
		else:
			var fr: Vector3 = c["frame"]
			var half: float = float(c["W"]) * 0.5 - 0.35
			var pq := Caves.to_world(c, float(c["xE"]) - 0.7, half)
			var hit := _ray(Vector3(pq.x, fr.y + 3.0, pq.y), Vector3(pq.x, fr.y - 6.0, pq.y), 1)
			if hit.is_empty() or float(hit["position"].y) < fr.y - 0.6:
				errs.append("%s: стойки рамы у входа нет (луч: %s, верх рамы %.1f)" % [c["name"], str(hit.get("position", "—")), fr.y])
		for rd in c.get("rooms", []):
			n_rooms += 1
			if String(rd["kind"]) == "deep":
				deep_c = c
				deep_r = rd
			else:
				n_niche += 1
			# пол, темнота, свод: изнутри комнаты и хода лучи наружу не уходят
			var rc := Vector3(float(rd["x"]), 0.0, float(rd["z"]))
			var rfl := Caves.floor_y(c, rc.x, rc.z)
			rc.y = rfl
			if absf(rfl - float(rd["fy"])) > 0.6:
				errs.append("%s: пол комнаты %.2f, а должен быть %.2f" % [c["name"], rfl, float(rd["fy"])])
			if Caves.cave_in(world, rc + Vector3(0, 1.0, 0)).is_empty() or Caves.darkness(world, rc + Vector3(0, 1.5, 0)) < 0.8:
				errs.append("%s: в комнате не темно или не «в пещере» (темнота %.2f)" % [c["name"], Caves.darkness(world, rc + Vector3(0, 1.5, 0))])
			var pd: Dictionary = rd["pd"]
			var sm := (float(pd["s0"]) + float(pd["s1"])) * 0.5
			var pm := Caves.to_world(pd, sm, 0.0)
			var pfl := Caves.pass_floor(pd, sm)
			var leaks := 0
			var first := ""
			for o in [rc + Vector3(0, 1.3, 0), Vector3(pm.x, pfl + 0.9, pm.y)]:
				for el in [10.0, 40.0, 70.0, 88.0]:
					for az in 12:
						var ang := TAU * float(az) / 12.0
						var dv := Vector3(cos(ang) * cos(deg_to_rad(el)), sin(deg_to_rad(el)), sin(ang) * cos(deg_to_rad(el)))
						var rh := _ray(o, o + dv * 90.0, 1)
						var bad := rh.is_empty()
						if not bad:
							var hp: Vector3 = rh["position"]
							bad = hp.y > world.h(hp.x, hp.z) - 0.25 and not Caves.in_hole(world, hp.x, hp.z)
						if bad:
							leaks += 1
							if first == "":
								first = "из %s по (%.2f, %.2f, %.2f) → %s" % [str(o), dv.x, dv.y, dv.z, str(rh.get("position", "небо"))]
			# пол хода и комнаты — под ногами (луч вниз упирается в пол)
			var dn := _ray(Vector3(pm.x, pfl + 1.0, pm.y), Vector3(pm.x, pfl - 2.0, pm.y), 1)
			var dn2 := _ray(rc + Vector3(0, 1.0, 0), rc - Vector3(0, 2.0, 0), 1)
			var up := _ray(Vector3(pm.x, pfl + 0.3, pm.y), Vector3(pm.x, pfl + 6.0, pm.y), 1)
			var clear := float(up["position"].y) - pfl if not up.is_empty() else 99.0
			_log("V35: %s — %s: ход %.1f м (пол %.1f → %.1f), в свету %.2f м, комната %.1f×%.1f, лучей наружу %d%s" % [c["name"], "второй зал" if String(rd["kind"]) == "deep" else "тупик",
				float(pd["s1"]) - float(pd["s0"]) + 1.0, float(pd["f0"]), float(pd["f1"]), clear, float(rd["a"]) * 2.0, float(rd["b"]) * 2.0, leaks, (" — " + first) if first != "" else ""])
			if leaks > 0:
				errs.append("%s: дыры в боковом ходе или комнате — %d лучей (%s)" % [c["name"], leaks, first])
			if dn.is_empty() or absf(float(dn["position"].y) - pfl) > 0.3 or dn2.is_empty() or absf(float(dn2["position"].y) - rfl) > 0.4:
				errs.append("%s: под ходом или комнатой нет пола (%s, %s)" % [c["name"], str(dn.get("position", "—")), str(dn2.get("position", "—"))])
			if String(rd["kind"]) == "deep":
				if clear > 1.75 or clear < 1.25:
					errs.append("лаз во второй зал: в свету %.2f м (нужно 1.25…1.75 — стоя не пройти, пригнувшись можно)" % clear)
			elif clear < 2.0:
				errs.append("%s: тупик слишком низкий: %.2f м" % [c["name"], clear])
	_log("V35: боковых ходов %d (тупиков %d), второй зал: %s" % [n_rooms, n_niche, "есть" if not deep_r.is_empty() else "нет"])
	if n_niche < 3:
		errs.append("тупиков с тайниками мало: %d" % n_niche)
	if deep_r.is_empty():
		errs.append("в большой пещере нет второго зала")
	# находки и содержимое
	var v35_cnt := {"fossil": 0, "metal_nugget": 0, "expedition": 0, "deep_cache": 0, "cave_brazier": 0, "altar": 0}
	for it in world.interactables:
		var k := String(it.get("kind", ""))
		if String(it["type"]) == "cave_brazier":
			v35_cnt["cave_brazier"] += 1
		elif v35_cnt.has(k):
			v35_cnt[k] += 1
	_log("V35: находки и тайники %s" % str(v35_cnt))
	if int(v35_cnt["fossil"]) < 4 or int(v35_cnt["metal_nugget"]) < 4 or int(v35_cnt["deep_cache"]) < 2 or int(v35_cnt["expedition"]) < 1 or int(v35_cnt["cave_brazier"]) != 3 or int(v35_cnt["altar"]) != 1:
		errs.append("мало находок и тайников: %s" % str(v35_cnt))
	# озеро светится
	for c in world.caves:
		var lk: Dictionary = c.get("lake", {})
		if not lk.is_empty():
			var glow := false
			for ch in (lk["node"] as Node3D).get_children():
				if ch is OmniLight3D:
					glow = true
			if not glow:
				errs.append("подземное озеро не светится")
	if deep_r.is_empty():
		return errs.size() == n0
	# пешком: стоя в лаз не пролезть, пригнувшись — да
	var pd2: Dictionary = deep_r["pd"]
	var st := Caves.to_world(pd2, float(pd2["sh"]) - 2.0, 0.0)
	var goal := Caves.to_world(deep_r, float(deep_r["a"]) * 0.35, 0.0)
	var s_stand: float = await _v35_walk(deep_c, pd2, st, goal, false, 6.0)
	var s_crouch: float = await _v35_walk(deep_c, pd2, st, goal, true, 16.0)
	for i in 30:
		player.tick(1.0 / 60.0, true)
	var in_room := Vector2(player.position.x - float(deep_r["x"]), player.position.z - float(deep_r["z"])).length() < float(deep_r["a"])
	_log("V35: лаз — стоя дошёл до %.1f м (лаз %.1f…%.1f), пригнувшись — до %.1f м, во втором зале %s, встал %s" % [s_stand, float(pd2["s0"]), float(pd2["s1"]), s_crouch, in_room, not player.crouching])
	if s_stand > (float(pd2["s0"]) + float(pd2["s1"])) * 0.5:
		errs.append("в лаз пролезть стоя: дошёл до %.1f м" % s_stand)
	if not in_room:
		errs.append("пригнувшись во второй зал не пролезть: застрял на %.1f м (%s)" % [s_crouch, str(player.position)])
	# алтарь: неверный порядок гасит жаровни, верный — открывает
	var pz: Dictionary = deep_c.get("puzzle", {})
	if pz.is_empty():
		errs.append("у алтаря нет загадки")
		return false
	var keep_w: String = player.weapon
	player.weapon = "torch"
	var order: Array = pz["order"]
	var braz: Array = pz["braz"]
	var by_sym := {}
	for b in braz:
		by_sym[int(b["sym"])] = b
	if not Caves.brazier_prompt(self, by_sym[int(order[0])]).begins_with("[E]"):
		errs.append("у жаровни нет подсказки «зажечь»")
	Caves.use_brazier(self, by_sym[int(order[1])])
	var lit_wrong := 0
	for b in braz:
		if bool(b["lit"]):
			lit_wrong += 1
	var alt: Dictionary = pz["alt"]
	var sealed_after_wrong := bool(alt["sealed"])
	for k2 in 3:
		Caves.use_brazier(self, by_sym[int(order[k2])])
	player.weapon = keep_w
	var idol := Inv.count(alt["items"], "ancient_idol")
	_log("V35: алтарь — порядок %s; после ошибки горит %d, запечатан %s; после верного — запечатан %s, идолов внутри %d" % [str(order), lit_wrong, sealed_after_wrong, bool(alt["sealed"]), idol])
	if lit_wrong != 0 or not sealed_after_wrong:
		errs.append("ошибка в порядке жаровен не сбросила загадку")
	if bool(alt["sealed"]) or idol < 1:
		errs.append("алтарь не открылся верным порядком (идолов %d)" % idol)
	return errs.size() == n0

## Пройти от st к goal (стоя или пригнувшись); вернуть, докуда дошёл вдоль хода pd
func _v35_walk(c: Dictionary, pd: Dictionary, st: Vector2, goal: Vector2, crouch: bool, secs: float) -> float:
	player.position = Vector3(st.x, Caves.floor_y(c, st.x, st.y) + 0.1, st.y)
	player.velocity = Vector3.ZERO
	player.crouching = false
	player.force_crouch = crouch
	await get_tree().physics_frame
	Input.action_press("move_forward")
	var tt := 0.0
	while tt < secs and Vector2(player.position.x - goal.x, player.position.z - goal.y).length() > 0.9:
		var dd := Vector2(goal.x - player.position.x, goal.y - player.position.z)
		player.yaw = atan2(-dd.x, -dd.y)
		player.rotation.y = player.yaw
		player.tick(1.0 / 60.0, true)
		tt += 1.0 / 60.0
	Input.action_release("move_forward")
	player.force_crouch = false
	return Caves.to_local(pd, player.position.x, player.position.z).x

## 0.35: снимки — рама у входа, тупик, лаз, второй зал с алтарём
func _shots_v35() -> void:
	var cv35 := {}
	var rd35 := {}
	var nc35 := {}
	var nr35 := {}
	for c in world.caves:
		for rd in c.get("rooms", []):
			if String(rd["kind"]) == "deep":
				cv35 = c
				rd35 = rd
			elif nr35.is_empty():
				nc35 = c
				nr35 = rd
	var c0: Dictionary = world.caves[0]
	var fe := Caves.to_world(c0, float(c0["xE"]) + 10.0, 3.5)
	player.position = Vector3(fe.x, world.h(fe.x, fe.y) + 0.1, fe.y)
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	var fr0: Vector3 = c0["frame"]
	_look_at(fr0 - Vector3(0, 1.4, 0))
	for i in 10:
		_cave_tick(0.1)
	sky.update(hour)
	await _frames(6)
	await _shot("35_entrance", 800)
	player.set_weapon("torch")
	if not nr35.is_empty():
		var npd: Dictionary = nr35["pd"]
		var ns := Caves.to_world(npd, float(npd["sh"]) - 1.5, 0.0)
		player.position = Vector3(ns.x, Caves.floor_y(nc35, ns.x, ns.y) + 0.1, ns.y)
		player.velocity = Vector3.ZERO
		await get_tree().physics_frame
		_look_at(Vector3(float(nr35["x"]), float(nr35["fy"]) + 0.8, float(nr35["z"])))
		for i in 20:
			_cave_tick(0.1)
		sky.update(hour)
		await _frames(6)
		await _shot("35_niche", 800)
	if not rd35.is_empty():
		var dpd: Dictionary = rd35["pd"]
		var cs := Caves.to_world(dpd, float(dpd["s0"]) + 0.3, 0.0)
		player.position = Vector3(cs.x, Caves.pass_floor(dpd, float(dpd["s0"]) + 0.3) + 0.1, cs.y)
		player.velocity = Vector3.ZERO
		await get_tree().physics_frame
		_look_at(Vector3(float(rd35["x"]), float(rd35["fy"]) + 0.6, float(rd35["z"])))
		for i in 20:
			_cave_tick(0.1)
		sky.update(hour)
		await _frames(6)
		await _shot("35_crawl", 800)
		var ins := Caves.to_world(rd35, float(rd35["a"]) * 0.55, 0.0)
		player.position = Vector3(ins.x, Caves.floor_y(cv35, ins.x, ins.y) + 0.1, ins.y)
		player.velocity = Vector3.ZERO
		await get_tree().physics_frame
		var alw := Caves.to_world(rd35, -float(rd35["a"]) * 0.6, 0.0)
		_look_at(Vector3(alw.x, float(rd35["fy"]) + 1.0, alw.y))
		for i in 20:
			_cave_tick(0.1)
		sky.update(hour)
		await _frames(6)
		await _shot("35_deep", 800)
		var pool: Dictionary = rd35.get("pool", {})
		if not pool.is_empty():
			_look_at(Vector3(float(pool["x"]), float(pool["y"]), float(pool["z"])))
			player.set_weapon("fists")
			for i in 10:
				_cave_tick(0.1)
			await _frames(4)
			await _shot("35_pool", 640)
	await _gallery_shot("35_held", ["fossil", "metal_nugget", "ancient_idol"], false)

func _test_v330() -> bool:
	var errs: Array = []
	_log("V33: пещеры")
	hud.close_panel(true)
	if player.riding():
		player.dismount(false)
	if player.seated():
		player.stand_up()
	player.stop_gesture()
	var keep_pos := player.position
	var keep_hour := hour
	var keep_weapon: String = player.weapon
	player.hp = 100.0
	# 1. предметы, иконки, рецепты, добыча
	for id in ["crystal", "glow_mushroom", "cave_fish", "lens", "crystal_lamp", "fossil", "metal_nugget", "ancient_idol"]:
		if not Items.ITEMS.has(id):
			errs.append("нет предмета %s" % id)
		elif not Icons.has(id):
			errs.append("нет иконки %s" % id)
	for mi in ["map_cave", "map_grotto"]:
		if not Icons.has(mi):
			errs.append("нет значка карты %s" % mi)
	for rid in ["glass_crystal", "lens", "crystal_lamp"]:
		if not Crafting.RECIPES.has(rid):
			errs.append("нет рецепта %s" % rid)
	if not Items.COMPONENTS.has("lens"):
		errs.append("линза не в списке деталей")
	if not Deploy.NAMES.has("crystal_lamp"):
		errs.append("хрустальный светильник не ставится")
	for lk in ["cave", "cave_chest", "fish_cave", "expedition", "deep_cache", "altar"]:
		if Items.roll_loot(lk).is_empty():
			errs.append("пустая добыча %s" % lk)
	var fishes := 0
	for i in 40:
		if Items.roll_loot("fish_cave").has("cave_fish"):
			fishes += 1
	if fishes < 15:
		errs.append("слепая рыба ловится редко: %d из 40" % fishes)
	# 2. мир: 2 большие пещеры и гроты, содержимое
	var n_cave := 0
	var n_grotto := 0
	for c in world.caves:
		if String(c["type"]) == "cave":
			n_cave += 1
		else:
			n_grotto += 1
	_log("V33: больших пещер %d, гротов %d" % [n_cave, n_grotto])
	if n_cave < 2 or n_grotto < 3:
		errs.append("пещер мало: больших %d, гротов %d" % [n_cave, n_grotto])
	var ores := {}
	for e in world.harvest_all:
		if bool(e.get("cave", false)):
			ores[String(e["ore"])] = int(ores.get(String(e["ore"]), 0)) + 1
	var cnt := {"glow_mushroom": 0, "cave_note": 0, "crate": 0}
	for it in world.interactables:
		if not bool(it.get("cave", false)) and String(it.get("type", "")) != "cave_note" and not String(it.get("kind", "")).begins_with("cave"):
			continue
		if String(it.get("kind", "")) == "glow_mushroom":
			cnt["glow_mushroom"] += 1
		elif String(it.get("type", "")) == "cave_note":
			cnt["cave_note"] += 1
		elif String(it.get("type", "")) == "container":
			cnt["crate"] += 1
	_log("V33: жилы %s, содержимое %s" % [str(ores), str(cnt)])
	if int(ores.get("crystal", 0)) < 4 or int(ores.get("metal", 0)) < 3:
		errs.append("мало жил в пещерах: %s" % str(ores))
	if int(cnt["glow_mushroom"]) < 10 or int(cnt["cave_note"]) < 2 or int(cnt["crate"]) < 3:
		errs.append("мало содержимого пещер: %s" % str(cnt))
	var lake_cave := {}
	for c in world.caves:
		if not (c.get("lake", {}) as Dictionary).is_empty():
			lake_cave = c
	if lake_cave.is_empty():
		errs.append("нет подземного озера")
	if n_cave == 0:
		for e in errs:
			_log("V33 ОШИБКА: " + str(e))
		return false
	var cv: Dictionary = {}
	for c in world.caves:
		if String(c["type"]) == "cave":
			cv = c
			break
	# 3а. 0.34: пещеры под землёй — дыра спуска в рельефе, свод и штольня ниже поверхности, от входа можно дойти до зала
	for c in world.caves:
		var hc: float = world.h(float(c["x"]), float(c["z"]))
		if float(c["top"]) > hc - 1.0:
			errs.append("%s: свод %.1f не под землёй (поверхность %.1f)" % [c["name"], float(c["top"]), hc])
		for cell in c["cells"]:
			if not world.terrain.holes.has(cell):
				errs.append("%s: в рельефе нет дыры спуска" % c["name"])
				break
	var v34_mx: float = (float(cv["xT"]) + float(cv["xE"])) * 0.5
	var v34_tm := Caves.to_world(cv, v34_mx, 0.0)
	var v34_tf := Caves.corr_floor(cv, v34_mx)
	var v34_hs: float = world.h(v34_tm.x, v34_tm.y)
	var v34_hit := _ray(Vector3(v34_tm.x, v34_hs + 5.0, v34_tm.y), Vector3(v34_tm.x, v34_tf - 3.0, v34_tm.y), 1)
	var v34_cc := Vector3(float(cv["x"]), float(cv["fy"]) + 1.0, float(cv["z"]))
	var v34_up := _ray(v34_cc, v34_cc + Vector3(0, 80, 0), 1)
	_log("V34: %s — пол зала %.1f, свод %.1f, земля над залом %.1f; спуск %d кл., штольня %.1f м; луч в спуск: %s (пол %.1f, рельеф %.1f), луч к своду: %s" % [cv["name"], float(cv["fy"]), float(cv["top"]),
		world.h(v34_cc.x, v34_cc.z), int(cv["L"]), float(cv["Lt"]), str(v34_hit.get("position", "—")), v34_tf, v34_hs, str(v34_up.get("position", "—"))])
	if v34_hit.is_empty() or absf(float(v34_hit["position"].y) - v34_tf) > 0.35:
		errs.append("луч сверху не дошёл до пола спуска: %s" % str(v34_hit.get("position", "—")))
	if v34_up.is_empty() or float(v34_up["position"].y) > world.h(v34_cc.x, v34_cc.z) - 0.5:
		errs.append("свод зала не под землёй: %s" % str(v34_up.get("position", "—")))
	# пешком: от входа вниз по спуску, через штольню в зал
	var v34_path: Array = [float(cv["xE"]) + 2.5, float(cv["xE"]) - 1.0, float(cv["xT"]) + 1.0, (float(cv["a"]) + float(cv["xT"])) * 0.5, float(cv["a"]) - 1.5, float(cv["a"]) - 3.0]
	var v34_p0 := Caves.to_world(cv, float(v34_path[0]), 0.0)
	player.set_weapon("fists")
	player.position = Vector3(v34_p0.x, world.h(v34_p0.x, v34_p0.y) + 0.1, v34_p0.y)
	player.velocity = Vector3.ZERO
	player.crouching = false
	player.climbing = false
	player.pitch = 0.0
	await get_tree().physics_frame
	var v34_ymin := INF
	var v34_ok := true
	var v34_time := 0.0
	Input.action_press("move_forward")
	for wi in range(1, v34_path.size()):
		var v34_tg := Caves.to_world(cv, float(v34_path[wi]), 0.0)
		var v34_t := 0.0
		while Vector2(player.position.x - v34_tg.x, player.position.z - v34_tg.y).length() > 0.9 and v34_t < 14.0:
			var v34_d := Vector2(v34_tg.x - player.position.x, v34_tg.y - player.position.z)
			player.yaw = atan2(-v34_d.x, -v34_d.y)
			player.rotation.y = player.yaw
			player.tick(1.0 / 60.0, true)
			v34_t += 1.0 / 60.0
			v34_ymin = minf(v34_ymin, player.position.y)
		v34_time += v34_t
		if v34_t >= 14.0:
			v34_ok = false
			errs.append("%s: игрок не дошёл до точки %d пути в пещеру, застрял у %s (пол %.1f)" % [cv["name"], wi, str(player.position), Caves.floor_y(cv, player.position.x, player.position.z)])
			break
	Input.action_release("move_forward")
	for i in 5:
		player.tick(1.0 / 60.0, true)
	var v34_in := not Caves.cave_in(world, player.position + Vector3(0, 1.0, 0)).is_empty()
	_log("V34: пешком от входа в зал за %.1f с — дошёл %s, в зале %s, ниже всего %.1f (пол зала %.1f), темнота %.2f" % [v34_time, v34_ok, v34_in, v34_ymin, float(cv["fy"]), Caves.darkness(world, player.position + Vector3(0, 1.6, 0))])
	if v34_ok and (not v34_in or v34_ymin < float(cv["fy"]) - 1.0):
		errs.append("путь в зал: в зале %s, провал до %.1f" % [v34_in, v34_ymin])
	# 3б. 0.34.1: штольня длинная; пол зала и спуска виден сверху (нормали вверх); в своде и стенах нет дыр
	for c in world.caves:
		var v341_min: float = Caves.TUN_MIN[0 if String(c["type"]) == "cave" else 1]
		if float(c["Lt"]) < v341_min - 0.1:
			errs.append("%s: штольня %.1f м — короче %.0f" % [c["name"], float(c["Lt"]), v341_min])
		var v341_node: Node3D = c["node"]
		var v341_floors := 0
		for v341_ch in v341_node.get_children():
			if not (v341_ch is MeshInstance3D) or (v341_ch as MeshInstance3D).material_override != Caves._mat("floor"):
				continue
			v341_floors += 1
			var v341_arr: Array = (v341_ch as MeshInstance3D).mesh.surface_get_arrays(0)
			var v341_nrm: PackedVector3Array = v341_arr[Mesh.ARRAY_NORMAL]
			var v341_up := 0
			for v341_nn in v341_nrm:
				if v341_nn.y > 0.3:
					v341_up += 1
			if v341_up < int(v341_nrm.size() * 0.9):
				errs.append("%s: пол смотрит вниз (вверх %d из %d нормалей) — сверху его не видно" % [c["name"], v341_up, v341_nrm.size()])
		if v341_floors < 2:
			errs.append("%s: нет мешей пола (%d)" % [c["name"], v341_floors])
		var v341_a: float = c["a"]
		var v341_b: float = c["b"]
		var v341_xT: float = c["xT"]
		var v341_pts: Array = []
		for v341_q in [Vector2(0, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5), Vector2(0.45, 0.3), Vector2(-0.3, -0.4)]:
			var v341_w := Caves.to_world(c, v341_q.x * v341_a, v341_q.y * v341_b)
			v341_pts.append([Vector3(v341_w.x, Caves.floor_y(c, v341_w.x, v341_w.y) + 1.4, v341_w.y), 15.0])
		for v341_f in [0.15, 0.4, 0.65, 0.85]:
			var v341_px := lerpf(v341_a + 0.5, v341_xT, v341_f)
			var v341_tw := Caves.to_world(c, v341_px, 0.0)
			v341_pts.append([Vector3(v341_tw.x, Caves.corr_floor(c, v341_px) + 1.2, v341_tw.y), 60.0])
		var v341_leaks := 0
		var v341_first := ""
		for v341_pp in v341_pts:
			var v341_o: Vector3 = v341_pp[0]
			for v341_el in [v341_pp[1], 45.0, 70.0, 88.0]:
				for v341_az in 12:
					var v341_ang := TAU * float(v341_az) / 12.0
					var v341_d := Vector3(cos(v341_ang) * cos(deg_to_rad(v341_el)), sin(deg_to_rad(v341_el)), sin(v341_ang) * cos(deg_to_rad(v341_el)))
					# из штольни к выходу (в открытый спуск) — небо видно честно
					if float(v341_pp[1]) > 30.0 and v341_el < 80.0 and v341_d.x * cos(float(c["rot"])) + v341_d.z * sin(float(c["rot"])) > 0.15:
						continue
					var v341_hit := _ray(v341_o, v341_o + v341_d * 90.0, 1)
					var v341_bad := v341_hit.is_empty()
					if not v341_bad:
						var v341_hp: Vector3 = v341_hit["position"]
						v341_bad = v341_hp.y > world.h(v341_hp.x, v341_hp.z) - 0.25 and not Caves.in_hole(world, v341_hp.x, v341_hp.z)
					if v341_bad:
						v341_leaks += 1
						if v341_first == "":
							v341_first = "из %s по (%.2f, %.2f, %.2f) → %s" % [str(v341_o), v341_d.x, v341_d.y, v341_d.z, str(v341_hit.get("position", "небо"))]
		_log("V341: %s — штольня %.1f м (пол %.1f → %.1f), спуск %d кл., лучей наружу %d%s" % [c["name"], float(c["Lt"]), float(c["fy"]), Caves.corr_floor(c, v341_xT), int(c["L"]), v341_leaks, (" — " + v341_first) if v341_first != "" else ""])
		if v341_leaks > 0:
			errs.append("%s: в своде или стенах дыры — %d лучей ушли наружу (%s)" % [c["name"], v341_leaks, v341_first])
	# 3в. 0.35: рама у входа, боковые ходы с тупиками, второй зал за лазом, алтарь, находки
	var v35_ok: bool = await _test_v35(errs)
	if not v35_ok:
		_log("V35: есть ошибки (см. выше)")
	# 3. темнота: снаружи светло, в глубине темно, под сводом нет дождя
	var deep: Vector3 = cv["lair"]
	var mouth: Vector3 = cv["mouth"]
	var dk_in := Caves.darkness(world, deep + Vector3(0, 1.6, 0))
	var dk_out := Caves.darkness(world, mouth + Vector3(0, 1.6, 0))
	_log("V33: %s — темнота в глубине %.2f, у входа %.2f" % [cv["name"], dk_in, dk_out])
	if dk_in < 0.6 or dk_out > 0.05:
		errs.append("темнота: в глубине %.2f, снаружи %.2f" % [dk_in, dk_out])
	if Caves.cave_in(world, deep + Vector3(0, 1.0, 0)).is_empty():
		errs.append("логово пещерника не под сводом")
	hour = 12.0
	if Inv.count(player.belt, "torch") + Inv.count(player.main, "torch") == 0:
		player.give("torch", 1, true)
	player.set_weapon("fists")
	player.position = deep + Vector3(1.0, 0.2, 0.0)
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	for i in 30:
		_cave_tick(0.1)
	sky.update(hour)
	_log("V33: в пещере днём — sky.cave %.2f, крыша %.0f, окружение %.3f" % [sky.cave, cave_roof, sky.env.ambient_light_energy])
	if sky.cave < 0.6 or cave_roof < 0.5:
		errs.append("в пещере светло: sky.cave %.2f, крыша %.0f" % [sky.cave, cave_roof])
	# 4. свет: без огня его нет, факел и хрустальный светильник — есть
	if Caves.light_near(self, player.position) != Vector3.INF:
		errs.append("в пустой пещере нашёлся свет")
	player.set_weapon("torch")
	if player.weapon != "torch":
		errs.append("факел не взять в руку: %s" % player.weapon)
	elif Caves.light_near(self, player.position) == Vector3.INF:
		errs.append("факел в руке не считается светом")
	player.set_weapon("fists")
	var lamp := spawn_deploy_local("crystal_lamp", player.position + Vector3(2.0, 0, 0), 0.0)
	if lamp.is_empty() or Caves.light_near(self, player.position) == Vector3.INF:
		errs.append("хрустальный светильник не светит")
	elif lamp["node"].find_child("Light", true, false) == null:
		errs.append("у хрустального светильника нет лампы")
	if not lamp.is_empty():
		pickup_deploy(lamp)
		await _frames(2)
		if deploys.has(lamp):
			errs.append("хрустальный светильник не забирается")
		_log("V33: светильник поставлен и забран")
	# 5. пещерник: в темноте нападает, от света отступает
	for a in actors:
		if a is Animal and a.species == "lurker":
			a.alive = false
	var lk := spawn_animal("lurker", deep)
	player.position = deep + Vector3(5.0, 0.2, 0.0)
	var pc := Caves.ground_y(world, player.position)
	player.position.y = pc + 0.05
	player.velocity = Vector3.ZERO
	player.crouching = false
	await get_tree().physics_frame
	await _sim(2.5)
	var hunted: bool = lk.target == player
	_log("V33: пещерник в темноте — цель игрок %s, до игрока %.1f м" % [hunted, lk.position.distance_to(player.position)])
	if not hunted:
		errs.append("пещерник не нападает в темноте")
	player.hp = 100.0
	player.set_weapon("torch")
	await _sim(1.5)
	_log("V33: с факелом — бежит %.1f с, цель игрок %s" % [lk.flee_t, lk.target == player])
	if lk.flee_t <= 0.0 and lk.target == player and lk.position.distance_to(player.position) < 3.0:
		errs.append("пещерник не боится факела")
	if Caves.cave_at(world, lk.position).is_empty():
		errs.append("пещерник ушёл из пещеры")
	lk.alive = false
	lk.visible = false
	player.set_weapon("fists")
	player.hp = 100.0
	if not player.alive:
		player.alive = true
	# 6. удочка: в подземном озере ловится слепая рыба
	if not lake_cave.is_empty():
		var lake: Dictionary = lake_cave["lake"]
		var lc := Vector3(float(lake["x"]), float(lake["y"]), float(lake["z"]))
		var best := Vector3.INF
		for k in 24:
			var ang := k * TAU / 24.0
			var q := lc + Vector3(cos(ang), 0, sin(ang)) * (float(lake["r"]) + 1.2)
			var qh: float = Caves.floor_y(lake_cave, q.x, q.z)
			if qh > lc.y and not Caves.cave_in(world, Vector3(q.x, qh + 1.0, q.z)).is_empty():
				best = Vector3(q.x, qh, q.z)
				break
		if best == Vector3.INF:
			errs.append("к озеру не подойти")
		else:
			player.position = best + Vector3(0, 0.05, 0)
			player.velocity = Vector3.ZERO
			await get_tree().physics_frame
			_look_at(lc)
			var ap: Vector3 = player.fishing.aim_point()
			_log("V33: заброс в озеро — точка %s, вода %.2f" % [str(ap), lc.y])
			if ap == Vector3.INF or absf(ap.y - lc.y) > 0.05:
				errs.append("в подземное озеро не забросить: %s" % str(ap))
	# 7. снимки
	if shots_dir != "":
		player.vm.visible = true
		hud.console.run("weather clear")
		hud.console.close()
		var inner: Vector3 = cv["inner"]
		player.position = inner + Vector3(0, 0.1, 0)
		player.velocity = Vector3.ZERO
		player.set_weapon("torch")
		_look_at(deep + Vector3(0, 1.2, 0))
		await get_tree().physics_frame
		for i in 30:
			_cave_tick(0.1)
		sky.update(hour)
		hud.update_hud(0.016)
		await _frames(6)
		await _shot("33_cave", 800)
		player.set_weapon("fists")
		for i in 30:
			_cave_tick(0.1)
		sky.update(hour)
		await _frames(4)
		await _shot("33_cave_dark", 640)
		if not lake_cave.is_empty():
			var lake2: Dictionary = lake_cave["lake"]
			var lc2 := Vector3(float(lake2["x"]), float(lake2["y"]), float(lake2["z"]))
			player.set_weapon("torch")
			_look_at(lc2)
			for i in 20:
				_cave_tick(0.1)
			await _frames(6)
			await _shot("33_lake", 800)
		# 0.34: штольня — от входа к залу, с факелом
		var v34_tun: Vector3 = cv["tunnel"]
		player.position = v34_tun + Vector3(0, 0.1, 0)
		player.velocity = Vector3.ZERO
		player.set_weapon("torch")
		_look_at(inner + Vector3(0, 1.4, 0))
		await get_tree().physics_frame
		for i in 20:
			_cave_tick(0.1)
		sky.update(hour)
		await _frames(6)
		await _shot("34_tunnel", 800)
		# и обратно — к свету входа
		var v34_out := Caves.to_world(cv, float(cv["xE"]), 0.0)
		_look_at(Vector3(v34_out.x, world.h(v34_out.x, v34_out.y) + 1.0, v34_out.y))
		for i in 10:
			_cave_tick(0.1)
		await _frames(4)
		await _shot("34_tunnel_out", 640)
		player.position = mouth + Vector3(0, 0.1, 0) + (mouth - inner).normalized() * 6.0
		player.position.y = world.h(player.position.x, player.position.z) + 0.1
		var v34_te := Caves.to_world(cv, float(cv["xT"]), 0.0)
		_look_at(Vector3(v34_te.x, Caves.corr_floor(cv, float(cv["xT"])) + 2.0, v34_te.y))
		await get_tree().physics_frame
		for i in 30:
			_cave_tick(0.1)
		sky.update(hour)
		await _frames(6)
		await _shot("33_mouth", 800)
		await _gallery_shot("33_held", ["crystal", "glow_mushroom", "cave_fish", "lens", "crystal_lamp"], false)
		await _shots_v35()
	# вернуть всё как было
	player.set_weapon(keep_weapon if keep_weapon != "" else "fists")
	player.hp = 100.0
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	for i in 30:
		_cave_tick(0.1)
	hour = keep_hour
	sky.update(hour)
	if errs.is_empty():
		_log("V33 OK")
		return true
	for e in errs:
		_log("V33 ОШИБКА: " + str(e))
	return false

func _test_v310() -> bool:
	var errs: Array = []
	_log("V31: подводный мир")
	hud.close_panel(true)
	if player.riding():
		player.dismount(false)
	if player.seated():
		player.stand_up()
	player.stop_gesture()
	var keep_pos := player.position
	var keep_hour := hour
	var keep_sharks := sharks_off
	var keep_wear := Inv.copy(player.wear)
	sharks_off = true
	player.hp = 100.0
	player.stamina = 100.0
	# 1. предметы, иконки, рецепты, слот ступней, удобрения, добыча
	for id in ["pearl", "coral", "seaweed", "diving_mask", "flippers", "pearl_necklace"]:
		if not Items.ITEMS.has(id):
			errs.append("нет предмета %s" % id)
		elif not Icons.has(id):
			errs.append("нет иконки %s" % id)
	if not Icons.has("ui_air"):
		errs.append("нет иконки воздуха")
	for rid in ["diving_mask", "flippers", "pearl_necklace", "rope_seaweed"]:
		if not Crafting.RECIPES.has(rid):
			errs.append("нет рецепта %s" % rid)
	if String(Items.ITEMS["flippers"].get("wear", "")) != "feet" or not Inv.WEAR_SLOTS.has("feet"):
		errs.append("ласты надеваются не на ступни")
	if Inv.wear_copy([null, null, null]).size() != Inv.WEAR_SLOTS.size() or player.wear.size() != Inv.WEAR_SLOTS.size():
		errs.append("слоты одежды: старое сохранение не дополняется до %d" % Inv.WEAR_SLOTS.size())
	if not Farm.FERT.has("seaweed") or not Farm.FERT.has("coral"):
		errs.append("водоросли и коралл — не удобрение")
	if Items.roll_loot("sunken").size() < 2:
		errs.append("бедная добыча затонувшего сундука: %s" % str(Items.roll_loot("sunken")))
	# 2. мир: корабли у берега, сундуки под водой, дары моря на дне, стайки рыб
	var counts := {"seaweed": 0, "coral": 0, "pearl_clam": 0}
	var clam := {}
	for it in world.interactables:
		var kd := String(it.get("kind", ""))
		if String(it.get("type", "")) == "collect" and counts.has(kd):
			counts[kd] = int(counts[kd]) + 1
			if (it["pos"] as Vector3).y > Player.WATER_Y - 0.3:
				errs.append("%s не под водой: %.1f" % [kd, (it["pos"] as Vector3).y])
			if clam.is_empty() and kd == "pearl_clam":
				clam = it
	_log("V31: кораблей %d, водорослей %d, кораллов %d, жемчужниц %d, стаек рыб %d" % [world.sunken.size(), counts["seaweed"], counts["coral"], counts["pearl_clam"], world.fish_schools.size()])
	if world.sunken.size() < 3:
		errs.append("затонувших кораблей мало: %d" % world.sunken.size())
	if int(counts["seaweed"]) < 15 or int(counts["coral"]) < 10 or int(counts["pearl_clam"]) < 3:
		errs.append("даров моря мало: %s" % str(counts))
	if world.fish_schools.size() < 4:
		errs.append("стаек рыб мало: %d" % world.fish_schools.size())
	# 0.34: живое дно — мелочь вдоль всех мелководий, леса ламинарии, больше рифов и рыб
	_log("V34: живое дно — %d штук в %d кусках, лесов ламинарии %d, стаек рыб %d" % [world.sea_life, world.sea_life_chunks, world.kelp_forests.size(), world.fish_schools.size()])
	if world.sea_life < 3000 or world.kelp_forests.size() < 20 or world.fish_schools.size() < 25:
		errs.append("дно пустое: мелочи %d, лесов %d, стаек %d" % [world.sea_life, world.kelp_forests.size(), world.fish_schools.size()])
	var chests := 0
	for m in world.sunken:
		var mc := Vector3(float(m["x"]), float(m["baseY"]), float(m["z"]))
		if mc.y > Player.WATER_Y - 2.0:
			errs.append("%s слишком мелко: дно %.1f" % [m["name"], mc.y])
		var sd := Sea.shore_dist(world, mc.x, mc.z, 40.0)
		if sd > Sea.SHORE_MAX + 0.1:
			errs.append("%s далеко от берега: %.0f м" % [m["name"], sd])
		for it in world.interactables:
			if String(it.get("type", "")) == "container" and String(it.get("kind", "")) == "sunken" and (it["pos"] as Vector3).distance_to(mc) < 12.0:
				chests += 1
				if (it["pos"] as Vector3).y > Player.WATER_Y - 0.5:
					errs.append("сундук %s не под водой" % m["name"])
		_log("  %s: дно %.1f, до берега %.0f м" % [m["name"], mc.y, sd])
	if chests < world.sunken.size():
		errs.append("сундуков на затонувших кораблях %d из %d" % [chests, world.sunken.size()])
	# 3. жемчужница даёт жемчуг (и потом вырастает снова)
	if not clam.is_empty():
		var got := take_obj(clam)
		if int(got.get("pearl", 0)) != 1:
			errs.append("жемчужница дала %s" % str(got))
		clam["timer"] = 0.0
		world.set_plant(clam, true)
	if world.sunken.is_empty():
		sharks_off = keep_sharks
		for e in errs:
			_log("V31 ОШИБКА: " + str(e))
		return false
	# 4. ныряние: место у первого корабля, где глубоко и свободно
	var m0: Dictionary = world.sunken[0]
	var c0 := Vector3(float(m0["x"]), 0.0, float(m0["z"]))
	var dp := Vector3.INF
	var best := 0.0
	for k in 16:
		var a := k * TAU / 16.0
		var q := c0 + Vector3(cos(a), 0, sin(a)) * 11.0
		var qd := Player.WATER_Y - world.h(q.x, q.z)
		if qd > best:
			best = qd
			dp = q
	_log("V31: место для ныряния — глубина %.1f м" % best)
	player.wear = Inv.make_wear()
	player.position = Vector3(dp.x, Player.WATER_Y, dp.z)
	player.velocity = Vector3.ZERO
	player.air = 100.0
	player.pitch = 0.0
	player.yaw = 0.0
	await get_tree().physics_frame
	# шаг — как у физики: move_and_slide двигает на её шаг, а не на переданный в tick
	var st := get_physics_process_delta_time()
	var run := func(sec: float) -> void:
		var steps := int(sec / st)
		for i in steps:
			player.tick(st, true)
			if i % 8 == 7:
				await get_tree().physics_frame
	Input.action_press("crouch")
	await run.call(4.0)
	_log("V31: нырнули до %.1f (дно %.1f), голова под водой %s, воздух %.0f" % [player.position.y, world.h(dp.x, dp.z), player.head_under, player.air])
	if player.position.y > Player.WATER_Y - 1.0 or not player.head_under:
		errs.append("не нырнули: высота %.1f, голова под водой %s" % [player.position.y, player.head_under])
	var a0: float = player.air
	await run.call(3.0)
	var used_plain: float = a0 - player.air
	player.wear[0] = Inv.new_stack("diving_mask", 1)
	a0 = player.air
	await run.call(3.0)
	var used_mask: float = a0 - player.air
	_log("V31: воздуха за 3 с без маски %.1f, в маске %.1f" % [used_plain, used_mask])
	if used_plain < 6.0 or used_mask > used_plain * 0.7:
		errs.append("расход воздуха: без маски %.1f, в маске %.1f" % [used_plain, used_mask])
	# 5. воздух кончился — тонем
	player.air = 0.0
	var hp0: float = player.hp
	await run.call(1.0)
	Input.action_release("crouch")
	_log("V31: без воздуха за 1 с урон %.1f" % (hp0 - player.hp))
	if hp0 - player.hp < 5.0 or not player.alive:
		errs.append("без воздуха: урон %.1f, жив %s" % [hp0 - player.hp, player.alive])
	player.hp = 100.0
	# 6. всплываем (Пробел) — воздух восстанавливается
	Input.action_press("jump")
	await run.call(5.0)
	Input.action_release("jump")
	await run.call(2.5)
	_log("V31: всплыли до %.2f, голова под водой %s, воздух %.0f" % [player.position.y, player.head_under, player.air])
	if player.head_under or player.position.y < Player.WATER_Y - 0.4 or player.air < 80.0:
		errs.append("не всплыли: высота %.2f, воздух %.0f" % [player.position.y, player.air])
	# 7. ласты: по поверхности быстрее
	# вдоль берега (поперёк направления от корабля): до берега примерно столько же, течение не мешает
	var far_dir := (dp - c0).normalized().cross(Vector3.UP).normalized()
	var dist := func() -> float:
		player.position = Vector3(dp.x, Player.WATER_Y, dp.z)
		player.velocity = Vector3.ZERO
		player.yaw = atan2(-far_dir.x, -far_dir.z)
		await get_tree().physics_frame
		var p0 := player.position
		Input.action_press("move_forward")
		await run.call(2.0)
		Input.action_release("move_forward")
		return Vector2(player.position.x - p0.x, player.position.z - p0.z).length()
	player.wear = Inv.make_wear()
	var d_plain: float = await dist.call()
	player.wear[3] = Inv.new_stack("flippers", 1)
	var d_flip: float = await dist.call()
	_log("V31: за 2 с проплыли без ласт %.1f м, в ластах %.1f м" % [d_plain, d_flip])
	if d_flip < d_plain * 1.25:
		errs.append("ласты не ускоряют: %.1f против %.1f м" % [d_flip, d_plain])
	# 8. вид из-под воды: туман толщи, оттенок экрана
	player.wear[0] = Inv.new_stack("diving_mask", 1)
	player.position = Vector3(dp.x, world.h(dp.x, dp.z) + 0.2, dp.z)
	player.velocity = Vector3.ZERO
	_look_at(c0 + Vector3(0, float(m0["baseY"]) + 1.0, 0))
	player.camera.position.y = Player.EYE
	await get_tree().physics_frame
	_under_tick(0.5)
	sky.update(hour)
	if sky.under < 0.5 or sky.env.fog_density < 0.5 or not hud.under_fx.visible:
		errs.append("под водой нет тумана: under %.1f, плотность %.2f" % [sky.under, sky.env.fog_density])
	# 9. снимки
	if shots_dir != "":
		hour = 12.0
		hud.console.run("weather clear")
		hud.console.close()
		player.vm.visible = false
		player.air = 64.0
		player.head_under = true
		Sea.tick(world, 3.0)
		_under_tick(0.5)
		sky.update(hour)
		hud.update_hud(0.016)
		await _frames(6)
		await _shot("31_wreck", 800)
		# риф со стайкой рыб
		var sc: Dictionary = world.fish_schools[0]
		var rc: Vector3 = sc["c"]
		var rp := rc + Vector3(5.5, 0, 0)
		player.position = Vector3(rp.x, maxf(world.h(rp.x, rp.z) + 0.1, rc.y - 1.4), rp.z)
		_look_at(Vector3(rc.x, world.h(rc.x, rc.z) + 0.6, rc.z))
		_under_tick(0.5)
		sky.update(hour)
		hud.update_hud(0.016)
		await _frames(6)
		await _shot("31_reef", 800)
		# без маски — мутно, видно недалеко
		player.wear[0] = null
		_under_tick(0.5)
		sky.update(hour)
		hud.update_hud(0.016)
		await _frames(4)
		await _shot("31_reef_nomask", 640)
		# 0.34: живое дно — лес ламинарии, взморник, камни, кораллы
		if not world.kelp_forests.is_empty():
			player.wear[0] = Inv.new_stack("diving_mask", 1)
			var kf: Vector3 = world.kelp_forests[0]
			var kp := Vector3(kf.x + 7.0, 0, kf.z + 2.5)
			player.position = Vector3(kp.x, maxf(world.h(kp.x, kp.z) + 0.3, kf.y + 0.9), kp.z)
			_look_at(Vector3(kf.x, kf.y + 1.0, kf.z))
			Sea.tick(world, 3.0)
			_under_tick(0.5)
			sky.update(hour)
			hud.update_hud(0.016)
			await _frames(6)
			await _shot("34_seabed", 800)
			player.wear[0] = null
		# буй над кораблём — с поверхности
		var rot := float(m0["rot"])
		var buoy := Vector3(c0.x, Player.WATER_Y, c0.z) + Basis(Vector3.UP, rot) * Vector3(2.0, 0, 2.0)
		var bp := buoy + (dp - c0).normalized() * 12.0
		player.position = Vector3(bp.x, Player.WATER_Y, bp.z)
		player.head_under = false
		player.air = 100.0
		_look_at(buoy + Vector3(0, -0.6, 0))
		player.camera.position.y = Player.EYE
		await get_tree().physics_frame
		_under_tick(0.5)
		sky.update(hour)
		hud.update_hud(0.016)
		await _frames(6)
		await _shot("31_buoy", 800)
		player.vm.visible = true
		await _gallery_shot("31_held", ["pearl", "coral", "seaweed", "diving_mask", "flippers", "pearl_necklace"], false)
	# вернуть всё как было
	player.wear = keep_wear
	player.air = 100.0
	player.head_under = false
	player.hp = 100.0
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	_under_tick(0.1)
	sky.update(hour)
	hour = keep_hour
	sharks_off = keep_sharks
	if errs.is_empty():
		_log("V31 OK")
		return true
	for e in errs:
		_log("V31 ОШИБКА: " + str(e))
	return false

func _test_v300() -> bool:
	var errs: Array = []
	_log("V30: предметы в руках и текстуры")
	hud.close_panel(true)
	var keep_pos := player.position
	var keep_hour := hour
	var base := player.position + Vector3(0, -60, 0)
	# 1. все предметы: не запасная коробка, разумный размер в руке
	var n := 0
	for id in Items.ITEMS:
		if Items.WEAPONS.has(id) or id == "torch":
			continue
		var m := Models.held_item(String(id))
		game3d.add_child(m)
		m.global_position = base
		var bb := _model_box(m)
		var big := maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
		if m.has_meta("fallback"):
			errs.append("%s: в руке безликая коробка" % id)
		elif big > 1.6 or big < 0.02:
			errs.append("%s: размер в руке %.2f м" % [id, big])
		m.queue_free()
		n += 1
	_log("V30: проверено предметов в руке: %d" % n)
	# 2. новые текстуры — из файлов (а не процедурные заглушки), серые — тонируются точно в заданный цвет
	for tn in ["fur", "hair", "skin", "paint", "rubber", "wood", "soil", "shingles", "cobble"]:
		var t: Dictionary = Tex.get_tex(tn)
		if not t.get("file", false) or not t.has("normal"):
			errs.append("текстура %s не из файла" % tn)
	var fm := Tex.tint("fur", Color(0.4, 0.3, 0.2))
	if absf(fm.albedo_color.r - 0.5) > 0.01 or fm.albedo_texture == null:
		errs.append("Tex.tint: цвет %s" % str(fm.albedo_color))
	if (Farm.mat("soil") as StandardMaterial3D).albedo_texture != Tex.get_tex("soil")["albedo"]:
		errs.append("грядки не на текстуре земли")
	await get_tree().physics_frame
	# 3. снимки: новые и переделанные предметы в руках, витрина текстур
	if shots_dir != "":
		hour = 12.0
		hud.console.run("weather clear")
		hud.console.close()
		await _gallery_shot("30_held_new", ["gasoline", "crude_oil", "engine", "radio_tubes", "canned", "coconut"], false)
		await _gallery_shot("30_held_res", ["wood", "metal_frag", "scrap", "sulfur", "charcoal", "cloth", "pipe", "hide"], false)
		await _gallery_shot("30_held_gear", ["watch", "armor", "wood_armor", "door_wood", "fat", "hide_vest", "car", "motorbike"], false)
		var cam: Camera3D = player.camera
		var row := Node3D.new()
		cam.add_child(row)
		player.vm.visible = false
		var sw := [["fur", Color(0.5, 0.36, 0.22)], ["hair", Color(0.3, 0.2, 0.12)], ["skin", Color(0.85, 0.66, 0.52)],
			["paint", Color(0.24, 0.29, 0.19)], ["rubber", Color(0.08, 0.08, 0.085)], ["wood", Color(0.5, 0.34, 0.18)],
			["soil", Color.WHITE], ["shingles", Color.WHITE], ["cobble", Color.WHITE]]
		for i in sw.size():
			var tn2: String = sw[i][0]
			var mt: Material = Tex.tint(tn2, sw[i][1], 1.0) if Tex.GRAY_MEAN.has(tn2) else Tex.mat(tn2, Color.WHITE, false, 1.0)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.42, 0.42, 0.42)
			mi.mesh = bm
			mi.material_override = mt
			mi.position = Vector3(-0.6 + (i % 3) * 0.6, 0.5 - floorf(i / 3.0) * 0.5, -1.9)
			mi.rotation = Vector3(0.35, 0.6, 0)
			row.add_child(mi)
		await _frames(4)
		await _shot("30_textures", 800)
		row.queue_free()
		player.vm.visible = true
		await _frames(1)
	hour = keep_hour
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	if errs.is_empty():
		_log("V30 OK")
		return true
	for e in errs:
		_log("V30 ОШИБКА: " + str(e))
	return false

func _test_v290() -> bool:
	var errs: Array = []
	_log("V29: модели людей и животных")
	hud.close_panel(true)
	if player.riding():
		player.dismount(false)
	if player.seated():
		player.stand_up()
	player.stop_gesture()
	var keep_pos := player.position
	var keep_hour := hour
	var base := player.position + Vector3(0, -60, 0)
	# 1. люди всех видов: рост, стопы на земле, кисти с пальцами, бюджет мешей
	var kinds := ["villager", "trader", "bandit", "player", "guard", "zombie"]
	for kd in kinds:
		for rep in 4:
			var h := Humanoid.new()
			h.build(kd, "")
			game3d.add_child(h)
			h.global_position = base
			h.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
			var bb := _model_box(h)
			var top := bb.end.y - base.y
			var low := bb.position.y - base.y
			var st := _model_stats(h)
			if top < 1.65 or top > 2.15:
				errs.append("%s: рост %.2f м" % [kd, top])
			if absf(low) > 0.04:
				errs.append("%s: стопы не на земле (%.3f)" % [kd, low])
			if bb.size.x > 0.95 or bb.size.z > 0.8:
				errs.append("%s: слишком широкий %s" % [kd, str(bb.size)])
			if h.meshes.size() > 9:
				errs.append("%s: мешей %d (детали должны сливаться)" % [kd, h.meshes.size()])
			if st.x < 2500 or st.y > 48:
				errs.append("%s: вершин %d, поверхностей %d" % [kd, st.x, st.y])
			var hand := _model_box(h.arm_r)
			var hand_low: float = (h.arm_r.global_transform.affine_inverse() * hand.position).y
			if hand_low > -0.64 * h.body.scale.y:
				errs.append("%s: кисть без пальцев (%.2f)" % [kd, hand_low])
			if rep == 0:
				_log("V29 %s: рост %.2f, стопы %.3f, мешей %d, вершин %d, поверхностей %d, %s" % [kd, top, low, h.meshes.size(), st.x, st.y, str(h.look)])
			h.queue_free()
	# 2. одинаковая геометрия переиспользуется (кэш), оверлей ложится на все части
	var uniq := {}
	var hs: Array = []
	for i in 12:
		var g := Humanoid.new()
		g.build("guard", "sword")
		game3d.add_child(g)
		g.global_position = base
		hs.append(g)
		for c in g.hips.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh is ArrayMesh:
				uniq[(c as MeshInstance3D).mesh] = true
	if uniq.size() > 4:
		errs.append("кэш не работает: %d разных мешей туловища у 12 стражников" % uniq.size())
	var ov := Tex.color_mat(Color(1, 0.4, 0.1))
	(hs[0] as Humanoid).set_overlay(ov)
	for m in (hs[0] as Humanoid).meshes:
		if is_instance_valid(m) and m.material_overlay != ov:
			errs.append("оверлей лёг не на все части")
			break
	if (hs[0] as Humanoid).weapon == null or (hs[0] as Humanoid).weapon.get_parent() != (hs[0] as Humanoid).arm_r:
		errs.append("меч не в правой руке")
	(hs[1] as Humanoid).play_gesture("thumbs_up")
	(hs[1] as Humanoid).gesture_t = 1.0
	(hs[1] as Humanoid).animate(0.0, 0.0, "normal", 0.0, 0.0, false)
	if (hs[1] as Humanoid).thumb == null or not (hs[1] as Humanoid).thumb.visible:
		errs.append("«Класс»: нет большого пальца")
	for g in hs:
		(g as Node3D).queue_free()
	# 3. животные и акула: копыта и лапы на земле, части слиты
	for sp in ["deer", "boar", "wolf"]:
		var b := Beast.new()
		b.build(sp)
		game3d.add_child(b)
		b.global_position = base
		b.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
		var bb := _model_box(b)
		var low := bb.position.y - base.y
		if absf(low) > 0.04 or b.meshes.size() > 8 or bb.size.z < 0.9:
			errs.append("%s: низ %.3f, мешей %d, длина %.2f" % [sp, low, b.meshes.size(), bb.size.z])
		_log("V29 %s: низ %.3f, высота %.2f, длина %.2f, мешей %d, вершин %d" % [sp, low, bb.size.y, bb.size.z, b.meshes.size(), _model_stats(b).x])
		b.queue_free()
	var sh := SharkModel.new()
	sh.build("shark")
	game3d.add_child(sh)
	sh.global_position = base
	var sbb := _model_box(sh)
	if sh.meshes.size() > 4 or sbb.size.z < 2.2 or sbb.end.y - base.y < 0.75:
		errs.append("акула: мешей %d, размер %s" % [sh.meshes.size(), str(sbb.size)])
	sh.queue_free()
	await get_tree().physics_frame
	# 4. снимки: строй людей, лица крупно, животные
	var spot := _flat_spot(keep_pos, 80.0)
	if spot != Vector3.INF and shots_dir != "":
		hour = 12.0
		hud.console.run("weather clear")
		hud.console.close()
		var keep_belt: Array = player.belt
		var keep_sel := int(player.sel)
		player.belt = Inv.make(6)
		player.sel = 0
		player.changed()
		player.set_weapon("")
		var row: Array = []
		var lineup := [["villager", ""], ["villager", "hatchet"], ["trader", ""], ["guard", "sword"], ["bandit", "bow"], ["player", ""], ["zombie", ""], ["villager", ""]]
		for i in lineup.size():
			var h := Humanoid.new()
			h.build(String(lineup[i][0]), String(lineup[i][1]))
			game3d.add_child(h)
			var x := spot.x - 3.15 + float(i) * 0.9
			h.global_position = Vector3(x, world.h(x, spot.z), spot.z)
			h.animate(0.0, 0.0, "zombie" if lineup[i][0] == "zombie" else "normal", 0.0, 0.0, false)
			row.append(h)
		player.position = Vector3(spot.x, world.h(spot.x, spot.z + 5.0) + 0.05, spot.z + 5.0)
		player.velocity = Vector3.ZERO
		_look_at(Vector3(spot.x, spot.y + 1.0, spot.z))
		await _frames(6)
		await _shot("29_models", 960)
		var mid: Humanoid = row[3]
		player.position = Vector3(mid.global_position.x, mid.global_position.y - 0.05, spot.z + 1.25)
		_look_at(mid.global_position + Vector3(0, 1.62, 0))
		await _frames(4)
		await _shot("29_faces", 960)
		for h in row:
			(h as Node3D).queue_free()
		var zoo: Array = []
		var animals := ["deer", "boar", "wolf", "deer", "shark"]
		for i in animals.size():
			var a: Humanoid = SharkModel.new() if animals[i] == "shark" else Beast.new()
			a.build(String(animals[i]))
			game3d.add_child(a)
			var x := spot.x - 3.6 + float(i) * 1.8
			a.global_position = Vector3(x, world.h(x, spot.z) + (0.45 if animals[i] == "shark" else 0.0), spot.z)
			a.rotation.y = PI / 2.0 if i % 2 == 0 else PI / 2.0 + 0.6
			a.animate(1.0, 0.0, "normal", 0.0, 0.0, false)
			zoo.append(a)
		player.position = Vector3(spot.x, world.h(spot.x, spot.z + 5.5) + 0.05, spot.z + 5.5)
		_look_at(Vector3(spot.x, spot.y + 0.6, spot.z))
		await _frames(6)
		await _shot("29_animals", 960)
		for a in zoo:
			(a as Node3D).queue_free()
		player.belt = keep_belt
		player.sel = keep_sel
		player.changed()
	hour = keep_hour
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	if errs.is_empty():
		_log("V29 OK")
		return true
	for e in errs:
		_log("V29 ОШИБКА: " + str(e))
	return false

## 0.28: транспорт и нефть — нефтяные выходы, перегонный куб, нефтекачалка, пикап и мотоцикл
func _test_v280() -> bool:
	var errs: Array = []
	_log("V28: нефть, бензин, пикап и мотоцикл")
	hud.close_panel(true)
	if player.riding():
		player.dismount(false)
	if player.seated():
		player.stand_up()
	player.stop_gesture()
	player.hurt_t = 0.0
	player.hp = 100000.0
	# пустой инвентарь: прошлые проверки забивают его под завязку, а нам нужно брать нефть, бензин, металлолом
	var keep_main: Array = player.main
	var keep_belt: Array = player.belt
	var keep_sel := int(player.sel)
	player.main = Inv.make(24)
	player.belt = Inv.make(6)
	player.sel = 0
	player.changed()
	for a in actors:
		if is_instance_valid(a) and not a.removed and a.alive and String(a.faction) in ["zombie", "bandit", "animal"] and a.dist_to(player.position) < 80.0:
			a.remove()
	actors = actors.filter(func(x): return is_instance_valid(x) and not x.removed)
	# 1. предметы, рецепты, иконки, ветка изучений, звуки
	for id in ["crude_oil", "gasoline", "engine", "motorbike", "car", "refinery", "pumpjack"]:
		if not Items.ITEMS.has(id) or not Icons.has(id):
			errs.append("нет предмета или иконки: " + id)
	for rid in ["engine", "motorbike", "car", "refinery", "pumpjack"]:
		if not Crafting.RECIPES.has(rid):
			errs.append("нет рецепта: " + rid)
	for tid in ["engine", "motorbike", "car", "pumpjack"]:
		if Crafting.tech_level_of(tid) != 2:
			errs.append("%s не в ветке верстака 2" % tid)
	if not Deploy.is_vehicle("car") or not Deploy.is_vehicle("motorbike") or Deploy.is_vehicle("motor_boat") or not Deploy.is_ride("raft"):
		errs.append("неверно определены машины и лодки")
	if Crafting.SMELT.has("crude_oil") or not Deploy.is_fire("refinery"):
		errs.append("нефть должна перегоняться только в кубе")
	for snd in ["horn", "horn_bike"]:
		if not sfx.streams.has(snd):
			errs.append("нет звука " + snd)
	# 2. нефтяные выходы: есть на острове, нефть набирается руками
	var oils: Array = world.oil_spots
	_log("V28: нефтяных выходов %d" % oils.size())
	if oils.size() < 10:
		errs.append("мало нефтяных выходов: %d" % oils.size())
	var seep: Dictionary = {}
	for o in oils:
		if bool(o["has"]) and world.interactables.has(o):
			seep = o
			break
	if seep.is_empty():
		errs.append("нет доступного нефтяного выхода")
	else:
		var c0 := player.count("crude_oil")
		if not prompt_for(seep).contains("нефть"):
			errs.append("подсказка у лужи: «%s»" % prompt_for(seep))
		_take_or_request(seep)
		if player.count("crude_oil") < c0 + 3 or bool(seep["has"]):
			errs.append("нефть не набралась: %d → %d" % [c0, player.count("crude_oil")])
	# 3. перегонный куб: дрова + нефть → бензин и уголь
	var keep := player.position
	var fs := _flat_spot(keep, 120.0, 6.0)
	if fs == Vector3.INF:
		fs = keep
	fs.y = world.h(fs.x, fs.z)
	player.position = fs + Vector3(-4.0, 0.3, 6.0)
	player.velocity = Vector3.ZERO
	var nd := deploys.size()
	place_deploy("refinery", fs + Vector3(-3.0, 0, -3.0), 0.0, true)
	var rf: Dictionary = deploys.back() if deploys.size() > nd else {}
	if rf.is_empty() or String(rf["kind"]) != "refinery":
		errs.append("перегонный куб не поставился")
	else:
		rf["items"][0] = Inv.new_stack("wood", 10)
		rf["items"][1] = Inv.new_stack("crude_oil", 3)
		set_furnace_lit(rf, true)
		for i in 5:
			_tick_crafting(Vehicles.REFINE_TICK + 0.01)
		var gas := Inv.count(rf["items"], "gasoline")
		_log("V28 куб: бензина %d, нефти %d, угля %d, горит %s" % [gas, Inv.count(rf["items"], "crude_oil"), Inv.count(rf["items"], "charcoal"), str(rf.get("lit", false))])
		if gas != 3 or Inv.count(rf["items"], "crude_oil") != 0 or Inv.count(rf["items"], "charcoal") < 3:
			errs.append("куб: бензина %d из 3, нефти осталось %d" % [gas, Inv.count(rf["items"], "crude_oil")])
	# 4. нефтекачалка: у выхода качает, вдали — нет
	if not oils.is_empty():
		var op: Vector3 = (oils[0] as Dictionary)["pos"]
		var pj := spawn_deploy_local("pumpjack", Vector3(op.x + 3.0, world.h(op.x + 3.0, op.z), op.z), 0.0)
		var far_p := Vector3(fs.x + 9.0, fs.y, fs.z + 9.0)
		var pj2: Dictionary = {}
		if world.oil_near(far_p, Vehicles.PUMP_R).is_empty():
			pj2 = spawn_deploy_local("pumpjack", far_p, 0.0)
		_tick_vehicles(Vehicles.PUMP_TICK + 0.5)
		_tick_vehicles(0.5)
		var n1 := Inv.count(pj["items"], "crude_oil")
		var n2 := Inv.count(pj2["items"], "crude_oil") if not pj2.is_empty() else 0
		_log("V28 качалка: у выхода %d, вдали %d" % [n1, n2])
		if n1 < 1 or n2 != 0:
			errs.append("качалка: у выхода %d, вдали %d" % [n1, n2])
		if not prompt_for(pj).contains("Нефтекачалка"):
			errs.append("подсказка качалки: «%s»" % prompt_for(pj))
		var beam: Node3D = (pj["model"] as Node3D).get_node_or_null("Beam")
		if beam == null or absf(beam.rotation.x) < 0.001:
			errs.append("коромысло качалки не ходит")
		remove_deploy(pj)
		if not pj2.is_empty():
			remove_deploy(pj2)
	# 5. пикап: ставится, заводится, едет, тормозит, бьётся о препятствие, чинится
	var cs := _vehicle_lane(keep)
	if cs.is_empty():
		_log("V28: нет ровной дороги для машины — езда не проверена")
	else:
		var cpos: Vector3 = cs["pos"]
		var crot: float = cs["rot"]
		player.position = cpos + Basis(Vector3.UP, crot) * Vector3(3.0, 0.3, 0)
		player.velocity = Vector3.ZERO
		nd = deploys.size()
		place_deploy("car", cpos, crot, true)
		var car: Dictionary = deploys.back() if deploys.size() > nd else {}
		if car.is_empty() or String(car["kind"]) != "car":
			errs.append("пикап не поставился")
		else:
			if not prompt_for(car).contains("за руль"):
				errs.append("подсказка у пикапа: «%s»" % prompt_for(car))
			player.give("gasoline", 3, true)
			var g0 := player.count("gasoline")
			var ok_m := player.mount(car)
			if not ok_m or not player.driving() or String(car["rider"]) != net.my_name:
				errs.append("не сел за руль")
			var b0: Vector3 = car["base"]
			var vmax := 0.0
			Input.action_press("move_forward")
			for i in 240:
				player.tick(1.0 / 60.0, true)
				vmax = maxf(vmax, absf(player.boat_speed))
			Input.action_release("move_forward")
			var moved := Vector2((car["base"] as Vector3).x - b0.x, (car["base"] as Vector3).z - b0.z).length()
			var seat_d := player.position.distance_to(car["base"])
			var stat := player.boat_status()
			_log("V28 пикап: проехал %.1f м, скорость до %.1f м/с, бензин %d → %d, бак %.1f с, водитель в %.2f м, «%s»" % [moved, vmax, g0, player.count("gasoline"), float(car["fuel"]), seat_d, stat])
			if moved < 15.0:
				_log("V28 пикап упёрся у %s (старт %s, пещера рядом %s): %s" % [str(car["base"]), str(b0), _near_cave(b0.x, b0.z, 30.0), _blockers(car)])
			if moved < 15.0 or vmax < 8.0 or player.count("gasoline") != g0 - 1 or seat_d > 2.0 or not stat.contains("км/ч"):
				errs.append("пикап: проехал %.1f м, до %.1f м/с, бензин %d → %d" % [moved, vmax, g0, player.count("gasoline")])
			# на склоне машина повторяет рельеф: колёса на земле
			var gr := Vehicles.ground(self, "car", car["base"], float(car["rot"]))
			if absf(float((car["base"] as Vector3).y) - float(gr["y"])) > 0.5:
				errs.append("пикап висит над землёй: %.2f" % (float((car["base"] as Vector3).y) - float(gr["y"])))
			# на ходу не выйти, после тормоза — можно
			player.boat_speed = 10.0
			player.leave_boat()
			if not player.riding():
				errs.append("вышел из машины на ходу")
			Input.action_press("jump")
			for i in 90:
				player.tick(1.0 / 60.0, true)
			Input.action_release("jump")
			if absf(player.boat_speed) > 0.5:
				errs.append("тормоз не остановил машину: %.1f м/с" % player.boat_speed)
			# вид сзади и вид из кабины
			player.drive_tp = true
			for i in 30:
				player.tick(1.0 / 60.0, true)
			if player.tp_k < 0.99 or player.camera.position.length() < 2.0 or player.vm.visible:
				errs.append("камера за рулём: tp %.2f, отъезд %.1f, руки видно %s" % [player.tp_k, player.camera.position.length(), str(player.vm.visible)])
			player.pitch = -0.25
			for i in 6:
				player.tick(1.0 / 60.0, true)
			await _frames(4)
			await _shot("28_car")
			player.drive_tp = false
			for i in 30:
				player.tick(1.0 / 60.0, true)
			if player.tp_k > 0.01:
				errs.append("вид из кабины не включился")
			await _frames(4)
			await _shot("28_cab")
			player.drive_tp = true
			# удар: стена из печи прямо перед капотом
			var cb: Vector3 = car["base"]
			var cf := Vector3(-sin(float(car["rot"])), 0, -cos(float(car["rot"])))
			var wp := cb + cf * 4.6
			wp.y = world.h(wp.x, wp.z)
			var wall := spawn_deploy_local("furnace", wp, float(car["rot"]))
			await get_tree().physics_frame
			await get_tree().physics_frame
			var hp0 := float(car["hp"])
			player.boat_speed = 15.0
			Input.action_press("move_forward")
			for i in 40:
				player.tick(1.0 / 60.0, true)
			Input.action_release("move_forward")
			var dist_w := Vector2(wp.x - (car["base"] as Vector3).x, wp.z - (car["base"] as Vector3).z).length()
			_log("V28 удар: прочность %.0f → %.0f, до препятствия %.1f м, скорость %.1f" % [hp0, float(car["hp"]), dist_w, player.boat_speed])
			if float(car["hp"]) >= hp0 - 1.0 or dist_w < 1.5:
				errs.append("пикап проехал сквозь препятствие или не повредился (%.0f → %.0f, %.1f м)" % [hp0, float(car["hp"]), dist_w])
			remove_deploy(wall)
			for i in 10:
				player.tick(1.0 / 60.0, true)
			# выйти: рядом с машиной, не внутри
			player.boat_speed = 0.0
			player.leave_boat()
			var out_d := Vector2(player.position.x - (car["base"] as Vector3).x, player.position.z - (car["base"] as Vector3).z).length()
			if player.riding() or String(car["rider"]) != "" or out_d < 1.0 or out_d > 4.5:
				errs.append("выход из машины: едет %s, отошёл на %.1f м" % [str(player.riding()), out_d])
			# ремонт киянкой
			player.give("metal_frag", 50, true)
			var hp1 := float(car["hp"])
			repair_vehicle(car, car["pos"])
			if float(car["hp"]) <= hp1 or float(car["hp"]) > Vehicles.max_hp("car"):
				errs.append("ремонт пикапа: %.0f → %.0f" % [hp1, float(car["hp"])])
			# сохранение: прочность и бак
			var sw := SaveGame.collect_world(self, false)
			var saved := false
			for sd in sw["deploys"]:
				if String(sd["kind"]) == "car" and float(sd["fuel"]) > 0.0 and absf(float(sd["hp"]) - float(car["hp"])) < 0.1:
					saved = true
			if not saved:
				errs.append("пикап не сохранился с баком и прочностью")
			# по сети: чужая машина плавно доезжает до присланной точки, ночью у неё горят фары
			var tgt: Vector3 = (car["base"] as Vector3) + cf * 5.0
			tgt.y = world.h(tgt.x, tgt.z)
			var keep_h := hour
			hour = 23.0
			net._apply_boat(Net.key_of(car), tgt, float(car["rot"]), "Вася", 50.0, float(car["hp"]))
			var mid := (car["base"] as Vector3).distance_to(tgt)
			for i in 30:
				_tick_vehicles(0.05)
			var left := (car["base"] as Vector3).distance_to(tgt)
			var lights: Node3D = (car["model"] as Node3D).get_node_or_null("Lights")
			_log("V28 чужая машина: до точки %.1f → %.2f м, фары %s" % [mid, left, str(lights != null and lights.visible)])
			if left > 0.3 or mid < 4.0 or lights == null or not lights.visible:
				errs.append("чужая машина: до точки %.2f м, фары %s" % [left, str(lights != null and lights.visible)])
			net._apply_boat(Net.key_of(car), car["base"], float(car["rot"]), "", 50.0, float(car["hp"]))
			_tick_vehicles(0.05)
			hour = keep_h
			# разбитая машина: груз — рядом с обломками
			Inv.add(car["items"], "wood", 10)
			var cbase: Vector3 = car["base"]
			boat_damage(car, 99999.0, "тест")
			var near_bag := false
			for it in world.interactables.duplicate():
				if String(it.get("name", "")).begins_with("Обломки") and (it["pos"] as Vector3).distance_to(cbase) < 4.0:
					near_bag = true
					remove_interactable(it)      # ящик с обломками стоит на дороге — мотоциклу ехать тем же путём
			if deploys.has(car) or not near_bag:
				errs.append("разбитый пикап: остался %s, груз рядом %s" % [str(deploys.has(car)), str(near_bag)])
		# мотоцикл: быстрее пикапа
		await get_tree().physics_frame
		await get_tree().physics_frame
		if player.count("gasoline") > 0:
			player.take("gasoline", player.count("gasoline"))
		player.position = cpos + Basis(Vector3.UP, crot) * Vector3(3.0, 0.3, 0)
		player.velocity = Vector3.ZERO
		nd = deploys.size()
		place_deploy("motorbike", cpos, crot, true)
		var bike: Dictionary = deploys.back() if deploys.size() > nd else {}
		if bike.is_empty() or String(bike["kind"]) != "motorbike":
			errs.append("мотоцикл не поставился")
		else:
			bike["items"][0] = Inv.new_stack("gasoline", 1)
			player.mount(bike)
			var bb0: Vector3 = bike["base"]
			var bmax := 0.0
			Input.action_press("move_forward")
			for i in 240:
				player.tick(1.0 / 60.0, true)
				bmax = maxf(bmax, absf(player.boat_speed))
			Input.action_release("move_forward")
			var bmoved := Vector2((bike["base"] as Vector3).x - bb0.x, (bike["base"] as Vector3).z - bb0.z).length()
			_log("V28 мотоцикл: проехал %.1f м, скорость до %.1f м/с, бензин из сумки %d, бак %.1f" % [bmoved, bmax, Inv.count(bike["items"], "gasoline"), float(bike["fuel"])])
			if bmoved < 15.0 or Inv.count(bike["items"], "gasoline") != 0 or float(bike["fuel"]) <= 0.0:
				errs.append("мотоцикл: проехал %.1f м, бензин из сумки %d" % [bmoved, Inv.count(bike["items"], "gasoline")])
			Input.action_press("move_left")
			for i in 20:
				player.tick(1.0 / 60.0, true)
			Input.action_release("move_left")
			await _frames(4)
			await _shot("28_bike")
			player.boat_speed = 0.0
			player.leave_boat()
			if player.riding():
				errs.append("не слез с мотоцикла")
			pickup_deploy(bike)
			if deploys.has(bike) or player.count("motorbike") < 1:
				errs.append("мотоцикл не забирается в инвентарь")
		# машины и нефть со стороны: куб, качалка, пикап, мотоцикл, лужа
		if shots_dir != "" and not rf.is_empty():
			var sp: Vector3 = rf["base"]
			var c2 := spawn_deploy_local("car", sp + Vector3(4.0, 0, 1.0), 0.6)
			var m2 := spawn_deploy_local("motorbike", sp + Vector3(1.5, 0, 3.2), -0.4)
			var p2 := spawn_deploy_local("pumpjack", sp + Vector3(-3.5, 0, 1.0), 1.4)
			for dd in [c2, m2, p2]:
				var bp: Vector3 = dd["base"]
				bp.y = world.h(bp.x, bp.z)
				dd["base"] = bp
				(dd["node"] as Node3D).position = bp
				(dd["node"] as Node3D).basis = Deploy.ground_basis(self, String(dd["kind"]), bp, float(dd["rot"]))
			player.position = sp + Vector3(1.0, 0.3, 10.0)
			_look_at(sp + Vector3(0.5, 0.8, 1.0))
			await _frames(6)
			await _shot("28_garage")
			for dd2 in [c2, m2, p2]:
				remove_deploy(dd2)
	if not rf.is_empty() and deploys.has(rf):
		remove_deploy(rf)
	if not seep.is_empty() and shots_dir != "":
		var sq: Vector3 = seep["pos"]
		world.set_plant(seep, true)
		seep["has"] = true
		player.position = Vector3(sq.x + 4.0, world.h(sq.x + 4.0, sq.z + 3.0) + 0.3, sq.z + 3.0)
		_look_at(sq)
		await _frames(6)
		await _shot("28_oil")
	player.position = keep
	player.velocity = Vector3.ZERO
	player.hp = 100.0
	player.main = keep_main
	player.belt = keep_belt
	player.sel = keep_sel
	player.changed()
	if errs.is_empty():
		_log("V28 OK")
		return true
	for e in errs:
		_log("V28 ОШИБКА: " + str(e))
	return false

## Нет ли рядом ничего с коллизией, кроме рельефа: деревьев, камней, построек
func _lane_clear(c: Vector3, r: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, c)
	q.collision_mask = 1
	var ex: Array[RID] = [player.get_rid()]
	q.exclude = ex
	for hit in game3d.get_world_3d().direct_space_state.intersect_shape(q, 8):
		var cn = hit.get("collider")
		if cn is Node and (cn as Node).has_meta("terrain"):
			continue
		return false
	return true

## Ровная дорога для машины: точка и направление, где 40 м впереди суша, пологий склон, нет деревьев и камней
## Что стоит прямо перед машиной (для отладки тестов)
func _blockers(d: Dictionary) -> String:
	var rot := float(d["rot"])
	var fwd := Vector3(-sin(rot), 0, -cos(rot))
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.0, 1.2, 2.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(Vector3.UP, rot), (d["base"] as Vector3) + fwd * 2.8 + Vector3(0, 1.0, 0))
	q.collision_mask = 1
	var out := PackedStringArray()
	for hit in game3d.get_world_3d().direct_space_state.intersect_shape(q, 8):
		var c = hit.get("collider")
		if c is Node:
			var n := c as Node
			out.append("%s<%s>%s" % [n.name, n.get_parent().name if n.get_parent() != null else "-", " terrain" if n.has_meta("terrain") else ""])
	return ", ".join(out)

## 0.33: точка в пещере или ближе margin к её краю (для тестовых площадок)
func _near_cave(x: float, z: float, margin: float) -> bool:
	return Caves.near_cave(world, x, z, margin)

func _vehicle_lane(c: Vector3) -> Dictionary:
	for t in 400:
		var cc := c if t < 200 else Vector3.ZERO
		var rr := 150.0 if t < 200 else Terrain.ISLAND_RADIUS * 0.8
		var x := cc.x + randf_range(-rr, rr)
		var z := cc.z + randf_range(-rr, rr)
		var hh := world.h(x, z)
		if hh < 1.5 or hh > 40.0 or not world.near_monument(x, z, 30.0).is_empty():
			continue
		for k in 8:
			var rot := float(k) * TAU / 8.0
			var fwd := Vector3(-sin(rot), 0, -cos(rot))
			var ok := true
			var prev := hh
			for s in range(0, 13):
				var q := Vector3(x, 0, z) + fwd * float(s) * 4.0
				var qh := world.h(q.x, q.z)
				if qh < 0.8 or absf(qh - prev) > 1.0 or world.terrain.slope(q.x, q.z) > 0.12 or not Building.cell_at(self, Vector3(q.x, qh, q.z), 3.0).is_empty():
					ok = false
					break
				# коллизии деревьев появляются только рядом с игроком — деревья и глыбы проверяем ещё и по списку ресурсов
				if _near_cave(q.x, q.z, 6.0) or not world.harvest_near(Vector3(q.x, qh, q.z), 3.6).is_empty() or not _lane_clear(Vector3(q.x, qh + 1.0, q.z), 3.2):
					ok = false
					break
				prev = qh
			if ok:
				var p := Vector3(x, 0, z)
				p.y = float(Vehicles.ground(self, "car", p, rot)["y"])
				return {"pos": p, "rot": rot}
	return {}

func _test_v261() -> bool:
	var errs: Array = []
	var shot_v = null
	for v in world.monuments_of("village"):
		var nm := String(v.get("villageName", "?"))
		var walks: Array = v.get("walks", [])
		if walks.size() < 2 or not v.has("plaza"):
			errs.append("%s: не записаны дороги или площадь" % nm)
			continue
		var bad := 0
		for pl in v.get("plots", []):
			for wk in walks:
				if _flat_seg_dist(pl[0], wk[0], wk[1]) < float(wk[2]) / 2.0 + 0.3:
					bad += 1
					break
		if bad > 0:
			errs.append("%s: грядок на дорогах: %d" % [nm, bad])
		for sp in v.get("field_spots", []):
			for wk in walks:
				if _flat_seg_dist(sp, wk[0], wk[1]) < float(wk[2]) / 2.0:
					errs.append("%s: место работы на огороде — на дороге" % nm)
					break
		var pc: Vector3 = v["plaza"]
		for t in v["traders"]:
			var tp: Vector3 = t["pos"]
			var fwd := Vector3(sin(float(t["facing"])), 0, cos(float(t["facing"])))
			var to := Vector3(pc.x - tp.x, 0, pc.z - tp.z).normalized()
			if fwd.dot(to) < 0.8:
				errs.append("%s: прилавок «%s» не смотрит на площадь (%.2f)" % [nm, String(t["shop"]), fwd.dot(to)])
			# прилавок (от задних столбов до края навеса, ширина 3.4 м) не заходит на улицу и дорожки
			var side := Vector3(fwd.z, 0, -fwd.x)
			var on_walk := false
			for fz: float in [-0.4, 0.5, 1.45]:
				for fx: float in [-1.7, 0.0, 1.7]:
					var q := tp + fwd * (0.2 + fz) + side * fx
					for wk in walks:
						if _flat_seg_dist(q, wk[0], wk[1]) < float(wk[2]) / 2.0 - 0.05:
							on_walk = true
			if on_walk:
				errs.append("%s: прилавок «%s» стоит на дороге" % [nm, String(t["shop"])])
		# 0.26.2: на дорогах и дорожках вообще ничего не стоит (бочки, ящики, столбы, клумбы, деревья…)
		var junk := _walk_clutter(v)
		if not junk.is_empty():
			errs.append("%s: на дорогах мешают (x, z монумента — размер): %s" % [nm, ", ".join(junk)])
		if shot_v == null and not v.get("fishing", false):
			shot_v = v
	# снимки: прилавки с площади и огород с улицы
	if shot_v != null:
		var pc2: Vector3 = shot_v["plaza"]
		var mid := Vector3.ZERO
		for t in shot_v["traders"]:
			mid += t["pos"] as Vector3
		mid /= float((shot_v["traders"] as Array).size())
		var back := Vector3(pc2.x - mid.x, 0, pc2.z - mid.z).normalized()
		var cam := pc2 + back * 3.0
		_revive(Vector3(cam.x, world.h(cam.x, cam.z), cam.z))
		_look_at(mid + Vector3(0, 1.0, 0))
		await _frames(6)
		await _shot("27_stalls")
		var fc := Vector3.ZERO
		var plots: Array = shot_v["plots"]
		for i in mini(20, plots.size()):
			fc += plots[i][0] as Vector3
		fc /= float(maxi(1, mini(20, plots.size())))
		var dir := Vector3(pc2.x - fc.x, 0, pc2.z - fc.z).normalized()
		var cp := fc + dir * 7.0
		_revive(Vector3(cp.x, world.h(cp.x, cp.z), cp.z))
		_look_at(fc)
		await _frames(6)
		await _shot("27_field")
	for e in errs:
		_log("V261 ERR " + String(e))
	_log("V261 %s" % ("OK" if errs.is_empty() else "FAIL"))
	return errs.is_empty()

func _test_v230() -> bool:
	var errs: Array = []
	var keep := player.position
	_revive(player.position)
	player.hp = 100000.0
	# 1. проверка проёмов (сделана в начале автотеста, пока у монументов не было построек и вещей)
	if Monuments.doors.size() < 30:
		errs.append("в реестре мало проёмов: %d" % Monuments.doors.size())
	for r in _door_report:
		errs.append("непроходимый проём — " + String(r))
	# 2. сквозные проходы игроком (физика ходьбы, ступеньки)
	for m in world.monuments:
		var tp := String(m["type"])
		if tp == "ruins":
			var w_ok1: bool = await _v230_walk(m, Vector3(0, 0, -8.6), Vector3(0, 0, -16.0))
			if not w_ok1:
				errs.append("%s: не войти в часовню через колокольню" % String(m["name"]) + _v230_last)
			var w_ok2: bool = await _v230_walk(m, Vector3(2.0, 0, 9.8), Vector3(2.0, 0, 13.6))
			if not w_ok2:
				errs.append("%s: не войти в усадьбу" % String(m["name"]) + _v230_last)
		elif tp == "plane":
			var w_ok3: bool = await _v230_walk(m, Vector3(1.5, 0, 0), Vector3(-7.6, 0, 0))
			if not w_ok3:
				errs.append("%s: не пройти по салону" % String(m["name"]) + _v230_last)
		elif tp == "military":
			var w_ok4: bool = await _v230_walk(m, Vector3(0.1, 0, -0.6), Vector3(0.1, 0, -4.2))
			if not w_ok4:
				errs.append("не войти в штаб блокпоста" + _v230_last)
			var w_ok5: bool = await _v230_walk(m, Vector3(-1.8, 0, 13.8), Vector3(-4.4, 0, 13.8))
			if not w_ok5:
				errs.append("не войти в будку КПП" + _v230_last)
		elif tp == "bandit_base":
			var w_ok6: bool = await _v230_walk(m, Vector3(16.0, 0, 9.5), Vector3(18.6, 0, 9.5))
			if not w_ok6:
				errs.append("не войти в нужник базы разбойников" + _v230_last)
		elif tp == "village" and m.get("fishing", false):
			var w_ok7: bool = await _v230_walk(m, Vector3(-12, 0.6, 26.0), Vector3(-12, 0.7, 30.6))
			if not w_ok7:
				errs.append("не войти в хижину на сваях" + _v230_last)
	# 3. колокольня: игрок по наружной лестнице забирается в звонницу
	var bell: Dictionary = {}
	for L in world.climbs:
		if String(L["kind"]) == "ladder" and String((L["mon"] as Dictionary).get("type", "")) == "ruins" and absf(float(L["h"]) - 6.1) < 0.3:
			bell = L
			break
	if world.monuments_of("ruins").size() > 0 and bell.is_empty():
		errs.append("нет лестницы на колокольню")
	elif not bell.is_empty():
		var line: Vector3 = bell["line"]
		var nn: Vector3 = bell["n"]
		var hh: float = bell["h"]
		player.position = line - nn * 0.35 + Vector3(0, 0.05, 0)
		player.velocity = Vector3.ZERO
		player.yaw = atan2(-nn.x, -nn.z)
		player.pitch = 0.3
		player.climbing = false
		await get_tree().physics_frame
		Input.action_press("move_forward")
		var t := 0.0
		var up_ok := false
		while t < 30.0:
			player.tick(0.05, true)
			t += 0.05
			if int(t / 0.05) % 4 == 0:
				await get_tree().physics_frame
			if not player.climbing and player.position.y > line.y + hh - 0.3 and player.is_on_floor():
				up_ok = true
				break
		Input.action_release("move_forward")
		player.climbing = false
		_log("  колокольня: подъём %s, высота %.1f из %.1f за %.1f с" % [str(up_ok), player.position.y - line.y, hh, t])
		if not up_ok:
			errs.append("игрок не забрался в звонницу: %.1f из %.1f" % [player.position.y - line.y, hh])
	# 4. новые ящики — после старых объектов мира
	var need := {"Сундук звонаря": false, "Сундук хозяина": false, "Сейф штаба": false, "Бортовой сейф": false}
	for it in world.interactables:
		if String(it.get("type", "")) == "container" and need.has(String(it.get("name", ""))):
			need[String(it["name"])] = true
			if int(it.get("uid", -1)) < int(world.n_uid_019):
				errs.append("%s получил старый номер %d" % [String(it["name"]), int(it.get("uid", -1))])
	for k in need:
		if not need[k]:
			errs.append("нет ящика «%s»" % k)
	# 5. снимки новых помещений
	if shots_dir != "" and DisplayServer.get_name() != "headless":
		player.set_physics_process(false)
		hour = 12.5
		var shot_n := 0
		var shot_done := {}
		for m in world.monuments:
			var tp2 := String(m["type"])
			if shot_done.has(tp2):
				continue
			shot_done[tp2] = true
			var vs: Array = []
			if tp2 == "ruins":
				vs = [[Vector3(9, 6, 2), Vector3(0.5, 3, 15.5), "manor"], [Vector3(1.5, 1.7, 13.8), Vector3(3.5, 1.4, 17.5), "manor_in"],
					[Vector3(1.0, 4.7, 14.0), Vector3(4.4, 3.4, 15.9), "manor_up"], [Vector3(6, 4, -4), Vector3(0, 4, -12.2), "church"]]
			elif tp2 == "military":
				vs = [[Vector3(4, 4.5, 4), Vector3(-1.5, 2.5, -5), "hq"], [Vector3(-4.5, 4.7, -3.0), Vector3(1.5, 3.4, -6.5), "hq_up"]]
			elif tp2 == "plane":
				vs = [[Vector3(-0.9, 2.0, 0.0), Vector3(-8.8, 1.2, 0.0), "plane_cabin"]]
			for v in vs:
				await _mon_shot_at(m, v[0], v[1], "%d_v23_%s" % [90 + shot_n, String(v[2])])
				shot_n += 1
		player.set_physics_process(true)
	_revive(keep)
	await _frames(2)
	for e in errs:
		_log("ОШИБКА v0.23: " + str(e))
	_log("v0.23 проверка: %s" % ("OK" if errs.is_empty() else "FAIL"))
	return errs.is_empty()

## v0.19: ходьба по ступенькам и склонам — без подскоков, «приземлений» и скачков камеры; крутой склон не взбежать,
## по нему съезжают без урона; разгон и торможение. NPC: уворот от прицела, стрельба с колена, укрытие за стеной
func _test_v190(errs: Array) -> void:
	var keep_pos := player.position
	var keep_w := player.weapon
	# ИИ NPC не ступает туда, где под ним море (по карте высот, даже на помосте в небе) — нужна суша под всей площадкой
	var c := _flat_spot(player.position, 300.0, 10.0)
	for t in 40:
		var dry := true
		for ox in [-14.0, -6.0, 0.0, 6.0, 14.0]:
			for oz in [-16.0, -8.0, 0.0, 8.0, 16.0, 24.0, 30.0, 34.0]:
				if world.h(c.x + ox, c.z + oz) < 0.6:
					dry = false
		if dry:
			break
		c = _flat_spot(player.position if t < 20 else Vector3.ZERO, 300.0 if t < 20 else Terrain.ISLAND_RADIUS * 0.6, 10.0)
	var B := Vector3(c.x, 220.0, c.z)
	var root := StaticBody3D.new()
	root.collision_layer = 1
	add_child(root)
	var mk := func(size: Vector3, xf: Transform3D) -> void:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.transform = xf
		root.add_child(cs)
	mk.call(Vector3(80, 1, 80), Transform3D(Basis(), B - Vector3(0, 0.5, 0)))
	# лестница из настоящих ступенек (10 × 20 см, проступь 30 см) к площадке на 2 м
	for i in 10:
		var hh := (i + 1) * 0.2
		mk.call(Vector3(2.0, hh, 0.3), Transform3D(Basis(), B + Vector3(0, hh / 2.0, -2.0 - (i + 0.5) * 0.3)))
	mk.call(Vector3(2.0, 2.0, 4.0), Transform3D(Basis(), B + Vector3(0, 1.0, -7.0)))
	# пандус 30° и крутой склон 60° с площадками наверху
	for e in [[Vector3(10, 0, 0), 30.0], [Vector3(-10, 0, 0), 60.0]]:
		var a := deg_to_rad(float(e[1]))
		var L := 7.0 if float(e[1]) < 45.0 else 8.0
		var o: Vector3 = B + (e[0] as Vector3)
		var nrm := Vector3(0, cos(a), sin(a))
		mk.call(Vector3(3.0, 0.2, L), Transform3D(Basis(Vector3.RIGHT, a), o + Vector3(0, sin(a) * L / 2.0, -2.0 - cos(a) * L / 2.0) - nrm * 0.1))
		var top := sin(a) * L
		mk.call(Vector3(3.0, top, 4.0), Transform3D(Basis(), o + Vector3(0, top / 2.0, -2.0 - cos(a) * L - 2.0)))
	# стена-укрытие для NPC
	mk.call(Vector3(7.0, 2.6, 0.5), Transform3D(Basis(), B + Vector3(2.5, 1.3, 27.0)))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var dt := 1.0 / 60.0
	# 1. разгон: с места сразу не бежим, через полсекунды — полный шаг
	player.position = B + Vector3(0, 0.05, 6)
	player.velocity = Vector3.ZERO
	player.yaw = 0.0
	player.pitch = 0.0
	player.climbing = false
	for i in 20:
		player.tick(dt, true)
	Input.action_press("move_forward")
	for i in 3:
		player.tick(dt, true)
	var v_start := Vector2(player.velocity.x, player.velocity.z).length()
	for i in 40:
		player.tick(dt, true)
	var v_full := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("move_forward")
	for i in 3:
		player.tick(dt, true)
	var v_stop := Vector2(player.velocity.x, player.velocity.z).length()
	_log("v0.19 разгон: %.2f → %.2f м/с, через 0.05 с после отпускания %.2f" % [v_start, v_full, v_stop])
	if v_start > 2.0 or v_full < 3.8 or v_stop < 0.2 or v_stop > v_full - 0.5:
		errs.append("инерция: старт %.2f, полный %.2f, торможение %.2f" % [v_start, v_full, v_stop])
	# 2. лестница: ступеньки берутся, ни одного «приземления», камера не прыгает вверх-вниз
	var r: Dictionary = await _v190_walk(B + Vector3(0, 0.05, 0), 0.0, 5.0, func() -> bool: return player.position.z < B.z - 6.5)
	_log("v0.19 лестница: высота %.2f за %.2f с, ступенек %d, приземлений %d, камера: макс. шаг %.3f, откат %.3f, без опоры %.2f с" % [player.position.y - B.y, r["t"], r["steps"], r["lands"], r["dmax"], r["back"], r["air"]])
	if float(r["t"]) > 3.2:
		errs.append("по ступенькам слишком медленно: %.2f с на 6.5 м" % float(r["t"]))
	if player.position.y < B.y + 1.9:
		errs.append("игрок не поднялся по ступенькам: %.2f м" % (player.position.y - B.y))
	if int(r["lands"]) > 0 or float(r["back"]) > 0.06 or float(r["dmax"]) > 0.16 or int(r["steps"]) < 5:
		errs.append("ступеньки: приземлений %d, откат камеры %.3f, шаг камеры %.3f, ступенек %d" % [r["lands"], r["back"], r["dmax"], r["steps"]])
	# и вниз: камера опускается плавно, без «приземлений»
	r = await _v190_walk(player.position, PI, 3.0, func() -> bool: return player.position.z > B.z - 1.0)
	_log("v0.19 вниз по ступенькам: высота %.2f, приземлений %d, камера: макс. шаг %.3f" % [player.position.y - B.y, r["lands"], r["dmax"]])
	if player.position.y > B.y + 0.3 or int(r["lands"]) > 0 or float(r["dmax"]) > 0.16:
		errs.append("спуск по ступенькам: высота %.2f, приземлений %d, шаг камеры %.3f" % [player.position.y - B.y, r["lands"], r["dmax"]])
	# 3. пандус 30°: в гору медленнее, опора не теряется
	r = await _v190_walk(B + Vector3(10, 0.05, 0), 0.0, 6.0, func() -> bool: return player.position.z < B.z - 9.0)
	_log("v0.19 пандус 30°: высота %.2f, скорость в гору %.2f м/с, приземлений %d, без опоры %.2f с" % [player.position.y - B.y, r["vup"], r["lands"], r["air"]])
	if player.position.y < B.y + 3.3 or int(r["lands"]) > 0 or float(r["vup"]) > 3.9 or float(r["vup"]) < 1.5:
		errs.append("пандус: высота %.2f, приземлений %d, скорость %.2f" % [player.position.y - B.y, r["lands"], r["vup"]])
	# 4. крутой склон 60°: вверх не взбежать
	var y0 := B.y
	r = await _v190_walk(B + Vector3(-10, 0.05, 0), 0.0, 3.0, Callable())
	_log("v0.19 склон 60° вверх: поднялся на %.2f м" % (r["ymax"] - y0))
	if float(r["ymax"]) - y0 > 0.7:
		errs.append("на склон 60° можно взбежать: %.2f м" % (float(r["ymax"]) - y0))
	# сверху — съезжаем без урона
	player.hp = 100.0
	var top60 := sin(deg_to_rad(60.0)) * 8.0
	r = await _v190_walk(B + Vector3(-10, top60 + 0.05, -6.6), PI, 5.0, func() -> bool: return player.position.y < B.y + 0.2 and player.is_on_floor() and player.position.z > B.z - 1.0)
	_log("v0.19 склон 60° вниз: высота %.2f, урон %.1f, макс. скорость падения %.1f" % [player.position.y - B.y, 100.0 - player.hp, r["vdown"]])
	if player.hp < 99.9:
		errs.append("урон после крутого склона: %.1f" % (100.0 - player.hp))
	if player.position.y > B.y + 0.5:
		errs.append("не съехал по крутому склону: %.2f" % (player.position.y - B.y))
	player.hp = 100000.0
	# 5. NPC: уворот, стрельба с колена, укрытие
	# стражники игрока (с проверок 0.16) остаются на месте подальше — иначе встают на линию огня и дерутся с бандитом
	var parked: Array = []
	for a in actors:
		if is_instance_valid(a) and a is Companion and a.alive:
			parked.append([a, a.mode])
			a.mode = "stay"
			a.target = null
			a.stay_pos = B + Vector3(0, 0, -160)
			a.stay_pos.y = world.h(a.stay_pos.x, a.stay_pos.z) + 0.1
			a.position = a.stay_pos
	player.position = B + Vector3(0, 0.05, 8)
	player.velocity = Vector3.ZERO
	for i in 10:
		player.tick(dt, true)
	var bp := B + Vector3(0, 0.05, 24)
	var b := Bandit.new()
	b.setup_bandit(self, bp, null, bp, "bow")
	b.position = bp
	await get_tree().physics_frame
	b.target = player
	b.alert_t = 60.0
	player.weapon = "rifle"
	player.ads_k = 1.0
	b.dodge_cd = 0.0
	b.dodge_skill = maxf(b.dodge_skill, 0.8)     # навык у бандитов случайный — проверяем сам уворот, а не везение
	var dodged_at := Vector3.INF
	var shift := 0.0
	var k := 0
	for i in 200:
		_look_at(b.chest_pos())
		var dg := b.dodges
		b.tick(0.05, 0.05 * Engine.physics_ticks_per_second)
		k += 1
		if k % 4 == 0:
			await get_tree().physics_frame
		if not is_instance_valid(b) or not b.alive:
			break
		if dg == 0 and b.dodges > 0:
			dodged_at = b.position
		if dodged_at != Vector3.INF:
			shift = maxf(shift, Vector2(b.position.x - dodged_at.x, b.position.z - dodged_at.z).length())
			if b.dodge_t <= 0.0:
				break
	_log("v0.19 уворот от прицела: рывков %d, сдвиг %.2f м" % [b.dodges if is_instance_valid(b) else -1, shift])
	if is_instance_valid(b) and b.dodges == 0:
		_look_at(b.chest_pos())
		player.ads_k = 1.0
		_log("  [diag] уворот: под прицелом %s, ads %.2f, оружие %s, видимость %s, до бандита %.1f, навык %.2f, кд %.2f, рывок %.2f, укрытие %s, цель игрок %s" % [b.under_aim(player), player.ads_k, player.weapon,
			line_of_sight(player.eye_pos(), b.chest_pos()), b.position.distance_to(player.position), b.dodge_skill, b.dodge_cd, b.dodge_t, b.cover_state, b.target == player])
	if not is_instance_valid(b) or b.dodges == 0 or shift < 0.25:
		errs.append("бандит не уворачивается от прицела (рывков %d, сдвиг %.2f)" % [b.dodges if is_instance_valid(b) else -1, shift])
	if is_instance_valid(b):
		player.ads_k = 0.0
		b.dodge_t = 0.0
		b.dodge_cd = 100.0
		b.position = bp
		b.hv = Vector3.ZERO
		b.crouch_shoot = true
		b.strafe_t = 5.0
		for i in 8:
			_look_at(b.chest_pos())
			b.tick(0.05, 0.05 * Engine.physics_ticks_per_second)
		await get_tree().physics_frame
		var cap := b.col_shape.shape as CapsuleShape3D
		var knee: float = b.model.knee_l.rotation.x if b.model.knee_l != null else 0.0
		_log("v0.19 стрельба с колена: поза %s, капсула %.2f, голова %.2f, колено %.2f" % [b.pose, cap.height, b.head_pos().y - b.position.y, knee])
		if b.pose != "crouch" or cap.height > 1.3 or b.head_pos().y - b.position.y > 1.3 or knee < 1.0:
			errs.append("лучник не приседает: поза %s, капсула %.2f, колено %.2f" % [b.pose, cap.height, knee])
		# ранили — бежит за стену и прячется там на корточках
		b.crouch_shoot = false
		b.strafe_t = 5.0
		var hid := false
		var seen := true
		# две попытки: изредка (особенно при 1 к/с в режиме скриншотов) обход стены не удаётся и лучник бросает укрытие
		for attempt in 2:
			if hid or not is_instance_valid(b) or not b.alive:
				break
			b.cover_cd = 0.0
			b.cover_state = ""
			b.tick(0.05, 0.05 * Engine.physics_ticks_per_second)
			damage_actor(b, 8.0, player, Vector3(0, 0, 1))
			k = 0
			for i in 200:
				b.tick(0.05, 0.05 * Engine.physics_ticks_per_second)
				k += 1
				if k % 4 == 0:
					await get_tree().physics_frame
				if not is_instance_valid(b) or not b.alive:
					break
				if b.cover_state == "hide":
					hid = true
					seen = line_of_sight(player.eye_pos(), b.chest_pos())
					break
		_log("v0.19 укрытие: убегал %d раз, спрятался %s, виден %s, поза %s, точка %s" % [b.covers if is_instance_valid(b) else -1, str(hid), str(seen), b.pose if is_instance_valid(b) else "-", str(b.cover_pt - B) if is_instance_valid(b) else "-"])
		if not hid or seen or not is_instance_valid(b) or b.pose != "crouch":
			errs.append("раненый лучник не прячется за стену (спрятался %s, виден %s, убегал %d, состояние «%s», точка %s, сейчас %s, жив %s)" % [str(hid), str(seen),
				b.covers if is_instance_valid(b) else -1, b.cover_state if is_instance_valid(b) else "-",
				str(b.cover_pt - B) if is_instance_valid(b) else "-", str(b.position - B) if is_instance_valid(b) else "-",
				str(is_instance_valid(b) and b.alive)])
		if is_instance_valid(b):
			b.queue_free()
	player.weapon = keep_w
	player.ads_k = 0.0
	root.queue_free()
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	for pk: Array in parked:
		if is_instance_valid(pk[0]):
			pk[0].mode = String(pk[1])
	await get_tree().physics_frame

## Автотест 0.19: идём вперёд (yaw) с точки p, пока stop() не скажет хватит; собираем, как вела себя камера и опора
func _v190_walk(p: Vector3, yw: float, limit: float, stop: Callable) -> Dictionary:
	var dt := 1.0 / 60.0
	player.position = p
	player.velocity = Vector3.ZERO
	player.yaw = yw
	player.pitch = 0.0
	player.climbing = false
	for i in 15:
		player.tick(dt, true)
	await get_tree().physics_frame
	var lands0: int = player.landings
	var steps0: int = player.steps_up
	var eye_of := func() -> float: return player.global_position.y + player.cam_off - player.land_dip
	var e_prev: float = eye_of.call()
	var e_best := e_prev
	var e_low := e_prev
	var res := {"dmax": 0.0, "back": 0.0, "air": 0.0, "ymax": player.position.y, "vdown": 0.0, "vup": 0.0}
	var up_d := 0.0
	var up_t := 0.0
	Input.action_press("move_forward")
	var t := 0.0
	var k := 0
	while t < limit:
		var p0 := player.position
		player.tick(dt, true)
		t += dt
		k += 1
		var e: float = eye_of.call()
		res["dmax"] = maxf(float(res["dmax"]), absf(e - e_prev))
		# откат: камера то поднимается, то проваливается обратно (при подъёме — ниже лучшего, при спуске — выше худшего)
		if yw == 0.0:
			e_best = maxf(e_best, e)
			res["back"] = maxf(float(res["back"]), e_best - e)
		else:
			e_low = minf(e_low, e)
			res["back"] = maxf(float(res["back"]), e - e_low)
		e_prev = e
		res["air"] = maxf(float(res["air"]), player.air_t)
		res["ymax"] = maxf(float(res["ymax"]), player.position.y)
		res["vdown"] = maxf(float(res["vdown"]), -player.velocity.y)
		if player.position.y > p0.y + 0.002 and player.is_on_floor():
			up_d += Vector2(player.position.x - p0.x, player.position.z - p0.z).length()
			up_t += dt
		if k % 4 == 0:
			await get_tree().physics_frame
		if stop.is_valid() and stop.call():
			break
	Input.action_release("move_forward")
	for i in 10:
		player.tick(dt, true)
	res["lands"] = player.landings - lands0
	res["steps"] = player.steps_up - steps0
	res["vup"] = up_d / maxf(up_t, 0.001)
	res["t"] = t
	return res

## v0.18.1: бананы растут на растениях, кактус — не дерево (плоды на нём), смола на стволах, кокосы со срубленной пальмы
func _test_v181(errs: Array) -> void:
	var far := Vector3(1e6, 0, 1e6)
	var keep_hour := hour
	hour = 12.0
	sky.update(hour)
	# 1. кактус не рубится, голой рукой колется
	# 0. новые текстуры (0.18.2) грузятся из файлов, а не рисуются процедурно (без видеокарты картинку из текстуры не достать — проверяем при отрисовке)
	for tn in ["cloth", "canvas", "metal", "thatch", "leather", "cactus"]:
		var td := Tex.get_tex(tn)
		if DisplayServer.get_name() != "headless" and (not td.get("file", false) or not td.has("normal")):
			errs.append("текстура «%s» не загрузилась из файла" % tn)
	# 0. у всех новых вещей есть картинка и модель в руке
	for id in ["banana", "cactus_fruit", "pine_nuts", "herbs", "fish_meat", "fat", "resin", "turpentine", "lamp_oil", "oil_lamp", "wall_lamp", "hide_hood", "hide_pants"]:
		var tx := Icons.tex(id)
		if tx == null or tx.get_width() != tx.get_height():
			errs.append("нет квадратной картинки у «%s»" % id)
		if id == "oil_lamp":
			continue
		var hm := Models.held_item(id)
		var n := hm.find_children("*", "MeshInstance3D", true, false).size()
		if n < 3:
			errs.append("у «%s» нет модели в руке (%d деталей)" % [id, n])
		hm.free()
	var cac: Dictionary = {}
	for e in world.harvest_all:
		if String(e["kind"]) == "cactus":
			cac = e
			break
	if cac.is_empty():
		errs.append("нет кактусов")
	else:
		var got := world.hit_harvest(cac, {"wood": 1000, "ore": 1000}, player.position)
		var cp: Vector3 = cac["pos"]
		var hn := world.harvest_near(cp + Vector3(0, 1.0, 0), 0.7)
		if not got.is_empty() or (not hn.is_empty() and is_same(hn, cac)) or cac.get("gone", false):
			errs.append("кактус рубится как дерево: %s" % str(got))
		if world.cactus_near(cp + Vector3(0.4, 1.0, 0), 0.35).is_empty():
			errs.append("кактус не находится рядом с собой")
		player.set_weapon("fists")
		player.hp = 100.0
		var prick := _hit_cactus(cp + Vector3(0.3, 1.0, 0))
		if not prick or player.hp >= 100.0:
			errs.append("кактус не колется: %s, здоровье %.1f" % [str(prick), player.hp])
		player.hp = 100000.0
	# 2. плоды на кактусе собираются, а сам кактус остаётся
	var fr: Dictionary = {}
	var ban: Dictionary = {}
	var drip: Dictionary = {}
	var n_fr := 0
	var n_ban := 0
	var n_drip := 0
	for it in world.interactables:
		if String(it.get("type", "")) != "collect" or not it["has"]:
			continue
		if it.get("cactus", false):
			n_fr += 1
			if fr.is_empty():
				fr = it
		elif String(it["kind"]) == "banana":
			n_ban += 1
			if ban.is_empty() and it.get("grown", false):
				ban = it
		elif String(it["kind"]) == "resin_drip":
			n_drip += 1
			if drip.is_empty() and it.has("tree_hi"):
				drip = it
	_log("  плоды на кактусах %d, банановых растений %d, смолы на стволах %d" % [n_fr, n_ban, n_drip])
	if n_fr < 30 or n_ban < 30 or n_drip < 30:
		errs.append("мало растущих находок: кактусы %d, бананы %d, смола %d" % [n_fr, n_ban, n_drip])
	if not fr.is_empty():
		await _view_shot((fr["node"] as Node3D).position + Vector3(0, 1.6, 0), 4.2, "18_cactus_fruit")
		var g1 := take_obj(fr)
		if int(g1.get("cactus_fruit", 0)) < 2 or fr["has"] or (fr["node"] as Node3D).visible:
			errs.append("плоды кактуса не собираются: %s" % str(g1))
	# 3. банан: гроздь срывается, растение стоит
	if ban.is_empty():
		errs.append("нет банановых растений с гроздьями")
	else:
		var bunch: Node3D = ban["node"]
		var plant := bunch.get_parent() as Node3D
		await _view_shot(ban["pos"] + Vector3(0, 0.2, 0), 3.4, "18_banana")
		if prompt_for(ban).find("Собрать") < 0:
			errs.append("у банана нет подсказки «Собрать»: %s" % prompt_for(ban))
		var g2 := take_obj(ban)
		if int(g2.get("banana", 0)) < 3 or bunch.visible or plant == null or not plant.visible:
			errs.append("банан: собрано %s, гроздь видна %s, растение видно %s" % [str(g2), str(bunch.visible), str(plant != null and plant.visible)])
	# 4. смола на стволе: пропадает с деревом и возвращается, когда оно вырастет
	if drip.is_empty():
		errs.append("нет смолы на стволах")
	else:
		var tree: Dictionary = world.harvest_all[int(drip["tree_hi"])]
		var tp0: Vector3 = tree["pos"]
		var out := Vector3((drip["pos"] as Vector3).x - tp0.x, 0, (drip["pos"] as Vector3).z - tp0.z).normalized()
		await _view_shot(drip["pos"] + Vector3(0, 0.4, 0), 3.0, "18_resin_drip", out)
		var hits := 0
		while int(tree["left"]) > 0 and hits < 300:
			world.hit_harvest(tree, {"wood": 1000}, player.position)
			hits += 1
		if not tree.get("gone", false) or drip["has"]:
			errs.append("смола осталась висеть на срубленном дереве")
		world.player_pos = far
		world.update(2000.0, elapsed, 1.0)
		world.update(1.0, elapsed, 1.0)
		if tree.get("gone", true) or not drip["has"]:
			errs.append("смола не вернулась на выросшее дерево: дерево срублено %s, смола %s" % [str(tree.get("gone", true)), str(drip["has"])])
		world.player_pos = player.position
	# 5. срубленная пальма роняет кокосы, они подбираются по E без окна обыска
	var palm: Dictionary = {}
	for e in world.harvest_all:
		var pp: Vector3 = e["pos"]
		if String(e.get("type", "")) == "palm" and not e.get("gone", false) and int(e["left"]) > 0 and pp.y > 2.0 and world.h(pp.x + 6.0, pp.z) > 1.0:
			palm = e
			break
	if palm.is_empty():
		errs.append("нет пальмы для проверки кокосов")
	else:
		var pp: Vector3 = palm["pos"]
		var before := world.interactables.filter(func(x): return String(x.get("kind", "")) == "coconuts").size()
		world.events.clear()
		var hits := 0
		while int(palm["left"]) > 0 and hits < 300:
			world.hit_harvest(palm, {"wood": 1000}, pp - Vector3(3, 0, 0))
			hits += 1
		for k in 80:
			world._tick_anims(0.05)
		_world_events()
		var pile: Dictionary = {}
		for x in world.interactables:
			if String(x.get("kind", "")) == "coconuts" and Vector2((x["pos"] as Vector3).x - pp.x, (x["pos"] as Vector3).z - pp.z).length() < 14.0:
				pile = x
		var after := world.interactables.filter(func(x): return String(x.get("kind", "")) == "coconuts").size()
		if pile.is_empty() or after <= before:
			errs.append("со срубленной пальмы не упали кокосы")
		else:
			var n := Inv.count(pile["items"], "coconut")
			var c0 := player.count("coconut")
			if prompt_for(pile).find("кокосы") < 0:
				errs.append("подсказка у кокосов: %s" % prompt_for(pile))
			interact_with(pile)
			await get_tree().process_frame
			_log("  пальма: упало кокосов %d в %.1f м от ствола, подобрано %d" % [n, Vector2((pile["pos"] as Vector3).x - pp.x, (pile["pos"] as Vector3).z - pp.z).length(), player.count("coconut") - c0])
			if n < 2 or player.count("coconut") - c0 != n or world.interactables.has(pile) or hud.panel != "":
				errs.append("кокосы не подбираются: %d из %d, куча осталась %s, окно «%s»" % [player.count("coconut") - c0, n, str(world.interactables.has(pile)), hud.panel])
			hud.close_panel(true)
	hour = keep_hour
	sky.update(hour)

## Скриншот объекта: игрок в dist м от точки (со стороны side или наискосок) смотрит на неё; только в режиме скриншотов
func _view_shot(p: Vector3, dist: float, nm: String, side: Vector3 = Vector3(0.8, 0, 0.6)) -> void:
	if shots_dir == "":
		return
	var keep := player.position
	var at := p + side.normalized() * dist
	player.velocity = Vector3.ZERO
	player.position = Vector3(at.x, world.h(at.x, at.z) + 0.05, at.z)
	_look_at(p)
	await _frames(20)
	await _shot(nm)
	player.position = keep

## v0.16: задания жителей, репутация, стражник-компаньон
func _test_v16() -> bool:
	var errs: Array = []
	if not player.alive:
		player.alive = true
	player.downed = false
	var keep_pos := player.position
	var keep_q := quests
	var keep_hour := hour
	var keep_day := day
	hour = 12.0
	player.hp = 100000.0
	quests = Quests.new(self)
	# деревня торговца — для проверки скидки
	var tr: Trader = null
	var vill: Dictionary = {}
	for a in actors:
		if a is Trader and not village_at(a.home, 90.0).is_empty():
			tr = a
			vill = village_at(a.home, 90.0)
			break
	if vill.is_empty():
		vill = world.monuments_of("village")[0]
	var vn := village_name(vill)
	var vc := Vector3(float(vill["x"]), 0, float(vill["z"]))
	# 1. предложения на день
	var of1 := quests.offers_of(vn)
	if of1.size() != Quests.OFFERS:
		errs.append("заданий у деревни %d, нужно %d" % [of1.size(), Quests.OFFERS])
	if quests.offers_of(vn) != of1:
		errs.append("предложения сменились в тот же день")
	day += 1
	var of2 := quests.offers_of(vn)
	day -= 1
	if of2.is_empty() or (of2[0] as Dictionary)["uid"] == (of1[0] as Dictionary)["uid"]:
		errs.append("наутро нет новых заданий")
	if quests.level(vn) != 0 or quests.buy_k(vn) != 1.0:
		errs.append("начальная репутация не «Чужак»")
	# 2. задание на зомби: одного убивает игрок, второго — стражник
	var far := vc
	for t in 80:
		var an := randf() * TAU
		var c := vc + Vector3(cos(an), 0, sin(an)) * randf_range(70.0, 110.0)
		if world.h(c.x, c.z) > 1.5 and world.near_monument(c.x, c.z, 15.0).is_empty():
			far = c
			break
	far.y = world.h(far.x, far.z)
	player.position = far + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	var q := quests.make_quest(vn, "zombie")
	q["need"] = 2
	quests.active.append(q)
	var err := spawn_companion(net.my_name, vn, "sword", far + Vector3(2, 0, 0))
	var comp := companion_of(net.my_name)
	if err != "" or comp == null:
		errs.append("стражник не нанят: %s" % err)
	var rep_before := quests.rep_of(vn)
	for i in 2:
		var z := Zombie.new()
		z.setup_zombie(self, far + Vector3(-6, 0, 3 + i), 1)
		actors.append(z)
		var killer: Object = player
		if i == 1 and comp != null:
			killer = comp
		damage_actor(z, 99999.0, killer, Vector3.ZERO)
	if int(q["have"]) != 2 or not quests.is_ready(q):
		errs.append("убийства не засчитаны в задание: %d/2" % int(q["have"]))
	if quests.rep_of(vn) != rep_before:
		errs.append("репутация за убийство вдали от деревни")
	var scrap0 := player.count("scrap")
	var reward := int(q["reward"])
	var vs := world.monuments_of("village")
	if vs.size() > 1:
		var other := village_name(vs[1] if is_same(vs[0], vill) else vs[0])
		if quests.turn_in(0, other) == "":
			errs.append("задание сдано в чужой деревне")
	if quests.turn_in(0, vn) != "":
		errs.append("готовое задание не сдаётся")
	if player.count("scrap") - scrap0 != reward or not quests.active.is_empty():
		errs.append("награда за задание: +%d вместо +%d" % [player.count("scrap") - scrap0, reward])
	if quests.rep_of(vn) != rep_before + int(q["rep"]):
		errs.append("репутация за задание: %d" % quests.rep_of(vn))
	# 3. принести вещи
	var qd := quests.make_quest(vn, "deliver")
	quests.active.append(qd)
	var item := String(qd["key"])
	var have0 := player.count(item)
	if have0 >= int(qd["need"]):
		player.take(item, have0)
		have0 = 0
	if quests.is_ready(qd):
		errs.append("задание на доставку готово без вещей")
	# после прежних проверок рюкзак бывает полон — освобождаем пару ячеек под вещи для доставки
	for i in range(maxi(0, player.main.size() - 3), player.main.size()):
		var sl0 = player.main[i]
		if sl0 != null and String(sl0["id"]) != item:
			player.main[i] = null
	player.changed()
	player.give(item, int(qd["need"]) - have0, true)
	# сравниваем с тем, что было перед сдачей: лишняя вещь в рюкзаке (например, в слоте пояса) — не ошибка
	var c_before := player.count(item)
	var ti_err := quests.turn_in(quests.active.size() - 1, vn)
	if ti_err != "" or c_before - player.count(item) != int(qd["need"]) or quests.active.has(qd):
		errs.append("доставка не сдана: «%s», было %s ×%d, нужно %d, осталось %d" % [ti_err, item, c_before, int(qd["need"]), player.count(item)])
	# 4. защита деревни, пленник, отказ
	var r0 := quests.rep_of(vn)
	quests.on_kill(["zombie"], vc + Vector3(5, 0, 5))
	quests.on_kill(["bandit"], vc + Vector3(-5, 0, 5))
	if quests.rep_of(vn) != r0 + 3:
		errs.append("репутация за защиту деревни: +%d вместо +3" % (quests.rep_of(vn) - r0))
	var qr := quests.make_quest(vn, "rescue")
	quests.active.append(qr)
	r0 = quests.rep_of(vn)
	quests.on_rescue(vn)
	if not quests.is_ready(qr) or quests.rep_of(vn) != r0 + Quests.RESCUE_REP:
		errs.append("спасение пленника не засчитано")
	r0 = quests.rep_of(vn)
	quests.abandon(quests.active.size() - 1)
	if quests.rep_of(vn) != maxi(0, r0 - Quests.ABANDON_REP):
		errs.append("отказ от задания без штрафа")
	if quests.accept(vn, 0) != "" or quests.active.size() != 1:
		errs.append("задание не берётся")
	quests.active.append(quests.make_quest(vn, "boar"))
	quests.active.append(quests.make_quest(vn, "wolf"))
	if quests.accept(vn, 0) == "":
		errs.append("взято больше %d заданий" % Quests.MAX_ACTIVE)
	# 5. уровни и цены
	quests.rep[vn] = 45
	if quests.level(vn) != 2 or quests.hire_cost(vn) != 120 or absf(quests.buy_k(vn) - 0.9) > 0.001:
		errs.append("уровень «Друг»: %d, найм %d, цена ×%.2f" % [quests.level(vn), quests.hire_cost(vn), quests.buy_k(vn)])
	if tr != null:
		hud.trade_npc = tr
		var full := Items.price_of("rifle", 1)
		var disc := hud.trade_buy_price("rifle", 1)
		_log("  винтовка у торговца «%s»: %d → %d" % [vn, full, disc])
		if disc >= full or hud.trade_sell_price("rifle", 1) <= Items.sell_price_of("rifle", 1):
			errs.append("репутация не влияет на цены: %d/%d" % [disc, full])
		hud.trade_npc = null
	# 6. сохранение
	var sd := SaveGame.collect(self)
	var pq: Dictionary = (sd["player"] as Dictionary).get("quests", {})
	if int((pq.get("rep", {}) as Dictionary).get(vn, -1)) != 45 or (pq.get("active", []) as Array).size() != quests.active.size():
		errs.append("задания и репутация не сохраняются")
	var has_comp := false
	for e in sd["actors"]:
		if String(e["t"]) == "comp" and String(e["owner"]) == net.my_name:
			has_comp = true
	if comp != null and not has_comp:
		errs.append("стражник не сохраняется")
	var q2 := Quests.new(self)
	q2.from_dict(quests.to_dict())
	if q2.rep_of(vn) != 45 or q2.active.size() != quests.active.size():
		errs.append("задания не восстанавливаются из словаря")
	if comp != null and not net._spawn_info(comp).has("comp"):
		errs.append("стражник не помечен для гостей")
	# 7. житель: разговор и окно деревни
	var vl: Villager = null
	for a in actors:
		if a is Villager and a.alive and a.state == "wander":
			vl = a
			break
	if vl != null:
		if not vl.is_interactable() or vl.is_captive() or (vl.net_flags() & 8) != 0:
			errs.append("с жителем нельзя поговорить")
		if not prompt_for(vl).contains("Поговорить"):
			errs.append("подсказка жителя: %s" % prompt_for(vl))
	hud.open_village(vill, "Ману")
	if hud.panel != "village" or hud.village_ui.offers_box.get_child_count() < 1 or hud.village_ui.comp_box.get_child_count() < 1:
		errs.append("окно деревни не открылось")
	await _frames(6)
	await _shot("41_village", 960)
	hud.close_panel(true)
	# 8. стражник: идёт следом, догоняет, дерётся, поднимает раненого, стоит по приказу
	# в живом мире (режим скриншотов) рядом бродят волки: стражник бросается в бой и не выполняет проверки — убираем зверей
	for a in actors:
		if is_instance_valid(a) and a is Animal and (a.dist_to(far) < 200.0 or a.dist_to(player.position) < 200.0):
			a.remove()
	actors = actors.filter(func(x): return is_instance_valid(x) and not x.removed)
	if comp != null:
		if comp.faction != "guard" or comp.max_hp != Companion.HP:
			errs.append("стражник: фракция %s, здоровье %.0f" % [comp.faction, comp.max_hp])
		var hp0 := comp.hp
		damage_actor(comp, 50.0, player, Vector3.ZERO)
		if comp.hp != hp0:
			errs.append("игрок ранит своего стражника")
		# ровное открытое место: между стражником и игроком суша и прямая видимость (иначе он обходит препятствие и «уходит»).
		# Ищем точку вокруг деревни и переносим туда игрока
		var gdir := Vector3.ZERO
		var gc := player.position
		for ring: float in [0.0, 30.0, 60.0, 90.0]:
			for ai2 in (1 if ring == 0.0 else 8):
				var ang := float(ai2) * TAU / 8.0
				var gc0 := player.position + Vector3(cos(ang), 0, sin(ang)) * ring
				var ghc := world.h(gc0.x, gc0.z)
				if ghc < 1.5 or _near_cave(gc0.x, gc0.z, 22.0):
					continue
				var gpe := Vector3(gc0.x, ghc + 0.8, gc0.z)
				for dv: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0.7, 0, 0.7), Vector3(-0.7, 0, -0.7), Vector3(0.7, 0, -0.7), Vector3(-0.7, 0, 0.7)]:
					var ok_g := true
					for r: float in [3.0, 6.0, 9.0, 12.0, 15.0, 18.0]:
						var gq: Vector3 = gc0 + dv * r
						if world.h(gq.x, gq.z) < 1.0 or absf(world.h(gq.x, gq.z) - ghc) > 2.5:
							ok_g = false
					var g18: Vector3 = gc0 + dv * 18.0
					if ok_g and line_of_sight(gpe, Vector3(g18.x, world.h(g18.x, g18.z) + 0.8, g18.z)) and line_of_sight(gpe + Vector3(0, -0.5, 0), Vector3(g18.x, world.h(g18.x, g18.z) + 0.3, g18.z)):
						gdir = dv
						gc = Vector3(gc0.x, ghc, gc0.z)
						break
				if gdir != Vector3.ZERO:
					break
			if gdir != Vector3.ZERO:
				break
		if gdir == Vector3.ZERO:
			gdir = Vector3(1, 0, 0)
		player.position = gc + Vector3(0, 0.3, 0)
		player.velocity = Vector3.ZERO
		await _sim(0.2)
		_log("  стражник: проверка на месте %s, сторона %s" % [str(gc), str(gdir)])
		comp.position = player.position + gdir * 18.0
		comp.position.y = world.h(comp.position.x, comp.position.z) + 0.1
		comp.target = null
		comp.alert_t = 0.0
		var d0 := comp.dist_to(player.position)
		for i in 150:
			comp.tick(0.05)
			await get_tree().physics_frame
		var d1 := comp.dist_to(player.position)
		_log("  стражник: до хозяина %.1f → %.1f м (цель %s, режим %s)" % [d0, d1, str(comp.target.kind) if Actor.ok(comp.target) else "нет", comp.mode])
		if d1 > d0 - 3.0:
			errs.append("стражник не идёт за хозяином: %.1f → %.1f м" % [d0, d1])
		# отстал — появляется рядом
		comp.position = far + Vector3(150, 0, 0)
		comp.think = 0.0
		comp.tick(0.05)
		if comp.dist_to(player.position) > 6.0:
			errs.append("стражник не догоняет издалека: %.1f м" % comp.dist_to(player.position))
		# бой: мертвец рядом
		var zt := Zombie.new()
		zt.setup_zombie(self, comp.position + Vector3(4, 0, 2), 1)
		zt.state = "hunt"
		zt.y_offset = 0.0
		zt.collision_layer = 2
		actors.append(zt)
		var zhp := zt.hp
		var zhit := 0.0
		# в режиме скриншотов днём мертвец может сгореть на солнце и исчезнуть — проверяем, что узел ещё жив
		for i in 160:
			if not is_instance_valid(zt) or not zt.alive:
				break
			comp.tick(0.05)
			zt.tick(0.05)
			zhit = maxf(zhit, zhp - zt.hp)
			await get_tree().physics_frame
		var zok := is_instance_valid(zt)
		var zalive := zok and zt.alive
		_log("  бой стражника: зомби %s, урон %.0f/%.0f" % ["жив" if zalive else ("убит" if zok else "исчез"), zhit, zhp])
		if zalive and zt.hp >= zhp:
			errs.append("стражник не бьёт мертвеца")
		if zalive:
			damage_actor(zt, 99999.0, null, Vector3.ZERO)
		if not zok:
			actors = actors.filter(func(x): return is_instance_valid(x))
		# раненый хозяин; забредшие враги рядом отвлекают стражника в бой (живой мир) — убираем их, проверяем именно подъём
		for a in actors:
			if is_instance_valid(a) and a != comp and not a.removed and a.alive and String(a.faction) in ["zombie", "bandit", "animal"] and a.dist_to(player.position) < 60.0:
				a.remove()
		actors = actors.filter(func(x): return is_instance_valid(x) and not x.removed)
		player.hp = 100.0
		player.go_down()
		if not has_rescuer():
			errs.append("стражник не считается спасателем")
		comp.position = player.position + gdir * 3.0
		comp.position.y = world.h(comp.position.x, comp.position.z) + 0.1
		comp.target = null
		comp.alert_t = 0.0
		for i in 300:
			if not player.downed:
				break
			# забредший мертвец или бандит отвлекает стражника — проверяем именно подъём хозяина
			comp.target = null
			comp.alert_t = 0.0
			comp.tick(0.05)
			await get_tree().physics_frame
		if player.downed:
			errs.append("стражник не поднял раненого хозяина (до него %.1f м, по высоте %.1f, цель %s, подъём %.1f с)" % [comp.dist_to(player.position), comp.position.y - player.position.y,
				str(comp.target.kind) if Actor.ok(comp.target) else "нет", float(comp.revive_t)])
			player.get_up(Player.DOWN_HP, "")
		player.hp = 100000.0
		player.downs = 0
		# «стой здесь»
		comp.order()
		var sp := comp.stay_pos
		player.position = far + Vector3(-20, 0, 0)
		player.position.y = world.h(player.position.x, player.position.z) + 0.3
		for i in 60:
			comp.tick(0.05)
			await get_tree().physics_frame
		if comp.mode != "stay" or comp.dist_to(sp) > 2.0 or (comp.net_flags() & 16) == 0:
			errs.append("стражник не стоит по приказу (%.1f м от места)" % comp.dist_to(sp))
		if not prompt_for(comp).contains("за мной"):
			errs.append("подсказка стражника: %s" % prompt_for(comp))
		comp.order()
		# гибель
		damage_actor(comp, 99999.0, null, Vector3.ZERO)
		if companion_of(net.my_name) != null:
			errs.append("погибший стражник остался в строю")
	# уборка
	for a in actors:
		if is_instance_valid(a) and a is Companion:
			a.remove()
	actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
	quests = keep_q
	hour = keep_hour
	day = keep_day
	player.position = keep_pos
	player.velocity = Vector3.ZERO
	player.hp = 100000.0
	for e in errs:
		_log("V16 ERR: " + str(e))
	_log("v0.16: ошибок %d" % errs.size())
	return errs.is_empty()

## v0.11: сцены монументов для редактора — перенос в сцену, сохранение, правка и сборка по ней
func _test_v11() -> bool:
	var errs: Array = []
	# 1. у каждого монумента есть своя сцена, и пустая сцена ничего не меняет
	for t in MonumentScene.TYPES:
		var path: String = MonumentScene.DIR + String(t) + ".tscn"
		var ps := load(path) as PackedScene
		if ps == null:
			errs.append("нет сцены " + path)
			continue
		var inst := ps.instantiate()
		if not (inst is MonumentScene) or String((inst as MonumentScene).monument_type) != String(t):
			errs.append("сцена %s: не MonumentScene или не тот тип" % path)
		inst.free()
	# 2. ящики и фонари в сцену — для всех монументов (так работает кнопка в редакторе)
	for t in MonumentScene.TYPES:
		var ms := MonumentScene.new()
		ms.monument_type = String(t)
		ms.bake_crates()
		var cr := ms.get_node_or_null("Crates")
		var nc := cr.get_child_count() if cr != null else 0
		if nc == 0:
			errs.append("%s: ящики не перенеслись в сцену" % t)
		ms.free()
	# 3. весь военный блокпост в сцену, правка, сохранение в .tscn и сборка по нему
	var holder := Node3D.new()
	holder.position = Vector3(0, -500, 0)
	game3d.add_child(holder)
	var ref: Array = _stub_monument("military", null, holder)
	var rm: Monuments = ref[0]
	var rw = ref[1]
	var ref_shapes: int = rm.body.get_child_count()
	var ref_verts := _mesh_verts(rm.root)
	var rconts := _conts(rw.interactables)
	var ms2 := MonumentScene.new()
	ms2.monument_type = "military"
	ms2.bake_all()
	var geo := ms2.get_node("Geometry")
	var crates := ms2.get_node("Crates")
	_log("сцена монумента: деталей %d, ящиков %d, фонарей %d (в коде: ящиков %d, фонарей %d, коллизий %d, вершин %d)" % [geo.get_child_count(), crates.get_child_count(),
		ms2.get_node("Lamps").get_child_count(), rconts.size(), rw.lamps.size(), ref_shapes, ref_verts])
	if crates.get_child_count() != rconts.size():
		errs.append("ящиков в сцене %d, в коде %d" % [crates.get_child_count(), rconts.size()])
	if ms2.get_node("Lamps").get_child_count() != rw.lamps.size():
		errs.append("фонарей в сцене %d, в коде %d" % [ms2.get_node("Lamps").get_child_count(), rw.lamps.size()])
	# правка: сдвинуть первый ящик, удалить одну твёрдую деталь, добавить свою коробку
	var c0 := crates.get_child(0) as Node3D
	c0.position += Vector3(3.0, 0, 0)
	var removed := ""
	for g in geo.get_children():
		if g is MeshInstance3D and g.get_meta("collide", false) and (g as MeshInstance3D).mesh is BoxMesh:
			removed = String(g.name)
			geo.remove_child(g)
			g.free()
			break
	var mine := MeshInstance3D.new()
	mine.name = "MyBox"
	mine.mesh = Models.box(Vector3(1, 1, 1))
	mine.position = Vector3(0, 5, 0)
	ms2.add_child(mine)
	mine.owner = ms2
	ms2.strip_materials()
	var packed := PackedScene.new()
	var perr := packed.pack(ms2)
	var path2 := "user://test_monument.tscn"
	var serr := ResourceSaver.save(packed, path2)
	var txt := FileAccess.get_file_as_string(path2)
	_log("сцена монумента сохранена: %d КБ (pack %d, save %d), удалена деталь %s" % [txt.length() / 1024, perr, serr, removed])
	if perr != OK or serr != OK:
		errs.append("сцена не сохраняется: %d / %d" % [perr, serr])
	if txt.contains("Image") or txt.length() > 6 * 1024 * 1024:
		errs.append("в сцену попали текстуры или она слишком большая (%d КБ)" % (txt.length() / 1024))
	ms2.free()
	var loaded := ResourceLoader.load(path2, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if loaded == null:
		errs.append("сохранённая сцена не загружается")
	else:
		var lay := loaded.instantiate()
		var got: Array = _stub_monument("military", lay, holder)
		var bm: Monuments = got[0]
		var bw = got[1]
		var shapes: int = bm.body.get_child_count()
		for e in bm.extra_nodes:
			if e is StaticBody3D:
				shapes += (e as Node).get_child_count()
		var verts := _mesh_verts(bm.root)
		var bconts := _conts(bw.interactables)
		_log("по сцене: коллизий %d (в коде %d), вершин %d (в коде %d), ящиков %d, фонарей %d, своих узлов %d" % [shapes, ref_shapes, verts, ref_verts, bconts.size(), bw.lamps.size(), bm.extra_nodes.size()])
		if shapes != ref_shapes - 1:
			errs.append("коллизий по сцене %d, ожидалось %d" % [shapes, ref_shapes - 1])
		if verts >= ref_verts or verts < ref_verts * 0.95:
			errs.append("вершин по сцене %d при %d в коде" % [verts, ref_verts])
		if bconts.size() != rconts.size() or bw.lamps.size() != rw.lamps.size() or bw.interactables.size() != rw.interactables.size():
			errs.append("ящиков/фонарей по сцене %d/%d" % [bconts.size(), bw.lamps.size()])
		elif ((bconts[0]["pos"] as Vector3) - (rconts[0]["pos"] as Vector3) - Vector3(3, 0, 0)).length() > 0.05:
			errs.append("сдвинутый ящик не на месте: %s vs %s" % [str(bconts[0]["pos"]), str(rconts[0]["pos"])])
		if bm.root.get_node_or_null("MyBox") == null:
			errs.append("своя коробка из сцены не добавилась")
		# материалы восстановились по метаданным: у слитого меша есть текстуры
		var textured := 0
		for c in bm.root.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh is ArrayMesh:
				var am := (c as MeshInstance3D).mesh as ArrayMesh
				for si in am.get_surface_count():
					var sm := am.surface_get_material(si) as StandardMaterial3D
					if sm != null and sm.albedo_texture != null:
						textured += 1
		if textured == 0:
			errs.append("у монумента по сцене пропали текстуры")
		# игра берёт сцену из scenes/monuments (здесь — подменённую)
		MonumentScene.set_override("military", loaded)
		var via := MonumentScene.instance_for("military")
		if via == null or not MonumentScene.has_part(via, "Geometry"):
			errs.append("instance_for не видит сцену")
		if via != null:
			via.free()
		MonumentScene.set_override("military", null)
		lay.free()
	# 4. предпросмотр, как в редакторе: код строит то, чего нет в сцене
	var ms3 := MonumentScene.new()
	ms3.monument_type = "lighthouse"
	holder.add_child(ms3)
	ms3.refresh_preview()
	var pv := ms3.get_node_or_null("_Preview")
	if pv == null or pv.find_children("*", "MeshInstance3D", true, false).is_empty():
		errs.append("предпросмотр маяка пуст")
	ms3.bake_all()
	ms3.refresh_preview()
	pv = ms3.get_node_or_null("_Preview")
	for c in pv.get_children():
		for mi in c.get_children():
			if mi is MeshInstance3D and (mi as MeshInstance3D).mesh is ArrayMesh:
				errs.append("после переноса в сцену предпросмотр дублирует геометрию")
				break
	holder.queue_free()
	await get_tree().process_frame
	if errs.is_empty():
		_log("v0.11 (сцены монументов): OK")
		return true
	_log("V11 ошибки: " + "; ".join(errs))
	return false

## Скриншоты добычи: падающее дерево и мелочь на земле
## Обзор монументов для проверки (CI, --mon-only): 4 угла сверху, вид сверху и 3 снимка с земли
func _mon_review() -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	player.alive = true
	player.hp = 100000.0
	hour = 12.5
	hud.visible = false
	player.set_physics_process(false)
	if player.vm != null:
		player.vm.visible = false
	var done := {}
	for m in world.monuments:
		var tp := String(m["type"])
		if tp == "loose":
			continue
		var key := tp + ("_fish" if m.get("fishing", false) else "")
		# 0.24: у деревень свой стиль — на обзор каждая (палмовая, лесная, степная, рыбацкая)
		if tp == "village" and not m.get("fishing", false):
			var vn := String(m.get("villageName", ""))
			key = "village_" + ("palm" if vn.find("Пальм") >= 0 else ("steppe" if vn.find("Степн") >= 0 else "forest"))
		if done.has(key) or (not mon_types.is_empty() and not mon_types.has(key)):
			continue
		done[key] = true
		# NPC монумента не загораживают вид
		for a in actors:
			if is_instance_valid(a) and Vector2(a.position.x - float(m["x"]), a.position.z - float(m["z"])).length() < float(m["r"]) + 10.0:
				a.visible = false
		var r := float(m["r"])
		var views := [
			[Vector3(r * 0.9, r * 0.6, r * 0.9), Vector3(0, 1, 0)], [Vector3(-r * 0.9, r * 0.6, -r * 0.9), Vector3(0, 1, 0)],
			[Vector3(0.5, r * 1.5, 1.0), Vector3(0, 0, 0)],
		]
		# виды изнутри, которые задал сам монумент (Monuments.view): лестницы, комнаты за дверями
		for v in m.get("views", []):
			views.append(v)
		var i := 0
		for v in views:
			await _mon_shot_at(m, v[0], v[1], "m_%s_%d" % [key, i], 800)
			i += 1
	hud.visible = true

## Скриншоты монументов с высоты под углом (+ деревня рыбаков со стороны моря и ночью)
func _mon_shot_at(m: Dictionary, local_eye: Vector3, local_target: Vector3, name: String, width: int = 640) -> void:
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
	await _shot(name, width)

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
	# островки (0.20): издали с моря и вблизи у тайника
	for i in world.islets.size():
		var im: Dictionary = world.islets[i]
		var ir := float(im["r"])
		await _mon_shot_at(im, Vector3(ir * 1.9, 9.0, ir * 1.9), Vector3(0, 1.0, 0), "%d_islet_%d" % [n, i])
		n += 1
		await _mon_shot_at(im, Vector3(-4.5, 2.0, 5.5), Vector3(0.5, 0.6, 0), "%d_islet_%d_close" % [n, i])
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

## Скриншоты: раз в 30 с пишем, чем занят мир — чтобы по логу CI было видно, где медленно
var _beat_at := 0
func _shots_beat() -> void:
	var now := Time.get_ticks_msec()
	if now < _beat_at:
		return
	_beat_at = now + 30000
	var pp := player.position
	print("[diag] %d с: %d к/с, игрок (%.0f, %.0f, %.0f) биом %d, NPC %d, стрел летит %d / торчит %d, объектов %d" % [now / 1000,
		Engine.get_frames_per_second(), pp.x, pp.y, pp.z, world.terrain.biome(pp.x, pp.z), actors.size(), arrows.flying.size(), arrows.stuck.size(), world.interactables.size()])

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
		hud._menu_card("net")
		await _frames(10)
		await _shot("00_net")
		hud._menu_card("load")
		await _frames(10)
		await _shot("00_load")
		hud._menu_card("new")
	start_game()

## Снимок: так выглядит другой игрок в сетевой игре
func _net_shot() -> void:
	if shots_dir == "":
		return
	var old_pos := player.position
	for t in 200:
		var x := randf_range(-250.0, 250.0)
		var z := randf_range(-250.0, 250.0)
		var hh := world.h(x, z)
		if hh > 3.0 and hh < 25.0 and world.near_monument(x, z, 25.0).is_empty() and not _near_cave(x, z, 20.0) and absf(world.h(x + 6.0, z) - hh) < 1.0 and absf(world.h(x, z - 6.0) - hh) < 1.0:
			player.position = Vector3(x, hh + 0.1, z)
			break
	player.yaw = 0.0
	world.player_pos = player.position
	world.update(0.016, elapsed, sky.daylight, true)
	var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var side := Vector3(fwd.z, 0, -fwd.x)
	var made: Array = []
	for e in [[4.5, -0.9, "Друг", "rifle"], [6.0, 1.3, "Сосед", "hatchet"]]:
		var at: Vector3 = player.position + fwd * float(e[0]) + side * float(e[1])
		at.y = world.h(at.x, at.z)
		var np := NetPlayer.new()
		np.setup_net(self, 90 + made.size(), String(e[2]), at)
		np.apply_state(at, atan2(-fwd.x, -fwd.z) + float(e[1]) * 0.2, 0.0, 1 | (4 if e[3] == "rifle" else 0), String(e[3]))
		made.append(np)
	for i in 6:
		for np in made:
			np.net_tick(1.0 / 60.0)
		await get_tree().process_frame
	var c: Vector3 = (made[0] as NetPlayer).chest_pos()
	_look_at(c + Vector3(0, -0.2, 0))
	await _frames(10)
	await _shot("11_netplayer")
	# ночью у соседа в руке горящий факел: пламя и свет видны со стороны
	var keep_h := hour
	hour = 22.5
	var nb := made[1] as NetPlayer
	nb.apply_state(nb.position, nb.rotation.y, 1.5, 1, "torch")
	for i in 20:
		nb.net_tick(1.0 / 60.0)
		await get_tree().process_frame
	_look_at(nb.chest_pos() + Vector3(0, 0.1, 0))
	await _frames(10)
	await _shot("47_net_torch")
	hour = keep_h
	for np in made:
		np.queue_free()
	player.position = old_pos

# ---------------- автотест сети (CI): два процесса — хозяин и клиент ----------------
var _nt_fail: Array = []

func _nt(msg: String) -> void:
	print("[autotest] [сеть-%s] %s" % [net_test, msg])

func _nt_check(ok: bool, what: String) -> void:
	_nt(("OK: " if ok else "ОШИБКА: ") + what)
	if not ok:
		_nt_fail.append(what)

func _nt_wait(cond: Callable, timeout: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > int(timeout * 1000.0):
			return false
		await get_tree().create_timer(0.1).timeout
	return true

## 0.27: чат, команда, урон по своим, жесты для зашедших позже — со стороны гостя
func _net_test_team(host_p) -> void:
	# чат: гость пишет — хозяин получает, гостю приходит эхо
	net.send_chat("Привет, хозяин", false)
	await get_tree().create_timer(0.6).timeout
	var cl: Variant = await _nt_ask("chat_last")
	_nt_check(String(cl) == "Гость: Привет, хозяин", "хозяин получил сообщение чата (%s)" % str(cl))
	var echo := String(hud.chat_ui.history.back()) if not hud.chat_ui.history.is_empty() else ""
	_nt_check(echo == "Гость: Привет, хозяин", "гостю вернулось своё сообщение (%s)" % echo)
	# хозяин пишет — у гостя строка и облачко над хозяином
	await _nt_ask("host_chat")
	var got: bool = await _nt_wait(func(): return not hud.chat_ui.history.is_empty() and String(hud.chat_ui.history.back()) == "Хозяин: Привет, гость", 3.0)
	_nt_check(got, "гость получил сообщение хозяина")
	_nt_check(host_p != null and is_instance_valid(host_p) and host_p.bubble != null and host_p.bubble.visible and host_p.bubble.text == "Привет, гость", "над хозяином облачко с репликой")
	# команда: гость зовёт хозяина, хозяин принимает
	net.team_request("invite", "Хозяин")
	await get_tree().create_timer(0.6).timeout
	var ht: Variant = await _nt_ask("accept_invite")
	_nt_check(ht is int and int(ht) != 0, "хозяин принял приглашение в команду (%s)" % str(ht))
	var teamed: bool = await _nt_wait(func(): return net.allies("Гость", "Хозяин") and net.team_of("Гость") != 0, 3.0)
	_nt_check(teamed, "гость и хозяин в одной команде (%s)" % str(net.teams))
	await get_tree().create_timer(0.5).timeout
	var lbl := String(host_p.label.text) if host_p != null and is_instance_valid(host_p) else ""
	_nt_check(lbl.contains("%"), "над товарищем имя и здоровье (%s)" % lbl)
	var tm := net.team_marks()
	_nt_check(tm.size() == 1 and String(tm[0]["shape"]) == "mate", "товарищ на карте и компасе (%d)" % tm.size())
	# урона по своим нет: хозяин бьёт гостя
	player.hurt_t = 0.0
	var hp0 := float(player.hp)
	await _nt_ask("hit_me", 30)
	await get_tree().create_timer(0.8).timeout
	_nt_check(float(player.hp) > hp0 - 2.0, "товарищ по команде не ранит (hp %.0f → %.0f)" % [hp0, float(player.hp)])
	# сообщение команде доходит до хозяина с пометкой
	net.send_chat("тайна", true)
	await get_tree().create_timer(0.6).timeout
	var cl2: Variant = await _nt_ask("chat_last")
	_nt_check(String(cl2) == "(команде) Гость: тайна", "сообщение команде (%s)" % str(cl2))
	# жест-поза держится и хозяин знает её для тех, кто зайдёт позже
	player.velocity = Vector3.ZERO
	var sat := player.play_gesture("sit_ground")
	_nt_check(sat, "гость сел на землю")
	await get_tree().create_timer(1.0).timeout
	var gs: Variant = await _nt_ask("gest_states")
	_nt_check(String(gs) == "sit_ground", "хозяин отдаст позу гостя зашедшим позже (%s)" % str(gs))
	player.stop_gesture()
	# выход из команды: одному в команде не остаться — команда распадается
	net.team_request("leave")
	var left: bool = await _nt_wait(func(): return net.team_of("Гость") == 0 and net.team_of("Хозяин") == 0, 3.0)
	_nt_check(left, "гость вышел из команды, команда распалась (%s)" % str(net.teams))

## 0.28: гость ставит мотоцикл и едет — хозяин видит водителя, машину в пути и сидящую куклу
func _net_test_vehicle() -> void:
	var lane := _vehicle_lane(player.position)
	if lane.is_empty():
		_nt("нет ровной дороги — проверка мотоцикла пропущена")
		return
	var keep_p := player.position
	var lp: Vector3 = lane["pos"]
	var lr: float = lane["rot"]
	player.position = lp + Basis(Vector3.UP, lr) * Vector3(3.0, 0.3, 0)
	player.velocity = Vector3.ZERO
	var placed := place_deploy("motorbike", lp, lr)
	var got: bool = await _nt_wait(func(): return deploys.size() == 1 and String(deploys[0]["kind"]) == "motorbike", 5.0)
	_nt_check(placed and got, "мотоцикл появился у гостя")
	if not got:
		player.position = keep_p
		return
	var bike: Dictionary = deploys[0]
	player.give("gasoline", 2, true)
	_nt_check(player.mount(bike), "гость сел на мотоцикл")
	var b0: Vector3 = bike["base"]
	Input.action_press("move_forward")
	for i in 150:
		player.tick(1.0 / 60.0, true)
	Input.action_release("move_forward")
	Input.action_press("jump")
	for i in 90:
		player.tick(1.0 / 60.0, true)
	Input.action_release("jump")
	player.boat_speed = 0.0
	net.send_boat(bike, true)
	var moved := Vector2((bike["base"] as Vector3).x - b0.x, (bike["base"] as Vector3).z - b0.z).length()
	_nt_check(moved > 8.0, "гость проехал %.1f м" % moved)
	await get_tree().create_timer(1.2).timeout
	var hv: Variant = await _nt_ask("veh")
	var ok_h: bool = hv is Array and (hv as Array).size() == 3 and String(hv[0]) == "Гость" and (hv[1] as Vector3).distance_to(bike["base"]) < 3.0 and bool(hv[2])
	_nt_check(ok_h, "хозяин видит гостя за рулём там же, кукла сидит (%s)" % str(hv))
	player.leave_boat()
	await get_tree().create_timer(1.0).timeout
	var hv2: Variant = await _nt_ask("veh")
	_nt_check(hv2 is Array and String(hv2[0]) == "" and not bool(hv2[2]), "гость слез — у хозяина мотоцикл свободен (%s)" % str(hv2))
	pickup_deploy(bike)
	var gone: bool = await _nt_wait(func(): return deploys.is_empty(), 4.0)
	_nt_check(gone and player.count("motorbike") >= 1, "мотоцикл забран обратно")
	player.position = keep_p
	player.velocity = Vector3.ZERO

func _net_test_look() -> void:
	var nl_host: Variant = await _nt_ask("host_look")
	var nl_p = net.puppets.get(1)
	var nl_seen := "нет"
	if nl_p != null and is_instance_valid(nl_p):
		var nl_lk: Dictionary = nl_p.model.look
		nl_seen = "%s|%s|%s" % [String(nl_lk.get("hairstyle", "")), String(nl_lk.get("glasses", "")), String(nl_lk.get("head", ""))]
	_nt_check(nl_host != null and String(nl_host) == nl_seen, "внешность хозяина на его кукле у гостя: %s (у хозяина %s)" % [nl_seen, str(nl_host)])
	var nl_new := my_look().duplicate()
	nl_new["hair"] = "mohawk"
	nl_new["glasses"] = "round"
	nl_new["head"] = "none"
	set_look(nl_new, true)
	var nl_ok := false
	var nl_got: Variant = null
	for i in 10:
		await get_tree().create_timer(0.4).timeout
		nl_got = await _nt_ask("puppet_look")
		if String(nl_got) == "mohawk|round|none":
			nl_ok = true
			break
	_nt_check(nl_ok, "новую внешность гостя (как после зеркала) видит хозяин: %s" % str(nl_got))

func _net_test_altar() -> void:
	var nt_pz := {}
	for c in world.caves:
		if c.has("puzzle"):
			nt_pz = c["puzzle"]
	_nt_check(not nt_pz.is_empty(), "у гостя есть алтарь с жаровнями")
	if nt_pz.is_empty():
		return
	var nt_alt: Dictionary = nt_pz["alt"]
	var nt_order: Array = nt_pz["order"]
	var nt_by := {}
	for b in nt_pz["braz"]:
		nt_by[int(b["sym"])] = b
	var nt_keep_w: String = player.weapon
	player.weapon = "torch"
	# сначала ошибка: жаровня не по порядку — у хозяина всё гаснет
	Caves.use_brazier(self, nt_by[int(nt_order[1])])
	await get_tree().create_timer(0.8).timeout
	var nt_a0: Variant = await _nt_ask("altar")
	_nt_check(String(nt_a0) == "true|0", "ошибка в порядке жаровен у хозяина всё погасила (%s)" % str(nt_a0))
	# первая верная — горит у хозяина и у гостя
	Caves.use_brazier(self, nt_by[int(nt_order[0])])
	var nt_lit: bool = await _nt_wait(func(): return bool(nt_by[int(nt_order[0])]["lit"]), 4.0)
	var nt_a1: Variant = await _nt_ask("altar")
	_nt_check(nt_lit and String(nt_a1) == "true|1", "первая жаровня горит у гостя (%s) и у хозяина (%s)" % [nt_lit, str(nt_a1)])
	Caves.use_brazier(self, nt_by[int(nt_order[1])])
	await get_tree().create_timer(0.4).timeout
	Caves.use_brazier(self, nt_by[int(nt_order[2])])
	var nt_open: bool = await _nt_wait(func(): return not bool(nt_alt["sealed"]), 5.0)
	var nt_a2: Variant = await _nt_ask("altar")
	_nt_check(nt_open and String(nt_a2).begins_with("false"), "алтарь открылся у гостя (%s) и у хозяина (%s)" % [nt_open, str(nt_a2)])
	var nt_all := true
	for b in nt_pz["braz"]:
		nt_all = nt_all and bool(b["lit"])
	_nt_check(nt_all, "у гостя горят все три жаровни")
	player.weapon = nt_keep_w

# ---------------- 0.36: редактор персонажа ----------------
## Подпись модели: число вершин и «сумма» их положений — разные детали дают разные подписи
func _v36_sig(lk: Dictionary) -> String:
	var h := Humanoid.new()
	h.app = lk
	h.build("player", "")
	var n := 0
	var acc := 0.0
	for mi in h.meshes:
		var am := mi.mesh as ArrayMesh
		if am == null:
			continue
		for si in am.get_surface_count():
			var vv: PackedVector3Array = am.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
			n += vv.size()
			for v in vv:
				acc += v.x * 1.3 + v.y * 2.1 + v.z * 3.7
	var sc: float = h.body.scale.y
	h.free()
	return "%d:%.4f:%.3f" % [n, acc, sc]

func _test_v360() -> bool:
	var errs: Array = []
	_log("V36: редактор персонажа")
	var v36_keep := my_look().duplicate()
	var v36_keep_set: Dictionary = (settings.get("look", {}) as Dictionary).duplicate()
	# 1. внешность из любого словаря — только допустимые значения; случайная — уже правильная; переживает JSON
	var v36_bad := Appearance.clean({"hair": "кринж", "skin": 99, "height": -50, "fem": "да", "glasses": 5, "hat_c": 2.0})
	if String(v36_bad["hair"]) != "short" or int(v36_bad["skin"]) != Appearance.SKINS.size() - 1 or int(v36_bad["height"]) != -3 \
			or bool(v36_bad["fem"]) or String(v36_bad["glasses"]) != "none" or int(v36_bad["hat_c"]) != 2:
		errs.append("clean пропустил мусор: %s" % str(v36_bad))
	var v36_rng := RandomNumberGenerator.new()
	v36_rng.seed = 36
	var v36_var := {}
	for i in 40:
		var v36_r := Appearance.random(v36_rng)
		if str(Appearance.clean(v36_r)) != str(v36_r):
			errs.append("случайная внешность неправильная: %s" % str(v36_r))
			break
		var v36_js: Variant = JSON.parse_string(JSON.stringify(v36_r))
		if str(Appearance.clean(v36_js)) != str(v36_r):
			errs.append("внешность не пережила JSON: %s → %s" % [str(v36_r), str(Appearance.clean(v36_js))])
			break
		v36_var[String(v36_r["hair"])] = true
	if v36_var.size() < 5:
		errs.append("случайные причёски однообразны: %s" % str(v36_var.keys()))
	# 2. каждый вариант каждой настройки меняет модель (и все варианты различимы)
	var v36_base := Appearance.defaults()
	v36_base["head"] = "none"
	v36_base["sleeves"] = "short"
	var v36_total := 0
	for key in Appearance.OPTS:
		var v36_sigs := {}
		for id in Appearance.ids(key):
			var v36_lk := v36_base.duplicate()
			v36_lk[key] = id
			var v36_s := _v36_sig(v36_lk)
			if v36_sigs.has(v36_s):
				errs.append("%s: «%s» выглядит так же, как «%s»" % [key, id, v36_sigs[v36_s]])
			v36_sigs[v36_s] = id
			v36_total += 1
	for key in ["freckles", "fem"]:
		var v36_a := v36_base.duplicate()
		var v36_b := v36_base.duplicate()
		v36_b[key] = true
		if _v36_sig(v36_a) == _v36_sig(v36_b):
			errs.append("%s: модель не меняется" % key)
	var v36_lo := v36_base.duplicate()
	v36_lo["height"] = -3
	var v36_hi := v36_base.duplicate()
	v36_hi["height"] = 3
	var v36_hl := Humanoid.new()
	v36_hl.app = v36_lo
	v36_hl.build("player", "")
	var v36_hh := Humanoid.new()
	v36_hh.app = v36_hi
	v36_hh.build("player", "")
	_log("V36: вариантов проверено %d; рост %.3f…%.3f" % [v36_total, v36_hl.body.scale.y, v36_hh.body.scale.y])
	if v36_hh.body.scale.y - v36_hl.body.scale.y < 0.1:
		errs.append("рост почти не меняется: %.3f…%.3f" % [v36_hl.body.scale.y, v36_hh.body.scale.y])
	v36_hl.free()
	v36_hh.free()
	# NPC без внешности — по-прежнему случайные
	var v36_np := Humanoid.new()
	v36_np.build("villager", "")
	if v36_np.look.has("glasses"):
		errs.append("у жителя появились детали из редактора")
	v36_np.free()
	# 3. редактор у зеркала: варианты, позы, эмоции, камера, «Готово»
	var v36_md := spawn_deploy_local("mirror", player.position + Vector3(1.6, 0, 0), 0.0)
	if not Items.ITEMS.has("mirror") or not Crafting.RECIPES.has("mirror") or not Icons.has("mirror"):
		errs.append("зеркало: нет предмета, рецепта или иконки")
	if not prompt_for(v36_md).contains("Зеркало"):
		errs.append("у зеркала нет подсказки: «%s»" % prompt_for(v36_md))
	interact_with(v36_md)
	if hud.panel != "char" or hud.char_ui.mode != "mirror" or hud.char_ui.model == null:
		errs.append("зеркало не открыло редактор (панель «%s»)" % hud.panel)
	else:
		var ce: CharEditor = hud.char_ui
		ce.set_opt("hair", "mohawk")
		ce.set_opt("glasses", "round")
		ce.set_opt("head", "none")
		ce.set_opt("paint", "stripes")
		ce.set_opt("skin", 5)
		var v36_rows := 0
		for key in ce.rows:
			v36_rows += (ce.rows[key] as Dictionary).size()
		var v36_mlk: Dictionary = ce.model.look
		_log("V36: в редакторе кнопок %d, ползунков %d; модель %s" % [v36_rows, ce.sliders.size(), str(v36_mlk)])
		if String(v36_mlk["hairstyle"]) != "mohawk" or String(v36_mlk["glasses"]) != "round" or String(v36_mlk["paint"]) != "stripes":
			errs.append("редактор не применил варианты: %s" % str(v36_mlk))
		if not (ce.rows["hair"]["mohawk"] as Button).button_pressed or (ce.rows["hair"]["short"] as Button).button_pressed:
			errs.append("кнопки не показывают выбор")
		for ps in ["walk", "run", "crouch", "sit", "normal"]:
			ce.set_pose(ps)
			for i in 5:
				ce.tick_view(0.1)
		ce.play_emote("wave")
		ce.tick_view(0.1)
		if String(ce.model.gesture) != "wave":
			errs.append("эмоция в редакторе не играет")
		ce.set_zoom(1.0)
		for i in 40:
			ce.tick_view(0.05)
		var v36_face_d := ce.cam.position.distance_to(Vector3(0, 1.75, 0))
		if v36_face_d > 1.6:
			errs.append("камера не приблизилась к лицу: %.2f м" % v36_face_d)
		ce.set_zoom(0.0)
		for i in 40:
			ce.tick_view(0.05)
		if shots_dir != "":
			ce.yaw = 0.45
			await _frames(8)
			await _shot("36_editor", 800)
			ce.set_zoom(1.0)
			for i in 40:
				ce.tick_view(0.05)
			await _frames(8)
			await _shot("36_face", 800)
			ce.set_zoom(0.0)
		ce.confirm()
		if hud.panel != "" or String(my_look()["hair"]) != "mohawk" or String((settings["look"] as Dictionary).get("hair", "")) != "mohawk":
			errs.append("«Готово» не сохранило внешность (панель «%s», %s)" % [hud.panel, str(my_look())])
		player._ensure_self_body()
		if String(player.self_body.look.get("hairstyle", "")) != "mohawk":
			errs.append("своё тело не сменило внешность: %s" % str(player.self_body.look))
		if not ViewModel.skin_c.is_equal_approx(Appearance.color(my_look(), "skin")):
			errs.append("руки от первого лица не сменили цвет кожи")
		var v36_sv: Dictionary = SaveGame.collect(self)
		if String((v36_sv["player"] as Dictionary).get("look", {}).get("hair", "")) != "mohawk":
			errs.append("внешность не попала в сохранение")
		# «Отмена» ничего не меняет
		hud.open_char("mirror")
		hud.char_ui.set_opt("hair", "bald")
		hud.char_ui.cancel()
		if hud.panel != "" or String(my_look()["hair"]) != "mohawk":
			errs.append("«Отмена» изменила внешность")
	hud.close_panel(true)
	if shots_dir != "":
		# четверо случайных выживших и зеркало — как они выглядят в мире днём
		var v36_hour := hour
		hour = 11.0
		sky.update(hour)
		var v36_p := player.position
		var v36_figs: Array = []
		var v36_r2 := RandomNumberGenerator.new()
		v36_r2.seed = 2036
		for i in 4:
			var fx_ := v36_p.x - 1.8 + float(i) * 1.2
			var fz_ := v36_p.z - 3.6
			var fh := Humanoid.new()
			fh.app = Appearance.random(v36_r2)
			fh.build("player", "")
			game3d.add_child(fh)
			fh.position = Vector3(fx_, world.h(fx_, fz_), fz_)
			fh.rotation.y = 0.25 - 0.17 * float(i)
			fh.animate(0.0, 0.0, "normal", 0.0, 0.0, false)
			v36_figs.append(fh)
		_look_at(Vector3(v36_p.x, world.h(v36_p.x, v36_p.z - 3.6) + 1.0, v36_p.z - 3.6))
		await _frames(8)
		await _shot("36_lineup", 800)
		for fh in v36_figs:
			fh.queue_free()
		hour = v36_hour
		sky.update(hour)
	pickup_deploy(v36_md)
	set_look(v36_keep, false)
	settings["look"] = v36_keep_set
	if errs.is_empty():
		_log("V36 OK")
		return true
	for e in errs:
		_log("V36 ОШИБКА: " + str(e))
	return false

## Ответ хозяина на проверку (Net.ask)
func _nt_ask(what: String, arg: int = 0) -> Variant:
	net.test_replies.erase(what)
	net.ask(what, arg)
	var ok: bool = await _nt_wait(func(): return net.test_replies.has(what), 10.0)
	return net.test_replies.get(what) if ok else null

func _net_test_begin() -> void:
	climate_off = true
	sharks_off = true
	if net_test == "host":
		net.my_name = "Хозяин"
		hud.menu_seed.text = "777"
		await start_game()
		if not net.host():
			_nt("ОШИБКА: сервер не запустился: " + net.status)
			get_tree().quit(1)
			return
		_nt("сервер запущен, сид %d, объектов %d, NPC %d" % [seed_v, world.interactables.size(), actors.size()])
		multiplayer.peer_disconnected.connect(_nt_host_peer_left)
		return
	net.my_name = "Гость"
	await get_tree().create_timer(1.0).timeout
	net.start_listen()
	await _nt_wait(func(): return not net.found.is_empty(), 8.0)
	_nt("поиск игр в сети: найдено %d %s" % [net.found.size(), str(net.found.keys())])
	net.stop_listen()
	if not net.join("127.0.0.1"):
		_nt("ОШИБКА: " + net.status)
		get_tree().quit(1)
		return
	var joined: bool = await _nt_wait(func(): return net.ready_local and running, 120.0)
	_nt_check(joined, "подключение и получение мира (%s)" % net.status)
	if not joined:
		get_tree().quit(1)
		return
	await _net_test_client()
	if _nt_fail.is_empty():
		_nt("СЕТЬ: КЛИЕНТ OK")
	else:
		_nt("СЕТЬ: ОШИБКИ (%d): %s" % [_nt_fail.size(), "; ".join(PackedStringArray(_nt_fail))])
	await net.leave()
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0 if _nt_fail.is_empty() else 1)

func _nt_host_peer_left(_id: int) -> void:
	await get_tree().create_timer(0.5).timeout
	_nt("клиент вышел; рюкзаков-хранилищ: %s, марионеток: %d, построек: %d" % [str(net.stash.keys()), net.puppets.size(), deploys.size()])
	var ok := net.stash.has("Гость") and net.puppets.is_empty()
	_nt("СЕТЬ: ХОЗЯИН OK" if ok else "СЕТЬ: ХОЗЯИН ОШИБКА — нет вещей гостя или осталась марионетка")
	get_tree().quit(0 if ok else 1)

func _net_test_client() -> void:
	_nt("мир: объектов %d, ресурсов %d, игроков %d" % [world.interactables.size(), world.harvest_all.size(), net.players.size()])
	await _nt_wait(func(): return net.snaps_got > 10, 10.0)
	_nt_check(net.snaps_got > 10, "снимки NPC от хозяина: %d" % net.snaps_got)
	_nt_check(net.client_actors.size() > 5, "NPC у клиента: %d" % net.client_actors.size())
	var host_p = net.puppets.get(1)
	_nt_check(host_p != null and host_p.has_state, "хозяин виден как игрок")
	var pp: Variant = await _nt_ask("puppet_pos")
	_nt_check(pp is Vector3 and (pp as Vector3).distance_to(player.position) < 3.0, "хозяин видит клиента там, где он стоит (%s)" % str(pp))
	# факел в руке у гостя: хозяин видит на его кукле пламя и свет
	var keep_b0 = player.belt[0]
	var keep_sel := int(player.sel)
	var keep_p := player.position
	player.belt[0] = Inv.new_stack("torch", 1)
	player.sel = 0
	player.changed()
	await get_tree().create_timer(1.0).timeout
	var pt: Variant = await _nt_ask("puppet_torch")
	_nt_check(String(pt) == "torch|true|true", "хозяин видит факел гостя с огнём и светом (%s)" % str(pt))
	# 0.26: эмоции — гость видит жест хозяина и наоборот
	var hg: Variant = await _nt_ask("host_gesture", Gestures.index_of("victory"))
	_nt_check(String(hg) == "victory", "хозяин показал эмоцию (%s)" % str(hg))
	var hseen: bool = await _nt_wait(func(): return host_p != null and is_instance_valid(host_p) and String(host_p.model.gesture) == "victory", 2.5)
	_nt_check(hseen, "гость видит эмоцию хозяина на его кукле")
	var my_g := player.play_gesture("wave")
	_nt_check(my_g, "гость показал эмоцию «Привет»")
	await get_tree().create_timer(0.5).timeout
	var pgs: Variant = await _nt_ask("puppet_gesture")
	_nt_check(String(pgs) == "wave", "хозяин видит эмоцию гостя (%s)" % str(pgs))
	player.stop_gesture()
	await get_tree().create_timer(0.5).timeout
	var pg2: Variant = await _nt_ask("puppet_gesture")
	_nt_check(String(pg2) == "", "прерванная эмоция гостя пропала и у хозяина (%s)" % str(pg2))
	await _net_test_team(host_p)
	# удар факелом гостя поджигает мертвеца (поджог считает хозяин)
	var zid: Variant = await _nt_ask("spawn_zombie")
	if zid is int and int(zid) >= 0:
		var zok: bool = await _nt_wait(func(): return net.client_actors.has(int(zid)), 5.0)
		_nt_check(zok, "мертвец появился у гостя")
		if zok:
			var za = net.client_actors[int(zid)]
			player.position = za.position + Vector3(-1.4, 0.1, 0)
			player.velocity = Vector3.ZERO
			_look_at(za.chest_pos())
			await get_tree().physics_frame
			player_melee(Items.WEAPONS["torch"])
			await get_tree().create_timer(0.6).timeout
			var burn: Variant = await _nt_ask("burning", int(zid))
			_nt_check(burn == true, "удар факелом гостя поджёг мертвеца у хозяина (%s)" % str(burn))
			var seen: bool = await _nt_wait(func(): return is_instance_valid(za) and za.burning, 3.0)
			_nt_check(seen, "гость видит, что мертвец горит")
		await _nt_ask("remove_actor", int(zid))
	else:
		_nt_check(false, "хозяин не создал мертвеца (%s)" % str(zid))
	player.belt[0] = keep_b0
	player.sel = keep_sel
	player.position = keep_p
	player.velocity = Vector3.ZERO
	player.changed()
	# урон NPC
	var target: Actor = null
	for a in actors:
		if is_instance_valid(a) and a.alive and (a is Bandit or a is Zombie):
			target = a
			break
	if target == null:
		for a in actors:
			if is_instance_valid(a) and a.alive and a is Villager:
				target = a
				break
	_nt_check(target != null, "есть NPC для проверки урона")
	if target != null:
		var tid := target.id
		var bags0 := world.interactables.filter(func(it): return it.get("kind", "") == "body").size()
		damage_actor(target, 5000.0, player, Vector3.FORWARD)
		await get_tree().create_timer(1.5).timeout
		var alive_h: Variant = await _nt_ask("actor_alive", tid)
		_nt_check(alive_h == false, "NPC %s убит у хозяина" % target.kind)
		_nt_check(not target.alive, "и у клиента лежит мёртвым")
		var bags1 := world.interactables.filter(func(it): return it.get("kind", "") == "body").size()
		_nt("тел до/после: %d/%d" % [bags0, bags1])
		# 0.18: вместо сумки — тело с инвентарём, привязанное к нашей кукле этого NPC
		_nt_check(bags1 > bags0 and is_instance_valid(target) and not target.body_it.is_empty(), "тело NPC с инвентарём пришло клиенту")
	# ящик
	var cont: Dictionary = {}
	for it in world.interactables:
		if it["type"] == "container" and it.has("uid") and not Inv.is_empty(it["items"]):
			cont = it
			break
	_nt_check(not cont.is_empty(), "есть ящик с лутом")
	if not cont.is_empty():
		var items: Array = cont["items"]
		for i in items.size():
			if items[i] != null:
				player.give_stack(items[i])
				items[i] = null
		net_container_edit(cont)
		await get_tree().create_timer(1.0).timeout
		var emp: Variant = await _nt_ask("cont_empty", Net.key_of(cont))
		_nt_check(emp == true, "ящик опустел и у хозяина")
	# дерево
	var tree: Dictionary = {}
	for e in world.harvest_all:
		if e["kind"] == "tree" and int(e["left"]) > 0:
			tree = e
			break
	var wood0 := player.count("wood")
	net.send_harvest(tree, {"wood": 100000, "ore": 0}, player.position)
	await get_tree().create_timer(1.5).timeout
	_nt_check(player.count("wood") > wood0, "дерево срублено, дерево получено (%d → %d)" % [wood0, player.count("wood")])
	_nt_check(bool(tree.get("gone", false)), "срубленное дерево упало и у клиента")
	var left_h: Variant = await _nt_ask("harvest_left", int(tree["hi"]))
	_nt_check(left_h == 0, "и у хозяина (осталось %s)" % str(left_h))
	# мелкий ресурс
	var col: Dictionary = {}
	for it in world.interactables:
		if it["type"] == "collect" and it["has"]:
			col = it
			break
	if not col.is_empty():
		var c0 := player.count(String(col["item"]))
		_take_or_request(col)
		await get_tree().create_timer(1.0).timeout
		_nt_check(player.count(String(col["item"])) > c0, "подобран %s" % String(col["item"]))
	# 0.35: алтарь в пещере — гость зажигает жаровни, решает хозяин, открытый алтарь видят оба
	await _net_test_altar()
	# 0.36: внешность игроков из редактора персонажа
	await _net_test_look()
	# постройка
	var bp := player.position + Vector3(3.5, 0, 0)
	bp.y = world.h(bp.x, bp.z)
	var placed := place_deploy("box", bp, 0.0)
	_nt_check(placed, "ящик поставлен")
	await get_tree().create_timer(1.5).timeout
	_nt_check(deploys.size() == 1, "ящик появился у клиента (%d)" % deploys.size())
	var dn: Variant = await _nt_ask("deploys")
	_nt_check(dn == 1, "и у хозяина (%s)" % str(dn))
	if deploys.size() == 1:
		var box0 := player.count("box")
		pickup_deploy(deploys[0])
		await get_tree().create_timer(1.5).timeout
		_nt_check(deploys.is_empty() and player.count("box") == box0 + 1, "ящик подобран обратно")
	await _net_test_vehicle()
	# дом: клиент ставит фундамент, хозяин его подтверждает и рассылает; улучшение и снос
	var fs := _flat_spot(player.position, 150.0, 3.0)
	if fs == Vector3.INF:
		_log("NET: нет ровного места для фундамента, проверка дома пропущена")
	else:
		fs.y = Building._ground_top(self, fs, 0.0)
		var keep_pos := player.position
		player.position = Vector3(fs.x, world.h(fs.x, fs.z + 6.0) + 0.3, fs.z + 6.0)
		player.give("wood", 500, true)
		place_build("foundation", fs, 0.0)
		var got_b: bool = await _nt_wait(func(): return builds.size() == 1, 5.0)
		_nt_check(got_b, "фундамент появился у клиента (%d)" % builds.size())
		var bn: Variant = await _nt_ask("builds")
		_nt_check(bn == 1, "и у хозяина (%s)" % str(bn))
		if got_b:
			var fb: Dictionary = builds[0]
			_nt_check(String(fb["owner"]) == net.my_name, "строитель — клиент (%s)" % String(fb["owner"]))
			build_op(fb, "upgrade", "wood", {})
			var up: bool = await _nt_wait(func(): return String(fb["tier"]) == "wood", 5.0)
			_nt_check(up, "улучшение до дерева дошло до клиента")
			build_op(fb, "demolish", "")
			var gone: bool = await _nt_wait(func(): return builds.is_empty(), 5.0)
			bn = await _nt_ask("builds")
			_nt_check(gone and bn == 0, "фундамент снесён у обоих (%s)" % str(bn))
		player.position = keep_pos
	# PvP: клиент стреляет в хозяина
	if host_p != null:
		var hp0: Variant = await _nt_ask("hp")
		damage_actor(host_p, 30.0, player, Vector3.FORWARD)
		await get_tree().create_timer(1.0).timeout
		var hp1: Variant = await _nt_ask("hp")
		_nt_check(hp0 is float and hp1 is float and float(hp1) < float(hp0) - 20.0, "урон по хозяину: %s → %s" % [str(hp0), str(hp1)])
	# PvP: хозяин бьёт клиента
	var my0 := player.hp
	await _nt_ask("hit_me", 25)
	await get_tree().create_timer(1.0).timeout
	_nt_check(player.hp < my0 - 15.0 and player.last_attacker == "Хозяин", "урон от хозяина: %.0f → %.0f (%s)" % [my0, player.hp, player.last_attacker])
	# ранение: гость падает, хозяин видит его лежачим и поднимает
	player.hp = 10.0
	player.damage(25.0, Vector3.ZERO)
	_nt_check(player.alive and player.downed and absf(player.bleed_max - Player.BLEED_COOP) < 0.01, "гость упал раненым (есть кому поднять, %.0f с)" % player.bleed_max)
	await get_tree().create_timer(0.6).timeout
	var seen_down: Variant = await _nt_ask("puppet_downed")
	_nt_check(seen_down == true, "хозяин видит гостя раненым")
	var rv: Variant = await _nt_ask("revive_me")
	await _nt_wait(func(): return not player.downed, 3.0)
	_nt_check(rv == true and player.alive and not player.downed and player.hp >= Player.DOWN_HP - 0.5 and player.hp < Player.DOWN_HP + 3.0, "хозяин поднял гостя: hp %.1f" % player.hp)
	await get_tree().create_timer(0.6).timeout
	var seen_up: Variant = await _nt_ask("puppet_downed")
	_nt_check(seen_up == false, "у хозяина гость снова на ногах")
	player.hp = 100.0
	# смерть: вещи остаются в рюкзаке
	player.give("pistol", 1, true)
	player.give("ammo_pistol", 20, true)
	player.damage(10000.0, Vector3.ZERO)
	await get_tree().create_timer(2.0).timeout
	var bag: Dictionary = {}
	for it in world.interactables:
		if String(it.get("name", "")) == "Тело: Гость" and String(it.get("kind", "")) == "corpse":
			bag = it
	_nt_check(not bag.is_empty() and Inv.count(bag["items"], "pistol") == 1, "тело с вещами на месте гибели")
	_nt_check(player.count("pistol") == 0 and hud.panel == "death", "после гибели вещей нет, экран смерти")
	respawn_net()
	await get_tree().create_timer(0.5).timeout
	_nt_check(player.alive and player.count("rock") == 1, "возрождение на берегу")
	net.send_stash()
	await get_tree().create_timer(0.5).timeout
	var st: Variant = await _nt_ask("stash")
	_nt_check(st == true, "хозяин хранит вещи гостя")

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
	var types: Array = []
	for gd in d["gangs"]:
		members += (gd["members"] as Array).size()
		types.append(String(gd.get("type", "raid")))
	types.sort()
	return "animal=%d zombie=%d villager=%d guard=%d vguard=%d gangs=%d(%s) members=%d states=%s" % [int(counts.get("animal", 0)), int(counts.get("zombie", 0)), int(counts.get("villager", 0)), int(counts.get("guard", 0)), int(counts.get("vguard", 0)), (d["gangs"] as Array).size(), ",".join(types), members, ",".join(vstates)]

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
		if not e.get("gone", false) and int(e["max"]) > 0 and int(e["left"]) == int(e["max"]):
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
	if str(data.get("builds", [])) != str(after.get("builds", [])) or (data.get("builds", []) as Array).is_empty():
		errs.append("дом: %s -> %s" % [str(data.get("builds", [])), str(after.get("builds", []))])
	if str(pa.get("markers", [])) != str(pb.get("markers", [])) or (pa.get("markers", []) as Array).is_empty():
		errs.append("метки: %s -> %s" % [str(pa.get("markers", [])), str(pb.get("markers", []))])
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
		# сохранение до 0.17 — со старого острова: игрок появляется у обломков корабля, вещи с ним
		var wr0: Dictionary = world.monuments_of("wreck")[0]
		var wsp: Vector3 = wr0.get("spawn", Vector3(wr0["x"], 2, wr0["z"]))
		if Vector2(player.position.x - wsp.x, player.position.z - wsp.z).length() > 0.1:
			errs.append("старое сохранение: игрок не у обломков корабля: %s" % player.position)
		var lmain := Inv.to_dict((ld["player"] as Dictionary)["main"])
		if str(Inv.to_dict(player.main)) != str(lmain):
			errs.append("старое сохранение: вещи не перенесены: %s -> %s" % [str(lmain), str(Inv.to_dict(player.main))])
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

## v0.7: стража деревень, жители прячутся по домам, виды банд, главарь, исследования бандитов, лук, море с акулами
func _test_npc_v7() -> bool:
	var errs: Array = []
	player.alive = true
	player.hp = 100000.0
	hud.close_panel(true)
	var villages := world.monuments_of("village")
	# 1. стража на постах
	for v in villages:
		var posts: Array = v.get("guardPosts", [])
		var n := actors.filter(func(a): return a is Guard and a.alive and is_same(a.village, v)).size()
		if posts.size() != 3:
			errs.append("у деревни %s постов стражи: %d" % [String(v.get("villageName", "?")), posts.size()])
		if n == 0:
			for i in posts.size():
				spawn_village_guard(v, i)
			n = actors.filter(func(a): return a is Guard and a.alive and is_same(a.village, v)).size()
		if n == 0:
			errs.append("стражников в деревне: %d из %d" % [n, posts.size()])
		elif n < posts.size():
			# стражник мог погибнуть ночью в бою с мертвецами или бандитами — это не ошибка
			_log("стражников в деревне: %d из %d (кто-то погиб в симуляции)" % [n, posts.size()])
		var hs: Array = v.get("houses", [])
		if hs.size() < 4:
			errs.append("домов-укрытий в деревне: %d" % hs.size())
	var bows := actors.filter(func(a): return a is Guard and a.wid == "bow").size()
	var swords := actors.filter(func(a): return a is Guard and a.wid == "sword").size()
	_log("стража: лучников %d, мечников %d" % [bows, swords])
	if bows == 0 or swords == 0:
		errs.append("у стражи нет луков или мечей: %d/%d" % [bows, swords])
	# 2. банды: три вида, без огнестрела
	for t in ["raid", "scout", "gather"]:
		if gangs_of(t).is_empty():
			spawn_gang(t)
	for g in gangs:
		var ws: Array = g.members.map(func(m): return String(m.wid))
		_log("отряд %s (%s): %s, состояние %s" % [g.type, Gang.TYPES[g.type]["name"], ",".join(ws), g.state])
		var n: int = g.members.size()
		if g.type == "scout" and n >= 2 and (ws[0] != "bow" or ws[1] != "club"):
			errs.append("разведка: у первых двух не лук и дубина: %s" % str(ws))
		if g.type == "raid":
			for w2 in ws:
				if w2 != "bow" and w2 != "sword":
					errs.append("в банде оружие %s (нужны луки и мечи)" % w2)
	for a in actors:
		if a is Bandit and not Fighter.WEAPONS.has(a.wid):
			errs.append("у бандита оружие %s" % a.wid)
	for i in 300:
		var l := Items.roll_loot("bandit")
		for gun in ["pistol", "shotgun", "rifle", "ammo_pistol", "ammo_shell", "ammo_rifle"]:
			if l.has(gun):
				errs.append("в сумке бандита огнестрел: %s" % gun)
				break
	if find_boss() == null:
		spawn_boss()
	if find_boss() == null:
		errs.append("нет главаря на базе")
	# 3. доклад разведки → банда идёт к игроку
	var sc: Array = gangs_of("scout")
	if not sc.is_empty():
		var s0 = sc[0]
		s0.report_cool = 0.0
		s0.state = "patrol"
		s0.spotted(player)
		if s0.state != "report":
			errs.append("разведка не побежала докладывать: %s" % s0.state)
		on_scout_report(s0, player.position)
		var att := gangs_of("raid").filter(func(r): return r.state == "attack")
		if att.is_empty():
			errs.append("после доклада ни одна банда не идёт к игроку")
		else:
			_log("банда идёт к игроку: до цели %.0f м" % att[0].leader().dist_to(player.position))
	# 4. добытчики рубят и колют
	var ga: Array = gangs_of("gather")
	if not ga.is_empty():
		var g1 = ga[0]
		g1.res = pick_bandit_resource(base_mon)
		if g1.res.is_empty():
			errs.append("добытчики не нашли ресурс")
		else:
			g1.state = "work"
			g1.timer = 60.0
			for m in g1.members:
				var ws2: Vector3 = g1.work_spot(m)
				m.position = Vector3(ws2.x, world.h(ws2.x, ws2.z) + 0.1, ws2.z)
				m.target = null
				m.alert_t = 0.0
			var keep := player.position
			var rp: Vector3 = g1.res["pos"]
			hour = 12.0
			for k in 12:
				var cp := rp + Vector3(cos(k * 0.52), 0, sin(k * 0.52)) * 70.0
				if world.h(cp.x, cp.z) > 1.0:
					player.position = Vector3(cp.x, world.h(cp.x, cp.z) + 0.5, cp.z)
					break
			await _sim(8.0)
			_log("добытчики набрали: %d (%s)" % [g1.carried(), g1.res.get("kind", "?")])
			if g1.carried() <= 0:
				errs.append("добытчики ничего не добыли")
			player.position = keep
	var sup0 := bandit_supplies
	var tech0 := bandit_tech
	bandit_deliver({"wood": 400})
	if bandit_tech < 1:
		errs.append("исследование бандитов не открылось: %d / %d" % [bandit_supplies, bandit_tech])
	bandit_supplies = sup0
	bandit_tech = tech0
	# 5. жители прячутся ночью и выходят утром
	if not villages.is_empty():
		var v0: Dictionary = villages[0]
		var c0 := Vector3(v0["x"], 0, v0["z"])
		player.position = Vector3(c0.x + 2.0, world.h(c0.x + 2.0, c0.z + 3.0) + 0.5, c0.z + 3.0)
		hour = 22.0
		await _sim(30.0)
		var vis := actors.filter(func(a): return a is Villager and a.alive and is_same(a.village, v0) and a.state != "caged" and a.state != "captive")
		var hid := vis.filter(func(a): return a.state == "hidden").size()
		var going := vis.filter(func(a): return a.state == "hiding").size()
		_log("ночью в деревне: жителей %d, спрятались %d, идут в дом %d" % [vis.size(), hid, going])
		if vis.size() > 0 and hid == 0:
			errs.append("ночью никто из жителей не спрятался")
		for a in vis:
			if a.state == "hidden":
				var hs2: Array = v0["houses"]
				var hin: Vector3 = hs2[a.house_i]["in"]
				if a.dist_to(hin) > 2.5:
					errs.append("житель «спрятался», но стоит в %.1f м от дома" % a.dist_to(hin))
					break
		# кадр: житель внутри дома
		for a in vis:
			if a.state == "hidden":
				var h3: Dictionary = v0["houses"][a.house_i]
				var o3: Vector3 = h3["out"]
				player.position = Vector3(o3.x, world.h(o3.x, o3.z) + 0.2, o3.z)
				_look_at(a.position + Vector3(0, 1.2, 0))
				player.vm.visible = false
				hour = 13.0   # только для кадра: ночью внутри дома ничего не видно
				await _frames(12)
				await _shot("16_hidden")
				hour = 22.0
				player.vm.visible = true
				break
		hour = 8.0
		v0["alarm_until"] = -1.0
		# утро без угроз: ночные зомби/бандиты рядом с деревней держали бы жителей в домах
		for a in actors.duplicate():
			if not is_instance_valid(a) or not a.alive:
				continue
			if (a is Zombie or a is Bandit) and Vector2(a.position.x - c0.x, a.position.z - c0.z).length() < 70.0:
				damage_actor(a, 99999.0, null, Vector3.ZERO)
			elif a is Villager:
				a.scare_t = 0.0
		player.position = Vector3(c0.x + 2.0, world.h(c0.x + 2.0, c0.z + 3.0) + 0.5, c0.z + 3.0)
		# по 10 с: забредшие за это время зомби и бандиты тоже убираются (иначе жители законно сидят в домах)
		for _k in 4:
			await _sim(10.0)
			for a in actors.duplicate():
				if is_instance_valid(a) and a.alive and (a is Zombie or a is Bandit) and Vector2(a.position.x - c0.x, a.position.z - c0.z).length() < 70.0:
					damage_actor(a, 99999.0, null, Vector3.ZERO)
			v0["alarm_until"] = -1.0
		var hid2 := actors.filter(func(a): return a is Villager and a.alive and is_same(a.village, v0) and a.state == "hidden").size()
		_log("утром спрятавшихся: %d" % hid2)
		if hid > 0 and hid2 >= hid:
			errs.append("утром жители не вышли из домов: %d -> %d" % [hid, hid2])
		# кадр: стражник
		for a in actors:
			if a is Guard and a.alive and is_same(a.village, v0) and a.wid == "bow":
				var gp: Vector3 = a.position
				var dir := (Vector3(gp.x, 0, gp.z) - c0).normalized()
				var cam := gp - dir * 4.5 + Vector3(1.5, 0, 0)
				player.position = Vector3(cam.x, world.h(cam.x, cam.z) + 0.2, cam.z)
				a.target = null
				_look_at(a.position + Vector3(0, 1.1, 0))
				player.vm.visible = false
				await _frames(12)
				await _shot("16_guard")
				player.vm.visible = true
				break
	# 6. лук игрока: стрела летит, патрон-стрела тратится
	# освобождаем инвентарь: после прошлых проверок он может быть полон
	for i in player.main.size():
		player.main[i] = null
	player.give("bow", 1, true)
	player.give("arrow", 10, true)
	var arrows0 := player.count("arrow")
	if not Items.WEAPONS.has("bow") or not Crafting.RECIPES.has("arrow") or not Crafting.RECIPES.has("sword"):
		errs.append("нет лука, стрел или меча в предметах/рецептах")
	player.set_weapon("bow")
	if player.weapon != "bow":
		errs.append("лук не взят в руки: %s" % player.weapon)
	player.reload()
	await _sim(1.5)
	if player.count("arrow") >= arrows0:
		errs.append("лук не зарядился стрелой: %d -> %d" % [arrows0, player.count("arrow")])
	var fl0 := arrows.flying.size()
	var st0 := arrows.stuck.size()
	# стреляем вверх, в небо: перед игроком мог оказаться стражник (стрела в нём — не «в полёте»)
	player.pitch = 0.45
	player.camera.rotation.x = player.pitch
	player_shoot(Items.WEAPONS["bow"], "bow")
	# 0.18: стрела — снаряд (летит или уже воткнулась, если цель вплотную)
	if arrows.flying.size() <= fl0 and arrows.stuck.size() <= st0:
		errs.append("выстрел из лука без стрелы в полёте")
	var ok := errs.is_empty()
	for e in errs:
		_log("ОШИБКА NPC: " + str(e))
	var sw: bool = await _test_swim()
	return ok and sw

## Море: у берега можно плавать, дальше — предупреждение, ещё дальше — акулы; вещи выбрасывает на берег
func _test_swim() -> bool:
	var errs: Array = []
	player.alive = true
	player.hp = 100.0
	var warn_p := Vector3.INF
	var kill_p := Vector3.INF
	var shore := Vector3.INF
	for k in 24:
		var a := k * TAU / 24.0
		var dir := Vector3(cos(a), 0, sin(a))
		var last_land := -1.0
		var r := Terrain.ISLAND_RADIUS * 0.5
		while r < Terrain.ISLAND_RADIUS + 140.0:
			var p := dir * r
			if world.h(p.x, p.z) > Player.WATER_Y + 0.2:
				last_land = r
			r += 2.0
		if last_land < 0.0:
			continue
		var wp := dir * (last_land + (Player.SEA_WARN + Player.SEA_KILL) * 0.5)
		var kp := dir * (last_land + Player.SEA_KILL + 14.0)
		if world.h(wp.x, wp.z) < Player.WATER_Y - 1.5 and world.h(kp.x, kp.z) < Player.WATER_Y - 1.5:
			warn_p = wp
			kill_p = kp
			shore = dir * last_land
			break
	if warn_p == Vector3.INF:
		_log("ОШИБКА МОРЕ: не нашли открытой воды")
		return false
	# у самого берега плавать можно
	var near := shore + (warn_p - shore).normalized() * 6.0
	player.position = Vector3(near.x, Player.WATER_Y, near.z)
	await _sim(1.0)
	if not player.alive:
		errs.append("погиб у самого берега (до суши %.0f м)" % player.shore_d)
	player.last_shore = Vector3(shore.x, world.h(shore.x, shore.z), shore.z)
	player.position = Vector3(warn_p.x, Player.WATER_Y, warn_p.z)
	await _sim(1.0)
	_log("море: до берега %.0f м, жив %s" % [player.shore_d, player.alive])
	if not player.alive or player.shore_d < Player.SEA_WARN:
		errs.append("в зоне предупреждения: жив %s, до берега %.0f" % [player.alive, player.shore_d])
	player.vm.visible = false
	_look_at(Vector3(shore.x, 2.0, shore.z))
	await _frames(10)
	await _shot("15_sea")
	player.vm.visible = true
	player.give("wood", 77, true)
	player.position = Vector3(kill_p.x, Player.WATER_Y, kill_p.z)
	await _sim(1.0)
	_log("далеко в море: до берега %.0f м, жив %s, причина «%s»" % [player.shore_d, player.alive, player.death_cause])
	if player.alive:
		errs.append("далеко в море игрок жив (до берега %.0f м)" % player.shore_d)
	else:
		var dp := player.drop_pos()
		if world.h(dp.x, dp.z) <= Player.WATER_Y:
			errs.append("вещи утонувшего не на берегу: %s" % str(dp))
		var bag := _drop_all_to_bag("Рюкзак")
		if bag.is_empty() or world.h((bag["pos"] as Vector3).x, (bag["pos"] as Vector3).z) <= Player.WATER_Y:
			errs.append("рюкзак утонувшего не выброшен на берег")
	await _frames(2)
	_revive(Vector3(shore.x, world.h(shore.x, shore.z) + 0.5, shore.z))
	player.hp = 100.0
	for e in errs:
		_log("ОШИБКА МОРЕ: " + str(e))
	return errs.is_empty()

## Сколько всего предметов у игрока (сумма стопок)
func _items_total() -> int:
	var t := 0
	for arr in [player.main, player.belt]:
		for st in arr:
			if st != null:
				t += int(st["n"])
	return t

## Животные, охота, костёр и рыбалка с причала
func _test_animals() -> bool:
	var errs: Array = []
	_revive(player.position)
	player.alive = true
	player.hp = 100.0
	hour = 12.0
	var wild := actors.filter(func(a): return a is Animal and a.alive)
	_log("животные на острове: %d (олени %d, кабаны %d, волков %d в %d стаях)" % [wild.size(), animals_of("deer").size(), animals_of("boar").size(), animals_of("wolf").size(), wolf_packs()])
	if animals_of("deer").is_empty() or animals_of("boar").is_empty() or wolf_packs() == 0:
		errs.append("остров не заселён животными")
	# ровное место вдали от монументов
	var p0 := Vector3.INF
	for k in 60:
		var c := _animal_spot(0.0)
		if c == Vector3.INF:
			continue
		var flat := true
		for o in [Vector3(14, 0, 0), Vector3(-14, 0, 0), Vector3(0, 0, 14), Vector3(0, 0, -14)]:
			if absf(world.h(c.x + o.x, c.z + o.z) - c.y) > 3.0 or world.h(c.x + o.x, c.z + o.z) < 1.0:
				flat = false
		if flat:
			p0 = c
			break
	if p0 == Vector3.INF:
		_log("ОШИБКА ЖИВОТНЫЕ: не нашли ровного места")
		return false
	# чужих зверей рядом убираем, чтобы не мешали проверкам
	for a in actors:
		if a is Animal and a.dist_to(p0) < 60.0:
			a.remove()
	actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
	player.position = Vector3(p0.x, world.h(p0.x, p0.z) + 0.3, p0.z)
	player.velocity = Vector3.ZERO
	await _sim(0.3)
	var pp := player.position
	# олень убегает от игрока
	# олень — с той стороны, куда ему есть куда бежать: суша и ни ствола, ни камня на 25 м (иначе упрётся и «не убежит»)
	var ddir := Vector3(1, 0, 0)
	for dv: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0.7, 0, 0.7), Vector3(-0.7, 0, -0.7)]:
		var ok_dir := true
		for r in [9.0, 13.0, 17.0, 21.0, 25.0]:
			var q: Vector3 = pp + dv * float(r)
			if world.h(q.x, q.z) < 1.0 or absf(world.h(q.x, q.z) - pp.y) > 4.0:
				ok_dir = false
		var a9: Vector3 = pp + dv * 9.0
		var a25: Vector3 = pp + dv * 25.0
		if ok_dir and line_of_sight(Vector3(a9.x, world.h(a9.x, a9.z) + 0.8, a9.z), Vector3(a25.x, world.h(a25.x, a25.z) + 0.8, a25.z)):
			ddir = dv
			break
	var deer := spawn_animal("deer", pp + ddir * 9.0)
	var d0 := deer.dist_to(pp)
	# олень сначала замечает игрока и разворачивается — на это может уйти пара секунд; ждём до 10 с
	var d1 := d0
	for k in 10:
		await _sim(1.0)
		d1 = deer.dist_to(player.position)
		if k >= 2 and d1 >= d0 + 3.5:
			break
	_log("олень: было %.1f м, стало %.1f м" % [d0, d1])
	if d1 < d0 + 3.0:
		errs.append("олень не убегает (%.1f → %.1f м)" % [d0, d1])
	deer.remove()
	# кабан нападает вблизи и после удара
	var boar := spawn_animal("boar", player.position + Vector3(3.5, 0, 0))
	player.hp = 100000.0
	var hp0 := player.hp
	# на медленной машине разгон и первый удар могут не уложиться в 3 с — ждём до 8 с
	for k in 8:
		await _sim(1.0)
		if player.hp < hp0 and k >= 2:
			break
	_log("кабан: цель %s, здоровье игрока %.0f → %.0f" % [str(boar.target == player), hp0, player.hp])
	if boar.target != player or player.hp >= hp0:
		errs.append("кабан не нападает вблизи")
	player.hp = 100.0
	# туша: мясо и шкура
	var bags0 := world.interactables.size()
	var an0 := int(stats.get("animals", 0))
	damage_actor(boar, 1000.0, player, Vector3.ZERO)
	var carcass: Dictionary = {}
	for i in range(bags0, world.interactables.size()):
		var it: Dictionary = world.interactables[i]
		if String(it.get("name", "")).begins_with("Туша"):
			carcass = it
	# 0.18: туша остаётся лежать, её надо разделать режущим инструментом — тогда в ней мясо, шкура и жир
	if carcass.is_empty() or String(carcass.get("butcher", "")) != "boar" or carcass.get("node") != boar:
		errs.append("с кабана не осталась туша для разделки: %s" % str(carcass.get("name", "нет")))
	else:
		var keep_belt: Array = player.belt.duplicate(true)
		player.main = Inv.make(24)
		player.belt = Inv.make(keep_belt.size())
		var no_tool := butcher_body(carcass)
		player.give("machete", 1, true)
		var ok_b := butcher_body(carcass)
		_log("туша кабана: без ножа %s, мачете %s; мясо %d, шкуры %d, жир %d" % [str(no_tool), str(ok_b), Inv.count(carcass["items"], "raw_meat"), Inv.count(carcass["items"], "hide"), Inv.count(carcass["items"], "fat")])
		if no_tool or not ok_b or Inv.count(carcass["items"], "raw_meat") < 5 or Inv.count(carcass["items"], "hide") < 2 or Inv.count(carcass["items"], "fat") < 3:
			errs.append("разделка туши кабана не дала мясо, шкуру и жир")
		player.belt = keep_belt
		player.changed()
		await _sim(2.5)
		if not is_instance_valid(boar) or not boar.corpse or boar.position.y < world.h(boar.position.x, boar.position.z) - 0.6 or not world.interactables.has(carcass):
			errs.append("туша кабана не лежит на земле (провалилась или исчезла)")
	if int(stats.get("animals", 0)) != an0 + 1:
		errs.append("убийство зверя не засчитано")
	# крафт из шкур
	player.main = Inv.make(24)
	player.belt = Inv.make(6)
	player.sel = -1
	player.queue.clear()
	player.changed()
	player.give("hide", 20, true)
	player.give("cloth", 20, true)
	player.give("rope", 2, true)
	player.give("wood", 300, true)
	player.give("stones", 50, true)
	player.give("tanned_leather", 2, true)
	for rid in ["hide_vest", "quiver", "fishing_rod", "campfire"]:
		if not Crafting.enqueue(player, rid, 1, 0):
			errs.append("не крафтится " + rid)
	for i in 80:
		_tick_crafting(0.5)
	for rid in ["hide_vest", "quiver", "fishing_rod", "campfire"]:
		if player.count(rid) < 1 and Inv.count(player.wear, rid) < 1:
			errs.append("не скрафтилось " + rid)
	# колчан ускоряет натяжение лука
	player.give("bow", 1, true)
	player.give("arrow", 5, true)
	player.set_weapon("bow")
	player.reload()
	_log("лук с колчаном: накладывание стрелы %.2f с" % player.reloading)
	if player.reloading > float(Items.WEAPONS["bow"]["reload"]) * 0.6:
		errs.append("колчан не ускоряет лук")
	player.reloading = 0.0
	# костёр: жарит мясо и рыбу, руду не плавит
	var cp := player.position + Vector3(0, 0, -2.5)
	cp.y = world.h(cp.x, cp.z)
	if not place_deploy("campfire", cp, 0.0):
		cp = player.position + Vector3(2.5, 0, 0)
		cp.y = world.h(cp.x, cp.z)
		place_deploy("campfire", cp, 0.0)
	var fire: Dictionary = {}
	for d in deploys:
		if d["kind"] == "campfire":
			fire = d
	if fire.is_empty():
		errs.append("костёр не ставится")
	else:
		player.take("campfire", 1)
		Inv.add(fire["items"], "wood", 40)
		Inv.add(fire["items"], "raw_meat", 2)
		Inv.add(fire["items"], "metal_ore", 2)
		Deploy.set_lit(self, fire, true)
		for i in 10:
			_tick_crafting(0.5)
		_log("костёр: жареного мяса %d, руды %d, дров %d" % [Inv.count(fire["items"], "cooked_meat"), Inv.count(fire["items"], "metal_ore"), Inv.count(fire["items"], "wood")])
		if Inv.count(fire["items"], "cooked_meat") != 2 or Inv.count(fire["items"], "metal_ore") != 2:
			errs.append("костёр жарит неправильно")
		Inv.remove(fire["items"], "metal_ore", 2)
		# 0.18: целую рыбу на костре не пожарить — только филе после разделки (жареное мясо и уголь вынимаем: в костре 4 ячейки)
		Inv.remove(fire["items"], "cooked_meat", 2)
		Inv.remove(fire["items"], "charcoal", 99)
		Inv.add(fire["items"], "raw_fish", 1)
		Inv.add(fire["items"], "fish_meat", 1)
		for i in 4:
			_tick_crafting(0.5)
		if Inv.count(fire["items"], "raw_fish") != 1 or Inv.count(fire["items"], "fish_meat") != 0 or Inv.count(fire["items"], "fish") != 1:
			errs.append("костёр: целая рыба жарится или филе не жарится (рыба %d, филе %d, жареной %d)" % [Inv.count(fire["items"], "raw_fish"), Inv.count(fire["items"], "fish_meat"), Inv.count(fire["items"], "fish")])
	# еда: сырое мясо вредит, жареное лечит
	player.hp = 50.0
	player.give("raw_meat", 1, true)
	player.give("cooked_meat", 1, true)
	var f0 := player.food
	# 0.18: от сырого — отравление (с большой вероятностью), жареное просто лечит
	player.cure_poison()
	var tries := 0
	while player.poison == 0 and tries < 8:
		player._apply_use(Items.ITEMS["raw_meat"])
		tries += 1
	var hp_raw := player.hp
	player.cure_poison()
	player._apply_use(Items.ITEMS["cooked_meat"])
	_log("еда: сырое мясо → отравление с %d-й попытки, жареное → здоровье %.0f → %.0f, сытость %.0f → %.0f" % [tries, hp_raw, player.hp, f0, player.food])
	if tries >= 8 or player.hp <= hp_raw or player.poison != 0:
		errs.append("сырое/жареное мясо действует неверно")
	player.hp = 100.0
	# волки: стая нападает, но боится горящего костра
	if not fire.is_empty():
		player.position = (fire["base"] as Vector3) + Vector3(1.6, 0.3, 0)
		player.velocity = Vector3.ZERO
		player.hp = 100000.0
		# стая — там, откуда видно игрока (на изрезанном рельефе 0.21 за гребнем её не видно)
		var wspot := player.position + Vector3(13, 0, 3)
		for wi in 16:
			var wa := float(wi) * TAU / 16.0 + 0.23
			var wq := player.position + Vector3(cos(wa), 0, sin(wa)) * 13.3
			wq.y = world.h(wq.x, wq.z)
			if wq.y > 0.3 and absf(wq.y - player.position.y) < 3.0 and line_of_sight(wq + Vector3(0, 0.9, 0), player.eye_pos()):
				wspot = wq
				break
		var pack := spawn_wolf_pack(wspot, 3)
		await _sim(4.0)
		var closest := INF
		for w in pack:
			closest = minf(closest, w.dist_to(player.position))
		var wl: Animal = pack[0]
		_log("волки у костра: ближайший %.1f м, цель %s, тревога %.1f, бегство %.1f, видно %s" % [closest, str(wl.target == player), wl.alert_t, wl.flee_t, str(line_of_sight(wl.head_pos() + Vector3(0, 0.8, 0), player.eye_pos()))])
		if closest < 4.0:
			errs.append("волки подходят к горящему костру (%.1f м)" % closest)
		if pack[0].target != player:
			errs.append("волки не заметили игрока")
		# скриншоты: стая у костра в сумерках
		hour = 19.6
		player.vm.visible = false
		for w in pack:
			(w as Animal).frozen = true
		await _sim(0.1)
		# кадр из-за костра: огонь на переднем плане, стая поодаль
		var wp: Vector3 = (pack[0] as Animal).position
		var fb: Vector3 = fire["base"]
		var away := Vector3(fb.x - wp.x, 0, fb.z - wp.z).normalized()
		var keep_p := player.position
		player.position = fb + away * 2.6 + Vector3(0, 0.3, 0)
		player.position.y = world.h(player.position.x, player.position.z) + 0.1
		Deploy.set_lit(self, fire, true)
		await _sim(0.1)
		_look_at(wp.lerp(fb, 0.35) + Vector3(0, 0.3, 0))
		await _frames(10)
		await _shot("41_wolves_fire")
		player.vm.visible = true
		player.position = keep_p
		for w in pack:
			(w as Animal).frozen = false
		hour = 12.0
		Deploy.set_lit(self, fire, false)
		player.hp = 100000.0
		var hp1 := player.hp
		# (в _sim физика двигает NPC втрое медленнее: шаг ИИ 0,05 с, а шаг физики 1/60 с)
		for k in 16:
			if player.hp < hp1:
				break
			await _sim(1.0)
		var near_w := 999.0
		var near_dy := 0.0
		for w in pack:
			if is_instance_valid(w) and (w as Animal).dist_to(player.position) < near_w:
				near_w = (w as Animal).dist_to(player.position)
				near_dy = (w as Animal).position.y - player.position.y
		_log("костёр потух: здоровье %.0f → %.0f, ближайший волк %.1f м (по высоте %.1f)" % [hp1, player.hp, near_w, near_dy])
		if player.hp >= hp1:
			errs.append("без огня волки не нападают")
		for w in pack:
			if is_instance_valid(w):
				w.remove()
		player.hp = 100.0
		if not player.alive:
			_revive(player.position)
	# звери крупным планом
	var row: Array = []
	var fwd := Vector3(0, 0, -1)
	var base := player.position
	for i in 3:
		var sp: String = ["deer", "boar", "wolf"][i]
		var ap := base + fwd * 5.5 + Vector3((i - 1) * 2.3, 0, 0)
		var an := spawn_animal(sp, ap)
		an.frozen = true
		an.rotation.y = PI / 2.0 + 0.5
		an.update_model(0.1)
		row.append(an)
	player.vm.visible = false
	await _sim(0.2)
	_look_at(base + fwd * 5.5 + Vector3(0, 0.5, 0))
	await _frames(10)
	await _shot("40_animals")
	player.vm.visible = true
	for an in row:
		an.remove()
	actors = actors.filter(func(a): return is_instance_valid(a) and not a.removed)
	# рыбалка с причала деревни рыбаков
	var fv: Dictionary = {}
	for v in world.monuments_of("village"):
		if v.has("pierEnd"):
			fv = v
	if fv.is_empty():
		errs.append("у деревни рыбаков нет причала")
	else:
		var pe: Vector3 = fv["pierEnd"]
		var sea: Vector3 = fv["pierSea"]
		player.position = pe + Vector3(0, 0.4, 0)
		player.velocity = Vector3.ZERO
		await _sim(0.5)
		player.set_weapon("fishing_rod")
		await _frames(2)
		var dirv := Vector3(sea.x - pe.x, 0, sea.z - pe.z).normalized()
		_look_at(Vector3(pe.x, Fishing.SURF, pe.z) + dirv * 9.0)
		var ok_cast := player.fishing.try_cast()
		_log("причал %s, заброс %s, глубоко %s" % [str(pe), str(ok_cast), str(player.fishing.deep)])
		if not ok_cast:
			errs.append("с причала не забрасывается удочка")
		else:
			var waited := 0.0
			while player.fishing.state != "bite" and waited < 30.0:
				await _sim(0.5)
				waited += 0.5
			if player.fishing.state != "bite":
				errs.append("рыба не клюёт (%s)" % player.fishing.state)
			else:
				var tot0 := _items_total()
				var fish0 := int(stats.get("fish", 0))
				var raw0 := player.count("raw_fish")
				player.fishing.click()
				_log("клюнуло через %.1f с, улов: сырая рыба %d → %d, рыбы поймано %d" % [waited, raw0, player.count("raw_fish"), int(stats.get("fish", 0))])
				if player.fishing.state != "idle" or (int(stats.get("fish", 0)) == fish0 and _items_total() == tot0 and player.count("raw_fish") == raw0):
					errs.append("подсечка ничего не дала")
			# скриншот: поплавок на воде
			player.fishing.try_cast()
			await _sim(1.0)
			# поплавок левее центра, чтобы его не закрывало удилище
			_look_at(player.fishing.pos + Vector3(0, 0.4, 0))
			player.yaw -= 0.32
			player.rotation.y = player.yaw
			await _sim(0.05)
			await _frames(8)
			await _shot("42_fishing")
			# с суши — нельзя забросить в траву
			player.fishing.cancel()
		# ловля с земли: смотрим в землю — заброс не проходит
		player.position = Vector3(p0.x, world.h(p0.x, p0.z) + 0.3, p0.z)
		await _sim(0.3)
		_look_at(player.position + Vector3(0, -1.0, -5.0))
		if player.fishing.try_cast():
			errs.append("удочка забрасывается в землю")
		player.fishing.cancel()
	player.set_weapon("fists")
	player.hp = 100.0
	for e in errs:
		_log("ОШИБКА ЖИВОТНЫЕ: " + str(e))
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
## Ровное место без деревьев и монументов: w — длина площадки по X
func _flat_spot(c: Vector3, rad: float, w: float = 6.0) -> Vector3:
	for t in 3000:
		# после 1500 неудачных попыток ищем по всему острову (на большом острове рядом бывает всё в лесу и холмах)
		var cc := c if t < 1500 else Vector3.ZERO
		var rr := rad if t < 1500 else Terrain.ISLAND_RADIUS * 0.9
		var x := cc.x + randf_range(-rr, rr)
		var z := cc.z + randf_range(-rr, rr)
		var hh := world.h(x, z)
		if hh < 2.0 or hh > 35.0 or not world.near_monument(x, z, 25.0).is_empty():
			continue
		# 0.33: не в пещере и не у её входа
		if _near_cave(x, z, 16.0):
			continue
		if not world.harvest_near(Vector3(x + w / 2.0 - 1.5, hh, z), 7.0).is_empty():
			continue
		var flat := true
		for o in [Vector2(-3, -3), Vector2(w, -3), Vector2(-3, 3), Vector2(w, 3), Vector2(w / 2.0, 0), Vector2(w, 0), Vector2(0, 7), Vector2(w / 2.0, 9)]:
			if absf(world.h(x + o.x, z + o.y) - hh) > 0.6:
				flat = false
				break
		if flat and _veg_clear(Vector3(x + w / 2.0 - 1.5, hh + 1.2, z), 7.5):
			return Vector3(x, hh, z)
	return Vector3.INF

## Нет ли рядом камней и стволов с коллизией (на большом острове их много — проверкам строительства они мешают)
func _veg_clear(c: Vector3, r: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, c)
	q.collision_mask = 1
	for hit in game3d.get_world_3d().direct_space_state.intersect_shape(q, 32):
		if hit["collider"] == world.veg_body:
			return false
	return true

func _bcheck(errs: Array, piece: String, pos: Vector3, rot: float) -> void:
	var why := Building.check(self, piece, pos, rot, false)
	if why != "":
		errs.append("%s не ставится: %s" % [piece, why])
		return
	place_build(piece, pos, rot)

func _build_at(pos: Vector3, piece: String = "") -> Dictionary:
	for b in builds:
		if (b["base"] as Vector3).distance_to(pos) < 0.3 and (piece == "" or String(b["piece"]) == piece):
			return b
	return {}

## Строительство: фундаменты по сетке, стены, проёмы, лестница, перекрытие, дверь с замком,
## улучшения киянкой, ремонт, урон, обрушение без опоры. Метки на карте.
func _test_building() -> bool:
	var errs: Array = []
	player.alive = true
	player.hp = 100000.0
	hud.close_panel(true)
	var spot := _flat_spot(Vector3.ZERO, 320.0)
	if spot == Vector3.INF:
		_log("BUILD: нет ровного места для дома")
		return false
	player.position = Vector3(spot.x + 1.5, world.h(spot.x + 1.5, spot.z + 9.0) + 0.2, spot.z + 9.0)
	world.player_pos = player.position
	for id in ["wood", "stones", "metal_frag"]:
		player.give(id, 4000, true)
	for id in ["building_plan", "hammer", "door_wood", "lock"]:
		player.give(id, 1, true)
	var n0 := builds.size()
	var p0 := Vector3(spot.x, 0, spot.z)
	var p1 := p0 + Vector3(3, 0, 0)
	var top := maxf(Building._ground_top(self, p0, 0.0), Building._ground_top(self, p1, 0.0))
	p0.y = top
	p1.y = top
	var wood0 := player.count("wood")
	_bcheck(errs, "foundation", p0, 0.0)
	if player.count("wood") != wood0:
		errs.append("place_build не должен сам списывать дерево")
	await get_tree().physics_frame
	await get_tree().physics_frame
	# прилипание: смотрим с фундамента на землю справа — призрак встаёт ровно в соседнюю клетку
	var eye := p0 + Vector3(0.8, 1.7, 0)
	var aim := p0 + Vector3(3.2, -0.15, 0)
	var res := Building.find_placement(self, "foundation", eye, (aim - eye).normalized(), -PI / 2.0, 0.0)
	if (res["pos"] as Vector3).distance_to(p1) > 0.05:
		errs.append("фундамент не прилип к соседнему: %s вместо %s (%s)" % [str(res["pos"]), str(p1), String(res["why"])])
	_bcheck(errs, "foundation", p1, 0.0)
	if Building.check(self, "foundation", p0 + Vector3(1.0, 0, 0.5), 0.0, false) == "":
		errs.append("фундамент ставится внахлёст")
	for e in [["wall", p0 + Vector3(0, 0, -1.5), 0.0], ["wall", p0 + Vector3(-1.5, 0, 0), PI / 2.0], ["wall", p0 + Vector3(0, 0, 1.5), 0.0],
			["wall", p1 + Vector3(0, 0, -1.5), 0.0], ["window", p1 + Vector3(1.5, 0, 0), PI / 2.0], ["doorway", p1 + Vector3(0, 0, 1.5), 0.0],
			["stairs", p0, PI / 2.0], ["floor", p1 + Vector3(0, 3, 0), 0.0], ["door", p1 + Vector3(0, 0, 1.5), 0.0]]:
		_bcheck(errs, String(e[0]), e[1], float(e[2]))
	if Building.check(self, "wall", p0 + Vector3(0, 0, -1.5), 0.0, false) == "":
		errs.append("вторая стена встаёт на то же место")
	if Building.check(self, "floor", p0 + Vector3(0, 3, 0), 0.0, false) == "":
		errs.append("перекрытие ставится над лестницей")
	if Building.check(self, "floor", p1 + Vector3(6, 3, 0), 0.0, false) == "":
		errs.append("перекрытие висит в воздухе")
	if builds.size() != n0 + 11:
		errs.append("деталей %d вместо %d" % [builds.size() - n0, 11])
	await get_tree().physics_frame
	await get_tree().physics_frame
	# улучшения
	var f0 := _build_at(p0, "foundation")
	var f1 := _build_at(p1, "foundation")
	var w_back := _build_at(p0 + Vector3(0, 0, -1.5))
	var door := _build_at(p1 + Vector3(0, 0, 1.5), "door")
	var flr := _build_at(p1 + Vector3(0, 3, 0))
	if f0.is_empty() or f1.is_empty() or w_back.is_empty() or door.is_empty() or flr.is_empty():
		errs.append("не найдены детали дома")
		_log("BUILD ошибки: " + "; ".join(errs))
		return false
	var st0 := player.count("stones")
	for b in builds:
		var bp := String(b["piece"])
		if bp == "door":
			continue
		var t := "stone"
		if bp == "window":
			t = "metal"
		elif Building.is_edge(bp) and (b["base"] as Vector3).x < p0.x + 1.0:
			t = "wood"
		var c := Building.cost(bp, t)
		Building.pay(player, c)
		build_op(b, "upgrade", t, c)
	if String(w_back["tier"]) != "wood" or String(f0["tier"]) != "stone" or float(f0["hp"]) != 500.0:
		errs.append("улучшение: стена %s, фундамент %s (%d)" % [w_back["tier"], f0["tier"], int(f0["hp"])])
	if player.count("stones") >= st0:
		errs.append("улучшение до камня ничего не стоило")
	# ремонт киянкой
	build_op(w_back, "damage", 100.0)
	var hp_dmg := float(w_back["hp"])
	var wd0 := player.count("wood")
	Building.melee_hit(self, w_back, Items.WEAPONS["hammer"], "hammer", (w_back["base"] as Vector3) + Vector3(0, 1.5, 0))
	if float(w_back["hp"]) <= hp_dmg or player.count("wood") >= wd0:
		errs.append("ремонт: %d -> %d, дерево %d -> %d" % [int(hp_dmg), int(w_back["hp"]), wd0, player.count("wood")])
	# осада: обычный мертвец почти не берёт камень, дерево держит долго, громила бьёт в 7 раз сильнее
	var hp_w := float(w_back["hp"])
	damage_build(w_back, 10.0)
	var dw := hp_w - float(w_back["hp"])
	hp_w = float(w_back["hp"])
	damage_build(w_back, 10.0, true)
	var dwb := hp_w - float(w_back["hp"])
	var hp_s := float(f0["hp"])
	damage_build(f0, 10.0)
	var ds := hp_s - float(f0["hp"])
	if absf(dw - 1.2) > 0.01 or absf(dwb - 8.4) > 0.01 or absf(ds - 0.12) > 0.001:
		errs.append("осада: дерево %.2f, громила %.2f, камень %.3f" % [dw, dwb, ds])
	_log("осада: обычный зомби по дереву %.2f, громила %.2f, по камню %.3f за удар 10" % [dw, dwb, ds])
	# дверь и замок
	build_op(door, "toggle", "")
	var opened := bool(door["open"])
	build_op(door, "toggle", "")
	if not opened or bool(door["open"]):
		errs.append("дверь не открывается/закрывается")
	if prompt_for(door).find("Открыть") < 0:
		errs.append("подсказка двери: " + prompt_for(door))
	# NPC открывает незапертую дверь на своём пути, а через пару секунд она закрывается сама
	var npc: Actor = null
	for ac in actors:
		if is_instance_valid(ac) and ac.alive and not (ac is Trader):
			npc = ac
			break
	if npc != null:
		var npc_keep := npc.position
		var dbase: Vector3 = door["base"]
		npc.position = dbase + Vector3(0, 0.05, 1.2)
		await get_tree().physics_frame
		npc_try_door(npc, PI)
		if not bool(door["open"]):
			var dfrom := npc.position + Vector3(0, 1.0, 0)
			var dr := _ray(dfrom, dfrom + Vector3(0, 0, -1.7), 1)
			errs.append("NPC не открыл незапертую дверь (%s у %s, луч: %s, пещера %s)" % [npc.name, str(npc.position), str(dr.get("collider", "—")) + " " + str(dr.get("position", "")), str(Caves.cave_at(world, npc.position).get("name", "нет"))])
		npc.position = npc_keep
		# время закрытия — именно у этой двери; в проёме никого (по острову бродят NPC — на медленной машине кто-то
		# мог забрести к дому, тогда дверь законно не захлопывается)
		var n_entries := npc_doors.size()
		for e in npc_doors:
			if is_same(e[0], door):
				e[1] = elapsed - 1.0
		var dpp: Vector3 = door["pos"]
		var aside: Array = []
		for ac in actors:
			if is_instance_valid(ac) and ac.alive and Vector2(ac.position.x - dpp.x, ac.position.z - dpp.z).length() < 2.5:
				aside.append([ac, ac.position])
				ac.position += Vector3(0, 0, 60)
		var pl_keep := player.position
		if Vector2(player.position.x - dpp.x, player.position.z - dpp.z).length() < 2.5:
			player.position = dpp + Vector3(0, 0, 8)
		_tick_npc_doors()
		player.position = pl_keep
		for e in aside:
			(e[0] as Node3D).position = e[1]
		if bool(door["open"]):
			errs.append("дверь за NPC не закрылась (записей %d, в проёме было %d, замок «%s»)" % [n_entries, aside.size(), String(door["lock"])])
			Building.apply_op(self, door, "toggle", "", "")      # закрываем сами, чтобы проверки замка ниже не путались
	else:
		errs.append("нет NPC для проверки дверей")
	Building.apply_op(self, door, "lock", "Чужой", "Чужой")
	if npc != null:
		var npc_keep2 := npc.position
		npc.position = (door["base"] as Vector3) + Vector3(0, 0.05, 1.2)
		await get_tree().physics_frame
		npc_try_door(npc, PI)
		npc.position = npc_keep2
		if bool(door["open"]):
			errs.append("NPC открыл запертую дверь")
	if Building.apply_op(self, door, "toggle", "", net.my_name) == "" or bool(door["open"]):
		errs.append("чужой замок не держит дверь")
	if Building.apply_op(self, door, "toggle", "", "Чужой") != "" or not bool(door["open"]):
		errs.append("хозяин замка не открыл дверь")
	Building.apply_op(self, door, "toggle", "", "Чужой")
	# ящик не встаёт в стену
	if deploy_space_free(p0 + Vector3(0, 0, -1.45), "box"):
		errs.append("ящик ставится в стену")
	# метки на карте
	markers.clear()
	hud.markers_ui.add({"name": "Дом", "x": p0.x + 1.5, "z": p0.z, "col": 3, "shape": "home"})
	var mon0: Dictionary = world.monuments[0]
	hud.markers_ui.add({"name": String(mon0["name"]), "x": float(mon0["x"]), "z": float(mon0["z"]), "col": 1, "shape": "flag"})
	hud.markers_ui.add({"name": "", "x": p0.x + 60.0, "z": p0.z - 40.0, "col": 0, "shape": "danger"})
	if markers.size() != 3 or (SaveGame.collect(self)["player"]["markers"] as Array).size() != 3:
		errs.append("метки не сохраняются в партию")
	await _build_shots(p0, p1, w_back)
	await _test_beds(errs, p0)
	# обрушение: сносим правый фундамент — падает всё, что держалось только на нём
	build_op(f1, "demolish", "")
	await _frames(2)
	var left := builds.size() - n0
	if left != 5 or not door.get("removed", false) or not flr.get("removed", false) or w_back.get("removed", false):
		errs.append("обрушение: осталось %d деталей вместо 5" % left)
	if world.interactables.has(door):
		errs.append("снесённая дверь осталась в списке объектов")
	if errs.is_empty():
		_log("строительство: OK, деталей %d, меток %d" % [builds.size(), markers.size()])
		return true
	_log("BUILD ошибки: " + "; ".join(errs))
	return false

## Спальник и кровать: установка, возрождение (вещи — в рюкзак на месте гибели), перезарядка, сохранение
func _test_beds(errs: Array, p0: Vector3) -> void:
	var main0 := Inv.copy(player.main)
	var belt0 := Inv.copy(player.belt)
	var wear0 := Inv.copy(player.wear)
	var keep := player.position
	var bag_pos := Vector3(p0.x - 1.2, 0, p0.z + 7.0)
	var bed_pos := Vector3(p0.x + 2.2, 0, p0.z + 7.2)
	bag_pos.y = world.h(bag_pos.x, bag_pos.z)
	bed_pos.y = world.h(bed_pos.x, bed_pos.z)
	if not place_deploy("sleeping_bag", bag_pos, 0.3, true) or not place_deploy("bed", bed_pos, -0.2, true):
		errs.append("спальник/кровать не ставятся")
		return
	var pts := spawn_points()
	if pts.size() < 2:
		errs.append("мест возрождения %d вместо 2" % pts.size())
		return
	var bag_d: Dictionary = {}
	for d in deploys:
		if String(d["kind"]) == "sleeping_bag":
			bag_d = d
	if prompt_for(bag_d).find("Подобрать") < 0:
		errs.append("подсказка спальника: " + prompt_for(bag_d))
	if String(bag_d.get("owner", "")) != net.my_name:
		errs.append("хозяин спальника: '%s'" % String(bag_d.get("owner", "")))
	# «гибель» вдали от спальника
	player.position = keep
	player.give("wood", 77, true)
	var death_pos := player.position
	player.alive = false
	player.hp = 0.0
	await _bed_shots(bag_pos, bed_pos)
	var n_int := world.interactables.size()
	respawn_at(int(bag_d["nid"]))
	if not player.alive or Vector2(player.position.x - bag_pos.x, player.position.z - bag_pos.z).length() > 2.5:
		errs.append("возрождение на спальнике: жив %s, до спальника %.1f м" % [player.alive, Vector2(player.position.x - bag_pos.x, player.position.z - bag_pos.z).length()])
	if player.count("wood") != 0 or player.count("rock") != 1:
		errs.append("после возрождения: дерево %d, булыжник %d" % [player.count("wood"), player.count("rock")])
	var dropped: Dictionary = {}
	for it in world.interactables:
		if String(it.get("kind", "")) == "corpse" and (it["pos"] as Vector3).distance_to(death_pos) < 3.0:
			dropped = it
	if dropped.is_empty() or Inv.count(dropped["items"], "wood") < 77 or world.interactables.size() != n_int + 1:
		errs.append("рюкзак с вещами на месте гибели не появился")
	# перезарядка: сразу снова на этом спальнике нельзя
	var sp2 := spawn_points()
	var bag_left := 0.0
	for sp in sp2:
		if int(sp["nid"]) == int(bag_d["nid"]):
			bag_left = float(sp["left"])
	if bag_left < 100.0:
		errs.append("перезарядка спальника: %.0f с" % bag_left)
	player.alive = false
	var before := player.position
	respawn_at(int(bag_d["nid"]))
	if player.alive or player.position != before:
		errs.append("возрождение во время перезарядки")
	player.alive = true
	player.hp = 100000.0
	# хозяин спальника попадает в сохранение
	var deps: Array = SaveGame.collect_world(self, true)["deploys"]
	var saved_owner := false
	for dd in deps:
		if String(dd["kind"]) == "sleeping_bag" and String(dd.get("owner", "")) == net.my_name:
			saved_owner = true
	if not saved_owner:
		errs.append("хозяин спальника не сохраняется")
	if not dropped.is_empty():
		remove_interactable(dropped)
	player.main = main0
	player.belt = belt0
	player.wear = wear0
	player.changed()
	player.position = keep
	spawn_cool.clear()

## Снимки: спальник и кровать, экран смерти с кнопками возрождения
func _bed_shots(bag_pos: Vector3, bed_pos: Vector3) -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	var alive0 := player.alive
	var keep := player.position
	player.alive = true
	var c := (bag_pos + bed_pos) / 2.0
	var cam := c + Vector3(-2.5, 0, 4.2)
	player.position = Vector3(cam.x, world.h(cam.x, cam.z) + 0.2, cam.z)
	player.set_weapon("fists")
	world.player_pos = player.position
	_look_at(c + Vector3(0, 0.1, 0))
	await get_tree().physics_frame
	_update_look_target()
	hud.update_hud(0.0)
	await _frames(10)
	await _shot("14_beds")
	hud.set_target("")
	player.position = keep
	player.alive = alive0
	hud.death_stats.text = "Вы продержались %d дн. и %d ч." % [day - 1, int(hour)]
	hud.open_panel("death")
	await _frames(8)
	await _shot("14_death")
	hud.close_panel(true)

## Скриншоты дома, призрака детали, меню строительства и меток
func _build_shots(p0: Vector3, p1: Vector3, wall: Dictionary) -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	var keep := player.position
	hour = 13.0
	sky.update(hour)
	var c := (p0 + p1) / 2.0
	var cam := c + Vector3(-7.5, 0, 9.5)
	player.position = Vector3(cam.x, world.h(cam.x, cam.z) + 1.2, cam.z)
	player.set_weapon("fists")
	world.player_pos = player.position
	world.update(0.016, elapsed, sky.daylight, true)
	_look_at(c + Vector3(0, 1.8, 0))
	hud.update_hud(0.0)
	await _frames(12)
	await _shot("12_build")
	# призрак стены у края фундамента
	player.position = p1 + Vector3(1.0, 0.1, 5.0)
	player.set_weapon("building_plan")
	player.build_piece = "foundation"
	_look_at(p1 + Vector3(0.0, -0.1, 3.0))
	await get_tree().physics_frame
	Building.update_ghost(player, true)
	hud.update_hud(0.0)
	await _frames(8)
	await _shot("12_build_ghost")
	Building.update_ghost(player, false)
	hud.build_ui.open_pieces()
	await _frames(8)
	await _shot("12_build_menu")
	hud.close_panel(true)
	player.set_weapon("hammer")
	hud.build_ui.open_hammer(wall)
	await _frames(8)
	await _shot("12_hammer")
	hud.close_panel(true)
	# полоска здоровья стены над прицелом
	var wb: Vector3 = wall["base"]
	var wr := float(wall["rot"])
	var wn := Vector3(sin(wr), 0, cos(wr))
	var wcam := wb + wn * 2.6 + Vector3(0.6, 0, 0)
	if Vector2(wcam.x - c.x, wcam.z - c.z).length() < Vector2(wb.x - c.x, wb.z - c.z).length():
		wcam = wb - wn * 2.6 + Vector3(0.6, 0, 0)
	player.position = Vector3(wcam.x, maxf(wb.y, world.h(wcam.x, wcam.z)) + 0.1, wcam.z)
	_look_at(wb + Vector3(0, 1.4, 0))
	await get_tree().physics_frame
	_update_look_target()
	hud.update_hud(0.0)
	await _frames(8)
	await _shot("12_wall_hp")
	hud.set_target("")
	# метки: в мире, на компасе и на карте (с открытым редактором)
	player.set_weapon("fists")
	player.position = Vector3(c.x - 30.0, world.h(c.x - 30.0, c.z + 34.0) + 1.0, c.z + 34.0)
	_look_at(c + Vector3(0, 2.0, 0))
	hud.update_hud(0.0)
	await _frames(8)
	await _shot("13_marker_world")
	hud.open_map()
	hud.markers_ui._start_edit(0)
	await _frames(8)
	await _shot("13_map_markers")
	hud.markers_ui.cancel()
	hud.close_panel(true)
	player.position = keep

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
	# 0.32: верстак — из досок и гвоздей, топор — из заготовки клинка и выделанной кожи
	for id in ["planks", "nails"]:
		player.give(id, 100, true)
	player.give("blade", 2, true)
	player.give("tanned_leather", 2, true)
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
	climate_off = true
	sharks_off = true
	# старые сценарии рассчитаны на гибель без ранения и на тихий остров без самолётов и налётов
	downed_ok = false
	events.enabled = false
	if mon_only:
		await _mon_review()
		_log("MON REVIEW DONE")
		get_tree().quit(0)
		return
	var types := []
	for m in world.monuments:
		types.append(m["type"])
	_log("монументы: " + ", ".join(types))
	_log("NPC: %d, банд: %d, интерактивных объектов: %d" % [actors.size(), gangs.size(), world.interactables.size()])
	await _frames(10)
	_probe_nocol()
	await _sweep_doors()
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
	var build_ok: bool = await _test_building()
	if not build_ok:
		_log("BUILD FAIL")
		await _frames(2)
		get_tree().quit(7)
		return
	var npc_ok: bool = await _test_npc_v7()
	if not npc_ok:
		_log("NPC/SEA FAIL")
		await _frames(2)
		get_tree().quit(8)
		return
	var hunt_ok: bool = await _test_animals()
	if not hunt_ok:
		_log("ANIMALS/FISHING FAIL")
		await _frames(2)
		get_tree().quit(9)
		return
	var v9_ok: bool = await _test_v9()
	if not v9_ok:
		_log("V9 FAIL")
		await _frames(2)
		get_tree().quit(10)
		return
	var v10_ok: bool = await _test_v10()
	if not v10_ok:
		_log("V10 FAIL")
		await _frames(2)
		get_tree().quit(11)
		return
	var v11_ok: bool = await _test_v11()
	if not v11_ok:
		_log("V11 FAIL")
		await _frames(2)
		get_tree().quit(12)
		return
	var v12_ok: bool = await _test_v12()
	if not v12_ok:
		_log("V12 FAIL")
		await _frames(2)
		get_tree().quit(13)
		return
	var v13_ok: bool = await _test_v13()
	if not v13_ok:
		_log("V13 FAIL")
		await _frames(2)
		get_tree().quit(14)
		return
	var v14_ok: bool = await _test_v14()
	if not v14_ok:
		_log("V14 FAIL")
		await _frames(2)
		get_tree().quit(15)
		return
	var v15_ok: bool = await _test_v15()
	if not v15_ok:
		_log("V15 FAIL")
		await _frames(2)
		get_tree().quit(16)
		return
	var v152_ok: bool = await _test_v152()
	if not v152_ok:
		_log("V152 FAIL")
		await _frames(2)
		get_tree().quit(17)
		return
	var v16_ok: bool = await _test_v16()
	if not v16_ok:
		_log("V16 FAIL")
		await _frames(2)
		get_tree().quit(18)
		return
	var v17_ok: bool = await _test_v17()
	if not v17_ok:
		_log("V17 FAIL")
		await _frames(2)
		get_tree().quit(19)
		return
	var v18_ok: bool = await _test_v18()
	if not v18_ok:
		_log("V18 FAIL")
		await _frames(2)
		get_tree().quit(20)
		return
	var v20_ok: bool = await _test_v200()
	if not v20_ok:
		_log("V20 FAIL")
		await _frames(2)
		get_tree().quit(21)
		return
	var v21_ok: bool = await _test_v210()
	if not v21_ok:
		_log("V21 FAIL")
		await _frames(2)
		get_tree().quit(22)
		return
	var v22_ok: bool = await _test_v220()
	if not v22_ok:
		_log("V22 FAIL")
		await _frames(2)
		get_tree().quit(23)
		return
	var v23_ok: bool = await _test_v230()
	if not v23_ok:
		_log("V23 FAIL")
		await _frames(2)
		get_tree().quit(24)
		return
	var v25_ok: bool = await _test_v250()
	if not v25_ok:
		_log("V25 FAIL")
		await _frames(2)
		get_tree().quit(25)
		return
	var v26_ok: bool = await _test_v260()
	if not v26_ok:
		_log("V26 FAIL")
		await _frames(2)
		get_tree().quit(26)
		return
	var v261_ok: bool = await _test_v261()
	if not v261_ok:
		_log("V261 FAIL")
		await _frames(2)
		get_tree().quit(27)
		return
	var v27_ok: bool = await _test_v270()
	if not v27_ok:
		_log("V27 FAIL")
		await _frames(2)
		get_tree().quit(28)
		return
	var v28_ok: bool = await _test_v280()
	if not v28_ok:
		_log("V28 FAIL")
		await _frames(2)
		get_tree().quit(29)
		return
	var v281_ok: bool = await _test_v281()
	if not v281_ok:
		_log("V28.1 FAIL")
		await _frames(2)
		get_tree().quit(30)
		return
	var v290_ok: bool = await _test_v290()
	if not v290_ok:
		_log("V29 FAIL")
		await _frames(2)
		get_tree().quit(31)
		return
	var v300_ok: bool = await _test_v300()
	if not v300_ok:
		_log("V30 FAIL")
		await _frames(2)
		get_tree().quit(32)
		return
	var v310_ok: bool = await _test_v310()
	if not v310_ok:
		_log("V31 FAIL")
		await _frames(2)
		get_tree().quit(33)
		return
	var v320_ok: bool = await _test_v320()
	if not v320_ok:
		_log("V32 FAIL")
		await _frames(2)
		get_tree().quit(34)
		return
	var v330_ok: bool = await _test_v330()
	if not v330_ok:
		_log("V33 FAIL")
		await _frames(2)
		get_tree().quit(35)
		return
	var v360_ok: bool = await _test_v360()
	if not v360_ok:
		_log("V36 FAIL")
		await _frames(2)
		get_tree().quit(36)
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
			player.position = (d["base"] as Vector3) + Vector3(1.5, 0.3, 1.5)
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
	await _net_shot()
	await _vm_shots()
	await _res_shots()
	await _mon_shots()
	await _v20_shots()
	var save_ok: bool = await _test_save_load()
	if not save_ok:
		_log("SAVE/LOAD FAIL")
		await _frames(2)
		get_tree().quit(4)
		return
	_log("AUTOTEST OK %d" % errors_before)
	await _frames(5)
	get_tree().quit(0)
