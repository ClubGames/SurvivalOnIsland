class_name Player
extends CharacterBody3D
## Игрок: движение от первого лица, характеристики, инвентарь, оружие, вьюмодель

const EYE := 1.65
const EYE_CROUCH := 1.05
const GRAV := 20.0
const WATER_Y := -1.25

var game
var camera: Camera3D
var vm: ViewModel
var fishing: Fishing
var reload_total := 1.0
var flashlight: SpotLight3D
var flash_on := true          # F: фонарь включён (светит, только если в руках фонарик или фонарь на оружии)
# прицеливание (ПКМ с огнестрелом): ads_k — плавный переход 0..1; у винтовки при полном прицеливании — оптика
var ads := false
var ads_k := 0.0
var scoped := false
var force_ads := false        # автотест: прицеливание без мыши
var _att_sig := ""
var laser_beam: MeshInstance3D
var laser_dot: MeshInstance3D
const FOV := 72.0

var yaw := 0.0
var pitch := 0.0
var crouching := false
var force_crouch := false   # 0.35: для автотеста — идти пригнувшись
var _cap: CapsuleShape3D     # капсула тела: пригнувшись — ниже (пролезть в лаз пещеры)
var _cap_cs: CollisionShape3D
var _low := false
var swimming := false
# 0.31: ныряние. Под водой (голова ниже поверхности) тратится воздух; кончился — тонем
var air := 100.0
var head_under := false
const AIR_TIME := 30.0        # секунд под водой без маски
const AIR_TIME_MASK := 60.0   # с маской и трубкой
const AIR_REFILL := 35.0      # единиц воздуха в секунду над водой
const DROWN_DPS := 12.0       # урон в секунду, когда воздух кончился
const DIVE_SPEED := 2.2       # вниз/вверх (ласты — в полтора раза быстрее)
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
var wear: Array = Inv.make_wear()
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
var ghost_rot := 0.0              # поворот призрака вокруг вертикали (сам призрак может лежать по склону)
var ghost_why := ""             # почему предмет нельзя поставить (подсказка)
var build_piece := "foundation"   # что ставит план строительства
var bghost: Node3D                # призрак детали дома
var bghost_kind := ""
var bplace: Dictionary = {}       # куда встанет деталь: {ok, pos, rot, why, piece}
var cool := 0.0
var reloading := 0.0
var swing_t := 0.0
var recoil := 0.0
var bob := 0.0
var step_t := 0.0
var melee_t := -1.0
var auto_reload_t := -1.0
var fire_latch := false
var biome := -1        # биом под ногами (Terrain.B_*)
var cold := false      # холодно: ощущаемая температура не выше TEMP_COLD_BADGE
# --- температура и состояния (0.18) ---
var temp := 22.0               # ощущаемая температура, °C (тянется к окружающей)
var temp_env := 22.0           # температура окружения с учётом одежды и огня
var wet := 0.0                 # промок (0.20): 0..1 — под дождём и в воде; мокрому холоднее, сохнет у огня и под крышей
var _roof_t := 0.0
var _roofed := false
var poison := 0                # стадии отравления (1–2); третья превращается в тошноту
var poison_t := 0.0            # сколько ещё длится отравление
var nausea_t := 0.0            # сколько ещё длится тошнота
var vomit_t := 0.0             # до следующего приступа
var vomit_fx := 0.0            # приступ: камера качается сильнее
var lamp_fuel := 0.0           # секунд горения залитой в лампу порции масла
var _lamp_warned := false
var hurt_t := 0.0
var eye_h := EYE
var was_on_floor := true
var fall_vy := 0.0
# движение (0.19): инерция, склоны, ступеньки, плавная камера
var air_t := 0.0              # сколько уже без опоры: короткий отрыв на кочке или краю ступеньки — ещё не полёт
var cam_off := 0.0            # камера догоняет тело плавно (ступенька вверх/вниз — без рывка)
var land_dip := 0.0           # камера проседает при приземлении
var bob_k := 0.0              # сила покачивания при ходьбе (плавно нарастает и затухает)
var stumble_t := 0.0          # после жёсткого приземления — несколько мгновений еле идём
var sliding := false          # съезжаем по слишком крутому склону
var slide_vel := Vector3.ZERO
var step_hold := 0.0          # только что шагнули на ступеньку: миг без тяги вниз, пока капсула заходит на край
var landings := 0             # сколько раз «приземлялись» (для автотеста: подъём по лестнице — не прыжки)
var steps_up := 0             # сколько ступенек взяли
const COYOTE := 0.15          # столько можно провисеть без опоры, не считаясь в полёте
const STEP_H := 0.5           # самая высокая ступенька, на которую шагаем
const SLIDE_MAX := 6.0        # быстрее по крутому склону не съехать (трение) — и урона от падения нет
const ACCEL := 20.0           # разгон на земле, м/с²
const DECEL := 26.0           # торможение на земле
const AIR_ACCEL := 3.0        # в воздухе почти не повернуть
const BACK_K := 0.65          # назад идём медленнее
const SIDE_K := 0.85          # боком — тоже
var slow_t := 0.0             # замедление в колючках (Building.tick_spikes)
var last_attacker := ""      # сетевая игра: кто ранил последним (для сообщения о гибели)
# плавание: далеко от острова нельзя — там акулы
const SEA_WARN := 34.0       # с этого расстояния от берега — предупреждение (рифы и корабли — ближе)
const SEA_KILL := 48.0       # дальше — мгновенная гибель
# климат биомов
const CLIMATE_DESERT_THIRST := 1.8
const CLIMATE_COLD_DAY := 1.7
const CLIMATE_COLD_NIGHT := 2.3
const WARM_R := 9.0         # костёр греет в этом радиусе
## Температура (0.18): урон ниже TEMP_FREEZE и выше TEMP_HEAT, плашка — от TEMP_COLD_BADGE и TEMP_HOT_BADGE
const TEMP_FREEZE := 0.0
const TEMP_HEAT := 35.0
const TEMP_COLD_BADGE := 5.0
const TEMP_HOT_BADGE := 30.0
## Температура биомов, °C: [днём, ночью]
const BIOME_TEMP := {Terrain.B_BEACH: [27.0, 19.0], Terrain.B_JUNGLE: [31.0, 23.0], Terrain.B_FOREST: [17.0, 8.0],
	Terrain.B_PLAINS: [22.0, 11.0], Terrain.B_MOUNT: [9.0, 0.0], Terrain.B_DESERT: [40.0, 8.0], Terrain.B_SNOW: [-5.0, -15.0]}
const WET_COLD := 7.0          # промокший до нитки мёрзнет на столько °C сильнее (0.20)
const WET_SOAK := 40.0         # секунд под сильным ливнем, чтобы промокнуть до нитки
const WET_DRY := 150.0         # секунд, чтобы обсохнуть (у огня — вчетверо быстрее)
const FIRE_HEAT := 24.0       # вплотную к костру или печи — настолько теплее
const POISON_TIME := 70.0     # отравление длится (новая порция сырого продлевает)
const POISON_MAX := 3         # на третьей стадии отравление сменяется тошнотой
const NAUSEA_TIME := 45.0
const LAMP_BURN := 120.0      # секунд горения лампы на одну порцию масла
var shore_d := 0.0           # примерное расстояние до суши
var shore_t := 0.0
var sea_warn_t := 0.0
var last_shore := Vector3.ZERO   # последняя точка на суше — сюда выбросит вещи утонувшего
# лодка (0.20): на чём плывём, скорость, покачивание
var boat: Dictionary = {}
var boat_speed := 0.0
var boat_t := 0.0
var motor_on := false
var _boat_send_t := 0.0
var _fuel_msg_t := 0.0
var _boat_hit_t := 0.0
const RAFT_SPEED := 3.6        # плот на вёслах, м/с
const RAFT_TURN := 0.8
const BOAT_SPEED := 11.0       # моторка с работающим мотором
const BOAT_PADDLE := 2.0       # моторка без топлива — на вёслах
const BOAT_TURN := 1.25
const BOAT_LIM := 860.0        # дальше от центра острова — открытый океан, течение не пускает
## топливо мотора: секунд работы на полном ходу от одной порции
const FUEL := {"lamp_oil": 70.0, "turpentine": 40.0, "gasoline": 120.0}
# машины (0.28): тот же «седок» (boat), но едем по земле — см. _drive и Vehicles
var drive_tp := true             # камера сзади (C — переключить на вид из кабины)
var veh_vy := 0.0                # вертикальная скорость машины (прыжки с гребней)
var steer := 0.0
var _drv_was := false
var _horn_t := 0.0
var _crash_t := 0.0
var _deep_msg_t := 0.0
var _run_cool := {}
var death_cause := ""
var sea_death := false     # утащили акулы: тело и вещи выбросит на берег
# ранение: вместо гибели игрок падает и истекает кровью — его может поднять товарищ,
# он может подняться сам аптечкой или «вторым дыханием» (убить врага, лёжа на земле)
const EYE_DOWN := 0.5
const BLEED_COOP := 45.0      # секунд до гибели, если есть кому поднять
const BLEED_SOLO := 25.0      # одиночная игра: только аптечка или второе дыхание
const DOWN_OVERKILL := 150.0  # такой удар убивает сразу
const DOWN_HP := 30.0         # здоровье после подъёма
var downed := false
var bleed_t := 0.0
var bleed_max := 1.0
var downs := 0                # сколько раз падал за последние 3 минуты: каждое падение короче
var downs_t := 0.0
var hold_t := 0.0             # удержание E лёжа: аптечка / сдаться
# лестницы (World.climbs): игрок держится за перекладины — без гравитации, W/S — вверх/вниз
# сидение (0.25): на стуле, скамье, кресле самолёта — {type, pos, yaw, both, name}
var seat: Dictionary = {}
var sit_from := Vector3.ZERO     # откуда сели: сюда же и встаём (там точно свободно)
var sit_yaw := 0.0               # куда смотрит тело сидящего
const SIT_HIPS := 0.5            # таз позы «сидя» — на такой высоте над точкой тела
const EYE_SIT := 1.2             # глаза сидящего над точкой тела (≈ 0.7 м над сиденьем)
var climbing := false
# эмоции (0.26): жест виден другим игрокам; сам игрок на время жеста смотрит на себя со стороны
var gesture := ""
var gesture_t := 0.0
var gest_yaw := 0.0
var god := false               # консоль: бессмертие
var fly := false               # консоль: полёт сквозь стены
var tp_k := 0.0                  # 0 — от первого лица, 1 — камера позади (во время жеста)
var self_body: Humanoid
const TP_DIST := 2.6
var _tp_was := false
var climb_link: Dictionary = {}
var climb_snd := 0.0
var climb_hint := false

func _set_low(on: bool) -> void:
	if on == _low or _cap == null:
		return
	_low = on
	_cap.height = 1.15 if on else 1.8
	_cap_cs.position.y = _cap.height * 0.5

## Над головой (до роста стоя) — камень или стена
func _head_blocked() -> bool:
	var space := get_world_3d().direct_space_state
	for off in [Vector3.ZERO, Vector3(0.25, 0, 0), Vector3(-0.25, 0, 0), Vector3(0, 0, 0.25), Vector3(0, 0, -0.25)]:
		var q := PhysicsRayQueryParameters3D.create(position + off + Vector3(0, 0.9, 0), position + off + Vector3(0, 1.85, 0), 1)
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			return true
	return false

func setup(g) -> void:
	game = g
	collision_layer = 4
	collision_mask = 1
	floor_snap_length = 0.55          # прижимает к лестнице и склону вниз — без подскоков и «полётов» на каждой ступеньке
	floor_max_angle = deg_to_rad(46.0) # круче — уже не взбежать, а съехать (самые крутые сходни монументов — 44°)
	floor_constant_speed = true        # скорость по склону считаем сами (Actor.slope_k)
	floor_block_on_wall = true
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	_cap = cap
	_cap_cs = cs
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.05
	camera.far = 3000.0
	camera.position.y = EYE
	add_child(camera)
	ViewModel.set_look(g.my_look())
	vm = ViewModel.new()
	camera.add_child(vm)
	fishing = Fishing.new(self)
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

# ---------------- вьюмодель (см. ViewModel) ----------------
func build_viewmodel() -> void:
	vm.build(weapon, held_id, Items.att_of(held()))

func muzzle_world() -> Vector3:
	return vm.muzzle_global()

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
	var sig := str(Items.att_of(h))
	if w != weapon or hid != held_id or not is_same(h, _held_ref) or sig != _att_sig:
		var vm_changed := w != weapon or hid != held_id or sig != _att_sig
		_att_sig = sig
		weapon = w
		held_id = hid
		_held_ref = h
		reloading = 0.0
		auto_reload_t = -1.0
		if vm_changed:
			swing_t = 0.0
			cool = maxf(cool, 0.25)
			build_viewmodel()
			if w == "torch" and game != null and game.sfx != null:
				game.sfx.play("torch_on", 0.8)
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
	return it.get("weapon", false) or it.has("use") or it.has("deploy") or it.has("build")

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
		if float(u["hp"]) < 0.0:
			hurt_t = 0.4
			if hp <= 1.0:
				hp = 1.0     # сырая еда не убивает, но и не лечит
		else:
			game.sfx.play("pickup")
	if u.has("food"):
		food = minf(100.0, food + u["food"])
		game.sfx.play("eat")
	if u.has("water"):
		water = minf(100.0, water + u["water"])
		game.sfx.play("eat")
	game.hud.message("Использовано: %s" % it["name"], "info")
	if bool(u.get("cure", false)) and (poison > 0 or nausea_t > 0.0):
		cure_poison()
		game.hud.message("Травы сняли отравление", "good")
	elif randf() < float(it.get("raw", 0.0)):
		add_poison()

## Ещё одна порция сырого: отравление (не сильнее, но дольше), на третьей стадии — тошнота
func add_poison() -> void:
	if nausea_t > 0.0:
		nausea_t = maxf(nausea_t, NAUSEA_TIME * 0.6)
		game.hud.message("Вас снова мутит от сырого", "warn")
		return
	poison += 1
	poison_t = POISON_TIME
	if poison >= POISON_MAX:
		poison = 0
		poison_t = 0.0
		nausea_t = NAUSEA_TIME
		vomit_t = 2.5
		game.hud.message("Отравление переросло в тошноту — вас выворачивает. Помогут целебные травы", "warn")
	elif poison == 1:
		game.hud.message("Вы отравились сырой едой: голод растёт быстрее. Пожарьте еду на костре", "warn")
	else:
		game.hud.message("Отравление не проходит (%d/%d) — ещё порция сырого, и начнётся тошнота" % [poison, POISON_MAX], "warn")

func cure_poison() -> void:
	poison = 0
	poison_t = 0.0
	nausea_t = 0.0
	vomit_fx = 0.0

## Отравление и тошнота: голод (и при рвоте — вода и здоровье). true — игрок погиб
func _tick_poison(dt: float) -> bool:
	if poison > 0:
		poison_t -= dt
		food = maxf(0.0, food - dt * 0.45)
		hp -= dt * 0.06
		if poison_t <= 0.0:
			poison = 0
			game.hud.message("Отравление прошло", "good")
	if nausea_t > 0.0:
		nausea_t -= dt
		vomit_t -= dt
		if vomit_t <= 0.0:
			vomit_t = randf_range(7.0, 11.0)
			vomit_fx = 1.0
			food = maxf(0.0, food - 7.0)
			water = maxf(0.0, water - 9.0)
			hp -= 3.0
			hurt_t = 0.4
			game.sfx.play("hurt", 0.5)
			game.fx.vomit(eye_pos() + forward() * 0.4 + Vector3(0, -0.25, 0), forward())
		if nausea_t <= 0.0:
			nausea_t = 0.0
			game.hud.message("Тошнота прошла", "good")
	vomit_fx = maxf(0.0, vomit_fx - dt * 0.7)
	if hp <= 0.0:
		death_cause = "Отравление"
		_die()
		return true
	return false

## Тепло одежды: сумма по надетому
func clothing_warmth() -> float:
	var w := 0.0
	for s in wear:
		if s != null:
			w += float(Items.ITEMS.get(String(s["id"]), {}).get("warm", 0.0))
	return w

## Температура окружения у игрока, °C: биом, время суток, высота, вода, одежда, огонь рядом и в руках
func env_temp() -> float:
	var g = game
	biome = g.world.terrain.biome(position.x, position.z)
	var bt: Array = BIOME_TEMP.get(biome, [20.0, 12.0])
	var dl: float = clampf(float(g.sky.daylight), 0.0, 1.0)
	var t: float = lerpf(float(bt[1]), float(bt[0]), dl)
	# высоко в горах холоднее: −0,15 °C на метр выше 25 м
	t -= maxf(0.0, position.y - 25.0) * 0.15
	if swimming:
		t -= 6.0
	# погода (0.20): тучи и ветер холодят, мокрая одежда греет хуже, а сам мокрый мёрзнет
	var wth = g.get("weather")
	if wth != null and not bool(g.get("climate_off")):
		t -= float(wth.overcast) * 2.5 * dl + float(wth.wind_k) * 4.0 + float(wth.snow_k) * 3.0
		t += float(wth.sand_k) * 3.0 * dl
	t -= wet * WET_COLD
	# одежда греет в холоде и немного перегревает в жару
	var w := clothing_warmth() * (1.0 - 0.5 * wet)
	t += w if t < 22.0 else w * 0.3
	# костёр и печь: чем ближе, тем теплее
	var heat := 0.0
	for f in g.world.fires:
		var d := (f as Vector3).distance_to(position)
		if d < WARM_R:
			heat = maxf(heat, FIRE_HEAT * pow(1.0 - d / WARM_R, 0.6))
	if weapon == "torch":
		heat = maxf(heat, 6.0)
	elif weapon == "oil_lamp" and lamp_lit():
		heat = maxf(heat, 3.0)
	# в жару огонь не спасает, но и не нужен: тепло от огня добавляется только до 30 °C
	if heat > 0.0 and t < 30.0:
		t = minf(30.0, t + heat)
	return t

## Климат: множители голода (x) и жажды (y) по ощущаемой температуре. Холод — голод, жара — жажда
func _climate() -> Vector2:
	temp_env = env_temp()
	if bool(game.get("climate_off")):
		temp_env = 22.0
		temp = 22.0
	cold = temp <= TEMP_COLD_BADGE
	var k := Vector2.ONE
	if temp <= TEMP_FREEZE:
		k.x = CLIMATE_COLD_NIGHT
	elif temp <= TEMP_COLD_BADGE:
		k.x = CLIMATE_COLD_DAY
	if temp >= TEMP_HEAT:
		k.y = CLIMATE_DESERT_THIRST * 1.25
	elif temp >= TEMP_HOT_BADGE:
		k.y = CLIMATE_DESERT_THIRST
	return k

## Намокание (0.20): дождь под открытым небом (и снегопад — слабее), вода; сохнет у огня, под крышей и на солнце
func _tick_wet(dt: float) -> void:
	var wth = game.get("weather")
	if swimming or position.y < WATER_Y - 0.6:
		wet = 1.0
		return
	var rain := 0.0
	if wth != null:
		rain = float(wth.rain_k) + float(wth.snow_k) * 0.35
	if rain > 0.05:
		_roof_t -= dt
		if _roof_t <= 0.0:
			_roof_t = 0.5
			_roofed = not wth.open_sky(position)
	else:
		_roofed = false
	if rain > 0.05 and not _roofed:
		wet = minf(1.0, wet + dt * rain / WET_SOAK)
	else:
		var dry := 1.0 / WET_DRY
		if warm():
			dry *= 4.0
		elif _roofed:
			dry *= 1.5
		if temp_env > 25.0:
			dry *= 2.0
		wet = maxf(0.0, wet - dt * dry)

## Урон от холода и жары. true — игрок погиб
func _tick_temp(dt: float) -> bool:
	temp = move_toward(temp, temp_env, dt * (0.9 if absf(temp - temp_env) > 12.0 else 0.5))
	var dmg := 0.0
	if temp < TEMP_FREEZE:
		dmg = 0.3 + (TEMP_FREEZE - temp) * 0.04
	elif temp > TEMP_HEAT:
		dmg = 0.25 + (temp - TEMP_HEAT) * 0.05
	if dmg <= 0.0:
		return false
	hp -= dt * dmg
	if hp <= 0.0:
		death_cause = "Замёрз насмерть" if temp < TEMP_FREEZE else "Тепловой удар"
		_die()
		return true
	return false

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
	# только безопасная еда: сырое быстрая еда не трогает (отравление)
	for id in ["cooked_meat", "fish", "baked_potato", "grilled_corn", "corn_bread", "baked_pumpkin", "canned", "sweet_corn", "banana", "pine_nuts",
			"coconut", "cactus_fruit", "corn", "mushroom", "berries"]:
		if count(id) > 0:
			use_item(id)
			return
	game.hud.message("Нет еды", "warn")

func quick_drink() -> void:
	for id in ["water", "berry_mors", "coconut", "cactus_fruit", "berries"]:
		if count(id) > 0:
			use_item(id)
			return
	game.hud.message("Нет воды", "warn")

func damage(amount: float, dir: Vector3) -> void:
	if not alive or god:
		return
	var raw := amount
	amount *= 1.0 - protection()
	_wear_clothes(raw)
	hurt_t = 0.4
	game.sfx.play("hurt")
	game.hud.hurt(amount, dir)
	if downed:
		# добивают лежачего: кровь уходит быстрее
		bleed_t -= amount * 0.35
		if bleed_t <= 0.0 or amount >= DOWN_OVERKILL:
			_die()
		return
	hp -= amount
	if hp <= 0.0:
		if can_go_down(amount):
			go_down()
		else:
			_die()

## Можно ли упасть раненым вместо гибели: не в воде, не от огромного удара, не в третий раз подряд
func can_go_down(amount: float) -> bool:
	return bool(game.downed_ok) and amount < DOWN_OVERKILL and not swimming and downs < 3 and death_cause == ""

func go_down() -> void:
	downed = true
	stop_gesture()
	hp = 0.0
	downs += 1
	downs_t = 180.0
	var coop: bool = game.has_rescuer()
	bleed_max = (BLEED_COOP if coop else BLEED_SOLO) / float(downs)
	bleed_t = bleed_max
	hold_t = 0.0
	ads = false
	reloading = 0.0
	melee_t = -1.0
	climbing = false
	fishing.cancel()
	game.sfx.play("death", 0.6, 0.03)
	game.on_player_downed()

## Подняться: товарищ помог, аптечка или второе дыхание
func get_up(hp_v: float, msg: String) -> void:
	if not downed or not alive:
		return
	downed = false
	hp = hp_v
	hold_t = 0.0
	bleed_t = 0.0
	game.sfx.play("grunt", 0.7)
	if msg != "":
		game.hud.message(msg, "good")

## Лёжа: истекаем кровью. true — умер
func _bleed(dt: float) -> bool:
	bleed_t -= dt
	if bleed_t <= 0.0:
		_die()
		return true
	return false

## Звук шага по поверхности: вода, доски/камень построек, бетон монументов, песок, трава
func _step_sound(ground: float) -> String:
	if swimming or ground < 0.1:
		return "step_water"
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y < 0.6:
			continue
		var col = c.get_collider()
		if col is Node and (col as Node).has_meta("build"):
			var b: Dictionary = (col as Node).get_meta("build")
			var t := String(b.get("tier", "wood"))
			return "step_stone" if t == "stone" or t == "metal" else "step_wood"
		if col is Node and not (col as Node).has_meta("terrain"):
			return "step_stone"     # бетон и камень монументов, валуны
	return "step_dirt" if ground < 2.4 else "step"

# ---------------- прочность ----------------
## Износ вещи в руках: удар, выстрел, секунда горения факела. На нуле вещь ломается и пропадает.
func wear_held(amount: float) -> void:
	if sel >= 0 and sel < belt.size():
		wear_slot(belt, sel, amount)

## Износ вещи в ячейке; true — сломалась
func wear_slot(arr: Array, i: int, amount: float) -> bool:
	var s = arr[i]
	if s == null or amount <= 0.0 or not Items.has_dur(String(s["id"])):
		return false
	var mx := Items.max_dur(String(s["id"]))
	var before := Items.dur_of(s)
	var d := before - amount
	var hud_ok: bool = game != null and game.hud != null
	if d > 0.0:
		s["dur"] = d
		if before > mx * 0.1 and d <= mx * 0.1 and hud_ok:
			game.hud.message("«%s» вот-вот сломается — почините у верстака" % Items.item_name(String(s["id"])), "warn")
		if hud_ok and int(ceil(before * 50.0 / mx)) != int(ceil(d * 50.0 / mx)):
			game.hud.update_hotbar()
		return false
	arr[i] = null
	if hud_ok:
		game.hud.message("«%s» сломался" % Items.item_name(String(s["id"])), "warn")
	if game != null and game.sfx != null:
		game.sfx.play("break_wood", 0.7)
	changed()
	return true

## Одежда изнашивается на столько, сколько урона она поглотила
func _wear_clothes(raw: float) -> void:
	for i in wear.size():
		var s = wear[i]
		if s != null:
			wear_slot(wear, i, raw * float(Items.ITEMS[s["id"]].get("protect", 0.0)))

## Цена ремонта: половина ресурсов рецепта (без компонентов) пропорционально износу.
## Пусто — чинить нечего.
static func repair_cost(s) -> Dictionary:
	if s == null or not Items.has_dur(String(s["id"])):
		return {}
	var id := String(s["id"])
	var miss := 1.0 - Items.dur_of(s) / Items.max_dur(id)
	if miss <= 0.001:
		return {}
	var out := {}
	var rec: Dictionary = Crafting.RECIPES.get(id, {})
	var base: Dictionary = rec.get("cost", {})
	# 0.32: простые детали (доски, гвозди, кожа, клей, лист железа) считаются по своему сырью, сложные не нужны
	var raw := {}
	for r in base:
		if Crafting.BASE_PARTS.has(r):
			var pr: Dictionary = Crafting.RECIPES[r]
			for rr in pr["cost"]:
				raw[rr] = float(raw.get(rr, 0.0)) + float(pr["cost"][rr]) * float(base[r]) / float(pr["out"])
		elif not Items.COMPONENTS.has(r):
			raw[r] = float(raw.get(r, 0.0)) + float(base[r])
	for r in raw:
		out[r] = maxi(1, ceili(float(raw[r]) * 0.5 * miss))
	if out.is_empty():
		out["metal_frag"] = maxi(1, ceili(float(Items.ITEMS[id].get("price", 10.0)) * 0.5 * miss))
	return out

## Уровень верстака, нужный для ремонта (не ниже 1)
static func repair_wb(id: String) -> int:
	return maxi(1, int(Crafting.RECIPES.get(id, {}).get("wb", 1)))

## Почему нельзя починить ("" — можно)
func repair_blocker(s, wb: int) -> String:
	var c := repair_cost(s)
	if c.is_empty():
		return "Вещь целая"
	if wb < repair_wb(String(s["id"])):
		return "Нужен верстак ур. %d рядом" % repair_wb(String(s["id"]))
	for r in c:
		if count(r) < int(c[r]):
			return "Не хватает: %s" % Items.item_name(r)
	return ""

## Ремонт до полной прочности за ресурсы
func repair_slot(arr: Array, i: int, wb: int) -> bool:
	var s = arr[i]
	if repair_blocker(s, wb) != "":
		return false
	var c := repair_cost(s)
	for r in c:
		take(r, int(c[r]))
	s.erase("dur")
	if game != null and game.sfx != null:
		game.sfx.play("repair")
	changed()
	return true

# ---------------- лестницы ----------------
## Зона лестницы, у которой стоит игрок (пусто — рядом нет)
func _ladder_zone() -> Dictionary:
	if game == null or game.world == null:
		return {}
	for L in game.world.climbs:
		if String(L["kind"]) != "ladder":
			continue
		var rel: Vector3 = position - (L["line"] as Vector3)
		if rel.y < -0.5 or rel.y > float(L["h"]) + 0.5:
			continue
		var nn: Vector3 = L["n"]
		var along := rel.x * nn.x + rel.z * nn.z
		if along < -0.75 or along > float(L["top_off"]) + 0.3:
			continue
		var lat := rel.x * -nn.z + rel.z * nn.x
		if absf(lat) > float(L["w"]) / 2.0 + 0.4:
			continue
		return L
	return {}

## Лазанье: W — вверх (глядя вниз — вниз), S — вниз, прыжок — отпустить. true — игрок на лестнице
func _climb(dt: float, fz: float, wish: Vector3, walk: bool) -> bool:
	var L := _ladder_zone()
	if L.is_empty():
		climbing = false
		return false
	var line: Vector3 = L["line"]
	var nn: Vector3 = L["n"]
	var hh: float = L["h"]
	var rel := position - line
	var y := rel.y
	var along := rel.x * nn.x + rel.z * nn.z
	var lat := rel.x * -nn.z + rel.z * nn.x
	if not climbing:
		var toward := wish.length() > 0.1 and (wish.x * nn.x + wish.z * nn.z) / wish.length() > 0.3
		if y < hh - 0.35 and ((walk and fz > 0.1 and toward) or (not is_on_floor() and velocity.y < -0.5 and y > 0.3)):
			climbing = true
			climb_link = L
			if not climb_hint and game.hud != null:
				climb_hint = true
				game.hud.message("Лестница: W — вверх, S — вниз (или W, глядя вниз), пробел — спрыгнуть", "info")
		else:
			return false
	if walk and Input.is_action_just_pressed("jump"):
		climbing = false
		velocity = -nn * 3.0 + Vector3(0, 2.5, 0)
		move_and_slide()
		return true
	var c := 0.0
	if walk:
		c = fz if pitch > -0.6 else -fz
	var v := Vector3.ZERO
	if y >= hh - 0.4 and c > 0.0:
		# наверху: перешагиваем на площадку
		v = nn * 2.4 + Vector3.UP * (2.6 if y < hh + 0.12 else 0.0)
	else:
		if c < 0.0 and is_on_floor() and y < 0.6:
			climbing = false
			return false
		v = Vector3.UP * c * 3.2
		# держимся линии лестницы, чтобы пролезать в люки
		var lat_v := Vector3(-nn.z, 0, nn.x)
		v -= nn * clampf(along * 6.0, -2.5, 2.5) + lat_v * clampf(lat * 6.0, -2.5, 2.5)
	velocity = v
	move_and_slide()
	if is_on_floor() and y >= hh - 0.15 and along > 0.3:
		climbing = false
	climb_snd += absf(v.y) * dt
	if climb_snd > 0.55:
		climb_snd = 0.0
		game.sfx.play("step_wood" if String(L.get("mat", "wood")) == "wood" else "step_stone", 0.45)
	return true

## Ступенька (лестница, порог, камень): впереди отвесный край не выше STEP_H, наверху ровная площадка —
## поднимаемся ровно на её высоту, без подбрасывания и падения обратно. Крутой склон (не отвесный) ступенькой
## не считается: по нему не взбежать, только съехать
func _try_step(wish: Vector3, _dt: float) -> bool:
	var dir := Vector3(wish.x, 0, wish.z)
	if dir.length() < 0.1:
		return false
	dir = dir.normalized()
	var riser := false
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		var nh := Vector3(n.x, 0, n.z)
		# край ступеньки капсула задевает скруглённым низом — нормаль там наклонная, это тоже «стенка»
		if n.y < 0.8 and n.y > -0.3 and nh.length() > 0.1 and nh.normalized().dot(dir) < -0.3:
			riser = true
	if not riser:
		return false
	# 0.23: под низкой притолокой (дверной проём) пробуем подняться пониже: сначала на полные STEP_H, потом меньше —
	# невысокий порог или пол домика у самой двери иначе был непреодолим (наверху капсула упиралась в притолоку)
	var head := STEP_H
	var colu := KinematicCollision3D.new()
	if test_move(global_transform, Vector3(0, STEP_H, 0), colu):
		head = colu.get_travel().length() - 0.02
	var rise := -1.0
	for sh: float in [STEP_H, 0.35, 0.25, 0.16]:
		if sh > head + 0.001:
			continue
		var xf := global_transform
		xf.origin += Vector3(0, sh, 0)
		if test_move(xf, dir * 0.4):
			continue          # и наверху стена — это не ступенька (или ниже не пройти под притолокой)
		# дальше за краем — опора, и не крутая (иначе это склон, а не ступенька)
		var far := xf.translated(dir * 0.4)
		var colf := KinematicCollision3D.new()
		if not test_move(far, Vector3(0, -sh - 0.05, 0), colf):
			return false          # пустота: край обрыва
		if colf.get_normal().y < 0.6:
			return false          # наверху круто
		# поднимаемся ровно настолько, чтобы скруглённый низ капсулы лёг на край, — дальше она сама перекатится на ступеньку
		var near := xf.translated(dir * 0.1)
		var col := KinematicCollision3D.new()
		if not test_move(near, Vector3(0, -sh - 0.05, 0), col):
			return false
		rise = sh - col.get_travel().length()
		break
	if rise < 0.03 or rise > STEP_H:
		return false
	global_position += Vector3(0, rise + 0.005, 0)
	velocity.y = 0.0
	step_hold = 0.12
	cam_off -= rise
	air_t = 0.0
	steps_up += 1
	return true

func _die() -> void:
	if god:
		hp = maxf(hp, 50.0)     # бессмертие из консоли: ни голод, ни холод, ни море не убивают
		return
	hp = 0.0
	stop_gesture()
	tp_k = 0.0
	camera.position.z = 0.0
	if self_body != null:
		self_body.visible = false
	alive = false
	downed = false
	hold_t = 0.0
	game.sfx.play("death", 1.0, 0.03)
	if riding():
		dismount(false)
	stand_up()
	fishing.cancel()
	flashlight.visible = false
	_update_laser(false)
	ads = false
	game.on_player_death()

## Расстояние до ближайшей суши: кольца проб рельефа вокруг игрока (до 64 м)
## Надета ли вещь (0.31: маска, ласты)
func has_worn(id: String) -> bool:
	for s in wear:
		if s != null and String(s["id"]) == id:
			return true
	return false

## Воздух (0.31): голова под водой — расходуется (с маской вдвое медленнее), над водой — быстро набирается.
## true — игрок утонул
func _air_tick(dt: float) -> bool:
	head_under = camera.global_position.y < WATER_Y - 0.05 and not riding() and not driving()
	if not head_under:
		air = minf(100.0, air + dt * AIR_REFILL)
		return false
	air = maxf(0.0, air - dt * 100.0 / (AIR_TIME_MASK if has_worn("diving_mask") else AIR_TIME))
	if god:
		air = maxf(air, 50.0)
	if air > 0.0:
		return false
	hp -= dt * DROWN_DPS
	hurt_t = maxf(hurt_t, 0.15)
	if randf() < dt * 0.5:
		game.hud.message("Нечем дышать — всплывайте! (Пробел)", "warn")
	if hp <= 0.0:
		death_cause = "Утонул"
		_die()
		return true
	return false

func shore_distance() -> float:
	var W = game.world
	if W.h(position.x, position.z) > WATER_Y + 0.2:
		return 0.0
	var r := 4.0
	while r <= 64.0:
		var n := maxi(12, int(r * 0.9))
		for i in n:
			var a := TAU * i / n
			if W.h(position.x + cos(a) * r, position.z + sin(a) * r) > WATER_Y + 0.2:
				return r
		r += 4.0
	return 999.0

## Открытое море: предупреждение, а дальше — акулы. true — игрок погиб.
func _sea_check(dt: float, ground: float) -> bool:
	if ground > WATER_Y + 0.2:
		last_shore = position
		shore_d = 0.0
		return false
	if not swimming:
		return false
	shore_t -= dt
	if shore_t <= 0.0:
		shore_t = 0.3
		shore_d = shore_distance()
	sea_warn_t -= dt
	if shore_d >= SEA_KILL:
		death_cause = "Вас утащили акулы: нельзя заплывать далеко от острова"
		sea_death = true
		last_attacker = "акулы"
		game.fx.blood(position + Vector3(0, 0.3, 0), Vector3.UP, 24)
		game.hud.message(death_cause, "warn")
		_die()
		return true
	if shore_d >= SEA_WARN and sea_warn_t <= 0.0:
		sea_warn_t = 2.5
		game.hud.message("Слишком далеко от берега — в глубине акулы! Плывите назад", "warn")
		game.hud.flash_near_miss()
	return false

# ---------------- эмоции (0.26) ----------------
## Куда повёрнуто тело (для других игроков): сидя — по сиденью, в жесте — куда смотрели в начале
func body_yaw() -> float:
	if seated():
		return sit_yaw
	if driving():
		return float(boat["rot"])
	return gest_yaw if gesture != "" else yaw

## Показать эмоцию. false — нельзя (ранен, плывёт, в лодке, на лестнице)
func play_gesture(id: String) -> bool:
	if not Gestures.has(id) or not alive or downed or swimming or climbing or riding():
		return false
	if seated() and Gestures.is_body(id):
		return false      # на стуле не сесть на землю и не лечь
	if gesture == "":
		gest_yaw = sit_yaw if seated() else yaw
	gesture = id
	gesture_t = 0.0
	ads = false
	_ensure_self_body()
	game.net.send_gesture(id)
	game.gesture_reply(position, id)
	return true

## Прервать эмоцию (шаг, выстрел, урон…)
func stop_gesture() -> void:
	if gesture == "":
		return
	gesture = ""
	gesture_t = 0.0
	game.net.send_gesture("")

## 0.36: внешность сменилась — тело для вида со стороны и руки от первого лица собираются заново
func refresh_look() -> void:
	if self_body != null:
		var was := self_body.visible
		self_body.queue_free()
		self_body = null
		if was:
			_ensure_self_body()
			self_body.visible = true
	ViewModel.set_look(game.my_look())
	build_viewmodel()

## Своё тело для вида со стороны (жесты, 0.28: езда) — создаётся при первой надобности
func _ensure_self_body() -> void:
	if self_body != null:
		return
	self_body = Humanoid.new()
	self_body.app = game.my_look()     # 0.36: как в редакторе персонажа
	self_body.build("player", "")
	self_body.top_level = true
	self_body.visible = false
	add_child(self_body)

## Каждый кадр после камеры: время жеста, отмена, камера сзади и своё тело
func _gesture_tick(dt: float, moving: bool, firing: bool) -> void:
	if gesture != "":
		if moving or firing or ads or downed or swimming or climbing or riding() or hurt_t > 0.0 or (Gestures.is_body(gesture) and velocity.y > 1.0):
			stop_gesture()
		else:
			var t0 := gesture_t
			gesture_t += dt
			for snd in Gestures.sounds_between(gesture, t0, gesture_t):
				game.sfx.play(snd, 0.8)      # 0.27: свои хлопки, свист, «эй!»
			if gesture_t >= Gestures.dur(gesture):
				gesture = ""
				gesture_t = 0.0
	var drv := driving()
	if drv:
		_ensure_self_body()
	tp_k = move_toward(tp_k, 1.0 if gesture != "" or (drv and drive_tp) else 0.0, dt / 0.35)
	if self_body == null:
		return
	var show := tp_k > 0.01
	self_body.visible = show
	if show or _tp_was:
		vm.visible = tp_k < 0.3 and not scoped    # руки от первого лица прячем, пока камера сзади
	_tp_was = show
	# 0.28: за рулём оружия в руках нет
	if drv:
		vm.visible = false
	elif _drv_was:
		vm.visible = tp_k < 0.3 and not scoped
	_drv_was = drv
	if not show:
		camera.position.z = 0.0
		return
	self_body.global_position = global_position
	self_body.rotation = Vector3(0, body_yaw() + PI, 0)
	self_body.gesture = gesture
	self_body.gesture_t = gesture_t
	self_body.animate(0.0, 0.0, "sit" if seated() or drv else "normal", 0.0, 0.0, false)
	# камера отъезжает назад-вверх по направлению взгляда; стена между — подходим ближе
	var k := tp_k * tp_k * (3.0 - 2.0 * tp_k)
	var head := Vector3(camera.position.x, camera.position.y, 0.0)
	var back: Vector3 = camera.transform.basis.z * TP_DIST + Vector3(0, 0.35, 0)
	var excl: Array[RID] = [get_rid()]
	if drv:
		# машина: камера дальше и выше, сама машина вид не заслоняет
		back = camera.transform.basis.z * float(Vehicles.VEH[String(boat["kind"])]["cam"]) + Vector3(0, 1.1, 0)
		var vn = boat.get("node")
		if vn is CollisionObject3D:
			excl.append((vn as CollisionObject3D).get_rid())
	var from := global_transform * head
	var to := global_transform * (head + back)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = excl
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var f := 1.0
	if not hit.is_empty():
		f = clampf(from.distance_to(hit["position"]) / from.distance_to(to) - 0.08, 0.1, 1.0)
	camera.position = head + back * f * k

# ---------------- сидение (0.25) ----------------
func seated() -> bool:
	return not seat.is_empty()

## Где на самом деле стоит игрок (сидящий — там, откуда сел): для сохранения
func stand_pos() -> Vector3:
	if driving():
		return _vehicle_exit(boat)     # 0.28: из сохранения встаём рядом с машиной, а не внутри неё
	return sit_from if seated() else position

## Сесть на стул или скамью. false — нельзя (занято, ранен, в лодке…)
func sit_on(s: Dictionary) -> bool:
	if seated() or riding() or downed or not alive or swimming or climbing:
		return false
	var sp: Vector3 = s["pos"]
	for pp in game.net.puppet_list():
		if pp.alive and bool(pp.get("sitting")) and (pp.position + Vector3(0, SIT_HIPS, 0)).distance_to(sp) < 0.4:
			game.hud.message("Место занято", "warn")
			return false
	var yw := float(s["yaw"])
	if bool(s.get("both", false)):
		# скамья без спинки: садимся лицом туда, откуда подошли
		var f := Vector3(-sin(yw), 0, -cos(yw))
		var to_me := Vector3(position.x - sp.x, 0, position.z - sp.z)
		if to_me.dot(f) < 0.0:
			yw += PI
	seat = s
	sit_from = position
	sit_yaw = yw
	yaw = yw
	pitch = clampf(pitch, -0.6, 0.4)
	velocity = Vector3.ZERO
	speed_now = 0.0
	crouching = false
	_set_low(false)
	ads = false
	_place_on_seat()
	game.hud.message("Вы сели (%s). Отдых: силы и здоровье восстанавливаются быстрее. [E], прыжок или шаг — встать" % String(s.get("name", "место")), "info")
	return true

func stand_up() -> void:
	if not seated():
		return
	seat = {}
	position = sit_from
	velocity = Vector3.ZERO
	was_on_floor = false
	fall_vy = 0.0
	air_t = 0.0
	cam_off = clampf(cam_off - 0.3, -0.45, 0.45)

func _place_on_seat() -> void:
	position = (seat["pos"] as Vector3) - Vector3(0, SIT_HIPS, 0)
	velocity = Vector3.ZERO

## Кадр сидения: тело на месте, крутим только головой; шаг, прыжок или ранение — встаём
func _sit_tick(dt: float, walk: bool) -> float:
	if downed or not alive or (walk and (Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("move_forward")
			or Input.is_action_just_pressed("move_back") or Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("move_right"))):
		stand_up()
		return float(game.world.h(position.x, position.z))
	_place_on_seat()
	speed_now = 0.0
	air_t = 0.0
	was_on_floor = true
	fall_vy = 0.0
	stamina = minf(100.0, stamina + dt * 10.0)     # отдых сидя: силы возвращаются заметно быстрее
	return position.y

# ---------------- лодки (0.20) ----------------
func riding() -> bool:
	return not boat.is_empty()

## Место в лодке (в координатах лодки): на плоту — посередине, в моторке — у мотора
static func seat_of(kind: String) -> Vector3:
	if Vehicles.is_vehicle(kind):
		return Vehicles.VEH[kind]["seat"]
	return Vector3(0, 0.2, 1.15) if kind == "motor_boat" else Vector3(0, 0.22, 0.35)

## За рулём машины (не в лодке)
func driving() -> bool:
	return not boat.is_empty() and Vehicles.is_vehicle(String(boat.get("kind", "")))

## Сесть в лодку. false — занято или нельзя
func mount(d: Dictionary) -> bool:
	if riding() or downed or not alive:
		return false
	var rider := String(d.get("rider", ""))
	var me: String = String(game.net.my_name)
	if rider != "" and rider != me:
		game.hud.message("%s уже правит %s" % [String(d["name"]), rider], "warn")
		return false
	boat = d
	d["rider"] = me
	boat_speed = 0.0
	motor_on = false
	velocity = Vector3.ZERO
	swimming = false
	_place_on_boat()
	game.net.send_boat(d, true)
	if Vehicles.is_vehicle(String(d["kind"])):
		veh_vy = 0.0
		steer = 0.0
		yaw = float(d["rot"])
		pitch = -0.12
		stop_gesture()
		game.hud.message("%s: W/S — газ и задний ход, A/D — руль, пробел — тормоз, R — сигнал, C — вид, Tab — %s, E — выйти. Едет на бензине из вашего инвентаря или из %s" % [
			String(d["name"]), "кузов" if String(d["kind"]) == "car" else "сумка", "кузова" if String(d["kind"]) == "car" else "сумки"], "info")
		return true
	var motor := String(d["kind"]) == "motor_boat"
	game.hud.message("%s: W/S — %s, A/D — поворот, E — сойти, Tab — груз%s" % [
		String(d["name"]), "газ и задний ход" if motor else "грести вперёд и назад",
		" (мотор берёт ламповое масло, скипидар или бензин из вашего инвентаря)" if motor else ""], "info")
	return true

## E в лодке: у берега — сойти; в открытом море — только по второму нажатию (там акулы)
var _jump_off_t := -10.0
func leave_boat() -> void:
	if not riding():
		return
	if driving():
		if absf(boat_speed) > 4.0:
			game.hud.message("На ходу не выпрыгнуть — сначала притормозите (пробел)", "warn")
			return
		dismount()
		return
	var base: Vector3 = boat["base"]
	var land := false
	for i in 16:
		var a := float(i) * TAU / 16.0
		if float(game.world.h(base.x + cos(a) * 5.5, base.z + sin(a) * 5.5)) > 0.15:
			land = true
			break
	var now := float(game.elapsed)
	if not land and float(game.world.h(base.x, base.z)) < -3.0 and now - _jump_off_t > 2.5:
		_jump_off_t = now
		game.hud.message("Берега рядом нет: здесь глубоко и водятся акулы. Нажмите E ещё раз, чтобы всё-таки прыгнуть в воду", "warn")
		return
	dismount()

## Сойти: на берег рядом, если он есть, иначе — в воду у борта
func dismount(to_land: bool = true) -> void:
	if not riding():
		return
	var d := boat
	boat = {}
	motor_on = false
	game.sfx.set_motor(0.0, 1.0)
	d["rider"] = ""
	boat_speed = 0.0
	var base: Vector3 = d["base"]
	var spot := Vector3.INF
	if Vehicles.is_vehicle(String(d["kind"])):
		spot = _vehicle_exit(d)
		veh_vy = 0.0
		steer = 0.0
	elif to_land:
		var best := INF
		for r in [2.4, 3.2, 4.2, 5.5]:
			for i in 16:
				var a := float(i) * TAU / 16.0
				var q := base + Vector3(cos(a), 0, sin(a)) * float(r)
				var hh: float = game.world.h(q.x, q.z)
				if hh < 0.15 or game.world.terrain.slope(q.x, q.z) > 0.35:
					continue
				var score := q.distance_to(position) + absf(hh) * 0.3
				if score < best:
					best = score
					spot = Vector3(q.x, hh + 0.15, q.z)
			if spot != Vector3.INF:
				break
	if spot == Vector3.INF:
		var side := Basis(Vector3.UP, float(d["rot"])) * Vector3(1.6, 0, 0)
		spot = Vector3(base.x + side.x, WATER_Y, base.z + side.z)
	position = spot
	velocity = Vector3.ZERO
	was_on_floor = false
	fall_vy = 0.0
	game.net.send_boat(d, true)
	game.world.mark(d)

func _place_on_boat() -> void:
	var d := boat
	var base: Vector3 = d["base"]
	position = base + Basis(Vector3.UP, float(d["rot"])) * seat_of(String(d["kind"]))
	velocity = Vector3.ZERO

## Взять порцию топлива для мотора из инвентаря (масло лучше скипидара)
func _refuel(d: Dictionary) -> bool:
	for id in ["lamp_oil", "turpentine", "gasoline"]:
		if count(id) > 0 and take(id, 1):
			d["fuel"] = float(d.get("fuel", 0.0)) + float(FUEL[id])
			game.hud.message("Мотор заправлен: %s (−1)" % Items.item_name(id), "info")
			game.hud.inventory_changed()
			return true
	return false

## Движение в лодке: W/S — ход, A/D — поворот. Лодка упирается в мель и берег, в шторм её качает и сносит.
## Возвращает высоту дна под лодкой
func _ride(dt: float, walk: bool, fx: float, fz: float) -> float:
	var g = game
	var d := boat
	if d.get("removed", false) or d.get("node") == null or not is_instance_valid(d.get("node")):
		boat = {}
		motor_on = false
		g.sfx.set_motor(0.0, 1.0)
		if Vehicles.is_vehicle(String(d.get("kind", ""))):
			position.y = maxf(position.y, float(g.world.h(position.x, position.z)) + 0.1)
		else:
			position.y = WATER_Y
		return float(g.world.h(position.x, position.z))
	if Vehicles.is_vehicle(String(d["kind"])):
		return _drive(dt, walk, fx, fz)
	crouching = true
	var kind := String(d["kind"])
	var motor := kind == "motor_boat"
	var throttle := fz if walk and not downed else 0.0      # раненый не гребёт
	var turn_in := fx if walk and not downed else 0.0
	var vmax := RAFT_SPEED
	motor_on = false
	if motor:
		vmax = BOAT_PADDLE
		if absf(throttle) > 0.05:
			if float(d.get("fuel", 0.0)) <= 0.0:
				if not _refuel(d) and _fuel_msg_t <= 0.0:
					_fuel_msg_t = 8.0
					g.hud.message("Мотор заглох: нет топлива. Нужно ламповое масло, скипидар или бензин — пока что на вёслах", "warn")
			if float(d.get("fuel", 0.0)) > 0.0:
				motor_on = true
				vmax = BOAT_SPEED
				d["fuel"] = maxf(0.0, float(d["fuel"]) - dt * absf(throttle))
	_fuel_msg_t -= dt
	var wth = g.get("weather")
	var storm: float = float(wth.sea_k) if wth != null else 0.0
	vmax *= 1.0 - 0.3 * storm
	var target := throttle * vmax * (0.45 if throttle < 0.0 else 1.0)
	var acc := 3.0 if motor_on else 1.4
	boat_speed = move_toward(boat_speed, target, dt * (acc if absf(target) > absf(boat_speed) else acc * 0.8))
	var turn_k := (BOAT_TURN if motor else RAFT_TURN) * clampf(0.35 + absf(boat_speed) / 4.0, 0.0, 1.0)
	var turn := -turn_in * turn_k * dt * (1.0 if boat_speed >= -0.1 else -1.0)
	var rot := float(d["rot"]) + turn
	yaw += turn                       # взгляд поворачивает вместе с лодкой
	var fwd := Vector3(-sin(rot), 0, -cos(rot))
	var base: Vector3 = d["base"]
	var np := base + fwd * boat_speed * dt
	np += Vector3(1.0, 0.0, 0.35).normalized() * storm * 0.5 * dt      # снос по ветру
	# мель и берег: проверяем нос (или корму на заднем ходу) и середину
	var half_len := 1.6 if kind == "raft" else 2.3
	var probe := np + fwd * half_len * (1.0 if boat_speed >= 0.0 else -1.0)
	var hp_bow: float = g.world.h(probe.x, probe.z)
	var hp_mid: float = g.world.h(np.x, np.z)
	if hp_bow > -0.45 or hp_mid > -0.55:
		if absf(boat_speed) > 4.5 and _boat_hit_t <= 0.0:
			_boat_hit_t = 1.0
			g.boat_damage(d, (absf(boat_speed) - 4.5) * 8.0, "Лодка с размаху налетела на берег")
			g.sfx.play("hit_wood", 0.8, 0.05)
		boat_speed = -boat_speed * 0.15
		np = base
	_boat_hit_t -= dt
	var dc := Vector2(np.x, np.z).length()
	if dc > BOAT_LIM:
		np.x *= BOAT_LIM / dc
		np.z *= BOAT_LIM / dc
		boat_speed *= 0.5
		if randf() < dt * 0.5:
			g.hud.message("Дальше открытый океан: течение разворачивает лодку", "warn")
	# покачивание на волнах (в шторм — сильнее)
	boat_t += dt
	var amp := 0.035 + storm * 0.3
	np.y = 0.02 + sin(boat_t * (1.6 + storm)) * amp
	var tilt := Vector2(sin(boat_t * 1.3) * (0.02 + storm * 0.12) + boat_speed * 0.006, sin(boat_t * 1.1 + 1.0) * (0.03 + storm * 0.16))
	Deploy.move_boat(d, np, rot, tilt)
	# шторм вдали от берега бьёт лодку (плот — сильнее)
	if storm > 0.4 and hp_mid < -6.0:
		g.boat_damage(d, dt * storm * (1.6 if kind == "raft" else 0.5), "Волны разбили %s" % ("плот" if kind == "raft" else "лодку"))
		if not riding():
			return float(g.world.h(position.x, position.z))
	_place_on_boat()
	position.y = np.y + seat_of(kind).y
	# винт крутится, пока работает мотор
	if motor:
		var pr = (d["node"] as Node3D).find_child("Prop", true, false)
		if pr != null:
			(pr as Node3D).rotate_z(dt * (40.0 * absf(throttle) if motor_on else 0.0))
	# звук мотора
	if motor_on:
		g.sfx.set_motor(0.35 + absf(throttle) * 0.45, 0.8 + absf(boat_speed) / BOAT_SPEED * 0.7)
	else:
		g.sfx.set_motor(0.0, 1.0)
	# по сети — 10 раз в секунду
	_boat_send_t -= dt
	if _boat_send_t <= 0.0:
		_boat_send_t = 0.1
		g.net.send_boat(d, false)
	last_shore = position if hp_mid > -0.6 else last_shore
	shore_d = 0.0
	return hp_mid

## Плашка лодки: топливо и прочность ("" — не в лодке)
func boat_status() -> String:
	if not riding():
		return ""
	var hp := float(boat.get("hp", 0.0))
	var mx := Deploy.ride_hp(String(boat["kind"]))
	if driving():
		return "%s %d%% · бензин %d с · %d км/ч" % [String(boat["name"]), roundi(hp / mx * 100.0), ceili(float(boat.get("fuel", 0.0))), roundi(absf(boat_speed) * 3.6)]
	if String(boat["kind"]) == "motor_boat":
		return "Лодка %d%% · топливо %d с%s" % [roundi(hp / mx * 100.0), ceili(float(boat.get("fuel", 0.0))), " · мотор" if motor_on else ""]
	return "Плот %d%%" % roundi(hp / mx * 100.0)

# ---------------- машины (0.28) ----------------
## Заправка машины: канистра бензина из инвентаря водителя, иначе из кузова
func _refuel_veh(d: Dictionary) -> bool:
	var per := float(Vehicles.VEH[String(d["kind"])]["fuel"])
	if count(Vehicles.FUEL_ID) > 0 and take(Vehicles.FUEL_ID, 1):
		d["fuel"] = float(d.get("fuel", 0.0)) + per
		game.hud.message("Бак заправлен: бензин (−1 из инвентаря)", "info")
		game.hud.inventory_changed()
		return true
	if d.has("items") and Inv.remove(d["items"], Vehicles.FUEL_ID, 1) == 1:
		d["fuel"] = float(d.get("fuel", 0.0)) + per
		game.hud.message("Бак заправлен: бензин (−1 из %s)" % ("кузова" if String(d["kind"]) == "car" else "сумки"), "info")
		game.hud.container_changed(d)
		return true
	return false

## Езда: W/S — газ и задний ход, A/D — руль, пробел — тормоз. Машина катится по рельефу, на крутых склонах
## буксует и скатывается, с гребней подлетает, об деревья, скалы и стены бьётся. Возвращает высоту земли
func _drive(dt: float, walk: bool, fx: float, fz: float) -> float:
	var g = game
	var d := boat
	var kind := String(d["kind"])
	var v: Dictionary = Vehicles.VEH[kind]
	crouching = false
	_set_low(false)
	var ctl := walk and not downed
	var throttle := fz if ctl else 0.0
	var steer_in := fx if ctl else 0.0
	var braking := ctl and Input.is_action_pressed("jump")
	var vmax := float(v["vmax"])
	var base: Vector3 = d["base"]
	var rot := float(d["rot"])
	motor_on = false
	if absf(throttle) > 0.05 and not braking:
		if float(d.get("fuel", 0.0)) <= 0.0:
			if not _refuel_veh(d) and _fuel_msg_t <= 0.0:
				_fuel_msg_t = 6.0
				g.hud.message("%s: бак пуст. Нужен бензин — в инвентаре или в %s. Бензин перегоняют из нефти в перегонном кубе" % [String(d["name"]), "кузове" if kind == "car" else "сумке"], "warn")
		if float(d.get("fuel", 0.0)) > 0.0:
			motor_on = true
			d["fuel"] = maxf(0.0, float(d["fuel"]) - dt * (0.3 + 0.7 * absf(throttle)))
	_fuel_msg_t -= dt
	_crash_t -= dt
	_deep_msg_t -= dt
	var pitch_now := float(d.get("pitch", 0.0))
	var air := float(base.y) > float(Vehicles.ground(g, kind, base, rot)["y"]) + 0.12
	var hc: float = g.world.h(base.x, base.z)
	var target := 0.0
	if motor_on:
		target = throttle * (vmax if throttle > 0.0 else float(v["rev"]))
		if hc < -0.15:
			target *= 0.4          # вброд — медленно
		elif g.world.terrain.biome(base.x, base.z) == Terrain.B_BEACH or g.world.terrain.biome(base.x, base.z) == Terrain.B_DESERT:
			target *= 0.9          # по песку чуть тяжелее
	if not air:
		var brk := float(v["brake"])
		if braking:
			boat_speed = move_toward(boat_speed, 0.0, brk * dt)
		elif motor_on and (signf(target) == signf(boat_speed) or absf(boat_speed) < 0.4):
			boat_speed = move_toward(boat_speed, target, float(v["acc"]) * dt * (1.0 if absf(target) > absf(boat_speed) else 0.5))
		elif motor_on:
			boat_speed = move_toward(boat_speed, 0.0, brk * 0.8 * dt)     # газ в обратную сторону — сперва тормозим
		else:
			boat_speed = move_toward(boat_speed, 0.0, 2.0 * dt)           # накатом
		# склон: в гору тянет назад, под гору — разгоняет. Стоя без газа на пологом склоне машина не катится
		var pull := 9.8 * sin(pitch_now) * 0.8
		if motor_on or absf(boat_speed) > 1.2 or absf(pitch_now) > acos(float(v["climb"])):
			boat_speed -= pull * dt
		boat_speed = clampf(boat_speed, -vmax * 0.6, vmax * 1.15)
	# руль: на месте не поворачивает, на большой скорости — плавнее
	steer = move_toward(steer, steer_in, dt * 3.5)
	var spd_k := clampf(absf(boat_speed) / 3.0, 0.0, 1.0) * (1.0 - 0.4 * clampf(absf(boat_speed) / vmax, 0.0, 1.0))
	var turn := 0.0 if air else -steer * float(v["turn"]) * spd_k * dt * (1.0 if boat_speed >= 0.0 else -1.0)
	rot += turn
	yaw += turn
	var fwd := Vector3(-sin(rot), 0, -cos(rot))
	var np := base + fwd * boat_speed * dt
	var dirs := 1.0 if boat_speed >= 0.0 else -1.0
	# глубокая вода и отвесный склон впереди — как стена
	var probe := np + fwd * float(v["len"]) * 1.3 * dirs
	var wall := ""
	if float(g.world.h(probe.x, probe.z)) < -0.9:
		wall = "water"
	elif absf(boat_speed) > 0.3 and not air:
		var n: Vector3 = g.world.terrain.normal(probe.x, probe.z)
		var up_hill := float(g.world.h(probe.x, probe.z)) > float(g.world.h(np.x, np.z)) + 0.05
		if up_hill and n.y < float(v["climb"]) - 0.12:
			wall = "slope"
	if wall == "" and absf(boat_speed) > 0.05 and _veh_blocked(d, np, rot, base.y) and not _veh_blocked(d, base, rot, base.y):
		wall = "hit"
	if wall != "":
		var impact := absf(boat_speed)
		if wall == "water":
			if _deep_msg_t <= 0.0:
				_deep_msg_t = 4.0
				g.hud.message("Дальше глубоко — машина не плавает", "warn")
			impact = 0.0
		if impact > float(v["crash"]) and _crash_t <= 0.0:
			_crash_t = 0.6
			g.sfx.play("thud", 1.0, 0.05)
			g.sfx.play("hit", 0.7)
			land_dip = maxf(land_dip, 0.12)
			if kind == "motorbike" and impact > 10.0:
				damage((impact - 10.0) * 6.0, Vector3.ZERO)
			g.boat_damage(d, (impact - float(v["crash"])) * (7.0 if kind == "car" else 9.0), "Машина разбилась о препятствие")
			if not riding():
				return float(g.world.h(position.x, position.z))
		elif impact > 2.0 and _crash_t <= 0.0:
			_crash_t = 0.5
			g.sfx.play("hit", 0.45)
		boat_speed = -boat_speed * (0.2 if wall == "hit" else 0.0)
		np = base
	# высота: по колёсам; с гребня — полёт, приземление жёсткое — урон
	var gr := Vehicles.ground(g, kind, np, rot)
	var gy := float(gr["y"])
	var y := float(base.y)
	if y > gy + 0.08:
		veh_vy -= 9.8 * 1.5 * dt
		y += veh_vy * dt
		if y <= gy:
			if veh_vy < -7.5:
				g.sfx.play("thud", 0.8, 0.05)
				land_dip = maxf(land_dip, 0.15)
				g.boat_damage(d, (-veh_vy - 7.5) * 10.0, "%s разбит при прыжке" % String(d["name"]))
				if kind == "motorbike" and veh_vy < -10.0:
					damage((-veh_vy - 10.0) * 5.0, Vector3.ZERO)
				if not riding():
					return gy
			y = gy
			veh_vy = 0.0
	else:
		veh_vy = clampf((gy - y) / maxf(dt, 0.001), -20.0, 9.0)
		y = gy
	var air_now := y > gy + 0.08
	var pitch_t := float(gr["pitch"]) if not air_now else pitch_now - 0.25 * dt
	pitch_now = lerpf(pitch_now, pitch_t, minf(1.0, dt * 9.0))
	var roll := float(gr["roll"])
	if kind == "motorbike":
		roll += -steer * spd_k * 0.38      # мотоцикл наклоняется в поворот
	d["pitch"] = pitch_now
	var npos := Vector3(np.x, y, np.z)
	Vehicles.move(d, npos, rot, pitch_now, roll)
	Vehicles.spin_wheels(d, boat_speed * dt, -steer * 0.45)
	if absf(boat_speed) > 5.0:
		_veh_run_over(d, fwd * dirs)
	var seat_v: Vector3 = v["seat"]
	position = npos + Basis.from_euler(Vector3(pitch_now, rot, roll)) * seat_v
	velocity = Vector3.ZERO
	# мотор: тихий холостой ход, пока в баке есть бензин; под газом громче и выше
	var fuel_left := float(d.get("fuel", 0.0)) > 0.0 or count(Vehicles.FUEL_ID) > 0
	if fuel_left:
		var pk := 0.75 if kind == "car" else 1.05
		g.sfx.set_motor(0.16 + (0.42 if motor_on else 0.0) * maxf(absf(throttle), 0.3), pk + absf(boat_speed) / vmax * 0.85)
	else:
		g.sfx.set_motor(0.0, 1.0)
	_horn_t -= dt
	_boat_send_t -= dt
	if _boat_send_t <= 0.0:
		_boat_send_t = 0.1
		g.net.send_boat(d, false)
	if hc > -0.6:
		last_shore = position
	shore_d = 0.0
	return gy

## Мешает ли что-то (дерево, скала, стена, другая постройка) машине в точке p. Низкие кочки и сам рельеф не считаются
func _veh_blocked(d: Dictionary, p: Vector3, rot: float, base_y: float) -> bool:
	if Caves.in_hole(game.world, p.x, p.z):
		return true      # 0.34: спуск в пещеру — машине туда не съехать
	var kind := String(d["kind"])
	var sz: Vector3 = Deploy.SIZES[kind]
	var sh := BoxShape3D.new()
	sh.size = Vector3(sz.x - 0.12, maxf(0.35, sz.y - 0.7), sz.z - 0.12)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(Vector3.UP, rot), Vector3(p.x, base_y + 0.6 + sh.size.y * 0.5, p.z))
	q.collision_mask = 1
	var excl: Array[RID] = [get_rid()]
	var nd = d.get("node")
	if nd is CollisionObject3D:
		excl.append((nd as CollisionObject3D).get_rid())
	q.exclude = excl
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var c = hit.get("collider")
		if c is Node and (c as Node).has_meta("terrain"):
			continue
		return true
	return false

## Свободно ли место для игрока (капсула) с ногами в точке p
func _capsule_free(p: Vector3, skip: Dictionary) -> bool:
	var sh := CapsuleShape3D.new()
	sh.radius = 0.36
	sh.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
	q.collision_mask = 1
	var excl: Array[RID] = [get_rid()]
	var nd = skip.get("node")
	if nd is CollisionObject3D:
		excl.append((nd as CollisionObject3D).get_rid())
	q.exclude = excl
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 4):
		var c = hit.get("collider")
		if c is Node and (c as Node).has_meta("terrain"):
			continue
		if nd != null and is_same(c, nd):
			continue
		return false
	return true

## Куда выйти из машины: слева, справа, сзади, спереди — где свободно; иначе — на крышу
func _vehicle_exit(d: Dictionary) -> Vector3:
	var base: Vector3 = d["base"]
	var b := Basis(Vector3.UP, float(d["rot"]))
	var sz: Vector3 = Deploy.SIZES[String(d["kind"])]
	var side := sz.x * 0.5 + 0.6
	var cands := [Vector3(-side, 0, 0), Vector3(side, 0, 0), Vector3(-side, 0, sz.z * 0.35), Vector3(side, 0, -sz.z * 0.35),
		Vector3(0, 0, sz.z * 0.5 + 0.7), Vector3(0, 0, -sz.z * 0.5 - 0.7)]
	for c in cands:
		var q: Vector3 = base + b * (c as Vector3)
		var hh: float = game.world.h(q.x, q.z)
		if hh < -0.9 or absf(hh - base.y) > 1.6:
			continue
		var feet := Vector3(q.x, hh + 0.05, q.z)
		if _capsule_free(feet, d):
			return feet
	return base + Vector3(0, sz.y + 0.1, 0)

## Наезд: зверь, зомби, бандит или чужой игрок перед капотом получает удар по скорости (раз в секунду на каждого)
func _veh_run_over(d: Dictionary, fwd: Vector3) -> void:
	var g = game
	var kind := String(d["kind"])
	var v: Dictionary = Vehicles.VEH[kind]
	var base: Vector3 = d["base"]
	var c := base + fwd * float(v["len"]) * 1.1
	var reach := 1.5 if kind == "car" else 0.9
	var now := float(g.elapsed)
	for a in g.actors + g.net.puppet_list():
		if not is_instance_valid(a) or not a.alive or a.faction == "trader" or a.faction == "villager" or a.faction == "guard":
			continue
		var ap: Vector3 = a.position
		if absf(ap.y - base.y) > 2.0 or Vector2(ap.x - c.x, ap.z - c.z).length() > reach:
			continue
		var id: int = a.get_instance_id()
		if now - float(_run_cool.get(id, -10.0)) < 1.0:
			continue
		_run_cool[id] = now
		g.damage_actor(a, absf(boat_speed) * (5.0 if kind == "car" else 3.0), self, fwd)
		g.sfx.play("hit", 0.9)
		g.fx.impact(ap + Vector3(0, 1.0, 0), Color(0.6, 0.1, 0.08), 8)
		boat_speed *= 0.75 if kind == "car" else 0.55
	if _run_cool.size() > 64:
		_run_cool.clear()

## Сигнал (R за рулём): слышат все рядом
func horn() -> void:
	if not driving() or _horn_t > 0.0:
		return
	_horn_t = 0.7
	game.sfx.play("horn_bike" if String(boat["kind"]) == "motorbike" else "horn", 0.9, 0.02)
	game.net.send_horn(position, String(boat["kind"]))

## Где поставить машину: на земле перед игроком, не в воде, не на крутом склоне; нос — куда смотрит игрок
func _vehicle_spot(kind: String, rot: float) -> Dictionary:
	var o := eye_pos()
	var fwd := forward()
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	var sz: Vector3 = Deploy.SIZES[kind]
	var dist := sz.x * 0.5 + 2.2
	var c := position + flat * dist
	var r: Dictionary = game._ray(o, o + fwd * 7.0, 1)
	if not r.is_empty():
		var hp3: Vector3 = r["position"]
		var fd := Vector2(hp3.x - position.x, hp3.z - position.z).length()
		if fd > dist and fd < 7.0:
			c = Vector3(hp3.x, 0, hp3.z)
	var gr := Vehicles.ground(game, kind, c, rot)
	var pos := Vector3(c.x, float(gr["y"]), c.z)
	if not Building.cell_at(game, pos, 0.75).is_empty():
		return {"pos": pos, "rot": rot, "ok": false, "why": "Машину ставят на землю, а не на пол дома"}
	for cc in Deploy.corners(pos, kind, rot) + [Vector2(pos.x, pos.z)]:
		if float(game.world.h((cc as Vector2).x, (cc as Vector2).y)) < -0.4:
			return {"pos": pos, "rot": rot, "ok": false, "why": "В воде нельзя — нужна суша"}
	if absf(float(gr["pitch"])) > 0.35 or absf(float(gr["roll"])) > 0.3:
		return {"pos": pos, "rot": rot, "ok": false, "why": "Слишком круто — найдите место поровнее"}
	if _veh_blocked({"kind": kind}, pos, rot, pos.y - 0.4):
		return {"pos": pos, "rot": rot, "ok": false, "why": "Мешает дерево, камень или стена"}
	var why: String = game.deploy_block_reason(pos, kind, false, rot)
	return {"pos": pos, "rot": rot, "ok": why == "", "why": why}

## Где спустить лодку на воду: точка на воде перед игроком, достаточно глубоко под всем корпусом
func _boat_spot(kind: String, rot: float) -> Dictionary:
	var o := eye_pos()
	var fwd := forward()
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	var pos := o + flat * 4.0
	if fwd.y < -0.05:
		var t := -o.y / fwd.y
		if t > 1.5 and t < 9.0:
			pos = o + fwd * t
	pos.y = 0.0
	var r: Dictionary = game._ray(o, pos + Vector3(0, 0.2, 0), 1)
	if not r.is_empty() and float((r["position"] as Vector3).y) > 0.0:
		return {"pos": pos, "rot": rot, "ok": false, "why": "Спускайте на воду, а не на берег"}
	var half := Deploy.half_size(kind)
	for c in Deploy.corners(pos, kind, rot) + [Vector2(pos.x, pos.z)]:
		if float(game.world.h((c as Vector2).x, (c as Vector2).y)) > -0.7:
			return {"pos": pos, "rot": rot, "ok": false, "why": "Слишком мелко — нужна вода поглубже"}
	if Vector2(pos.x, pos.z).distance_to(Vector2(position.x, position.z)) > 9.0 + half.y:
		return {"pos": pos, "rot": rot, "ok": false, "why": "Слишком далеко"}
	var why: String = game.deploy_block_reason(pos, kind, false, rot)
	return {"pos": pos, "rot": rot, "ok": why == "", "why": why}

## Где оставить вещи погибшего: утонувших выбрасывает на берег
func drop_pos() -> Vector3:
	if sea_death and last_shore != Vector3.ZERO:
		return last_shore
	return position

func reload() -> void:
	var def: Dictionary = Items.WEAPONS[weapon]
	if def["melee"] or reloading > 0.0:
		return
	if active_mag() >= Items.mag_of(held()):
		return
	if count(def["ammo"]) <= 0:
		game.hud.message("Нет патронов", "warn")
		game.sfx.play("dry")
		return
	reloading = float(def["reload"])
	if weapon == "bow" and count("quiver") > 0:
		reloading *= 0.5      # колчан: стрела под рукой — накладываем вдвое быстрее
	reload_total = reloading
	game.sfx.reload_sound(weapon)

## Греет ли что-нибудь: факел в руке или костёр/печь рядом
func warm() -> bool:
	if weapon == "torch":
		return true
	for f in game.world.fires:
		if (f as Vector3).distance_to(position) < WARM_R:
			return true
	return false

func press_fire() -> void:
	fire_latch = true

# ---------------- обновление ----------------
## active — управление боем/взглядом (мышь захвачена, окон нет); move_ok — можно ходить (в т.ч. с открытым инвентарём)
func tick(dt: float, active: bool, move_ok: bool = false) -> void:
	var walk := active or move_ok
	if not alive:
		return
	var g = game
	_tick_wet(dt)
	var ck := _climate()
	food = maxf(0.0, food - dt * 100.0 / 1300.0 * ck.x)
	water = maxf(0.0, water - dt * 100.0 / 950.0 * ck.y)
	if god:
		food = 100.0
		water = 100.0
		hp = maxf(hp, 100.0)
		poison = 0
		nausea_t = 0.0
	if not downed:
		if _tick_poison(dt) or _tick_temp(dt):
			return
	_tick_lamp(dt)
	if downs_t > 0.0:
		downs_t -= dt
		if downs_t <= 0.0:
			downs = 0
	if downed:
		if _bleed(dt):
			return
	elif food <= 0.0 or water <= 0.0:
		hp -= dt * 0.8
		if hp <= 0.0:
			_die()
			return
	elif food > 50.0 and water > 50.0 and hp < 100.0 and poison == 0 and nausea_t <= 0.0 and temp >= TEMP_FREEZE and temp <= TEMP_HEAT:
		hp = minf(100.0, hp + dt * (0.7 if seated() else 0.35))
	hurt_t = maxf(0.0, hurt_t - dt)
	if _air_tick(dt):
		return

	# --- движение ---
	var fx := 0.0
	var fz := 0.0
	if walk:
		fz = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		fx = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	crouching = ((walk and (Input.is_action_pressed("crouch") or force_crouch) and not swimming) or downed) and not seated()
	# 0.35: пригнувшись — тело ниже; встать под низким сводом нельзя, пока над головой камень
	if _low and not crouching and not seated() and not swimming and _head_blocked():
		crouching = true
	_set_low(crouching and not seated())
	var moving := absf(fx) > 0.01 or absf(fz) > 0.01
	if seated():
		moving = false      # сидя не идём (встать — новое нажатие шага, см. _sit_tick)
	# прицеливание: ПКМ с огнестрелом (не во время перезарядки, плавания и на лестнице)
	ads = (force_ads or (active and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))) and not bool(Items.WEAPONS[weapon]["melee"]) \
		and reloading <= 0.0 and not swimming and not climbing and not driving()
	ads_k = move_toward(ads_k, 1.0 if ads else 0.0, dt / 0.18)
	var sprint := walk and Input.is_action_pressed("sprint") and moving and fz > 0.0 and stamina > 1.0 and not crouching and not ads
	var speed := 2.6 if swimming else (2.2 if crouching else (7.2 if sprint else 4.4))
	# 0.31: в ластах в воде быстрее, на суше — медленнее
	var flippers := has_worn("flippers")
	if flippers:
		speed *= 1.5 if swimming else 0.8
	if downed:
		speed = 1.6 if swimming else 0.9     # ползком
	if ads:
		speed *= 0.6
	if sprint:
		stamina = maxf(0.0, stamina - dt * 16.0)
	else:
		stamina = minf(100.0, stamina + dt * (4.0 if swimming else 14.0))
	if swimming:
		stamina = maxf(0.0, stamina - dt * (1.0 if flippers else 3.0))
	if food < 10.0 or water < 10.0:
		speed *= 0.8
	if slow_t > 0.0:
		slow_t -= dt
		speed *= Building.SPIKE_SLOW
	if stumble_t > 0.0:
		stumble_t -= dt
		speed *= 0.45
	var wish := Vector3.ZERO
	if moving:
		var l := Vector2(fx, fz).normalized()
		var sn := sin(yaw)
		var cs := cos(yaw)
		# назад и боком человек идёт медленнее, чем вперёд
		var dir_k := 1.0
		if fz < -0.1:
			dir_k = BACK_K
		elif absf(fz) <= 0.1:
			dir_k = SIDE_K
		wish = Vector3(l.x * cs - l.y * sn, 0, -l.x * sn - l.y * cs) * speed * dir_k
	rotation.y = yaw

	var ground := 0.0
	var grounded := false
	var sat := false
	if seated():
		_sit_tick(dt, walk)
		sat = seated()
	if riding():
		# в лодке или на плоту (0.20): движение ведёт лодка, ногами не ходим
		swimming = false
		ground = _ride(dt, walk, fx, fz)
	elif sat:
		# сидим (0.25): ногами не ходим, тело на сиденье, вертим только головой
		swimming = false
		ground = position.y
		moving = false
	elif fly:
		ground = _fly_tick(dt, walk, fx, fz)
	else:
		ground = g.world.h(position.x, position.z)
		swimming = ground < WATER_Y - 0.1 and position.y < WATER_Y + 0.6
		if swimming and ground < WATER_Y - 2.2 and active:
			g.hud.hint_first("dive", "Ныряние: Ctrl — вниз, Пробел — вверх. Под водой следите за воздухом", "info")
		if _sea_check(dt, ground):
			return
		var on_ladder := not swimming and not downed and _climb(dt, fz, wish, walk)
		# опора под ногами (по итогу прошлого шага физики)
		var floor_now := is_on_floor()
		if step_hold > 0.0:
			step_hold -= dt
		if floor_now or swimming or on_ladder or step_hold > 0.0:
			air_t = 0.0
		else:
			air_t += dt
		grounded = air_t < COYOTE
		# склон: в гору тем медленнее, чем круче; под гору — чуть быстрее
		if floor_now and not swimming and not on_ladder and wish.length() > 0.1:
			wish *= Actor.slope_k(get_floor_normal(), wish, 0.5)
		speed_now = wish.length() if moving else 0.0
		var vy := velocity.y
		sliding = false
		if on_ladder:
			pass
		elif swimming:
			# 0.31: ныряние — Ctrl/C вниз, Пробел вверх; под водой плывём туда, куда смотрим, без кнопок медленно всплываем
			var dv := DIVE_SPEED * (1.5 if flippers else 1.0)
			var go_down := walk and Input.is_action_pressed("crouch") and not downed
			var go_up := walk and Input.is_action_pressed("jump")
			if position.y > WATER_Y - 0.25 and not go_down:
				vy = (WATER_Y - position.y) * 4.0
			else:
				var vt := 0.45
				if go_down:
					vt = -dv
				elif go_up:
					vt = dv
				elif moving and fz > 0.1 and not downed:
					vt = clampf(sin(pitch) * speed * fz, -dv, dv) + 0.15
				vy = move_toward(velocity.y, vt, dt * 6.0)
			if stamina <= 0.0:
				hp -= dt * 4.0
				if hp <= 0.0:
					_die()
					return
		else:
			if floor_now:
				vy = minf(vy, 0.0)
			elif step_hold > 0.0:
				vy = 0.0
			else:
				vy -= GRAV * dt
				# слишком крутой склон (для физики это «стена», но не отвесная): съезжаем вдоль него с трением, а не падаем камнем
				# (не в первые мгновения без опоры: это может быть просто край ступеньки, через который перекатываемся)
				if not grounded and is_on_wall() and get_wall_normal().y > 0.08:
					sliding = true
					var wn := get_wall_normal()
					var down := (Vector3.DOWN - wn * wn.dot(Vector3.DOWN)).normalized()
					var s_now := clampf(velocity.dot(down) + GRAV * -down.y * dt, 0.0, SLIDE_MAX)
					slide_vel = down * s_now - wn * 0.3
			# прыжок: с земли или сразу после того, как сошли с края (койот-время); со склона, по которому съезжаем, — нельзя
			if grounded and not sliding and walk and Input.is_action_just_pressed("jump") and stamina > 5.0 and not downed:
				vy = 6.2
				stamina -= 5.0
				air_t = COYOTE
		var pre_vy := velocity.y
		var y0 := position.y
		var hv_pre := Vector2.ZERO
		if on_ladder:
			pre_vy = 0.0
		else:
			# инерция: разгон и торможение не мгновенные, в воздухе почти не управляем
			var cur := Vector3(velocity.x, 0, velocity.z)
			var acc := AIR_ACCEL
			if swimming:
				acc = 6.0
			elif downed:
				acc = 12.0
			elif grounded and not sliding:
				acc = ACCEL if wish.length() >= cur.length() - 0.05 else DECEL
			var hv := cur.move_toward(wish, acc * dt)
			velocity = Vector3(hv.x, vy, hv.z)
			if sliding:
				velocity = slide_vel
			pre_vy = velocity.y
			hv_pre = Vector2(velocity.x, velocity.z)
			move_and_slide()
		# ступенька: отвесный край не выше STEP_H, наверху ровно — встаём точно на неё (и не теряем скорость об её край)
		if moving and grounded and not swimming and not on_ladder and not downed and is_on_wall():
			if _try_step(wish, dt):
				velocity.x = hv_pre.x
				velocity.z = hv_pre.y
		# вниз по ступенькам: сошли с края — сразу встаём на следующую ступеньку (не летим), камера опускается плавно
		# (каждый шаг, пока опора потеряна лишь на миг: капсула катится через край, а не перелетает ступеньки)
		if grounded and step_hold <= 0.0 and not is_on_floor() and not on_ladder and not swimming and not sliding and not downed and pre_vy <= 0.0:
			var cd := KinematicCollision3D.new()
			if test_move(global_transform, Vector3(0, -STEP_H - 0.05, 0), cd) and cd.get_normal().y > 0.5:
				var tr := cd.get_travel()
				global_position += tr
				velocity.y = minf(velocity.y, 0.0)
				cam_off -= tr.y
		var dy := position.y - y0
		if not on_ladder and not swimming and floor_now and is_on_floor():
			var hmove := Vector2(velocity.x, velocity.z).length() * dt
			if dy < -(0.04 + hmove * 1.1):
				cam_off -= dy
		# приземление: качнуть руки и камеру — только после настоящего полёта, а не на каждой кочке или ступеньке
		if is_on_floor() and air_t > COYOTE and fall_vy < -4.0:
			vm.landed(-fall_vy)
			land_dip = maxf(land_dip, clampf((-fall_vy - 3.0) * 0.025, 0.0, 0.22))
			landings += 1
		# урон от падения
		if is_on_floor() and not was_on_floor and fall_vy < -13.0:
			damage((-fall_vy - 13.0) * 6.0, Vector3.ZERO)
			stumble_t = 0.8
		was_on_floor = is_on_floor() or swimming or on_ladder
		fall_vy = pre_vy
		# граница мира
		var dc := Vector2(position.x, position.z).length()
		var lim := BOAT_LIM     # 0.20: дальше островков — открытый океан
		if dc > lim:
			position.x *= lim / dc
			position.z *= lim / dc
			if randf() < dt:
				g.hud.message("Слишком далеко в открытом море — течение не пускает", "warn")
		if position.y < -30.0:
			position.y = ground + 2.0
			velocity = Vector3.ZERO

	# шаги: покачивание и звук по фазе шага (шаг — в нижней точке покачивания); частота растёт со скоростью
	var walking := moving and ((grounded and not sliding) or swimming)
	bob_k = move_toward(bob_k, 1.0 if walking else 0.0, dt * 5.0)
	if walking:
		var hz := 1.6 + speed_now * 0.25
		var prev_bob := bob
		bob += dt * PI * hz
		if floorf(bob / PI) != floorf(prev_bob / PI):
			g.sfx.play(_step_sound(ground), 0.6 * (0.55 if crouching else 1.0))

	# камера: высота глаз + плавное догоняние (ступеньки) + проседание при приземлении + покачивание
	eye_h = lerpf(eye_h, EYE_DOWN if downed else (EYE_SIT if seated() or driving() else (EYE_CROUCH if crouching else EYE)), minf(1.0, dt * (4.0 if downed else 10.0)))
	cam_off = clampf(cam_off, -0.45, 0.45)
	cam_off = move_toward(cam_off, 0.0, dt * (0.4 + absf(cam_off) * 12.0))
	land_dip = move_toward(land_dip, 0.0, dt * (0.25 + land_dip * 4.0))
	var bob_a := bob_k * (1.0 - 0.8 * ads_k) * (0.6 if crouching else (1.35 if speed_now > 5.0 else 1.0))
	camera.position.y = eye_h + cam_off - land_dip - absf(sin(bob)) * 0.045 * bob_a
	camera.position.x = cos(bob) * 0.012 * bob_a
	var roll := (0.18 + sin(bob * 0.7) * 0.04) if downed else cos(bob) * 0.006 * bob_a
	if nausea_t > 0.0 and not downed:
		# тошнота: мир плывёт — камера медленно качается, при рвоте сильнее
		var tm := Time.get_ticks_msec() / 1000.0
		roll += sin(tm * 0.9) * 0.045 + sin(tm * 2.3) * 0.015 + sin(tm * 6.0) * 0.06 * vomit_fx
	camera.rotation = Vector3(pitch + recoil * 0.05 + vomit_fx * 0.25, 0, roll)
	_gesture_tick(dt, moving, active and (fire_latch or Input.is_action_pressed("fire")))

	# --- оружие ---
	cool -= dt
	if weapon == "torch" and walk:
		wear_held(dt)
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
	if driving():
		fire_latch = false      # руки на руле
	var trigger: bool = active and not driving() and (fire_latch or (Input.is_action_pressed("fire") and (def["melee"] or weapon == "pistol")))
	if downed and def["melee"]:
		trigger = false     # лёжа можно только стрелять
		fire_latch = false
	use_cool = maxf(0.0, use_cool - dt)
	var h = held()
	var hit_: Dictionary = Items.ITEMS.get(held_id, {}) if h != null else {}
	_update_ghost(active and hit_.has("deploy") and not riding(), String(hit_.get("deploy", "")))
	Building.update_ghost(self, active and hit_.has("build"))
	if reloading > 0.0:
		reloading -= dt
		if reloading <= 0.0 and h != null:
			var need: int = Items.mag_of(h) - int(h.get("mag", 0))
			var n := mini(need, count(def["ammo"]))
			take(def["ammo"], n)
			h["mag"] = int(h.get("mag", 0)) + n
			g.sfx.play("click")
			g.hud.update_hotbar()
	elif weapon == "fists" and hit_.has("rod") and active and fire_latch:
		fire_latch = false
		if cool <= 0.0:
			cool = 0.3
			fishing.click()
	elif weapon == "fists" and hit_.has("rod"):
		pass
	elif trigger and weapon == "fists" and (hit_.has("bucket") or hit_.has("seed") or hit_.has("fert")):
		fire_latch = false
		if use_cool <= 0.0:
			use_cool = 0.6
			if hit_.has("bucket"):
				Farm.use_bucket(g, held_id)
			else:
				Farm.use_held(g, held_id)
	elif trigger and weapon == "fists" and hit_.has("use"):
		fire_latch = false
		if use_cool <= 0.0:
			use_cool = 0.8
			vm.play("use", 0.8)
			use_slot(belt, sel)
	elif trigger and weapon == "fists" and hit_.has("deploy"):
		fire_latch = false
		if cool <= 0.0:
			cool = 0.4
			if ghost_ok and ghost != null:
				if g.place_deploy(String(hit_["deploy"]), ghost.global_position, ghost_rot):
					s_take_held()
			else:
				g.hud.message("Здесь нельзя поставить: %s" % (ghost_why.to_lower() if ghost_why != "" else "нужно ровное свободное место"), "warn")
	elif trigger and weapon == "fists" and hit_.has("build"):
		fire_latch = false
		if cool <= 0.0:
			cool = 0.3
			if held_id == "lock":
				Building.try_lock(self)
			else:
				Building.try_place(self)
	elif trigger and cool <= 0.0:
		fire_latch = false
		if def["melee"]:
			cool = def["rate"]
			var dur := ViewModel.swing_time(float(def["rate"]))
			if weapon == "fists":
				dur = 0.36
				vm.play("punch", dur)
			elif weapon == "rock":
				vm.play("smash", dur)
			else:
				vm.play("swing", dur)
			g.sfx.play("swing")
			g.net.send_swing()
			melee_t = dur * ViewModel.HIT_AT
		elif h != null and int(h.get("mag", 0)) > 0:
			cool = def["rate"]
			h["mag"] = int(h["mag"]) - 1
			recoil = 1.0
			vm.fire()
			g.player_shoot(def, weapon)
			g.hud.update_hotbar()
			if int(h["mag"]) == 0 and count(def["ammo"]) > 0:
				auto_reload_t = 0.3
			wear_held(1.0)
		else:
			reload()
	if not active:
		fire_latch = false

	# анимация вьюмодели
	var rl := -1.0
	if reloading > 0.0 and not def["melee"]:
		rl = 1.0 - reloading / maxf(0.05, reload_total)
	vm.ads_k = ads_k
	vm.animate(dt, moving and (grounded or swimming), sprint, crouching, bob, rl)
	fishing.tick(dt)
	_update_aim_view()
	var lit := light_on()
	flashlight.visible = lit
	flashlight.light_energy = 4.0 if lit else 0.0
	_update_laser(active and not sprint)

## Фонарь светит, только если он есть: фонарик в руках или фонарь под стволом
func can_flash() -> bool:
	return weapon == "flashlight" or Items.has_att(held(), "att_flashlight")

func light_on() -> bool:
	return flash_on and alive and can_flash()

## Масляная лампа в руках горит (F), пока есть масло
func lamp_lit() -> bool:
	return weapon == "oil_lamp" and flash_on and alive and lamp_fuel > 0.0

## Полёт из консоли: куда смотрим — туда и летим, сквозь стены и землю; пробел — вверх, C — вниз, Shift — быстрее
func set_fly(on: bool) -> void:
	fly = on
	velocity = Vector3.ZERO
	fall_vy = 0.0
	was_on_floor = false
	collision_mask = 0 if on else _fly_mask
	if on:
		stop_gesture()
	else:
		# выключили полёт под землёй — выходим наверх
		var gh: float = game.world.h(position.x, position.z)
		if position.y < gh + 0.1 and Caves.cave_in(game.world, position + Vector3(0, 0.5, 0)).is_empty() and not Caves.in_hole(game.world, position.x, position.z):
			position.y = maxf(gh, WATER_Y) + 0.3

var _fly_mask := 1
func _fly_tick(dt: float, walk: bool, fx: float, fz: float) -> float:
	swimming = false
	crouching = false
	_set_low(false)
	var fwd := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var up := 0.0
	if walk:
		up = (1.0 if Input.is_action_pressed("jump") else 0.0) - (1.0 if Input.is_action_pressed("crouch") else 0.0)
	var dir := fwd * fz + right * fx + Vector3.UP * up
	if dir.length() > 1.0:
		dir = dir.normalized()
	var spd := 14.0 * (3.0 if walk and Input.is_action_pressed("sprint") else 1.0)
	position += dir * spd * dt
	var lim := BOAT_LIM
	var dc := Vector2(position.x, position.z).length()
	if dc > lim:
		position.x *= lim / dc
		position.z *= lim / dc
	position.y = clampf(position.y, -40.0, 400.0)
	velocity = Vector3.ZERO
	fall_vy = 0.0
	was_on_floor = false
	speed_now = 0.0
	return float(game.world.h(position.x, position.z))

## Лампа: расходует масло, пока горит; свет — узел Light модели в руках
func _tick_lamp(dt: float) -> void:
	# только лампа: огонь и свет других вещей (факел!) здесь не трогаем — раньше факел в руке гас
	if weapon != "oil_lamp":
		return
	if not flash_on:
		_lamp_light(false)
		return
	if lamp_fuel <= 0.0:
		if take("lamp_oil", 1):
			lamp_fuel = LAMP_BURN
			_lamp_warned = false
		else:
			if not _lamp_warned:
				_lamp_warned = true
				game.hud.message("В лампе кончилось масло — сделайте ламповое масло (жир + скипидар)", "warn")
			_lamp_light(false)
			return
	lamp_fuel -= dt
	_lamp_light(true)

func _lamp_light(on: bool) -> void:
	if vm == null or vm.item == null or not is_instance_valid(vm.item) or weapon != "oil_lamp":
		return
	var li := vm.item.get_node_or_null("Light") as OmniLight3D
	if li != null:
		li.visible = on
	var fl := vm.item.get_node_or_null("Flame") as Node3D
	if fl != null:
		fl.visible = on

## Разделать целую рыбу из ячейки: филе (и иногда жир). Нужен режущий инструмент
func butcher_fish(arr: Array, i: int) -> bool:
	var s = arr[i]
	if s == null or String(s["id"]) != "raw_fish":
		return false
	var k: float = game.cut_tool_k()
	if k <= 0.0:
		game.hud.message("Нечем разделать рыбу — нужен булыжник, топор, мачете или меч", "warn")
		return false
	s["n"] = int(s["n"]) - 1
	if int(s["n"]) <= 0:
		arr[i] = null
	var got := {"fish_meat": 2 if k < 1.0 else 3}
	if randf() < 0.4:
		got["fat"] = 1
	for id in got:
		give(String(id), int(got[id]), true)
	game.sfx.play("hit", 0.5)
	game.hud.message("Рыба разделана: %s" % ", ".join(got.keys().map(func(x): return "%s ×%d" % [Items.item_name(String(x)), int(got[x])])), "good")
	changed()
	return true

## Поле зрения при прицеливании: пистолет и двустволка — чуть ближе, с коллиматором — ещё ближе, винтовка — оптика
func ads_fov() -> float:
	if weapon == "rifle":
		return 24.0
	if Items.has_att(held(), "att_holo"):
		return 50.0
	return 60.0 if weapon != "bow" else 64.0

func _update_aim_view() -> void:
	var k := ads_k * ads_k * (3.0 - 2.0 * ads_k)
	camera.fov = lerpf(FOV, ads_fov(), k)
	# винтовка: в конце прицеливания руки убираются, на экране — оптический прицел (Hud)
	var sc := weapon == "rifle" and ads_k > 0.85 and alive
	if sc != scoped:
		scoped = sc
		vm.visible = not sc

## Лазерный целеуказатель: луч от модуля к точке, куда смотрит прицел, и красная точка на поверхности
func _update_laser(show: bool) -> void:
	var on := show and alive and not scoped and Items.has_att(held(), "att_laser") and reloading <= 0.0
	if not on:
		if laser_beam != null:
			laser_beam.visible = false
			laser_dot.visible = false
		return
	if laser_beam == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.1, 0.06, 0.45)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		laser_beam = MeshInstance3D.new()
		laser_beam.mesh = Models.box(Vector3(0.004, 0.004, 1.0))
		laser_beam.material_override = m
		laser_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		game.game3d.add_child(laser_beam)
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.albedo_color = Color(1.0, 0.12, 0.08)
		dm.no_depth_test = false
		laser_dot = MeshInstance3D.new()
		laser_dot.mesh = Models.sphere(0.025, 8, 5)
		laser_dot.material_override = dm
		laser_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		game.game3d.add_child(laser_dot)
	var o := eye_pos()
	var fwd := forward()
	var r: Dictionary = game._ray(o, o + fwd * 80.0, 1 | 2)
	var end: Vector3 = r["position"] if not r.is_empty() else o + fwd * 80.0
	var from: Vector3 = vm.node_global(vm.laser)
	var d := end - from
	var ln := d.length()
	laser_dot.visible = not r.is_empty()
	laser_dot.global_position = end - fwd * 0.02
	laser_beam.visible = ln > 0.05
	if ln > 0.05:
		var lb := Basis.looking_at(d / ln, Vector3.UP if absf(d.y / ln) < 0.98 else Vector3.RIGHT)
		lb.z = lb.z * ln
		laser_beam.global_transform = Transform3D(lb, from + d * 0.5)

## Поставить модуль из ячейки A[i] на оружие B[j]. Модуль с того же места возвращается в инвентарь.
## Возвращает текст ошибки ("" — получилось)
func attach(A: Array, i: int, B: Array, j: int) -> String:
	var a = A[i]
	var gs = B[j]
	if a == null or gs == null:
		return "Нечего ставить"
	var aid := String(a["id"])
	if not Items.can_attach(String(gs["id"]), aid):
		return "«%s» не подходит к оружию «%s»" % [Items.item_name(aid), Items.item_name(String(gs["id"]))]
	var slot := String(Items.ATTACH[aid]["slot"])
	var att: Dictionary = Items.att_of(gs).duplicate()
	var old := String(att.get(slot, ""))
	if old == aid:
		return "Этот модуль уже стоит"
	att[slot] = aid
	gs["att"] = att
	a["n"] = int(a["n"]) - 1
	if int(a["n"]) <= 0:
		A[i] = null
	if old != "":
		give(old, 1, true)
	changed()
	return ""

## Снять модуль с места slot с оружия B[j] обратно в инвентарь (лишние патроны увеличенного магазина — тоже)
func detach(B: Array, j: int, slot: String) -> void:
	var gs = B[j]
	if gs == null or not Items.att_of(gs).has(slot):
		return
	var att: Dictionary = Items.att_of(gs).duplicate()
	var aid := String(att[slot])
	att.erase(slot)
	if att.is_empty():
		gs.erase("att")
	else:
		gs["att"] = att
	if aid == "att_extmag" and gs.has("mag"):
		var extra := int(gs["mag"]) - Items.mag_of(gs)
		if extra > 0:
			gs["mag"] = int(gs["mag"]) - extra
			give(String(Items.WEAPONS[String(gs["id"])]["ammo"]), extra, true)
	give(aid, 1, true)
	changed()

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
	var place := deploy_spot(kind)
	ghost.global_position = place["pos"]
	ghost_rot = float(place["rot"])
	ghost.basis = Deploy.ground_basis(game, kind, place["pos"], ghost_rot)
	ghost_ok = bool(place["ok"])
	ghost_why = String(place["why"])
	var ok := ghost_ok
	var mat: StandardMaterial3D = Deploy.ghost_mat(ok)
	for mi in ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat

## Куда встанет предмет из рук: {pos, rot, ok, why}.
## На полу и фундаменте предмет встаёт на их верх (даже если сквозь пол на склоне торчит земля)
## и поворачивается по сетке дома с шагом 90°; ставить можно только на землю, пол или фундамент
func deploy_spot(kind: String) -> Dictionary:
	var o := eye_pos()
	var fwd := forward()
	var rot := yaw + PI + place_rot
	if Deploy.is_boat(kind):
		return _boat_spot(kind, yaw + place_rot)
	if Vehicles.is_vehicle(kind):
		return _vehicle_spot(kind, yaw + place_rot)
	var r: Dictionary = game._ray(o, o + fwd * 5.0, 1)
	if r.is_empty():
		return {"pos": o + fwd * 3.0, "rot": rot, "ok": false, "why": "Слишком далеко"}
	if Deploy.is_lamp(kind):
		return _wall_spot(kind, r, rot)
	var pos: Vector3 = r["position"]
	var n: Vector3 = r["normal"]
	var col = r["collider"]
	var support := true
	if col is Node and (col as Node).has_meta("build"):
		support = Building.is_cell(String(((col as Node).get_meta("build") as Dictionary)["piece"]))
	elif col is Node and (col as Node).has_meta("deploy"):
		support = false
	var cell: Dictionary = Building.cell_at(game, pos, 0.75)
	if not cell.is_empty():
		pos.y = float((cell["base"] as Vector3).y)
		n = Vector3.UP
		support = true
		var br := float(cell["rot"])
		rot = br + roundf((rot - br) / (PI / 2.0)) * (PI / 2.0)
	if not support:
		return {"pos": pos, "rot": rot, "ok": false, "why": "Ставьте на землю, пол или фундамент"}
	if n.y <= 0.75:
		return {"pos": pos, "rot": rot, "ok": false, "why": "Слишком круто"}
	if pos.y <= -0.6:
		return {"pos": pos, "rot": rot, "ok": false, "why": "В воде нельзя"}
	if not cell.is_empty():
		# на полу предмет не должен висеть над пустотой: каждый угол — на полу/фундаменте или на земле
		for c in Deploy.corners(pos, kind, rot):
			var q := Vector3(c.x, pos.y, c.y)
			if Building.cell_at(game, q, 0.12).is_empty() and float(game.world.h(c.x, c.y)) < pos.y - 0.3:
				return {"pos": pos, "rot": rot, "ok": false, "why": "Край висит в воздухе"}
	if kind == "pumpjack" and game.world.oil_near(pos, Vehicles.PUMP_R).is_empty():
		return {"pos": pos, "rot": rot, "ok": false, "why": "Ставьте рядом с нефтяным выходом — чёрной лужей в пустыне, на пляже или равнине"}
	var why: String = game.deploy_block_reason(pos, kind, false, rot)
	return {"pos": pos, "rot": rot, "ok": why == "", "why": why}

## Светильник вешается на отвесную поверхность: стену дома, скалу, стену монумента. Лицом — от стены
func _wall_spot(kind: String, r: Dictionary, rot: float) -> Dictionary:
	var pos: Vector3 = r["position"]
	var n: Vector3 = r["normal"]
	var col = r["collider"]
	if col is Node and (col as Node).has_meta("deploy"):
		return {"pos": pos, "rot": rot, "ok": false, "why": "Вешается на стену, а не на другую постройку"}
	if col is Node and (col as Node).has_meta("build") and String(((col as Node).get_meta("build") as Dictionary)["piece"]).contains("door"):
		return {"pos": pos, "rot": rot, "ok": false, "why": "На дверь вешать нельзя"}
	if absf(n.y) > 0.35:
		return {"pos": pos, "rot": rot, "ok": false, "why": "Вешается только на стену или отвесную скалу"}
	rot = atan2(n.x, n.z)
	if pos.y <= -0.6:
		return {"pos": pos, "rot": rot, "ok": false, "why": "В воде нельзя"}
	var why: String = game.deploy_block_reason(pos, kind, false, rot)
	return {"pos": pos, "rot": rot, "ok": why == "", "why": why}

func look(rel: Vector2, sens: float) -> void:
	# при прицеливании (меньше поле зрения) мышь медленнее — чтобы прицел не прыгал
	var s := 0.0022 * sens * (camera.fov / FOV if camera != null else 1.0)
	yaw -= rel.x * s
	pitch = clampf(pitch - rel.y * s, -1.5, 1.5)
	vm.add_look(rel * sens)
