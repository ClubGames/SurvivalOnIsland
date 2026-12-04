class_name SaveGame
extends RefCounted
## Сохранение и загрузка партии.
## Остров заново генерируется из сида, поэтому сохраняется только то, что меняется в игре:
## время, игрок, сундуки, кусты, подобранные предметы, сумки с лутом, NPC и банды.
## Формат — бинарный store_var: типы Vector3/int сохраняются как есть.

const DIR := "user://"
const FILE := "save.dat"
const VERSION := 2   # 2 — инвентарь из слотов, постройки, крафт (версия 1 загружается с переносом)

static func path() -> String:
	return DIR + FILE

static func exists() -> bool:
	return FileAccess.file_exists(path())

static func remove() -> void:
	var d := DirAccess.open(DIR)
	if d != null and d.file_exists(FILE):
		d.remove(FILE)

static func read() -> Dictionary:
	if not exists():
		return {}
	var f := FileAccess.open(path(), FileAccess.READ)
	if f == null:
		return {}
	var data = f.get_var(false)
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = data
	if int(d.get("version", 0)) < 1 or int(d.get("version", 0)) > VERSION:
		return {}
	return d

## Пишем во временный файл и переименовываем — сохранение не побьётся, если игра упадёт посреди записи
static func write(data: Dictionary) -> bool:
	var tmp := FILE + ".tmp"
	var f := FileAccess.open(DIR + tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Не удалось открыть файл сохранения: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_var(data, false)
	f.close()
	var d := DirAccess.open(DIR)
	if d == null:
		return false
	if d.file_exists(FILE):
		d.remove(FILE)
	return d.rename(tmp, FILE) == OK

static func summary(d: Dictionary) -> String:
	if d.is_empty():
		return ""
	var h: float = d.get("hour", 0.0)
	return "День %d, %02d:%02d · сид %d · сохранено %s" % [int(d.get("day", 1)), int(h), int(fmod(h, 1.0) * 60.0), int(d.get("seed", 0)), String(d.get("saved_str", "")).replace("T", " ")]

static func _mon_index(mons: Array, v) -> int:
	for i in mons.size():
		if is_same(mons[i], v):
			return i
	return -1

# ---------------- сбор состояния ----------------
static func collect(g) -> Dictionary:
	var p: Player = g.player
	var d := {
		"version": VERSION,
		"seed": int(g.seed_v),
		"hour": float(g.hour),
		"day": int(g.day),
		"elapsed": float(g.elapsed),
		"was_night": bool(g.was_night),
		"timers": [float(g.zombie_timer), float(g.gang_timer), float(g.vill_timer), float(g.guard_timer)],
		"stats": (g.stats as Dictionary).duplicate(),
		"cage_used": (g.cage_used as Array).duplicate(),
		"saved_str": Time.get_datetime_string_from_system(false, true),
		"player": {
			"pos": p.position, "yaw": p.yaw, "pitch": p.pitch,
			"hp": p.hp, "food": p.food, "water": p.water, "stamina": p.stamina,
			"main": Inv.copy(p.main), "belt": Inv.copy(p.belt), "wear": Inv.copy(p.wear), "sel": p.sel,
			"known": p.known.duplicate(), "queue": p.queue.duplicate(true), "flash": p.flash_on,
		},
	}
	# объекты мира
	var objs := {}
	var present: Array = []
	var bags: Array = []
	var n_uid := 0
	for it in g.world.interactables:
		if it.has("uid"):
			var uid: int = it["uid"]
			present.append(uid)
			match String(it["type"]):
				"container":
					objs[uid] = {"items": Inv.copy(it["items"]), "empty": it["empty"], "timer": it["timer"], "looted": bool(it.get("looted", false))}
				"bush", "plant", "collect":
					objs[uid] = {"has": it["has"], "timer": it["timer"]}
		elif String(it["type"]) == "container":
			var node: Node3D = it["node"]
			bags.append({"pos": node.position, "name": it["name"], "items": Inv.copy(it["items"]), "life": float(it.get("life", 300.0))})
	n_uid = int(g.world.n_uid)
	d["n_uid"] = n_uid
	var deps: Array = []
	for dp in g.deploys:
		deps.append({"kind": dp["kind"], "pos": dp["base"], "rot": float(dp["rot"]), "items": Inv.copy(dp["items"]) if dp.has("items") else [],
			"lit": bool(dp.get("lit", false)), "t": float(dp.get("t", 0.0))})
	d["deploys"] = deps
	d["objs"] = objs
	d["present"] = present
	d["bags"] = bags
	d["n_monuments"] = (g.world.monuments as Array).size()
	# деревья и глыбы: недобитые и срубленные
	d["harvest"] = g.world.harvest_state()
	d["n_harvest"] = (g.world.harvest_all as Array).size()
	# банды
	var gang_list: Array = []
	for gg in g.gangs:
		if gg.is_alive():
			gang_list.append(gg)
	var gangs: Array = []
	for gg in gang_list:
		var members: Array = []
		for m in gg.members:
			if is_instance_valid(m) and m.alive and not m.removed:
				members.append({"pos": m.position, "yaw": m.rotation.y, "hp": m.hp, "wid": m.wid})
		var st: String = gg.state
		gangs.append({"state": "patrol" if st == "hunt" else st, "wp": gg.wp, "wp_is_gate": gg.wp_is_gate, "timer": gg.timer, "hunt_cool": gg.hunt_cool, "members": members})
	d["gangs"] = gangs
	# NPC (торговцы создаются заново, бандиты из банд — выше)
	var mons: Array = g.world.monuments
	var list: Array = []
	for a in g.actors:
		if not is_instance_valid(a) or a.removed or not a.alive:
			continue
		if a is Zombie:
			list.append({"t": "zombie", "pos": a.position, "yaw": a.rotation.y, "hp": a.hp, "rising": a.state == "rising"})
		elif a is Villager:
			var gi := -1
			if a.captor != null:
				gi = gang_list.find(a.captor)
			list.append({"t": "villager", "v": _mon_index(mons, a.village), "pos": a.position, "yaw": a.rotation.y, "hp": a.hp,
				"name": a.display_name, "state": a.state, "slot": a.cage_slot, "cage_pos": a.cage_pos,
				"path": (a.path as Array).duplicate(), "gang": gi})
		elif a is Bandit and a.gang == null:
			list.append({"t": "guard", "pos": a.position, "yaw": a.rotation.y, "hp": a.hp, "wid": a.wid, "guard": a.guard_pos})
	d["actors"] = list
	return d

# ---------------- восстановление ----------------
## Вызывается из Main._init_game после генерации острова, создания игрока и торговцев
static func apply(g, d: Dictionary) -> void:
	g.hour = float(d["hour"])
	g.day = int(d["day"])
	g.elapsed = float(d["elapsed"])
	g.was_night = bool(d["was_night"])
	var tm: Array = d["timers"]
	g.zombie_timer = float(tm[0])
	g.gang_timer = float(tm[1])
	g.vill_timer = float(tm[2])
	g.guard_timer = float(tm[3])
	g.stats = (d["stats"] as Dictionary).duplicate()
	g.cage_used = (d["cage_used"] as Array).duplicate()

	var pd: Dictionary = d["player"]
	var p: Player = g.player
	p.position = pd["pos"]
	p.velocity = Vector3.ZERO
	p.yaw = float(pd["yaw"])
	p.pitch = float(pd["pitch"])
	p.rotation.y = p.yaw
	p.camera.rotation.x = p.pitch
	p.hp = float(pd["hp"])
	p.food = float(pd["food"])
	p.water = float(pd["water"])
	p.stamina = float(pd["stamina"])
	p.flash_on = bool(pd["flash"])
	if pd.has("main"):
		p.main = Inv.copy(pd["main"])
		p.belt = Inv.copy(pd["belt"])
		p.wear = Inv.copy(pd["wear"])
		p.sel = int(pd["sel"])
		p.known = (pd["known"] as Array).duplicate()
		p.queue = (pd["queue"] as Array).duplicate(true)
	else:
		# перенос сохранения версии 1: словарь предметов и список оружия → слоты
		p.main = Inv.make(24)
		p.belt = Inv.make(6)
		p.wear = Inv.make(3)
		p.give("rock", 1, true)
		for wid in pd.get("weapons", []):
			if wid != "fists":
				p.give(String(wid), 1, true)
		var inv: Dictionary = pd.get("inv", {})
		for id in inv:
			p.give(String(id), int(inv[id]), true)
		var mags: Dictionary = pd.get("mag", {})
		for s in p.belt + p.main:
			if s != null and mags.has(s["id"]):
				s["mag"] = int(mags[s["id"]])
		p.sel = 0
	p.weapon = ""
	p.held_id = "-"
	p.changed()

	# объекты мира: если генерация вдруг дала другой набор (другая версия игры) — не трогаем их
	var mons: Array = g.world.monuments
	var objs: Dictionary = d["objs"]
	var present := {}
	for u in d["present"]:
		present[int(u)] = true
	var compatible: bool = int(d.get("n_monuments", -1)) == mons.size()
	# объекты, появившиеся в новой версии игры (uid за пределами старого списка), не трогаем
	var old_n := int(d.get("n_uid", -1))
	if old_n < 0:
		for u in present:
			old_n = maxi(old_n, int(u) + 1)
	if compatible:
		for it in (g.world.interactables as Array).duplicate():
			if not it.has("uid"):
				continue
			var uid: int = it["uid"]
			if uid >= old_n:
				continue
			if not present.has(uid):
				g.remove_interactable(it)
				continue
			if objs.has(uid):
				var o: Dictionary = objs[uid]
				if String(it["type"]) == "container":
					it["items"] = Inv.from_dict(o["items"], 12) if o["items"] is Dictionary else Inv.copy(o["items"])
					it["empty"] = o["empty"]
					it["timer"] = o["timer"]
					it["looted"] = bool(o.get("looted", false))
				elif String(it["type"]) == "bush":
					it["has"] = o["has"]
					it["timer"] = o["timer"]
					if not it["has"]:
						g.world.set_berries(it, false)
				elif String(it["type"]) == "plant" or String(it["type"]) == "collect":
					it["timer"] = o["timer"]
					g.world.set_plant(it, bool(o["has"]))
		if int(d.get("n_harvest", -1)) == (g.world.harvest_all as Array).size():
			g.world.apply_harvest_state(d.get("harvest", []))
	else:
		push_warning("Сохранение от другой версии острова: сундуки сброшены")
	for b in d["bags"]:
		g.drop_bag(b["pos"], (b["items"] as Dictionary).duplicate() if b["items"] is Dictionary else Inv.copy(b["items"]), b["name"])
		var last: Dictionary = g.world.interactables.back()
		last["life"] = float(b["life"])

	# постройки
	for dd in d.get("deploys", []):
		var dp := Deploy.spawn(g, String(dd["kind"]), dd["pos"], float(dd["rot"]))
		if dp.has("items"):
			dp["items"] = Inv.copy(dd["items"])
		g.deploys.append(dp)
		g.world.interactables.append(dp)
		if dp.has("t"):
			dp["t"] = float(dd.get("t", 0.0))
		if dd.get("lit", false):
			Deploy.set_lit(g, dp, true)

	# банды
	var gangs: Array = []
	if not (g.base_mon as Dictionary).is_empty():
		for gd in d["gangs"]:
			var gg := Gang.new(g, g.base_mon, 0)
			gg.state = gd["state"]
			gg.wp = gd["wp"]
			gg.wp_is_gate = gd["wp_is_gate"]
			gg.timer = float(gd["timer"])
			gg.hunt_cool = float(gd["hunt_cool"])
			for md in gd["members"]:
				var m := Bandit.new()
				m.setup_bandit(g, md["pos"], gg, null, String(md["wid"]))
				m.hp = float(md["hp"])
				m.rotation.y = float(md["yaw"])
				gg.members.append(m)
				g.actors.append(m)
			gangs.append(gg)
			if not gg.members.is_empty():
				g.gangs.append(gg)

	# NPC
	var villages: Array = g.world.monuments_of("village")
	for e in d["actors"]:
		match String(e["t"]):
			"zombie":
				var z := Zombie.new()
				z.setup_zombie(g, e["pos"], g.day)
				z.hp = float(e["hp"])
				z.rotation.y = float(e["yaw"])
				if not e["rising"]:
					z.state = "hunt"
					z.y_offset = 0.0
					z.collision_layer = 2
				g.actors.append(z)
			"guard":
				if (g.base_mon as Dictionary).is_empty():
					continue
				var b := Bandit.new()
				b.setup_bandit(g, e["pos"], null, e["guard"], String(e["wid"]))
				b.hp = float(e["hp"])
				b.rotation.y = float(e["yaw"])
				g.actors.append(b)
			"villager":
				var vi: int = e["v"]
				var village: Dictionary
				if vi >= 0 and vi < mons.size() and String(mons[vi]["type"]) == "village":
					village = mons[vi]
				elif not villages.is_empty():
					village = villages[0]
				else:
					continue
				var vl := Villager.new()
				vl.setup_villager(g, village, e["pos"])
				vl.display_name = e["name"]
				vl.hp = float(e["hp"])
				vl.rotation.y = float(e["yaw"])
				vl.cage_slot = int(e["slot"])
				vl.cage_pos = e["cage_pos"]
				vl.path = (e["path"] as Array).duplicate()
				var st: String = e["state"]
				if st == "captive":
					var gi: int = e["gang"]
					if gi >= 0 and gi < gangs.size() and not (gangs[gi].members as Array).is_empty():
						vl.captor = gangs[gi]
						gangs[gi].captives.append(vl)
						vl.pose = "captive"
					else:
						st = "abandoned"
				vl.state = st
				g.actors.append(vl)
