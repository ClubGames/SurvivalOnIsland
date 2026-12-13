class_name InvUI
extends RefCounted
## Инвентарь и крафт в стиле Rust.
## Инвентарь: сетка 6×4, пояс 1–6 (на месте хотбара), одежда слева, справа — ящик/печь и карточка предмета.
## Перетаскивание мышью, ПКМ — быстрый перенос, Shift — половина стопки, Ctrl — одна штука, за окно — выбросить.
## Крафт (Q): категории, рецепты, ингредиенты, количество, очередь, чертежи и уровни верстака.

const S := 72.0      # размер ячейки
const G := 8.0       # зазор

var hud
var game
var screen: Control
var widgets := {}            # "main"/"belt"/"wear"/"cont" -> Array[Panel]
var st_norm: StyleBoxFlat
var st_sel: StyleBoxFlat
var st_held: StyleBoxFlat
var st_drop: StyleBoxFlat
var prot_lbl: Label
var stats_lbl: Label
var vit_rows := {}
var cont_card: PanelContainer
var cont_title: Label
var cont_icon: Control
var cont_grid: GridContainer
var cont_status: Label
var btn_take: Button
var btn_fire: Button
var btn_pick: Button
var detail: VBoxContainer
var cont: Dictionary = {}
var sel_key := ""
var sel_i := -1

# крафт
var craft_screen: Control
var cat := "all"
var cat_btns := {}
var rec_grid: GridContainer
var rec_detail: VBoxContainer
var sel_recipe := "rock"
var craft_n := 1
var wb_lbl: Label
var queue_box: HBoxContainer
var queue_time_lbl: Label
var craft_wb_dep: Dictionary = {}
var _queue_sig := ""
# ветка изучений
var craft_mode := "craft"          # craft | tech
var mode_btns := {}
var craft_body: HBoxContainer
var tech_body: HBoxContainer
var tech_level := 1
var tech_lvl_btns := {}
var tech_canvas: Control
var tech_detail: VBoxContainer
var tech_sel := ""
const TN := 78.0         # размер узла ветки
const TDX := 124.0       # шаг колонок
const TDY := 108.0       # шаг рядов

const CAT_ICONS := {"all": "chest", "tools": "stone_hatchet", "weapons": "machete", "ammo": "ammo_pistol", "medical": "medkit",
	"clothing": "armor", "deploy": "workbench1", "resources": "wood", "parts": "gears"}

func _init(h) -> void:
	hud = h
	game = h.game

static func place(c: Control, ax: float, ay: float, x: float, y: float, w: float, h: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h

func arr(key: String) -> Array:
	var p = game.player
	if p == null:
		return []
	match key:
		"main":
			return p.main
		"belt":
			return p.belt
		"wear":
			return p.wear
		"cont":
			return cont.get("items", [])
	return []

# ================= построение =================
func build() -> void:
	st_norm = hud._sb(Hud.C_SLOT, 8, Hud.C_FAINT, 1, 0)
	st_sel = hud._sb(Hud.C_SLOT_HI, 8, Hud.C_ACC, 2, 0)
	st_held = hud._sb(Hud.C_SLOT, 8, Color(Hud.C_ACC, 0.45), 2, 0)
	st_drop = hud._sb(Color(1, 1, 1, 0.02), 8, Color(1, 1, 1, 0.05), 1, 0)
	_build_inventory()
	_build_craft()

func _card(title: String) -> Array:
	var pc := PanelContainer.new()
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	if title != "":
		vb.add_child(hud._label(title, 13, Hud.C_DIM, hud.f_bold))
	return [pc, vb]

func _build_inventory() -> void:
	screen = hud._screen("inventory", 0.5)
	screen.set_drag_forwarding(Callable(), _can_drop_out, _drop_out)
	var gw := 6.0 * S + 5.0 * G      # 472
	# --- пояс: ровно там же, где хотбар ---
	var belt_lbl: Label = hud._label("ПОЯС  ·  1–6", 12, Hud.C_DIM, hud.f_bold)
	place(belt_lbl, 0.5, 1.0, -gw / 2.0, -118.0, gw, 20.0)
	screen.add_child(belt_lbl)
	var belt_row := HBoxContainer.new()
	belt_row.add_theme_constant_override("separation", int(G))
	place(belt_row, 0.5, 1.0, -gw / 2.0, -92.0, gw, S)
	screen.add_child(belt_row)
	widgets["belt"] = []
	for i in 6:
		var w := _make_slot("belt", i)
		var num: Label = hud._label(str(i + 1), 11, Hud.C_DIM, hud.f_bold)
		num.position = Vector2(S - 14, 3)
		w.add_child(num)
		belt_row.add_child(w)
		widgets["belt"].append(w)
	# --- основная сетка 6×4 ---
	var gh := 4.0 * S + 3.0 * G
	var top := -126.0 - gh
	var head := HBoxContainer.new()
	place(head, 0.5, 1.0, -gw / 2.0, top - 40.0, gw, 32.0)
	screen.add_child(head)
	var t: Label = hud._label("ИНВЕНТАРЬ", 20, Hud.C_TEXT, hud.f_title)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(t)
	var sort_b: Button = hud._button("Сортировать", _sort, 14)
	sort_b.tooltip_text = "Собрать стопки и упорядочить предметы"
	head.add_child(sort_b)
	var craft_b: Button = hud._button("Крафт  [Q]", open_craft, 14)
	head.add_child(craft_b)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", int(G))
	grid.add_theme_constant_override("v_separation", int(G))
	place(grid, 0.5, 1.0, -gw / 2.0, top, gw, gh)
	screen.add_child(grid)
	widgets["main"] = []
	for i in 24:
		var w := _make_slot("main", i)
		grid.add_child(w)
		widgets["main"].append(w)

	# --- левая карточка: одежда, показатели, статистика ---
	var lc := _card("СНАРЯЖЕНИЕ")
	var left: PanelContainer = lc[0]
	var lv: VBoxContainer = lc[1]
	place(left, 0.5, 1.0, -gw / 2.0 - 24.0 - 350.0, top - 40.0, 350.0, -20.0 - (top - 40.0))
	screen.add_child(left)
	var wear_row := HBoxContainer.new()
	wear_row.add_theme_constant_override("separation", int(G))
	lv.add_child(wear_row)
	widgets["wear"] = []
	for i in Inv.WEAR_SLOTS.size():
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		var w := _make_slot("wear", i)
		col.add_child(w)
		var cap: Label = hud._label(Inv.WEAR_NAMES[Inv.WEAR_SLOTS[i]], 12, Hud.C_DIM)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(cap)
		wear_row.add_child(col)
		widgets["wear"].append(w)
	prot_lbl = hud._label("", 15, Hud.C_TEXT, hud.f_bold)
	lv.add_child(prot_lbl)
	lv.add_child(hud._sep())
	lv.add_child(hud._label("СОСТОЯНИЕ", 13, Hud.C_DIM, hud.f_bold))
	for def in Hud.VITALS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(Icons.rect(def[3], 22, def[2]))
		var nm: Label = hud._label(def[1], 15, Hud.C_DIM)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		var v: Label = hud._label("", 15, Hud.C_TEXT, hud.f_bold)
		row.add_child(v)
		lv.add_child(row)
		vit_rows[def[0]] = v
	lv.add_child(hud._sep())
	stats_lbl = hud._label("", 14, Hud.C_DIM)
	stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(stats_lbl)

	# --- правая колонка: контейнер и карточка предмета ---
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 12)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(right, 0.5, 1.0, gw / 2.0 + 24.0, -880.0, 500.0, 860.0)
	screen.add_child(right)
	var cc := _card("")
	cont_card = cc[0]
	var cv: VBoxContainer = cc[1]
	right.add_child(cont_card)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 10)
	cv.add_child(ch)
	cont_icon = Control.new()
	cont_icon.custom_minimum_size = Vector2(34, 34)
	ch.add_child(cont_icon)
	cont_title = hud._label("", 22, Hud.C_TEXT, hud.f_title)
	cont_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cont_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ch.add_child(cont_title)
	cont_status = hud._label("", 14, Hud.C_ACC, hud.f_bold)
	cont_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ch.add_child(cont_status)
	cont_grid = GridContainer.new()
	cont_grid.columns = 6
	cont_grid.add_theme_constant_override("h_separation", int(G))
	cont_grid.add_theme_constant_override("v_separation", int(G))
	cv.add_child(cont_grid)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 8)
	cv.add_child(bh)
	btn_take = hud._button("Забрать всё   [E]", take_all, 16, "Primary")
	btn_take.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(btn_take)
	btn_fire = hud._button("Зажечь", _toggle_fire, 16, "Primary")
	btn_fire.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(btn_fire)
	btn_pick = hud._button("Подобрать", _pickup_cont, 16)
	bh.add_child(btn_pick)
	cont_card.visible = false
	var dc := _card("")
	var dcard: PanelContainer = dc[0]
	dcard.custom_minimum_size = Vector2(500, 0)
	detail = dc[1]
	right.add_child(dcard)

func _make_slot(key: String, i: int) -> Panel:
	var w := Panel.new()
	w.custom_minimum_size = Vector2(S, S)
	w.mouse_filter = Control.MOUSE_FILTER_STOP
	w.add_theme_stylebox_override("panel", st_norm)
	var holder := Control.new()
	holder.name = "Icon"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = Vector2(S, S) * 0.12
	holder.size = Vector2(S, S) * 0.76
	w.add_child(holder)
	var cnt: Label = hud._label("", 14, Hud.C_TEXT, hud.f_bold, true)
	cnt.name = "Count"
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cnt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	cnt.position = Vector2(2, 2)
	cnt.size = Vector2(S - 7, S - 4)
	w.add_child(cnt)
	var tag: Label = hud._label("", 12, Hud.C_ACC, hud.f_bold, true)
	tag.name = "Tag"
	tag.position = Vector2(6, 2)
	tag.size = Vector2(40, 16)
	w.add_child(tag)
	var dbg := ColorRect.new()
	dbg.name = "DurBg"
	dbg.color = Color(0, 0, 0, 0.55)
	dbg.position = Vector2(S * 0.08, S - 8)
	dbg.size = Vector2(S * 0.84, 5)
	dbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dbg.visible = false
	w.add_child(dbg)
	var dbar := ColorRect.new()
	dbar.name = "Dur"
	dbar.position = Vector2(S * 0.08 + 1, S - 7)
	dbar.size = Vector2(S * 0.84 - 2, 3)
	dbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dbar.visible = false
	w.add_child(dbar)
	w.set_meta("id", "-")
	w.gui_input.connect(_slot_input.bind(key, i))
	w.set_drag_forwarding(_drag.bind(key, i, w), _can_drop.bind(key, i), _drop.bind(key, i))
	return w

func _fill(w: Panel, s, ph: String = "") -> void:
	var id: String = String(s["id"]) if s != null else ""
	var holder: Control = w.get_node("Icon")
	if String(w.get_meta("id")) != id:
		w.set_meta("id", id)
		for c in holder.get_children():
			c.queue_free()
		if id != "":
			var ic := Icons.rect(id, holder.size.x)
			ic.size = holder.size
			holder.add_child(ic)
		elif ph != "":
			var l: Label = hud._label(ph, 11, Color(1, 1, 1, 0.2), hud.f_bold)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.size = holder.size
			holder.add_child(l)
	var cnt: Label = w.get_node("Count")
	var tag: Label = w.get_node("Tag")
	cnt.text = ""
	tag.text = ""
	w.tooltip_text = ""
	if s != null:
		var n := int(s["n"])
		cnt.text = ("×%d" % n) if n > 1 else ""
		if s.has("mag"):
			tag.text = str(int(s["mag"]))
		w.tooltip_text = "%s\n%s" % [Items.item_name(id), String(Items.ITEMS.get(id, {}).get("desc", ""))]
		var att := Items.att_of(s)
		if not att.is_empty():
			cnt.text = "+%d" % att.size()
			var names: Array = []
			for k in att:
				names.append(Items.item_name(String(att[k])))
			w.tooltip_text += "\nМодули: " + ", ".join(names)
		var fr := Items.dur_frac(s)
		if fr >= 0.0:
			w.tooltip_text += "\nПрочность: %d / %d" % [ceili(Items.dur_of(s)), int(Items.max_dur(id))]
	var fr2 := Items.dur_frac(s)
	var dbar2: ColorRect = w.get_node("Dur")
	(w.get_node("DurBg") as Control).visible = fr2 >= 0.0
	dbar2.visible = fr2 >= 0.0
	if fr2 >= 0.0:
		dbar2.size.x = maxf(1.0, (S * 0.84 - 2) * fr2)
		dbar2.color = Hud.dur_color(fr2)

# ================= открытие и обновление =================
func open(c: Dictionary = {}) -> void:
	cont = c
	if not c.is_empty():
		game.sfx.play("open")
		_build_cont_grid()
	sel_key = ""
	sel_i = -1
	cont_card.visible = not c.is_empty()
	hud.open_panel("inventory")
	refresh()

func _build_cont_grid() -> void:
	for c in cont_grid.get_children():
		cont_grid.remove_child(c)
		c.queue_free()
	var ws: Array = []
	var items: Array = cont["items"]
	for i in items.size():
		var w := _make_slot("cont", i)
		if Deploy.burns(String(cont.get("kind", ""))) and i == 0:
			var l: Label = hud._label("МАСЛО" if Deploy.is_lamp(String(cont.get("kind", ""))) else "ТОПЛИВО", 9, Hud.C_DIM, hud.f_bold)
			l.position = Vector2(6, S - 15)
			w.add_child(l)
		cont_grid.add_child(w)
		ws.append(w)
	widgets["cont"] = ws
	for c in cont_icon.get_children():
		c.queue_free()
	var icon_id := "chest"
	if cont.get("type", "") == "deploy":
		icon_id = String(cont["kind"])
	elif cont.get("kind", "") == "bag":
		icon_id = "chest"
	elif cont.get("kind", "") == "body" or cont.get("kind", "") == "corpse":
		# тело: у туши — мясо, у человека — одежда
		icon_id = "raw_meat" if bool(cont.get("animal", false)) else "burlap_shirt"
	else:
		# контейнеры монументов: своя картинка у каждого типа
		var ck := str(cont.get("kind", ""))
		if cont.get("model") is String:
			ck = String(cont["model"])
		if ck.begins_with("case_") or ck.begins_with("card_"):
			ck = "case"
		var cid := String({"barrel": "cont_barrel", "wood": "cont_crate", "wreck": "cont_crate", "chest": "cont_chest", "military": "cont_military",
			"elite": "cont_elite", "case": "cont_case", "airdrop": "cont_military"}.get(ck, ""))
		if cid != "" and Icons.has(cid):
			icon_id = cid
	cont_icon.add_child(Icons.rect(icon_id, 34))

func refresh() -> void:
	if game.player == null or screen == null or not screen.visible:
		return
	var p = game.player
	for key in ["main", "belt", "wear", "cont"]:
		if key == "cont" and cont.is_empty():
			continue
		var a: Array = arr(key)
		var ws: Array = widgets.get(key, [])
		for i in ws.size():
			var ph := ""
			if key == "wear":
				ph = String(Inv.WEAR_NAMES[Inv.WEAR_SLOTS[i]]).to_upper()
			_fill(ws[i], a[i] if i < a.size() else null, ph)
			var st: StyleBoxFlat = st_norm
			if key == sel_key and i == sel_i:
				st = st_sel
			elif key == "belt" and i == p.sel:
				st = st_held
			(ws[i] as Panel).add_theme_stylebox_override("panel", st)
	prot_lbl.text = "Защита: %d%%" % roundi(p.protection() * 100.0)
	var vals := {"hp": p.hp, "food": p.food, "water": p.water, "stamina": p.stamina, "air": p.air}
	for k in vit_rows:
		(vit_rows[k] as Label).text = "%d" % int(ceil(float(vals[k])))
	var st: Dictionary = game.stats
	stats_lbl.text = "Зомби: %d  ·  Бандиты: %d  ·  Спасено: %d\nДобыто зверей: %d  ·  Поймано рыбы: %d\nСвободно ячеек: %d из 30" % [st["zombies"], st["bandits"], st["rescued"], int(st.get("animals", 0)), int(st.get("fish", 0)), p.free_slots()]
	_refresh_cont()
	_refresh_detail()

func _refresh_cont() -> void:
	if cont.is_empty():
		cont_card.visible = false
		return
	cont_card.visible = true
	cont_title.text = String(cont.get("name", "Ящик"))
	var is_dep: bool = cont.get("type", "") == "deploy"
	var furnace: bool = Deploy.burns(String(cont.get("kind", "")))
	btn_fire.visible = furnace
	btn_pick.visible = is_dep
	btn_pick.disabled = not Inv.is_empty(cont["items"])
	btn_pick.tooltip_text = "Забрать постройку в инвентарь (только пустую)"
	btn_take.visible = not furnace or not Inv.is_empty(cont["items"])
	cont_status.text = ""
	if furnace:
		var lit: bool = cont.get("lit", false)
		btn_fire.text = "Потушить" if lit else "Зажечь"
		cont_status.text = "горит" if lit else ""
		if not lit and Inv.count(cont["items"], Deploy.fuel_of(String(cont.get("kind", "")))) <= 0:
			cont_status.text = "залейте ламповое масло" if Deploy.is_lamp(String(cont.get("kind", ""))) else "положите дрова"
			cont_status.add_theme_color_override("font_color", Hud.C_DIM)
		else:
			cont_status.add_theme_color_override("font_color", Hud.C_ACC)
	elif String(cont.get("kind", "")) == "composter":
		var units := 0
		for cs in cont["items"]:
			if cs != null and Farm.ORGANIC.has(String(cs["id"])):
				units += int(Farm.ORGANIC[String(cs["id"])]) * int(cs["n"])
		cont_status.text = ("преет: %d орг." % units) if units >= Farm.COMPOST_NEED else "положите остатки еды"
		cont_status.add_theme_color_override("font_color", Hud.C_ACC if units >= Farm.COMPOST_NEED else Hud.C_DIM)
	elif Deploy.is_cupboard(String(cont.get("kind", ""))):
		var has := Deploy.cup_has_res(cont)
		cont_status.text = "чинит дом" if has else "положите материалы"
		cont_status.add_theme_color_override("font_color", Hud.C_ACC if has else Hud.C_DIM)

func _refresh_detail() -> void:
	for c in detail.get_children():
		detail.remove_child(c)
		c.queue_free()
	var a: Array = arr(sel_key) if sel_key != "" else []
	var s = a[sel_i] if sel_i >= 0 and sel_i < a.size() else null
	if s == null:
		detail.add_child(hud._label("КАК ПОЛЬЗОВАТЬСЯ", 13, Hud.C_DIM, hud.f_bold))
		for line in [["ЛКМ", "выбрать предмет или перетащить его"], ["ПКМ", "быстро переложить (в ящик / на пояс / надеть)"],
				["2×ЛКМ", "использовать"], ["Shift", "при перетаскивании — половина стопки"], ["Ctrl", "при перетаскивании — одна штука"],
				["За окно", "перетащите, чтобы выбросить"], ["Q", "меню крафта"]]:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var kc: Control = hud._keycap(line[0])
			kc.custom_minimum_size = Vector2(70, 0)
			row.add_child(kc)
			var l: Label = hud._label(line[1], 15, Hud.C_TEXT)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(l)
			detail.add_child(row)
		return
	var id: String = s["id"]
	var it: Dictionary = Items.ITEMS.get(id, {})
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	detail.add_child(head)
	head.add_child(Icons.rect(id, 88))
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(hv)
	var nm: Label = hud._label(Items.item_name(id), 22, Hud.C_TEXT, hud.f_title)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hv.add_child(nm)
	hv.add_child(hud._label(_kind_name(id), 14, Hud.C_ACC, hud.f_bold))
	var dl: Label = hud._label(String(it.get("desc", "")), 15, Hud.C_DIM)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(dl)
	if Items.WEAPONS.has(id):
		var wd: Dictionary = Items.WEAPONS[id]
		detail.add_child(hud._stat_row("Урон", "%d%s" % [int(wd["damage"]), (" ×%d" % int(wd["pellets"])) if int(wd.get("pellets", 1)) > 1 else ""]))
		detail.add_child(hud._stat_row("Дальность", "%d м" % int(wd["range"])))
		if not wd["melee"]:
			detail.add_child(hud._stat_row("Магазин", "%d / %d" % [int(s.get("mag", 0)), Items.mag_of(s)]))
			detail.add_child(hud._stat_row("Патроны", "%s — %d" % [Items.item_name(wd["ammo"]), game.player.count(wd["ammo"])]))
		if not wd["melee"]:
			_att_rows(s, id)
		if wd.has("gather"):
			var gth: Dictionary = wd["gather"]
			detail.add_child(hud._stat_row("Добыча за удар", "дерево %d · камень %d" % [int(gth["wood"]), int(gth["ore"])]))
	if Items.has_dur(id):
		var fr := Items.dur_frac(s)
		var dl2: Control = hud._stat_row("Прочность", "%d / %d" % [ceili(Items.dur_of(s)), int(Items.max_dur(id))])
		detail.add_child(dl2)
		var bar_bg := ColorRect.new()
		bar_bg.color = Color(0, 0, 0, 0.5)
		bar_bg.custom_minimum_size = Vector2(0, 6)
		detail.add_child(bar_bg)
		var bar := ColorRect.new()
		bar.color = Hud.dur_color(fr)
		bar.size = Vector2(0, 6)
		bar_bg.resized.connect(func(): bar.size = Vector2(bar_bg.size.x * fr, 6))
		bar_bg.add_child(bar)
		var rc := Player.repair_cost(s)
		if not rc.is_empty():
			detail.add_child(hud._stat_row("Ремонт", Building.cost_text(rc)))
	if it.has("wear"):
		detail.add_child(hud._stat_row("Слот", String(Inv.WEAR_NAMES[it["wear"]])))
		detail.add_child(hud._stat_row("Защита", "%d%%" % roundi(float(it["protect"]) * 100.0)))
		if float(it.get("warm", 0.0)) > 0.0:
			detail.add_child(hud._stat_row("Тепло", "+%d °C в холоде" % roundi(float(it["warm"]))))
	if it.has("use"):
		var u: Dictionary = it["use"]
		var parts: Array = []
		if u.has("hp"):
			parts.append("+%d здоровья" % u["hp"])
		if u.has("food"):
			parts.append("+%d сытости" % u["food"])
		if u.has("water"):
			parts.append("+%d воды" % u["water"])
		if bool(u.get("cure", false)):
			parts.append("снимает отравление и тошноту")
		detail.add_child(hud._stat_row("Эффект", ", ".join(parts)))
		if float(it.get("raw", 0.0)) > 0.0:
			var rl: Control = hud._stat_row("Сырое", "отравление с шансом %d%%" % roundi(float(it["raw"]) * 100.0))
			detail.add_child(rl)
	if Items.is_att(id):
		var guns: Array = []
		for g in Items.ATTACH[id]["guns"]:
			guns.append(Items.item_name(String(g)))
		detail.add_child(hud._stat_row("Место", String(Items.ATT_SLOT_NAMES[Items.ATTACH[id]["slot"]])))
		var gl: Label = hud._label("Подходит: " + ", ".join(guns) + ". Перетащите модуль на оружие в инвентаре — он встанет на своё место.", 14, Hud.C_GOOD)
		gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_child(gl)
	if Crafting.SMELT.has(id):
		detail.add_child(hud._stat_row("В печи", Items.item_name(Crafting.SMELT[id])))
	if it.has("seed") and Farm.CROPS.has(String(it["seed"])):
		var cd: Dictionary = Farm.CROPS[String(it["seed"])]
		var best := "spring"
		for sn in Farm.SEASONS:
			if float(cd["season"][sn]) > float(cd["season"][best]):
				best = sn
		detail.add_child(hud._stat_row("Созревает", "≈%d мин в хороших условиях" % roundi(float(cd["grow"]) / 60.0)))
		detail.add_child(hud._stat_row("Удобно", "%d…%d °C, лучший сезон — %s" % [int(cd["temp"][0]), int(cd["temp"][1]), String(Farm.SEASON_NAMES[best]).to_lower()]))
		detail.add_child(hud._stat_row("Пьёт", ["мало", "умеренно", "много"][clampi(int((float(cd["drink"]) - 0.6) / 0.4), 0, 2)]))
	if it.has("fert"):
		detail.add_child(hud._stat_row("Плодородие", "+%d%% грядке" % roundi(float(it["fert"]) * 100.0)))
	if Farm.ORGANIC.has(id):
		detail.add_child(hud._stat_row("В компостер", "%d орг. (нужно %d на порцию)" % [int(Farm.ORGANIC[id]), Farm.COMPOST_NEED]))
	detail.add_child(hud._stat_row("В стопке", "%d / %d" % [int(s["n"]), Items.stack_of(id)]))
	if it.has("price"):
		detail.add_child(hud._stat_row("Продать торговцу", "%d" % Items.sell_price_of(id, int(s["n"]))))
		if Items.sell_lot(id) > 1:
			detail.add_child(hud._stat_row("Принимают партиями", "по %d шт" % Items.sell_lot(id)))
	if it.has("deploy") or it.has("build") or id == "hammer":
		var htxt := "Положите на пояс, выберите клавишей 1–6 и нажмите ЛКМ, чтобы поставить. R — повернуть."
		match id:
			"building_plan":
				htxt = "Возьмите в руки: ПКМ — выбор детали, ЛКМ — поставить, R — повернуть лестницу."
			"hammer":
				htxt = "Возьмите в руки: ЛКМ по постройке — ремонт, ПКМ — улучшить, повернуть или снести."
			"door_wood":
				htxt = "Возьмите в руки и наведите на дверной проём. ЛКМ — поставить, E — открыть или закрыть."
			"wall_spikes":
				htxt = "Возьмите в руки и наведите на землю. R — повернуть, ЛКМ — поставить. Сквозь колья можно пройти, но медленно и с ранами. Киянка — ремонт и «Повернуть»."
			"lock":
				htxt = "Возьмите в руки и нажмите ЛКМ по своей двери — открывать её сможете только вы."
			"wall_lamp":
				htxt = "Возьмите в руки и наведите на стену дома или отвесную скалу — светильник вешается только на стену. ЛКМ — повесить, E — заправить маслом и зажечь."
		var hint: Label = hud._label(htxt, 14, Hud.C_GOOD)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_child(hint)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 8)
	detail.add_child(bh)
	if id == "raw_fish" and sel_key != "cont":
		bh.add_child(hud._button("Разделать", _butcher_sel, 15, "Primary"))
	if it.has("use"):
		bh.add_child(hud._button("Съесть" if float(it.get("raw", 0.0)) > 0.0 else "Использовать", _use_sel, 15, "" if id == "raw_fish" else "Primary"))
	if it.has("wear"):
		bh.add_child(hud._button("Снять" if sel_key == "wear" else "Надеть", quick_move.bind(sel_key, sel_i), 15, "Primary"))
	if not Player.repair_cost(s).is_empty():
		var why: String = game.player.repair_blocker(s, game.workbench_level())
		var rb: Button = hud._button("Починить", _repair_sel, 15, "Primary" if why == "" else "")
		rb.disabled = why != ""
		rb.tooltip_text = why if why != "" else "Восстановить прочность полностью"
		bh.add_child(rb)
	if int(s["n"]) > 1:
		bh.add_child(hud._button("Разделить", _split_sel, 15))
	bh.add_child(hud._button("Выбросить", _drop_sel, 15))

## Модули на оружии в карточке: каждое место — значок, название и кнопка «Снять»
func _att_rows(s: Dictionary, id: String) -> void:
	var slots: Array = []
	for aid in Items.ATTACH:
		var sl := String(Items.ATTACH[aid]["slot"])
		if Items.can_attach(id, String(aid)) and not slots.has(sl):
			slots.append(sl)
	if slots.is_empty():
		return
	detail.add_child(hud._label("МОДУЛИ", 13, Hud.C_DIM, hud.f_bold))
	var att := Items.att_of(s)
	for sl in slots:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var aid := String(att.get(sl, ""))
		if aid != "":
			row.add_child(Icons.rect(aid, 30))
		else:
			var ph := Control.new()
			ph.custom_minimum_size = Vector2(30, 30)
			row.add_child(ph)
		var l: Label = hud._label("%s: %s" % [Items.ATT_SLOT_NAMES[sl], Items.item_name(aid) if aid != "" else "пусто"], 14, Hud.C_TEXT if aid != "" else Hud.C_DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
		if aid != "" and sel_key != "cont":
			row.add_child(hud._button("Снять", _detach_sel.bind(String(sl)), 13))
		detail.add_child(row)

func _detach_sel(slot: String) -> void:
	var a: Array = arr(sel_key)
	if sel_i < 0 or sel_i >= a.size() or a[sel_i] == null:
		return
	game.player.detach(a, sel_i, slot)
	game.sfx.play("click", 0.5)
	refresh()

func _kind_name(id: String) -> String:
	var it: Dictionary = Items.ITEMS.get(id, {})
	if it.get("att", false):
		return "Модуль для оружия"
	if it.get("tool", false):
		return "Инструмент"
	if it.get("weapon", false):
		return "Оружие"
	if it.has("wear"):
		return "Одежда"
	if it.has("use"):
		return "Расходник"
	if it.get("ammo", false):
		return "Боеприпасы"
	if it.has("deploy") or it.has("build"):
		return "Постройка"
	if it.has("seed"):
		return "Семена"
	if it.has("fert"):
		return "Удобрение"
	if it.has("bucket"):
		return "Инструмент фермера"
	if id == "scrap":
		return "Валюта"
	if int(it.get("stack", 1)) >= 1000:
		return "Ресурс"
	return "Компонент"

# ================= операции со слотами =================
func _can_place(key: String, j: int, id: String) -> bool:
	if key == "wear":
		return String(Items.ITEMS.get(id, {}).get("wear", "")) == String(Inv.WEAR_SLOTS[j])
	if key == "cont" and not cont.is_empty() and Deploy.is_cupboard(String(cont.get("kind", ""))) and not Deploy.CUP_RES.has(id):
		return false
	if key == "cont" and not cont.is_empty() and String(cont.get("kind", "")) == "composter" and not Farm.ORGANIC.has(id) and id != "compost":
		return false
	return true

const CUP_REFUSE := "В шкаф строителя кладут только дерево, камень и металл"
const COMPOST_REFUSE := "В компостер кладут остатки еды: ягоды, грибы, фрукты, урожай, рыбу и мясо"

func _refuse_msg() -> String:
	return COMPOST_REFUSE if String(cont.get("kind", "")) == "composter" else CUP_REFUSE

## Перенос n штук из ячейки (fk, i) в (tk, j): в пустую, в такую же стопку или обмен местами
func move(fk: String, i: int, tk: String, j: int, n: int) -> bool:
	var A: Array = arr(fk)
	var B: Array = arr(tk)
	if i < 0 or j < 0 or i >= A.size() or j >= B.size():
		return false
	var src = A[i]
	if src == null or (fk == tk and i == j):
		return false
	n = clampi(n, 1, int(src["n"]))
	if not _can_place(tk, j, src["id"]):
		if tk == "cont":
			hud.message(_refuse_msg(), "warn")
		return false
	var dst = B[j]
	# модуль, брошенный на оружие в инвентаре, ставится на него
	if dst != null and Items.is_att(String(src["id"])) and tk != "cont" and Items.WEAPONS.has(String(dst["id"])) \
			and Items.can_attach(String(dst["id"]), String(src["id"])):
		var err: String = game.player.attach(A, i, B, j)
		if err != "":
			hud.message(err, "warn")
			return false
		hud.message("Установлено: %s → %s" % [Items.item_name(String(src["id"])), Items.item_name(String(dst["id"]))], "good")
		sel_key = tk
		sel_i = j
		_after_change(fk == "cont")
		return true
	if dst == null:
		if n >= int(src["n"]):
			B[j] = src
			A[i] = null
		else:
			B[j] = Inv.new_stack(src["id"], n)
			src["n"] = int(src["n"]) - n
	elif dst["id"] == src["id"] and Items.stack_of(src["id"]) > 1:
		var k := mini(n, Items.stack_of(src["id"]) - int(dst["n"]))
		if k <= 0:
			return false
		dst["n"] = int(dst["n"]) + k
		src["n"] = int(src["n"]) - k
		if int(src["n"]) <= 0:
			A[i] = null
	else:
		if n < int(src["n"]) or not _can_place(fk, i, dst["id"]):
			return false
		B[j] = src
		A[i] = dst
	if sel_key == fk and sel_i == i:
		sel_key = tk
		sel_i = j
	_after_change(fk == "cont" or tk == "cont")
	return true

func _after_change(cont_touched: bool) -> void:
	game.sfx.play("click", 0.5)
	if cont_touched and not cont.is_empty():
		game.net_container_edit(cont)
	if cont_touched and not cont.is_empty() and cont.get("type", "") == "container":
		cont["empty"] = false
		game.on_container_changed(cont)
		if not game.world.interactables.has(cont):
			cont = {}
			widgets.erase("cont")
			if sel_key == "cont":
				sel_key = ""
	game.player.changed()

## ПКМ: из ящика — себе; себе — в открытый ящик; одежду — надеть/снять; иначе пояс ↔ инвентарь
func quick_move(key: String, i: int) -> void:
	var A: Array = arr(key)
	if i < 0 or i >= A.size() or A[i] == null:
		return
	var s: Dictionary = A[i]
	var p = game.player
	var it: Dictionary = Items.ITEMS.get(s["id"], {})
	if key == "cont":
		A[i] = null
		var left: int = p.give_stack(s)
		if left > 0:
			s["n"] = left
			A[i] = s
			hud.message("Нет места в инвентаре", "warn")
		else:
			hud.pickup(s["id"], int(s["n"]))
		_after_change(true)
		return
	if key == "wear":
		for other in ["main", "belt"]:
			var B: Array = arr(other)
			var j := B.find(null)
			if j >= 0:
				move(key, i, other, j, 1)
				return
		hud.message("Нет места в инвентаре", "warn")
		return
	if not cont.is_empty():
		if not _can_place("cont", 0, String(s["id"])):
			hud.message(_refuse_msg(), "warn")
			return
		var left2 := Inv.add_stack(cont["items"], s)
		if left2 >= int(s["n"]):
			hud.message("В «%s» нет места" % String(cont["name"]), "warn")
			return
		if left2 <= 0:
			A[i] = null
		else:
			s["n"] = left2
		_after_change(true)
		return
	if it.has("wear"):
		move(key, i, "wear", Inv.WEAR_SLOTS.find(it["wear"]), 1)
		return
	var B2: Array = arr("belt" if key == "main" else "main")
	if Items.stack_of(s["id"]) > 1:
		var left3 := Inv.add(B2, s["id"], int(s["n"]))
		if left3 >= int(s["n"]):
			return
		if left3 <= 0:
			A[i] = null
		else:
			s["n"] = left3
	else:
		var j2 := B2.find(null)
		if j2 < 0:
			return
		B2[j2] = s
		A[i] = null
	_after_change(false)

func take_all() -> void:
	if cont.is_empty():
		return
	var items: Array = cont["items"]
	var got := false
	for i in items.size():
		if items[i] == null:
			continue
		var s: Dictionary = items[i]
		items[i] = null
		var left: int = game.player.give_stack(s)
		if left > 0:
			s["n"] = left
			items[i] = s
		else:
			hud.pickup(s["id"], int(s["n"]))
			got = true
	if got:
		game.sfx.play("pickup")
	_after_change(true)
	if not Inv.is_empty(items) and not cont.is_empty():
		hud.message("Не всё поместилось в инвентарь", "warn")

func _drop_items(key: String, i: int, n: int) -> void:
	var A: Array = arr(key)
	if i < 0 or i >= A.size() or A[i] == null:
		return
	var s: Dictionary = A[i]
	n = clampi(n, 1, int(s["n"]))
	var st: Dictionary = s.duplicate()
	st["n"] = n
	if n >= int(s["n"]):
		A[i] = null
	else:
		s["n"] = int(s["n"]) - n
	var p = game.player
	game.drop_bag(p.position + p.forward() * 1.2, [st], "Выброшенные вещи")
	hud.message("Выброшено: %s ×%d" % [Items.item_name(st["id"]), n], "info")
	if sel_key == key and sel_i == i and A[i] == null:
		sel_key = ""
	_after_change(key == "cont")

func _use_sel() -> void:
	game.player.use_slot(arr(sel_key), sel_i)

## Разделать рыбу из выбранной ячейки (филе и жир — в инвентарь)
func _butcher_sel() -> void:
	var a: Array = arr(sel_key)
	if sel_i < 0 or sel_i >= a.size():
		return
	game.player.butcher_fish(a, sel_i)
	if sel_i < a.size() and a[sel_i] == null:
		sel_key = ""
		sel_i = -1
	refresh()

func _repair_sel() -> void:
	var a: Array = arr(sel_key)
	if sel_i < 0 or sel_i >= a.size():
		return
	if game.player.repair_slot(a, sel_i, game.workbench_level()):
		hud.message("Починено: %s" % Items.item_name(String(a[sel_i]["id"])), "good")
	refresh()

func _split_sel() -> void:
	var A: Array = arr(sel_key)
	var s = A[sel_i] if sel_i >= 0 and sel_i < A.size() else null
	if s == null or int(s["n"]) < 2:
		return
	var j := A.find(null)
	if j < 0:
		hud.message("Нет свободной ячейки рядом", "warn")
		return
	move(sel_key, sel_i, sel_key, j, int(s["n"]) / 2)

func _drop_sel() -> void:
	var A: Array = arr(sel_key)
	if sel_i >= 0 and sel_i < A.size() and A[sel_i] != null:
		_drop_items(sel_key, sel_i, int(A[sel_i]["n"]))

func _sort() -> void:
	Inv.sort(game.player.main)
	sel_key = ""
	_after_change(false)

func _toggle_fire() -> void:
	if Deploy.burns(String(cont.get("kind", ""))):
		game.set_furnace_lit(cont, not cont.get("lit", false))
		refresh()

func _pickup_cont() -> void:
	if cont.get("type", "") == "deploy":
		var d := cont
		game.pickup_deploy(d)
		if not game.deploys.has(d):
			cont = {}
			widgets.erase("cont")
			refresh()

func _slot_input(ev: InputEvent, key: String, i: int) -> void:
	var mb := ev as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.double_click:
			var A: Array = arr(key)
			if i < A.size() and A[i] != null and Items.ITEMS.get(A[i]["id"], {}).has("use") and key != "cont":
				game.player.use_slot(A, i)
			else:
				quick_move(key, i)
			return
		sel_key = key
		sel_i = i
		refresh()
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		quick_move(key, i)

func _drag(_at: Vector2, key: String, i: int, w: Control) -> Variant:
	var A: Array = arr(key)
	if i >= A.size() or A[i] == null:
		return null
	var s: Dictionary = A[i]
	var n := int(s["n"])
	if Input.is_key_pressed(KEY_SHIFT) and n > 1:
		n = int(ceil(n / 2.0))
	elif Input.is_key_pressed(KEY_CTRL):
		n = 1
	var pv := Control.new()
	var ic := Icons.rect(s["id"], 60)
	ic.position = Vector2(-30, -30)
	ic.size = Vector2(60, 60)
	pv.add_child(ic)
	if n > 1:
		var l: Label = hud._label("×%d" % n, 15, Hud.C_TEXT, hud.f_bold, true)
		l.position = Vector2(4, 12)
		pv.add_child(l)
	pv.modulate.a = 0.92
	w.set_drag_preview(pv)
	return {"inv": true, "from": key, "i": i, "n": n}

func _valid_data(data) -> bool:
	if typeof(data) != TYPE_DICTIONARY or not (data as Dictionary).has("inv"):
		return false
	var A: Array = arr(data["from"])
	return int(data["i"]) < A.size() and A[int(data["i"])] != null

func _can_drop(_at: Vector2, data, key: String, i: int) -> bool:
	if not _valid_data(data):
		return false
	var A: Array = arr(data["from"])
	return _can_place(key, i, A[int(data["i"])]["id"])

func _drop(_at: Vector2, data, key: String, i: int) -> void:
	if _valid_data(data):
		move(data["from"], int(data["i"]), key, i, int(data["n"]))

func _can_drop_out(_at: Vector2, data) -> bool:
	return _valid_data(data)

func _drop_out(_at: Vector2, data) -> void:
	if _valid_data(data):
		_drop_items(data["from"], int(data["i"]), int(data["n"]))

# ================= крафт =================
func _build_craft() -> void:
	craft_screen = hud._screen("craft", 0.6)
	var vb: VBoxContainer = hud._window(craft_screen, "Крафт", Vector2(1240, 0), true)
	var head: HBoxContainer = vb.get_node("Head")
	var chip := PanelContainer.new()
	chip.theme_type_variation = "Chip"
	wb_lbl = hud._label("", 15, Hud.C_TEXT, hud.f_bold)
	chip.add_child(wb_lbl)
	head.add_child(chip)
	head.move_child(chip, head.get_child_count() - 2)
	var inv_b: Button = hud._button("Инвентарь  [Tab]", open_inv_from_craft, 14)
	head.add_child(inv_b)
	head.move_child(inv_b, head.get_child_count() - 2)
	for m in [["craft", "Крафт", "stone_hatchet"], ["tech", "Изучение", "workbench1"]]:
		var mb: Button = hud._button(m[1], set_craft_mode.bind(m[0]), 15)
		mb.theme_type_variation = "MenuItem"
		mb.add_theme_font_override("font", hud.f_bold)
		Icons.set_button(mb, m[2], 22)
		head.add_child(mb)
		head.move_child(mb, 1 + mode_btns.size())
		mode_btns[m[0]] = mb
	_build_tech(vb)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	vb.add_child(body)
	craft_body = body
	var cats := VBoxContainer.new()
	cats.add_theme_constant_override("separation", 4)
	cats.custom_minimum_size = Vector2(200, 0)
	body.add_child(cats)
	for c in Crafting.CATS:
		var b: Button = hud._button(c[1], _set_cat.bind(c[0]), 16)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(200, 46)
		b.theme_type_variation = "MenuItem"
		b.add_theme_font_override("font", hud.f_bold)
		b.add_theme_font_size_override("font_size", 16)
		Icons.set_button(b, CAT_ICONS.get(c[0], "chest"), 26)
		cats.add_child(b)
		cat_btns[c[0]] = b
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(560, 560)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sc)
	rec_grid = GridContainer.new()
	rec_grid.columns = 6
	rec_grid.add_theme_constant_override("h_separation", 8)
	rec_grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(rec_grid)
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	card.custom_minimum_size = Vector2(420, 560)
	body.add_child(card)
	rec_detail = VBoxContainer.new()
	rec_detail.add_theme_constant_override("separation", 10)
	card.add_child(rec_detail)
	vb.add_child(hud._sep())
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 12)
	vb.add_child(qrow)
	var ql: Label = hud._label("ОЧЕРЕДЬ", 13, Hud.C_DIM, hud.f_bold)
	ql.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	qrow.add_child(ql)
	queue_box = HBoxContainer.new()
	queue_box.add_theme_constant_override("separation", 8)
	queue_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_box.custom_minimum_size = Vector2(0, 64)
	qrow.add_child(queue_box)
	var qh: Label = hud._label("Клик по заданию — отмена, ресурсы вернутся", 13, Hud.C_DIM)
	qh.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	qrow.add_child(qh)

func set_craft_mode(m: String) -> void:
	craft_mode = m
	if m == "tech":
		tech_level = clampi(game.workbench_level(), 1, 2)
	refresh_craft()

func open_craft(wb_dep: Dictionary = {}) -> void:
	craft_wb_dep = wb_dep
	if wb_dep.is_empty():
		craft_mode = "craft"
	craft_n = 1
	_queue_sig = ""
	hud.open_panel("craft")
	refresh_craft()

func open_inv_from_craft() -> void:
	open(cont if not cont.is_empty() and game.world.interactables.has(cont) else {})

func _set_cat(c: String) -> void:
	cat = c
	refresh_craft()

## 0.32: переход к рецепту детали из списка «Нужно» (категория переключается, если рецепт в другой)
func jump_recipe(rid: String) -> void:
	if not Crafting.RECIPES.has(rid):
		return
	if cat != "all" and String(Crafting.RECIPES[rid]["cat"]) != cat:
		cat = String(Crafting.RECIPES[rid]["cat"])
	select_recipe(rid)

func select_recipe(rid: String) -> void:
	if sel_recipe != rid:
		craft_n = 1
	sel_recipe = rid
	refresh_craft()

func refresh_craft() -> void:
	if game.player == null or craft_screen == null or not craft_screen.visible:
		return
	var p = game.player
	var wb: int = game.workbench_level()
	wb_lbl.text = "Верстак рядом: ур. %d" % wb if wb > 0 else "Верстака рядом нет"
	wb_lbl.add_theme_color_override("font_color", Hud.C_GOOD if wb > 0 else Hud.C_DIM)
	for k in mode_btns:
		(mode_btns[k] as Button).add_theme_color_override("font_color", Hud.C_ACC if k == craft_mode else Hud.C_TEXT)
	craft_body.visible = craft_mode == "craft"
	tech_body.visible = craft_mode == "tech"
	if craft_mode == "tech":
		_refresh_tech(p, wb)
		_queue_sig = ""
		tick_ui()
		return
	for k in cat_btns:
		var b: Button = cat_btns[k]
		b.add_theme_color_override("font_color", Hud.C_ACC if k == cat else Hud.C_TEXT)
	for c in rec_grid.get_children():
		rec_grid.remove_child(c)
		c.queue_free()
	var list := Crafting.list(cat)
	if not list.has(sel_recipe) and not list.is_empty():
		sel_recipe = list[0]
	for rid in list:
		rec_grid.add_child(_recipe_tile(rid, p, wb))
	_refresh_recipe(p, wb)
	_queue_sig = ""
	tick_ui()

func _recipe_tile(rid: String, p, wb: int) -> Button:
	var r: Dictionary = Crafting.RECIPES[rid]
	var b := Button.new()
	b.theme_type_variation = "SlotActive" if rid == sel_recipe else "Slot"
	b.custom_minimum_size = Vector2(86, 86)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(select_recipe.bind(rid))
	b.tooltip_text = Items.item_name(Crafting.out_id(rid))
	var ic := Icons.rect(Crafting.out_id(rid), 62)
	ic.position = Vector2(12, 10)
	ic.size = Vector2(62, 62)
	b.add_child(ic)
	var known := Crafting.known(p, rid)
	var can := known and wb >= int(r["wb"]) and Crafting.max_craftable(p, rid) >= 1
	if not known:
		ic.modulate = Color(1, 1, 1, 0.35)
		var t: Label = hud._label("ЧЕРТЁЖ", 10, Hud.C_WARN, hud.f_bold, true)
		t.position = Vector2(6, 66)
		b.add_child(t)
	elif can:
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", hud._sb(Hud.C_GOOD, 5, Color.TRANSPARENT, 0, 0))
		dot.position = Vector2(70, 8)
		dot.size = Vector2(9, 9)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dot)
	else:
		ic.modulate = Color(1, 1, 1, 0.6)
	if int(r["wb"]) > 0:
		var wl: Label = hud._label("ур.%d" % int(r["wb"]), 10, Hud.C_GOOD if wb >= int(r["wb"]) else Hud.C_DIM, hud.f_bold, true)
		wl.position = Vector2(6, 4)
		b.add_child(wl)
	if int(r["out"]) > 1:
		var ol: Label = hud._label("×%d" % int(r["out"]), 12, Hud.C_TEXT, hud.f_bold, true)
		ol.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ol.position = Vector2(30, 64)
		ol.size = Vector2(50, 18)
		b.add_child(ol)
	return b

func _refresh_recipe(p, wb: int) -> void:
	for c in rec_detail.get_children():
		rec_detail.remove_child(c)
		c.queue_free()
	if not Crafting.RECIPES.has(sel_recipe):
		return
	var rid := sel_recipe
	var r: Dictionary = Crafting.RECIPES[rid]
	var it: Dictionary = Items.ITEMS.get(Crafting.out_id(rid), {})
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	rec_detail.add_child(head)
	head.add_child(Icons.rect(Crafting.out_id(rid), 96))
	var hv := VBoxContainer.new()
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	var nm: Label = hud._label(Items.item_name(Crafting.out_id(rid)) + ("  ×%d" % int(r["out"]) if int(r["out"]) > 1 else ""), 22, Hud.C_TEXT, hud.f_title)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hv.add_child(nm)
	hv.add_child(hud._label("%s  ·  %d с" % [_kind_name(Crafting.out_id(rid)), int(r["time"])], 14, Hud.C_ACC, hud.f_bold))
	var dl: Label = hud._label(String(it.get("desc", "")), 14, Hud.C_DIM)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rec_detail.add_child(dl)
	if int(r["wb"]) > 0:
		var ok := wb >= int(r["wb"])
		rec_detail.add_child(hud._label(("✓ " if ok else "✕ ") + "Верстак ур. %d рядом" % int(r["wb"]), 15, Hud.C_GOOD if ok else Hud.C_WARN, hud.f_bold))
	if bool(r.get("fire", false)):
		var fok := Crafting.near_fire(p)
		rec_detail.add_child(hud._label(("✓ " if fok else "✕ ") + "Горящий костёр или печь рядом", 15, Hud.C_GOOD if fok else Hud.C_WARN, hud.f_bold))
	rec_detail.add_child(hud._sep())
	rec_detail.add_child(hud._label("НУЖНО", 13, Hud.C_DIM, hud.f_bold))
	var known := Crafting.known(p, rid)
	var n := craft_n if known else 1
	var cost: Dictionary = r["cost"]
	# длинные рецепты (пикап, двигатель) — плотнее, чтобы карточка не вылезала за окно
	var dense := cost.size() > 5
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 2 if dense else 10)
	rec_detail.add_child(cbox)
	if dense:
		dl.max_lines_visible = 3
	for id in cost:
		var need: int = int(cost[id]) * n
		var have: int = p.count(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.add_child(Icons.rect(id, 24 if dense else 30))
		var l: Label = hud._label(Items.item_name(id), 15, Hud.C_TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
		var v: Label = hud._label("%d / %d" % [have, need], 15, Hud.C_GOOD if have >= need else Hud.C_WARN, hud.f_bold)
		v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(v)
		# 0.32: деталь можно сделать — кнопка ведёт к её рецепту; если нет — подсказка, что её надо найти
		var sub := Crafting.recipe_for(String(id))
		if sub != "" and sub != rid:
			var jb: Button = hud._button("›", jump_recipe.bind(sub), 18)
			jb.custom_minimum_size = Vector2(34, 30)
			jb.focus_mode = Control.FOCUS_NONE
			jb.tooltip_text = "Рецепт: " + Items.item_name(String(id))
			row.add_child(jb)
		elif sub == "" and Items.COMPONENTS.has(String(id)):
			var fl: Label = hud._label("найти", 12, Hud.C_DIM, hud.f_bold)
			fl.tooltip_text = "Не крафтится: ищите в ящиках или купите у торговца"
			fl.mouse_filter = Control.MOUSE_FILTER_STOP
			fl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(fl)
		cbox.add_child(row)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rec_detail.add_child(spacer)
	if not known:
		var rb := Crafting.research_blocker(p, rid, wb)
		var tl := Crafting.tech_level_of(rid)
		var info: Label = hud._label("Чертёж не изучен. Разберите образец у верстака (образец + %d компонентов)%s." % [int(r["bp"]), (" или откройте его во вкладке «Изучение» → Верстак ур. %d" % tl) if tl > 0 else ""], 14, Hud.C_DIM)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rec_detail.add_child(info)
		var b: Button = hud._button("Изучить за %d ⚙" % int(r["bp"]), _research, 18, "Primary")
		b.disabled = rb != ""
		rec_detail.add_child(b)
		if rb != "":
			rec_detail.add_child(hud._label(rb, 14, Hud.C_WARN, hud.f_bold))
	else:
		var amt := HBoxContainer.new()
		amt.add_theme_constant_override("separation", 6)
		rec_detail.add_child(amt)
		amt.add_child(hud._label("Количество", 15, Hud.C_DIM))
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		amt.add_child(sp)
		var minus: Button = hud._button("−", _add_n.bind(-1), 18)
		minus.custom_minimum_size = Vector2(40, 36)
		amt.add_child(minus)
		var nl: Label = hud._label(str(craft_n), 20, Hud.C_TEXT, hud.f_title)
		nl.custom_minimum_size = Vector2(44, 0)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		amt.add_child(nl)
		var plus: Button = hud._button("+", _add_n.bind(1), 18)
		plus.custom_minimum_size = Vector2(40, 36)
		amt.add_child(plus)
		var mx: Button = hud._button("Макс", _set_max, 14)
		amt.add_child(mx)
		var bl := Crafting.blocker(p, rid, craft_n, wb)
		var cb: Button = hud._button("Создать" + (" ×%d" % craft_n if craft_n > 1 else ""), _craft, 20, "Primary")
		cb.disabled = bl != ""
		rec_detail.add_child(cb)
		if bl != "":
			rec_detail.add_child(hud._label(bl, 14, Hud.C_WARN, hud.f_bold))
	if not craft_wb_dep.is_empty() and game.deploys.has(craft_wb_dep):
		rec_detail.add_child(hud._button("Подобрать верстак", _pickup_wb, 14))

# ================= ветка изучений =================
func _build_tech(vb: VBoxContainer) -> void:
	tech_body = HBoxContainer.new()
	tech_body.add_theme_constant_override("separation", 18)
	tech_body.visible = false
	vb.add_child(tech_body)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	left.custom_minimum_size = Vector2(180, 0)
	tech_body.add_child(left)
	for lvl in [1, 2]:
		var b: Button = hud._button("Верстак ур. %d" % lvl, _set_tech_level.bind(lvl), 16)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(180, 46)
		b.theme_type_variation = "MenuItem"
		b.add_theme_font_override("font", hud.f_bold)
		Icons.set_button(b, "workbench%d" % lvl, 26)
		left.add_child(b)
		tech_lvl_btns[lvl] = b
	var hint: Label = hud._label("Чертежи открываются за компоненты прямо у верстака, без образца. Сначала — предыдущие узлы ветки.\n\nОбразец предмета по-прежнему можно разобрать во вкладке «Крафт» — это дешевле.", 13, Hud.C_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(180, 0)
	left.add_child(hud._gap(10))
	left.add_child(hint)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "Card"
	frame.custom_minimum_size = Vector2(680, 560)
	tech_body.add_child(frame)
	tech_canvas = Control.new()
	tech_canvas.custom_minimum_size = Vector2(660, 540)
	tech_canvas.clip_contents = true
	tech_canvas.draw.connect(_draw_tech_lines)
	frame.add_child(tech_canvas)
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	card.custom_minimum_size = Vector2(330, 560)
	tech_body.add_child(card)
	tech_detail = VBoxContainer.new()
	tech_detail.add_theme_constant_override("separation", 10)
	card.add_child(tech_detail)

func _set_tech_level(lvl: int) -> void:
	tech_level = lvl
	tech_sel = ""
	refresh_craft()

## Позиция узла в окне ветки; корень (верстак) — колонка 0
func _tech_pos(col: float, row: float) -> Vector2:
	var cols := 0.0
	var rows := 0.0
	for n in Crafting.TECH[tech_level]:
		cols = maxf(cols, float(n[3]))
		rows = maxf(rows, float(n[4]))
	var area := tech_canvas.custom_minimum_size - Vector2(24, 24)
	var dx := minf(TDX, (area.x - TN) / maxf(1.0, cols))
	var dy := minf(TDY, (area.y - TN) / maxf(1.0, rows))
	var off := (tech_canvas.custom_minimum_size - Vector2(cols * dx + TN, rows * dy + TN)) / 2.0
	return off + Vector2(col * dx, row * dy)

func _tech_known(rid: String) -> bool:
	return game.player != null and Crafting.known(game.player, rid)

func _draw_tech_lines() -> void:
	if game.player == null:
		return
	var root := _tech_pos(0, Crafting.TECH_ROOT_ROW[tech_level]) + Vector2(TN, TN) / 2.0
	for n in Crafting.TECH[tech_level]:
		var to := _tech_pos(n[3], n[4]) + Vector2(TN, TN) / 2.0
		var froms: Array = []
		if (n[2] as Array).is_empty():
			froms.append([root, true])
		else:
			for req in n[2]:
				var rn := Crafting.tech_node(tech_level, String(req))
				froms.append([_tech_pos(rn[3], rn[4]) + Vector2(TN, TN) / 2.0, _tech_known(String(req))])
		for f in froms:
			var a: Vector2 = f[0]
			var lit: bool = f[1]
			var col := Hud.C_GOOD if _tech_known(n[0]) else (Hud.C_ACC if lit else Color(1, 1, 1, 0.16))
			var mx := a.x + TN * 0.5 + (to.x - a.x - TN) * 0.5 if absf(a.y - to.y) > 1.0 else (a.x + to.x) / 2.0
			var pts := PackedVector2Array([a, Vector2(mx, a.y), Vector2(mx, to.y), to])
			tech_canvas.draw_polyline(pts, col, 3.0 if lit else 2.0, true)

func _refresh_tech(p, wb: int) -> void:
	for k in tech_lvl_btns:
		(tech_lvl_btns[k] as Button).add_theme_color_override("font_color", Hud.C_ACC if k == tech_level else Hud.C_TEXT)
	for c in tech_canvas.get_children():
		tech_canvas.remove_child(c)
		c.queue_free()
	var nodes: Array = Crafting.TECH[tech_level]
	if tech_sel == "" or Crafting.tech_node(tech_level, tech_sel).is_empty():
		tech_sel = ""
		for n in nodes:
			if Crafting.tech_blocker(p, tech_level, n[0], 99).begins_with("Не хватает") or Crafting.tech_blocker(p, tech_level, n[0], 99) == "":
				tech_sel = n[0]
				break
		if tech_sel == "":
			tech_sel = nodes[0][0]
	# корень — сам верстак
	var rb := Panel.new()
	rb.add_theme_stylebox_override("panel", hud._sb(Color(Hud.C_GOOD, 0.14) if wb >= tech_level else Color(1, 1, 1, 0.04), 12, Hud.C_GOOD if wb >= tech_level else Hud.C_FAINT, 2, 0))
	rb.position = _tech_pos(0, Crafting.TECH_ROOT_ROW[tech_level])
	rb.size = Vector2(TN, TN)
	rb.tooltip_text = "Верстак ур. %d — %s" % [tech_level, "рядом" if wb >= tech_level else "нужно стоять рядом"]
	var ric := Icons.rect("workbench%d" % tech_level, TN - 20)
	ric.position = Vector2(10, 10)
	ric.size = Vector2(TN - 20, TN - 20)
	ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rb.add_child(ric)
	tech_canvas.add_child(rb)
	for n in nodes:
		var rid: String = n[0]
		var known := Crafting.known(p, rid)
		var bl := Crafting.tech_blocker(p, tech_level, rid, wb)
		var reqs_ok := true
		for req in n[2]:
			if not Crafting.known(p, String(req)):
				reqs_ok = false
		var b := Button.new()
		b.theme_type_variation = "SlotActive" if rid == tech_sel else "Slot"
		b.position = _tech_pos(n[3], n[4])
		b.size = Vector2(TN, TN)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = Items.item_name(rid)
		b.pressed.connect(_select_tech.bind(rid))
		var ic := Icons.rect(rid, TN - 26)
		ic.position = Vector2(13, 8)
		ic.size = Vector2(TN - 26, TN - 26)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.modulate = Color.WHITE if known else (Color(1, 1, 1, 0.85) if reqs_ok else Color(1, 1, 1, 0.3))
		b.add_child(ic)
		var tl: Label
		if known:
			tl = hud._label("✓ ИЗУЧЕНО", 10, Hud.C_GOOD, hud.f_bold, true)
		else:
			tl = hud._label("%d ⚙" % int(n[1]), 12, Hud.C_ACC if bl == "" else (Hud.C_TEXT if reqs_ok else Hud.C_DIM), hud.f_bold, true)
		tl.position = Vector2(0, TN - 20)
		tl.size = Vector2(TN, 16)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tl)
		if bl == "":
			var dot := Panel.new()
			dot.add_theme_stylebox_override("panel", hud._sb(Hud.C_ACC, 5, Color.TRANSPARENT, 0, 0))
			dot.position = Vector2(TN - 15, 6)
			dot.size = Vector2(9, 9)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(dot)
		tech_canvas.add_child(b)
	tech_canvas.queue_redraw()
	_refresh_tech_detail(p, wb)

func _select_tech(rid: String) -> void:
	tech_sel = rid
	refresh_craft()

func _refresh_tech_detail(p, wb: int) -> void:
	for c in tech_detail.get_children():
		tech_detail.remove_child(c)
		c.queue_free()
	var n := Crafting.tech_node(tech_level, tech_sel)
	if n.is_empty():
		return
	var rid: String = n[0]
	var r: Dictionary = Crafting.RECIPES[rid]
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	tech_detail.add_child(head)
	head.add_child(Icons.rect(Crafting.out_id(rid), 96))
	var hv := VBoxContainer.new()
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	var nm: Label = hud._label(Items.item_name(rid), 22, Hud.C_TEXT, hud.f_title)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hv.add_child(nm)
	hv.add_child(hud._label("Чертёж  ·  %s" % _kind_name(rid), 14, Hud.C_ACC, hud.f_bold))
	var dl: Label = hud._label(String(Items.ITEMS.get(rid, {}).get("desc", "")), 14, Hud.C_DIM)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tech_detail.add_child(dl)
	tech_detail.add_child(hud._sep())
	tech_detail.add_child(hud._label("ПОСЛЕ ИЗУЧЕНИЯ КРАФТ ИЗ", 13, Hud.C_DIM, hud.f_bold))
	var cost: Dictionary = r["cost"]
	for id in cost:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.add_child(Icons.rect(id, 26))
		var l: Label = hud._label("%s ×%d" % [Items.item_name(id), int(cost[id])], 14, Hud.C_TEXT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
		tech_detail.add_child(row)
	if int(r["wb"]) > 0:
		tech_detail.add_child(hud._label("Крафт — у верстака ур. %d" % int(r["wb"]), 14, Hud.C_DIM))
	if not (n[2] as Array).is_empty():
		tech_detail.add_child(hud._sep())
		tech_detail.add_child(hud._label("ТРЕБУЕТСЯ", 13, Hud.C_DIM, hud.f_bold))
		for req in n[2]:
			var ok := Crafting.known(p, String(req))
			tech_detail.add_child(hud._label(("✓ " if ok else "✕ ") + Items.item_name(String(req)), 15, Hud.C_GOOD if ok else Hud.C_WARN, hud.f_bold))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tech_detail.add_child(spacer)
	if Crafting.known(p, rid):
		tech_detail.add_child(hud._label("✓ Чертёж изучен", 18, Hud.C_GOOD, hud.f_title))
		var go: Button = hud._button("Перейти к крафту", _goto_recipe.bind(rid), 16)
		tech_detail.add_child(go)
		return
	var have: int = p.count("scrap")
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 10)
	cr.add_child(Icons.rect("scrap", 30))
	var cl: Label = hud._label("Компоненты", 15, Hud.C_TEXT)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cr.add_child(cl)
	var cv: Label = hud._label("%d / %d" % [have, int(n[1])], 15, Hud.C_GOOD if have >= int(n[1]) else Hud.C_WARN, hud.f_bold)
	cv.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cr.add_child(cv)
	tech_detail.add_child(cr)
	var bl := Crafting.tech_blocker(p, tech_level, rid, wb)
	var b: Button = hud._button("Изучить за %d" % int(n[1]), _tech_unlock, 20, "Primary")
	Icons.set_button(b, "scrap", 22)
	b.disabled = bl != ""
	tech_detail.add_child(b)
	if bl != "":
		var bll: Label = hud._label(bl, 14, Hud.C_WARN, hud.f_bold)
		bll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tech_detail.add_child(bll)

func _tech_unlock() -> void:
	if Crafting.tech_unlock(game.player, tech_level, tech_sel, game.workbench_level()):
		game.sfx.play("craft")
		hud.message("Изучен чертёж: %s" % Items.item_name(tech_sel), "good")
		hud.update_hud(0.0)
	refresh_craft()

func _goto_recipe(rid: String) -> void:
	craft_mode = "craft"
	cat = "all"
	sel_recipe = rid
	craft_n = 1
	refresh_craft()

func _add_n(d: int) -> void:
	craft_n = clampi(craft_n + d, 1, 99)
	refresh_craft()

func _set_max() -> void:
	craft_n = clampi(Crafting.max_craftable(game.player, sel_recipe), 1, 99)
	refresh_craft()

func _craft() -> void:
	if Crafting.enqueue(game.player, sel_recipe, craft_n, game.workbench_level()):
		game.sfx.play("click")
		craft_n = 1
	refresh_craft()

func _research() -> void:
	if Crafting.research(game.player, sel_recipe, game.workbench_level()):
		game.sfx.play("craft")
		hud.message("Изучен чертёж: %s" % Items.item_name(sel_recipe), "good")
	refresh_craft()

func _pickup_wb() -> void:
	game.pickup_deploy(craft_wb_dep)
	craft_wb_dep = {}
	refresh_craft()

func _cancel(i: int) -> void:
	Crafting.cancel(game.player, i)
	game.sfx.play("click")
	refresh_craft()

## Очередь в окне крафта: перестраивается при изменении состава, время обновляется каждый кадр
func tick_ui() -> void:
	if craft_screen == null or not craft_screen.visible or game.player == null:
		return
	var q: Array = game.player.queue
	var sig := ""
	for e in q:
		sig += "%s:%d;" % [e["rid"], int(e["left"])]
	if sig != _queue_sig:
		_queue_sig = sig
		for c in queue_box.get_children():
			queue_box.remove_child(c)
			c.queue_free()
		queue_time_lbl = null
		if q.is_empty():
			var l: Label = hud._label("пусто — выберите рецепт и нажмите «Создать»", 14, Hud.C_DIM)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			queue_box.add_child(l)
		for i in q.size():
			var e: Dictionary = q[i]
			var b := Button.new()
			b.theme_type_variation = "SlotActive" if i == 0 else "Slot"
			b.custom_minimum_size = Vector2(64, 64)
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = "%s — отменить" % Items.item_name(Crafting.out_id(String(e["rid"])))
			b.pressed.connect(_cancel.bind(i))
			var ic := Icons.rect(Crafting.out_id(String(e["rid"])), 46)
			ic.position = Vector2(9, 6)
			ic.size = Vector2(46, 46)
			b.add_child(ic)
			var c: Label = hud._label("×%d" % int(e["left"]), 12, Hud.C_TEXT, hud.f_bold, true)
			c.position = Vector2(30, 44)
			c.size = Vector2(30, 16)
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			b.add_child(c)
			if i == 0:
				queue_time_lbl = hud._label("", 12, Hud.C_ACC, hud.f_bold, true)
				queue_time_lbl.position = Vector2(5, 2)
				b.add_child(queue_time_lbl)
			queue_box.add_child(b)
	if queue_time_lbl != null and not q.is_empty():
		queue_time_lbl.text = "%dс" % int(ceil(float(q[0]["t"])))
