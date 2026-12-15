class_name SaveGame
extends RefCounted
## Сохранение и загрузка партии.
## Остров заново генерируется из сида, поэтому сохраняется только то, что меняется в игре:
## время, игрок, сундуки, кусты, подобранные предметы, сумки с лутом, NPC и банды.
## Формат — бинарный store_var: типы Vector3/int сохраняются как есть.

const DIR := "user://"
const FILE := "save.dat"               # старое единственное сохранение (до слотов)
const SLOTS := "user://saves/"         # сохранения: <слот>.sav + <слот>.meta (JSON для списка)
const VERSION := 12  # 12 — погода, лодки (прочность и топливо), сюжет (этап — вместе с заданиями); островки и вещи сюжета идут после старых номеров, так что сохранения 11 загружаются целиком; 11 — бананы растут на растениях, плоды на кактусах, смола на стволах (находки 0.18 другие — их состояние из 10 не берётся); 10 — тела с инвентарём, температура, отравление, лампы и светильники (сохранения 9 загружаются целиком); 9 — большой остров с биомами (старые сохранения переносят только прогресс игрока); 8 — задания жителей, репутация, стражник-компаньон; 7 — двери с ключ-картами, рубильники и взлом ящиков на монументах; 6 — животные (олени, кабаны, стаи волков); 5 — виды банд, главарь, стража деревень, бандитские исследования; 4 — дома и метки на карте; 3 — ветка изучений; 2 — инвентарь из слотов, постройки, крафт (1 и 2 загружаются с переносом)

# ---------------- файлы ----------------
static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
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
static func _write_file(path: String, data: Variant, as_json: bool = false) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Не удалось открыть файл сохранения: %s" % error_string(FileAccess.get_open_error()))
		return false
	if as_json:
		f.store_string(JSON.stringify(data))
	else:
		f.store_var(data, false)
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK

static func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(SLOTS):
		DirAccess.make_dir_recursive_absolute(SLOTS)

# ---------------- слоты ----------------
static func new_slot_id() -> String:
	_ensure_dir()
	var base := "s%d" % int(Time.get_unix_time_from_system() * 1000.0)
	var id := base
	var k := 1
	while FileAccess.file_exists(SLOTS + id + ".sav"):
		k += 1
		id = "%s_%d" % [base, k]
	return id

static func slot_exists(slot: String) -> bool:
	return slot != "" and FileAccess.file_exists(SLOTS + slot + ".sav")

static func _meta_of(slot: String, d: Dictionary) -> Dictionary:
	return {"slot": slot, "name": String(d.get("name", "Сохранение")), "day": int(d.get("day", 1)), "hour": float(d.get("hour", 0.0)),
		"seed": int(d.get("seed", 0)), "saved_str": String(d.get("saved_str", "")), "saved_unix": float(d.get("saved_unix", 0.0))}

static func write_slot(slot: String, data: Dictionary) -> bool:
	_ensure_dir()
	if not _write_file(SLOTS + slot + ".sav", data):
		return false
	_write_file(SLOTS + slot + ".meta", _meta_of(slot, data), true)
	return true

static func read_slot(slot: String) -> Dictionary:
	if slot == "":
		return {}
	return _read_file(SLOTS + slot + ".sav")

static func delete_slot(slot: String) -> void:
	for ext in [".sav", ".meta", ".sav.tmp", ".meta.tmp"]:
		if FileAccess.file_exists(SLOTS + slot + ext):
			DirAccess.remove_absolute(SLOTS + slot + ext)

## Список сохранений, новые сверху. Читает маленькие .meta; если .meta нет — сам файл сохранения.
static func list_slots() -> Array:
	migrate_legacy()
	var out: Array = []
	var dir := DirAccess.open(SLOTS)
	if dir == null:
		return out
	for fn in dir.get_files():
		if not fn.ends_with(".sav"):
			continue
		var slot := fn.get_basename()
		var meta := {}
		var mp := SLOTS + slot + ".meta"
		if FileAccess.file_exists(mp):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(mp))
			if typeof(parsed) == TYPE_DICTIONARY:
				meta = parsed
		if meta.is_empty():
			var d := read_slot(slot)
			if d.is_empty():
				continue
			meta = _meta_of(slot, d)
			_write_file(mp, meta, true)
		meta["slot"] = slot
		out.append(meta)
	out.sort_custom(func(x, y): return float(x.get("saved_unix", 0.0)) > float(y.get("saved_unix", 0.0)))
	return out

static func latest_slot() -> String:
	var l := list_slots()
	return "" if l.is_empty() else String(l[0]["slot"])

## Старое единственное сохранение user://save.dat переносится в слот «Старое сохранение».
## Сам файл остаётся рядом как save.dat.bak.
static func migrate_legacy() -> void:
	if not FileAccess.file_exists(DIR + FILE):
		return
	var d := _read_file(DIR + FILE)
	if d.is_empty():
		return
	var slot := "legacy"
	var k := 1
	while slot_exists(slot):
		k += 1
		slot = "legacy_%d" % k
	d["name"] = "Старое сохранение"
	var mt := FileAccess.get_modified_time(DIR + FILE)
	d["saved_unix"] = float(mt if mt > 0 else Time.get_unix_time_from_system())
	if write_slot(slot, d):
		if FileAccess.file_exists(DIR + FILE + ".bak"):
			DirAccess.remove_absolute(DIR + FILE + ".bak")
		DirAccess.rename_absolute(DIR + FILE, DIR + FILE + ".bak")
		print("Старое сохранение перенесено в слот ", slot)

## Совместимость: последнее сохранение
static func exists() -> bool:
	return latest_slot() != ""

static func read() -> Dictionary:
	return read_slot(latest_slot())

static func summary(d: Dictionary) -> String:
	if d.is_empty():
		return ""
	var h: float = d.get("hour", 0.0)
	return "День %d, %02d:%02d · сид %d · %s" % [int(d.get("day", 1)), int(h), int(fmod(h, 1.0) * 60.0), int(d.get("seed", 0)), String(d.get("saved_str", "")).replace("T", " ")]

static func _mon_index(mons: Array, v) -> int:
	for i in mons.size():
		if is_same(mons[i], v):
			return i
	return -1

# ---------------- сбор состояния ----------------
## Состояние объектов мира: сундуки, кусты, сумки, постройки, ресурсы. Нужно и сохранению, и игрокам, подключающимся по сети.
static func collect_world(g, for_net: bool) -> Dictionary:
	var d := {}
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
					if it.has("at"):
						objs[uid]["at"] = (it["at"] as Array).duplicate()
						objs[uid]["model"] = String(it["model"])
					if it.has("hack"):
						objs[uid]["hs"] = int(it["hack_state"])
						objs[uid]["ht"] = float(it["hack_t"])
					if it.has("sealed"):
						objs[uid]["sealed"] = bool(it["sealed"])
						objs[uid]["seq"] = Caves.puzzle_seq(it)
				"mondoor":
					if not it.has("exit_of"):
						objs[uid] = {"open": bool(it["open"]), "timer": float(it["timer"])}
				"switch":
					objs[uid] = {"on": bool(it["on"]), "timer": float(it["timer"])}
				"bush", "plant", "collect":
					objs[uid] = {"has": it["has"], "timer": it["timer"]}
		elif String(it["type"]) == "container":
			var node = it["node"]
			if node == null or not is_instance_valid(node):
				continue
			var bk := String(it.get("kind", "bag"))
			if bk == "body":
				# тело NPC сохраняется лежащим телом (зверь — сумкой с добычей); пустые тела не храним
				if Inv.is_empty(it["items"]):
					continue
				bk = "bag" if bool(it.get("animal", false)) else "corpse"
			bags.append({"pos": (node as Node3D).position, "name": it["name"], "items": Inv.copy(it["items"]), "life": float(it.get("life", 300.0)), "nid": int(it.get("nid", -1)), "kind": bk})
	n_uid = int(g.world.n_uid)
	d["n_uid"] = n_uid
	d["uid_sig"] = int(g.world.uid_sig)
	d["uid_sig_legacy"] = int(g.world.uid_sig_legacy)
	d["harvest_sig"] = int(g.world.harvest_sig)
	var deps: Array = []
	for dp in g.deploys:
		deps.append({"kind": dp["kind"], "pos": dp["base"], "rot": float(dp["rot"]), "items": Inv.copy(dp["items"]) if dp.has("items") else [],
			"lit": bool(dp.get("lit", false)), "t": float(dp.get("t", 0.0)), "nid": int(dp.get("nid", -1)), "owner": String(dp.get("owner", "")),
			"hp": float(dp.get("hp", 0.0)), "fuel": float(dp.get("fuel", 0.0)), "farm": Farm.pack(dp) if dp.has("plants") else {}})
	d["deploys"] = deps
	var blds: Array = []
	for b in g.builds:
		blds.append(Building.data_of(b))
	d["builds"] = blds
	d["objs"] = objs
	d["present"] = present
	d["bags"] = bags
	d["n_monuments"] = (g.world.monuments as Array).size()
	# деревья и глыбы: недобитые и срубленные
	d["harvest"] = g.world.harvest_state()
	d["n_harvest"] = (g.world.harvest_all as Array).size()
	if for_net:
		d["net"] = true
	return d

static func collect(g) -> Dictionary:
	var p: Player = g.player
	var d := {
		"version": VERSION,
		"seed": int(g.seed_v),
		"tgen": int(g.world.terrain.gen),
		"hour": float(g.hour),
		"day": int(g.day),
		"elapsed": float(g.elapsed),
		"was_night": bool(g.was_night),
		"timers": [float(g.zombie_timer), float(g.gang_timer), float(g.vill_timer), float(g.guard_timer), float(g.vguard_timer), float(g.boss_timer), float(g.animal_timer)],
		"bandit": {"supplies": int(g.bandit_supplies), "tech": int(g.bandit_tech)},
		"stats": (g.stats as Dictionary).duplicate(),
		"cage_used": (g.cage_used as Array).duplicate(),
		"events": g.events.save_state() if g.events != null else {},
		"weather": g.weather.save_state() if g.weather != null else {},
		"saved_str": Time.get_datetime_string_from_system(false, true),
		"saved_unix": Time.get_unix_time_from_system(),
		"name": String(g.save_name),
		"player": {
			"pos": p.stand_pos(), "yaw": p.yaw, "pitch": p.pitch,
			"hp": p.hp, "food": p.food, "water": p.water, "stamina": p.stamina,
			"temp": p.temp, "poison": p.poison, "poison_t": p.poison_t, "nausea_t": p.nausea_t, "lamp_fuel": p.lamp_fuel,
			"main": Inv.copy(p.main), "belt": Inv.copy(p.belt), "wear": Inv.copy(p.wear), "sel": p.sel,
			"known": p.known.duplicate(), "queue": p.queue.duplicate(true), "flash": p.flash_on,
			"markers": (g.markers as Array).duplicate(true),
			"look": (g.my_look() as Dictionary).duplicate(),
			"quests": g.quests.to_dict() if g.quests != null else {},
		},
	}
	d.merge(collect_world(g, false))
	d["net_stash"] = (g.net.stash as Dictionary).duplicate(true)
	d["net_teams"] = (g.net.teams as Dictionary).duplicate()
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
				members.append({"pos": m.position, "yaw": m.rotation.y, "hp": m.hp, "wid": m.wid, "carry": (m.carry as Dictionary).duplicate()})
		var st: String = gg.state
		gangs.append({"state": "patrol" if st == "hunt" else st, "wp": gg.wp, "wp_is_gate": gg.wp_is_gate, "timer": gg.timer, "hunt_cool": gg.hunt_cool, "members": members,
			"type": gg.type, "searching": gg.searching, "spot": gg.spot_pos, "report_cool": gg.report_cool,
			"res": int((gg.res as Dictionary).get("hi", -1))})
	d["gangs"] = gangs
	# NPC (торговцы создаются заново, бандиты из банд — выше)
	var mons: Array = g.world.monuments
	var list: Array = []
	var packs: Array = []
	for a in g.actors:
		if not is_instance_valid(a) or a.removed or not a.alive:
			continue
		if a is Zombie:
			list.append({"t": "zombie", "pos": a.position, "yaw": a.rotation.y, "hp": a.hp, "rising": a.state == "rising", "brute": bool(a.brute)})
		elif a is Villager:
			var gi := -1
			if a.captor != null:
				gi = gang_list.find(a.captor)
			var vst: String = a.state
			if vst == "hiding" or vst == "hidden" or vst == "leaving":
				vst = "wander"    # после загрузки сами снова спрячутся, если нужно
			list.append({"t": "villager", "v": _mon_index(mons, a.village), "pos": a.position, "yaw": a.rotation.y, "hp": a.hp,
				"name": a.display_name, "state": vst, "slot": a.cage_slot, "cage_pos": a.cage_pos,
				"path": (a.path as Array).duplicate(), "gang": gi})
		elif a is Bandit and a.gang == null and not a.mon_post:
			list.append({"t": "guard", "pos": a.position, "yaw": a.rotation.y, "hp": a.hp, "wid": a.wid, "guard": a.guard_pos, "boss": a.boss})
		elif a is Animal:
			var pk := -1
			if a.species == "wolf":
				pk = packs.find(a.pack)
				if pk < 0:
					packs.append(a.pack)
					pk = packs.size() - 1
			list.append({"t": "animal", "sp": a.species, "pos": a.position, "yaw": a.rotation.y, "hp": a.hp, "home": a.home, "pack": pk})
		elif a is Companion:
			list.append({"t": "comp", "owner": String(a.owner_name), "name": String(a.display_name), "pos": a.position, "yaw": a.rotation.y,
				"hp": a.hp, "wid": a.wid, "mode": String(a.mode), "stay": a.stay_pos, "v": String(a.vname)})
		elif a is Guard:
			var posts: Array = a.village.get("guardPosts", [])
			list.append({"t": "vguard", "v": _mon_index(mons, a.village), "post": posts.find(a.post), "pos": a.position, "yaw": a.rotation.y, "hp": a.hp, "wid": a.wid})
	d["actors"] = list
	return d

# ---------------- восстановление ----------------
## Применить состояние объектов мира (после генерации острова). use_nid — номера сумок и построек от хозяина сетевой игры
static func apply_world(g, d: Dictionary, use_nid: bool) -> void:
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
	if d.has("uid_sig"):
		# сохранение 0.17: тот же остров, только без находок биомов 0.18 (они идут после старых номеров).
		# Сохранение 0.18.0 (версия 10): находки там расставлены иначе — берём только объекты до них
		var same := int(d["uid_sig"]) == int(g.world.uid_sig)
		var legacy := int(d["uid_sig"]) == int(g.world.uid_sig_legacy) or int(d.get("uid_sig_legacy", 0)) == int(g.world.uid_sig_legacy) \
			or (not d.has("uid_sig_legacy") and int(d.get("version", 0)) == 10)
		if not same and legacy:
			old_n = mini(old_n, int(g.world.n_uid_legacy))
		compatible = compatible and (same or legacy)
	else:
		# старое сохранение без отпечатка: номера совпадают, только если набор объектов не менялся
		compatible = compatible and old_n == int(g.world.n_uid)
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
					if it.has("hack") and o.has("hs"):
						it["hack_state"] = int(o["hs"])
						it["hack_t"] = float(o["ht"])
					if it.has("sealed") and o.has("sealed"):
						Caves.apply_puzzle(g, it, bool(o["sealed"]), o.get("seq", []), false)
					if o.has("at") and it.get("loose", false):
						var at: Array = o["at"]
						g.world.place_loose(it, float(at[0]), float(at[1]), float(at[2]), String(o["model"]))
					g.world.apply_container(it)
				elif String(it["type"]) == "mondoor":
					it["open"] = bool(o["open"])
					it["timer"] = float(o["timer"])
					Monuments.apply_door(it)
				elif String(it["type"]) == "switch":
					it["on"] = bool(o["on"])
					it["timer"] = float(o["timer"])
					Monuments.apply_switch(it)
				elif String(it["type"]) == "bush":
					it["has"] = o["has"]
					it["timer"] = o["timer"]
					if not it["has"]:
						g.world.set_berries(it, false)
				elif String(it["type"]) == "plant" or String(it["type"]) == "collect":
					it["timer"] = o["timer"]
					g.world.set_plant(it, bool(o["has"]))
	var harvest_ok: bool = int(d.get("n_harvest", -1)) == (g.world.harvest_all as Array).size()
	if d.has("harvest_sig"):
		harvest_ok = int(d["harvest_sig"]) == int(g.world.harvest_sig)
	if harvest_ok:
		g.world.apply_harvest_state(d.get("harvest", []))
	if not compatible:
		push_warning("Сохранение от другой версии острова: сундуки и кусты сброшены")
	for b in d["bags"]:
		var bag: Dictionary = g.drop_bag_local(b["pos"], (b["items"] as Dictionary).duplicate() if b["items"] is Dictionary else Inv.copy(b["items"]), b["name"], int(b.get("nid", -1)) if use_nid else -1, String(b.get("kind", "bag")))
		if not bag.is_empty():
			bag["life"] = float(b["life"])

	# постройки
	for dd in d.get("deploys", []):
		var dp: Dictionary = g.spawn_deploy_local(String(dd["kind"]), dd["pos"], float(dd["rot"]), int(dd.get("nid", -1)) if use_nid else -1)
		dp["owner"] = String(dd.get("owner", ""))
		if dp.has("items"):
			dp["items"] = Inv.copy(dd["items"])
		if dp.has("t"):
			dp["t"] = float(dd.get("t", 0.0))
		if dd.get("lit", false):
			Deploy.set_lit(g, dp, true, true)
		if dp.has("plants"):
			Farm.unpack(dp, dd.get("farm", {}))
		if Deploy.is_ride(String(dd["kind"])):
			dp["hp"] = float(dd.get("hp", dp["hp"]))
			dp["fuel"] = float(dd.get("fuel", 0.0))
	# дома
	for bd in d.get("builds", []):
		var bdata: Dictionary = (bd as Dictionary).duplicate()
		if not use_nid:
			bdata.erase("nid")
		if String(bdata.get("piece", "")) == "spikes" and not bdata.has("gs"):
			bdata["old_wall"] = true   # колючки 0.10 висели на стенах
		Building.spawn(g, bdata)



## С этой версии остров другой (больше, с биомами): мир старого сохранения к нему не подходит
const WORLD_GEN_VERSION := 9

static func legacy_world(d: Dictionary) -> bool:
	return not d.is_empty() and int(d.get("version", 0)) < WORLD_GEN_VERSION

## Перенос со старого острова: день, вещи, изучения, задания и репутация. Постройки, сундуки и NPC — нового острова
static func apply_progress(g, d: Dictionary) -> void:
	g.day = int(d.get("day", 1))
	g.hour = 8.0
	if d.get("stats") is Dictionary:
		for k in d["stats"]:
			g.stats[k] = d["stats"][k]
	var pd: Dictionary = d.get("player", {})
	var p: Player = g.player
	p.hp = clampf(float(pd.get("hp", 100.0)), 30.0, 100.0)
	p.food = maxf(40.0, float(pd.get("food", 100.0)))
	p.water = maxf(40.0, float(pd.get("water", 100.0)))
	if g.quests != null:
		g.quests.from_dict(pd.get("quests", {}))
		# задания привязаны к местам старого острова — остаётся только репутация
		g.quests.active.clear()
		g.quests.offers.clear()
	if pd.has("main"):
		p.main = Inv.copy(pd["main"])
		p.belt = Inv.copy(pd["belt"])
		p.wear = Inv.wear_copy(pd["wear"])
		p.sel = int(pd["sel"])
		p.known = (pd["known"] as Array).duplicate()
		p.queue = (pd["queue"] as Array).duplicate(true)
	if int(d.get("version", 1)) < 3:
		for rid in Crafting.WERE_FREE:
			if not p.known.has(rid):
				p.known.append(rid)
	p.weapon = ""
	p.held_id = "-"
	p.changed()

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
	if tm.size() >= 6:
		g.vguard_timer = float(tm[4])
		g.boss_timer = float(tm[5])
	g.animal_timer = float(tm[6]) if tm.size() >= 7 else 3.0
	var bd: Dictionary = d.get("bandit", {})
	g.bandit_supplies = int(bd.get("supplies", 0))
	g.bandit_tech = int(bd.get("tech", 0))
	g.stats = (d["stats"] as Dictionary).duplicate()
	g.cage_used = (d["cage_used"] as Array).duplicate()
	if g.events != null:
		g.events.load_state(d.get("events", {}))
	if g.weather != null:
		g.weather.load_state(d.get("weather", {}))

	var pd: Dictionary = d["player"]
	var p: Player = g.player
	p.position = pd["pos"]
	p.velocity = Vector3.ZERO
	p.yaw = float(pd["yaw"])
	p.pitch = float(pd["pitch"])
	p.rotation.y = p.yaw
	p.camera.rotation.x = p.pitch
	p.hp = float(pd["hp"])
	p.downed = false
	p.downs = 0
	p.hold_t = 0.0
	p.food = float(pd["food"])
	p.water = float(pd["water"])
	p.stamina = float(pd["stamina"])
	p.flash_on = bool(pd["flash"])
	# 0.18: температура, отравление, масло в лампе (в старых сохранениях их нет)
	p.temp = float(pd.get("temp", 22.0))
	p.poison = int(pd.get("poison", 0))
	p.poison_t = float(pd.get("poison_t", 0.0))
	p.nausea_t = float(pd.get("nausea_t", 0.0))
	p.lamp_fuel = float(pd.get("lamp_fuel", 0.0))
	g.markers = (pd.get("markers", []) as Array).duplicate(true)
	if pd.has("look"):
		g.set_look(Appearance.clean(pd["look"]), false)     # 0.36: у каждого сохранения — свой выживший
	if g.quests != null:
		g.quests.from_dict(pd.get("quests", {}))
	if pd.has("main"):
		p.main = Inv.copy(pd["main"])
		p.belt = Inv.copy(pd["belt"])
		p.wear = Inv.wear_copy(pd["wear"])
		p.sel = int(pd["sel"])
		p.known = (pd["known"] as Array).duplicate()
		p.queue = (pd["queue"] as Array).duplicate(true)
	else:
		# перенос сохранения версии 1: словарь предметов и список оружия → слоты
		p.main = Inv.make(24)
		p.belt = Inv.make(6)
		p.wear = Inv.make_wear()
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
	if int(d.get("version", 1)) < 3:
		# до ветки изучений эти рецепты были известны сразу — не отнимаем их у старых сохранений
		for rid in Crafting.WERE_FREE:
			if not p.known.has(rid):
				p.known.append(rid)
	p.weapon = ""
	p.held_id = "-"
	p.changed()

	apply_world(g, d, true)
	g.net.stash = (d.get("net_stash", {}) as Dictionary).duplicate(true)
	g.net.teams = (d.get("net_teams", {}) as Dictionary).duplicate()

	# банды
	var gangs: Array = []
	if not (g.base_mon as Dictionary).is_empty():
		for gd in d["gangs"]:
			var gg := Gang.new(g, g.base_mon, 0, String(gd.get("type", "raid")))
			gg.state = gd["state"]
			gg.searching = bool(gd.get("searching", false))
			gg.spot_pos = gd.get("spot", null)
			gg.report_cool = float(gd.get("report_cool", 0.0))
			var ri := int(gd.get("res", -1))
			var hall: Array = g.world.harvest_all
			if ri >= 0 and ri < hall.size():
				gg.res = hall[ri]
			if (gg.state == "go" or gg.state == "work") and gg.res.is_empty():
				gg.state = "haul"
			gg.wp = gd["wp"]
			gg.wp_is_gate = gd["wp_is_gate"]
			gg.timer = float(gd["timer"])
			gg.hunt_cool = float(gd["hunt_cool"])
			for md in gd["members"]:
				var m := Bandit.new()
				m.setup_bandit(g, md["pos"], gg, null, String(md["wid"]))
				m.hp = minf(float(md["hp"]), m.max_hp)
				m.carry = (md.get("carry", {}) as Dictionary).duplicate()
				m.rotation.y = float(md["yaw"])
				gg.members.append(m)
				g.actors.append(m)
			gangs.append(gg)
			if not gg.members.is_empty():
				g.gangs.append(gg)

	# NPC
	var mons: Array = g.world.monuments
	var villages: Array = g.world.monuments_of("village")
	var packs := {}
	for e in d["actors"]:
		match String(e["t"]):
			"animal":
				var an := Animal.new()
				an.setup_animal(g, String(e["sp"]), e["pos"], float(e["yaw"]))
				an.hp = minf(float(e["hp"]), an.max_hp)
				an.home = e.get("home", an.position)
				var pki := int(e.get("pack", -1))
				if pki >= 0:
					if not packs.has(pki):
						packs[pki] = []
					an.pack = packs[pki]
					(packs[pki] as Array).append(an)
				g.actors.append(an)
			"zombie":
				var z := Zombie.new()
				z.setup_zombie(g, e["pos"], g.day)
				if bool(e.get("brute", false)):
					z.make_brute()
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
				b.setup_bandit(g, e["pos"], null, e["guard"], String(e["wid"]), bool(e.get("boss", false)))
				b.hp = minf(float(e["hp"]), b.max_hp)
				b.rotation.y = float(e["yaw"])
				g.actors.append(b)
			"comp":
				var cp := Companion.new()
				# в одиночной игре стражник всегда ваш, даже если имя игрока сменилось
				cp.setup_companion(g, e["pos"], String(e["wid"]), String(e["owner"]), String(e["name"]), String(e.get("v", "")))
				cp.hp = minf(float(e["hp"]), cp.max_hp)
				cp.rotation.y = float(e["yaw"])
				cp.mode = String(e.get("mode", "follow"))
				cp.stay_pos = e.get("stay", cp.position)
				g.actors.append(cp)
			"vguard":
				var vgi: int = e["v"]
				if vgi < 0 or vgi >= mons.size() or String(mons[vgi]["type"]) != "village":
					continue
				var vm: Dictionary = mons[vgi]
				var posts: Array = vm.get("guardPosts", [])
				if posts.is_empty():
					continue
				var pi_: int = clampi(int(e["post"]), 0, posts.size() - 1)
				var gd2 := Guard.new()
				gd2.setup_guard(g, vm, posts[pi_], String(e["wid"]), pi_ == 2)
				gd2.position = e["pos"]
				gd2.hp = minf(float(e["hp"]), gd2.max_hp)
				gd2.rotation.y = float(e["yaw"])
				g.actors.append(gd2)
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
	# сохранения до версии 5: стражи деревень и главаря ещё не было — ставим их
	if int(d.get("version", 1)) < 5:
		for v in villages:
			for i in (v.get("guardPosts", []) as Array).size():
				g.spawn_village_guard(v, i)
		g.spawn_boss()
