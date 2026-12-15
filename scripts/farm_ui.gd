class_name FarmUI
extends RefCounted
## Окно грядки (0.22): условия (сезон, свет, температура, дождь, бочка), влажность, плодородие и соль почвы,
## четыре лунки — стадия, рост, здоровье, качество, скрещивание — и действия: посадить, полить, удобрить, собрать.

var hud
var game
var d: Dictionary = {}
var cond_box: HBoxContainer
var soil_box: HBoxContainer
var cells_box: GridContainer
var act_box: HBoxContainer
var tip: Label
var _t := 0.0

func _init(h) -> void:
	hud = h
	game = h.game

func build() -> void:
	var s: Control = hud._screen("farm", 0.35)
	var vb: VBoxContainer = hud._window(s, "Грядка", Vector2(1000, 0), true, "planter")
	cond_box = HBoxContainer.new()
	cond_box.add_theme_constant_override("separation", 22)
	vb.add_child(cond_box)
	soil_box = HBoxContainer.new()
	soil_box.add_theme_constant_override("separation", 18)
	vb.add_child(soil_box)
	vb.add_child(hud._sep())
	cells_box = GridContainer.new()
	cells_box.columns = 2
	cells_box.add_theme_constant_override("h_separation", 12)
	cells_box.add_theme_constant_override("v_separation", 10)
	vb.add_child(cells_box)
	vb.add_child(hud._sep())
	act_box = HBoxContainer.new()
	act_box.add_theme_constant_override("separation", 8)
	vb.add_child(act_box)
	tip = hud._label("", 13, Hud.C_DIM)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(960, 0)
	vb.add_child(tip)

func open(dp: Dictionary) -> void:
	d = dp
	refresh()
	hud.open_panel("farm")

## Раз в секунду: перестраиваем окно, только если что-то заметно изменилось (иначе кнопки «моргают» под мышью)
var _sig := ""
func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or d.is_empty() or not d.has("plants"):
		return
	_t = 1.0
	var sg := _signature()
	if sg != _sig:
		refresh()

func _signature() -> String:
	var c := Farm.conditions(game, d)
	var sg := "%d|%d|%d|%d|%d|%s|%s|%d" % [roundi(float(d["w"]) * 100.0), roundi(float(d["f"]) * 100.0), roundi(float(d["salt"]) * 100.0),
		roundi(float(c["light"]) * 20.0), roundi(float(c["temp"])), str(c["sky"]), str(c["lamp"]), int(game.day)]
	for p in d["plants"]:
		if p == null:
			sg += "|-"
		else:
			sg += "|%s%d/%d/%d%s%s" % [String(p["c"]), roundi(float(p["g"]) * 100.0), roundi(float(p["hp"]) * 100.0), roundi(Farm.quality(p) * 100.0), String(p.get("x", "")), str(p.get("dead", false))]
	var pl = game.player
	for id in ["water", "bucket_fresh", "bucket_salt", "compost", "manure"]:
		sg += "|%d" % pl.count(id)
	for c2 in Farm.CROPS:
		sg += ",%d" % pl.count(String(Farm.CROPS[c2]["seed"]))
	return sg

func _clear(c: Control) -> void:
	for ch in c.get_children():
		c.remove_child(ch)
		ch.queue_free()

func _info(icon: String, head: String, val: String, col: Color) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	if icon != "":
		hb.add_child(Icons.rect(icon, 26))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	hb.add_child(vb)
	vb.add_child(hud._label(head, 12, Hud.C_DIM, hud.f_bold))
	vb.add_child(hud._label(val, 16, col, hud.f_bold))
	return hb

func _bar(head: String, v: float, col: Color, txt: String) -> Control:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	vb.add_child(hud._label("%s: %s" % [head, txt], 13, Hud.C_TEXT, hud.f_bold))
	var pb := ProgressBar.new()
	pb.max_value = 1.0
	pb.step = 0.001
	pb.value = clampf(v, 0.0, 1.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(200, 12)
	pb.add_theme_stylebox_override("background", hud._sb(Color(1, 1, 1, 0.08), 3, Color.TRANSPARENT, 0, 0))
	pb.add_theme_stylebox_override("fill", hud._sb(col, 3, Color.TRANSPARENT, 0, 0))
	vb.add_child(pb)
	return vb

func refresh() -> void:
	if d.is_empty() or not d.has("plants"):
		return
	var p = game.player
	var c := Farm.conditions(game, d)
	_sig = _signature()
	_clear(cond_box)
	_clear(soil_box)
	_clear(cells_box)
	_clear(act_box)
	var day := int(game.day)
	cond_box.add_child(_info("", "СЕЗОН", "%s · ещё %d дн." % [Farm.season_name(day), Farm.season_left(day)], Hud.C_ACC))
	var light: float = c["light"]
	var ltxt := "%d%%" % roundi(light * 100.0)
	if not bool(c["sky"]):
		ltxt += " · под крышей"
	if bool(c["lamp"]):
		ltxt += " · лампа"
	cond_box.add_child(_info("ui_day" if float(game.sky.daylight) > 0.3 else "ui_night", "СВЕТ", ltxt, Hud.C_GOOD if light >= 0.7 else (Hud.C_TEXT if light >= 0.4 else Hud.C_WARN)))
	var t: float = c["temp"]
	cond_box.add_child(_info("", "ТЕМПЕРАТУРА", "%+d °C%s" % [roundi(t), " · мороз!" if t < 0.0 else ""], Hud.C_WARN if t < 2.0 or t > 36.0 else Hud.C_TEXT))
	var wtxt := "дождь поливает" if float(c["rain"]) > 0.05 else "сухо"
	var br: Dictionary = c["barrel"]
	if not br.is_empty():
		wtxt += " · бочка рядом (%d)" % Inv.count(br["items"], "water")
	cond_box.add_child(_info("ui_thirst", "ВОДА", wtxt, Hud.C_TEXT))
	var w := float(d["w"])
	soil_box.add_child(_bar("Влажность", w, Color(0.35, 0.6, 0.95), "%d%%%s" % [roundi(w * 100.0), " — сухо!" if w < 0.15 else (" — залито" if w > 0.9 else "")]))
	var f := float(d["f"])
	soil_box.add_child(_bar("Плодородие", f, Color(0.55, 0.42, 0.25), "%d%%" % roundi(f * 100.0)))
	var sl := float(d["salt"])
	soil_box.add_child(_bar("Соль", sl, Color(0.9, 0.9, 0.85), "%d%%%s" % [roundi(sl * 100.0), " — растения болеют!" if sl > 0.25 else ""]))
	var pl: Array = d["plants"]
	for i in Farm.CELLS:
		cells_box.add_child(_cell(i, pl[i], c))
	# действия
	var nb: int = p.count("water")
	var b1: Button = hud._button("Полить из бутылки (%d)" % nb, _water_bottle, 14)
	b1.disabled = nb <= 0
	act_box.add_child(b1)
	for bk in ["bucket_fresh", "bucket_salt"]:
		if p.count(bk) > 0:
			act_box.add_child(hud._button("Полить: %s" % Items.item_name(bk).to_lower(), _water_bucket.bind(bk), 14))
	for fid in ["compost", "manure"]:
		var fb: Button = hud._button("%s (%d)" % [Items.item_name(fid), p.count(fid)], _fert.bind(fid), 14)
		fb.disabled = p.count(fid) <= 0
		act_box.add_child(fb)
	var any_ripe := false
	for q in pl:
		if q != null and (Farm.ripe(q) or bool(q.get("dead", false))):
			any_ripe = true
	var hb: Button = hud._button("Собрать всё", _harvest_all, 15, "Primary")
	hb.disabled = not any_ripe
	act_box.add_child(hb)
	var tips: Array = ["Растениям нужны вода, свет и тепло. Удобренная земля ускоряет рост и улучшает урожай."]
	if not br.is_empty():
		tips.append("Бочка для дождя рядом подливает воду сама.")
	else:
		tips.append("Поставьте рядом бочку для дождя — будет поливать сама.")
	tips.append("Разные культуры, цветущие по соседству, могут скреститься: ягоды + травы, кукуруза + тыква, хлопок + лён.")
	tip.text = " ".join(tips)

func _cell(i: int, pp, c: Dictionary) -> Control:
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Card"
	pc.custom_minimum_size = Vector2(480, 120)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	pc.add_child(hb)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 2)
	if pp == null:
		hb.add_child(Icons.rect("seed_potato", 48, Hud.C_DIM))
		hb.add_child(tv)
		tv.add_child(hud._label("Лунка %d — свободна" % (i + 1), 16, Hud.C_TEXT, hud.f_bold))
		var seeds := _my_seeds()
		if seeds.is_empty():
			var l: Label = hud._label("Нет семян. Их продаёт фермер в деревне, а с урожая всегда остаются свои.", 13, Hud.C_DIM)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tv.add_child(l)
		else:
			tv.add_child(hud._label("Посадить:", 13, Hud.C_DIM))
			var row := HFlowContainer.new()
			row.add_theme_constant_override("h_separation", 4)
			tv.add_child(row)
			for sid in seeds:
				var b: Button = hud._slot(String(sid), game.player.count(String(sid)), 46, _plant.bind(i, String(sid)))
				b.tooltip_text = "Посадить: %s" % Items.item_name(String(sid))
				row.add_child(b)
		return pc
	var p: Dictionary = pp
	var crop := String(p["c"])
	var out_id := String((Farm.CROPS[crop]["out"] as Dictionary).keys()[0])
	hb.add_child(Icons.rect(out_id if Farm.ripe(p) else String(Farm.CROPS[crop]["seed"]), 48))
	hb.add_child(tv)
	var dead := bool(p.get("dead", false))
	var st := Farm.stage_of(p)
	tv.add_child(hud._label("%s — %s" % [Farm.crop_name(crop), "засохло" if dead else String(Farm.STAGES[st]).to_lower()], 16, Hud.C_WARN if dead else Hud.C_TEXT, hud.f_bold))
	if not dead:
		tv.add_child(_bar("Рост", float(p["g"]), Color(0.45, 0.75, 0.3), "%d%%" % roundi(float(p["g"]) * 100.0)))
	var q := Farm.quality(p)
	var gr := Farm.grade_of(q)
	var info := "Здоровье %d%% · качество %d%% (%s)" % [roundi(float(p["hp"]) * 100.0), roundi(q * 100.0), String(gr[1])]
	tv.add_child(hud._label(info, 13, Hud.C_DIM))
	var notes: Array = []
	if String(p.get("x", "")) != "":
		notes.append("опылено: даст семена «%s»" % Farm.crop_name(String(p["x"])))
	if bool(p.get("st", false)):
		notes.append("пережило грозу — выше шанс мутации")
	if not dead:
		var tk := Farm.temp_k(crop, float(c["temp"]))
		if tk < 1.0:
			notes.append("холодно" if float(c["temp"]) < float(Farm.CROPS[crop]["temp"][0]) else "жарко")
		if float(Farm.CROPS[crop]["season"][c["season"]]) < 0.6:
			notes.append("не сезон")
		if Farm.ripe(p) and float(p.get("rt", 0.0)) > Farm.RIPE_KEEP * 0.7:
			notes.append("перезревает — соберите!")
	if not notes.is_empty():
		var nl: Label = hud._label(", ".join(notes), 13, Hud.C_ACC)
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tv.add_child(nl)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", 4)
	hb.add_child(bv)
	if Farm.ripe(p) or dead:
		var hbn: Button = hud._button("Убрать" if dead else "Собрать", _harvest.bind(i), 15, "Primary")
		hbn.custom_minimum_size = Vector2(110, 34)
		bv.add_child(hbn)
	else:
		var db: Button = hud._button("Выкопать", _dig.bind(i), 14)
		db.custom_minimum_size = Vector2(110, 34)
		db.tooltip_text = "Росток вернётся семенем, подросшее растение пойдёт в компост"
		bv.add_child(db)
	return pc

func _my_seeds() -> Array:
	var out: Array = []
	for c in Farm.CROPS:
		var sid := String(Farm.CROPS[c]["seed"])
		if game.player.count(sid) > 0:
			out.append(sid)
	return out

func _plant(i: int, sid: String) -> void:
	Farm.player_op(game, d, "plant", [i, Farm.crop_of_seed(sid)], {sid: 1})
	refresh()

func _water_bottle() -> void:
	Farm.player_op(game, d, "water", "bottle", {"water": 1})
	refresh()

func _water_bucket(bk: String) -> void:
	Farm.player_op(game, d, "water", "fresh" if bk == "bucket_fresh" else "salt", {bk: 1}, {"bucket": 1})
	refresh()

func _fert(fid: String) -> void:
	Farm.player_op(game, d, "fert", fid, {fid: 1})
	refresh()

func _harvest(i: int) -> void:
	Farm.player_op(game, d, "harvest", i, {})
	refresh()

func _dig(i: int) -> void:
	Farm.player_op(game, d, "dig", i, {})
	refresh()

func _harvest_all() -> void:
	Farm.player_op(game, d, "harvest_all", 0, {})
	refresh()
