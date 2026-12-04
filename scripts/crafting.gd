class_name Crafting
extends RefCounted
## Рецепты крафта в стиле Rust: категории, уровень верстака, чертежи (изучаются за компоненты), очередь.

const CATS := [
	["all", "Все", "⊞"], ["tools", "Инструменты", "⚒"], ["weapons", "Оружие", "⚔"], ["ammo", "Боеприпасы", "•"],
	["medical", "Медицина", "✚"], ["clothing", "Одежда", "◫"], ["deploy", "Постройки", "▤"], ["resources", "Ресурсы", "≡"],
]

## out — сколько штук даёт один крафт; wb — нужный уровень верстака; bp — стоимость изучения чертежа (0 — известен сразу)
const RECIPES := {
	"rock": {"cat": "tools", "out": 1, "time": 2.0, "wb": 0, "bp": 0, "cost": {"stones": 10}},
	"stone_hatchet": {"cat": "tools", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"wood": 100, "stones": 50}},
	"stone_pickaxe": {"cat": "tools", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"wood": 100, "stones": 50}},
	"hatchet": {"cat": "tools", "out": 1, "time": 15.0, "wb": 1, "bp": 0, "cost": {"wood": 50, "metal_frag": 60}},
	"pickaxe": {"cat": "tools", "out": 1, "time": 15.0, "wb": 1, "bp": 0, "cost": {"wood": 50, "metal_frag": 60}},
	"club": {"cat": "weapons", "out": 1, "time": 6.0, "wb": 0, "bp": 0, "cost": {"wood": 60}},
	"machete": {"cat": "weapons", "out": 1, "time": 12.0, "wb": 1, "bp": 20, "cost": {"metal_frag": 40, "wood": 20}},
	"pistol": {"cat": "weapons", "out": 1, "time": 20.0, "wb": 1, "bp": 75, "cost": {"metal_frag": 80, "pipe": 1, "spring": 1}},
	"shotgun": {"cat": "weapons", "out": 1, "time": 25.0, "wb": 1, "bp": 125, "cost": {"metal_frag": 120, "pipe": 2, "wood": 50}},
	"rifle": {"cat": "weapons", "out": 1, "time": 35.0, "wb": 2, "bp": 250, "cost": {"metal_frag": 180, "pipe": 2, "spring": 2, "gears": 2, "wood": 80}},
	"ammo_pistol": {"cat": "ammo", "out": 4, "time": 3.0, "wb": 1, "bp": 0, "cost": {"metal_frag": 5, "gunpowder": 5}},
	"ammo_shell": {"cat": "ammo", "out": 2, "time": 3.0, "wb": 1, "bp": 0, "cost": {"metal_frag": 4, "gunpowder": 8}},
	"ammo_rifle": {"cat": "ammo", "out": 3, "time": 4.0, "wb": 2, "bp": 100, "cost": {"metal_frag": 8, "gunpowder": 10}},
	"bandage": {"cat": "medical", "out": 1, "time": 3.0, "wb": 0, "bp": 0, "cost": {"cloth": 4}},
	"medkit": {"cat": "medical", "out": 1, "time": 10.0, "wb": 1, "bp": 40, "cost": {"bandage": 3, "cloth": 10}},
	"burlap_hood": {"cat": "clothing", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "cost": {"cloth": 10}},
	"burlap_shirt": {"cat": "clothing", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "cost": {"cloth": 15}},
	"burlap_pants": {"cat": "clothing", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "cost": {"cloth": 15}},
	"wood_armor": {"cat": "clothing", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"wood": 150, "rope": 2}},
	"helmet": {"cat": "clothing", "out": 1, "time": 15.0, "wb": 1, "bp": 50, "cost": {"metal_frag": 50, "cloth": 10}},
	"armor": {"cat": "clothing", "out": 1, "time": 25.0, "wb": 1, "bp": 100, "cost": {"metal_frag": 100, "cloth": 20, "rope": 2}},
	"box": {"cat": "deploy", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"wood": 150}},
	"furnace": {"cat": "deploy", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"stones": 200, "wood": 50, "cloth": 10}},
	"workbench1": {"cat": "deploy", "out": 1, "time": 15.0, "wb": 0, "bp": 0, "cost": {"wood": 200, "stones": 100, "scrap": 30}},
	"workbench2": {"cat": "deploy", "out": 1, "time": 30.0, "wb": 1, "bp": 0, "cost": {"metal_frag": 250, "wood": 200, "scrap": 150}},
	"rope": {"cat": "resources", "out": 1, "time": 3.0, "wb": 0, "bp": 0, "cost": {"cloth": 10}},
	"gunpowder": {"cat": "resources", "out": 10, "time": 5.0, "wb": 1, "bp": 0, "cost": {"charcoal": 10, "sulfur": 10}},
}

## Что получается в печи из чего
const SMELT := {"metal_ore": "metal_frag", "sulfur_ore": "sulfur"}

static func list(cat: String) -> Array:
	var out: Array = []
	for rid in RECIPES:
		if cat == "all" or RECIPES[rid]["cat"] == cat:
			out.append(rid)
	return out

static func known(p, rid: String) -> bool:
	return int(RECIPES[rid]["bp"]) <= 0 or (p.known as Array).has(rid)

## Сколько раз можно скрафтить из того, что есть у игрока
static func max_craftable(p, rid: String) -> int:
	var cost: Dictionary = RECIPES[rid]["cost"]
	var m := 999
	for id in cost:
		m = mini(m, p.count(id) / int(cost[id]))
	return m

## Причина, по которой крафт невозможен ("" — можно)
static func blocker(p, rid: String, n: int, wb: int) -> String:
	var r: Dictionary = RECIPES[rid]
	if not known(p, rid):
		return "Нужен чертёж"
	if wb < int(r["wb"]):
		return "Нужен верстак ур. %d рядом" % int(r["wb"])
	if max_craftable(p, rid) < n:
		return "Не хватает ресурсов"
	return ""

## Ставит в очередь; ресурсы списываются сразу (как в Rust), при отмене возвращаются
static func enqueue(p, rid: String, n: int, wb: int) -> bool:
	if n <= 0 or blocker(p, rid, n, wb) != "":
		return false
	var cost: Dictionary = RECIPES[rid]["cost"]
	for id in cost:
		p.take(id, int(cost[id]) * n)
	for q in p.queue:
		if q["rid"] == rid:
			q["left"] = int(q["left"]) + n
			return true
	p.queue.append({"rid": rid, "left": n, "t": float(RECIPES[rid]["time"])})
	return true

static func cancel(p, idx: int) -> void:
	if idx < 0 or idx >= p.queue.size():
		return
	var q: Dictionary = p.queue[idx]
	var cost: Dictionary = RECIPES[q["rid"]]["cost"]
	for id in cost:
		p.give(id, int(cost[id]) * int(q["left"]), true)
	p.queue.remove_at(idx)

## Тик очереди: возвращает id готового предмета (или "")
static func tick(p, dt: float) -> String:
	if p.queue.is_empty():
		return ""
	var q: Dictionary = p.queue[0]
	q["t"] = float(q["t"]) - dt
	if float(q["t"]) > 0.0:
		return ""
	var rid: String = q["rid"]
	p.give(rid, int(RECIPES[rid]["out"]), true)
	q["left"] = int(q["left"]) - 1
	if int(q["left"]) <= 0:
		p.queue.remove_at(0)
	else:
		q["t"] = float(RECIPES[rid]["time"])
	return rid

## Изучение чертежа: нужен сам предмет (расходуется), компоненты и любой верстак рядом
static func research_blocker(p, rid: String, wb: int) -> String:
	if known(p, rid):
		return "Уже изучено"
	if wb < 1:
		return "Изучать можно только у верстака"
	if p.count(rid) < 1:
		return "Нужен образец: %s" % Items.item_name(rid)
	if p.count("scrap") < int(RECIPES[rid]["bp"]):
		return "Не хватает компонентов"
	return ""

static func research(p, rid: String, wb: int) -> bool:
	if research_blocker(p, rid, wb) != "":
		return false
	p.take(rid, 1)
	p.take("scrap", int(RECIPES[rid]["bp"]))
	p.known.append(rid)
	return true
