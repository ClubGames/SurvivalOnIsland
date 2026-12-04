class_name Items
extends RefCounted
## Предметы, оружие, таблицы лута и ассортимент торговцев

const ITEMS := {
	"scrap": {"name": "Ржавые компоненты", "icon": "⚙", "desc": "Главная валюта острова.", "price": 1.0},
	"bandage": {"name": "Бинт", "icon": "✚", "desc": "Восстанавливает 25 здоровья.", "use": {"hp": 25}, "price": 6.0},
	"medkit": {"name": "Аптечка", "icon": "✙", "desc": "Восстанавливает 70 здоровья.", "use": {"hp": 70}, "price": 30.0},
	"canned": {"name": "Консервы", "icon": "▣", "desc": "Сытость +40.", "use": {"food": 40}, "price": 8.0},
	"coconut": {"name": "Кокос", "icon": "●", "desc": "Сытость +12, жажда +15.", "use": {"food": 12, "water": 15}, "price": 3.0},
	"berries": {"name": "Ягоды", "icon": "❀", "desc": "Сытость +8, жажда +4.", "use": {"food": 8, "water": 4}, "price": 2.0},
	"fish": {"name": "Жареная рыба", "icon": "◆", "desc": "Сытость +35.", "use": {"food": 35}, "price": 7.0},
	"water": {"name": "Бутылка воды", "icon": "▼", "desc": "Жажда +45.", "use": {"water": 45}, "price": 5.0},
	"ammo_pistol": {"name": "Патроны (пистолет)", "icon": "•", "desc": "Для самодельного пистолета.", "price": 1.2, "ammo": true},
	"ammo_shell": {"name": "Дробь", "icon": "◉", "desc": "Для двустволки.", "price": 2.5, "ammo": true},
	"ammo_rifle": {"name": "Патроны (винтовка)", "icon": "▸", "desc": "Для винтовки.", "price": 2.5, "ammo": true},
	"armor": {"name": "Самодельная броня", "icon": "⛨", "desc": "Снижает урон на 35%. Надевается сама.", "price": 120.0},
	"rope": {"name": "Верёвка", "icon": "∞", "desc": "Ценится у жителей.", "price": 6.0},
	"gears": {"name": "Шестерёнки", "icon": "✲", "desc": "Старый механизм. Можно продать.", "price": 10.0},
	"watch": {"name": "Золотые часы", "icon": "◷", "desc": "Ценная вещь. Можно продать.", "price": 35.0},
	"club": {"name": "Дубина", "icon": "╱", "desc": "Палка с ржавыми гвоздями.", "weapon": true, "price": 15.0},
	"machete": {"name": "Мачете", "icon": "⟋", "desc": "Быстрое и смертоносное.", "weapon": true, "price": 45.0},
	"pistol": {"name": "Самодельный пистолет", "icon": "⌐", "desc": "Ненадёжный, но стреляет.", "weapon": true, "price": 90.0},
	"shotgun": {"name": "Двустволка", "icon": "═", "desc": "Разносит всё вблизи.", "weapon": true, "price": 170.0},
	"rifle": {"name": "Винтовка", "icon": "━", "desc": "Точная и дальнобойная.", "weapon": true, "price": 280.0},
}

const WEAPONS := {
	"fists": {"name": "Кулаки", "melee": true, "damage": 9.0, "range": 2.0, "rate": 0.5, "slot": 1},
	"club": {"name": "Дубина", "melee": true, "damage": 24.0, "range": 2.5, "rate": 0.75, "slot": 2},
	"machete": {"name": "Мачете", "melee": true, "damage": 38.0, "range": 2.6, "rate": 0.55, "slot": 3},
	"pistol": {"name": "Самодельный пистолет", "melee": false, "damage": 28.0, "range": 90.0, "rate": 0.3, "mag": 8, "reload": 1.6, "ammo": "ammo_pistol", "spread": 0.018, "pellets": 1, "slot": 4, "auto": false},
	"shotgun": {"name": "Двустволка", "melee": false, "damage": 16.0, "range": 32.0, "rate": 0.9, "mag": 2, "reload": 2.2, "ammo": "ammo_shell", "spread": 0.085, "pellets": 8, "slot": 5, "auto": false},
	"rifle": {"name": "Винтовка", "melee": false, "damage": 70.0, "range": 250.0, "rate": 1.1, "mag": 5, "reload": 2.5, "ammo": "ammo_rifle", "spread": 0.003, "pellets": 1, "slot": 6, "auto": false},
}

const TABLES := {
	"common": [["bandage", 10, 1, 2], ["canned", 10, 1, 2], ["water", 10, 1, 2], ["rope", 6, 1, 2], ["gears", 5, 1, 1],
		["ammo_pistol", 6, 4, 10], ["ammo_shell", 3, 2, 5], ["club", 3, 1, 1], ["berries", 4, 2, 4]],
	"rare": [["medkit", 8, 1, 1], ["ammo_pistol", 10, 8, 16], ["ammo_shell", 8, 4, 8], ["ammo_rifle", 6, 4, 10],
		["machete", 4, 1, 1], ["pistol", 4, 1, 1], ["shotgun", 2, 1, 1], ["rifle", 1, 1, 1], ["watch", 4, 1, 1], ["armor", 2, 1, 1]],
	"bandit": [["ammo_pistol", 10, 3, 9], ["ammo_shell", 5, 2, 4], ["bandage", 8, 1, 2], ["canned", 6, 1, 1], ["water", 6, 1, 1],
		["rope", 6, 1, 2], ["watch", 2, 1, 1], ["machete", 1, 1, 1], ["pistol", 1, 1, 1]],
}

const SHOPS := {
	"weapons": {"title": "Оружейник", "greet": "Железо не врёт, друг. Компоненты есть?",
		"stock": [["club", 1], ["machete", 1], ["pistol", 1], ["shotgun", 1], ["rifle", 1], ["ammo_pistol", 10], ["ammo_shell", 6], ["ammo_rifle", 5], ["armor", 1]]},
	"medic": {"title": "Знахарка", "greet": "Опять ранен? Садись, подлатаем.",
		"stock": [["bandage", 1], ["medkit", 1], ["water", 1]]},
	"food": {"title": "Рыбак", "greet": "Свежий улов! Ну... почти свежий.",
		"stock": [["fish", 1], ["canned", 1], ["coconut", 1], ["water", 1], ["rope", 1]]},
}

static func _roll_table(table: Array) -> Array:
	var total := 0
	for e in table:
		total += int(e[1])
	var r := randf() * total
	for e in table:
		r -= float(e[1])
		if r <= 0.0:
			return [e[0], randi_range(int(e[2]), int(e[3]))]
	return [table[0][0], int(table[0][2])]

static func roll_loot(kind: String) -> Dictionary:
	var items := {}
	var add := func(pair: Array) -> void:
		items[pair[0]] = int(items.get(pair[0], 0)) + int(pair[1])
	match kind:
		"wood":
			add.call(["scrap", randi_range(3, 11)])
			for i in randi_range(1, 3):
				add.call(_roll_table(TABLES["common"]))
		"barrel":
			add.call(["scrap", randi_range(2, 7)])
			if randf() < 0.35:
				add.call(_roll_table(TABLES["common"]))
		"military":
			add.call(["scrap", randi_range(10, 27)])
			add.call(_roll_table(TABLES["rare"]))
			if randf() < 0.6:
				add.call(_roll_table(TABLES["rare"]))
			add.call(_roll_table(TABLES["common"]))
		"bandit":
			add.call(["scrap", randi_range(2, 10)])
			if randf() < 0.8:
				add.call(_roll_table(TABLES["bandit"]))
		"zombie":
			if randf() < 0.35:
				add.call(["scrap", randi_range(1, 3)])
		"wreck":
			items = {"scrap": 5, "club": 1, "bandage": 2, "water": 1, "canned": 1}
	return items

static func price_of(id: String, count: int = 1) -> int:
	return maxi(1, roundi(float(ITEMS[id]["price"]) * count))

static func sell_price_of(id: String, count: int = 1) -> int:
	return maxi(1, floori(float(ITEMS[id]["price"]) * count * 0.4))

static func item_name(id: String) -> String:
	return String(ITEMS[id]["name"]) if ITEMS.has(id) else id
