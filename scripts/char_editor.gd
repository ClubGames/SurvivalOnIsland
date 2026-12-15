class_name CharEditor
extends Control
## 0.36: редактор персонажа. Выживший стоит на помосте в отдельном 3D-мире: мышью его можно крутить,
## колесом — приблизить к лицу; снизу — позы и эмоции, справа — вкладки «Тело», «Лицо», «Волосы», «Одежда».
## Открывается перед новой игрой, из главного меню («Персонаж») и у зеркала в игре.

const PANEL_W := 480.0
const TABS := [["body", "Тело"], ["face", "Лицо"], ["hair", "Волосы"], ["clothes", "Одежда"]]
const POSES := [["normal", "Стоит"], ["walk", "Идёт"], ["run", "Бежит"], ["crouch", "Присел"], ["sit", "Сидит"]]
const EMOTES := [["wave", "Привет"], ["thumbs_up", "Класс"], ["victory", "Победа!"], ["shrug", "Не знаю"], ["dance", "Танец"]]

var hud
var game
var mode := ""                # "new" — перед новой игрой, "menu" — из главного меню, "mirror" — у зеркала
var look := {}
var model: Humanoid
var vp: SubViewport
var view: SubViewportContainer
var cam: Camera3D
var pivot: Node3D
var stool: MeshInstance3D
var yaw := 0.35
var zoom := 0.0               # 0 — во весь рост, 1 — лицо
var zoom_t := 0.0
var dragging := false
var pose := "normal"
var phase := 0.0
var rows := {}                # ключ → {id или индекс: Button}
var sliders := {}
var pages := {}
var tab_btns := {}
var pose_btns := {}
var title_lbl: Label
var sub_lbl: Label
var done_btn: Button
var cancel_btn: Button
var rng := RandomNumberGenerator.new()

func setup(h) -> void:
	hud = h
	game = h.game
	rng.randomize()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_view()
	_build_panel()
	_build_bottom()

# ---------------- 3D: помост, свет, камера ----------------
func _build_view() -> void:
	view = SubViewportContainer.new()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.stretch = true
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	view.gui_input.connect(_view_input)
	add_child(view)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	view.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.075, 0.085, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.66, 0.75)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.075, 0.085, 0.1)
	env.fog_density = 0.07
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(32.0), 0.0)
	key.light_energy = 1.25
	key.light_color = Color(1.0, 0.95, 0.86)
	key.shadow_enabled = true
	vp.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.2, 2.3, -1.8)
	rim.light_color = Color(0.97, 0.66, 0.3)
	rim.light_energy = 2.2
	rim.omni_range = 5.0
	vp.add_child(rim)
	var fill := OmniLight3D.new()
	fill.position = Vector3(1.6, 1.4, 2.2)
	fill.light_color = Color(0.6, 0.75, 1.0)
	fill.light_energy = 0.7
	fill.omni_range = 6.0
	vp.add_child(fill)
	# помост из досок на песке
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	ground.material_override = Tex.mat("sand", Color(0.62, 0.56, 0.45), false, 8.0)
	vp.add_child(ground)
	var podium := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.85
	cm.bottom_radius = 0.9
	cm.height = 0.14
	cm.radial_segments = 32
	podium.mesh = cm
	podium.position.y = 0.07
	podium.material_override = Tex.mat("planks", Color(0.72, 0.56, 0.4), false, 1.5)
	vp.add_child(podium)
	pivot = Node3D.new()
	pivot.position.y = 0.14
	vp.add_child(pivot)
	# табурет для позы «сидит»
	stool = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.44, 0.42, 0.36)
	stool.mesh = bm
	stool.position = Vector3(0, 0.21, -0.06)
	stool.material_override = Tex.mat("crate", Color(0.8, 0.68, 0.52), false, 1.0)
	stool.visible = false
	pivot.add_child(stool)
	cam = Camera3D.new()
	cam.fov = 34.0
	cam.near = 0.03
	vp.add_child(cam)

# ---------------- правая панель ----------------
func _build_panel() -> void:
	var pc := PanelContainer.new()
	pc.anchor_left = 1.0
	pc.anchor_right = 1.0
	pc.anchor_top = 0.0
	pc.anchor_bottom = 1.0
	pc.offset_left = -PANEL_W - 24.0
	pc.offset_right = -24.0
	pc.offset_top = 24.0
	pc.offset_bottom = -24.0
	pc.add_theme_stylebox_override("panel", Hud._sb(Color(0.05, 0.055, 0.06, 0.9), 12, Color(1, 1, 1, 0.08), 1, 16))
	add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	title_lbl = hud._label("Ваш выживший", 30, Hud.C_TEXT, hud.f_title)
	vb.add_child(title_lbl)
	sub_lbl = hud._label("", 14, Hud.C_DIM)
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sub_lbl)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 6)
	vb.add_child(tb)
	var grp := ButtonGroup.new()
	for t in TABS:
		var b: Button = hud._button(String(t[1]), _show_tab.bind(String(t[0])), 16)
		b.toggle_mode = true
		b.button_group = grp
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_child(b)
		tab_btns[String(t[0])] = b
	vb.add_child(hud._sep())
	for t in TABS:
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		vb.add_child(sc)
		var page := VBoxContainer.new()
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 6)
		sc.add_child(page)
		pages[String(t[0])] = sc
		match String(t[0]):
			"body":
				_opt_row(page, "Пол", "fem", [[false, "Мужской"], [true, "Женский"]])
				_swatch_row(page, "Кожа", "skin")
				_slider_row(page, "Рост", "height", ["ниже", "выше"])
				_slider_row(page, "Телосложение", "build", ["худее", "крепче"])
				_opt_row(page, "Татуировка", "tattoo", Appearance.OPTS["tattoo"])
				page.add_child(_note("Татуировку на предплечье видно с закатанными или короткими рукавами."))
			"face":
				_swatch_row(page, "Глаза", "eyes")
				_opt_row(page, "Шрам", "scar", Appearance.OPTS["scar"])
				_opt_row(page, "Веснушки", "freckles", [[false, "Нет"], [true, "Есть"]])
				_opt_row(page, "Раскраска", "paint", Appearance.OPTS["paint"])
				_swatch_row(page, "Цвет раскраски", "paint_c")
				_opt_row(page, "Очки", "glasses", Appearance.OPTS["glasses"])
			"hair":
				_opt_row(page, "Причёска", "hair", Appearance.OPTS["hair"])
				_swatch_row(page, "Цвет волос", "hair_c")
				_opt_row(page, "Борода и усы", "beard", Appearance.OPTS["beard"])
			"clothes":
				_opt_row(page, "Головной убор", "head", Appearance.OPTS["head"])
				_swatch_row(page, "Цвет убора", "hat_c")
				_swatch_row(page, "Толстовка", "top_c")
				_opt_row(page, "Рукава", "sleeves", Appearance.OPTS["sleeves"])
				_swatch_row(page, "Штаны", "pants_c")
				_swatch_row(page, "Ботинки", "boots_c")
	vb.add_child(hud._sep())
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 8)
	vb.add_child(r1)
	var rnd: Button = hud._button("Случайно", randomize_look, 17)
	rnd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if Icons.has("ui_dice"):
		Icons.set_button(rnd, "ui_dice", 22)
	r1.add_child(rnd)
	var rst: Button = hud._button("Сбросить", reset_look, 17)
	rst.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1.add_child(rst)
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 8)
	vb.add_child(r2)
	cancel_btn = hud._button("Отмена", cancel, 19)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(cancel_btn)
	done_btn = hud._button("Готово", confirm, 19, "Primary")
	done_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(done_btn)

func _note(t: String) -> Label:
	var l: Label = hud._label(t, 13, Hud.C_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _row_head(page: Control, title: String) -> void:
	page.add_child(hud._gap(4))
	page.add_child(hud._label(title, 15, Hud.C_ACC))

## Ряд вариантов: кнопки-переключатели
func _opt_row(page: Control, title: String, key: String, opts: Array) -> void:
	_row_head(page, title)
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	page.add_child(fl)
	var grp := ButtonGroup.new()
	var m := {}
	for o in opts:
		var b: Button = hud._button(String(o[1]), set_opt.bind(key, o[0]), 15)
		b.toggle_mode = true
		b.button_group = grp
		fl.add_child(b)
		m[str(o[0])] = b
	rows[key] = m

## Ряд цветов: квадратики палитры
func _swatch_row(page: Control, title: String, key: String) -> void:
	_row_head(page, title)
	var fl := HFlowContainer.new()
	fl.add_theme_constant_override("h_separation", 6)
	fl.add_theme_constant_override("v_separation", 6)
	page.add_child(fl)
	var grp := ButtonGroup.new()
	var m := {}
	var pal: Array = Appearance.COLORS[key]
	for i in pal.size():
		var c: Color = pal[i]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = grp
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(34, 34)
		b.add_theme_stylebox_override("normal", Hud._sb(c, 7, Color(1, 1, 1, 0.18), 2, 0))
		b.add_theme_stylebox_override("hover", Hud._sb(c.lightened(0.08), 7, Color(1, 1, 1, 0.8), 2, 0))
		b.add_theme_stylebox_override("pressed", Hud._sb(c, 7, Hud.C_ACC, 4, 0))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(set_opt.bind(key, i))
		fl.add_child(b)
		m[str(i)] = b
	rows[key] = m

func _slider_row(page: Control, title: String, key: String, ends: Array) -> void:
	_row_head(page, title)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	page.add_child(hb)
	hb.add_child(hud._label(String(ends[0]), 14, Hud.C_DIM))
	var sl := HSlider.new()
	sl.min_value = float(Appearance.RANGES[key][0])
	sl.max_value = float(Appearance.RANGES[key][1])
	sl.step = 1.0
	sl.tick_count = int(sl.max_value - sl.min_value) + 1
	sl.ticks_on_borders = true
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(v: float) -> void: set_opt(key, int(v)))
	hb.add_child(sl)
	hb.add_child(hud._label(String(ends[1]), 14, Hud.C_DIM))
	sliders[key] = sl

# ---------------- нижняя полоса: вид, позы, эмоции ----------------
func _build_bottom() -> void:
	var bar := VBoxContainer.new()
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 28.0
	bar.offset_top = -132.0
	bar.offset_bottom = -24.0
	bar.add_theme_constant_override("separation", 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var r0 := HBoxContainer.new()
	r0.add_theme_constant_override("separation", 6)
	bar.add_child(r0)
	var grp := ButtonGroup.new()
	for p in POSES:
		var b: Button = hud._button(String(p[1]), set_pose.bind(String(p[0])), 15)
		b.toggle_mode = true
		b.button_group = grp
		r0.add_child(b)
		pose_btns[String(p[0])] = b
	r0.add_child(hud._gap(0))
	var fb: Button = hud._button("Во весь рост", set_zoom.bind(0.0), 15)
	r0.add_child(fb)
	var fc: Button = hud._button("Лицо", set_zoom.bind(1.0), 15)
	r0.add_child(fc)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 6)
	bar.add_child(r1)
	for e in EMOTES:
		r1.add_child(hud._button(String(e[1]), play_emote.bind(String(e[0])), 15))
	var hint: Label = hud._label("Мышь с зажатой кнопкой — повернуть · колесо — ближе к лицу · Esc — отмена", 13, Hud.C_DIM, null, true)
	bar.add_child(hint)

# ---------------- работа ----------------
## Открыть: m — откуда (new/menu/mirror), start — с какой внешности начать
func begin(m: String, start: Dictionary) -> void:
	mode = m
	look = Appearance.clean(start)
	yaw = 0.35
	zoom = 0.0
	zoom_t = 0.0
	pose = "normal"
	match mode:
		"new":
			title_lbl.text = "Новый выживший"
			sub_lbl.text = "Каким вы выбрались на берег после крушения? Внешность потом можно сменить у зеркала."
			done_btn.text = "На остров!"
			cancel_btn.text = "Назад"
		"mirror":
			title_lbl.text = "Зеркало"
			sub_lbl.text = "Новая причёска, одежда, раскраска — другие игроки увидят вас таким сразу."
			done_btn.text = "Готово"
			cancel_btn.text = "Отмена"
		_:
			title_lbl.text = "Ваш выживший"
			sub_lbl.text = "Таким вы появитесь в новой игре и у друзей в сетевой."
			done_btn.text = "Сохранить"
			cancel_btn.text = "Назад"
	_show_tab("body")
	(pose_btns["normal"] as Button).set_pressed_no_signal(true)
	_rebuild()
	_refresh()

func set_opt(key: String, v: Variant) -> void:
	look[key] = v
	look = Appearance.clean(look)
	_rebuild()
	_refresh()

func randomize_look() -> void:
	look = Appearance.random(rng)
	_rebuild()
	_refresh()

func reset_look() -> void:
	look = Appearance.defaults()
	_rebuild()
	_refresh()

func set_pose(p: String) -> void:
	pose = p
	if model != null:
		model.play_gesture("")

func set_zoom(z: float) -> void:
	zoom = z

func play_emote(id: String) -> void:
	if pose == "sit" or pose == "run":
		set_pose("normal")
		(pose_btns["normal"] as Button).set_pressed_no_signal(true)
	if model != null:
		model.play_gesture(id)

func confirm() -> void:
	var lk := look.duplicate()
	match mode:
		"new":
			game.settings["look"] = lk
			game.save_settings()
			hud.open_panel("menu")
			game.start_game()
		"mirror":
			game.set_look(lk, true)
			hud.close_panel()
			game.hud.message("Вы посмотрели в зеркало — так вас теперь и видят.", "good")
		_:
			game.settings["look"] = lk
			game.save_settings()
			hud.open_panel("menu")

func cancel() -> void:
	if mode == "mirror":
		hud.close_panel()
	else:
		hud.open_panel("menu")

func _show_tab(id: String) -> void:
	for k in pages:
		(pages[k] as Control).visible = k == id
	(tab_btns[id] as Button).set_pressed_no_signal(true)

## Кнопки и ползунки — по текущей внешности
func _refresh() -> void:
	for key in rows:
		var m: Dictionary = rows[key]
		var cur := str(look.get(key, ""))
		for id in m:
			(m[id] as Button).set_pressed_no_signal(id == cur)
	for key in sliders:
		(sliders[key] as HSlider).set_value_no_signal(float(look.get(key, 0)))

func _rebuild() -> void:
	var g := ""
	var gt := 0.0
	if model != null and is_instance_valid(model):
		g = String(model.gesture)
		gt = float(model.gesture_t)
		pivot.remove_child(model)
		model.queue_free()
	model = Humanoid.new()
	model.app = look.duplicate()
	model.build("player", "")
	model.gesture = g
	model.gesture_t = gt
	pivot.add_child(model)

func _view_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom + 0.15, 0.0, 1.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom - 0.15, 0.0, 1.0)
		return
	var mm := ev as InputEventMouseMotion
	if mm != null and dragging:
		yaw += mm.relative.x * 0.01

func _input(ev: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var k := ev as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		cancel()

func _process(dt: float) -> void:
	if not is_visible_in_tree() or model == null:
		return
	tick_view(dt)

## Кадр редактора: поза, эмоция, камера (вынесено отдельно — тесты вызывают без отрисовки)
func tick_view(dt: float) -> void:
	zoom_t = lerpf(zoom_t, zoom, minf(1.0, dt * 6.0))
	var spd := 0.0
	var ps := "normal"
	match pose:
		"walk":
			spd = 1.6
		"run":
			spd = 4.6
		"crouch":
			ps = "crouch"
		"sit":
			ps = "sit"
	phase += dt * (spd * 2.4 + 0.5)
	pivot.rotation.y = yaw
	model.gesture_tick(dt)
	model.animate(phase, spd, ps, 0.0, 0.0, false)
	stool.visible = ps == "sit"
	# камера: во весь рост ↔ лицо; персонаж — посередине свободной от панели части экрана
	var hs: float = model.body.scale.y
	var low := 0.84 if ps == "normal" else 0.6
	var face_y := 1.6 * hs + 0.14
	if model.head_pivot != null and model.head_pivot.is_inside_tree():
		face_y = pivot.to_local(model.head_pivot.global_position).y + 0.14 + 0.12 * hs
	var target := Vector3(0, lerpf(low + 0.14, face_y, zoom_t), 0)
	var dist := lerpf(4.6, 1.05, zoom_t)
	cam.position = target + Vector3(0, lerpf(0.3, 0.03, zoom_t), dist)
	cam.look_at(target, Vector3.UP)
	var sz := size if size.x > 10.0 else Vector2(1600, 900)
	var half_h := dist * tan(deg_to_rad(cam.fov) * 0.5)
	var half_w := half_h * sz.x / maxf(1.0, sz.y)
	var ofs_px := (PANEL_W + 24.0) * 0.5
	cam.h_offset = ofs_px / (sz.x * 0.5) * half_w
