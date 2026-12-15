class_name Crafting
extends RefCounted
## Рецепты крафта: категории, уровень верстака, чертежи (изучаются за компоненты), очередь.

const CATS := [
	["all", "Все", "⊞"], ["tools", "Инструменты", "⚒"], ["weapons", "Оружие", "⚔"], ["ammo", "Боеприпасы", "•"],
	["medical", "Медицина", "✚"], ["clothing", "Одежда", "◫"], ["deploy", "Постройки", "▤"], ["resources", "Ресурсы", "≡"], ["parts", "Детали", "⚙"], ["food", "Еда и ферма", "❀"],
]

## out — сколько штук даёт один крафт; wb — нужный уровень верстака; bp — стоимость изучения чертежа (0 — известен сразу)
const RECIPES := {
	"rock": {"cat": "tools", "out": 1, "time": 2.0, "wb": 0, "bp": 0, "cost": {"stones": 10}},
	"stone_hatchet": {"cat": "tools", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"wood": 100, "stones": 50}},
	"stone_pickaxe": {"cat": "tools", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"wood": 100, "stones": 50}},
	"hatchet": {"cat": "tools", "out": 1, "time": 15.0, "wb": 1, "bp": 20, "cost": {"wood": 40, "blade": 1, "tanned_leather": 1}},
	"pickaxe": {"cat": "tools", "out": 1, "time": 15.0, "wb": 1, "bp": 20, "cost": {"wood": 40, "metal_frag": 50, "tanned_leather": 1}},
	"building_plan": {"cat": "tools", "out": 1, "time": 3.0, "wb": 0, "bp": 0, "cost": {"wood": 20}},
	"hammer": {"cat": "tools", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "cost": {"wood": 100}},
	"torch": {"cat": "tools", "out": 1, "time": 3.0, "wb": 0, "bp": 0, "cost": {"wood": 30, "cloth": 10}},
	"flashlight": {"cat": "tools", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"metal_frag": 15, "glass": 1, "battery": 1, "wire": 1}},
	"wristwatch": {"cat": "tools", "out": 1, "time": 12.0, "wb": 1, "bp": 0, "cost": {"metal_frag": 20, "scrap": 10, "glass": 1, "tanned_leather": 1}},
	"club": {"cat": "weapons", "out": 1, "time": 6.0, "wb": 0, "bp": 0, "cost": {"wood": 60}},
	"bow": {"cat": "weapons", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"wood": 150, "cloth": 10, "rope": 1}},
	"arrow": {"cat": "ammo", "out": 2, "time": 2.0, "wb": 0, "bp": 0, "cost": {"wood": 25, "stones": 10}},
	"sword": {"cat": "weapons", "out": 1, "time": 16.0, "wb": 1, "bp": 40, "cost": {"blade": 2, "wood": 20, "tanned_leather": 1}},
	"machete": {"cat": "weapons", "out": 1, "time": 12.0, "wb": 1, "bp": 20, "cost": {"blade": 1, "wood": 15}},
	"pistol": {"cat": "weapons", "out": 1, "time": 20.0, "wb": 1, "bp": 75, "cost": {"metal_sheet": 1, "pipe": 1, "spring": 1, "wood": 20}},
	"shotgun": {"cat": "weapons", "out": 1, "time": 25.0, "wb": 1, "bp": 125, "cost": {"metal_sheet": 2, "pipe": 2, "wood": 50, "nails": 10}},
	"rifle": {"cat": "weapons", "out": 1, "time": 35.0, "wb": 2, "bp": 250, "cost": {"metal_sheet": 3, "pipe": 2, "spring": 2, "gears": 2, "wood": 60}},
	"att_flashlight": {"cat": "weapons", "out": 1, "time": 10.0, "wb": 1, "bp": 30, "cost": {"metal_frag": 15, "glass": 1, "battery": 1, "wire": 1}},
	"att_extmag": {"cat": "weapons", "out": 1, "time": 12.0, "wb": 1, "bp": 60, "cost": {"metal_sheet": 1, "spring": 1}},
	"att_laser": {"cat": "weapons", "out": 1, "time": 14.0, "wb": 2, "bp": 80, "cost": {"metal_frag": 25, "lens": 1, "battery": 1, "circuit": 1}},
	"att_holo": {"cat": "weapons", "out": 1, "time": 18.0, "wb": 2, "bp": 120, "cost": {"metal_frag": 35, "lens": 1, "glass": 1, "battery": 1, "circuit": 1}},
	"att_silencer": {"cat": "weapons", "out": 1, "time": 18.0, "wb": 2, "bp": 150, "cost": {"metal_frag": 40, "pipe": 1, "cloth": 10, "glue": 1}},
	"ammo_pistol": {"cat": "ammo", "out": 4, "time": 3.0, "wb": 1, "bp": 20, "cost": {"metal_frag": 5, "gunpowder": 5}},
	"ammo_shell": {"cat": "ammo", "out": 2, "time": 3.0, "wb": 1, "bp": 30, "cost": {"metal_frag": 4, "gunpowder": 8}},
	"ammo_rifle": {"cat": "ammo", "out": 3, "time": 4.0, "wb": 2, "bp": 100, "cost": {"metal_frag": 8, "gunpowder": 10}},
	"fishing_rod": {"cat": "tools", "out": 1, "time": 6.0, "wb": 0, "bp": 0, "cost": {"wood": 60, "cloth": 15}},
	"quiver": {"cat": "weapons", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "cost": {"tanned_leather": 2, "rope": 1}},
	"hide_vest": {"cat": "clothing", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"hide": 10, "cloth": 5}},
	"hide_hood": {"cat": "clothing", "out": 1, "time": 6.0, "wb": 0, "bp": 0, "cost": {"hide": 5, "cloth": 3}},
	"hide_pants": {"cat": "clothing", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"hide": 8, "cloth": 5}},
	"campfire": {"cat": "deploy", "out": 1, "time": 4.0, "wb": 0, "bp": 0, "cost": {"wood": 80, "stones": 20}},
	"bandage": {"cat": "medical", "out": 1, "time": 3.0, "wb": 0, "bp": 0, "cost": {"cloth": 4}},
	"medkit": {"cat": "medical", "out": 1, "time": 10.0, "wb": 1, "bp": 40, "cost": {"bandage": 3, "cloth": 10}},
	"burlap_hood": {"cat": "clothing", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "cost": {"cloth": 10}},
	"burlap_shirt": {"cat": "clothing", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "cost": {"cloth": 15}},
	"burlap_pants": {"cat": "clothing", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "cost": {"cloth": 15}},
	"wood_armor": {"cat": "clothing", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"planks": 10, "rope": 2}},
	"helmet": {"cat": "clothing", "out": 1, "time": 15.0, "wb": 1, "bp": 50, "cost": {"metal_sheet": 2, "cloth": 10, "tanned_leather": 1}},
	"armor": {"cat": "clothing", "out": 1, "time": 25.0, "wb": 1, "bp": 100, "cost": {"metal_sheet": 4, "cloth": 20, "rope": 2, "tanned_leather": 2}},
	"box": {"cat": "deploy", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"planks": 6, "nails": 10}},
	"furnace": {"cat": "deploy", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"stones": 200, "wood": 50, "cloth": 10}},
	"door_wood": {"cat": "deploy", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"planks": 10, "nails": 15}},
	"wall_spikes": {"cat": "deploy", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"wood": 200, "stones": 50, "rope": 1}},
	"lock": {"cat": "deploy", "out": 1, "time": 6.0, "wb": 0, "bp": 0, "cost": {"wood": 40, "nails": 5}},
	"cupboard": {"cat": "deploy", "out": 1, "time": 12.0, "wb": 0, "bp": 0, "cost": {"planks": 10, "nails": 20, "stones": 50}},
	"sleeping_bag": {"cat": "deploy", "out": 1, "time": 6.0, "wb": 0, "bp": 0, "cost": {"cloth": 30}},
	"bed": {"cat": "deploy", "out": 1, "time": 15.0, "wb": 1, "bp": 0, "cost": {"planks": 8, "nails": 15, "cloth": 40, "metal_frag": 20}},
	"workbench1": {"cat": "deploy", "out": 1, "time": 15.0, "wb": 0, "bp": 0, "cost": {"planks": 10, "nails": 20, "stones": 100, "scrap": 30}},
	"workbench2": {"cat": "deploy", "out": 1, "time": 30.0, "wb": 1, "bp": 0, "cost": {"metal_sheet": 6, "planks": 10, "nails": 30, "scrap": 150}},
	# 0.32: детали и заготовки. Самые ходовые — без верстака (доски, гвозди) или у огня (кожа, клей, стекло)
	"planks": {"cat": "parts", "out": 2, "time": 2.0, "wb": 0, "bp": 0, "cost": {"wood": 25}},
	"nails": {"cat": "parts", "out": 10, "time": 3.0, "wb": 0, "bp": 0, "cost": {"metal_frag": 5}},
	"tanned_leather": {"cat": "parts", "out": 1, "time": 6.0, "wb": 0, "bp": 0, "fire": true, "cost": {"hide": 2, "wood": 10}},
	"glue": {"cat": "parts", "out": 2, "time": 4.0, "wb": 0, "bp": 0, "fire": true, "cost": {"resin": 2, "charcoal": 2}},
	"glue_fish": {"cat": "parts", "item": "glue", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "fire": true, "cost": {"raw_fish": 1}},
	"glass": {"cat": "parts", "out": 1, "time": 6.0, "wb": 0, "bp": 0, "fire": true, "cost": {"stones": 20, "charcoal": 4}},
	"metal_sheet": {"cat": "parts", "out": 1, "time": 6.0, "wb": 1, "bp": 0, "cost": {"metal_frag": 25}},
	"wire": {"cat": "parts", "out": 3, "time": 4.0, "wb": 1, "bp": 0, "cost": {"metal_frag": 10}},
	"blade": {"cat": "parts", "out": 1, "time": 10.0, "wb": 1, "bp": 0, "cost": {"metal_frag": 35, "charcoal": 5}},
	"battery": {"cat": "parts", "out": 1, "time": 8.0, "wb": 1, "bp": 0, "cost": {"metal_frag": 10, "sulfur": 10, "charcoal": 5, "cloth": 2}},
	"rope": {"cat": "resources", "out": 1, "time": 3.0, "wb": 0, "bp": 0, "cost": {"cloth": 10}},
	# ламповое масло (0.18): жир с разделки + скипидар, перегнанный в печи из смолы хвойных
	"lamp_oil": {"cat": "resources", "out": 3, "time": 4.0, "wb": 0, "bp": 0, "cost": {"fat": 2, "turpentine": 1}},
	"oil_lamp": {"cat": "tools", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"metal_frag": 20, "glass": 1, "cloth": 4, "lamp_oil": 1}},
	"wall_lamp": {"cat": "deploy", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"metal_frag": 15, "glass": 1, "wire": 1, "wood": 20}},
	# 0.20: бочка для дождя, плот, моторная лодка
	"rain_barrel": {"cat": "deploy", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"planks": 6, "nails": 10, "metal_frag": 10}},
	"raft": {"cat": "deploy", "out": 1, "time": 20.0, "wb": 0, "bp": 0, "cost": {"wood": 300, "rope": 6, "cloth": 10, "glue": 2}},
	"motor_boat": {"cat": "deploy", "out": 1, "time": 40.0, "wb": 2, "bp": 120, "cost": {"metal_sheet": 8, "planks": 6, "gears": 4, "pipe": 2, "rope": 4, "glue": 2}},
	# 0.22: фермерство. fire — готовится только у горящего костра или печи; item — что получается, если не совпадает с ключом
	"planter": {"cat": "food", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"planks": 6, "nails": 6, "stones": 30}},
	"composter": {"cat": "food", "out": 1, "time": 6.0, "wb": 0, "bp": 0, "cost": {"planks": 4, "nails": 6}},
	"bucket": {"cat": "food", "out": 1, "time": 5.0, "wb": 0, "bp": 0, "cost": {"planks": 2, "metal_frag": 10}},
	# 0.33: пещеры — стекло из хрусталя, линза, хрустальный светильник
	"glass_crystal": {"cat": "parts", "item": "glass", "out": 2, "time": 4.0, "wb": 0, "bp": 0, "fire": true, "cost": {"crystal": 1}},
	"lens": {"cat": "parts", "out": 1, "time": 8.0, "wb": 1, "bp": 0, "cost": {"crystal": 2, "stones": 10}},
	"mirror": {"cat": "deploy", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"planks": 4, "glass": 2, "metal_frag": 10}},
	"crystal_lamp": {"cat": "deploy", "out": 1, "time": 12.0, "wb": 1, "bp": 0, "cost": {"crystal": 4, "glow_mushroom": 6, "metal_frag": 20, "lens": 1}},
	"rope_seaweed": {"cat": "resources", "item": "rope", "out": 1, "time": 3.0, "wb": 0, "bp": 0, "cost": {"seaweed": 8}},
	# 0.31: снаряжение ныряльщика и украшение из даров моря
	"diving_mask": {"cat": "clothing", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"metal_frag": 15, "glass": 1, "glue": 1, "cloth": 4}},
	"flippers": {"cat": "clothing", "out": 1, "time": 10.0, "wb": 0, "bp": 0, "cost": {"tanned_leather": 3, "wood": 30, "glue": 1}},
	"pearl_necklace": {"cat": "resources", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "cost": {"pearl": 3, "coral": 2, "rope": 1}},
	"rope_flax": {"cat": "resources", "item": "rope", "out": 1, "time": 3.0, "wb": 0, "bp": 0, "cost": {"flax_fiber": 4}},
	"veg_stew": {"cat": "food", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "fire": true, "cost": {"baked_potato": 2, "grilled_corn": 1, "herbs": 1, "water": 1}},
	"pumpkin_soup": {"cat": "food", "out": 1, "time": 8.0, "wb": 0, "bp": 0, "fire": true, "cost": {"baked_pumpkin": 1, "herbs": 1, "water": 1}},
	"corn_bread": {"cat": "food", "out": 2, "time": 6.0, "wb": 0, "bp": 0, "fire": true, "cost": {"corn": 3}},
	"berry_mors": {"cat": "food", "out": 1, "time": 3.0, "wb": 0, "bp": 0, "cost": {"berries": 4, "water": 1}},
	"gunpowder": {"cat": "resources", "out": 10, "time": 5.0, "wb": 1, "bp": 25, "cost": {"charcoal": 10, "sulfur": 10}},
	"gears": {"cat": "parts", "out": 1, "time": 10.0, "wb": 2, "bp": 40, "cost": {"metal_frag": 30, "scrap": 5}},
	"spring": {"cat": "parts", "out": 1, "time": 10.0, "wb": 2, "bp": 50, "cost": {"wire": 4, "metal_frag": 10}},
	"pipe": {"cat": "parts", "out": 1, "time": 12.0, "wb": 2, "bp": 60, "cost": {"metal_sheet": 2, "metal_frag": 5}},
	# 0.28: транспорт и нефть. Перегонный куб — без чертежа (бензин нужен и моторке)
	"refinery": {"cat": "deploy", "out": 1, "time": 20.0, "wb": 1, "bp": 0, "cost": {"metal_sheet": 3, "stones": 150, "wood": 50, "wire": 4}},
	"engine": {"cat": "parts", "out": 1, "time": 30.0, "wb": 2, "bp": 100, "cost": {"metal_sheet": 3, "gears": 3, "pipe": 2, "spring": 2, "wire": 4}},
	"pumpjack": {"cat": "deploy", "out": 1, "time": 30.0, "wb": 2, "bp": 120, "cost": {"engine": 1, "metal_sheet": 4, "planks": 10, "pipe": 2}},
	"motorbike": {"cat": "deploy", "out": 1, "time": 45.0, "wb": 2, "bp": 180, "cost": {"engine": 1, "metal_sheet": 4, "pipe": 2, "tanned_leather": 3, "battery": 1, "wire": 4}},
	"car": {"cat": "deploy", "out": 1, "time": 60.0, "wb": 2, "bp": 280, "cost": {"engine": 1, "metal_sheet": 10, "gears": 2, "pipe": 3, "planks": 10, "glass": 2, "battery": 1, "wire": 6, "circuit": 1}},
}

## Рецепты, которые до ветки изучений были известны сразу: старым сохранениям они выдаются при загрузке
const WERE_FREE := ["hatchet", "pickaxe", "ammo_pistol", "ammo_shell", "gunpowder"]

## Ветка изучений верстака: чертёж открывается за компоненты без образца,
## но только после предыдущих узлов ветки. [рецепт, цена, требования, колонка, ряд]
const TECH := {
	1: [
		["hatchet", 25, [], 1, 0], ["pickaxe", 25, ["hatchet"], 2, 0],
		["machete", 30, [], 1, 1], ["sword", 45, ["machete"], 2, 1],
		["medkit", 50, [], 1, 2],
		["helmet", 60, [], 1, 3], ["armor", 130, ["helmet"], 2, 3],
		["gunpowder", 35, [], 1, 4], ["ammo_pistol", 30, ["gunpowder"], 2, 4], ["pistol", 95, ["ammo_pistol"], 3, 4],
		["ammo_shell", 40, ["pistol"], 4, 4], ["shotgun", 160, ["ammo_shell"], 5, 4],
		["att_flashlight", 35, [], 1, 5], ["att_extmag", 65, ["att_flashlight"], 2, 5],
	],
	2: [
		["gears", 50, [], 1, 0], ["spring", 65, ["gears"], 2, 0], ["pipe", 80, ["spring"], 3, 0], ["motor_boat", 150, ["pipe"], 4, 0],
		["engine", 100, ["pipe"], 4, 1], ["motorbike", 180, ["engine"], 5, 1], ["car", 280, ["motorbike"], 6, 1], ["pumpjack", 120, ["engine"], 5, 0],
		["ammo_rifle", 125, [], 1, 2], ["rifle", 320, ["ammo_rifle", "spring"], 3, 2],
		["att_laser", 90, [], 1, 4], ["att_holo", 130, ["att_laser"], 2, 4], ["att_silencer", 160, ["att_holo"], 3, 4],
	],
}
const TECH_ROOT_ROW := {1: 2, 2: 2}

static func tech_node(level: int, rid: String) -> Array:
	for n in TECH[level]:
		if n[0] == rid:
			return n
	return []

## Уровень ветки, в которой лежит рецепт (0 — его нет в ветках)
static func tech_level_of(rid: String) -> int:
	for lvl in TECH:
		if not tech_node(lvl, rid).is_empty():
			return lvl
	return 0

## Причина, по которой узел ветки нельзя изучить ("" — можно)
static func tech_blocker(p, level: int, rid: String, wb: int) -> String:
	var n := tech_node(level, rid)
	if n.is_empty():
		return "Нет в ветке"
	if known(p, rid):
		return "Уже изучено"
	if wb < level:
		return "Нужен верстак ур. %d рядом" % level
	var miss: Array = []
	for req in n[2]:
		if not known(p, String(req)):
			miss.append(Items.item_name(String(req)))
	if not miss.is_empty():
		return "Сначала изучите: " + ", ".join(miss)
	if p.count("scrap") < int(n[1]):
		return "Не хватает компонентов"
	return ""

static func tech_unlock(p, level: int, rid: String, wb: int) -> bool:
	if tech_blocker(p, level, rid, wb) != "":
		return false
	p.take("scrap", int(tech_node(level, rid)[1]))
	p.known.append(rid)
	return true

## Что получается в печи из чего
## Целая рыба не жарится (0.18): её сначала разделывают на филе. Смола перегоняется в скипидар
const SMELT := {"metal_nugget": "metal_frag", "metal_ore": "metal_frag", "sulfur_ore": "sulfur", "fish_meat": "fish", "cave_fish": "fish", "crystal": "glass", "raw_meat": "cooked_meat", "resin": "turpentine",
	"potato": "baked_potato", "corn": "grilled_corn", "sweet_corn": "grilled_corn", "pumpkin": "baked_pumpkin"}
## 0.35: сколько выходит из одной единицы (по умолчанию 1)
const SMELT_N := {"metal_nugget": 20}
## Что можно жарить на костре (руду костёр не плавит)
const COOK := {"fish_meat": "fish", "cave_fish": "fish", "raw_meat": "cooked_meat", "potato": "baked_potato", "corn": "grilled_corn", "sweet_corn": "grilled_corn", "pumpkin": "baked_pumpkin"}

## 0.32: простые детали — при ремонте их цена разворачивается в сырьё (лист железа → фрагменты и т.п.)
const BASE_PARTS := ["planks", "nails", "tanned_leather", "glue", "metal_sheet"]

## Рецепт, по которому делается предмет ("" — только найти или купить)
static func recipe_for(id: String) -> String:
	if RECIPES.has(id):
		return id
	for rid in RECIPES:
		if out_id(rid) == id:
			return rid
	return ""

## Что получается по рецепту (у рецептов-вариантов, как верёвка из льна, ключ не совпадает с предметом)
static func out_id(rid: String) -> String:
	return String(RECIPES[rid].get("item", rid)) if RECIPES.has(rid) else rid

## Горит ли рядом с игроком костёр или печь (для блюд)
static func near_fire(p) -> bool:
	for f in p.game.world.fires:
		if (f as Vector3).distance_to(p.position) < 4.5:
			return true
	return false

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
	if bool(r.get("fire", false)) and not near_fire(p):
		return "Готовится у горящего костра или печи"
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
	p.give(out_id(rid), int(RECIPES[rid]["out"]), true)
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
