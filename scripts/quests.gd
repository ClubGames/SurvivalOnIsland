class_name Quests
extends RefCounted
## Задания жителей и репутация в деревнях (0.16).
## Каждая деревня каждый день предлагает до трёх заданий: убить мертвецов, бандитов или зверей,
## принести нужные вещи, освободить пленников, убить громилу или главаря. Одновременно можно вести
## до трёх заданий; награда — компоненты, иногда вещь, и репутация в деревне, выдавшей задание.
## Репутация (0–100) даёт скидку у торговцев этой деревни, надбавку при продаже, а у «Друга»
## и «Героя» — право нанять стражника-компаньона (Companion).
## Всё хранится у игрока: в сохранении партии, а в сетевой игре — вместе с вещами игрока у хозяина.
## Задание: {"uid", "type": "kill"|"deliver"|"rescue", "key", "need", "have", "v", "reward", "rep", "bonus", "bonus_n", "giver"}

const MAX_ACTIVE := 3
const OFFERS := 3
const REP_MAX := 100
const LEVELS := [[0, "Чужак"], [15, "Знакомый"], [40, "Друг"], [75, "Герой"]]
const BUY_DISCOUNT := [0.0, 0.05, 0.1, 0.15]   # скидка у торговцев деревни по уровню
const SELL_BONUS := [0.0, 0.1, 0.2, 0.3]       # надбавка к цене продажи
const HIRE_LEVEL := 2                          # с «Друга» можно нанять стражника
const HIRE_COST := [0, 0, 120, 80]
const ABANDON_REP := 3                         # отказ от взятого задания
const DEFEND_R := 60.0                         # убитый у деревни враг: +1 (бандит +2) к репутации
const RESCUE_REP := 6
## что просят принести: [предмет, от, до]
const DELIVER := [["cooked_meat", 4, 8], ["fish", 3, 6], ["wood", 100, 200], ["stones", 80, 150], ["cloth", 10, 20],
	["hide", 4, 8], ["bandage", 2, 4], ["water", 2, 4], ["metal_frag", 30, 60], ["berries", 8, 15]]
const BONUS := ["bandage", "medkit", "canned", "ammo_pistol", "arrow", "ammo_shell"]
const KILL_NAMES := {"zombie": ["зомби", "зомби", "зомби"], "bandit": ["бандита", "бандитов", "бандитов"],
	"wolf": ["волка", "волков", "волков"], "boar": ["кабана", "кабанов", "кабанов"],
	"brute": ["громилу", "громил", "громил"], "boss": ["главаря", "главарей", "главарей"]}
const TITLES := {"zombie": "Мертвецы у околицы", "bandit": "Разбойники на дорогах", "wolf": "Волчья стая", "boar": "Охота на кабанов",
	"brute": "Громила", "boss": "Голова главаря", "deliver": "Нужды деревни", "rescue": "Пленники"}

var game
var rep := {}          # имя деревни -> 0..100
var active: Array = []
var offers := {}       # имя деревни -> {"day": int, "list": Array}
var next_uid := 1
var done := 0          # выполнено заданий всего

func _init(g) -> void:
	game = g

# ---------------- репутация ----------------
func rep_of(vname: String) -> int:
	return int(rep.get(vname, 0))

func level(vname: String) -> int:
	var r := rep_of(vname)
	var lv := 0
	for i in LEVELS.size():
		if r >= int(LEVELS[i][0]):
			lv = i
	return lv

static func level_name(lv: int) -> String:
	return String(LEVELS[clampi(lv, 0, LEVELS.size() - 1)][1])

## Сколько очков до следующего уровня (-1 — уровень последний)
func next_level_at(vname: String) -> int:
	var lv := level(vname)
	return int(LEVELS[lv + 1][0]) if lv + 1 < LEVELS.size() else -1

func add_rep(vname: String, n: int, quiet: bool = false) -> void:
	if vname == "" or n == 0:
		return
	var lv0 := level(vname)
	rep[vname] = clampi(rep_of(vname) + n, 0, REP_MAX)
	var lv1 := level(vname)
	if lv1 > lv0:
		game.hud.message("%s: репутация выросла — теперь вы «%s»%s" % [vname, level_name(lv1), _perk_text(lv1)], "good")
		game.sfx.play("coin")
	elif not quiet and n > 0:
		game.hud.message("%s: репутация +%d" % [vname, n], "info")

func _perk_text(lv: int) -> String:
	var s := " (скидка у торговцев %d%%" % roundi(BUY_DISCOUNT[lv] * 100.0)
	if lv >= HIRE_LEVEL:
		s += ", можно нанять стражника"
	return s + ")"

func buy_k(vname: String) -> float:
	return 1.0 - float(BUY_DISCOUNT[level(vname)])

func sell_k(vname: String) -> float:
	return 1.0 + float(SELL_BONUS[level(vname)])

func hire_cost(vname: String) -> int:
	return int(HIRE_COST[level(vname)])

# ---------------- задания ----------------
static func plural(n: int, forms: Array) -> String:
	var m10 := n % 10
	var m100 := n % 100
	if m10 == 1 and m100 != 11:
		return forms[0]
	if m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14):
		return forms[1]
	return forms[2]

static func title_of(q: Dictionary) -> String:
	var t := String(q["type"])
	return String(TITLES.get(String(q["key"]) if t == "kill" else t, "Задание"))

static func desc_of(q: Dictionary) -> String:
	var n := int(q["need"])
	match String(q["type"]):
		"kill":
			var key := String(q["key"])
			if key == "boss":
				return "Убейте главаря бандитов"
			if n == 1:
				return "Убейте %s" % String(KILL_NAMES[key][0])
			return "Убейте %d %s" % [n, plural(n, KILL_NAMES[key])]
		"deliver":
			return "Принесите: %s ×%d" % [Items.item_name(String(q["key"])), n]
		"rescue":
			return "Освободите %d %s из плена бандитов" % [n, plural(n, ["пленника", "пленников", "пленников"])]
	return ""

## «3/8», «есть 40/100», «готово»
func progress_of(q: Dictionary) -> String:
	if is_ready(q):
		return "готово — вернитесь в деревню"
	if String(q["type"]) == "deliver":
		var have := 0
		if game.player != null:
			have = int(game.player.count(String(q["key"])))
		return "есть %d/%d" % [mini(have, int(q["need"])), int(q["need"])]
	return "%d/%d" % [int(q["have"]), int(q["need"])]

func is_ready(q: Dictionary) -> bool:
	if String(q["type"]) == "deliver":
		return game.player != null and int(game.player.count(String(q["key"]))) >= int(q["need"])
	return int(q["have"]) >= int(q["need"])

func reward_text(q: Dictionary) -> String:
	var s := "%d ⚙ · +%d репутации" % [int(q["reward"]), int(q["rep"])]
	if String(q.get("bonus", "")) != "":
		var bn := int(q.get("bonus_n", 1))
		s += " · %s%s" % [Items.item_name(String(q["bonus"])), (" ×%d" % bn) if bn > 1 else ""]
	return s

func _make(vname: String, type: String, key: String, need: int, reward: int, rp: int) -> Dictionary:
	var lv := level(vname)
	var q := {"uid": next_uid, "type": type, "key": key, "need": need, "have": 0, "v": vname,
		"reward": roundi(reward * (1.0 + 0.1 * lv)), "rep": rp, "bonus": "", "bonus_n": 0,
		"giver": String(Villager.NAMES[randi() % Villager.NAMES.size()])}
	next_uid += 1
	if randf() < 0.45:
		var b: String = BONUS[randi() % BONUS.size()]
		q["bonus"] = b
		q["bonus_n"] = {"ammo_pistol": 12, "arrow": 15, "ammo_shell": 6}.get(b, 1)
	return q

## Задание заданного вида (для теста и генерации)
func make_quest(vname: String, kind: String) -> Dictionary:
	match kind:
		"zombie":
			var n := randi_range(6, 12)
			return _make(vname, "kill", "zombie", n, 10 + n * 4, 8)
		"bandit":
			var n2 := randi_range(2, 5)
			return _make(vname, "kill", "bandit", n2, 10 + n2 * 12, 10)
		"wolf":
			var n3 := randi_range(2, 4)
			return _make(vname, "kill", "wolf", n3, 8 + n3 * 9, 6)
		"boar":
			var n4 := randi_range(2, 3)
			return _make(vname, "kill", "boar", n4, 6 + n4 * 8, 5)
		"brute":
			return _make(vname, "kill", "brute", 1, 45, 10)
		"boss":
			return _make(vname, "kill", "boss", 1, 140, 20)
		"rescue":
			return _make(vname, "rescue", "", 1, 40, 12)
	var d: Array = DELIVER[randi() % DELIVER.size()]
	var nd := randi_range(int(d[1]), int(d[2]))
	return _make(vname, "deliver", String(d[0]), nd, 8 + roundi(Items.price_of(String(d[0]), nd) * 0.6), 6)

func gen_offers(vname: String) -> Array:
	var lv := level(vname)
	var pool := ["zombie", "zombie", "bandit", "deliver", "deliver", "wolf", "boar", "rescue"]
	if int(game.day) >= 3:
		pool.append("brute")
	if lv >= 1:
		pool.append("boss")
	pool.shuffle()
	var out: Array = []
	var used := {}
	for k in pool:
		if out.size() >= OFFERS:
			break
		if used.has(k):
			continue
		used[k] = true
		out.append(make_quest(vname, k))
	return out

## Предложения деревни на сегодня (новые — каждое утро)
func offers_of(vname: String) -> Array:
	var o: Dictionary = offers.get(vname, {})
	if o.is_empty() or int(o.get("day", -1)) != int(game.day):
		o = {"day": int(game.day), "list": gen_offers(vname)}
		offers[vname] = o
	return o["list"]

func accept(vname: String, idx: int) -> String:
	var list := offers_of(vname)
	if idx < 0 or idx >= list.size():
		return "Нет такого задания"
	if active.size() >= MAX_ACTIVE:
		return "Можно вести не больше %d заданий сразу" % MAX_ACTIVE
	var q: Dictionary = list[idx]
	list.remove_at(idx)
	active.append(q)
	game.hud.message("Новое задание: %s — %s" % [title_of(q), desc_of(q)], "info")
	return ""

func abandon(idx: int) -> void:
	if idx < 0 or idx >= active.size():
		return
	var q: Dictionary = active[idx]
	active.remove_at(idx)
	rep[String(q["v"])] = maxi(0, rep_of(String(q["v"])) - ABANDON_REP)
	game.hud.message("Задание «%s» брошено (репутация −%d)" % [title_of(q), ABANDON_REP], "warn")

## Сдать задание в деревне vname. "" — успех, иначе причина отказа
func turn_in(idx: int, vname: String) -> String:
	if idx < 0 or idx >= active.size():
		return "Нет такого задания"
	var q: Dictionary = active[idx]
	if String(q["v"]) != vname:
		return "Это задание из деревни «%s»" % String(q["v"])
	if not is_ready(q):
		return "Задание ещё не выполнено"
	var p = game.player
	if String(q["type"]) == "deliver":
		if not p.take(String(q["key"]), int(q["need"])):
			return "Не хватает вещей"
	active.remove_at(idx)
	var got := {"scrap": int(q["reward"])}
	if String(q.get("bonus", "")) != "":
		got[String(q["bonus"])] = int(got.get(String(q["bonus"]), 0)) + int(q["bonus_n"])
	game.give_got(got, "coin")
	done += 1
	game.hud.message("%s: «Спасибо! Вот, как договаривались.» Задание «%s» выполнено" % [String(q["giver"]), title_of(q)], "good")
	add_rep(vname, int(q["rep"]))
	return ""

# ---------------- события (на машине игрока, которому засчитывается) ----------------
## Убит враг: keys — ключи цели (zombie/brute, bandit/boss, wolf, boar); pos — где
func on_kill(keys: Array, pos: Vector3) -> void:
	for q in active:
		if String(q["type"]) != "kill" or int(q["have"]) >= int(q["need"]):
			continue
		if keys.has(String(q["key"])):
			q["have"] = int(q["have"]) + 1
			if int(q["have"]) >= int(q["need"]):
				game.hud.message("Задание «%s» выполнено — вернитесь в «%s» за наградой" % [title_of(q), String(q["v"])], "good")
				game.sfx.play("coin", 0.6)
			else:
				game.hud.message("%s: %d/%d" % [title_of(q), int(q["have"]), int(q["need"])], "info")
	# защитник деревни: враг убит рядом с ней
	if keys.has("zombie") or keys.has("bandit"):
		var v: Dictionary = game.village_at(pos, DEFEND_R)
		if not v.is_empty():
			add_rep(String(v.get("villageName", "Деревня")), 2 if keys.has("bandit") else 1, true)

## Освобождён пленник из деревни vname
func on_rescue(vname: String) -> void:
	for q in active:
		if String(q["type"]) == "rescue" and int(q["have"]) < int(q["need"]):
			q["have"] = int(q["have"]) + 1
			if int(q["have"]) >= int(q["need"]):
				game.hud.message("Задание «%s» выполнено — вернитесь в «%s» за наградой" % [title_of(q), String(q["v"])], "good")
	add_rep(vname, RESCUE_REP)

## Строки для панели на экране: активные задания
func tracker_text() -> String:
	var lines := PackedStringArray()
	for q in active:
		lines.append("%s %s · %s" % ["✓" if is_ready(q) else "•", desc_of(q), progress_of(q) if not is_ready(q) else "готово"])
	return "\n".join(lines)

# ---------------- сохранение ----------------
func to_dict() -> Dictionary:
	var d := {"rep": rep.duplicate(), "active": active.duplicate(true), "offers": offers.duplicate(true), "uid": next_uid, "done": done}
	if game != null and game.get("story") != null:
		d["story"] = game.story.to_dict()
	return d

func from_dict(d: Dictionary) -> void:
	rep = (d.get("rep", {}) as Dictionary).duplicate()
	active = (d.get("active", []) as Array).duplicate(true)
	offers = (d.get("offers", {}) as Dictionary).duplicate(true)
	next_uid = int(d.get("uid", 1))
	done = int(d.get("done", 0))
	if game != null and game.get("story") != null and d.has("story"):
		game.story.from_dict(d["story"])
