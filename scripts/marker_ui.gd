class_name MarkerUI
extends RefCounted
## Метки на карте: клик по большой карте ставит метку (или открывает существующую),
## у метки есть имя, цвет и значок. Метки видны на карте, мини-карте, компасе и в мире (значок с расстоянием).
## Хранятся у игрока: в сохранении партии, а в сетевой игре — вместе с вещами игрока у хозяина.
## Метка: {"name": String, "x": float, "z": float, "col": int, "shape": String}

const MAX := 24
const COLORS := [Color(0.95, 0.32, 0.27), Color(1.0, 0.6, 0.2), Color(0.98, 0.86, 0.28), Color(0.45, 0.86, 0.36),
	Color(0.3, 0.82, 0.9), Color(0.38, 0.52, 1.0), Color(0.78, 0.48, 0.96), Color(0.95, 0.95, 0.92)]
const SHAPES := ["pin", "home", "star", "flag", "cross", "danger"]
const SHAPE_NAMES := {"pin": "Точка", "home": "Дом", "star": "Звезда", "flag": "Флаг", "cross": "Крест", "danger": "Опасно"}

var hud
var game
var bigmap: Control
var list_box: VBoxContainer
var count_lbl: Label
var editor: VBoxContainer
var ed_title: Label
var ed_name: LineEdit
var ed_coords: Label
var ed_del: Button
var col_btns: Array = []
var shape_btns: Array = []
var overlay: Control
var edit_idx := -1            # -1 — новая метка
var edit_pos := Vector2.ZERO  # мировые x, z
var edit_col := 0
var edit_shape := "pin"
var editing := false

func _init(h) -> void:
	hud = h
	game = h.game

# ---------------- значки ----------------
static func color_of(m: Dictionary) -> Color:
	return COLORS[clampi(int(m.get("col", 0)), 0, COLORS.size() - 1)]

static func _poly(c: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	c.draw_colored_polygon(pts, col)
	var closed := pts.duplicate()
	closed.append(pts[0])
	c.draw_polyline(closed, Color(0, 0, 0, col.a * 0.85), w, true)

## Значок метки размером примерно s×s с центром в at
static func draw_shape(c: CanvasItem, shape: String, at: Vector2, s: float, col: Color) -> void:
	var w := maxf(1.5, s * 0.09)
	var pts := PackedVector2Array()
	match shape:
		"home":
			for p in [Vector2(0, -0.62), Vector2(0.62, -0.04), Vector2(0.44, -0.04), Vector2(0.44, 0.55), Vector2(-0.44, 0.55), Vector2(-0.44, -0.04), Vector2(-0.62, -0.04)]:
				pts.append(at + p * s)
			_poly(c, pts, col, w)
			c.draw_rect(Rect2(at + Vector2(-0.12, 0.16) * s, Vector2(0.24, 0.39) * s), Color(0, 0, 0, 0.55 * col.a))
		"star":
			for i in 10:
				var a := -PI / 2.0 + i * PI / 5.0
				var r := 0.66 if i % 2 == 0 else 0.28
				pts.append(at + Vector2(cos(a), sin(a)) * r * s)
			_poly(c, pts, col, w)
		"flag":
			c.draw_line(at + Vector2(-0.38, 0.62) * s, at + Vector2(-0.38, -0.62) * s, Color(0, 0, 0, col.a), w * 2.6)
			c.draw_line(at + Vector2(-0.38, 0.6) * s, at + Vector2(-0.38, -0.6) * s, Color(col.lightened(0.5), col.a), w * 1.2)
			for p in [Vector2(-0.34, -0.6), Vector2(0.55, -0.36), Vector2(-0.34, -0.06)]:
				pts.append(at + p * s)
			_poly(c, pts, col, w)
		"cross":
			for d in [Vector2(1, 1), Vector2(1, -1)]:
				c.draw_line(at - d * 0.42 * s, at + d * 0.42 * s, Color(0, 0, 0, col.a), s * 0.32)
			for d in [Vector2(1, 1), Vector2(1, -1)]:
				c.draw_line(at - d * 0.38 * s, at + d * 0.38 * s, col, s * 0.2)
		"danger":
			for p in [Vector2(0, -0.62), Vector2(0.62, 0.5), Vector2(-0.62, 0.5)]:
				pts.append(at + p * s)
			_poly(c, pts, col, w)
			c.draw_rect(Rect2(at + Vector2(-0.06, -0.3) * s, Vector2(0.12, 0.42) * s), Color(0, 0, 0, 0.8 * col.a))
			c.draw_circle(at + Vector2(0, 0.31) * s, 0.07 * s, Color(0, 0, 0, 0.8 * col.a))
		"mate":
			# товарищ по команде: голова и плечи
			c.draw_circle(at + Vector2(0, -0.22) * s, 0.27 * s, Color(0, 0, 0, 0.85 * col.a))
			c.draw_circle(at + Vector2(0, -0.22) * s, 0.2 * s, col)
			for p in [Vector2(-0.48, 0.58), Vector2(-0.4, 0.2), Vector2(-0.18, 0.06), Vector2(0.18, 0.06), Vector2(0.4, 0.2), Vector2(0.48, 0.58)]:
				pts.append(at + p * s)
			_poly(c, pts, col, w)
		"arrow":
			for p in [Vector2(0, -0.62), Vector2(0.56, 0.0), Vector2(0.2, 0.0), Vector2(0.2, 0.55), Vector2(-0.2, 0.55), Vector2(-0.2, 0.0), Vector2(-0.56, 0.0)]:
				pts.append(at + p * s)
			_poly(c, pts, col, w)
		"check":
			var ck := [at + Vector2(-0.45, 0.02) * s, at + Vector2(-0.14, 0.36) * s, at + Vector2(0.5, -0.4) * s]
			c.draw_polyline(PackedVector2Array(ck), Color(0, 0, 0, col.a), s * 0.32, true)
			c.draw_polyline(PackedVector2Array(ck), col, s * 0.2, true)
		"bubble":
			for p in [Vector2(-0.6, -0.45), Vector2(0.6, -0.45), Vector2(0.6, 0.25), Vector2(-0.05, 0.25), Vector2(-0.35, 0.58), Vector2(-0.3, 0.25), Vector2(-0.6, 0.25)]:
				pts.append(at + p * s)
			_poly(c, pts, col, w)
			for k in 3:
				c.draw_circle(at + Vector2(-0.3 + 0.3 * k, -0.1) * s, 0.07 * s, Color(0, 0, 0, 0.75 * col.a))
		_:
			c.draw_circle(at, 0.56 * s, Color(0, 0, 0, 0.85 * col.a))
			c.draw_circle(at, 0.46 * s, col)
			c.draw_circle(at, 0.17 * s, Color(1, 1, 1, 0.9 * col.a))

# ---------------- окно карты ----------------
func build(map_parent: HBoxContainer, map: Control) -> void:
	bigmap = map
	bigmap.mouse_filter = Control.MOUSE_FILTER_STOP
	bigmap.gui_input.connect(_map_input)
	bigmap.tooltip_text = ""
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(280, 0)
	side.add_theme_constant_override("separation", 10)
	map_parent.add_child(side)
	var head := HBoxContainer.new()
	side.add_child(head)
	var t: Label = hud._label("Метки", 22, Hud.C_TEXT, hud.f_title)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	count_lbl = hud._label("", 15, Hud.C_DIM)
	head.add_child(count_lbl)
	var hint: Label = hud._label("Щёлкните по карте, чтобы поставить метку. Щелчок по метке — изменить.", 14, Hud.C_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(280, 0)
	side.add_child(hint)
	side.add_child(hud._sep())
	# редактор
	editor = VBoxContainer.new()
	editor.add_theme_constant_override("separation", 8)
	editor.visible = false
	side.add_child(editor)
	ed_title = hud._label("Новая метка", 18, Hud.C_ACC, hud.f_bold)
	editor.add_child(ed_title)
	ed_coords = hud._label("", 13, Hud.C_DIM)
	editor.add_child(ed_coords)
	ed_name = LineEdit.new()
	ed_name.max_length = 24
	ed_name.placeholder_text = "Название"
	ed_name.text_submitted.connect(func(_t): _save())
	editor.add_child(ed_name)
	editor.add_child(hud._label("Цвет", 14, Hud.C_DIM))
	var crow := GridContainer.new()
	crow.columns = 8
	crow.add_theme_constant_override("h_separation", 5)
	editor.add_child(crow)
	for i in COLORS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(29, 29)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pick_col.bind(i))
		crow.add_child(b)
		col_btns.append(b)
	editor.add_child(hud._label("Значок", 14, Hud.C_DIM))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 5)
	editor.add_child(srow)
	for sh in SHAPES:
		var b2 := Button.new()
		b2.custom_minimum_size = Vector2(40, 40)
		b2.focus_mode = Control.FOCUS_NONE
		b2.tooltip_text = String(SHAPE_NAMES[sh])
		b2.pressed.connect(_pick_shape.bind(sh))
		var ic := Control.new()
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.draw.connect(_draw_shape_btn.bind(ic, sh))
		b2.add_child(ic)
		srow.add_child(b2)
		shape_btns.append(b2)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 6)
	editor.add_child(brow)
	var save_b: Button = hud._button("Сохранить", _save, 16, "Primary")
	save_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brow.add_child(save_b)
	ed_del = hud._button("Удалить", _delete_edit, 16)
	brow.add_child(ed_del)
	brow.add_child(hud._button("Отмена", cancel, 16))
	editor.add_child(hud._sep())
	# список
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(280, 200)
	side.add_child(sc)
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 4)
	sc.add_child(list_box)
	# значки меток поверх мира
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_world)
	hud.hud_root.add_child(overlay)
	hud.hud_root.move_child(overlay, 1)

func _draw_shape_btn(c: Control, sh: String) -> void:
	draw_shape(c, sh, c.size / 2.0, 24.0, COLORS[edit_col])

func refresh() -> void:
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	var ms: Array = game.markers
	count_lbl.text = "%d / %d" % [ms.size(), MAX]
	if ms.is_empty():
		var l: Label = hud._label("Меток пока нет", 15, Hud.C_DIM)
		list_box.add_child(l)
	var pp: Vector3 = game.player.position if game.player != null else Vector3.ZERO
	for i in ms.size():
		var m: Dictionary = ms[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(28, 28)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.draw.connect(func(): MarkerUI.draw_shape(ic, String(m.get("shape", "pin")), ic.size / 2.0, 22.0, MarkerUI.color_of(m)))
		row.add_child(ic)
		var dist := Vector2(float(m["x"]) - pp.x, float(m["z"]) - pp.z).length()
		var nb: Button = hud._button("%s  ·  %d м" % [_title(m), int(dist)], _start_edit.bind(i), 15)
		nb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.clip_text = true
		nb.tooltip_text = "Изменить"
		row.add_child(nb)
		var xb: Button = hud._button("✕", delete.bind(i), 15)
		xb.tooltip_text = "Удалить метку"
		xb.custom_minimum_size = Vector2(34, 0)
		row.add_child(xb)
		list_box.add_child(row)
	_refresh_editor()

static func _title(m: Dictionary) -> String:
	var n := String(m.get("name", "")).strip_edges()
	return n if n != "" else String(SHAPE_NAMES.get(String(m.get("shape", "pin")), "Метка"))

func _refresh_editor() -> void:
	editor.visible = editing
	if not editing:
		return
	ed_title.text = "Новая метка" if edit_idx < 0 else "Метка"
	ed_coords.text = "x %d, z %d" % [int(edit_pos.x), int(edit_pos.y)]
	ed_del.visible = edit_idx >= 0
	for i in col_btns.size():
		var b: Button = col_btns[i]
		var sel := i == edit_col
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, hud._sb(COLORS[i] if st != "hover" else COLORS[i].lightened(0.2), 6, Color.WHITE if sel else Color(0, 0, 0, 0.6), 3 if sel else 1, 0))
	for i in shape_btns.size():
		var b2: Button = shape_btns[i]
		b2.theme_type_variation = "SlotActive" if SHAPES[i] == edit_shape else "Slot"
		(b2.get_child(0) as Control).queue_redraw()
	bigmap.queue_redraw()

func _pick_col(i: int) -> void:
	edit_col = i
	_refresh_editor()

func _pick_shape(sh: String) -> void:
	edit_shape = sh
	_refresh_editor()

func _start_new(world: Vector2) -> void:
	if (game.markers as Array).size() >= MAX:
		hud.message("Можно поставить не больше %d меток" % MAX, "warn")
		return
	editing = true
	edit_idx = -1
	edit_pos = world
	edit_shape = "pin"
	edit_col = (game.markers as Array).size() % COLORS.size()
	ed_name.text = ""
	_refresh_editor()
	ed_name.grab_focus()

func _start_edit(i: int) -> void:
	var m: Dictionary = game.markers[i]
	editing = true
	edit_idx = i
	edit_pos = Vector2(float(m["x"]), float(m["z"]))
	edit_col = int(m.get("col", 0))
	edit_shape = String(m.get("shape", "pin"))
	ed_name.text = String(m.get("name", ""))
	_refresh_editor()
	ed_name.grab_focus()

func _save() -> void:
	if not editing:
		return
	var m := {"name": ed_name.text.strip_edges(), "x": edit_pos.x, "z": edit_pos.y, "col": edit_col, "shape": edit_shape}
	if edit_idx >= 0 and edit_idx < (game.markers as Array).size():
		game.markers[edit_idx] = m
	else:
		add(m)
	editing = false
	ed_name.release_focus()
	game.sfx.play("click")
	refresh()
	bigmap.queue_redraw()

## Добавить метку (из окна карты и из автотеста)
func add(m: Dictionary) -> bool:
	if (game.markers as Array).size() >= MAX:
		return false
	game.markers.append(m)
	return true

func cancel() -> void:
	editing = false
	ed_name.release_focus()
	_refresh_editor()
	bigmap.queue_redraw()

func _delete_edit() -> void:
	if edit_idx >= 0:
		delete(edit_idx)

func delete(i: int) -> void:
	if i < 0 or i >= (game.markers as Array).size():
		return
	game.markers.remove_at(i)
	editing = false
	game.sfx.play("click")
	refresh()
	bigmap.queue_redraw()

func _map2world(q: Vector2) -> Vector2:
	var k := 512.0 / bigmap.size.x
	var W := Terrain.WORLD_SIZE
	return Vector2(q.x * k / 512.0 * W - W / 2.0, q.y * k / 512.0 * W - W / 2.0)

func _map_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb == null or not mb.pressed or (mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT):
		return
	var k: float = bigmap.size.x / 512.0
	var best := -1
	var bd := 16.0
	for i in (game.markers as Array).size():
		var m: Dictionary = game.markers[i]
		var q: Vector2 = hud._w2map(Vector3(float(m["x"]), 0, float(m["z"]))) * k
		var d := q.distance_to(mb.position)
		if d < bd:
			bd = d
			best = i
	if best >= 0:
		_start_edit(best)
	else:
		_start_new(_map2world(mb.position))
	bigmap.accept_event()

## Esc в окне карты: сначала закрыть редактор
func on_escape() -> bool:
	if editing:
		cancel()
		return true
	return false

# ---------------- рисование ----------------
## Метки событий (сброшенный груз, раненый товарищ, налёт) — рисуются вместе с метками игрока, но не редактируются
## 0.27: и товарищи по команде (с именем и здоровьем), и места быстрых фраз «Помогите!», «Враги!», «Сюда!»
func _event_marks() -> Array:
	var out: Array = []
	if game.events != null:
		out = game.events.marks().duplicate()
	if game.net != null:
		out.append_array(game.net.team_marks())
	if hud.chat_ui != null:
		out.append_array(hud.chat_ui.marks())
	return out

func draw_on_bigmap(k: float) -> void:
	for m in _event_marks():
		var q: Vector2 = hud._w2map(Vector3(float(m["x"]), 0, float(m["z"]))) * k
		var a := 0.65 + 0.35 * absf(sin(Time.get_ticks_msec() / 300.0))
		draw_shape(bigmap, String(m["shape"]), q, 28.0, Color(color_of(m), a))
		var nm := _title(m)
		bigmap.draw_string_outline(hud.f_bold, q + Vector2(-90, 32), nm, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, 5, Color(0, 0, 0, 0.85))
		bigmap.draw_string(hud.f_bold, q + Vector2(-90, 32), nm, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, color_of(m).lightened(0.35))
	for i in (game.markers as Array).size():
		var m: Dictionary = game.markers[i]
		var q: Vector2 = hud._w2map(Vector3(float(m["x"]), 0, float(m["z"]))) * k
		var sel := editing and edit_idx == i
		draw_shape(bigmap, String(m.get("shape", "pin")), q, 30.0 if sel else 24.0, color_of(m))
		var nm := _title(m)
		bigmap.draw_string_outline(hud.f_bold, q + Vector2(-90, 30), nm, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, 5, Color(0, 0, 0, 0.85))
		bigmap.draw_string(hud.f_bold, q + Vector2(-90, 30), nm, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, color_of(m).lightened(0.35))
	if editing and edit_idx < 0:
		var q2: Vector2 = hud._w2map(Vector3(edit_pos.x, 0, edit_pos.y)) * k
		var a := 0.6 + 0.4 * absf(sin(Time.get_ticks_msec() / 250.0))
		var cc: Color = COLORS[edit_col]
		draw_shape(bigmap, edit_shape, q2, 28.0, Color(cc, a))

func draw_on_minimap(c: Control, inner: Rect2, src: Rect2, k: float) -> void:
	for m in game.markers + _event_marks():
		var q: Vector2 = inner.position + (hud._w2map(Vector3(float(m["x"]), 0, float(m["z"]))) - src.position) * k
		q.x = clampf(q.x, inner.position.x + 8.0, inner.end.x - 8.0)
		q.y = clampf(q.y, inner.position.y + 8.0, inner.end.y - 8.0)
		draw_shape(c, String(m.get("shape", "pin")), q, 16.0, color_of(m))

## Метки на ленте компаса (на любом расстоянии)
func draw_on_compass(c: Control, heading: float, fov: float, cy: float) -> void:
	var w := c.size.x
	var pp: Vector3 = game.player.position
	for m in game.markers + _event_marks():
		var dx: float = float(m["x"]) - pp.x
		var dz: float = float(m["z"]) - pp.z
		var dist := sqrt(dx * dx + dz * dz)
		if dist < 3.0:
			continue
		var hb := fposmod(rad_to_deg(-atan2(-dx, -dz)), 360.0)
		var d := wrapf(hb - heading, -180.0, 180.0)
		if absf(d) > fov:
			continue
		var x := w / 2.0 + d / fov * (w / 2.0)
		var a := 1.0 - pow(absf(d) / fov, 2.0)
		var col := color_of(m)
		draw_shape(c, String(m.get("shape", "pin")), Vector2(x, cy + 22), 17.0, Color(col, a))
		var txt := "%d м" % int(dist)
		c.draw_string_outline(hud.f_bold, Vector2(x - 30, cy + 44), txt, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, 3, Color(0, 0, 0, 0.6 * a))
		c.draw_string(hud.f_bold, Vector2(x - 30, cy + 44), txt, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color(col.lightened(0.4), 0.9 * a))

## Значки меток в мире: проекция на экран с именем и расстоянием
func _draw_world() -> void:
	var all: Array = game.markers + _event_marks() if game.player != null else []
	if game.player == null or game.world == null or all.is_empty():
		return
	var cam: Camera3D = game.player.camera
	if cam == null:
		return
	var pp: Vector3 = game.player.position
	for m in all:
		var x := float(m["x"])
		var z := float(m["z"])
		var dist := Vector2(x - pp.x, z - pp.z).length()
		if dist < maxf(4.0, float(m.get("near", 0.0))):
			continue
		var wp := Vector3(x, maxf(float(game.world.h(x, z)), -1.0) + 2.2, z)
		if m.has("y"):
			wp.y = float(m["y"]) + 2.4
		if cam.is_position_behind(wp):
			continue
		var sp := cam.unproject_position(wp)
		var vs := overlay.size
		if sp.x < -40 or sp.y < -40 or sp.x > vs.x + 40 or sp.y > vs.y + 40:
			continue
		var col := color_of(m)
		var fade := clampf((dist - maxf(4.0, float(m.get("near", 0.0)))) / 6.0, 0.0, 1.0)
		draw_shape(overlay, String(m.get("shape", "pin")), sp, 22.0, Color(col, 0.95 * fade))
		var txt := "%s · %d м" % [_title(m), int(dist)]
		overlay.draw_string_outline(hud.f_bold, sp + Vector2(-110, 30), txt, HORIZONTAL_ALIGNMENT_CENTER, 220, 14, 5, Color(0, 0, 0, 0.7 * fade))
		overlay.draw_string(hud.f_bold, sp + Vector2(-110, 30), txt, HORIZONTAL_ALIGNMENT_CENTER, 220, 14, Color(col.lightened(0.45), 0.95 * fade))
