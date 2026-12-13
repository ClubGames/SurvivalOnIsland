@tool
class_name Inv
extends RefCounted
## Слоты инвентаря в стиле Rust. Слот — null или {"id": String, "n": int[, "mag": int]}.
## Массивы слотов: инвентарь игрока (24), пояс (6), одежда (3), ящики и сумки.

const WEAR_SLOTS := ["head", "chest", "legs", "feet"]
const WEAR_NAMES := {"head": "Голова", "chest": "Торс", "legs": "Ноги", "feet": "Ступни"}

## Слоты одежды (0.31: добавились ступни — для ласт). Старые сохранения с тремя слотами дополняются пустым
static func make_wear() -> Array:
	return make(WEAR_SLOTS.size())

static func wear_copy(src: Array) -> Array:
	var a := copy(src)
	while a.size() < WEAR_SLOTS.size():
		a.append(null)
	return a

static func make(n: int) -> Array:
	var a := []
	a.resize(n)
	return a

static func new_stack(id: String, n: int) -> Dictionary:
	var s := {"id": id, "n": n}
	if Items.WEAPONS.has(id) and not Items.WEAPONS[id]["melee"]:
		s["mag"] = 0
	return s

## Добавляет в уже существующие неполные стопки. Возвращает остаток.
static func add_existing(slots: Array, id: String, n: int) -> int:
	var mx := Items.stack_of(id)
	if mx <= 1:
		return n
	for s in slots:
		if n <= 0:
			break
		if s != null and s["id"] == id and int(s["n"]) < mx:
			var k := mini(n, mx - int(s["n"]))
			s["n"] = int(s["n"]) + k
			n -= k
	return n

## Кладёт в пустые слоты. Возвращает остаток.
static func add_empty(slots: Array, id: String, n: int) -> int:
	var mx := Items.stack_of(id)
	for i in slots.size():
		if n <= 0:
			break
		if slots[i] == null:
			var k := mini(n, mx)
			slots[i] = new_stack(id, k)
			n -= k
	return n

static func add(slots: Array, id: String, n: int) -> int:
	return add_empty(slots, id, add_existing(slots, id, n))

## Кладёт готовую стопку (сохраняя магазин оружия). Возвращает остаток штук.
static func add_stack(slots: Array, st: Dictionary) -> int:
	if Items.stack_of(st["id"]) <= 1:
		for i in slots.size():
			if slots[i] == null:
				slots[i] = st.duplicate(true)
				return 0
		return int(st["n"])
	return add(slots, st["id"], int(st["n"]))

static func count(slots: Array, id: String) -> int:
	var c := 0
	for s in slots:
		if s != null and s["id"] == id:
			c += int(s["n"])
	return c

## Забирает до n штук. Возвращает, сколько забрано.
static func remove(slots: Array, id: String, n: int) -> int:
	var got := 0
	for i in slots.size():
		if got >= n:
			break
		var s = slots[i]
		if s != null and s["id"] == id:
			var k := mini(n - got, int(s["n"]))
			s["n"] = int(s["n"]) - k
			got += k
			if int(s["n"]) <= 0:
				slots[i] = null
	return got

static func is_empty(slots: Array) -> bool:
	for s in slots:
		if s != null:
			return false
	return true

static func used(slots: Array) -> int:
	var c := 0
	for s in slots:
		if s != null:
			c += 1
	return c

static func free_slots(slots: Array) -> int:
	return slots.size() - used(slots)

## Словарь {id: count} → слоты (лут из таблиц, старые сохранения)
static func from_dict(d: Dictionary, size: int = 12) -> Array:
	var need := 0
	for id in d:
		if Items.ITEMS.has(id) or Items.WEAPONS.has(id):
			need += int(ceil(float(d[id]) / float(Items.stack_of(id))))
	var slots := make(maxi(size, need))
	for id in d:
		if (Items.ITEMS.has(id) or Items.WEAPONS.has(id)) and int(d[id]) > 0:
			add(slots, id, int(d[id]))
	return slots

static func to_dict(slots: Array) -> Dictionary:
	var d := {}
	for s in slots:
		if s != null:
			d[s["id"]] = int(d.get(s["id"], 0)) + int(s["n"])
	return d

## Сортировка: сначала оружие и инструменты, затем по категориям и названию
static func sort(slots: Array) -> void:
	var list: Array = []
	for s in slots:
		if s != null:
			list.append(s)
	var merged: Array = []
	for s in list:
		if Items.stack_of(s["id"]) > 1:
			var left := add_existing(merged, s["id"], int(s["n"]))
			if left > 0:
				merged.append(new_stack(s["id"], left))
		else:
			merged.append(s)
	merged.sort_custom(func(a, b): return _sort_key(a["id"]) < _sort_key(b["id"]))
	for i in slots.size():
		slots[i] = merged[i] if i < merged.size() else null

static func _sort_key(id: String) -> String:
	var it: Dictionary = Items.ITEMS.get(id, {})
	var g := "9"
	if it.get("weapon", false):
		g = "0"
	elif it.has("wear"):
		g = "1"
	elif it.has("use"):
		g = "2"
	elif it.get("ammo", false):
		g = "3"
	elif it.has("deploy"):
		g = "4"
	elif it.get("stack", 1) >= 1000:
		g = "6"
	else:
		g = "5"
	return g + String(it.get("name", id))

static func copy(slots: Array) -> Array:
	return slots.duplicate(true)
