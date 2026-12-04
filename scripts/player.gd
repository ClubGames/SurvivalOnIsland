class_name Player
extends CharacterBody3D
## Игрок: движение от первого лица, характеристики, инвентарь, оружие, вьюмодель

const EYE := 1.65
const EYE_CROUCH := 1.05
const GRAV := 20.0
const WATER_Y := -1.25

var game
var camera: Camera3D
var vm: Node3D
var vm_base := Vector3(0.2, -0.2, -0.36)
var muzzle_z := -0.5
var flashlight: SpotLight3D
var flash_on := false

var yaw := 0.0
var pitch := 0.0
var crouching := false
var swimming := false
var speed_now := 0.0
var hp := 100.0
var food := 85.0
var water := 80.0
var stamina := 100.0
var alive := true
var faction := "player"
# инвентарь в стиле Rust: 24 ячейки, пояс на 6 (клавиши 1–6), 3 слота одежды
var main: Array = Inv.make(24)
var belt: Array = Inv.make(6)
var wear: Array = Inv.make(3)
var sel := 0                 # выбранная ячейка пояса (-1 — пустые руки)
var known: Array = []        # изученные чертежи
var queue: Array = []        # очередь крафта
var weapon := "fists"        # что сейчас в руках как оружие/инструмент
var held_id := ""            # id предмета в выбранной ячейке пояса
var _held_ref = null
var use_cool := 0.0
var place_rot := 0.0
var ghost: Node3D
var ghost_kind := ""
var ghost_ok := false
var cool := 0.0
var reloading := 0.0
var swing_t := 0.0
var recoil := 0.0
var bob := 0.0
var step_t := 0.0
var melee_t := -1.0
var auto_reload_t := -1.0
var fire_latch := false
var hurt_t := 0.0
var eye_h := EYE
var was_on_floor := true
var fall_vy := 0.0

func setup(g) -> void:
	game = g
	collision_layer = 4
	collision_mask = 1
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 3000.0
	camera.position.y = EYE
	add_child(camera)
	vm = Node3D.new()
	vm.scale = Vector3.ONE * 0.6
	camera.add_child(vm)
	flashlight = SpotLight3D.new()
	flashlight.position = Vector3(0.2, -0.1, 0)
	flashlight.spot_range = 45.0
	flashlight.spot_angle = 28.0
	flashlight.spot_attenuation = 0.8
	flashlight.light_color = Color(1.0, 0.95, 0.82)
	flashlight.light_energy = 0.0
	flashlight.visible = false
	camera.add_child(flashlight)
	build_viewmodel()

func eye_pos() -> Vector3:
	return camera.global_position

## Доля поглощаемого урона от надетой одежды
func protection() -> float:
	var p := 0.0
	for s in wear:
		if s != null:
			p += float(Items.ITEMS[s["id"]].get("protect", 0.0))
	return minf(p, 0.7)

func has_armor() -> bool:
	return protection() > 0.0

func forward() -> Vector3:
	return -camera.global_transform.basis.z

# ---------------- вьюмодель ----------------
func _vm_mat(m: Material) -> Material:
	var d := m.duplicate() as BaseMaterial3D
	if d == null:
		return m
	d.set("use_z_clip_scale", true)
	d.set("z_clip_scale", 0.25)
	d.set("use_fov_override", true)
	d.set("fov_override", 70.0)
	return d

func build_viewmodel() -> void:
	for c in vm.get_children():
		c.queue_free()
	var skin := Tex.color_mat(Color(0.85, 0.65, 0.49))
	var sleeve := Tex.mat("cloth", Color(0.29, 0.35, 0.42), false, 1.0)
	var arm := func(x: float, z: float, rx: float) -> Node3D:
		var g := Node3D.new()
		var s := MeshInstance3D.new()
		s.mesh = Models.box(Vector3(0.09, 0.09, 0.4))
		s.material_override = sleeve
		s.position.z = 0.18
		g.add_child(s)
		var hnd := MeshInstance3D.new()
		hnd.mesh = Models.box(Vector3(0.085, 0.085, 0.12))
		hnd.material_override = skin
		hnd.position.z = -0.06
		g.add_child(hnd)
		g.position = Vector3(x, 0, z)
		g.rotation.x = rx
		return g
	if weapon == "fists":
		var r: Node3D = arm.call(0.06, -0.3, 0.25)
		r.position.y = -0.08
		r.rotation.y = 0.25
		r.scale = Vector3.ONE * 0.8
		vm.add_child(r)
		var l: Node3D = arm.call(-0.58, -0.3, 0.25)
		l.position.y = -0.08
		l.rotation.y = -0.25
		l.scale = Vector3.ONE * 0.8
		vm.add_child(l)
	if weapon == "fists" and held_id != "":
		# предмет в руке (еда, бинт, ресурс, постройка)
		var item := Models.held_item(held_id)
		item.position = Vector3(0.06, -0.02, -0.42)
		vm.add_child(item)
	elif weapon != "fists":
		vm.add_child(Models.weapon(weapon))
		var r: Node3D = arm.call(0.0, 0.12, 0.2)
		r.position.y = -0.06
		vm.add_child(r)
		if not Items.WEAPONS[weapon]["melee"]:
			var l: Node3D = arm.call(-0.08, -0.25, 0.4)
			l.position.y = -0.05
			l.rotation.y = 0.5
			vm.add_child(l)
		muzzle_z = {"pistol": -0.33, "shotgun": -0.8, "rifle": -0.85}.get(weapon, -0.5)
	for mi in vm.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.material_override:
			m.material_override = _vm_mat(m.material_override)

func muzzle_world() -> Vector3:
	return camera.to_global(Vector3(vm_base.x, vm_base.y + 0.03, vm_base.z + muzzle_z * 0.6))

# ---------------- инвентарь ----------------
func held() -> Variant:
	return belt[sel] if sel >= 0 and sel < belt.size() else null

func active_def() -> Dictionary:
	return Items.WEAPONS[weapon]

## Патроны в магазине оружия в руках
func active_mag() -> int:
	var h = held()
	return int(h.get("mag", 0)) if h != null else 0

## Вызывается после любых изменений слотов: обновляет предмет в руках и интерфейс
func changed() -> void:
	var h = held()
	var w := "fists"
	var hid := ""
	if h != null:
		hid = h["id"]
		if Items.is_weapon(hid):
			w = hid
	if w != weapon or hid != held_id or not is_same(h, _held_ref):
		var vm_changed := w != weapon or hid != held_id
		weapon = w
		held_id = hid
		_held_ref = h
		reloading = 0.0
		auto_reload_t = -1.0
		if vm_changed:
			swing_t = 0.0
			cool = maxf(cool, 0.25)
			build_viewmodel()
	if game != null and game.hud != null:
		game.hud.update_hotbar()
		game.hud.inventory_changed()

func select_slot(i: int) -> void:
	sel = -1 if sel == i else i
	game.sfx.play("click")
	changed()

func cycle_weapon(dir: int) -> void:
	var i := sel if sel >= 0 else (0 if dir > 0 else 5)
	if sel >= 0:
		i = (sel + dir + 6) % 6
	sel = i
	game.sfx.play("click")
	changed()

## Совместимость: взять в руки предмет по id (ищет на поясе, иначе переносит из инвентаря)
func set_weapon(id: String) -> void:
	if id == "fists":
		sel = -1
		changed()
		return
	for i in belt.size():
		if belt[i] != null and belt[i]["id"] == id:
			sel = i
			changed()
			return
	for i in main.size():
		if main[i] != null and main[i]["id"] == id:
			var j := belt.find(null)
			if j < 0:
				j = 0
			var tmp = belt[j]
			belt[j] = main[i]
			main[i] = tmp
			sel = j
			changed()
			return

static func _belt_first(id: String) -> bool:
	var it: Dictionary = Items.ITEMS.get(id, {})
	return it.get("weapon", false) or it.has("use") or it.has("deploy")

## Выдаёт предметы: сначала в неполные стопки, потом на пояс (оружие, еда) или в инвентарь (ресурсы).
## Что не влезло — выпадает сумкой под ноги. Возвращает, сколько выпало.
func give(id: String, n: int = 1, silent: bool = false) -> int:
	if n <= 0 or not Items.ITEMS.has(id):
		return 0
	var it: Dictionary = Items.ITEMS[id]
	# одежда надевается сама, если слот свободен
	if it.has("wear"):
		var wi := Inv.WEAR_SLOTS.find(it["wear"])
		if wi >= 0 and wear[wi] == null:
			wear[wi] = Inv.new_stack(id, 1)
			n -= 1
			if not silent:
				game.hud.message("Надето: %s" % it["name"], "good")
	n = Inv.add_existing(belt, id, n)
	n = Inv.add_existing(main, id, n)
	if _belt_first(id):
		n = Inv.add_empty(belt, id, n)
		n = Inv.add_empty(main, id, n)
	else:
		n = Inv.add_empty(main, id, n)
		n = Inv.add_empty(belt, id, n)
	if n > 0:
		game.drop_bag(position + forward() * 0.8, Inv.from_dict({id: n}, 1), "Выпавшие вещи")
		game.hud.message("Инвентарь полон — %s ×%d на земле" % [it["name"], n], "warn")
	changed()
	return n

## Кладёт готовую стопку (оружие с патронами) — для переноса из ящиков
func give_stack(st: Dictionary) -> int:
	if Items.stack_of(st["id"]) > 1:
		var left := Inv.add_existing(belt, st["id"], int(st["n"]))
		left = Inv.add_existing(main, st["id"], left)
		var order := [belt, main] if _belt_first(st["id"]) else [main, belt]
		for arr in order:
			left = Inv.add_empty(arr, st["id"], left)
		changed()
		return left
	var order2 := [belt, main] if _belt_first(st["id"]) else [main, belt]
	for arr in order2:
		var j: int = (arr as Array).find(null)
		if j >= 0:
			arr[j] = st
			changed()
			return 0
	return int(st["n"])

func take(id: String, n: int = 1) -> bool:
	if count(id) < n:
		return false
	var got := Inv.remove(main, id, n)
	if got < n:
		Inv.remove(belt, id, n - got)
	changed()
	return true

func count(id: String) -> int:
	return Inv.count(main, id) + Inv.count(belt, id)

func free_slots() -> int:
	return Inv.free_slots(main) + Inv.free_slots(belt)

func _apply_use(it: Dictionary) -> void:
	var u: Dictionary = it["use"]
	if u.has("hp"):
		hp = minf(100.0, hp + u["hp"])
		game.sfx.play("pickup")
	if u.has("food"):
		food = minf(100.0, food + u["food"])
		game.sfx.play("eat")
	if u.has("water"):
		water = minf(100.0, water + u["water"])
		game.sfx.play("eat")
	game.hud.message("Использовано: %s" % it["name"], "info")

func use_item(id: String) -> bool:
	if not Items.ITEMS.has(id):
		return false
	var it: Dictionary = Items.ITEMS[id]
	if not it.has("use") or not take(id):
		return false
	_apply_use(it)
	return true

## Использовать предмет из конкретной ячейки
func use_slot(arr: Array, i: int) -> bool:
	var s = arr[i]
	if s == null or not Items.ITEMS[s["id"]].has("use"):
		return false
	var it: Dictionary = Items.ITEMS[s["id"]]
	s["n"] = int(s["n"]) - 1
	if int(s["n"]) <= 0:
		arr[i] = null
	_apply_use(it)
	changed()
	return true

func quick_heal() -> void:
	if hp >= 100.0:
		return
	if hp < 50.0 and use_item("medkit"):
		return
	if use_item("bandage") or use_item("medkit"):
		return
	game.hud.message("Нет бинтов и аптечек", "warn")

func quick_eat() -> void:
	for id in ["fish", "canned", "coconut", "berries"]:
		if count(id) > 0:
			use_item(id)
			return
	game.hud.message("Нет еды", "warn")

func quick_drink() -> void:
	for id in ["water", "coconut", "berries"]:
		if count(id) > 0:
			use_item(id)
			return
	game.hud.message("Нет воды", "warn")

func damage(amount: float, dir: Vector3) -> void:
	if not alive:
		return
	amount *= 1.0 - protection()
	hp -= amount
	hurt_t = 0.4
	game.sfx.play("hurt")
	game.hud.hurt(amount, dir)
	if hp <= 0.0:
		_die()

func _die() -> void:
	hp = 0.0
	alive = false
	game.on_player_death()

func reload() -> void:
	var def: Dictionary = Items.WEAPONS[weapon]
	if def["melee"] or reloading > 0.0:
		return
	if active_mag() >= int(def["mag"]):
		return
	if count(def["ammo"]) <= 0:
		game.hud.message("Нет патронов", "warn")
		game.sfx.play("click")
		return
	reloading = def["reload"]
	game.sfx.play("reload")

func press_fire() -> void:
	fire_latch = true

# ---------------- обновление ----------------
func tick(dt: float, active: bool) -> void:
	if not alive:
		return
	var g = game
	food = maxf(0.0, food - dt * 100.0 / 1300.0)
	water = maxf(0.0, water - dt * 100.0 / 950.0)
	if food <= 0.0 or water <= 0.0:
		hp -= dt * 0.8
		if hp <= 0.0:
			_die()
			return
	elif food > 50.0 and water > 50.0 and hp < 100.0:
		hp = minf(100.0, hp + dt * 0.35)
	hurt_t = maxf(0.0, hurt_t - dt)

	# --- движение ---
	var fx := 0.0
	var fz := 0.0
	if active:
		fz = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		fx = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	crouching = active and Input.is_action_pressed("crouch") and not swimming
	var moving := absf(fx) > 0.01 or absf(fz) > 0.01
	var sprint := active and Input.is_action_pressed("sprint") and moving and fz > 0.0 and stamina > 1.0 and not crouching
	var speed := 2.6 if swimming else (2.2 if crouching else (7.2 if sprint else 4.4))
	if sprint:
		stamina = maxf(0.0, stamina - dt * 16.0)
	else:
		stamina = minf(100.0, stamina + dt * (4.0 if swimming else 14.0))
	if swimming:
		stamina = maxf(0.0, stamina - dt * 3.0)
	if food < 10.0 or water < 10.0:
		speed *= 0.8
	var wish := Vector3.ZERO
	if moving:
		var l := Vector2(fx, fz).normalized()
		var sn := sin(yaw)
		var cs := cos(yaw)
		wish = Vector3(l.x * cs - l.y * sn, 0, -l.x * sn - l.y * cs) * speed
	speed_now = speed if moving else 0.0
	rotation.y = yaw

	var ground: float = g.world.h(position.x, position.z)
	swimming = ground < WATER_Y - 0.1 and position.y < WATER_Y + 0.6
	var vy := velocity.y
	if swimming:
		vy = (WATER_Y - position.y) * 4.0
		if stamina <= 0.0:
			hp -= dt * 4.0
			if hp <= 0.0:
				_die()
				return
	else:
		if is_on_floor():
			vy = minf(vy, 0.0)
			if active and Input.is_action_just_pressed("jump") and stamina > 5.0:
				vy = 6.2
				stamina -= 5.0
		else:
			vy -= GRAV * dt
	velocity = Vector3(wish.x, vy, wish.z)
	var pre_vy := velocity.y
	move_and_slide()
	# простая "ступенька": залезаем на невысокие препятствия
	if moving and is_on_wall() and not swimming:
		var motion := Vector3(wish.x, 0, wish.z) * dt * 2.0
		var up := Transform3D(global_transform.basis, global_position + Vector3(0, 0.45, 0))
		if not test_move(global_transform, Vector3(0, 0.45, 0)) and not test_move(up, motion):
			global_position += Vector3(0, 0.45, 0) + motion
	# урон от падения
	if is_on_floor() and not was_on_floor and fall_vy < -13.0:
		damage((-fall_vy - 13.0) * 6.0, Vector3.ZERO)
	was_on_floor = is_on_floor() or swimming
	fall_vy = pre_vy
	# граница мира
	var dc := Vector2(position.x, position.z).length()
	var lim := Terrain.ISLAND_RADIUS + 90.0
	if dc > lim:
		position.x *= lim / dc
		position.z *= lim / dc
		if randf() < dt:
			g.hud.message("Слишком далеко в открытом море — течение не пускает", "warn")
	if position.y < -30.0:
		position.y = ground + 2.0
		velocity = Vector3.ZERO

	# шаги
	if moving and (is_on_floor() or swimming):
		bob += dt * speed * 1.6
		step_t -= dt * speed
		if step_t <= 0.0:
			step_t = 2.2
			g.sfx.play("step_water" if (swimming or ground < 0.1) else "step", 0.6)

	# камера
	eye_h = lerpf(eye_h, EYE_CROUCH if crouching else EYE, minf(1.0, dt * 10.0))
	camera.position.y = eye_h + (sin(bob * 2.0) * 0.04 if is_on_floor() and moving else 0.0)
	camera.rotation = Vector3(pitch + recoil * 0.05, 0, 0)

	# --- оружие ---
	cool -= dt
	recoil = maxf(0.0, recoil - dt * 6.0)
	swing_t = maxf(0.0, swing_t - dt * 3.5)
	var def: Dictionary = Items.WEAPONS[weapon]
	if melee_t >= 0.0:
		melee_t -= dt
		if melee_t < 0.0:
			g.player_melee(def)
	if auto_reload_t >= 0.0:
		auto_reload_t -= dt
		if auto_reload_t < 0.0:
			reload()
	var trigger: bool = active and (fire_latch or (Input.is_action_pressed("fire") and (def["melee"] or weapon == "pistol")))
	use_cool = maxf(0.0, use_cool - dt)
	var h = held()
	var hit_: Dictionary = Items.ITEMS.get(held_id, {}) if h != null else {}
	_update_ghost(active and hit_.has("deploy"), String(hit_.get("deploy", "")))
	if reloading > 0.0:
		reloading -= dt
		if reloading <= 0.0 and h != null:
			var need: int = int(def["mag"]) - int(h.get("mag", 0))
			var n := mini(need, count(def["ammo"]))
			take(def["ammo"], n)
			h["mag"] = int(h.get("mag", 0)) + n
			g.sfx.play("click")
			g.hud.update_hotbar()
	elif trigger and weapon == "fists" and hit_.has("use"):
		fire_latch = false
		if use_cool <= 0.0:
			use_cool = 0.8
			swing_t = 1.0
			use_slot(belt, sel)
	elif trigger and weapon == "fists" and hit_.has("deploy"):
		fire_latch = false
		if cool <= 0.0:
			cool = 0.4
			if ghost_ok and ghost != null:
				if g.place_deploy(String(hit_["deploy"]), ghost.global_position, ghost.rotation.y):
					s_take_held()
			else:
				g.hud.message("Здесь нельзя поставить — нужна ровная свободная земля", "warn")
	elif trigger and cool <= 0.0:
		fire_latch = false
		if def["melee"]:
			cool = def["rate"]
			swing_t = 1.0
			g.sfx.play("swing")
			melee_t = 0.12
		elif h != null and int(h.get("mag", 0)) > 0:
			cool = def["rate"]
			h["mag"] = int(h["mag"]) - 1
			recoil = 1.0
			g.player_shoot(def, weapon)
			g.hud.update_hotbar()
			if int(h["mag"]) == 0 and count(def["ammo"]) > 0:
				auto_reload_t = 0.3
		else:
			reload()
	if not active:
		fire_latch = false

	# анимация вьюмодели
	var mk := 1.0 if moving else 0.0
	var bob_x := cos(bob) * 0.012 * mk
	var bob_y := absf(sin(bob)) * 0.015 * mk
	var spr := 1.0 if sprint else 0.0
	vm.position = Vector3(vm_base.x + bob_x, vm_base.y - bob_y - (0.15 if reloading > 0.0 else 0.0) - spr * 0.05, vm_base.z + recoil * 0.06)
	if def["melee"]:
		var s := sin(swing_t * PI)
		vm.rotation = Vector3(-0.3 - s * 1.0 + spr * 0.3, s * 0.6, s * 0.5)
		if weapon == "fists":
			vm.position.z -= s * 0.2
	else:
		vm.rotation = Vector3(recoil * 0.25 - spr * 0.4 + (0.6 if reloading > 0.0 else 0.0), spr * 0.6, 0)
	flashlight.visible = flash_on
	flashlight.light_energy = 4.0 if flash_on else 0.0

## Убрать один предмет из выбранной ячейки пояса (после установки постройки)
func s_take_held() -> void:
	var h = held()
	if h == null:
		return
	h["n"] = int(h["n"]) - 1
	if int(h["n"]) <= 0:
		belt[sel] = null
	changed()

## Полупрозрачный «призрак» постройки перед игроком: зелёный — можно ставить, красный — нельзя
func _update_ghost(show: bool, kind: String) -> void:
	if not show:
		if ghost != null:
			ghost.queue_free()
			ghost = null
			ghost_kind = ""
		return
	if ghost == null or ghost_kind != kind:
		if ghost != null:
			ghost.queue_free()
		ghost = Deploy.model(kind)
		ghost_kind = kind
		game.game3d.add_child(ghost)
		for mi in ghost.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var o := eye_pos()
	var r: Dictionary = game._ray(o, o + forward() * 5.0, 1)
	var ok := false
	var pos := o + forward() * 3.0
	if not r.is_empty():
		pos = r["position"]
		ok = (r["normal"] as Vector3).y > 0.75 and pos.y > -0.6 and game.deploy_space_free(pos, kind)
	ghost.global_position = pos
	ghost.rotation.y = yaw + PI + place_rot
	ghost_ok = ok
	var mat: StandardMaterial3D = Deploy.ghost_mat(ok)
	for mi in ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat

func look(rel: Vector2, sens: float) -> void:
	var s := 0.0022 * sens
	yaw -= rel.x * s
	pitch = clampf(pitch - rel.y * s, -1.5, 1.5)
