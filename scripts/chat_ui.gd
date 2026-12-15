class_name ChatUI
extends RefCounted
## Чат (0.27): [Enter] — написать, в строке [Tab] — всем / только команде, [Esc] — отмена.
## Сообщения висят слева над подсказками и видны над головой игрока. Команды: /команда, /выйти, /помощь.
## Быстрые фразы [T] — то же колесо, что у эмоций; «Помогите!», «Враги!», «Сюда!» ставят метку места на компас.

const LIFE := 16.0            # сколько секунд сообщение видно, пока чат закрыт
const MAX_LINES := 10
const PING_LIFE := 30.0
const PHRASES := [
	{"id": "help", "name": "Помогите!", "shape": "cross", "col": 0, "ping": true},
	{"id": "enemy", "name": "Враги!", "shape": "danger", "col": 0, "ping": true},
	{"id": "here", "name": "Сюда!", "shape": "flag", "col": 2, "ping": true},
	{"id": "follow", "name": "За мной!", "shape": "arrow", "col": 4, "ping": false},
	{"id": "wait", "name": "Жду здесь", "shape": "pin", "col": 5, "ping": true},
	{"id": "back", "name": "Отходим!", "shape": "home", "col": 1, "ping": false},
	{"id": "ammo", "name": "Нужны патроны", "shape": "bubble", "col": 1, "ping": false},
	{"id": "loot", "name": "Есть добыча", "shape": "star", "col": 2, "ping": true},
	{"id": "thanks", "name": "Спасибо!", "shape": "check", "col": 3, "ping": false},
	{"id": "no", "name": "Нет", "shape": "cross", "col": 7, "ping": false},
]

var hud
var game
var log_box: VBoxContainer
var row: PanelContainer
var input: LineEdit
var chan_lbl: Label
var open := false
var team_mode := false
var pings: Array = []         # [{x, z, shape, col, name, ev, until}]
var history: Array = []       # последние строки (для автотеста и пролистывания)

func _init(h) -> void:
	hud = h
	game = h.game

static func phrase(id: String) -> Dictionary:
	for p in PHRASES:
		if String(p["id"]) == id:
			return p
	return {}

func build(parent: Control) -> void:
	log_box = VBoxContainer.new()
	log_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	log_box.position = Vector2(20, -662)
	log_box.size = Vector2(540, 196)
	log_box.alignment = BoxContainer.ALIGNMENT_END
	log_box.add_theme_constant_override("separation", 2)
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(log_box)
	row = PanelContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	row.position = Vector2(20, -462)
	row.size = Vector2(540, 38)
	row.add_theme_stylebox_override("panel", Hud._sb(Color(0.03, 0.035, 0.04, 0.82), 6, Color(1, 1, 1, 0.18), 1, 4))
	row.visible = false
	parent.add_child(row)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	row.add_child(hb)
	chan_lbl = hud._label("Всем:", 16, Hud.C_ACC, hud.f_bold)
	hb.add_child(chan_lbl)
	input = LineEdit.new()
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.max_length = Net.CHAT_MAX
	input.placeholder_text = "Enter — отправить · Tab — всем/команде · Esc — отмена"
	input.add_theme_font_size_override("font_size", 16)
	input.context_menu_enabled = false
	input.text_submitted.connect(_submit)
	input.gui_input.connect(_key)
	hb.add_child(input)

func open_chat() -> void:
	if open:
		return
	open = true
	team_mode = team_mode and _in_team()
	_refresh_chan()
	input.text = ""
	row.visible = true
	input.grab_focus()
	_fade(true)

func close() -> void:
	if not open:
		return
	open = false
	row.visible = false
	input.release_focus()
	_fade(true)

func _in_team() -> bool:
	return game.net.mode != "" and game.net.team_of(game.net.my_name) != 0

func _refresh_chan() -> void:
	chan_lbl.text = "Команде:" if team_mode else "Всем:"
	chan_lbl.add_theme_color_override("font_color", Hud.C_GOOD if team_mode else Hud.C_ACC)

func _key(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed:
		return
	if k.keycode == KEY_ESCAPE:
		close()
		input.accept_event()
	elif k.keycode == KEY_TAB:
		if _in_team():
			team_mode = not team_mode
			_refresh_chan()
		else:
			hud.hint_once("chat_team", "Вы не в команде — сообщения видят все. Позовите игрока: подойдите и нажмите [E]")
		input.accept_event()

func _submit(text: String) -> void:
	close()
	text = text.strip_edges()
	if text == "":
		return
	if text.begins_with("/"):
		command(text)
		return
	game.net.send_chat(text, team_mode)

## Команды чата
func command(text: String) -> void:
	var w := text.substr(1).strip_edges().to_lower().split(" ", false)
	var c := String(w[0]) if w.size() > 0 else ""
	var net = game.net
	match c:
		"команда", "team", "к":
			if net.mode == "":
				hud.message("Команда собирается только в сетевой игре", "info")
			elif net.team_of(net.my_name) == 0:
				hud.message("Вы не в команде. Подойдите к игроку и нажмите [E], чтобы позвать его", "info")
			else:
				hud.message("Ваша команда: %s" % ", ".join(PackedStringArray(net.team_members(net.team_of(net.my_name)))), "good")
		"выйти", "leave":
			net.team_request("leave")
		"принять", "accept":
			if net.has_invite():
				net.team_request("accept", net.invite_from)
			else:
				hud.message("Приглашений в команду нет", "info")
		_:
			hud.message("Чат: [Enter] — написать, [Tab] в строке — всем или команде, [T] — быстрые фразы. Команды: /команда, /принять, /выйти", "info")

## Пришло сообщение (у всех, включая автора): строка в чат, облачко над головой, метка места у быстрых фраз
func add(from: int, nm: String, text: String, team_only: bool, ping: String, at: Vector3) -> void:
	var mine: bool = from == game.net.my_id()
	var who := nm.replace("[", "(")
	var body := text.replace("[", "[lb]")
	var col := "#9be07a" if team_only else ("#f7c46a" if mine else "#ffe2a8")
	var line := "%s[color=%s]%s[/color]: %s" % ["[color=#9be07a][lb]Команде][/color] " if team_only else "", col, who, body]
	history.append("%s%s: %s" % ["(команде) " if team_only else "", nm, text])
	if history.size() > 50:
		history.pop_front()
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", Hud._sb(Color(0.03, 0.035, 0.04, 0.55), 5, Color.TRANSPARENT, 0, 4))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("normal_font", hud.f_body)
	l.add_theme_font_size_override("normal_font_size", 16)
	l.add_theme_color_override("default_color", Hud.C_TEXT)
	var w: float = hud.f_body.get_string_size(nm + ": " + text + ("[Команде] " if team_only else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 24.0
	if w > 530.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(530, 0)
	else:
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.custom_minimum_size = Vector2(w, 0)
	l.text = line
	pc.add_child(l)
	pc.set_meta("t", 0.0)
	log_box.add_child(pc)
	while log_box.get_child_count() > MAX_LINES:
		var c0 := log_box.get_child(0)
		log_box.remove_child(c0)
		c0.queue_free()
	if not mine:
		game.sfx.play("click", 0.25, 0.0)
		var pp = game.net.puppets.get(from)
		if pp != null and is_instance_valid(pp):
			pp.say(text)
	var ph := phrase_by_text(text)
	if ping != "" and not mine:
		pings.append({"x": at.x, "z": at.z, "shape": ping, "col": int(ph.get("col", 0)), "name": "%s: %s" % [nm, text], "ev": true,
			"until": Time.get_ticks_msec() / 1000.0 + PING_LIFE})

static func phrase_by_text(text: String) -> Dictionary:
	for p in PHRASES:
		if String(p["name"]) == text:
			return p
	return {}

## Быстрая фраза из колеса: команде (если она есть), иначе всем; у некоторых — метка места
func say_phrase(id: String) -> void:
	var p := phrase(id)
	if p.is_empty():
		return
	game.net.send_chat(String(p["name"]), _in_team(), String(p["shape"]) if bool(p["ping"]) else "")

## Метки мест из быстрых фраз (живут PING_LIFE секунд)
func marks() -> Array:
	if pings.is_empty():
		return pings
	var now := Time.get_ticks_msec() / 1000.0
	pings = pings.filter(func(m): return float(m["until"]) > now)
	return pings

func tick(dt: float) -> void:
	for c in log_box.get_children():
		c.set_meta("t", float(c.get_meta("t", 0.0)) + dt)
	_fade(false)

func _fade(_force: bool) -> void:
	for c in log_box.get_children():
		var ci := c as Control
		if open:
			ci.modulate.a = 1.0
			ci.visible = true
			continue
		var a := clampf((LIFE - float(ci.get_meta("t", 0.0))) / 1.5, 0.0, 1.0)
		ci.modulate.a = a
		ci.visible = a > 0.0
