class_name DevConsole
extends RefCounted
## Консоль разработчика (0.28.1): [Ё] / [`] или [F1]. Команды для проверки и отладки: выдать предметы,
## вылечиться, бессмертие, полёт сквозь стены, телепорт, время, погода, звери и враги, изучить всё,
## поставить постройку, заправить машину, скорость времени. В сетевой игре команды-читы — только у хозяина.
## ↑/↓ — прошлые команды, Tab — дописать команду или id предмета, Esc / Ё — закрыть.

const MAX_LINES := 300
## [имена (первое — основное), аргументы, описание, чит ли (в сети — только хозяину)]
const CMDS := [
	[["help", "помощь", "?"], "[команда]", "список команд или справка по одной", false],
	[["clear", "очистить", "cls"], "", "очистить консоль", false],
	[["give", "дать"], "<предмет> [кол-во]", "выдать предмет: id или часть названия (give бинт 5)", true],
	[["items", "предметы"], "[фильтр]", "найти id предметов по названию", false],
	[["kit", "набор"], "", "инструменты, оружие, патроны, аптечки и еда", true],
	[["res", "ресурсы"], "[кол-во]", "дерево, камень, металлолом, ткань, верёвка, детали, бензин и др. (по 1000)", true],
	[["heal", "лечить"], "", "полное здоровье, сытость и вода, снять отравление, поднять раненого", true],
	[["god", "бог"], "", "бессмертие: урон, голод, жажда и холод не действуют (вкл/выкл)", true],
	[["fly", "noclip", "полёт"], "", "полёт сквозь стены: WASD, пробел — вверх, C — вниз, Shift — быстрее (вкл/выкл)", true],
	[["tp", "тп"], "<x> <z> | <место>", "телепорт по координатам или к монументу (tp маяк); без аргументов — список мест", true],
	[["pos", "где"], "", "координаты, высота и биом", false],
	[["time", "время"], "<час> | day | night", "поставить время суток (time 6.5, time night)", true],
	[["weather", "погода"], "<clear|cloudy|rain|storm|fog>", "сменить погоду сразу", true],
	[["spawn", "создать"], "<вид> [кол-во]", "zombie, brute, bandit, wolf, boar, deer, shark — перед вами", true],
	[["kill", "убить"], "[радиус]", "убить врагов и зверей вокруг (по умолчанию 60 м)", true],
	[["learn", "изучить"], "[all | id]", "изучить все чертежи или один", true],
	[["deploy", "поставить"], "<вид>", "поставить постройку перед собой: car, motorbike, furnace, box…", true],
	[["fuel", "бак"], "", "заправить и починить машину или лодку, в которой (или у которой) вы", true],
	[["timescale", "скорость"], "<0.1–10>", "скорость игрового времени (1 — обычная)", true],
	[["fps"], "", "кадров в секунду", false],
	[["seed", "сид"], "", "сид острова", false],
	[["save", "сохранить"], "", "быстрое сохранение", false],
]
const SPAWN_KINDS := ["zombie", "brute", "bandit", "wolf", "boar", "deer", "shark", "lurker"]
const KIT := {"hatchet": 1, "pickaxe": 1, "rifle": 1, "ammo_rifle": 60, "pistol": 1, "ammo_pistol": 60, "medkit": 5,
	"bandage": 10, "canned": 6, "water": 4, "torch": 1, "hammer": 1}
const RES := ["wood", "stones", "metal_frag", "cloth", "rope", "metal_ore", "sulfur_ore", "charcoal", "hide", "gears", "pipe", "spring", "gasoline"]

var hud
var game
var root: Control
var out: RichTextLabel
var input: LineEdit
var history: Array = []       # введённые команды (для ↑/↓)
var lines: Array = []         # строки вывода (без разметки — для автотеста)
var _hist_i := -1

func _init(h) -> void:
	hud = h
	game = h.game

func build() -> void:
	root = hud._screen("console", 0.0)
	var pc := PanelContainer.new()
	pc.set_anchors_preset(Control.PRESET_TOP_WIDE)
	pc.offset_bottom = 430
	pc.add_theme_stylebox_override("panel", Hud._sb(Color(0.02, 0.025, 0.03, 0.92), 0, Color(0.97, 0.66, 0.26, 0.5), 0, 10))
	root.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pc.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	head.add_child(hud._label("Консоль разработчика", 16, Hud.C_ACC, hud.f_bold))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(hud._label("help — команды · Tab — дописать · ↑/↓ — прошлые · Esc или Ё — закрыть", 13, Hud.C_DIM))
	out = RichTextLabel.new()
	out.bbcode_enabled = true
	out.scroll_following = true
	out.selection_enabled = true
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	out.add_theme_font_size_override("normal_font_size", 15)
	out.add_theme_font_size_override("bold_font_size", 15)
	out.add_theme_font_override("normal_font", hud.f_body)
	out.add_theme_font_override("bold_font", hud.f_bold)
	vb.add_child(out)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	vb.add_child(row)
	row.add_child(hud._label(">", 18, Hud.C_ACC, hud.f_bold))
	input = LineEdit.new()
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 16)
	input.context_menu_enabled = false
	input.placeholder_text = "команда… (help — список)"
	input.text_submitted.connect(_submit)
	input.gui_input.connect(_key)
	row.add_child(input)
	print_line("Консоль разработчика. Введите [b]help[/b], чтобы увидеть команды.", Hud.C_DIM)

func is_open() -> bool:
	return hud.panel == "console"

func toggle() -> void:
	if is_open():
		close()
	else:
		open_console()

func open_console() -> void:
	if not game.running or (hud.panel != "" and hud.panel != "pause"):
		return
	hud.open_panel("console")
	input.text = ""
	_hist_i = -1
	input.call_deferred("grab_focus")
	# клавиша открытия могла напечатать «ё» или «`» — сотрём после ввода
	input.call_deferred("clear")

func close() -> void:
	if not is_open():
		return
	input.release_focus()
	hud.close_panel()

## Открывает или закрывает консоль клавиша Ё (` на английской раскладке) или F1
static func is_toggle_key(k: InputEventKey) -> bool:
	return k != null and k.pressed and not k.echo and (k.physical_keycode == KEY_QUOTELEFT or k.keycode == KEY_F1)

func _key(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed:
		return
	if k.keycode == KEY_ESCAPE or is_toggle_key(k):
		close()
		input.accept_event()
	elif k.keycode == KEY_UP:
		if not history.is_empty():
			_hist_i = history.size() - 1 if _hist_i < 0 else maxi(0, _hist_i - 1)
			input.text = String(history[_hist_i])
			input.caret_column = input.text.length()
		input.accept_event()
	elif k.keycode == KEY_DOWN:
		if _hist_i >= 0:
			_hist_i += 1
			if _hist_i >= history.size():
				_hist_i = -1
				input.text = ""
			else:
				input.text = String(history[_hist_i])
			input.caret_column = input.text.length()
		input.accept_event()
	elif k.keycode == KEY_TAB:
		input.text = complete(input.text)
		input.caret_column = input.text.length()
		input.accept_event()

func _submit(text: String) -> void:
	input.text = ""
	_hist_i = -1
	run(text)
	input.call_deferred("grab_focus")

## Строка в консоль (можно с BBCode)
func print_line(text: String, col: Color = Hud.C_TEXT) -> void:
	lines.append(text)
	if lines.size() > MAX_LINES:
		lines = lines.slice(lines.size() - MAX_LINES)
	if out != null:
		out.append_text("[color=#%s]%s[/color]\n" % [col.to_html(false), text])
		if out.get_paragraph_count() > MAX_LINES + 50:
			out.remove_paragraph(0)

func ok(text: String) -> void:
	print_line(text, Hud.C_GOOD)

func err(text: String) -> void:
	print_line(text, Hud.C_WARN)

func last() -> String:
	return String(lines.back()) if not lines.is_empty() else ""

static func find_cmd(name: String) -> Array:
	var n := name.to_lower()
	for c in CMDS:
		if (c[0] as Array).has(n):
			return c
	return []

# ---------------- дополнение по Tab ----------------
func complete(text: String) -> String:
	var parts := text.split(" ", true)
	if parts.size() <= 1:
		var pre := text.strip_edges().to_lower()
		var found := _matches(pre, _all_names())
		return _apply(found, pre, "", true)
	var c := find_cmd(String(parts[0]))
	if c.is_empty():
		return text
	var pool: Array = []
	match String(c[0][0]):
		"give":
			pool = Items.ITEMS.keys()
		"learn":
			pool = ["all"] + Crafting.RECIPES.keys()
		"spawn":
			pool = SPAWN_KINDS
		"weather":
			pool = Weather.KINDS
		"deploy":
			pool = Deploy.NAMES.keys()
		"time":
			pool = ["day", "night"]
		"help":
			pool = _all_names()
	var arg := String(parts[1]).to_lower()
	var found2 := _matches(arg, pool)
	return _apply(found2, arg, String(parts[0]) + " ", parts.size() == 2)

func _all_names() -> Array:
	var a: Array = []
	for c in CMDS:
		a.append_array(c[0])
	return a

static func _matches(pre: String, pool: Array) -> Array:
	var r: Array = []
	for p in pool:
		if String(p).begins_with(pre):
			r.append(String(p))
	r.sort()
	return r

func _apply(found: Array, pre: String, head: String, add_space: bool) -> String:
	if found.is_empty():
		return head + pre
	if found.size() == 1:
		return head + String(found[0]) + (" " if add_space else "")
	# общий префикс; остальные варианты — в консоль
	var common := String(found[0])
	for f in found:
		while not String(f).begins_with(common):
			common = common.left(common.length() - 1)
	print_line("  " + "  ".join(PackedStringArray(found.slice(0, 40))) + (" …" if found.size() > 40 else ""), Hud.C_DIM)
	return head + common

# ---------------- выполнение ----------------
func run(text: String) -> void:
	text = text.strip_edges()
	if text == "":
		return
	if history.is_empty() or String(history.back()) != text:
		history.append(text)
	print_line("> " + text.replace("[", "[lb]"), Hud.C_ACC)
	var w := text.split(" ", false)
	var c := find_cmd(String(w[0]))
	if c.is_empty():
		err("Нет такой команды: «%s». Список — help" % String(w[0]).replace("[", "[lb]"))
		return
	var args: Array = []
	for i in range(1, w.size()):
		args.append(String(w[i]))
	if bool(c[3]) and game.net.mode == "client":
		err("В сетевой игре эта команда доступна только хозяину")
		return
	var p = game.player
	if bool(c[3]) and (p == null or not is_instance_valid(p)):
		err("Сначала начните игру")
		return
	call("_c_" + String(c[0][0]), args)
	if bool(c[3]) and p != null and is_instance_valid(p):
		p.changed()

func _c_help(a: Array) -> void:
	if not a.is_empty():
		var c := find_cmd(String(a[0]))
		if c.is_empty():
			err("Нет такой команды: " + String(a[0]))
			return
		print_line("[b]%s[/b] %s — %s" % [String(c[0][0]), String(c[1]).replace("[", "[lb]"), String(c[2])])
		if (c[0] as Array).size() > 1:
			print_line("  можно и так: " + ", ".join(PackedStringArray((c[0] as Array).slice(1))), Hud.C_DIM)
		return
	print_line("Команды (в скобках — по-русски):", Hud.C_DIM)
	for c in CMDS:
		var alias := ""
		if (c[0] as Array).size() > 1:
			alias = " (%s)" % String(c[0][1])
		print_line("  [b]%s[/b]%s %s — %s" % [String(c[0][0]), alias, String(c[1]).replace("[", "[lb]"), String(c[2])])

func _c_clear(_a: Array) -> void:
	lines.clear()
	if out != null:
		out.clear()

## Предмет по id или части названия: [id] или список подходящих
func find_items(q: String) -> Array:
	var ql := q.to_lower()
	if Items.ITEMS.has(ql):
		return [ql]
	var r: Array = []
	for id in Items.ITEMS:
		var nm := String(Items.ITEMS[id]["name"]).to_lower()
		if nm == ql:
			return [String(id)]
		if String(id).contains(ql) or nm.contains(ql):
			r.append(String(id))
	r.sort()
	return r

func _c_give(a: Array) -> void:
	if a.is_empty():
		err("Какой предмет? Например: give wood 500, give бинт 5. Найти id — items <слово>")
		return
	var n := 1
	var words := a.duplicate()
	if words.size() > 1 and String(words.back()).is_valid_int():
		n = clampi(int(words.pop_back()), 1, 100000)
	var found := find_items(" ".join(PackedStringArray(words)))
	if found.is_empty():
		err("Нет предмета «%s». Поиск — items <слово>" % " ".join(PackedStringArray(words)))
		return
	if found.size() > 1:
		err("Подходит несколько: " + ", ".join(PackedStringArray(found.slice(0, 12).map(func(x): return "%s (%s)" % [x, Items.item_name(String(x))]))) + (" …" if found.size() > 12 else ""))
		return
	var id := String(found[0])
	var left: int = game.player.give(id, n, true)
	ok("Выдано: %s ×%d%s" % [Items.item_name(id), n - left, (" (%d не влезло — на земле)" % left) if left > 0 else ""])

func _c_items(a: Array) -> void:
	var q := " ".join(PackedStringArray(a)).to_lower()
	var ids: Array = Items.ITEMS.keys() if q == "" else find_items(q)
	ids.sort()
	if ids.is_empty():
		err("Ничего не нашлось")
		return
	for id in ids.slice(0, 60):
		print_line("  %s — %s" % [String(id), Items.item_name(String(id))])
	if ids.size() > 60:
		print_line("  … и ещё %d, уточните поиск" % (ids.size() - 60), Hud.C_DIM)

func _c_kit(_a: Array) -> void:
	for id in KIT:
		if Items.ITEMS.has(id):
			game.player.give(String(id), int(KIT[id]), true)
	ok("Выдан набор: инструменты, оружие, патроны, аптечки, еда и вода")

func _c_res(a: Array) -> void:
	var n := clampi(int(a[0]), 1, 100000) if not a.is_empty() and String(a[0]).is_valid_int() else 1000
	for id in RES:
		if Items.ITEMS.has(id):
			game.player.give(String(id), n, true)
	ok("Выдано по %d: %s" % [n, ", ".join(PackedStringArray(RES.filter(func(x): return Items.ITEMS.has(x)).map(func(x): return Items.item_name(String(x)))))])

func _c_heal(_a: Array) -> void:
	var p = game.player
	if not p.alive:
		err("Вы погибли — лечение не поможет, очнитесь заново")
		return
	if p.downed:
		p.get_up(100.0, "")
	p.hp = 100.0
	p.food = 100.0
	p.water = 100.0
	p.stamina = 100.0
	p.cure_poison()
	p.nausea_t = 0.0
	p.temp = 22.0
	p.wet = 0.0
	ok("Здоровье, сытость и вода — полные, отравление снято")

func _c_god(_a: Array) -> void:
	var p = game.player
	p.god = not p.god
	if p.god:
		_c_heal([])
	ok("Бессмертие: " + ("включено" if p.god else "выключено"))

func _c_fly(_a: Array) -> void:
	var p = game.player
	if p.riding():
		p.dismount(true)
	if p.seated():
		p.stand_up()
	p.set_fly(not p.fly)
	ok("Полёт сквозь стены: " + ("включён (пробел — вверх, C — вниз, Shift — быстрее)" if p.fly else "выключен"))

func _c_tp(a: Array) -> void:
	var w = game.world
	if a.is_empty():
		print_line("Места (tp <часть названия>):", Hud.C_DIM)
		for m in w.monuments:
			print_line("  %s — %d, %d" % [String(m["name"]), roundi(float(m["x"])), roundi(float(m["z"]))])
		print_line("  или координаты: tp <x> <z>", Hud.C_DIM)
		return
	var x := 0.0
	var z := 0.0
	var what := ""
	if a.size() >= 2 and String(a[0]).is_valid_float() and String(a[1]).is_valid_float():
		x = float(a[0])
		z = float(a[1])
		what = "%d, %d" % [roundi(x), roundi(z)]
	else:
		var q := " ".join(PackedStringArray(a)).to_lower()
		var hit = null
		for m in w.monuments:
			if String(m["name"]).to_lower().contains(q) or String(m["type"]).to_lower().contains(q):
				hit = m
				break
		if hit == null:
			err("Нет места «%s». Список — tp" % q)
			return
		# к краю монумента, а не в его центр (там бывают стены и крыши)
		var r := float(hit.get("r", 20.0)) + 6.0
		x = float(hit["x"]) + r
		z = float(hit["z"])
		what = String(hit["name"])
	var lim := Terrain.ISLAND_RADIUS * 1.6
	if Vector2(x, z).length() > lim:
		err("Слишком далеко: остров — в радиусе %d м от центра" % roundi(lim))
		return
	teleport(Vector3(x, 0, z))
	ok("Телепорт: %s (высота %.1f м)" % [what, float(game.player.position.y)])

func teleport(p: Vector3) -> void:
	var pl = game.player
	if pl.riding():
		pl.dismount(true)
	if pl.seated():
		pl.stand_up()
	var hh: float = game.world.h(p.x, p.z)
	pl.position = Vector3(p.x, maxf(hh, Player.WATER_Y) + 0.4, p.z)
	pl.velocity = Vector3.ZERO
	pl.fall_vy = 0.0
	pl.was_on_floor = false

func _c_pos(_a: Array) -> void:
	var p = game.player
	if p == null or not is_instance_valid(p):
		err("Игра не начата")
		return
	var pp: Vector3 = p.position
	var b: int = game.world.terrain.biome(pp.x, pp.z)
	print_line("x %.1f, z %.1f, высота %.1f (земля %.1f) · %s · смотрите на %d°" % [pp.x, pp.z, pp.y, float(game.world.h(pp.x, pp.z)), Terrain.biome_name(b), posmod(roundi(rad_to_deg(-float(p.yaw))), 360)])

func _c_time(a: Array) -> void:
	if a.is_empty():
		print_line("Сейчас %02d:%02d, день %d" % [int(game.hour), int(fmod(game.hour, 1.0) * 60.0), int(game.day)])
		return
	var s := String(a[0]).to_lower()
	var h := -1.0
	if s == "day" or s == "день":
		h = 12.0
	elif s == "night" or s == "ночь":
		h = 23.0
	elif s == "morning" or s == "утро":
		h = 7.0
	elif s.is_valid_float():
		h = float(s)
	elif s.contains(":") and s.get_slice(":", 0).is_valid_int():
		h = float(s.get_slice(":", 0)) + float(s.get_slice(":", 1)) / 60.0
	if h < 0.0 or h >= 24.0:
		err("Час от 0 до 24, или day / night / morning")
		return
	game.hour = h       # гостям время приходит само со снимками хозяина
	ok("Время: %02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)])

func _c_weather(a: Array) -> void:
	var wth = game.weather
	if a.is_empty():
		print_line("Погода: %s (ещё %d с). Можно: %s" % [Weather.NAMES.get(wth.kind, wth.kind), roundi(float(wth.t_left)), ", ".join(PackedStringArray(Weather.KINDS))])
		return
	var kd := String(a[0]).to_lower()
	var ru := {"ясно": "clear", "облачно": "cloudy", "дождь": "rain", "гроза": "storm", "туман": "fog"}
	kd = String(ru.get(kd, kd))
	if not Weather.NAMES.has(kd):
		err("Погода бывает: " + ", ".join(PackedStringArray(Weather.KINDS)))
		return
	var dur: Array = Weather.DUR[kd]
	var d := float(dur[1])
	# сразу в полную силу: будто погода идёт уже RAMP секунд
	wth.set_state(kd, d, d + Weather.RAMP)
	game.net.send_weather()
	ok("Погода: %s на %d с" % [String(Weather.NAMES[kd]), roundi(d)])

func _c_spawn(a: Array) -> void:
	if a.is_empty():
		err("Кого? " + ", ".join(PackedStringArray(SPAWN_KINDS)))
		return
	var kind := String(a[0]).to_lower()
	var ru := {"зомби": "zombie", "мертвец": "zombie", "громила": "brute", "бандит": "bandit", "волк": "wolf", "кабан": "boar", "олень": "deer", "акула": "shark", "пещерник": "lurker"}
	kind = String(ru.get(kind, kind))
	if not SPAWN_KINDS.has(kind):
		err("Не знаю «%s». Можно: %s" % [kind, ", ".join(PackedStringArray(SPAWN_KINDS))])
		return
	var n := clampi(int(a[1]), 1, 30) if a.size() > 1 and String(a[1]).is_valid_int() else 1
	var p = game.player
	var made := 0
	for i in n:
		var ang := float(p.yaw) + (float(i) - float(n - 1) * 0.5) * 0.25
		var pos: Vector3 = p.position + Vector3(-sin(ang), 0, -cos(ang)) * (7.0 + float(i % 3))
		pos.y = game.world.h(pos.x, pos.z)
		if kind == "shark":
			if pos.y > -2.0:
				err("Акуле нужна глубокая вода перед вами")
				return
			game.spawn_shark(Vector3(pos.x, Player.WATER_Y - 1.0, pos.z))
		elif kind == "wolf" or kind == "boar" or kind == "deer" or kind == "lurker":
			game.spawn_animal(kind, pos)
		elif kind == "bandit":
			var b := Bandit.new()
			b.setup_bandit(game, pos, null)
			game.actors.append(b)
		else:
			var zb := Zombie.new()
			zb.setup_zombie(game, pos, int(game.day))
			if kind == "brute":
				zb.make_brute()
			game.actors.append(zb)
		made += 1
	ok("Создано: %s ×%d" % [kind, made])

func _c_kill(a: Array) -> void:
	var r := clampf(float(a[0]), 1.0, 2000.0) if not a.is_empty() and String(a[0]).is_valid_float() else 60.0
	var p = game.player
	var n := 0
	for act in game.actors.duplicate():
		if not is_instance_valid(act) or not act.alive or act.removed:
			continue
		if not (String(act.faction) in ["zombie", "bandit", "animal", "shark"]):
			continue
		if act.position.distance_to(p.position) > r:
			continue
		var dir: Vector3 = (act.position - p.position).normalized()
		game.damage_actor(act, 1000000.0, p, dir)
		n += 1
	ok("Убито: %d (в радиусе %d м)" % [n, roundi(r)])

func _c_learn(a: Array) -> void:
	var p = game.player
	var what := String(a[0]).to_lower() if not a.is_empty() else "all"
	if what == "all" or what == "всё" or what == "все":
		var n := 0
		for rid in Crafting.RECIPES:
			if not p.known.has(rid):
				p.known.append(rid)
				n += 1
		ok("Изучено чертежей: %d (всего %d)" % [n, Crafting.RECIPES.size()])
		return
	if not Crafting.RECIPES.has(what):
		err("Нет рецепта «%s»" % what)
		return
	if not p.known.has(what):
		p.known.append(what)
	ok("Изучено: " + Items.item_name(what))

func _c_deploy(a: Array) -> void:
	if a.is_empty():
		err("Что поставить? " + ", ".join(PackedStringArray(Deploy.NAMES.keys())))
		return
	var kind := String(a[0]).to_lower()
	if not Deploy.SIZES.has(kind):
		for k in Deploy.NAMES:
			if String(Deploy.NAMES[k]).to_lower().contains(kind):
				kind = String(k)
				break
	if not Deploy.SIZES.has(kind):
		err("Нет постройки «%s». Можно: %s" % [kind, ", ".join(PackedStringArray(Deploy.NAMES.keys()))])
		return
	var p = game.player
	var half: Vector2 = Deploy.half_size(kind)
	var dist := maxf(half.x, half.y) + 1.6
	var fwd := Vector3(-sin(float(p.yaw)), 0, -cos(float(p.yaw)))
	var pos: Vector3 = p.position + fwd * dist
	pos.y = game.world.h(pos.x, pos.z)
	var rot := float(p.yaw) if Vehicles.is_vehicle(kind) or Deploy.is_boat(kind) else float(p.yaw) + PI
	if Deploy.is_boat(kind) and pos.y > -0.3:
		err("Лодку — на воду: подойдите к берегу")
		return
	if Deploy.is_boat(kind):
		pos.y = Player.WATER_Y
	var why: String = game.deploy_block_reason(pos, kind, false, rot)
	if why != "":
		err("Не поставить: " + why)
		return
	if game.place_deploy(kind, pos, rot, true):
		ok("Поставлено: " + String(Deploy.NAMES[kind]))
	else:
		err("Не получилось поставить")

func _c_fuel(_a: Array) -> void:
	var p = game.player
	var d: Dictionary = p.boat if p.riding() else {}
	if d.is_empty():
		var best := 8.0
		for dp in game.deploys:
			if Deploy.is_ride(String(dp["kind"])):
				var dd: float = (dp["base"] as Vector3).distance_to(p.position)
				if dd < best:
					best = dd
					d = dp
	if d.is_empty():
		err("Рядом нет машины или лодки")
		return
	d["fuel"] = float(d.get("fuel", 0.0)) + 600.0
	d["hp"] = Deploy.ride_hp(String(d["kind"]))
	game.net.send_boat(d, true)
	game.world.mark(d)
	ok("%s: прочность полная, в баке %d с" % [String(d["name"]), ceili(float(d["fuel"]))])

func _c_timescale(a: Array) -> void:
	if a.is_empty() or not String(a[0]).is_valid_float():
		print_line("Скорость времени: %.2f. Поставить: timescale 2" % Engine.time_scale)
		return
	if game.net.mode != "":
		err("В сетевой игре скорость времени не меняется")
		return
	Engine.time_scale = clampf(float(a[0]), 0.1, 10.0)
	ok("Скорость времени: %.2f" % Engine.time_scale)

func _c_fps(_a: Array) -> void:
	print_line("%d кадров/с · NPC %d · построек %d" % [Engine.get_frames_per_second(), game.actors.size(), game.deploys.size()])

func _c_seed(_a: Array) -> void:
	print_line("Сид острова: %d" % int(game.seed_v))

func _c_save(_a: Array) -> void:
	if game.net.mode == "client":
		err("Сохраняет хозяин игры")
		return
	if game.save_game(true):
		ok("Сохранено")
	else:
		err("Не сохранилось")
