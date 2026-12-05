class_name BuildUI
extends RefCounted
## Окна строительства: выбор детали для плана строительства (ПКМ) и меню киянки (ПКМ по постройке).

var hud
var game
var piece_grid: GridContainer
var piece_btns := {}
var ham_title: Label
var ham_icon_box: HBoxContainer
var ham_info: Label
var ham_tiers: VBoxContainer
var ham_actions: HBoxContainer
var target: Dictionary = {}

func _init(h) -> void:
	hud = h
	game = h.game

func build() -> void:
	# выбор детали
	var s: Control = hud._screen("build", 0.45)
	var vb: VBoxContainer = hud._window(s, "План строительства", Vector2(640, 0), true, "building_plan")
	var hint: Label = hud._label("Детали ставятся из соломы. Улучшайте их киянкой: дерево → камень → металл.", 15, Hud.C_DIM)
	vb.add_child(hint)
	piece_grid = GridContainer.new()
	piece_grid.columns = 3
	piece_grid.add_theme_constant_override("h_separation", 10)
	piece_grid.add_theme_constant_override("v_separation", 10)
	vb.add_child(piece_grid)
	for id in Building.MENU:
		var b := Button.new()
		b.custom_minimum_size = Vector2(196, 168)
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "Slot"
		b.tooltip_text = String(Building.PIECES[id]["desc"])
		b.pressed.connect(_pick.bind(id))
		var col := VBoxContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 4)
		b.add_child(col)
		var ic: Control = Icons.rect(String(Building.PIECES[id]["icon"]), 92)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(ic)
		var nl: Label = hud._label(String(Building.PIECES[id]["name"]), 17, Hud.C_TEXT, hud.f_bold)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(nl)
		var cl: Label = hud._label(Building.cost_text(Building.cost(id, "twig")), 14, Hud.C_DIM)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(cl)
		piece_grid.add_child(b)
		piece_btns[id] = b
	# меню киянки
	var s2: Control = hud._screen("hammer", 0.45)
	var vb2: VBoxContainer = hud._window(s2, "Киянка", Vector2(520, 0), true, "hammer")
	ham_title = vb2.get_node("Head/Title") as Label
	ham_icon_box = HBoxContainer.new()
	ham_icon_box.add_theme_constant_override("separation", 14)
	vb2.add_child(ham_icon_box)
	ham_info = hud._label("", 16, Hud.C_TEXT)
	ham_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ham_tiers = VBoxContainer.new()
	ham_tiers.add_theme_constant_override("separation", 8)
	vb2.add_child(ham_tiers)
	vb2.add_child(hud._sep())
	ham_actions = HBoxContainer.new()
	ham_actions.add_theme_constant_override("separation", 8)
	vb2.add_child(ham_actions)

# ---------------- выбор детали ----------------
func open_pieces() -> void:
	var cur := String(game.player.build_piece)
	for id in piece_btns:
		(piece_btns[id] as Button).theme_type_variation = "SlotActive" if id == cur else "Slot"
	hud.open_panel("build")

func _pick(id: String) -> void:
	game.player.build_piece = id
	game.player.place_rot = 0.0
	game.sfx.play("click")
	hud.close_panel()

# ---------------- киянка ----------------
func open_hammer(b: Dictionary) -> void:
	target = b
	_fill_hammer()
	hud.open_panel("hammer")

func _fill_hammer() -> void:
	var b := target
	var piece := String(b["piece"])
	var tier := String(b["tier"])
	var is_door := piece == "door"
	var fixed := not Building.has_tier(piece)
	ham_title.text = Building.piece_name(b)
	for c in ham_icon_box.get_children():
		ham_icon_box.remove_child(c)
		if c != ham_info:
			c.queue_free()
	ham_icon_box.add_child(Icons.rect(String(Building.PIECES[piece]["icon"]), 84))
	ham_icon_box.add_child(ham_info)
	var lines := PackedStringArray()
	if not fixed:
		lines.append("Материал: %s" % Building.tier_name(tier))
	lines.append("Прочность: %d / %d" % [int(ceil(float(b["hp"]))), int(Building.max_hp(piece, tier))])
	if String(b["owner"]) != "" and game.net.mode != "":
		lines.append("Строил: %s" % String(b["owner"]))
	if is_door:
		lines.append("Замок: %s" % (String(b["lock"]) if String(b["lock"]) != "" else "нет"))
	ham_info.text = "\n".join(lines)
	for c in ham_tiers.get_children():
		ham_tiers.remove_child(c)
		c.queue_free()
	for c in ham_actions.get_children():
		ham_actions.remove_child(c)
		c.queue_free()
	if not fixed:
		var cur := Building.TIERS.find(tier)
		var any := false
		for i in range(cur + 1, Building.TIERS.size()):
			var t: String = Building.TIERS[i]
			var c := Building.cost(piece, t)
			var ok := Building.can_pay(game.player, c)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var res_id := String(c.keys()[0])
			row.add_child(Icons.rect(res_id, 34))
			var btn: Button = hud._button("Улучшить: %s — %s" % [Building.tier_name(t), Building.cost_text(c)], _upgrade.bind(t), 16, "Primary" if ok else "")
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.disabled = not ok
			btn.tooltip_text = "Прочность %d" % int(Building.max_hp(piece, t))
			row.add_child(btn)
			ham_tiers.add_child(row)
			any = true
		if not any:
			ham_tiers.add_child(hud._label("Максимальный уровень — металл", 15, Hud.C_DIM))
	else:
		ham_tiers.add_child(hud._label(("Дверь" if is_door else "Колючки") + " не улучшаются. Ремонт — ЛКМ киянкой.", 15, Hud.C_DIM))
	if piece == "stairs" or fixed:
		ham_actions.add_child(hud._button("Перевернуть" if piece == "spikes" else "Повернуть", _do.bind("rotate"), 16))
	var mine: bool = String(b["owner"]) == "" or String(b["owner"]) == String(game.net.my_name)
	var dem: Button = hud._button("Снести", _do.bind("demolish"), 16)
	dem.disabled = not mine
	dem.tooltip_text = "Снести постройку (ресурсы не возвращаются). Всё, что держалось на ней, тоже рухнет." if mine else "Сносить может только строитель"
	ham_actions.add_child(dem)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ham_actions.add_child(sp)
	ham_actions.add_child(hud._button("Закрыть", Callable(hud, "close_panel").bind(false), 16))

func _upgrade(t: String) -> void:
	var b := target
	hud.close_panel()
	if b.get("removed", false):
		return
	var c := Building.cost(String(b["piece"]), t)
	if not Building.can_pay(game.player, c):
		hud.message("Не хватает: %s" % Building.cost_text(c), "warn")
		return
	Building.pay(game.player, c)
	game.build_op(b, "upgrade", t, c)
	hud.message("%s: %s" % [Building.piece_name(b), Building.tier_name(t)], "good")

func _do(op: String) -> void:
	var b := target
	hud.close_panel()
	if b.get("removed", false):
		return
	game.build_op(b, op, "")
