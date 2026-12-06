class_name Bandit
extends Fighter
## Бандит: член банды (разведка, налётчики, добытчики), охранник базы или главарь.
## Бьёт игрока, жителей, стражу и зомби. Вооружён дубинами, мачете, мечами и луками.

## Оружие охраны базы
const GUARD_POOL := ["bow", "bow", "sword", "machete", "club"]

var gang = null       # Gang
var guard_pos = null
var boss := false     # главарь базы: ему докладывают разведчики
var title := ""       # подпись над прицелом: «Разведчик», «Главарь»…
var carry := {}       # добытчик: что несёт на базу
var work_t := 0.0
var mon_post := false  # мародёр на монументе (не охрана базы): поднимает тревогу только рядом
var siege_b: Dictionary = {}   # налёт: деталь базы, которую ломает
var siege_tt := 0.0
var siege_chk := 0.0
var siege_touch := false       # деталь прямо перед носом (луч упёрся)
var stolen: Array = []         # налёт без хозяина: стопки, вынесенные из ящиков базы
var loot_box: Dictionary = {}  # ящик, который сейчас обчищает
var loot_t := 0.0
const STEAL_MAX := 4           # сколько стопок унесёт один бандит
const STEAL_EVERY := 2.2       # секунд на одну стопку

func setup_bandit(g, pos: Vector3, gng, guard = null, force_wid: String = "", is_boss: bool = false) -> void:
	boss = is_boss
	dodge_skill = 0.75 if is_boss else 0.6
	var def_w: String = "sword" if is_boss else GUARD_POOL[randi() % GUARD_POOL.size()]
	set_wid(force_wid if WEAPONS.has(force_wid) else def_w)
	var tech: int = int(g.bandit_tech)
	var hp_v := 85.0 * (1.3 if tech >= 2 else 1.0)
	if is_boss:
		hp_v = 260.0
	setup(g, "bandit", pos, {"hp": hp_v, "weapon": wid})
	gang = gng
	guard_pos = guard
	faction = "bandit"
	strafe = 1.0 if randf() < 0.5 else -1.0
	dmg_k = 1.25 if tech >= 1 and w["melee"] else (1.2 if tech >= 3 else 1.0)
	range_k = 1.25 if tech >= 3 else 1.0
	if is_boss:
		dmg_k = 1.6
		title = "Главарь бандитов"
		model.scale = Vector3.ONE * 1.12
	elif gng != null:
		title = String(gng.member_title())
		if gng.type == "scout":
			speed = 3.4
			run_speed = 5.6
	else:
		title = "Охранник базы"

func on_hurt(src: Object) -> void:
	if src != null:
		target = src
		alert_t = 20.0
		if gang != null:
			gang.alert(src)
		else:
			game.alert_guards(src)

func die(src: Object) -> void:
	super.die(src)
	if gang != null:
		gang.members.erase(self)
	if boss:
		game.on_boss_killed(src)
	game.on_kill(self, src)

func ai(dt: float) -> void:
	var g = game
	aiming = false
	var scout: bool = gang != null and gang.type == "scout"
	if think <= 0.0:
		think = randf_range(0.45, 0.65)
		var night: bool = g.sky.daylight < 0.4
		for p in g.all_players():
			if not p.alive or (Actor.ok(target) and alert_t > 0.0):
				continue
			var d := dist_to(p.position)
			var rng := (20.0 if night else 38.0) * (0.6 if p.crouching else 1.0) * (1.3 if scout else 1.0)
			if d < rng and g.line_of_sight(head_pos(), p.eye_pos()):
				if scout and d > 11.0:
					# разведчики не ввязываются в бой — запоминают, где игрок, и бегут к главарю
					gang.spotted(p)
					continue
				target = p
				alert_t = 15.0
				if gang != null:
					gang.alert(p)
				else:
					g.alert_guards(p)
		if not Actor.ok(target):
			target = g.find_target(self, ["zombie", "guard"], 22.0)
			if target != null:
				alert_t = 8.0
	alert_t -= dt
	if Actor.ok(target) and alert_t > 0.0:
		combat(dt)
		return
	target = null
	if gang != null:
		if gang.state == "work":
			_work(dt)
			return
		if gang.state == "siege" and gang.searching:
			_siege(dt)
			return
		var slot = gang.slot_for(self)
		var fast: bool = gang.state == "hunt" or gang.state == "report"
		if slot != null:
			var spd: float = run_speed * (0.85 if gang.state == "report" else 1.0) if fast else (gang.speed if self == gang.leader() else gang.speed * 1.25)
			move_to(slot, spd, dt, 0.3 if fast else 0.7)
		else:
			stop()
	elif guard_pos != null:
		if move_to(guard_pos, 2.0, dt, 1.0):
			stop()
			yaw += sin(g.elapsed * 0.3 + id) * dt * 0.4

## Налёт на базу: подходит к ближайшей детали и рубит её; по пути ломает то, что преграждает дорогу.
## Если хозяев нет дома (gang.absent) — ищет ящики и выносит из них вещи, а стены рубит лениво
func _siege(dt: float) -> void:
	var g = game
	if gang.absent:
		if _loot_raid(dt):
			return
	siege_tt -= dt
	if siege_b.is_empty() or siege_b.get("removed", false) or siege_tt <= 0.0:
		siege_b = g.nearest_build(position, 40.0)
		siege_tt = 14.0
		if siege_b.is_empty():
			stop()
			return
	var bp: Vector3 = siege_b.get("pos", siege_b["base"])
	siege_chk -= dt
	if siege_chk <= 0.0:
		siege_chk = 0.35
		var nw: Dictionary = g.build_in_way(self, bp)
		siege_touch = not nw.is_empty()
		if siege_touch and not is_same(nw, siege_b):
			# дорогу преграждает другая деталь — ломаем её
			siege_b = nw
			siege_tt = 14.0
			bp = nw.get("pos", nw["base"])
	var hd := Vector2(bp.x - position.x, bp.z - position.z).length()
	if hd > 2.4 and not siege_touch:
		move_to(bp, run_speed * 0.8, dt, 1.6, true)
		return
	stop()
	face_to(bp, dt)
	if cool <= 0.0:
		cool = 1.6
		attack_anim = 1.0
		var wb: Dictionary = siege_b
		var dmg := float(w["damage"]) * dmg_k * WorldEvents.SIEGE_DMG_K * (WorldEvents.ABSENT_DMG_K if gang.absent else 1.0)
		set_pending(0.3, func():
			if alive and not wb.get("removed", false):
				g.damage_build(wb, dmg, false, "Бандиты ломают", position)
		)

## Ближайший к бандиту непустой ящик базы (не печь и не шкаф строителя) в радиусе 30 м от цели налёта
func _pick_box() -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	var c: Vector3 = gang.wp
	for d in game.deploys:
		if String(d["kind"]) != "box" or Inv.is_empty(d["items"]):
			continue
		var q: Vector3 = d["base"]
		if Vector2(q.x - c.x, q.z - c.z).length() > 30.0:
			continue
		var dd := q.distance_to(position)
		if dd < bd:
			bd = dd
			best = d
	return best

## Налёт без хозяина: идёт к ящику и по одной стопке выносит вещи. Мешает стена — рубит её (вполсилы,
## см. WorldEvents.ABSENT_DMG_K). false — ящиков нет или руки заняты: тогда обычная (ленивая) осада
func _loot_raid(dt: float) -> bool:
	var g = game
	if stolen.size() >= STEAL_MAX:
		stop()
		return true
	if loot_box.is_empty() or not g.deploys.has(loot_box) or Inv.is_empty(loot_box["items"]):
		loot_box = _pick_box()
		if loot_box.is_empty():
			return false
	var bp: Vector3 = loot_box["base"]
	var hd := Vector2(bp.x - position.x, bp.z - position.z).length()
	if hd > 1.5:
		siege_chk -= dt
		if siege_chk <= 0.0:
			siege_chk = 0.35
			var nw: Dictionary = g.build_in_way(self, bp)
			siege_touch = not nw.is_empty()
			if siege_touch:
				siege_b = nw
				siege_tt = 6.0
		if siege_touch and not siege_b.is_empty() and not siege_b.get("removed", false):
			return false      # путь к ящику закрыт — ломаем то, что мешает
		move_to(bp, run_speed * 0.8, dt, 1.0, true)
		return true
	stop()
	face_to(bp, dt)
	loot_t -= dt
	if loot_t <= 0.0:
		loot_t = STEAL_EVERY
		attack_anim = 0.6
		var items: Array = loot_box["items"]
		var idx: Array = []
		for i in items.size():
			if items[i] != null:
				idx.append(i)
		if not idx.is_empty():
			var i2: int = idx[randi() % idx.size()]
			stolen.append(items[i2])
			items[i2] = null
			g.world.mark(loot_box)
			g.hud.container_changed(loot_box)
			g.sound_at("bag", position, 0.08, 0.6)
			if g.events != null:
				g.events.on_box_robbed(loot_box)
	return true

## Добытчик у ресурса: подходит к своему месту и рубит/колет
func _work(dt: float) -> void:
	var e: Dictionary = gang.res
	if e.is_empty() or int(e["left"]) <= 0:
		stop()
		return
	var spot: Vector3 = gang.work_spot(self)
	if not move_to(spot, gang.speed * 1.3, dt, 0.4):
		return
	stop()
	var ep: Vector3 = e["pos"]
	face_to(ep, dt)
	work_t -= dt
	if work_t <= 0.0:
		work_t = randf_range(1.0, 1.4)
		attack_anim = 1.0
		var is_tree: bool = e["kind"] == "tree"
		game.sound_at("chop" if is_tree else "mine", position, 0.08, 0.8)
		var got: Dictionary = game.world.hit_harvest(e, {"wood": 7, "ore": 6}, position)
		for k in got:
			carry[k] = int(carry.get(k, 0)) + int(got[k])
