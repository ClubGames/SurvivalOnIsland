class_name VillageUI
extends RefCounted
## Окно деревни (0.16): разговор с жителем — репутация, задания деревни на сегодня, ваши задания
## (сдать / бросить) и найм стражника-компаньона. Открывается по [E] на жителе.

const GREET := ["Чужак? Помоги деревне — тогда и поговорим по-другому.", "А, это ты! Работа найдётся.",
	"Рад тебя видеть, друг. Нужна помощь?", "Герой! Для тебя у нас всегда найдётся место у огня."]
const KIND_ICON := {"zombie": "machete", "bandit": "pistol", "wolf": "bow", "boar": "bow", "brute": "sword", "boss": "rifle", "rescue": "rope"}

var hud
var game
var vname := ""
var giver := ""
var title: Label
var greet: Label
var rep_lbl: Label
var rep_bar: ProgressBar
var perks_lbl: Label
var offers_box: VBoxContainer
var active_box: VBoxContainer
var comp_box: VBoxContainer
var scrap_lbl: Label

func _init(h) -> void:
	hud = h
	game = h.game

func build() -> void:
	var s: Control = hud._screen("village")
	var vb: VBoxContainer = hud._window(s, "Деревня", Vector2(980, 0))
	title = vb.get_node("Head/Title")
	greet = hud._label("", 16, Hud.C_DIM)
	greet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(greet)
	# репутация
	var rr := HBoxContainer.new()
	rr.add_theme_constant_override("separation", 12)
	vb.add_child(rr)
	rep_lbl = hud._label("", 17, Hud.C_ACC, hud.f_bold)
	rep_lbl.custom_minimum_size = Vector2(290, 0)
	rr.add_child(rep_lbl)
	rep_bar = ProgressBar.new()
	rep_bar.max_value = Quests.REP_MAX
	rep_bar.show_percentage = false
	rep_bar.custom_minimum_size = Vector2(220, 14)
	rep_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rep_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rr.add_child(rep_bar)
	perks_lbl = hud._label("", 14, Hud.C_DIM)
	perks_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(perks_lbl)
	vb.add_child(hud._sep())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 20)
	vb.add_child(hb)
	for side in ["offers", "active"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 8)
		hb.add_child(col)
		col.add_child(hud._label("ЗАДАНИЯ ДЕРЕВНИ НА СЕГОДНЯ" if side == "offers" else "ВАШИ ЗАДАНИЯ (до %d)" % Quests.MAX_ACTIVE, 13, Hud.C_DIM, hud.f_bold))
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(455, 330)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(sc)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 6)
		sc.add_child(list)
		if side == "offers":
			offers_box = list
		else:
			active_box = list
	vb.add_child(hud._sep())
	vb.add_child(hud._label("СТРАЖНИК-КОМПАНЬОН", 13, Hud.C_DIM, hud.f_bold))
	comp_box = VBoxContainer.new()
	comp_box.add_theme_constant_override("separation", 6)
	vb.add_child(comp_box)
	var tsr := HBoxContainer.new()
	tsr.add_theme_constant_override("separation", 8)
	vb.add_child(tsr)
	tsr.add_child(Icons.rect("scrap", 26, Hud.C_ACC))
	scrap_lbl = hud._label("", 18, Hud.C_ACC, hud.f_title)
	scrap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tsr.add_child(scrap_lbl)
	tsr.add_child(hud._label("ржавых компонентов", 14, Hud.C_DIM))

func open(v: Dictionary, who: String) -> void:
	vname = game.village_name(v)
	giver = who
	refresh()
	hud.open_panel("village")

## Карточка: значок, заголовок, две строки, кнопки справа
func _row(icon: String, head: String, sub: String, sub2: String, btns: Array) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Card"
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	pc.add_child(hb)
	hb.add_child(Icons.rect(icon, 42))
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 0)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(tv)
	tv.add_child(hud._label(head, 16, Hud.C_TEXT, hud.f_bold))
	for t in [sub, sub2]:
		if t != "":
			var sl: Label = hud._label(t, 13, Hud.C_DIM)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sl.custom_minimum_size = Vector2(230, 0)
			tv.add_child(sl)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", 4)
	hb.add_child(bv)
	for b in btns:
		(b as Button).custom_minimum_size = Vector2(104, 34)
		bv.add_child(b)
	return pc

static func icon_of(q: Dictionary) -> String:
	if String(q["type"]) == "deliver":
		return String(q["key"])
	if String(q["type"]) == "rescue":
		return "rope"
	return String(KIND_ICON.get(String(q["key"]), "scrap"))

func refresh() -> void:
	var qs: Quests = game.quests
	var p = game.player
	var lv := qs.level(vname)
	title.text = vname
	greet.text = "%s: «%s»" % [giver if giver != "" else "Житель", GREET[lv]]
	var nxt := qs.next_level_at(vname)
	rep_lbl.text = "Репутация: %d · %s" % [qs.rep_of(vname), Quests.level_name(lv)]
	rep_bar.value = qs.rep_of(vname)
	var perks := "Скидка у здешних торговцев %d%%, надбавка при продаже %d%%." % [roundi(Quests.BUY_DISCOUNT[lv] * 100.0), roundi(Quests.SELL_BONUS[lv] * 100.0)]
	if nxt > 0:
		perks += " До «%s» — %d очков." % [Quests.level_name(lv + 1), nxt - qs.rep_of(vname)]
	perks += " Репутацию дают задания, спасённые пленники и враги, убитые у деревни."
	perks_lbl.text = perks
	for c in offers_box.get_children():
		c.queue_free()
	for c in active_box.get_children():
		c.queue_free()
	for c in comp_box.get_children():
		c.queue_free()
	var offers := qs.offers_of(vname)
	for i in offers.size():
		var q: Dictionary = offers[i]
		var b: Button = hud._button("Взять", _accept.bind(i), 15, "Primary")
		b.disabled = qs.active.size() >= Quests.MAX_ACTIVE
		offers_box.add_child(_row(icon_of(q), Quests.title_of(q), "%s: %s" % [String(q["giver"]), Quests.desc_of(q)], "Награда: " + qs.reward_text(q), [b]))
	if offers.is_empty():
		offers_box.add_child(hud._label("На сегодня заданий больше нет — приходите завтра", 15, Hud.C_DIM))
	for i in qs.active.size():
		var q: Dictionary = qs.active[i]
		var here := String(q["v"]) == vname
		var ready := qs.is_ready(q)
		var btns: Array = []
		if here:
			var tb: Button = hud._button("Сдать", _turn_in.bind(i), 15, "Primary")
			tb.disabled = not ready
			btns.append(tb)
		btns.append(hud._button("Бросить", _abandon.bind(i), 14))
		var where := "" if here else " · сдать в «%s»" % String(q["v"])
		active_box.add_child(_row(icon_of(q), Quests.title_of(q), "%s — %s%s" % [Quests.desc_of(q), qs.progress_of(q), where], "Награда: " + qs.reward_text(q), btns))
	if qs.active.is_empty():
		active_box.add_child(hud._label("Нет взятых заданий", 15, Hud.C_DIM))
	# стражник
	var mine: Companion = game.my_companion()
	if mine != null:
		var hp_txt := "%d/%d" % [ceili(mine.hp), int(mine.max_hp)]
		comp_box.add_child(_row("sword" if mine.wid != "bow" else "bow", mine.title, "Здоровье %s · %s" % [hp_txt, "стоит на месте" if mine.mode == "stay" else "идёт за вами"],
			"[E] на стражнике — «стой здесь» / «за мной». Если вы ранены, он поднимет вас на ноги.", [hud._button("Распустить", _dismiss, 14)]))
	else:
		var cost := qs.hire_cost(vname)
		var can := lv >= Quests.HIRE_LEVEL
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		comp_box.add_child(row)
		var info: Label = hud._label("Стражник ходит за вами, бьёт зомби, бандитов и зверей и поднимает вас, если вы ранены." if can
			else "Нанять стражника можно, когда деревня считает вас «Другом» (%d репутации)." % int(Quests.LEVELS[Quests.HIRE_LEVEL][0]), 14, Hud.C_DIM)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		for w in [["bow", "Лучник"], ["sword", "Мечник"]]:
			var hb2: Button = hud._price_button("%s · %d" % [w[1], cost if can else Quests.HIRE_COST[Quests.HIRE_LEVEL]], _hire.bind(String(w[0])), can)
			hb2.disabled = not can or p.count("scrap") < cost
			hb2.custom_minimum_size = Vector2(150, 38)
			row.add_child(hb2)
	scrap_lbl.text = str(p.count("scrap"))

func _accept(i: int) -> void:
	var err: String = game.quests.accept(vname, i)
	if err != "":
		hud.message(err, "warn")
	refresh()

func _turn_in(i: int) -> void:
	var err: String = game.quests.turn_in(i, vname)
	if err != "":
		hud.message(err, "warn")
	refresh()

func _abandon(i: int) -> void:
	game.quests.abandon(i)
	refresh()

func _hire(wid: String) -> void:
	var qs: Quests = game.quests
	var p = game.player
	var cost := qs.hire_cost(vname)
	if qs.level(vname) < Quests.HIRE_LEVEL or p.count("scrap") < cost or game.my_companion() != null:
		return
	if game.net.mode == "client":
		p.take("scrap", cost)
		game.net.send_hire(vname, wid, cost)
		hud.message("Стражник собирается и идёт к вам", "good")
	else:
		var err: String = game.spawn_companion(game.net.my_name, vname, wid, p.position)
		if err != "":
			hud.message(err, "warn")
			return
		p.take("scrap", cost)
		var c: Companion = game.my_companion()
		hud.message("%s: «Я с тобой. Веди.»" % (c.title if c != null else "Стражник"), "good")
	game.sfx.play("coin")
	refresh()

func _dismiss() -> void:
	var c: Companion = game.my_companion()
	if c == null:
		return
	if game.net.mode == "client":
		game.net.send_dismiss()
		c.remove()
	else:
		c.remove()
	hud.message("%s возвращается в деревню" % c.title, "info")
	refresh()
