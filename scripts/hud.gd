class_name Hud
extends CanvasLayer
## Интерфейс: HUD, главное меню, инвентарь, лут, торговля, карта, пауза, смерть.
## Стиль: тёмное «стекло», слоты с иконками, минимум текста на экране.

var game
var root: Control
var hud_root: Control
var panel := ""            # "", menu, pause, inventory, loot, trade, map, death
var panels := {}

# шрифты
var f_body: Font
var f_bold: Font
var f_title: Font
var font: Font             # для рисования на карте/компасе

# ---- HUD
var prompt_box: HBoxContainer
# полоска здоровья того, на что смотрит игрок (постройка, NPC, глыба)
var target_box: PanelContainer
var target_name: Label
var target_val: Label
var target_bar: ProgressBar
var target_fill: StyleBoxFlat
var _target_key := ""
var prompt_key: PanelContainer
var prompt_lbl: Label
var msg_box: VBoxContainer
var clock_lbl: Label
var phase_icon: Control
var phase_box: HBoxContainer
var nightwarn_lbl: Label
var down_lbl: Label          # «ВЫ РАНЕНЫ» и сколько осталось
var down_sub: Label
var hold_bar: ProgressBar    # удержание E: поднять товарища / аптечка / сдаться
var save_box: HBoxContainer
var bars := {}             # id -> {row, bar, val}
var ammo_box: VBoxContainer
var ammo_mag: Label
var ammo_res: Label
var ammo_icon_holder: Control
var reload_bar: ProgressBar
var wname_lbl: Label
var wname_t := 0.0
var hotbar: HBoxContainer
var hot_slots: Array = []  # [{panel, holder, num, ammo, count, shown}]
var minimap: Control
var compass: Control
var crosshair: Control
var scope: ColorRect          # оптический прицел винтовки (ПКМ)
var vignette: ColorRect
var under_fx: ColorRect      # 0.31: под водой — сине-зелёный оттенок и рамка маски
var nearmiss: ColorRect
var hit_t := 0.0
var hit_head := false
var hurt_v := 0.0
var nearmiss_t := 0.0
var pulse := 0.0
var map_tex: Texture2D
var _last_weapon := ""
var effects_box: HBoxContainer   # плашки эффектов над полосками здоровья: температура, отравление, тошнота (0.18)
var _eff_badges := {}            # id -> {panel, label}
var _last_prompt := "-"

# ---- меню
var menu_seed: LineEdit
var menu_sens: HSlider
var menu_vol: HSlider
var menu_quality: OptionButton
var loading_lbl: Label
var menu_continue: Button
var menu_save_info: Label
var menu_cards := {}
var menu_new_note: Label

# ---- окна
var inv_ui: InvUI
var build_ui: BuildUI
var markers_ui: MarkerUI
var gesture_ui: GestureWheel      # колесо эмоций [B] (0.26)
var phrase_ui: GestureWheel       # колесо быстрых фраз [T] (0.27)
var chat_ui: ChatUI               # чат [Enter] (0.27)
var console: DevConsole            # консоль разработчика [Ё] / [F1] (0.28.1)
var char_ui: CharEditor            # 0.36: редактор персонажа (новая игра, меню «Персонаж», зеркало)
var _hint_at := {}                # подсказка -> когда показывали (чтобы не сыпать одно и то же)
var village_ui: VillageUI
var farm_ui: FarmUI
var quest_lbl: Label
var _quest_lbl_t := 0.0
var build_hint: Label
var pickup_box: VBoxContainer
var hud_queue: HBoxContainer
var _hud_queue_sig := ""
var _hud_queue_lbl: Label
var _hud_queue_bar: ProgressBar
var trade_title: Label
var trade_greet: Label
var trade_buy: VBoxContainer
var trade_sell: VBoxContainer
var trade_scrap: Label
var trade_npc = null
var bigmap: Control
var death_stats: Label
var death_load: Button
# сохранения
var menu_saves_list: VBoxContainer
var saves_list: VBoxContainer
var saves_new_row: Control
var saves_new_name: LineEdit
var saves_back := "pause"
var _del_confirm := ""
# сетевая игра
var menu_name: LineEdit
var menu_ip: LineEdit
var menu_found: VBoxContainer
var menu_net_status: Label
var pause_btns := {}
var pause_net_lbl: Label
var pause_host_btn: Button
var pause_team_box: VBoxContainer     # 0.27: команда — кто в ней, позвать, принять, выйти
var death_btns := {}
var note_title: Label            # записка / журнал (сюжет 0.20)
var note_text: Label
var credits_stats: Label         # титры после спасения
var credits_btns := {}
var death_spawns: VBoxContainer   # кнопки «Очнуться: спальник / кровать»
var _death_spawn_t := 0.0
var net_lbl: Label
var _net_lbl_t := 0.0

# ---- палитра
const C_TEXT := Color(0.93, 0.92, 0.88)
const C_DIM := Color(0.6, 0.61, 0.58)
const C_FAINT := Color(1, 1, 1, 0.07)
const C_ACC := Color(0.97, 0.66, 0.26)
const C_GOOD := Color(0.56, 0.86, 0.45)
const C_WARN := Color(0.96, 0.42, 0.33)
const C_GLASS := Color(0.05, 0.055, 0.06, 0.84)
const C_SLOT := Color(0.11, 0.115, 0.12, 0.86)
const C_SLOT_HI := Color(0.17, 0.165, 0.15, 0.95)

const VITALS := [
	# 0.31: воздух — виден только под водой и пока не восстановился (как выносливость)
	["air", "Воздух", Color(0.55, 0.86, 1.0), "ui_air"],
	["hp", "Здоровье", Color(0.9, 0.27, 0.25), "ui_health"],
	["food", "Сытость", Color(0.93, 0.62, 0.24), "ui_food"],
	["water", "Жажда", Color(0.3, 0.64, 0.96), "ui_thirst"],
	["stamina", "Выносливость", Color(0.85, 0.85, 0.4), "ui_stamina"],
]

const MON_ICONS := {
	"sunken": ["⚓", Color(0.45, 0.8, 1.0)],
	"wreck": ["⚓", Color(0.9, 0.9, 0.9)], "village": ["⌂", Color(0.5, 1.0, 0.5)], "bandit_base": ["☠", Color(1.0, 0.35, 0.3)],
	"lighthouse": ["♜", Color(1.0, 0.95, 0.6)], "radio": ["⚡", Color(1.0, 0.8, 0.4)], "military": ["✪", Color(0.7, 0.85, 0.5)],
	"ruins": ["▙", Color(0.85, 0.75, 0.6)], "plane": ["✈", Color(0.8, 0.9, 1.0)], "islet": ["◆", Color(0.55, 0.9, 1.0)],
	"cave": ["◗", Color(0.7, 0.85, 1.0)], "grotto": ["◗", Color(0.6, 0.75, 0.9)],
}

func _init(g) -> void:
	game = g
	layer = 10

func _ready() -> void:
	f_body = _load_font("res://assets/fonts/Rubik-Regular.ttf", ["Segoe UI", "Arial", "Noto Sans", "DejaVu Sans"])
	f_bold = _load_font("res://assets/fonts/Rubik-SemiBold.ttf", ["Segoe UI Semibold", "Arial", "Noto Sans", "DejaVu Sans"])
	f_title = _load_font("res://assets/fonts/RussoOne-Regular.ttf", ["Impact", "Arial Black", "DejaVu Sans"])
	font = f_bold
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(root)
	_build_hud()
	gesture_ui = GestureWheel.new(self)
	gesture_ui.build(hud_root)
	chat_ui = ChatUI.new(self)
	chat_ui.build(hud_root)
	phrase_ui = GestureWheel.new(self, ChatUI.PHRASES, "Быстрые фразы", "T")
	phrase_ui.build(hud_root)
	_build_menu()
	_build_pause()
	var cs := _screen("char", 0.0)
	char_ui = CharEditor.new()
	char_ui.setup(self)
	cs.add_child(char_ui)
	inv_ui = InvUI.new(self)
	inv_ui.build()
	build_ui = BuildUI.new(self)
	build_ui.build()
	_build_trade()
	village_ui = VillageUI.new(self)
	village_ui.build()
	farm_ui = FarmUI.new(self)
	farm_ui.build()
	_build_map()
	_build_death()
	_build_note()
	_build_credits()
	_build_saves()
	console = DevConsole.new(self)
	console.build()
	hud_root.visible = false

static func _load_font(path: String, fallback: Array) -> Font:
	if ResourceLoader.exists(path):
		var f := load(path) as Font
		if f != null:
			return f
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(fallback)
	return sf

# ================= стиль =================
static func _sb(c: Color, radius: int = 8, border: Color = Color.TRANSPARENT, bw: int = 1, pad: float = 8.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.content_margin_left = pad + 4.0
	s.content_margin_right = pad + 4.0
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	s.anti_aliasing = true
	return s

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = f_body
	th.default_font_size = 17
	th.set_color("font_color", "Label", C_TEXT)
	# кнопки: плоские, подсветка рамкой
	th.set_font("font", "Button", f_bold)
	th.set_color("font_color", "Button", C_TEXT)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.3))
	th.set_color("icon_disabled_color", "Button", Color(1, 1, 1, 0.35))
	th.set_stylebox("normal", "Button", _sb(Color(1, 1, 1, 0.06), 8, Color(1, 1, 1, 0.08), 1, 9))
	th.set_stylebox("hover", "Button", _sb(Color(1, 1, 1, 0.11), 8, Color(C_ACC, 0.7), 1, 9))
	th.set_stylebox("pressed", "Button", _sb(Color(C_ACC, 0.25), 8, C_ACC, 1, 9))
	th.set_stylebox("disabled", "Button", _sb(Color(1, 1, 1, 0.03), 8, Color(1, 1, 1, 0.04), 1, 9))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_constant("h_separation", "Button", 8)
	# основная (акцентная) кнопка
	th.set_type_variation("Primary", "Button")
	th.set_stylebox("normal", "Primary", _sb(C_ACC, 8, Color.TRANSPARENT, 0, 11))
	th.set_stylebox("hover", "Primary", _sb(C_ACC.lightened(0.15), 8, Color.TRANSPARENT, 0, 11))
	th.set_stylebox("pressed", "Primary", _sb(C_ACC.darkened(0.15), 8, Color.TRANSPARENT, 0, 11))
	th.set_stylebox("disabled", "Primary", _sb(Color(C_ACC, 0.3), 8, Color.TRANSPARENT, 0, 11))
	th.set_color("font_color", "Primary", Color(0.1, 0.07, 0.03))
	th.set_color("font_hover_color", "Primary", Color(0.05, 0.03, 0.0))
	th.set_color("font_pressed_color", "Primary", Color(0.05, 0.03, 0.0))
	# пункт меню: без фона, подсветка полоской
	th.set_type_variation("MenuItem", "Button")
	var mi := StyleBoxFlat.new()
	mi.bg_color = Color(0, 0, 0, 0)
	mi.content_margin_left = 18
	mi.content_margin_top = 8
	mi.content_margin_bottom = 8
	th.set_stylebox("normal", "MenuItem", mi)
	var mih := mi.duplicate() as StyleBoxFlat
	mih.bg_color = Color(1, 1, 1, 0.05)
	mih.border_color = C_ACC
	mih.border_width_left = 3
	th.set_stylebox("hover", "MenuItem", mih)
	th.set_stylebox("pressed", "MenuItem", mih)
	th.set_stylebox("focus", "MenuItem", StyleBoxEmpty.new())
	th.set_font("font", "MenuItem", f_title)
	th.set_font_size("font_size", "MenuItem", 26)
	th.set_color("font_hover_color", "MenuItem", C_ACC)
	th.set_color("font_pressed_color", "MenuItem", C_ACC)
	# слот предмета
	th.set_type_variation("Slot", "Button")
	th.set_stylebox("normal", "Slot", _sb(C_SLOT, 10, C_FAINT, 1, 4))
	th.set_stylebox("hover", "Slot", _sb(C_SLOT_HI, 10, Color(C_ACC, 0.6), 1, 4))
	th.set_stylebox("pressed", "Slot", _sb(C_SLOT_HI, 10, C_ACC, 2, 4))
	th.set_stylebox("disabled", "Slot", _sb(Color(C_SLOT, 0.5), 10, C_FAINT, 1, 4))
	th.set_stylebox("focus", "Slot", StyleBoxEmpty.new())
	th.set_type_variation("SlotActive", "Button")
	th.set_stylebox("normal", "SlotActive", _sb(C_SLOT_HI, 10, C_ACC, 2, 4))
	th.set_stylebox("hover", "SlotActive", _sb(C_SLOT_HI, 10, C_ACC.lightened(0.2), 2, 4))
	th.set_stylebox("pressed", "SlotActive", _sb(C_SLOT_HI, 10, C_ACC, 2, 4))
	th.set_stylebox("focus", "SlotActive", StyleBoxEmpty.new())
	# панели
	th.set_stylebox("panel", "PanelContainer", _sb(C_GLASS, 14, C_FAINT, 1, 18))
	th.set_type_variation("Chip", "PanelContainer")
	th.set_stylebox("panel", "Chip", _sb(Color(0.05, 0.055, 0.06, 0.72), 9, C_FAINT, 1, 6))
	th.set_type_variation("Card", "PanelContainer")
	th.set_stylebox("panel", "Card", _sb(Color(1, 1, 1, 0.035), 10, C_FAINT, 1, 10))
	# поля ввода и слайдеры
	th.set_stylebox("normal", "LineEdit", _sb(Color(0, 0, 0, 0.35), 8, Color(1, 1, 1, 0.1), 1, 8))
	th.set_stylebox("focus", "LineEdit", _sb(Color(0, 0, 0, 0.35), 8, C_ACC, 1, 8))
	th.set_color("font_color", "LineEdit", C_TEXT)
	th.set_color("caret_color", "LineEdit", C_ACC)
	var track := _sb(Color(1, 1, 1, 0.12), 3, Color.TRANSPARENT, 0, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	th.set_stylebox("slider", "HSlider", track)
	var fill := _sb(C_ACC, 3, Color.TRANSPARENT, 0, 0)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	th.set_stylebox("grabber_area", "HSlider", fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", fill)
	th.set_icon("grabber", "HSlider", _dot_tex(16, C_TEXT))
	th.set_icon("grabber_highlight", "HSlider", _dot_tex(18, C_ACC))
	th.set_stylebox("normal", "OptionButton", _sb(Color(0, 0, 0, 0.35), 8, Color(1, 1, 1, 0.1), 1, 8))
	th.set_stylebox("hover", "OptionButton", _sb(Color(0, 0, 0, 0.45), 8, Color(C_ACC, 0.6), 1, 8))
	th.set_stylebox("pressed", "OptionButton", _sb(Color(0, 0, 0, 0.45), 8, C_ACC, 1, 8))
	th.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	th.set_stylebox("panel", "PopupMenu", _sb(Color(0.08, 0.085, 0.09, 0.98), 8, C_FAINT, 1, 6))
	th.set_stylebox("hover", "PopupMenu", _sb(Color(C_ACC, 0.25), 6, Color.TRANSPARENT, 0, 4))
	th.set_stylebox("panel", "TooltipPanel", _sb(Color(0.06, 0.065, 0.07, 0.97), 8, Color(C_ACC, 0.4), 1, 8))
	th.set_color("font_color", "TooltipLabel", C_TEXT)
	th.set_font("font", "TooltipLabel", f_body)
	th.set_font_size("font_size", "TooltipLabel", 15)
	# скролл
	th.set_stylebox("scroll", "VScrollBar", _sb(Color(1, 1, 1, 0.04), 4, Color.TRANSPARENT, 0, 2))
	th.set_stylebox("grabber", "VScrollBar", _sb(Color(1, 1, 1, 0.18), 4, Color.TRANSPARENT, 0, 2))
	th.set_stylebox("grabber_highlight", "VScrollBar", _sb(Color(C_ACC, 0.6), 4, Color.TRANSPARENT, 0, 2))
	th.set_stylebox("grabber_pressed", "VScrollBar", _sb(C_ACC, 4, Color.TRANSPARENT, 0, 2))
	return th

static func _dot_tex(sz: int, c: Color) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var r := sz / 2.0
	for y in sz:
		for x in sz:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			img.set_pixel(x, y, Color(c, clampf(r - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

func _label(text: String, size: int = 17, color: Color = C_TEXT, f: Font = null, outline: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if f != null:
		l.add_theme_font_override("font", f)
	if outline:
		l.add_theme_constant_override("outline_size", 5)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(text: String, cb: Callable, size: int = 17, variation: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	if variation != "":
		b.theme_type_variation = variation
	b.mouse_entered.connect(_hover_sfx)
	return b

func _hover_sfx() -> void:
	pass

func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _sep() -> ColorRect:
	var c := ColorRect.new()
	c.color = C_FAINT
	c.custom_minimum_size = Vector2(0, 1)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _screen(name: String, dim: float = 0.55) -> Control:
	var s := Control.new()
	s.name = name
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.02, dim)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(bg)
	s.visible = false
	root.add_child(s)
	panels[name] = s
	return s

## Окно по центру: заголовок (иконка + название + крестик), разделитель, содержимое
func _window(parent: Control, title: String, min_size: Vector2, closable: bool = true, icon_id: String = "") -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(center)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = min_size
	center.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	pc.add_child(vb)
	var head := HBoxContainer.new()
	head.name = "Head"
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	if icon_id != "" and Icons.has(icon_id):
		head.add_child(Icons.rect(icon_id, 38))
	var t := _label(title, 26, C_TEXT, f_title)
	t.name = "Title"
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(t)
	if closable:
		var xb := _button("✕", close_panel.bind(false), 18)
		xb.custom_minimum_size = Vector2(40, 40)
		xb.tooltip_text = "Закрыть (Esc)"
		if Icons.has("ui_close"):
			xb.text = ""
			Icons.set_button(xb, "ui_close", 22)
			xb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_child(xb)
	vb.add_child(_sep())
	return vb

## Слот предмета: иконка + счётчик в углу
func _slot(id: String, count: int, size: float, cb: Callable, active: bool = false) -> Button:
	var b := Button.new()
	b.theme_type_variation = "SlotActive" if active else "Slot"
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	var ic := Icons.rect(id, size * 0.74)
	ic.position = Vector2(size, size) * 0.13
	ic.size = Vector2(size, size) * 0.74
	b.add_child(ic)
	if count > 1:
		var c := _label("×%d" % count if count < 1000 else str(count), 14, C_TEXT, f_bold, true)
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		c.position = Vector2(4, size - 24)
		c.size = Vector2(size - 10, 20)
		b.add_child(c)
	return b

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
	vs.code = "shader_type canvas_item;\nuniform float amount = 0.0;\nuniform float base = 0.0;\nvoid fragment(){ float d = distance(UV, vec2(0.5)); float a = smoothstep(0.42, 0.85, d); COLOR = vec4(mix(vec3(0.0), vec3(0.65, 0.0, 0.0), clamp(amount * 2.0, 0.0, 1.0)), a * max(base, amount)); }"
	var vm := ShaderMaterial.new()
	vm.shader = vs
	vignette.material = vm
	hud_root.add_child(vignette)
	under_fx = ColorRect.new()
	under_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	under_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var us := Shader.new()
	us.code = """shader_type canvas_item;
uniform float mask = 0.0;
uniform float t = 0.0;
uniform vec2 res = vec2(1280.0, 720.0);
void fragment() {
	vec2 p = (UV - 0.5) * vec2(res.x / res.y, 1.0);
	float d = length(UV - 0.5);
	float caust = 0.5 + 0.5 * sin(p.x * 23.0 + t * 1.7) * sin(p.y * 19.0 - t * 1.3);
	vec4 c = vec4(0.05, 0.32, 0.38, 0.16 + smoothstep(0.3, 0.8, d) * 0.4 - caust * 0.04);
	// маска: одно широкое стекло со скруглёнными углами и выемкой под нос
	vec2 q = abs(vec2(p.x, p.y + 0.03)) / vec2(0.8, 0.44);
	float lens = pow(pow(q.x, 4.0) + pow(q.y, 4.0), 0.25);
	float nose = 1.0 - smoothstep(0.0, 0.16, length((p - vec2(0.0, 0.5)) / vec2(0.75, 1.0)) - 0.02);
	float frame = max(smoothstep(0.97, 1.03, lens), nose) * mask;
	c = mix(c, vec4(0.02, 0.03, 0.035, 0.97), frame);
	COLOR = c;
}"""
	var um := ShaderMaterial.new()
	um.shader = us
	under_fx.material = um
	under_fx.visible = false
	hud_root.add_child(under_fx)
	nearmiss = ColorRect.new()
	nearmiss.set_anchors_preset(Control.PRESET_FULL_RECT)
	nearmiss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nearmiss.color = Color(1, 1, 1, 0)
	hud_root.add_child(nearmiss)

	# оптика винтовки: чёрное поле вокруг круглого окуляра, тонкое перекрестие с утолщениями
	scope = ColorRect.new()
	scope.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ss := Shader.new()
	ss.code = """shader_type canvas_item;
uniform vec2 res = vec2(1920.0, 1080.0);
void fragment(){
	vec2 p = (UV - vec2(0.5)) * res / res.y;
	float r = length(p);
	float ring = smoothstep(0.43, 0.45, r);
	float edge = smoothstep(0.36, 0.45, r) * 0.55;
	float lw = 0.0016;
	float thick = 0.0045;
	float cx = (abs(p.x) < lw || (abs(p.x) < thick && abs(p.y) > 0.16)) ? 1.0 : 0.0;
	float cy = (abs(p.y) < lw || (abs(p.y) < thick && abs(p.x) > 0.16)) ? 1.0 : 0.0;
	float cross = max(cx, cy) * (1.0 - ring);
	float a = max(max(ring, edge), cross * 0.9);
	COLOR = vec4(0.0, 0.0, 0.0, a);
}"""
	var sm := ShaderMaterial.new()
	sm.shader = ss
	scope.material = sm
	scope.visible = false
	hud_root.add_child(scope)

	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.draw.connect(_draw_crosshair)
	hud_root.add_child(crosshair)

	# подсказка действия: клавиша + текст
	prompt_box = HBoxContainer.new()
	prompt_box.set_anchors_preset(Control.PRESET_CENTER)
	prompt_box.position = Vector2(-300, 54)
	prompt_box.size = Vector2(600, 36)
	prompt_box.alignment = BoxContainer.ALIGNMENT_CENTER
	prompt_box.add_theme_constant_override("separation", 10)
	prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(prompt_box)
	prompt_key = PanelContainer.new()
	prompt_key.add_theme_stylebox_override("panel", _sb(Color(0.95, 0.94, 0.9, 0.95), 6, Color.TRANSPARENT, 0, 2))
	prompt_key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kl := _label("E", 18, Color(0.08, 0.08, 0.08), f_title)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kl.custom_minimum_size = Vector2(16, 0)
	prompt_key.add_child(kl)
	prompt_box.add_child(prompt_key)
	prompt_lbl = _label("", 19, C_TEXT, f_bold, true)
	prompt_box.add_child(prompt_lbl)
	hold_bar = ProgressBar.new()
	hold_bar.show_percentage = false
	hold_bar.set_anchors_preset(Control.PRESET_CENTER)
	hold_bar.position = Vector2(-110, 96)
	hold_bar.size = Vector2(220, 8)
	hold_bar.add_theme_stylebox_override("background", _sb(Color(0, 0, 0, 0.45), 3, Color.TRANSPARENT, 0, 0))
	hold_bar.add_theme_stylebox_override("fill", _sb(C_GOOD, 3, Color.TRANSPARENT, 0, 0))
	hold_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hold_bar.visible = false
	hud_root.add_child(hold_bar)
	down_lbl = _label("", 40, Color(0.95, 0.32, 0.27), f_title, true)
	down_lbl.set_anchors_preset(Control.PRESET_CENTER)
	down_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down_lbl.position = Vector2(-400, -190)
	down_lbl.size = Vector2(800, 50)
	down_lbl.visible = false
	hud_root.add_child(down_lbl)
	down_sub = _label("", 17, C_TEXT, f_bold, true)
	down_sub.set_anchors_preset(Control.PRESET_CENTER)
	down_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	down_sub.position = Vector2(-400, -138)
	down_sub.size = Vector2(800, 50)
	down_sub.visible = false
	hud_root.add_child(down_sub)

	# компас
	compass = Control.new()
	compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass.position = Vector2(-230, 14)
	compass.size = Vector2(460, 44)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.draw.connect(_draw_compass)
	hud_root.add_child(compass)
	nightwarn_lbl = _label("", 19, C_WARN, f_title, true)
	nightwarn_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	nightwarn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nightwarn_lbl.position = Vector2(-300, 64)
	nightwarn_lbl.size = Vector2(600, 28)
	hud_root.add_child(nightwarn_lbl)

	# правый верх: часы, миникарта, компоненты, сохранение
	var topr := VBoxContainer.new()
	topr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	topr.position = Vector2(-226, 16)
	topr.custom_minimum_size = Vector2(210, 0)
	topr.add_theme_constant_override("separation", 8)
	topr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(topr)
	var clock := PanelContainer.new()
	clock.theme_type_variation = "Chip"
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topr.add_child(clock)
	phase_box = HBoxContainer.new()
	phase_box.add_theme_constant_override("separation", 8)
	clock.add_child(phase_box)
	clock_lbl = _label("День 1 · 08:00", 18, C_TEXT, f_title)
	clock_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clock_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	phase_box.add_child(clock_lbl)
	minimap = Control.new()
	minimap.custom_minimum_size = Vector2(210, 210)
	minimap.clip_contents = true
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.draw.connect(_draw_minimap)
	topr.add_child(minimap)
	var chips := HBoxContainer.new()
	chips.alignment = BoxContainer.ALIGNMENT_END
	chips.add_theme_constant_override("separation", 8)
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	topr.add_child(chips)
	save_box = HBoxContainer.new()
	save_box.add_theme_constant_override("separation", 4)
	save_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	save_box.visible = false
	chips.add_child(save_box)
	save_box.add_child(Icons.rect("ui_save", 22))
	save_box.add_child(_label("Сохранено", 14, C_DIM, f_bold, true))
	# счётчик ржавых компонентов на главном экране убран: их видно в инвентаре и у торговца
	# сетевая игра: кто в игре
	net_lbl = _label("", 14, C_DIM, f_bold, true)
	net_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	net_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	net_lbl.custom_minimum_size = Vector2(210, 0)
	net_lbl.visible = false
	topr.add_child(net_lbl)
	# задания и стражник (0.16)
	quest_lbl = _label("", 14, C_TEXT, f_bold, true)
	quest_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quest_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quest_lbl.custom_minimum_size = Vector2(210, 0)
	quest_lbl.visible = false
	topr.add_child(quest_lbl)

	# левый низ: сообщения над показателями
	msg_box = VBoxContainer.new()
	msg_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	msg_box.position = Vector2(20, -452)
	msg_box.size = Vector2(560, 250)
	msg_box.alignment = BoxContainer.ALIGNMENT_END
	msg_box.add_theme_constant_override("separation", 4)
	msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(msg_box)

	var vit := VBoxContainer.new()
	vit.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	vit.position = Vector2(20, -150)
	vit.size = Vector2(250, 130)
	vit.alignment = BoxContainer.ALIGNMENT_END
	vit.add_theme_constant_override("separation", 7)
	vit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(vit)
	for def in VITALS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vit.add_child(row)
		var ic := Icons.rect(def[3], 26, def[2])
		row.add_child(ic)
		var pb := ProgressBar.new()
		pb.max_value = 100
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(160, 8)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bgs := _sb(Color(0, 0, 0, 0.45), 4, Color(1, 1, 1, 0.06), 1, 0)
		bgs.content_margin_left = 0
		bgs.content_margin_right = 0
		pb.add_theme_stylebox_override("background", bgs)
		var fs := _sb(def[2], 4, Color.TRANSPARENT, 0, 0)
		fs.content_margin_left = 0
		fs.content_margin_right = 0
		pb.add_theme_stylebox_override("fill", fs)
		pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pb)
		var val := _label("100", 15, C_TEXT, f_bold, true)
		val.custom_minimum_size = Vector2(34, 0)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(val)
		bars[def[0]] = {"row": row, "bar": pb, "val": val, "icon": ic, "color": def[2]}
	# уголок эффектов: над полосками, слева
	effects_box = HBoxContainer.new()
	effects_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	effects_box.position = Vector2(20, -186)
	effects_box.size = Vector2(760, 28)
	effects_box.add_theme_constant_override("separation", 6)
	effects_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(effects_box)
	for e in [["temp", Color(0.55, 0.8, 1.0)], ["poison", Color(0.6, 0.85, 0.3)], ["nausea", Color(0.75, 0.9, 0.35)], ["wet", Color(0.45, 0.7, 1.0)], ["weather", Color(0.8, 0.85, 0.95)], ["boat", Color(0.95, 0.8, 0.45)]]:
		var pc := PanelContainer.new()
		var sb := _sb(Color(0, 0, 0, 0.55), 6, (e[1] as Color) * Color(1, 1, 1, 0.7), 1, 0)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		pc.add_theme_stylebox_override("panel", sb)
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.visible = false
		var lb := _label("", 14, e[1], f_bold, true)
		pc.add_child(lb)
		effects_box.add_child(pc)
		_eff_badges[e[0]] = {"panel": pc, "label": lb, "sb": sb}

	# низ по центру: хотбар
	wname_lbl = _label("", 18, C_TEXT, f_title, true)
	wname_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	wname_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wname_lbl.position = Vector2(-200, -126)
	wname_lbl.size = Vector2(400, 26)
	hud_root.add_child(wname_lbl)
	# подсказка строительства (план, киянка, дверь, замок)
	build_hint = _label("", 15, C_TEXT, f_bold, true)
	build_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	build_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	build_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	build_hint.position = Vector2(-340, -222)
	build_hint.size = Vector2(680, 84)
	hud_root.add_child(build_hint)
	hotbar = HBoxContainer.new()
	hotbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar.position = Vector2(-237, -92)
	hotbar.size = Vector2(474, 72)
	hotbar.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar.add_theme_constant_override("separation", 8)
	hotbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(hotbar)
	for i in 6:
		var pc := PanelContainer.new()
		pc.custom_minimum_size = Vector2(72, 72)
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hotbar.add_child(pc)
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(holder)
		var num := _label(str(i + 1), 12, C_DIM, f_bold)
		pc.add_child(num)
		var am := _label("", 13, C_ACC, f_bold, true)
		am.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		am.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		pc.add_child(am)
		var cnt := _label("", 13, C_TEXT, f_bold, true)
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cnt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		pc.add_child(cnt)
		# полоска прочности внизу ячейки
		var durh := Control.new()
		durh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(durh)
		var dbg := ColorRect.new()
		dbg.color = Color(0, 0, 0, 0.55)
		dbg.position = Vector2(5, 62)
		dbg.size = Vector2(62, 5)
		dbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		durh.add_child(dbg)
		var dbar := ColorRect.new()
		dbar.position = Vector2(6, 63)
		dbar.size = Vector2(60, 3)
		dbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		durh.add_child(dbar)
		durh.visible = false
		hot_slots.append({"panel": pc, "holder": holder, "num": num, "ammo": am, "count": cnt, "shown": "-", "dur": durh, "dbar": dbar})

	# правый низ: лента подобранного и очередь крафта
	pickup_box = VBoxContainer.new()
	pickup_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	pickup_box.position = Vector2(-330, -420)
	pickup_box.size = Vector2(306, 220)
	pickup_box.alignment = BoxContainer.ALIGNMENT_END
	pickup_box.add_theme_constant_override("separation", 4)
	pickup_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(pickup_box)
	hud_queue = HBoxContainer.new()
	hud_queue.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hud_queue.position = Vector2(-430, -192)
	hud_queue.size = Vector2(406, 60)
	hud_queue.alignment = BoxContainer.ALIGNMENT_END
	hud_queue.add_theme_constant_override("separation", 6)
	hud_queue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(hud_queue)

	# правый низ: патроны
	ammo_box = VBoxContainer.new()
	ammo_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_box.position = Vector2(-250, -122)
	ammo_box.size = Vector2(226, 100)
	ammo_box.alignment = BoxContainer.ALIGNMENT_END
	ammo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(ammo_box)
	var arow := HBoxContainer.new()
	arow.alignment = BoxContainer.ALIGNMENT_END
	arow.add_theme_constant_override("separation", 6)
	arow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_box.add_child(arow)
	ammo_icon_holder = HBoxContainer.new()
	ammo_icon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arow.add_child(ammo_icon_holder)
	ammo_mag = _label("0", 44, C_TEXT, f_title, true)
	arow.add_child(ammo_mag)
	ammo_res = _label("/ 0", 20, C_DIM, f_title, true)
	ammo_res.size_flags_vertical = Control.SIZE_SHRINK_END
	arow.add_child(ammo_res)
	reload_bar = ProgressBar.new()
	reload_bar.show_percentage = false
	reload_bar.custom_minimum_size = Vector2(140, 4)
	reload_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	reload_bar.add_theme_stylebox_override("background", _sb(Color(1, 1, 1, 0.1), 2, Color.TRANSPARENT, 0, 0))
	reload_bar.add_theme_stylebox_override("fill", _sb(C_ACC, 2, Color.TRANSPARENT, 0, 0))
	reload_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_box.add_child(reload_bar)
	_build_target_box()

func _build_target_box() -> void:
	target_box = PanelContainer.new()
	target_box.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.06, 0.07, 0.62), 8, Color(1, 1, 1, 0.08), 1, 8))
	target_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	target_box.position = Vector2(-160, 66)
	target_box.custom_minimum_size = Vector2(320, 0)
	target_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_box.visible = false
	hud_root.add_child(target_box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_box.add_child(vb)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hb)
	target_name = _label("", 15, C_TEXT, f_bold, true)
	target_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	target_name.custom_minimum_size = Vector2(120, 0)
	hb.add_child(target_name)
	target_val = _label("", 14, C_DIM, f_bold, true)
	hb.add_child(target_val)
	target_bar = ProgressBar.new()
	target_bar.show_percentage = false
	target_bar.custom_minimum_size = Vector2(0, 7)
	target_bar.max_value = 1.0
	target_bar.step = 0.0
	target_bar.add_theme_stylebox_override("background", _sb(Color(1, 1, 1, 0.12), 3, Color.TRANSPARENT, 0, 0))
	target_fill = _sb(Color(0.45, 0.8, 0.35), 3, Color.TRANSPARENT, 0, 0)
	target_bar.add_theme_stylebox_override("fill", target_fill)
	target_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(target_bar)

## Показать здоровье цели: name — пусто, чтобы скрыть; mx <= 0 — без полоски (только имя)
func set_target(nm: String, hp: float = 0.0, mx: float = 0.0, unit: String = "") -> void:
	if target_box == null:
		return
	var key := "%s|%d|%d|%s" % [nm, int(ceil(hp)), int(mx), unit]
	if key == _target_key:
		return
	_target_key = key
	target_box.visible = nm != ""
	if nm == "":
		return
	target_name.text = nm
	var has_bar := mx > 0.0
	target_bar.visible = has_bar
	target_val.visible = has_bar
	if has_bar:
		var k := clampf(hp / mx, 0.0, 1.0)
		target_bar.value = k
		target_val.text = "%d / %d%s" % [int(ceil(hp)), int(mx), (" " + unit) if unit != "" else ""]
		target_fill.bg_color = Color(0.86, 0.25, 0.2) if k < 0.3 else (Color(0.93, 0.72, 0.25) if k < 0.6 else Color(0.45, 0.8, 0.35))

func _draw_crosshair() -> void:
	var p = game.player
	var spread := 0.0
	if p != null:
		spread = clampf(float(p.speed_now) / 7.0, 0.0, 1.0) * 6.0
	var c := Color(1, 1, 1, 0.9)
	var sh := Color(0, 0, 0, 0.45)
	# в прицеле перекрестия нет: целятся мушкой, коллиматором или оптикой
	var aiming: bool = p != null and float(p.ads_k) > 0.5
	if aiming:
		c.a = 0.0
		sh.a = 0.0
	crosshair.draw_circle(Vector2.ZERO, 2.6, sh)
	crosshair.draw_circle(Vector2.ZERO, 1.6, c)
	var g := 7.0 + spread
	var l := 6.0
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		crosshair.draw_line(d * g, d * (g + l), sh, 3.5)
		crosshair.draw_line(d * g, d * (g + l), c, 1.6)
	if hit_t > 0.0:
		var hc := Color(1, 0.25, 0.2, hit_t * 4.0) if hit_head else Color(1, 1, 1, hit_t * 4.0)
		for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			crosshair.draw_line(s * 8.0, s * 15.0, hc, 2.5)

func _w2map(p: Vector3) -> Vector2:
	return Vector2((p.x + Terrain.WORLD_SIZE / 2.0) / Terrain.WORLD_SIZE * 512.0, (p.z + Terrain.WORLD_SIZE / 2.0) / Terrain.WORLD_SIZE * 512.0)

func _draw_minimap() -> void:
	var sz := minimap.size
	minimap.draw_style_box(_sb(Color(0.03, 0.12, 0.18, 0.9), 12, Color.TRANSPARENT, 0, 0), Rect2(Vector2.ZERO, sz))
	if map_tex == null or game.player == null:
		return
	var pp: Vector3 = game.player.position
	var mp := _w2map(pp)
	var span := 110.0 * 1100.0 / Terrain.WORLD_SIZE   # миникарта показывает ~240 м вокруг игрока
	var src := Rect2(mp - Vector2(span, span) / 2.0, Vector2(span, span))
	var inner := Rect2(Vector2(3, 3), sz - Vector2(6, 6))
	minimap.draw_texture_rect_region(map_tex, inner, src, Color(1, 1, 1, 0.95))
	var k := inner.size.x / span
	for m in game.world.monuments + game.world.islets + game.world.sunken + game.world.caves:
		var q := inner.position + (_w2map(Vector3(m.get("ex", m["x"]), 0, m.get("ez", m["z"]))) - src.position) * k
		if q.x < -10 or q.y < -10 or q.x > sz.x + 10 or q.y > sz.y + 10:
			continue
		var ic: Array = MON_ICONS.get(m["type"], ["•", Color.WHITE])
		minimap.draw_circle(q, 13, Color(0, 0, 0, 0.4))
		if not Icons.draw_at(minimap, "map_" + String(m["type"]), q, 26.0):
			minimap.draw_string(font, q + Vector2(-7, 6), ic[0], HORIZONTAL_ALIGNMENT_CENTER, 14, 15, ic[1])
	markers_ui.draw_on_minimap(minimap, inner, src, k)
	_draw_arrow(minimap, sz / 2.0, game.player.yaw, 8.0)
	# биом под ногами (и холод в снегах)
	var pb: int = game.player.biome
	if pb >= 0:
		var bt := Terrain.biome_name(pb)
		var bc: Color = Terrain.BIOME_COLORS[pb]
		minimap.draw_string_outline(f_bold, Vector2(0, sz.y - 10), bt, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 13, 4, Color(0, 0, 0, 0.8))
		minimap.draw_string(f_bold, Vector2(0, sz.y - 10), bt, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 13, bc)
	# рамка со скруглением поверх (углы закрываются цветом рамки)
	minimap.draw_style_box(_sb(Color.TRANSPARENT, 12, Color(0.05, 0.055, 0.06, 0.95), 4, 0), Rect2(Vector2(-1, -1), sz + Vector2(2, 2)))
	minimap.draw_style_box(_sb(Color.TRANSPARENT, 12, Color(1, 1, 1, 0.1), 1, 0), Rect2(Vector2(2, 2), sz - Vector2(4, 4)))

func _draw_arrow(c: Control, at: Vector2, yaw: float, s: float) -> void:
	if Icons.draw_at(c, "map_player", at, s * 3.2, -yaw):
		return
	var f := Vector2(-sin(yaw), -cos(yaw))
	var r := Vector2(-f.y, f.x)
	var pts := PackedVector2Array([at + f * s * 1.4, at - f * s * 0.8 + r * s * 0.9, at - f * s * 0.3, at - f * s * 0.8 - r * s * 0.9])
	c.draw_colored_polygon(pts, C_ACC)
	c.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0), 1.5)

func _draw_compass() -> void:
	if game.player == null or game.world == null:
		return
	var w := compass.size.x
	var cy := 14.0
	var heading := fposmod(rad_to_deg(-game.player.yaw), 360.0)
	var names := {0: "С", 45: "СВ", 90: "В", 135: "ЮВ", 180: "Ю", 225: "ЮЗ", 270: "З", 315: "СЗ"}
	var fov := 75.0
	for deg in range(0, 360, 15):
		var d := wrapf(float(deg) - heading, -180.0, 180.0)
		if absf(d) > fov:
			continue
		var x := w / 2.0 + d / fov * (w / 2.0)
		var a := 1.0 - pow(absf(d) / fov, 2.0)
		if names.has(deg):
			var col := C_ACC if deg == 0 else C_TEXT
			var big: bool = deg % 90 == 0
			compass.draw_string_outline(f_title, Vector2(x - 20, cy + 7), names[deg], HORIZONTAL_ALIGNMENT_CENTER, 40, 18 if big else 14, 4, Color(0, 0, 0, 0.5 * a))
			compass.draw_string(f_title, Vector2(x - 20, cy + 7), names[deg], HORIZONTAL_ALIGNMENT_CENTER, 40, 18 if big else 14, Color(col, a))
		else:
			compass.draw_line(Vector2(x, cy - 3), Vector2(x, cy + 4), Color(1, 1, 1, 0.45 * a), 1.5)
	# монументы на компасе (в пределах 300 м)
	var pp: Vector3 = game.player.position
	for m in game.world.monuments + game.world.islets + game.world.sunken + game.world.caves:
		var dx: float = float(m.get("ex", m["x"])) - pp.x
		var dz: float = float(m.get("ez", m["z"])) - pp.z
		var dist := sqrt(dx * dx + dz * dz)
		if dist > 300.0 or dist < 25.0:
			continue
		var hb := fposmod(rad_to_deg(-atan2(-dx, -dz)), 360.0)
		var d := wrapf(hb - heading, -180.0, 180.0)
		if absf(d) > fov:
			continue
		var x := w / 2.0 + d / fov * (w / 2.0)
		var a := 1.0 - pow(absf(d) / fov, 2.0)
		var at := Vector2(x, cy + 22)
		if not Icons.draw_at(compass, "map_" + String(m["type"]), at, 20.0):
			var ic: Array = MON_ICONS.get(m["type"], ["•", Color.WHITE])
			compass.draw_string(font, at + Vector2(-8, 6), ic[0], HORIZONTAL_ALIGNMENT_CENTER, 16, 14, Color(ic[1], a))
		compass.draw_string_outline(f_bold, at + Vector2(-30, 22), "%d м" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 60, 11, 3, Color(0, 0, 0, 0.6 * a))
		compass.draw_string(f_bold, at + Vector2(-30, 22), "%d м" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color(1, 1, 1, 0.75 * a))
	markers_ui.draw_on_compass(compass, heading, fov, cy)
	var mid := Vector2(w / 2.0, cy - 9)
	compass.draw_colored_polygon(PackedVector2Array([mid + Vector2(-5, -4), mid + Vector2(5, -4), mid + Vector2(0, 3)]), C_ACC)

func message(text: String, kind: String = "info") -> void:
	var col := C_TEXT
	var stripe := Color(1, 1, 1, 0.35)
	match kind:
		"good":
			col = Color(0.85, 0.97, 0.8)
			stripe = C_GOOD
		"warn":
			col = Color(1.0, 0.86, 0.82)
			stripe = C_WARN
	var pc := PanelContainer.new()
	var sb := _sb(Color(0.04, 0.045, 0.05, 0.66), 6, Color.TRANSPARENT, 0, 5)
	sb.border_color = stripe
	sb.border_width_left = 3
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("normal_font", f_body)
	l.add_theme_font_size_override("normal_font_size", 16)
	l.add_theme_color_override("default_color", col)
	l.text = Icons.rich(text, 20)
	# ширина по тексту (до 540 px), длинные строки переносятся
	var w := f_body.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 30.0
	if w > 540.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(540, 0)
	else:
		l.custom_minimum_size = Vector2(w, 0)
	pc.add_child(l)
	pc.set_meta("t", 6.0)
	msg_box.add_child(pc)
	while msg_box.get_child_count() > 5:
		var c := msg_box.get_child(0)
		msg_box.remove_child(c)
		c.queue_free()

## Сообщение, которое не повторяется чаще раза в 4 секунды (бьёте товарища, Tab в чате без команды…)
# подсказка один раз за сессию (а не раз в 4 с, как hint_once)
func hint_first(key: String, text: String, kind: String = "info") -> void:
	if _hint_at.has("first:" + key):
		return
	_hint_at["first:" + key] = Time.get_ticks_msec()
	message(text, kind)

func hint_once(key: String, text: String, kind: String = "info") -> void:
	var now := Time.get_ticks_msec()
	if now - int(_hint_at.get(key, -100000)) < 4000:
		return
	_hint_at[key] = now
	message(text, kind)

func hurt(amount: float, _dir: Vector3) -> void:
	hurt_v = minf(1.0, hurt_v + amount / 35.0 + 0.2)

func hit_marker(head: bool) -> void:
	hit_t = 0.25
	hit_head = head

func flash_near_miss() -> void:
	nearmiss_t = 0.15

func set_prompt(t: String) -> void:
	if t == _last_prompt:
		return
	_last_prompt = t
	var has_key := t.begins_with("[E]")
	prompt_key.visible = has_key
	var txt := t.substr(4) if has_key else t
	prompt_lbl.text = txt
	prompt_lbl.add_theme_color_override("font_color", C_TEXT if has_key else C_DIM)
	prompt_box.visible = t != ""

func update_hotbar() -> void:
	if hotbar == null or game.player == null:
		return
	var p = game.player
	for i in hot_slots.size():
		var hs: Dictionary = hot_slots[i]
		var st = p.belt[i]
		var id: String = String(st["id"]) if st != null else ""
		var active: bool = i == p.sel
		var pc: PanelContainer = hs["panel"]
		var key := "%s|%s" % [id, active]
		if hs["shown"] != key:
			hs["shown"] = key
			pc.add_theme_stylebox_override("panel", _sb(Color(0.13, 0.12, 0.1, 0.9) if active else Color(0.05, 0.055, 0.06, 0.62 if id != "" else 0.35), 10, C_ACC if active else C_FAINT, 2 if active else 1, 4))
			var holder: Control = hs["holder"]
			for c in holder.get_children():
				c.queue_free()
			if id != "":
				var ic := Icons.rect(id, 52)
				ic.position = Vector2(2, 6)
				ic.size = Vector2(52, 52)
				ic.modulate = Color.WHITE if active else Color(0.85, 0.85, 0.85, 0.9)
				holder.add_child(ic)
			(hs["num"] as Label).add_theme_color_override("font_color", C_ACC if active else (C_DIM if id != "" else Color(1, 1, 1, 0.18)))
		(hs["count"] as Label).text = ("×%d" % int(st["n"])) if st != null and int(st["n"]) > 1 else ""
		(hs["ammo"] as Label).text = str(int(st["mag"])) if st != null and st.has("mag") else ""
		var fr := Items.dur_frac(st)
		(hs["dur"] as Control).visible = fr >= 0.0
		if fr >= 0.0:
			var db: ColorRect = hs["dbar"]
			db.size.x = maxf(1.0, 60.0 * fr)
			db.color = dur_color(fr)
	var label_id: String = p.held_id if p.held_id != "" else "fists"
	if label_id != _last_weapon:
		_last_weapon = label_id
		wname_lbl.text = Items.item_name(label_id) if label_id != "fists" else "Пустые руки"
		wname_t = 2.0

## Цвет полоски прочности: зелёный → жёлтый → красный
static func dur_color(fr: float) -> Color:
	if fr > 0.5:
		return Color(0.45, 0.85, 0.4)
	if fr > 0.2:
		return Color(0.95, 0.78, 0.25)
	return Color(0.95, 0.3, 0.22)

## Лента «+12 Дерево» справа внизу; одинаковые предметы складываются
func pickup(id: String, n: int) -> void:
	if pickup_box == null or n <= 0:
		return
	for c in pickup_box.get_children():
		if c.get_meta("id", "") == id and float(c.get_meta("t", 0.0)) > 0.5:
			var tot: int = int(c.get_meta("n")) + n
			c.set_meta("n", tot)
			c.set_meta("t", 3.5)
			(c.get_node("Row/Txt") as Label).text = "+%d  %s" % [tot, Items.item_name(id)]
			pickup_box.move_child(c, pickup_box.get_child_count() - 1)
			return
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Chip"
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_END
	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 8)
	pc.add_child(row)
	row.add_child(Icons.rect(id, 26))
	var l := _label("+%d  %s" % [n, Items.item_name(id)], 15, C_TEXT, f_bold)
	l.name = "Txt"
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	pc.set_meta("id", id)
	pc.set_meta("n", n)
	pc.set_meta("t", 3.5)
	pickup_box.add_child(pc)
	while pickup_box.get_child_count() > 6:
		var c0 := pickup_box.get_child(0)
		pickup_box.remove_child(c0)
		c0.queue_free()

func _update_hud_queue() -> void:
	var q: Array = game.player.queue
	var sig := ""
	for e in q:
		sig += "%s:%d;" % [e["rid"], int(e["left"])]
	if sig != _hud_queue_sig:
		_hud_queue_sig = sig
		for c in hud_queue.get_children():
			hud_queue.remove_child(c)
			c.queue_free()
		_hud_queue_lbl = null
		_hud_queue_bar = null
		for i in mini(q.size(), 5):
			var e: Dictionary = q[i]
			var pc := PanelContainer.new()
			pc.theme_type_variation = "Chip"
			pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 2)
			pc.add_child(vb)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			vb.add_child(row)
			row.add_child(Icons.rect(Crafting.out_id(String(e["rid"])), 30))
			var l := _label("×%d" % int(e["left"]), 13, C_TEXT, f_bold)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(l)
			if i == 0:
				_hud_queue_lbl = l
				_hud_queue_bar = ProgressBar.new()
				_hud_queue_bar.show_percentage = false
				_hud_queue_bar.custom_minimum_size = Vector2(0, 3)
				_hud_queue_bar.add_theme_stylebox_override("background", _sb(Color(1, 1, 1, 0.1), 2, Color.TRANSPARENT, 0, 0))
				_hud_queue_bar.add_theme_stylebox_override("fill", _sb(C_ACC, 2, Color.TRANSPARENT, 0, 0))
				_hud_queue_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
				vb.add_child(_hud_queue_bar)
			hud_queue.add_child(pc)
	if _hud_queue_bar != null and not q.is_empty():
		var tot := float(Crafting.RECIPES[q[0]["rid"]]["time"])
		_hud_queue_bar.value = 100.0 * (1.0 - float(q[0]["t"]) / tot)
		_hud_queue_lbl.text = "×%d · %dс" % [int(q[0]["left"]), int(ceil(float(q[0]["t"])))]

## Есть ли у игрока часы (обычные или золотые) — только тогда видно точное время
static func has_watch(p) -> bool:
	return p != null and (p.count("wristwatch") > 0 or p.count("watch") > 0)

## Подпись часов: с часами — точное время, без них — только день и время суток на глаз
static func clock_text(p, day: int, hr: float) -> String:
	if has_watch(p):
		return "День %d · %02d:%02d" % [day, int(hr), int(fmod(hr, 1.0) * 60.0)]
	var part := "ночь"
	if hr >= 5.0 and hr < 11.0:
		part = "утро"
	elif hr >= 11.0 and hr < 17.0:
		part = "день"
	elif hr >= 17.0 and hr < 21.0:
		part = "вечер"
	return "День %d · %s" % [day, part]

## Плашки эффектов: температура (от 5 °C и ниже или от 30 °C и выше), отравление n/3, тошнота
func _update_effects(p) -> void:
	if effects_box == null:
		return
	var alive: bool = p.alive
	var t: float = float(p.temp)
	var tb: Dictionary = _eff_badges["temp"]
	var hot := t >= Player.TEMP_HOT_BADGE
	var cold := t <= Player.TEMP_COLD_BADGE
	(tb["panel"] as Control).visible = alive and (hot or cold)
	if hot or cold:
		var danger := t < Player.TEMP_FREEZE or t > Player.TEMP_HEAT
		var c := Color(1.0, 0.55, 0.25) if hot else Color(0.55, 0.8, 1.0)
		var lb: Label = tb["label"]
		lb.text = "%s %d °C" % ["Жара" if hot else ("Мороз" if t < Player.TEMP_FREEZE else "Холод"), roundi(t)]
		lb.add_theme_color_override("font_color", c)
		(tb["sb"] as StyleBoxFlat).border_color = c * Color(1, 1, 1, 0.7)
		# опасная температура (идёт урон) — плашка мигает
		(tb["panel"] as Control).modulate.a = (0.6 + 0.4 * absf(sin(pulse * 4.0))) if danger else 1.0
	var pz: Dictionary = _eff_badges["poison"]
	(pz["panel"] as Control).visible = alive and int(p.poison) > 0 and float(p.nausea_t) <= 0.0
	if (pz["panel"] as Control).visible:
		(pz["label"] as Label).text = "Отравление %d/%d · %d с" % [int(p.poison), Player.POISON_MAX, ceili(float(p.poison_t))]
	var nz: Dictionary = _eff_badges["nausea"]
	(nz["panel"] as Control).visible = alive and float(p.nausea_t) > 0.0
	if (nz["panel"] as Control).visible:
		(nz["label"] as Label).text = "Тошнота · %d с" % ceili(float(p.nausea_t))
		(nz["panel"] as Control).modulate.a = 0.7 + 0.3 * absf(sin(pulse * 2.0))
	# 0.20: промок, погода вокруг, лодка (топливо и прочность)
	var wz: Dictionary = _eff_badges["wet"]
	var wt: float = float(p.wet)
	(wz["panel"] as Control).visible = alive and wt > 0.15
	if (wz["panel"] as Control).visible:
		(wz["label"] as Label).text = "Промок до нитки" if wt > 0.8 else ("Промок %d%%" % roundi(wt * 100.0))
	var wthz: Dictionary = _eff_badges["weather"]
	var wth = game.get("weather") if game != null else null
	var wshow: bool = alive and wth != null and String(wth.kind) != "clear" and float(wth.k) > 0.3
	(wthz["panel"] as Control).visible = wshow
	if wshow:
		(wthz["label"] as Label).text = String(wth.local_name)
	var bz: Dictionary = _eff_badges["boat"]
	var btxt: String = String(p.boat_status()) if alive else ""
	(bz["panel"] as Control).visible = btxt != ""
	if btxt != "":
		(bz["label"] as Label).text = btxt

## Текст плашки эффекта (для тестов): "" — не показана
func effect_text(id: String) -> String:
	var b: Dictionary = _eff_badges.get(id, {})
	if b.is_empty() or not (b["panel"] as Control).visible:
		return ""
	return (b["label"] as Label).text

func update_hud(dt: float) -> void:
	var p = game.player
	pulse += dt
	if gesture_ui.open:
		if panel != "" or p == null or not p.alive or p.downed:
			gesture_ui.close()
		else:
			gesture_ui.tick(dt)
	if phrase_ui.open:
		if panel != "" or p == null or not p.alive:
			phrase_ui.close()
		else:
			phrase_ui.tick(dt)
	if chat_ui.open and panel != "":
		chat_ui.close()
	chat_ui.tick(dt)
	if panel == "farm":
		farm_ui.tick(dt)
	if panel == "death":
		_death_spawn_t -= dt
		if _death_spawn_t <= 0.0:
			_death_spawn_t = 0.25
			_tick_death_spawns()
	var vals := {"hp": float(p.hp), "food": float(p.food), "water": float(p.water), "stamina": float(p.stamina), "air": float(p.air)}
	for k in bars:
		var b: Dictionary = bars[k]
		var v: float = vals[k]
		(b["bar"] as ProgressBar).value = v
		(b["val"] as Label).text = str(int(ceil(v)))
		var low: float = 30.0 if k == "hp" else 20.0
		var row: Control = b["row"]
		if k == "air" and v < 25.0 and bool(p.head_under):
			row.modulate = Color(1, 1, 1, 0.55 + 0.45 * absf(sin(pulse * 7.0)))
		elif k == "stamina" or k == "air":
			row.modulate.a = move_toward(row.modulate.a, 1.0 if v < 98.0 or (k == "air" and bool(p.head_under)) else 0.0, dt * 3.0)
		elif v < low:
			row.modulate = Color(1, 1, 1, 0.55 + 0.45 * absf(sin(pulse * 5.0)))
		else:
			row.modulate = Color.WHITE
	_update_effects(p)
	var hr: float = game.hour
	clock_lbl.text = clock_text(p, game.day, hr)
	_net_lbl_t -= dt
	if _net_lbl_t <= 0.0:
		_net_lbl_t = 1.0
		var net: Net = game.net
		net_lbl.visible = net.mode != ""
		if net.mode != "":
			var names := PackedStringArray()
			for id in net.players:
				names.append(String(net.players[id]["name"]))
			net_lbl.text = "%s · %d/%d\n%s" % ["Сервер" if net.mode == "host" else "Сеть", names.size(), Net.MAX_PLAYERS, ", ".join(names)]
	_quest_lbl_t -= dt
	if _quest_lbl_t <= 0.0:
		_quest_lbl_t = 0.5
		var qt := ""
		if game.story != null:
			qt = game.story.tracker_text()
		if game.quests != null:
			var qq: String = game.quests.tracker_text()
			if qq != "":
				qt += ("\n" if qt != "" else "") + qq
		var mc = game.my_companion()
		if mc != null:
			qt += ("\n" if qt != "" else "") + "%s · %d/%d · %s" % [mc.title, ceili(mc.hp), int(mc.max_hp), "стоит" if mc.mode == "stay" else "рядом"]
		quest_lbl.text = qt
		quest_lbl.visible = qt != ""
	var night: bool = game.is_night()
	var pid := "ui_night" if night else "ui_day"
	if phase_icon == null or phase_icon.get_meta("id", "") != pid:
		if phase_icon != null:
			phase_icon.queue_free()
		phase_icon = Icons.rect(pid, 26, C_ACC)
		phase_icon.set_meta("id", pid)
		phase_box.add_child(phase_icon)
	if not night and hr > 18.5 and hr < 20.3:
		nightwarn_lbl.text = "Скоро ночь — найдите укрытие"
	elif night and (hr < 5.6 and hr > 4.6):
		nightwarn_lbl.text = "Скоро рассвет"
	else:
		nightwarn_lbl.text = ""
	nightwarn_lbl.modulate.a = 0.6 + 0.4 * absf(sin(pulse * 2.0))
	var def: Dictionary = Items.WEAPONS[p.weapon]
	if def["melee"]:
		ammo_box.visible = false
	else:
		ammo_box.visible = true
		ammo_mag.text = str(p.active_mag())
		ammo_res.text = "/ %d" % p.count(def["ammo"])
		ammo_mag.add_theme_color_override("font_color", C_WARN if p.active_mag() == 0 else C_TEXT)
		if ammo_icon_holder.get_meta("id", "") != def["ammo"]:
			ammo_icon_holder.set_meta("id", def["ammo"])
			for c in ammo_icon_holder.get_children():
				c.queue_free()
			ammo_icon_holder.add_child(Icons.rect(def["ammo"], 40))
		if p.reloading > 0.0:
			reload_bar.visible = true
			reload_bar.value = 100.0 * (1.0 - float(p.reloading) / float(def["reload"]))
		else:
			reload_bar.visible = false
	_update_hud_queue()
	for c in pickup_box.get_children():
		var pt: float = float(c.get_meta("t")) - dt
		c.set_meta("t", pt)
		c.modulate.a = clampf(pt * 2.0, 0.0, 1.0)
		if pt <= 0.0:
			pickup_box.remove_child(c)
			c.queue_free()
	if panel == "craft":
		inv_ui.tick_ui()
	var st: float = game.save_msg_t
	save_box.visible = st > 0.0
	save_box.modulate.a = clampf(st, 0.0, 1.0)
	wname_t = maxf(0.0, wname_t - dt)
	wname_lbl.modulate.a = clampf(wname_t, 0.0, 1.0)
	for c in msg_box.get_children():
		var t: float = c.get_meta("t") - dt
		c.set_meta("t", t)
		c.modulate.a = clampf(t, 0.0, 1.0)
		if t <= 0.0:
			msg_box.remove_child(c)
			c.queue_free()
	hit_t = maxf(0.0, hit_t - dt)
	hurt_v = maxf(0.0, hurt_v - dt * 0.8)
	var low_hp := clampf((35.0 - float(p.hp)) / 35.0, 0.0, 1.0) * (0.45 + 0.15 * sin(pulse * 4.0))
	var dn: bool = p.alive and p.downed
	down_lbl.visible = dn
	down_sub.visible = dn
	if dn:
		var left: float = maxf(0.0, float(p.bleed_t))
		low_hp = 0.75 + 0.2 * sin(pulse * (3.0 + 6.0 * (1.0 - left / maxf(1.0, float(p.bleed_max)))))
		down_lbl.text = "ВЫ ТЯЖЕЛО РАНЕНЫ · %d с" % ceili(left)
		var tips := PackedStringArray()
		if game.has_rescuer():
			tips.append("ждите, пока товарищ поднимет вас")
		tips.append("убейте врага — второе дыхание")
		if p.count("medkit") > 0:
			tips.append("[E] удерживать — аптечка")
		else:
			tips.append("[E] удерживать — сдаться")
		var tt := " · ".join(tips)
		down_sub.text = tt.substr(0, 1).to_upper() + tt.substr(1)
		down_lbl.modulate.a = 0.75 + 0.25 * absf(sin(pulse * 2.5))
	var hpg: float = game.hold_progress() if game.running else -1.0
	hold_bar.visible = hpg >= 0.0 and panel == ""
	if hold_bar.visible:
		hold_bar.value = clampf(hpg, 0.0, 1.0) * 100.0
	var vmat := vignette.material as ShaderMaterial
	vmat.set_shader_parameter("amount", maxf(hurt_v, low_hp))
	vmat.set_shader_parameter("base", 0.35)
	if under_fx.visible:
		var um2 := under_fx.material as ShaderMaterial
		um2.set_shader_parameter("mask", 1.0 if p.has_worn("diving_mask") else 0.0)
		um2.set_shader_parameter("t", Time.get_ticks_msec() / 1000.0)
		um2.set_shader_parameter("res", under_fx.size)
	nearmiss_t = maxf(0.0, nearmiss_t - dt)
	nearmiss.color = Color(1, 1, 1, nearmiss_t * 0.6)
	scope.visible = bool(p.scoped) and p.alive
	if scope.visible:
		(scope.material as ShaderMaterial).set_shader_parameter("res", scope.size)
	crosshair.queue_redraw()
	minimap.queue_redraw()
	compass.queue_redraw()
	markers_ui.overlay.queue_redraw()
	var bh := Building.hint(p) if panel == "" else ""
	build_hint.text = bh
	build_hint.visible = bh != ""
	if panel == "map" and markers_ui.editing:
		bigmap.queue_redraw()

# ================= Панели =================
func open_panel(name: String) -> void:
	if name == "menu" or name == "death":
		refresh_save_info()
	if name == "pause":
		refresh_pause()
	if name == "death":
		refresh_death()
	if name == "menu" and menu_cards.has("net") and (menu_cards["net"] as Control).visible:
		game.net.start_listen()
	for k in panels:
		panels[k].visible = (k == name)
	panel = name
	if game.running:
		hud_root.visible = name != "inventory" and name != "craft" and name != "char"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_prompt("")
	crosshair.visible = false
	if name != "menu" and is_instance_valid(game.player):
		update_hud(0.0)

## 0.36: редактор персонажа: "new" — перед новой игрой, "menu" — из меню, "mirror" — у зеркала
func open_char(m: String) -> void:
	var lk: Dictionary = game.my_look() if m == "mirror" else game.profile_look()
	if panel == "menu":
		game.net.stop_listen()
	open_panel("char")
	char_ui.begin(m, lk)

func close_panel(force: bool = false) -> void:
	if panel == "death" and not force:
		return
	if panel == "menu":
		game.net.stop_listen()
	if inv_ui != null and not inv_ui.cont.is_empty():
		game.net.set_busy(inv_ui.cont, false)
	for k in panels:
		panels[k].visible = false
	panel = ""
	crosshair.visible = true
	if game.running:
		hud_root.visible = true
	if inv_ui != null:
		inv_ui.cont = {}
	if game.running and game.player and game.player.alive:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------------- главное меню ----------------
const MENU_CARD_W := 520

func _build_menu() -> void:
	var s := _screen("menu", 0.0)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
float hash(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment(){
	vec2 uv = UV;
	vec3 top = vec3(0.03, 0.07, 0.10);
	vec3 bot = vec3(0.10, 0.06, 0.04);
	vec3 c = mix(top, bot, smoothstep(0.2, 1.0, uv.y));
	// тёплое зарево у горизонта справа
	c += vec3(0.45, 0.2, 0.05) * pow(max(0.0, 1.0 - distance(uv, vec2(0.78, 0.72)) * 1.6), 3.0) * 0.6;
	// звёзды
	vec2 gp = uv * vec2(120.0, 67.5);
	vec2 g = floor(gp);
	vec2 off = vec2(hash(g + 3.1), hash(g + 7.7)) * 0.6 + 0.2;
	float d = length(fract(gp) - off);
	float on = step(0.985, hash(g));
	float tw = 0.55 + 0.45 * sin(TIME * (1.0 + hash(g + 1.3) * 2.0) + hash(g) * 30.0);
	float st = on * smoothstep(0.09, 0.0, d) * tw * smoothstep(0.75, 0.1, uv.y) * (0.35 + 0.65 * hash(g + 9.4));
	c += vec3(0.9, 0.95, 1.0) * st;
	// силуэт острова
	float x = uv.x;
	float h = 0.74 - 0.10 * exp(-pow((x - 0.7) * 4.0, 2.0)) - 0.05 * exp(-pow((x - 0.88) * 7.0, 2.0)) + 0.01 * sin(x * 40.0);
	c = mix(c, vec3(0.015, 0.02, 0.022), smoothstep(h, h + 0.003, uv.y));
	// вода
	float sea = 0.8;
	if (uv.y > sea) { c = mix(vec3(0.02, 0.05, 0.07), vec3(0.01, 0.02, 0.03), (uv.y - sea) * 4.0) + vec3(0.3, 0.15, 0.05) * 0.15 * sin(uv.y * 300.0 + TIME) * (1.0 - abs(uv.x - 0.75) * 3.0); }
	// виньетка
	c *= 1.0 - 0.55 * pow(distance(uv, vec2(0.5)), 2.0);
	COLOR = vec4(c, 1.0);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	bg.material = mat
	s.add_child(bg)

	var left := VBoxContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.position = Vector2(110, 0)
	left.custom_minimum_size = Vector2(520, 0)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 6)
	s.add_child(left)
	var t1 := _label("ВЫЖИВАНИЕ", 70, C_TEXT, f_title, true)
	left.add_child(t1)
	var t2 := _label("НА ОСТРОВЕ", 40, C_ACC, f_title, true)
	left.add_child(t2)
	left.add_child(_label("Каждую ночь из земли встают мертвецы. Продержитесь.", 17, C_DIM))
	left.add_child(_gap(30))
	menu_continue = _button("Продолжить", Callable(game, "continue_game"), 26, "MenuItem")
	menu_continue.alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(menu_continue)
	menu_save_info = _label("", 14, C_DIM)
	menu_save_info.custom_minimum_size = Vector2(0, 0)
	var info_pad := MarginContainer.new()
	info_pad.add_theme_constant_override("margin_left", 21)
	info_pad.add_child(menu_save_info)
	info_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(info_pad)
	menu_save_info.set_meta("pad", info_pad)
	for e in [["load", "Загрузить"], ["new", "Новая игра"], ["char", "Персонаж"], ["net", "Сетевая игра"], ["settings", "Настройки"], ["controls", "Управление"]]:
		var b := _button(e[1], _menu_card.bind(e[0]) if e[0] != "char" else open_char.bind("menu"), 26, "MenuItem")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		left.add_child(b)
	var qb := _button("Выход", Callable(game.get_tree(), "quit"), 26, "MenuItem")
	qb.alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(qb)
	left.add_child(_gap(18))
	loading_lbl = _label("", 20, C_ACC, f_title)
	left.add_child(loading_lbl)

	var ver := _label("v%s" % ProjectSettings.get_setting("application/config/version", ""), 13, Color(1, 1, 1, 0.25))
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.position = Vector2(-80, -34)
	s.add_child(ver)

	# правые карточки: новая игра / настройки / управление
	# колонка у правого края на всю высоту экрана; карточка центрируется в ней по вертикали и не выходит за экран
	var holder := CenterContainer.new()
	holder.anchor_left = 1.0
	holder.anchor_right = 1.0
	holder.anchor_top = 0.0
	holder.anchor_bottom = 1.0
	holder.offset_left = -MENU_CARD_W - 150
	holder.offset_right = -70
	holder.offset_top = 40
	holder.offset_bottom = -40
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(holder)

	var cn := _menu_card_panel(holder, "new", "Новый остров")
	cn.add_child(_label("Сид острова — одинаковый сид даёт одинаковый остров.", 15, C_DIM))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	cn.add_child(row)
	menu_seed = LineEdit.new()
	menu_seed.text = str(randi() % 99999)
	menu_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_seed.add_theme_font_override("font", f_title)
	menu_seed.add_theme_font_size_override("font_size", 22)
	row.add_child(menu_seed)
	var dice := _button("🎲", _random_seed, 20)
	dice.tooltip_text = "Случайный сид"
	dice.custom_minimum_size = Vector2(52, 0)
	if Icons.has("ui_dice"):
		dice.text = ""
		Icons.set_button(dice, "ui_dice", 30)
		dice.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(dice)
	menu_new_note = _label("Новая игра получит своё сохранение — старые останутся в списке «Загрузить».", 14, C_DIM)
	menu_new_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cn.add_child(menu_new_note)
	var start := _button("Начать", Callable(game, "new_game_flow"), 22, "Primary")
	cn.add_child(start)

	var cl := _menu_card_panel(holder, "load", "Сохранения")
	var ld := _label("Сохранений может быть сколько угодно. Автосохранение пишет в сохранение текущей партии.", 14, C_DIM)
	ld.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ld.custom_minimum_size = Vector2(MENU_CARD_W - 40, 0)
	cl.add_child(ld)
	var lsc := ScrollContainer.new()
	lsc.custom_minimum_size = Vector2(MENU_CARD_W - 40, 400)
	lsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cl.add_child(lsc)
	menu_saves_list = VBoxContainer.new()
	menu_saves_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_saves_list.add_theme_constant_override("separation", 6)
	lsc.add_child(menu_saves_list)

	_build_net_card(holder)

	var cs := _menu_card_panel(holder, "settings", "Настройки")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 16)
	cs.add_child(grid)
	grid.add_child(_label("Чувствительность мыши", 16))
	menu_sens = HSlider.new()
	menu_sens.min_value = 0.3
	menu_sens.max_value = 3.0
	menu_sens.step = 0.1
	menu_sens.custom_minimum_size = Vector2(240, 24)
	menu_sens.value_changed.connect(_settings_changed)
	grid.add_child(menu_sens)
	grid.add_child(_label("Громкость", 16))
	menu_vol = HSlider.new()
	menu_vol.min_value = 0.0
	menu_vol.max_value = 1.0
	menu_vol.step = 0.05
	menu_vol.custom_minimum_size = Vector2(240, 24)
	menu_vol.value_changed.connect(_settings_changed)
	grid.add_child(menu_vol)
	grid.add_child(_label("Качество графики", 16))
	menu_quality = OptionButton.new()
	menu_quality.add_item("Низкое")
	menu_quality.add_item("Среднее")
	menu_quality.add_item("Высокое")
	menu_quality.item_selected.connect(_quality_changed)
	grid.add_child(menu_quality)

	var cc := _menu_card_panel(holder, "controls", "Управление")
	var kg := GridContainer.new()
	kg.columns = 2
	kg.add_theme_constant_override("h_separation", 18)
	kg.add_theme_constant_override("v_separation", 7)
	cc.add_child(kg)
	for kv in [["W A S D", "ходьба"], ["Shift", "бег"], ["Ctrl / C", "присесть (в воде — нырнуть)"], ["Пробел", "прыжок (в воде — всплыть)"], ["ЛКМ", "удар, добыча, выстрел"], ["ПКМ", "прицелиться (с оружием)"], ["R", "перезарядка / поворот"],
			["E", "действие"], ["F", "фонарик (если есть)"], ["1–6, колесо", "пояс"], ["H / G / V", "лечение / еда / вода"],
			["Tab / I", "инвентарь"], ["Q", "крафт"], ["M", "карта"], ["B (держать)", "эмоции"], ["T (держать)", "быстрые фразы"], ["Enter", "чат"], ["F5 / F9", "сохранить / загрузить"], ["Esc", "пауза"]]:
		kg.add_child(_keycap(kv[0]))
		kg.add_child(_label(kv[1], 16, C_DIM))
	_menu_card("new")

func _keycap(t: String) -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _sb(Color(1, 1, 1, 0.08), 5, Color(1, 1, 1, 0.14), 1, 3))
	pc.size_flags_horizontal = Control.SIZE_SHRINK_END
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(_label(t, 14, C_TEXT, f_bold))
	return pc

func _menu_card_panel(holder: Control, id: String, title: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(MENU_CARD_W, 0)
	pc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	pc.add_child(vb)
	vb.add_child(_label(title, 24, C_TEXT, f_title))
	vb.add_child(_sep())
	menu_cards[id] = pc
	return vb

func _menu_card(id: String) -> void:
	for k in menu_cards:
		(menu_cards[k] as Control).visible = k == id
	if id == "load":
		_del_confirm = ""
		_fill_saves(menu_saves_list, false)
	if id == "net":
		game.net.start_listen()
		_fill_found()
	else:
		game.net.stop_listen()

# ---------------- сетевая игра: карточка меню ----------------
func _build_net_card(holder: Control) -> void:
	var cn := _menu_card_panel(holder, "net", "Сетевая игра")
	cn.add_child(_label("До %d игроков в одной локальной сети (дома, Wi-Fi). Можно стрелять друг в друга и забирать рюкзаки погибших." % Net.MAX_PLAYERS, 14, C_DIM))
	(cn.get_child(cn.get_child_count() - 1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var nr := HBoxContainer.new()
	nr.add_theme_constant_override("separation", 10)
	cn.add_child(nr)
	var nl := _label("Ваше имя", 16)
	nl.custom_minimum_size = Vector2(110, 0)
	nr.add_child(nl)
	menu_name = LineEdit.new()
	menu_name.text = String(game.settings.get("name", ""))
	menu_name.max_length = 20
	menu_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_name.text_changed.connect(_name_changed)
	nr.add_child(menu_name)
	cn.add_child(_sep())
	var hb := _button("Создать сервер — новый остров", _host_click, 19, "Primary")
	cn.add_child(hb)
	var hn := _label("Сид берётся из карточки «Новая игра». Чтобы пустить друзей в уже начатую партию — загрузите её и нажмите «Открыть для сети» в меню паузы.", 13, C_DIM)
	hn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cn.add_child(hn)
	cn.add_child(_sep())
	cn.add_child(_label("Подключиться по адресу", 16, C_TEXT, f_bold))
	var ir := HBoxContainer.new()
	ir.add_theme_constant_override("separation", 8)
	cn.add_child(ir)
	menu_ip = LineEdit.new()
	menu_ip.placeholder_text = "например 192.168.1.5"
	menu_ip.text = String(game.settings.get("last_ip", ""))
	menu_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_ip.text_submitted.connect(_join_submit)
	ir.add_child(menu_ip)
	ir.add_child(_button("Подключиться", _join_click, 17))
	cn.add_child(_label("Игры в локальной сети", 16, C_TEXT, f_bold))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 150)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cn.add_child(sc)
	menu_found = VBoxContainer.new()
	menu_found.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_found.add_theme_constant_override("separation", 6)
	sc.add_child(menu_found)
	menu_net_status = _label("", 15, C_ACC, f_bold)
	menu_net_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cn.add_child(menu_net_status)
	game.net.found_changed.connect(_fill_found)
	game.net.status_changed.connect(_net_status_changed)

func _name_changed(t: String) -> void:
	game.set_player_name(t)

func _host_click() -> void:
	game.set_player_name(menu_name.text)
	game.host_new_game()

func _join_click() -> void:
	game.set_player_name(menu_name.text)
	game.join_game(menu_ip.text)

func _join_submit(_t: String) -> void:
	_join_click()

func _join_found(ip: String, port: int) -> void:
	game.set_player_name(menu_name.text)
	menu_ip.text = ip
	game.net.join(ip, port)

func _net_status_changed() -> void:
	set_net_status(game.net.status)

func set_net_status(t: String) -> void:
	if menu_net_status:
		menu_net_status.text = t

## Открыть карточку «Сетевая игра» с сообщением (отказ, потеря связи)
func show_net_card(msg: String) -> void:
	_menu_card("net")
	set_net_status(msg)

func _fill_found() -> void:
	if menu_found == null:
		return
	for c in menu_found.get_children():
		c.queue_free()
	var f: Dictionary = game.net.found
	if f.is_empty():
		var l := _label("Ищем игры... Если хозяин в той же сети, его игра появится здесь сама.", 14, C_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		menu_found.add_child(l)
		return
	for k in f:
		var e: Dictionary = f[k]
		var pc := PanelContainer.new()
		pc.theme_type_variation = "Card"
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		pc.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(_label(String(e["name"]), 17, C_TEXT, f_bold))
		var full: bool = int(e["n"]) >= int(e["max"])
		var other_v: bool = String(e["v"]) != Net.game_version()
		var sub := "%s · игроков %d/%d · день %d" % [String(e["ip"]), int(e["n"]), int(e["max"]), int(e["day"])]
		if other_v:
			sub += " · другая версия (v%s)" % String(e["v"])
		info.add_child(_label(sub, 13, C_WARN if (full or other_v) else C_DIM))
		row.add_child(info)
		var b := _button("Войти", _join_found.bind(String(e["ip"]), int(e["port"])), 16, "Primary")
		b.disabled = full or other_v
		row.add_child(b)
		menu_found.add_child(pc)

func _random_seed() -> void:
	menu_seed.text = str(randi() % 99999)

func _settings_changed(_v: float) -> void:
	game.save_settings()

func _quality_changed(_i: int) -> void:
	game.save_settings()

# ---------------- пауза ----------------
func _build_pause() -> void:
	var s := _screen("pause", 0.6)
	var vb := _window(s, "Пауза", Vector2(420, 0), false)
	vb.add_child(_button("Продолжить", close_panel.bind(false), 20, "Primary"))
	vb.add_child(_gap(4))
	for e in [["Сохранить игру", "F5", "save"], ["Сохранения и загрузка", "", "saves"], ["Загрузить последнее", "F9", "load"], ["Карта", "M", "map"], ["Инвентарь", "Tab", "inv"]]:
		var b := _button(e[0], _pause_action.bind(e[2]), 17)
		pause_btns[e[2]] = b
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if e[1] != "":
			var kc := _keycap(e[1])
			kc.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
			kc.position = Vector2(-56, -13)
			b.add_child(kc)
		vb.add_child(b)
	vb.add_child(_sep())
	pause_host_btn = _button("Открыть для сети (LAN)", Callable(game, "host_current"), 17)
	pause_host_btn.tooltip_text = "Друзья в той же сети смогут подключиться к этой партии (до %d игроков)" % Net.MAX_PLAYERS
	vb.add_child(pause_host_btn)
	pause_net_lbl = _label("", 14, C_DIM)
	pause_net_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(pause_net_lbl)
	pause_team_box = VBoxContainer.new()
	pause_team_box.add_theme_constant_override("separation", 4)
	vb.add_child(pause_team_box)
	vb.add_child(_sep())
	pause_btns["menu"] = _button("Сохранить и выйти в меню", Callable(game, "back_to_menu"), 16)
	vb.add_child(pause_btns["menu"])
	pause_btns["quit"] = _button("Сохранить и выйти из игры", Callable(game, "quit_game"), 16)
	vb.add_child(pause_btns["quit"])

## Пауза в сетевой игре: мир не останавливается; у клиента нет сохранений и загрузки
func refresh_pause() -> void:
	var net: Net = game.net
	var client := net.mode == "client"
	for k in ["save", "saves", "load"]:
		(pause_btns[k] as Control).visible = net.mode == ""
	if net.mode == "host":
		(pause_btns["save"] as Control).visible = true
	pause_host_btn.visible = net.mode == "" and game.running
	(pause_btns["menu"] as Button).text = "Отключиться и выйти в меню" if client else ("Сохранить, закрыть сервер и выйти в меню" if net.mode == "host" else "Сохранить и выйти в меню")
	(pause_btns["quit"] as Button).text = "Отключиться и выйти из игры" if client else "Сохранить и выйти из игры"
	pause_net_lbl.visible = net.mode != ""
	if net.mode == "":
		return
	var names: Array = []
	for pid in net.players:
		names.append(String(net.players[pid]["name"]))
	var head := ""
	if net.mode == "host":
		var ips := Net.local_ips()
		head = "Вы — хозяин сервера. Адрес для друзей: %s, порт %d.\nИгра не ставится на паузу." % [", ".join(ips) if not ips.is_empty() else "IP этого компьютера", Net.PORT]
	else:
		head = "Вы в игре у %s. Игра не ставится на паузу." % net.host_name
	pause_net_lbl.text = "%s\nИгроки (%d/%d): %s" % [head, names.size(), Net.MAX_PLAYERS, ", ".join(PackedStringArray(names))]
	refresh_team_box()

## 0.27: команда в меню паузы. В команде общие двери, спальники и снос построек, нет урона друг по другу,
## товарищи видны на карте и компасе со здоровьем
func refresh_team_box() -> void:
	for c in pause_team_box.get_children():
		pause_team_box.remove_child(c)
		c.queue_free()
	var net: Net = game.net
	pause_team_box.visible = net.mode != ""
	if net.mode == "":
		return
	var t := net.team_of(net.my_name)
	var head := _label("Команда: %s" % (", ".join(PackedStringArray(net.team_members(t))) if t != 0 else "вы пока одни"), 15, C_GOOD if t != 0 else C_TEXT, f_bold)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pause_team_box.add_child(head)
	if net.has_invite():
		pause_team_box.add_child(_button("Вступить в команду %s" % net.invite_from, _team_btn.bind("accept", net.invite_from), 15, "Primary"))
	for pid in net.players:
		var nm := String(net.players[pid]["name"])
		if nm == net.my_name or not net.players[pid]["ready"] or net.allies(nm, net.my_name):
			continue
		var b := _button("Позвать в команду: %s" % nm, _team_btn.bind("invite", nm), 15)
		b.disabled = net.team_of(nm) != 0
		b.tooltip_text = "%s уже в другой команде" % nm if b.disabled else "Свои двери, спальники и постройки станут общими, урона друг по другу не будет"
		pause_team_box.add_child(b)
	if t != 0:
		pause_team_box.add_child(_button("Выйти из команды", _team_btn.bind("leave", ""), 15))

func _team_btn(op: String, arg: String) -> void:
	game.net.team_request(op, arg)
	if op == "accept":
		game.net.invite_from = ""

func _pause_action(a: String) -> void:
	match a:
		"save":
			game.save_game(true)
		"load":
			game.continue_game()
		"saves":
			open_saves("pause")
		"map":
			open_map()
		"inv":
			open_inventory()

# ---------------- инвентарь, ящики, крафт (см. InvUI) ----------------
func open_inventory() -> void:
	inv_ui.open({})

func open_loot(cont: Dictionary) -> void:
	inv_ui.open(cont)

func loot_all() -> void:
	inv_ui.take_all()

func open_craft(wb_dep: Dictionary = {}) -> void:
	inv_ui.open_craft(wb_dep)

func inventory_changed() -> void:
	if panel == "inventory":
		inv_ui.refresh()
	elif panel == "craft":
		inv_ui.refresh_craft()

func container_changed(d: Dictionary) -> void:
	if panel == "inventory" and is_same(inv_ui.cont, d):
		inv_ui.refresh()

func craft_changed() -> void:
	if panel == "craft":
		inv_ui.refresh_craft()

func _stat_row(k: String, v: String) -> Control:
	var hb := HBoxContainer.new()
	var a := _label(k, 15, C_DIM)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(a)
	hb.add_child(_label(v, 15, C_TEXT, f_bold))
	return hb

# ---------------- торговля ----------------
func _build_trade() -> void:
	var s := _screen("trade")
	var vb := _window(s, "Торговец", Vector2(920, 0))
	trade_title = vb.get_node("Head/Title")
	trade_greet = _label("", 16, C_DIM)
	vb.add_child(trade_greet)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 20)
	vb.add_child(hb)
	for side in ["buy", "sell"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 8)
		hb.add_child(col)
		col.add_child(_label("КУПИТЬ" if side == "buy" else "ПРОДАТЬ", 13, C_DIM, f_bold))
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(430, 420)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(sc)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 6)
		sc.add_child(list)
		if side == "buy":
			trade_buy = list
		else:
			trade_sell = list
	vb.add_child(_sep())
	var tsr := HBoxContainer.new()
	tsr.add_theme_constant_override("separation", 8)
	vb.add_child(tsr)
	tsr.add_child(Icons.rect("scrap", 30, C_ACC))
	trade_scrap = _label("", 20, C_ACC, f_title)
	trade_scrap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tsr.add_child(trade_scrap)
	tsr.add_child(_label("ржавых компонентов", 15, C_DIM))

## Деревня торговца — от неё зависят скидка и надбавка (репутация, 0.16)
func trade_village() -> String:
	if trade_npc == null or not is_instance_valid(trade_npc):
		return ""
	var v: Dictionary = game.village_at(trade_npc.home, 90.0)
	return "" if v.is_empty() else game.village_name(v)

func trade_buy_price(id: String, n: int) -> int:
	var vn := trade_village()
	var k: float = game.quests.buy_k(vn) if game.quests != null and vn != "" else 1.0
	return maxi(1, roundi(Items.price_of(id, n) * k))

func trade_sell_price(id: String, lot: int) -> int:
	var vn := trade_village()
	var k: float = game.quests.sell_k(vn) if game.quests != null and vn != "" else 1.0
	return maxi(1, roundi(Items.sell_price_of(id, lot) * k))

func open_trade(npc) -> void:
	trade_npc = npc
	var shop: Dictionary = Items.SHOPS[npc.shop]
	trade_title.text = shop["title"]
	trade_greet.text = "«%s»" % shop["greet"]
	var vn := trade_village()
	if vn != "" and game.quests != null and game.quests.level(vn) > 0:
		var lv: int = game.quests.level(vn)
		trade_greet.text += "  Для «%s» деревни: скидка %d%%, продажа +%d%%" % [Quests.level_name(lv), roundi(Quests.BUY_DISCOUNT[lv] * 100.0), roundi(Quests.SELL_BONUS[lv] * 100.0)]
	refresh_trade()
	open_panel("trade")

func _trade_row(id: String, title: String, sub: String, btn: Button) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Card"
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	pc.add_child(hb)
	hb.add_child(Icons.rect(id, 46))
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 0)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(tv)
	tv.add_child(_label(title, 16, C_TEXT, f_bold))
	if sub != "":
		var sl := _label(sub, 13, C_DIM)
		sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sl.custom_minimum_size = Vector2(200, 0)
		tv.add_child(sl)
	btn.custom_minimum_size = Vector2(96, 40)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(btn)
	return pc

func _price_button(text: String, cb: Callable, primary: bool) -> Button:
	var b := _button(text, cb, 16, "Primary" if primary else "")
	Icons.set_button(b, "scrap", 20)
	if not Icons.has("scrap"):
		b.text = text + " ⚙"
	return b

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
		var price := trade_buy_price(id, n)
		var b: Button = _price_button(str(price), buy.bind(id, n, price), true)
		b.disabled = p.count("scrap") < price
		var title: String = it["name"] + ((" ×%d" % n) if n > 1 else "")
		var row := _trade_row(id, title, it["desc"], b)
		row.tooltip_text = it["desc"]
		trade_buy.add_child(row)
	var have: Array = []
	for st in p.belt + p.main:
		if st != null and not have.has(st["id"]):
			have.append(st["id"])
	for id in have:
		if id == "scrap" or not Items.ITEMS.has(id) or not Items.ITEMS[id].has("price"):
			continue
		var it: Dictionary = Items.ITEMS[id]
		var lot := Items.sell_lot(id)
		var have_n: int = p.count(id)
		var b := _price_button("+%d" % trade_sell_price(id, lot), sell.bind(id), false)
		b.disabled = have_n < lot
		var sub := ("За %d шт · " % lot if lot > 1 else "") + "в наличии: %d" % have_n
		var row := _trade_row(id, it["name"], sub, b)
		row.tooltip_text = "Торговец платит четверть цены" + ("; дешёвые вещи принимает партиями по %d шт." % lot if lot > 1 else ".")
		trade_sell.add_child(row)
	if trade_sell.get_child_count() == 0:
		trade_sell.add_child(_label("Нечего продать", 15, C_DIM))
	trade_scrap.text = str(p.count("scrap"))
	update_hud(0.0)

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
	var lot := Items.sell_lot(id)
	if p.count(id) < lot or not p.take(id, lot):
		return
	var pr := trade_sell_price(id, lot)
	p.give("scrap", pr)
	game.sfx.play("coin")
	refresh_trade()

func open_village(v: Dictionary, who: String) -> void:
	village_ui.open(v, who)

## Окно грядки (0.22)
func open_farm(d: Dictionary) -> void:
	farm_ui.open(d)

func farm_changed(d: Dictionary) -> void:
	if panel == "farm" and is_same(farm_ui.d, d):
		farm_ui.refresh()

# ---------------- карта ----------------
func _build_map() -> void:
	var s := _screen("map", 0.7)
	var vb := _window(s, "Карта острова", Vector2(1040, 0))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	vb.add_child(hb)
	bigmap = Control.new()
	bigmap.custom_minimum_size = Vector2(720, 720)
	bigmap.draw.connect(_draw_bigmap)
	hb.add_child(bigmap)
	markers_ui = MarkerUI.new(self)
	markers_ui.build(hb, bigmap)

func open_map() -> void:
	open_panel("map")
	markers_ui.editing = false
	markers_ui.refresh()
	bigmap.queue_redraw()

func _draw_bigmap() -> void:
	if map_tex == null:
		return
	var sz := bigmap.size
	bigmap.draw_texture_rect(map_tex, Rect2(Vector2.ZERO, sz), false)
	var k := sz.x / 512.0
	# названия биомов — крупно и полупрозрачно, под значками монументов
	var cen: Array = game.world.terrain.centers
	for i in cen.size():
		var c2: Vector2 = cen[i]
		var bq := _w2map(Vector3(c2.x, 0, c2.y)) * k
		var bn := Terrain.biome_name(i + 1).to_upper()
		var bcol: Color = Terrain.BIOME_COLORS[i + 1]
		bigmap.draw_string_outline(f_bold, bq + Vector2(-120, 6), bn, HORIZONTAL_ALIGNMENT_CENTER, 240, 20, 5, Color(0, 0, 0, 0.45))
		bigmap.draw_string(f_bold, bq + Vector2(-120, 6), bn, HORIZONTAL_ALIGNMENT_CENTER, 240, 20, Color(bcol, 0.75))
	for m in game.world.monuments + game.world.islets + game.world.sunken + game.world.caves:
		var q := _w2map(Vector3(m.get("ex", m["x"]), 0, m.get("ez", m["z"]))) * k
		var ic: Array = MON_ICONS.get(m["type"], ["•", Color.WHITE])
		bigmap.draw_circle(q, 21, Color(0, 0, 0, 0.45))
		if not Icons.draw_at(bigmap, "map_" + String(m["type"]), q, 40.0):
			bigmap.draw_string(font, q + Vector2(-10, 7), ic[0], HORIZONTAL_ALIGNMENT_CENTER, 20, 19, ic[1])
		bigmap.draw_string_outline(f_bold, q + Vector2(-100, 38), m["name"], HORIZONTAL_ALIGNMENT_CENTER, 200, 14, 5, Color(0, 0, 0, 0.85))
		bigmap.draw_string(f_bold, q + Vector2(-100, 38), m["name"], HORIZONTAL_ALIGNMENT_CENTER, 200, 14, C_TEXT)
	markers_ui.draw_on_bigmap(k)
	_draw_arrow(bigmap, _w2map(game.player.position) * k, game.player.yaw, 11.0)
	bigmap.draw_style_box(_sb(Color.TRANSPARENT, 10, Color(0.05, 0.055, 0.06, 1.0), 4, 0), Rect2(Vector2(-2, -2), sz + Vector2(4, 4)))

# ---------------- смерть ----------------
func _build_death() -> void:
	var s := _screen("death", 0.0)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ float d = distance(UV, vec2(0.5)); COLOR = vec4(mix(vec3(0.12, 0.0, 0.0), vec3(0.02, 0.0, 0.0), d * 1.4), 0.55 + d * 0.5); }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	bg.material = mat
	s.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.custom_minimum_size = Vector2(480, 0)
	center.add_child(vb)
	var t := _label("ВЫ ПОГИБЛИ", 64, Color(0.95, 0.3, 0.25), f_title, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	death_stats = _label("", 17, C_TEXT)
	death_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(death_stats)
	vb.add_child(_gap(16))
	death_spawns = VBoxContainer.new()
	death_spawns.add_theme_constant_override("separation", 8)
	vb.add_child(death_spawns)
	death_btns["respawn"] = _button("Очнуться на берегу", Callable(game, "respawn_net"), 19, "Primary")
	vb.add_child(death_btns["respawn"])
	death_load = _button("Загрузить последнее сохранение", Callable(game, "continue_game"), 19, "Primary")
	vb.add_child(death_load)
	death_btns["saves"] = _button("Все сохранения", open_saves.bind("death"), 18)
	vb.add_child(death_btns["saves"])
	death_btns["new"] = _button("Новый остров", Callable(game, "restart_random"), 18)
	vb.add_child(death_btns["new"])
	death_btns["menu"] = _button("В главное меню", Callable(game, "back_to_menu"), 18)
	vb.add_child(death_btns["menu"])

## Записка, журнал: окно с текстом (сюжет)
func _build_note() -> void:
	var s := _screen("note", 0.6)
	var vb := _window(s, "Записка", Vector2(640, 0))
	note_title = vb.get_node("Head/Title")
	note_text = _label("", 17, C_TEXT)
	note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_text.custom_minimum_size = Vector2(600, 0)
	vb.add_child(note_text)
	vb.add_child(_button("Закрыть", close_panel.bind(false), 18, "Primary"))

func show_note(title: String, text: String) -> void:
	note_title.text = title
	note_text.text = text
	open_panel("note")

## Титры: спасение, итоги, «остаться» или «Новая игра+»
func _build_credits() -> void:
	var s := _screen("credits", 0.0)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ float d = distance(UV, vec2(0.5, 0.4)); COLOR = vec4(mix(vec3(0.05, 0.12, 0.18), vec3(0.01, 0.02, 0.04), d * 1.3), 0.8 + d * 0.2); }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	bg.material = mat
	s.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.custom_minimum_size = Vector2(560, 0)
	center.add_child(vb)
	var t := _label("СПАСЕНИЕ", 64, Color(0.55, 0.9, 1.0), f_title, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var sub := _label("Катер береговой охраны уходит от острова. Позади — обломки, мертвецы и долгие ночи у костра.", 18, C_TEXT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(540, 0)
	vb.add_child(sub)
	credits_stats = _label("", 17, C_TEXT)
	credits_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(credits_stats)
	var cr := _label("Выживание на острове · ClubGames", 14, C_DIM)
	cr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(cr)
	vb.add_child(_gap(12))
	credits_btns["ng"] = _button("Новая игра+ (новый остров, рецепты остаются)", Callable(game, "new_game_plus"), 19, "Primary")
	vb.add_child(credits_btns["ng"])
	credits_btns["stay"] = _button("Остаться на острове", Callable(game, "story_stay"), 18)
	vb.add_child(credits_btns["stay"])
	credits_btns["menu"] = _button("В главное меню", Callable(game, "back_to_menu"), 18)
	vb.add_child(credits_btns["menu"])

func open_credits(st: Dictionary) -> void:
	var lines := PackedStringArray()
	lines.append("Дней на острове: %d" % int(st.get("days", 1)))
	lines.append("Мертвецов упокоено: %d · бандитов: %d · зверей: %d" % [int(st.get("zombies", 0)), int(st.get("bandits", 0)), int(st.get("animals", 0))])
	if int(st.get("rescued", 0)) > 0:
		lines.append("Спасено пленников: %d" % int(st["rescued"]))
	if int(st.get("ng", 0)) > 0:
		lines.append("Новая игра+ · круг %d" % (int(st["ng"]) + 1))
	credits_stats.text = "\n".join(lines)
	(credits_btns["ng"] as Control).visible = game.net.mode == ""
	open_panel("credits")

## Экран смерти: в сетевой игре — возрождение вместо загрузки
func refresh_death() -> void:
	_fill_death_spawns()
	var on: bool = game.net.mode != ""
	(death_btns["respawn"] as Control).visible = on
	(death_btns["saves"] as Control).visible = not on
	(death_btns["new"] as Control).visible = not on
	if on and death_load:
		death_load.visible = false
	(death_btns["menu"] as Button).text = ("Отключиться и выйти в меню" if game.net.mode == "client" else "Закрыть сервер и выйти в меню") if on else "В главное меню"

## Экран смерти: по кнопке на каждое своё спальное место (ближние к месту гибели — выше)
func _fill_death_spawns() -> void:
	if death_spawns == null:
		return
	for c in death_spawns.get_children():
		death_spawns.remove_child(c)
		c.queue_free()
	var pts: Array = game.spawn_points()
	for sp in pts.slice(0, 5):
		var b := _button("", Callable(game, "respawn_at").bind(int(sp["nid"])), 19, "Primary")
		b.set_meta("nid", int(sp["nid"]))
		if Icons.has(String(sp.get("kind", ""))):
			Icons.set_button(b, String(sp["kind"]), 26)
		death_spawns.add_child(b)
	death_spawns.visible = not pts.is_empty()
	_tick_death_spawns()

func _tick_death_spawns() -> void:
	if death_spawns == null or not death_spawns.visible:
		return
	var by_nid := {}
	for sp in game.spawn_points():
		by_nid[int(sp["nid"])] = sp
	for c in death_spawns.get_children():
		var b := c as Button
		if b == null:
			continue
		var sp: Dictionary = by_nid.get(int(b.get_meta("nid")), {})
		if sp.is_empty():
			b.disabled = true
			b.text = "Спальное место пропало"
			continue
		var left := float(sp["left"])
		b.disabled = left > 0.0
		var where := "%d м от места гибели" % int(sp["dist"])
		b.text = ("Очнуться: %s · %s" % [String(sp["name"]).to_lower(), where]) if left <= 0.0 else ("%s · через %d с" % [String(sp["name"]), ceili(left)])

## Кнопки «Продолжить» в меню и «Загрузить» на экране смерти видны, только если есть сохранение
func refresh_save_info() -> void:
	var slots := SaveGame.list_slots()
	var has := not slots.is_empty()
	var d: Dictionary = {}
	if has:
		d = slots[0]
		for m in slots:
			if m["slot"] == game.save_slot:
				d = m
				break
	if menu_continue:
		menu_continue.visible = has
		(menu_save_info.get_meta("pad") as Control).visible = has
		menu_new_note.visible = has
		menu_save_info.text = ("%s · %s" % [String(d.get("name", "")), SaveGame.summary(d)]) if has else ""
		if menu_cards.has("load") and (menu_cards["load"] as Control).visible:
			_fill_saves(menu_saves_list, false)
	if death_load:
		death_load.visible = has
		if has:
			death_load.text = "Загрузить сохранение (день %d)" % int(d.get("day", 1))

# ---------------- сохранения: список ----------------
func _build_saves() -> void:
	var s := _screen("saves", 0.7)
	var vb := _window(s, "Сохранения", Vector2(760, 0), false)
	var head: HBoxContainer = vb.get_node("Head")
	var back := _button("Назад  [Esc]", saves_close, 15)
	head.add_child(back)
	saves_new_row = HBoxContainer.new()
	saves_new_row.add_theme_constant_override("separation", 8)
	vb.add_child(saves_new_row)
	saves_new_name = LineEdit.new()
	saves_new_name.placeholder_text = "Название нового сохранения"
	saves_new_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	saves_new_name.text_submitted.connect(func(_t): _save_new())
	saves_new_row.add_child(saves_new_name)
	saves_new_row.add_child(_button("Новое сохранение", _save_new, 16, "Primary"))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 470)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	saves_list = VBoxContainer.new()
	saves_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	saves_list.add_theme_constant_override("separation", 6)
	sc.add_child(saves_list)

func open_saves(back: String) -> void:
	saves_back = back
	_del_confirm = ""
	open_panel("saves")
	var alive: bool = game.running and game.player != null and game.player.alive
	saves_new_row.visible = alive
	if alive:
		saves_new_name.text = "%s · день %d" % [String(game.save_name), int(game.day)]
	_fill_saves(saves_list, alive)

func saves_close() -> void:
	match saves_back:
		"death":
			open_panel("death")
		"pause":
			open_panel("pause")
		_:
			close_panel()

func _save_new() -> void:
	if game.save_as_new(saves_new_name.text):
		_fill_saves(saves_list, true)

func _refill_saves() -> void:
	if panel == "saves":
		_fill_saves(saves_list, saves_new_row.visible)
	elif panel == "menu":
		_fill_saves(menu_saves_list, false)
		refresh_save_info()

func _fill_saves(list: VBoxContainer, in_game: bool) -> void:
	if list == null:
		return
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var slots := SaveGame.list_slots()
	if slots.is_empty():
		list.add_child(_label("Сохранений пока нет", 15, C_DIM))
		return
	for m in slots:
		var slot: String = m["slot"]
		var cur: bool = slot == game.save_slot
		var pc := PanelContainer.new()
		pc.theme_type_variation = "Card"
		if cur:
			pc.add_theme_stylebox_override("panel", _sb(Color(C_ACC, 0.08), 10, Color(C_ACC, 0.5), 1, 10))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		pc.add_child(hb)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 0)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_child(tv)
		var nl := _label(String(m.get("name", "Сохранение")) + ("   · текущая партия" if cur and game.running else ""), 16, C_ACC if cur else C_TEXT, f_bold)
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nl.custom_minimum_size = Vector2(160, 0)
		tv.add_child(nl)
		var sl := _label(SaveGame.summary(m), 13, C_DIM)
		sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sl.custom_minimum_size = Vector2(160, 0)
		tv.add_child(sl)
		var lb := _button("Загрузить", _load_from_list.bind(slot), 14, "Primary")
		lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(lb)
		if in_game:
			var ob := _button("Записать", _overwrite.bind(slot), 14)
			ob.tooltip_text = "Перезаписать это сохранение текущей игрой"
			ob.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hb.add_child(ob)
		var db := _button("Точно удалить?" if _del_confirm == slot else "Удалить", _delete_slot.bind(slot), 14)
		db.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if _del_confirm == slot:
			db.add_theme_color_override("font_color", C_WARN)
		hb.add_child(db)
		list.add_child(pc)

func _load_from_list(slot: String) -> void:
	game.load_slot(slot)

func _overwrite(slot: String) -> void:
	if game.save_over(slot):
		_refill_saves()

func _delete_slot(slot: String) -> void:
	if _del_confirm != slot:
		_del_confirm = slot
		_refill_saves()
		return
	_del_confirm = ""
	SaveGame.delete_slot(slot)
	message("Сохранение удалено", "info")
	_refill_saves()
