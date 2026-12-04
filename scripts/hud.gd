class_name Hud
extends CanvasLayer
## Интерфейс: HUD, меню, инвентарь, лут, торговля, карта, пауза, смерть

var game
var font: Font
var root: Control
var hud_root: Control
var panel := ""            # "", menu, pause, inventory, loot, trade, map, death
var panels := {}

# HUD
var prompt_lbl: Label
var msg_box: VBoxContainer
var clock_lbl: Label
var phase_lbl: Label
var nightwarn_lbl: Label
var save_lbl: Label
var save_box: HBoxContainer
var phase_icon: TextureRect
var menu_continue: Button
var menu_save_info: Label
var menu_new_note: Label
var death_load: Button
var bars := {}
var scrap_lbl: Label
var wname_lbl: Label
var wammo_lbl: Label
var hotbar: HBoxContainer
var minimap: Control
var compass: Control
var crosshair: Control
var vignette: ColorRect
var nearmiss: ColorRect
var hit_t := 0.0
var hit_head := false
var hurt_v := 0.0
var nearmiss_t := 0.0
var map_tex: ImageTexture

# панели
var menu_seed: LineEdit
var menu_sens: HSlider
var menu_vol: HSlider
var menu_quality: OptionButton
var loading_lbl: Label
var inv_items: GridContainer
var inv_weapons: VBoxContainer
var inv_stats: VBoxContainer
var loot_title: Label
var loot_list: VBoxContainer
var loot_cont: Dictionary = {}
var trade_title: Label
var trade_greet: Label
var trade_buy: VBoxContainer
var trade_sell: VBoxContainer
var trade_scrap: Label
var trade_npc = null
var bigmap: Control
var death_stats: Label

const C_TEXT := Color(0.95, 0.92, 0.85)
const C_DIM := Color(0.7, 0.68, 0.62)
const C_ACC := Color(0.95, 0.72, 0.3)
const C_GOOD := Color(0.55, 0.9, 0.45)
const C_WARN := Color(1.0, 0.45, 0.35)

func _init(g) -> void:
	game = g
	layer = 10

func _ready() -> void:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Segoe UI", "Arial", "Noto Sans", "DejaVu Sans", "Liberation Sans"])
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font = sf
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 17
	th.set_color("font_color", "Label", C_TEXT)
	th.set_color("font_color", "Button", C_TEXT)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_stylebox("normal", "Button", _sb(Color(0.22, 0.2, 0.17, 0.95), 6, Color(0.45, 0.38, 0.28)))
	th.set_stylebox("hover", "Button", _sb(Color(0.33, 0.28, 0.2, 0.95), 6, C_ACC))
	th.set_stylebox("pressed", "Button", _sb(Color(0.4, 0.32, 0.2, 0.95), 6, C_ACC))
	th.set_stylebox("disabled", "Button", _sb(Color(0.15, 0.14, 0.13, 0.8), 6, Color(0.25, 0.23, 0.2)))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("panel", "PanelContainer", _sb(Color(0.08, 0.08, 0.07, 0.88), 10, Color(0.45, 0.38, 0.28), 2))
	th.set_stylebox("normal", "LineEdit", _sb(Color(0.12, 0.11, 0.1, 1), 4, Color(0.45, 0.38, 0.28)))
	th.set_color("font_color", "LineEdit", C_TEXT)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = th
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(root)
	_build_hud()
	_build_menu()
	_build_pause()
	_build_inventory()
	_build_loot()
	_build_trade()
	_build_map()
	_build_death()
	hud_root.visible = false

static func _sb(c: Color, radius: int = 6, border: Color = Color.TRANSPARENT, bw: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s

func _label(text: String, size: int = 17, color: Color = C_TEXT, outline: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline:
		l.add_theme_constant_override("outline_size", 5)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(text: String, cb: Callable, size: int = 17) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	return b

func _screen(name: String, dim: float = 0.55) -> Control:
	var s := Control.new()
	s.name = name
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, dim)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.add_child(bg)
	s.visible = false
	root.add_child(s)
	panels[name] = s
	return s

func _window(parent: Control, title: String, min_size: Vector2, closable: bool = true) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = min_size
	center.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := _label(title, 26, C_ACC)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.name = "Title"
	head.add_child(t)
	if closable:
		var xb := _button("✕", func(): close_panel(), 18)
		if Icons.has("ui_close"):
			xb.text = ""
			Icons.set_button(xb, "ui_close", 26)
		head.add_child(xb)
	return vb

# ================= HUD =================
func _build_hud() -> void:
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud_root)

	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := Shader.new()
	vs.code = "shader_type canvas_item;\nuniform float amount = 0.0;\nuniform vec3 tint = vec3(0.7, 0.0, 0.0);\nvoid fragment(){ float d = distance(UV, vec2(0.5)); COLOR = vec4(tint, smoothstep(0.35, 0.75, d) * amount); }"
	var vm := ShaderMaterial.new()
	vm.shader = vs
	vignette.material = vm
	hud_root.add_child(vignette)
	nearmiss = ColorRect.new()
	nearmiss.set_anchors_preset(Control.PRESET_FULL_RECT)
	nearmiss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nearmiss.color = Color(1, 1, 1, 0)
	hud_root.add_child(nearmiss)

	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.draw.connect(_draw_crosshair)
	hud_root.add_child(crosshair)

	prompt_lbl = _label("", 20, C_TEXT, true)
	prompt_lbl.set_anchors_preset(Control.PRESET_CENTER)
	prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_lbl.position = Vector2(-300, 60)
	prompt_lbl.size = Vector2(600, 30)
	hud_root.add_child(prompt_lbl)

	msg_box = VBoxContainer.new()
	msg_box.position = Vector2(20, 90)
	msg_box.size = Vector2(620, 300)
	msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(msg_box)

	var clock := PanelContainer.new()
	clock.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clock.position = Vector2(-230, 14)
	clock.custom_minimum_size = Vector2(212, 0)
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(clock)
	var ch := HBoxContainer.new()
	clock.add_child(ch)
	clock_lbl = _label("День 1  08:00", 19)
	clock_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(clock_lbl)
	phase_lbl = _label("☀", 20, C_ACC)
	ch.add_child(phase_lbl)
	phase_icon = TextureRect.new()
	phase_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	phase_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	phase_icon.custom_minimum_size = Vector2(30, 30)
	phase_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ch.add_child(phase_icon)

	minimap = Control.new()
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.position = Vector2(-212, 62)
	minimap.size = Vector2(194, 194)
	minimap.clip_contents = true
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.draw.connect(_draw_minimap)
	hud_root.add_child(minimap)

	nightwarn_lbl = _label("", 22, C_WARN, true)
	nightwarn_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	nightwarn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nightwarn_lbl.position = Vector2(-300, 52)
	nightwarn_lbl.size = Vector2(600, 30)
	hud_root.add_child(nightwarn_lbl)
	save_box = HBoxContainer.new()
	save_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	save_box.position = Vector2(-110, 86)
	save_box.size = Vector2(220, 30)
	save_box.alignment = BoxContainer.ALIGNMENT_CENTER
	save_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	save_box.visible = false
	hud_root.add_child(save_box)
	save_box.add_child(Icons.rect("ui_save", 26))
	save_lbl = _label("Игра сохранена", 16, C_DIM, true)
	save_box.add_child(save_lbl)

	compass = Control.new()
	compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass.position = Vector2(-200, 12)
	compass.size = Vector2(400, 32)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.draw.connect(_draw_compass)
	hud_root.add_child(compass)

	var stats := PanelContainer.new()
	stats.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stats.position = Vector2(16, -150)
	stats.custom_minimum_size = Vector2(250, 0)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(stats)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 5)
	stats.add_child(sv)
	for def in [["hp", "Здоровье", Color(0.85, 0.2, 0.2), "ui_health"], ["food", "Сытость", Color(0.9, 0.6, 0.2), "ui_food"], ["water", "Жажда", Color(0.25, 0.6, 0.95), "ui_thirst"], ["stamina", "Выносливость", Color(0.9, 0.85, 0.3), "ui_stamina"]]:
		var row := HBoxContainer.new()
		sv.add_child(row)
		row.add_child(Icons.rect(def[3], 22, def[2]))
		var l := _label(def[1], 14, C_DIM)
		l.custom_minimum_size = Vector2(96, 0)
		row.add_child(l)
		var pb := ProgressBar.new()
		pb.max_value = 100
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(130, 14)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.add_theme_stylebox_override("background", _sb(Color(0.15, 0.15, 0.15, 0.9), 3))
		var fill := _sb(def[2], 3)
		fill.content_margin_top = 0
		fill.content_margin_bottom = 0
		pb.add_theme_stylebox_override("fill", fill)
		pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pb)
		bars[def[0]] = pb

	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right.position = Vector2(-280, -150)
	right.custom_minimum_size = Vector2(260, 0)
	right.alignment = BoxContainer.ALIGNMENT_END
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(right)
	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_END
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(srow)
	srow.add_child(Icons.rect("scrap", 34, C_ACC))
	scrap_lbl = _label("0", 24, C_ACC, true)
	scrap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	srow.add_child(scrap_lbl)
	wname_lbl = _label("", 20, C_TEXT, true)
	wname_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(wname_lbl)
	wammo_lbl = _label("", 30, C_TEXT, true)
	wammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(wammo_lbl)

	hotbar = HBoxContainer.new()
	hotbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar.position = Vector2(-300, -64)
	hotbar.size = Vector2(600, 50)
	hotbar.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar.add_theme_constant_override("separation", 6)
	hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(hotbar)

func _draw_crosshair() -> void:
	var c := Color(1, 1, 1, 0.85)
	var g := 4.0
	var l := 9.0
	crosshair.draw_line(Vector2(-g - l, 0), Vector2(-g, 0), c, 2.0)
	crosshair.draw_line(Vector2(g, 0), Vector2(g + l, 0), c, 2.0)
	crosshair.draw_line(Vector2(0, -g - l), Vector2(0, -g), c, 2.0)
	crosshair.draw_line(Vector2(0, g), Vector2(0, g + l), c, 2.0)
	if hit_t > 0.0:
		var hc := Color(1, 0.2, 0.2, hit_t * 4.0) if hit_head else Color(1, 1, 1, hit_t * 4.0)
		for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			crosshair.draw_line(s * 7.0, s * 15.0, hc, 2.5)

const MON_ICONS := {
	"wreck": ["⚓", Color(0.9, 0.9, 0.9)], "village": ["⌂", Color(0.5, 1.0, 0.5)], "bandit_base": ["☠", Color(1.0, 0.35, 0.3)],
	"lighthouse": ["♜", Color(1.0, 0.95, 0.6)], "radio": ["⚡", Color(1.0, 0.8, 0.4)], "military": ["✪", Color(0.7, 0.85, 0.5)],
	"ruins": ["▙", Color(0.85, 0.75, 0.6)], "plane": ["✈", Color(0.8, 0.9, 1.0)],
}

func _w2map(p: Vector3) -> Vector2:
	return Vector2((p.x + Terrain.WORLD_SIZE / 2.0) / Terrain.WORLD_SIZE * 512.0, (p.z + Terrain.WORLD_SIZE / 2.0) / Terrain.WORLD_SIZE * 512.0)

func _draw_minimap() -> void:
	if map_tex == null or game.player == null:
		return
	var sz := minimap.size
	var pp: Vector3 = game.player.position
	var mp := _w2map(pp)
	var span := 110.0
	var src := Rect2(mp - Vector2(span, span) / 2.0, Vector2(span, span))
	minimap.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.08, 0.2, 0.3))
	minimap.draw_texture_rect_region(map_tex, Rect2(Vector2.ZERO, sz), src)
	var k := sz.x / span
	for m in game.world.monuments:
		var q := (_w2map(Vector3(m["x"], 0, m["z"])) - src.position) * k
		if q.x < -10 or q.y < -10 or q.x > sz.x + 10 or q.y > sz.y + 10:
			continue
		var ic: Array = MON_ICONS.get(m["type"], ["•", Color.WHITE])
		minimap.draw_circle(q, 11, Color(0, 0, 0, 0.45))
		if not Icons.draw_at(minimap, "map_" + String(m["type"]), q, 24.0):
			minimap.draw_string(font, q + Vector2(-7, 6), ic[0], HORIZONTAL_ALIGNMENT_CENTER, 14, 15, ic[1])
	_draw_arrow(minimap, sz / 2.0, game.player.yaw, 8.0)
	minimap.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.45, 0.38, 0.28), false, 2.0)

func _draw_arrow(c: Control, at: Vector2, yaw: float, s: float) -> void:
	if Icons.draw_at(c, "map_player", at, s * 3.0, -yaw):
		return
	var f := Vector2(-sin(yaw), -cos(yaw))
	var r := Vector2(-f.y, f.x)
	var pts := PackedVector2Array([at + f * s * 1.4, at - f * s * 0.8 + r * s * 0.9, at - f * s * 0.3, at - f * s * 0.8 - r * s * 0.9])
	c.draw_colored_polygon(pts, Color(1, 0.9, 0.3))
	c.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0), 1.5)

func _draw_compass() -> void:
	if game.player == null:
		return
	var w := compass.size.x
	compass.draw_rect(Rect2(Vector2.ZERO, compass.size), Color(0, 0, 0, 0.35))
	var heading := fposmod(rad_to_deg(-game.player.yaw), 360.0)
	var names := {0: "С", 45: "СВ", 90: "В", 135: "ЮВ", 180: "Ю", 225: "ЮЗ", 270: "З", 315: "СЗ"}
	for deg in range(0, 360, 15):
		var d := wrapf(float(deg) - heading, -180.0, 180.0)
		if absf(d) > 70.0:
			continue
		var x := w / 2.0 + d / 70.0 * (w / 2.0)
		if names.has(deg):
			var col := C_ACC if deg == 0 else C_TEXT
			compass.draw_string(font, Vector2(x - 20, 22), names[deg], HORIZONTAL_ALIGNMENT_CENTER, 40, 16, col)
		else:
			compass.draw_line(Vector2(x, 20), Vector2(x, 28), Color(1, 1, 1, 0.5), 1.0)
	compass.draw_line(Vector2(w / 2.0, 0), Vector2(w / 2.0, 6), C_ACC, 2.0)

func message(text: String, kind: String = "info") -> void:
	var col := C_TEXT
	match kind:
		"good": col = C_GOOD
		"warn": col = C_WARN
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(600, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", 18)
	l.add_theme_color_override("default_color", col)
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.text = Icons.rich(text, 22)
	l.set_meta("t", 6.0)
	msg_box.add_child(l)
	while msg_box.get_child_count() > 6:
		var c := msg_box.get_child(0)
		msg_box.remove_child(c)
		c.queue_free()

func hurt(amount: float, _dir: Vector3) -> void:
	hurt_v = minf(1.0, hurt_v + amount / 35.0 + 0.2)

func hit_marker(head: bool) -> void:
	hit_t = 0.25
	hit_head = head

func flash_near_miss() -> void:
	nearmiss_t = 0.15

func set_prompt(t: String) -> void:
	prompt_lbl.text = t

func update_hotbar() -> void:
	if hotbar == null or game.player == null:
		return
	var p = game.player
	for c in hotbar.get_children():
		hotbar.remove_child(c)
		c.queue_free()
	for wid in p.sorted_weapons():
		var def: Dictionary = Items.WEAPONS[wid]
		var pc := PanelContainer.new()
		var active: bool = wid == p.weapon
		pc.add_theme_stylebox_override("panel", _sb(Color(0.3, 0.24, 0.14, 0.9) if active else Color(0.08, 0.08, 0.07, 0.7), 6, C_ACC if active else Color(0.3, 0.27, 0.22), 2))
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 4)
		pc.add_child(hb)
		hb.add_child(_label(str(def["slot"]), 13, C_ACC if active else C_DIM))
		if Icons.has(wid):
			var ic := Icons.rect(wid, 40)
			ic.modulate = Color.WHITE if active else Color(0.75, 0.75, 0.75, 0.8)
			hb.add_child(ic)
			pc.tooltip_text = def["name"]
		else:
			hb.add_child(_label(def["name"], 14, C_TEXT if active else C_DIM))
		hotbar.add_child(pc)
	scrap_lbl.text = str(p.count("scrap"))

func update_hud(dt: float) -> void:
	var p = game.player
	bars["hp"].value = p.hp
	bars["food"].value = p.food
	bars["water"].value = p.water
	bars["stamina"].value = p.stamina
	var hr: float = game.hour
	clock_lbl.text = "День %d   %02d:%02d" % [game.day, int(hr), int(fmod(hr, 1.0) * 60.0)]
	var night: bool = game.is_night()
	phase_lbl.text = "☾" if night else "☀"
	if not night and hr > 18.5 and hr < 20.3:
		nightwarn_lbl.text = "Скоро ночь — найдите укрытие!"
	elif night and (hr < 5.6 and hr > 4.6):
		nightwarn_lbl.text = "Скоро рассвет..."
	else:
		nightwarn_lbl.text = ""
	var def: Dictionary = Items.WEAPONS[p.weapon]
	wname_lbl.text = def["name"]
	if def["melee"]:
		wammo_lbl.text = ""
	else:
		var txt := "%d / %d" % [p.mag[p.weapon], p.count(def["ammo"])]
		if p.reloading > 0.0:
			txt = "перезарядка..."
		wammo_lbl.text = txt
	scrap_lbl.text = str(p.count("scrap"))
	var st: float = game.save_msg_t
	save_box.visible = st > 0.0
	save_box.modulate.a = clampf(st, 0.0, 1.0)
	var ptex := Icons.tex("ui_night" if game.is_night() else "ui_day")
	phase_icon.texture = ptex
	phase_icon.visible = ptex != null
	phase_lbl.visible = ptex == null
	for c in msg_box.get_children():
		var t: float = c.get_meta("t") - dt
		c.set_meta("t", t)
		c.modulate.a = clampf(t, 0.0, 1.0)
		if t <= 0.0:
			msg_box.remove_child(c)
			c.queue_free()
	hit_t = maxf(0.0, hit_t - dt)
	hurt_v = maxf(0.0, hurt_v - dt * 0.8)
	var low := clampf((35.0 - p.hp) / 35.0, 0.0, 1.0) * 0.6
	(vignette.material as ShaderMaterial).set_shader_parameter("amount", maxf(hurt_v, low))
	nearmiss_t = maxf(0.0, nearmiss_t - dt)
	nearmiss.color = Color(1, 1, 1, nearmiss_t * 0.6)
	crosshair.queue_redraw()
	minimap.queue_redraw()
	compass.queue_redraw()

# ================= Панели =================
func open_panel(name: String) -> void:
	if name == "menu" or name == "death":
		refresh_save_info()
	for k in panels:
		panels[k].visible = (k == name)
	panel = name
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_prompt("")

func close_panel(force: bool = false) -> void:
	if panel == "death" and not force:
		return
	for k in panels:
		panels[k].visible = false
	panel = ""
	if game.running and game.player and game.player.alive:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_menu() -> void:
	var s := _screen("menu", 0.35)
	var vb := _window(s, "Выживание на острове", Vector2(560, 0), false)
	vb.add_child(_label("Вы — единственный выживший после кораблекрушения.\nКаждую ночь из земли лезут мертвецы. Продержитесь как можно дольше.", 16, C_DIM))
	menu_continue = _button("Продолжить", func(): game.continue_game(), 24)
	vb.add_child(menu_continue)
	menu_save_info = _label("", 14, C_DIM)
	vb.add_child(menu_save_info)
	vb.add_child(_button("Новая игра", func(): game.start_game(), 22))
	menu_new_note = _label("Новая игра перезапишет сохранение при первом автосохранении.", 13, C_WARN)
	vb.add_child(menu_new_note)
	var row := HBoxContainer.new()
	vb.add_child(row)
	row.add_child(_label("Сид острова:", 16))
	menu_seed = LineEdit.new()
	menu_seed.text = str(randi() % 99999)
	menu_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(menu_seed)
	var dice := _button("🎲", func(): menu_seed.text = str(randi() % 99999))
	if Icons.has("ui_dice"):
		dice.text = ""
		Icons.set_button(dice, "ui_dice", 26)
	row.add_child(dice)
	var grid := GridContainer.new()
	grid.columns = 2
	vb.add_child(grid)
	grid.add_child(_label("Чувствительность мыши", 16))
	menu_sens = HSlider.new()
	menu_sens.min_value = 0.3
	menu_sens.max_value = 3.0
	menu_sens.step = 0.1
	menu_sens.custom_minimum_size = Vector2(220, 24)
	menu_sens.value_changed.connect(func(_v): game.save_settings())
	grid.add_child(menu_sens)
	grid.add_child(_label("Громкость", 16))
	menu_vol = HSlider.new()
	menu_vol.min_value = 0.0
	menu_vol.max_value = 1.0
	menu_vol.step = 0.05
	menu_vol.custom_minimum_size = Vector2(220, 24)
	menu_vol.value_changed.connect(func(_v): game.save_settings())
	grid.add_child(menu_vol)
	grid.add_child(_label("Качество графики", 16))
	menu_quality = OptionButton.new()
	menu_quality.add_item("Низкое")
	menu_quality.add_item("Среднее")
	menu_quality.add_item("Высокое")
	menu_quality.item_selected.connect(func(_i): game.save_settings())
	grid.add_child(menu_quality)
	vb.add_child(_label("Управление: WASD — ходьба, Shift — бег, Ctrl/C — присесть, Пробел — прыжок,\nЛКМ — атака, R — перезарядка, E — действие, F — фонарик, 1–6 / колесо — оружие,\nH — лечение, Q — поесть, V — попить, Tab/I — инвентарь, M — карта, Esc — пауза,\nF5 — сохранить, F9 — загрузить (автосохранение каждые 2 минуты и на рассвете)", 13, C_DIM))
	loading_lbl = _label("", 20, C_ACC)
	vb.add_child(loading_lbl)
	vb.add_child(_button("Выход", func(): game.get_tree().quit()))

func _build_pause() -> void:
	var s := _screen("pause")
	var vb := _window(s, "Пауза", Vector2(380, 0), false)
	vb.add_child(_button("Продолжить", func(): close_panel(), 22))
	vb.add_child(_button("Сохранить игру  (F5)", func(): game.save_game(true)))
	vb.add_child(_button("Загрузить сохранение  (F9)", func(): game.continue_game()))
	vb.add_child(_button("Сохранить и выйти в меню", func(): game.back_to_menu()))
	vb.add_child(_button("Сохранить и выйти из игры", func(): game.quit_game()))

func _build_inventory() -> void:
	var s := _screen("inventory")
	var vb := _window(s, "Инвентарь", Vector2(860, 520))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 20)
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(hb)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(left)
	left.add_child(_label("Предметы (клик — использовать)", 16, C_DIM))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size = Vector2(500, 420)
	left.add_child(sc)
	inv_items = GridContainer.new()
	inv_items.columns = 2
	inv_items.add_theme_constant_override("h_separation", 6)
	inv_items.add_theme_constant_override("v_separation", 6)
	sc.add_child(inv_items)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	hb.add_child(right)
	right.add_child(_label("Оружие (клик — взять)", 16, C_DIM))
	inv_weapons = VBoxContainer.new()
	right.add_child(inv_weapons)
	right.add_child(_label("Статистика", 16, C_DIM))
	inv_stats = VBoxContainer.new()
	right.add_child(inv_stats)

func open_inventory() -> void:
	refresh_inventory()
	open_panel("inventory")

func refresh_inventory() -> void:
	var p = game.player
	for c in inv_items.get_children():
		c.queue_free()
	for c in inv_weapons.get_children():
		c.queue_free()
	for c in inv_stats.get_children():
		c.queue_free()
	for id in p.inv:
		if not Items.ITEMS.has(id):
			continue
		var it: Dictionary = Items.ITEMS[id]
		var use_cb := func() -> void:
			if it.has("use"):
				p.use_item(id)
				refresh_inventory()
		var b := _button("%s ×%d" % [it["name"], p.inv[id]], use_cb, 14)
		if Icons.has(id):
			Icons.set_button(b, id, 36)
		else:
			b.text = "%s %s" % [it["icon"], b.text]
		b.tooltip_text = it["desc"]
		b.custom_minimum_size = Vector2(245, 46)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		inv_items.add_child(b)
	if p.inv.is_empty():
		inv_items.add_child(_label("Пусто", 15, C_DIM))
	for wid in p.sorted_weapons():
		var def: Dictionary = Items.WEAPONS[wid]
		var txt: String = "%d. %s" % [def["slot"], def["name"]]
		if not def["melee"]:
			txt += "  (%d/%d, запас %d)" % [p.mag[wid], def["mag"], p.count(def["ammo"])]
		if wid == p.weapon:
			txt = "▶ " + txt
		var eq_cb := func() -> void:
			p.set_weapon(wid)
			refresh_inventory()
		var wb := _button(txt, eq_cb, 14)
		wb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		Icons.set_button(wb, wid, 34)
		inv_weapons.add_child(wb)
	var st: Dictionary = game.stats
	for line in ["Зомби убито: %d" % st["zombies"], "Бандитов убито: %d" % st["bandits"], "Спасено жителей: %d" % st["rescued"], "Броня: %s" % ("есть (−35% урона)" if p.has_armor() else "нет")]:
		inv_stats.add_child(_label(line, 15))

func _build_loot() -> void:
	var s := _screen("loot")
	var vb := _window(s, "Ящик", Vector2(460, 0))
	loot_title = vb.get_child(0).get_node("Title")
	var lhead: HBoxContainer = vb.get_child(0)
	if Icons.has("chest"):
		var ci := Icons.rect("chest", 40)
		lhead.add_child(ci)
		lhead.move_child(ci, 0)
	loot_list = VBoxContainer.new()
	vb.add_child(loot_list)
	vb.add_child(_button("Забрать всё (E)", func(): loot_all(), 20))

func open_loot(cont: Dictionary) -> void:
	loot_cont = cont
	loot_title.text = cont["name"]
	game.sfx.play("open")
	refresh_loot()
	open_panel("loot")

func refresh_loot() -> void:
	for c in loot_list.get_children():
		c.queue_free()
	var items: Dictionary = loot_cont.get("items", {})
	for id in items:
		if int(items[id]) <= 0:
			continue
		var row := HBoxContainer.new()
		var it: Dictionary = Items.ITEMS.get(id, {"icon": "?", "name": id})
		row.add_child(Icons.rect(id, 36))
		var l := _label("%s ×%d" % [it["name"], items[id]], 17)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(_button("Взять", func(): take_loot(id), 15))
		loot_list.add_child(row)
	if loot_list.get_child_count() == 0:
		loot_list.add_child(_label("Пусто", 16, C_DIM))

func take_loot(id: String) -> void:
	var items: Dictionary = loot_cont["items"]
	var n: int = items.get(id, 0)
	if n <= 0:
		return
	game.player.give(id, n)
	items.erase(id)
	game.sfx.play("coin" if id == "scrap" else "pickup")
	message("+%d %s" % [n, Items.item_name(id)], "good")
	if items.is_empty():
		game.on_container_changed(loot_cont)
		close_panel()
	else:
		refresh_loot()

func loot_all() -> void:
	var items: Dictionary = loot_cont.get("items", {})
	for id in items.keys():
		take_loot(id)
		if panel != "loot":
			break

func _build_trade() -> void:
	var s := _screen("trade")
	var vb := _window(s, "Торговец", Vector2(820, 520))
	trade_title = vb.get_child(0).get_node("Title")
	trade_greet = _label("", 16, C_DIM)
	vb.add_child(trade_greet)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 24)
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(hb)
	for side in ["buy", "sell"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(col)
		col.add_child(_label("Купить" if side == "buy" else "Продать", 20, C_ACC))
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(380, 360)
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(sc)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		if side == "buy":
			trade_buy = list
		else:
			trade_sell = list
	var tsr := HBoxContainer.new()
	vb.add_child(tsr)
	tsr.add_child(Icons.rect("scrap", 30, C_ACC))
	trade_scrap = _label("", 18, C_ACC)
	tsr.add_child(trade_scrap)

func open_trade(npc) -> void:
	trade_npc = npc
	var shop: Dictionary = Items.SHOPS[npc.shop]
	trade_title.text = shop["title"]
	trade_greet.text = "«%s»" % shop["greet"]
	refresh_trade()
	open_panel("trade")

func refresh_trade() -> void:
	var p = game.player
	var shop: Dictionary = Items.SHOPS[trade_npc.shop]
	for c in trade_buy.get_children():
		c.queue_free()
	for c in trade_sell.get_children():
		c.queue_free()
	for entry in shop["stock"]:
		var id: String = entry[0]
		var n: int = entry[1]
		var it: Dictionary = Items.ITEMS[id]
		var price := Items.price_of(id, n)
		var owned: bool = it.get("weapon", false) and p.weapons.has(id)
		var row := HBoxContainer.new()
		row.add_child(Icons.rect(id, 34))
		var l := _label("%s%s" % [it["name"], (" ×%d" % n) if n > 1 else ""], 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.tooltip_text = it["desc"]
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(l)
		var b := _button("есть" if owned else "%d ⚙" % price, func(): buy(id, n, price), 15)
		if not owned and Icons.has("scrap"):
			b.text = str(price)
			Icons.set_button(b, "scrap", 22)
		b.disabled = owned or p.count("scrap") < price
		b.custom_minimum_size = Vector2(90, 0)
		row.add_child(b)
		trade_buy.add_child(row)
	for id in p.inv:
		if id == "scrap" or not Items.ITEMS.has(id):
			continue
		var it: Dictionary = Items.ITEMS[id]
		var have: int = p.inv[id]
		var unit := Items.sell_price_of(id, 1)
		var row := HBoxContainer.new()
		row.add_child(Icons.rect(id, 34))
		var l := _label("%s ×%d" % [it["name"], have], 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var sb := _button("+%d ⚙" % unit, func(): sell(id), 15)
		if Icons.has("scrap"):
			sb.text = "+%d" % unit
			Icons.set_button(sb, "scrap", 22)
		sb.custom_minimum_size = Vector2(90, 0)
		row.add_child(sb)
		trade_sell.add_child(row)
	if trade_sell.get_child_count() == 0:
		trade_sell.add_child(_label("Нечего продать", 15, C_DIM))
	trade_scrap.text = "У вас: %d ржавых компонентов" % p.count("scrap")

func buy(id: String, n: int, price: int) -> void:
	var p = game.player
	if not p.take("scrap", price):
		return
	p.give(id, n)
	game.sfx.play("coin")
	message("Куплено: %s" % Items.item_name(id), "good")
	refresh_trade()

func sell(id: String) -> void:
	var p = game.player
	if not p.take(id, 1):
		return
	var pr := Items.sell_price_of(id, 1)
	p.give("scrap", pr)
	game.sfx.play("coin")
	refresh_trade()

func _build_map() -> void:
	var s := _screen("map")
	var vb := _window(s, "Карта острова", Vector2(720, 0))
	bigmap = Control.new()
	bigmap.custom_minimum_size = Vector2(700, 700)
	bigmap.draw.connect(_draw_bigmap)
	vb.add_child(bigmap)

func open_map() -> void:
	open_panel("map")
	bigmap.queue_redraw()

func _draw_bigmap() -> void:
	if map_tex == null:
		return
	var sz := bigmap.size
	bigmap.draw_texture_rect(map_tex, Rect2(Vector2.ZERO, sz), false)
	var k := sz.x / 512.0
	for m in game.world.monuments:
		var q := _w2map(Vector3(m["x"], 0, m["z"])) * k
		var ic: Array = MON_ICONS.get(m["type"], ["•", Color.WHITE])
		bigmap.draw_circle(q, 17, Color(0, 0, 0, 0.5))
		if not Icons.draw_at(bigmap, "map_" + String(m["type"]), q, 38.0):
			bigmap.draw_string(font, q + Vector2(-10, 7), ic[0], HORIZONTAL_ALIGNMENT_CENTER, 20, 19, ic[1])
		bigmap.draw_string_outline(font, q + Vector2(-90, 32), m["name"], HORIZONTAL_ALIGNMENT_CENTER, 180, 14, 4, Color(0, 0, 0, 0.9))
		bigmap.draw_string(font, q + Vector2(-90, 32), m["name"], HORIZONTAL_ALIGNMENT_CENTER, 180, 14, C_TEXT)
	_draw_arrow(bigmap, _w2map(game.player.position) * k, game.player.yaw, 10.0)

func _build_death() -> void:
	var s := _screen("death", 0.7)
	var vb := _window(s, "Вы погибли", Vector2(460, 0), false)
	death_stats = _label("", 17)
	vb.add_child(death_stats)
	death_load = _button("Загрузить последнее сохранение", func(): game.continue_game(), 20)
	vb.add_child(death_load)
	vb.add_child(_button("Начать заново (новый остров)", func(): game.restart_random(), 20))
	vb.add_child(_button("В главное меню", func(): game.back_to_menu()))

## Кнопки «Продолжить» в меню и «Загрузить» на экране смерти видны, только если есть сохранение
func refresh_save_info() -> void:
	var d := SaveGame.read()
	var has := not d.is_empty()
	if menu_continue:
		menu_continue.visible = has
		menu_save_info.visible = has
		menu_new_note.visible = has
		menu_save_info.text = SaveGame.summary(d)
	if death_load:
		death_load.visible = has
		if has:
			death_load.text = "Загрузить сохранение (день %d)" % int(d["day"])
