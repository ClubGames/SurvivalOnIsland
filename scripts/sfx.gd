class_name Sfx
extends Node
## Звук. Сначала берём настоящие записи из res://sounds/<имя>.ogg или <имя>_1..8.ogg
## (собраны art/build_sounds.py из CC0 / CC BY 4.0 библиотек, см. sounds/CREDITS.md).
## Если файла нет — используется процедурный синтез (_build_all), так игра звучит всегда.

const RATE := 22050
const DIR := "res://sounds/"
## Все звуки, которые ищем в файлах (варианты <имя>_N подхватываются сами)
const NAMES := [
	"pistol", "pistol_far", "shotgun", "shotgun_far", "rifle", "rifle_far", "bow", "arrow_by",
	"reload", "reload_pistol", "reload_shotgun", "reload_rifle", "reload_bow", "bolt", "dry", "shell",
	"swing", "hit", "hurt", "death", "click", "coin", "pickup", "open", "door_open", "door_close", "craft", "bag",
	"eat", "groan", "rise", "burn", "fire_loop", "torch_on", "step", "step_wood", "step_stone", "step_dirt",
	"step_water", "splash", "surf", "forest_day", "forest_night", "mine", "chop", "timber", "thud", "place",
	"hit_wood", "hit_stone", "crack", "break_wood", "break_stone", "repair", "grunt", "growl", "howl", "bell",
	"reel", "tick", "rain_loop", "wind_loop", "thunder", "motor_loop", "clap", "whistle", "hey", "horn", "horn_bike",
]
const LOOPS := ["surf", "forest_day", "forest_night", "fire_loop", "rain_loop", "wind_loop", "motor_loop"]
var streams := {}
var from_file := {}
var pool: Array[AudioStreamPlayer] = []
var next := 0
var ambient: AudioStreamPlayer
var amb_target := 0.05
var forest_day: AudioStreamPlayer
var forest_night: AudioStreamPlayer
var fire: AudioStreamPlayer
# погода и лодка (0.20): шум дождя, ветер, мотор
var rain: AudioStreamPlayer
var wind: AudioStreamPlayer
var motor: AudioStreamPlayer
var rain_target := 0.0
var wind_target := 0.0
var motor_target := 0.0
var motor_pitch := 1.0
var daylight := 1.0
var fire_target := 0.0
var volume := 0.6

func _ready() -> void:
	_build_all()
	_load_files()
	for i in 24:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)
	ambient = _loop_player("surf")
	forest_day = _loop_player("forest_day")
	forest_night = _loop_player("forest_night")
	fire = _loop_player("fire_loop")
	rain = _loop_player("rain_loop")
	wind = _loop_player("wind_loop")
	motor = _loop_player("motor_loop")

func _loop_player(nm: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if streams.has(nm):
		var st = streams[nm]
		p.stream = st[0] if st is Array else st
	p.volume_db = -60.0
	add_child(p)
	return p

## Подгружаем записи. Имя → один поток или массив вариантов (случайный выбор при play)
func _load_files() -> void:
	for nm in NAMES:
		var list: Array = []
		var one: String = DIR + nm + ".ogg"
		if ResourceLoader.exists(one):
			list.append(load(one))
		for i in range(1, 9):
			var pth: String = DIR + "%s_%d.ogg" % [nm, i]
			if not ResourceLoader.exists(pth):
				break
			list.append(load(pth))
		list = list.filter(func(x): return x != null)
		if list.is_empty():
			continue
		if nm in LOOPS:
			for st in list:
				if st is AudioStreamOggVorbis:
					st.loop = true
		streams[nm] = list if list.size() > 1 else list[0]
		from_file[nm] = true

func file_count() -> int:
	return from_file.size()

func start_ambient() -> void:
	for p in [ambient, forest_day, forest_night, fire, rain, wind, motor]:
		if p != null and p.stream != null and not p.playing:
			p.play()

## 0.31: под водой звуки глухие — фильтр низких частот на общей шине; нырнули/вынырнули — всплеск
var _muffled := false
var _lp_idx := -1
func muffle(on: bool) -> void:
	if on == _muffled:
		return
	_muffled = on
	if _lp_idx < 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 650.0
		lp.resonance = 0.4
		AudioServer.add_bus_effect(0, lp)
		_lp_idx = AudioServer.get_bus_effect_count(0) - 1
	AudioServer.set_bus_effect_enabled(0, _lp_idx, on)
	play("splash", 0.6, 0.15)

func set_volume(v: float) -> void:
	volume = v
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, v)))

func play(name: String, gain: float = 1.0, pitch_var: float = 0.08) -> void:
	if not streams.has(name) or gain < 0.01:
		return
	var p := pool[next]
	next = (next + 1) % pool.size()
	var list = streams[name]
	p.stream = list[randi() % list.size()] if list is Array else list
	p.volume_db = linear_to_db(clampf(gain, 0.0, 2.0))
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()

## Звук с задержкой (гильза после выстрела, затвор и т.п.)
func play_later(name: String, delay: float, gain: float = 1.0) -> void:
	if not is_inside_tree():
		return
	get_tree().create_timer(delay).timeout.connect(func(): play(name, gain))

## Звук на расстоянии: громкость падает с дистанцией, у выстрелов вдали — отдельная «дальняя» запись
func at(name: String, dist: float, k: float = 0.04, gain: float = 1.0) -> void:
	var nm := name
	if dist > 45.0 and streams.has(name + "_far"):
		nm = name + "_far"
		gain *= 1.6
	play(nm, gain / (1.0 + dist * k))

## Перезарядка: своя запись под каждое оружие, иначе общий щелчок
func reload_sound(wid: String) -> void:
	var nm := "reload_" + wid
	if streams.has(nm):
		play(nm, 0.9, 0.03)
	elif wid == "bow":
		play("swing", 0.5)
	else:
		play("reload")

func set_sea(prox: float) -> void:
	amb_target = 0.03 + prox * 0.12

func set_daylight(d: float) -> void:
	daylight = clampf(d, 0.0, 1.0)

## Огонь рядом (0..1): факел в руке, костёр
func set_fire(prox: float) -> void:
	fire_target = clampf(prox, 0.0, 1.0)

## Погода у игрока: сила дождя и ветра (0..1)
func set_weather(rain_k: float, wind_k: float) -> void:
	rain_target = clampf(rain_k, 0.0, 1.0)
	wind_target = clampf(wind_k, 0.0, 1.0)

## Мотор лодки: громкость (0 — заглушен) и обороты
func set_motor(gain: float, pitch: float) -> void:
	motor_target = clampf(gain, 0.0, 1.0)
	motor_pitch = clampf(pitch, 0.5, 2.0)

func _fade(p: AudioStreamPlayer, g: float, delta: float, rate: float = 2.0) -> void:
	if p == null or not p.playing:
		return
	p.volume_db = lerpf(p.volume_db, linear_to_db(maxf(0.0001, g)), clampf(delta * rate, 0.0, 1.0))

func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var sea_file := from_file.has("surf")
	var g := amb_target * (1.6 if sea_file else 1.0) * (0.75 + 0.25 * sin(t * 0.75))
	_fade(ambient, g, delta)
	# лес: днём птицы, ночью сверчки; у моря лес тише
	var forest := clampf(0.16 - amb_target * 0.6, 0.03, 0.14)
	_fade(forest_day, forest * daylight, delta, 1.0)
	_fade(forest_night, forest * (1.0 - daylight) * 1.1, delta, 1.0)
	_fade(fire, fire_target * 0.5, delta, 4.0)
	_fade(rain, rain_target * 0.55, delta, 1.5)
	_fade(wind, wind_target * 0.45 * (0.8 + 0.2 * sin(t * 0.37) * sin(t * 0.13)), delta, 1.0)
	_fade(motor, motor_target * 0.5, delta, 4.0)
	if motor != null:
		motor.pitch_scale = lerpf(motor.pitch_scale, motor_pitch, clampf(delta * 3.0, 0.0, 1.0))

# ---------------- синтез ----------------
func _to_wav(buf: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w

## Простой резонансный фильтр (biquad). type: lp / hp / bp
class Biquad:
	var b0 := 1.0
	var b1 := 0.0
	var b2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	func _init(type: String, freq: float, q: float, rate: float) -> void:
		set_coef(type, freq, q, rate)
	## Новые частота и добротность без сброса состояния (плавно меняющийся фильтр — форманты голоса)
	func set_coef(type: String, freq: float, q: float, rate: float) -> void:
		var w0 := TAU * freq / rate
		var alpha := sin(w0) / (2.0 * q)
		var c := cos(w0)
		var a0 := 1.0 + alpha
		match type:
			"lp":
				b0 = (1.0 - c) / 2.0; b1 = 1.0 - c; b2 = (1.0 - c) / 2.0
			"hp":
				b0 = (1.0 + c) / 2.0; b1 = -(1.0 + c); b2 = (1.0 + c) / 2.0
			_:
				b0 = alpha; b1 = 0.0; b2 = -alpha
		a1 = -2.0 * c
		a2 = 1.0 - alpha
		b0 /= a0; b1 /= a0; b2 /= a0; a1 /= a0; a2 /= a0
	func step(x: float) -> float:
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1; x1 = x; y2 = y1; y1 = y
		return y

func _noise(dur: float, type: String, freq: float, gain: float, attack: float = 0.002, q: float = 1.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var f := Biquad.new(type, freq, q, RATE)
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t / attack) * pow(0.001, t / dur)
		out[i] = f.step(randf() * 2.0 - 1.0) * gain * env
	return out

func _tone(wave: String, f0: float, f1: float, dur: float, gain: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := f0 * pow(maxf(1.0, f1) / f0, t / dur)
		ph += f / RATE
		var x: float
		match wave:
			"square": x = 1.0 if fmod(ph, 1.0) < 0.5 else -1.0
			"saw": x = fmod(ph, 1.0) * 2.0 - 1.0
			"tri": x = absf(fmod(ph, 1.0) * 4.0 - 2.0) - 1.0
			_: x = sin(ph * TAU)
		out[i] = x * gain * pow(0.001, t / dur)
	return out

func _mix(a: PackedFloat32Array, b: PackedFloat32Array, offset: float = 0.0) -> PackedFloat32Array:
	var off := int(offset * RATE)
	var n := maxi(a.size(), b.size() + off)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in a.size():
		out[i] = a[i]
	for i in b.size():
		out[i + off] += b[i]
	return out

## Гул винтового самолёта: нарастает, проходит над головой (высота чуть падает) и стихает
func _plane() -> PackedFloat32Array:
	var dur := 11.0
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var f := Biquad.new("lp", 420.0, 0.8, RATE)
	var ph1 := 0.0
	var ph2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := pow(sin(PI * t / dur), 1.6)
		var dop := 1.0 + 0.06 * (1.0 - 2.0 / (1.0 + exp(-(t - dur * 0.5) * 1.2)))
		ph1 += 58.0 * dop / RATE
		ph2 += 87.0 * dop / RATE
		var x := (fmod(ph1, 1.0) * 2.0 - 1.0) * 0.5 + sin(ph2 * TAU) * 0.3 + (randf() * 2.0 - 1.0) * 0.6
		out[i] = f.step(x) * env * 0.55 * (0.85 + 0.15 * sin(t * 37.0))
	return out

func _groan() -> PackedFloat32Array:
	var dur := 0.8 + randf() * 0.8
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var base := 70.0 + randf() * 50.0
	var lfo := 6.0 + randf() * 4.0
	var f := Biquad.new("lp", 500.0, 1.0, RATE)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var fr := lerpf(base, base * 0.7, t / dur) + sin(t * lfo * TAU) * 8.0
		ph += fr / RATE
		var env := minf(1.0, t / 0.15) * pow(0.001, t / dur)
		out[i] = f.step(fmod(ph, 1.0) * 2.0 - 1.0) * env * 0.9
	return out

func _surf() -> PackedFloat32Array:
	var n := RATE * 4
	var out := PackedFloat32Array()
	out.resize(n)
	var f := Biquad.new("lp", 420.0, 0.7, RATE)
	for i in n:
		out[i] = f.step(randf() * 2.0 - 1.0) * 1.6
	# сглаживаем шов петли
	var fade := 2000
	for i in fade:
		var k := float(i) / fade
		out[i] = out[i] * k + out[n - fade + i] * (1.0 - k)
	return out

## Треск костра: низкий шум пламени + случайные щелчки угольков
func _crackle() -> PackedFloat32Array:
	var n := RATE * 3
	var out := PackedFloat32Array()
	out.resize(n)
	var f := Biquad.new("lp", 600.0, 0.7, RATE)
	var hp := Biquad.new("hp", 1800.0, 0.8, RATE)
	var pop := 0.0
	for i in n:
		if randf() < 0.0009:
			pop = randf_range(0.4, 1.0)
		pop *= 0.985
		out[i] = f.step(randf() * 2.0 - 1.0) * 0.5 + hp.step((randf() * 2.0 - 1.0) * pop) * 0.9
	var fade := 2000
	for i in fade:
		var k := float(i) / fade
		out[i] = out[i] * k + out[n - fade + i] * (1.0 - k)
	return out

## Шум дождя: широкий шелест + стук отдельных капель
func _rain() -> PackedFloat32Array:
	var n := RATE * 4
	var out := PackedFloat32Array()
	out.resize(n)
	var f := Biquad.new("bp", 2600.0, 0.5, RATE)
	var lo := Biquad.new("lp", 900.0, 0.7, RATE)
	var drop := 0.0
	var dk := Biquad.new("bp", 3800.0, 3.0, RATE)
	for i in n:
		if randf() < 0.004:
			drop = randf_range(0.3, 1.0)
		drop *= 0.93
		var w := randf() * 2.0 - 1.0
		out[i] = f.step(w) * 0.9 + lo.step(w) * 0.35 + dk.step((randf() * 2.0 - 1.0) * drop) * 0.8
	var fade := 3000
	for i in fade:
		var kk := float(i) / fade
		out[i] = out[i] * kk + out[n - fade + i] * (1.0 - kk)
	return out

## Ветер: низкий шум с медленными порывами (петля 6 с)
func _wind() -> PackedFloat32Array:
	var n := RATE * 6
	var out := PackedFloat32Array()
	out.resize(n)
	var f := Biquad.new("bp", 420.0, 0.9, RATE)
	var f2 := Biquad.new("lp", 260.0, 0.8, RATE)
	for i in n:
		var t := float(i) / RATE
		var gust := 0.55 + 0.45 * sin(t * TAU / 6.0) * sin(t * TAU / 3.0 + 0.7)
		var w := randf() * 2.0 - 1.0
		out[i] = (f.step(w) * 1.4 + f2.step(w) * 0.9) * gust
	var fade := 4000
	for i in fade:
		var kk := float(i) / fade
		out[i] = out[i] * kk + out[n - fade + i] * (1.0 - kk)
	return out

## Гром: треск разряда и долгие низкие раскаты
func _thunder() -> PackedFloat32Array:
	var dur := 4.5
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lo := Biquad.new("lp", 140.0, 0.7, RATE)
	var mid := Biquad.new("lp", 700.0, 0.7, RATE)
	var roll := 0.0
	for i in n:
		var t := float(i) / RATE
		if randf() < 0.0006:
			roll = randf_range(0.5, 1.0)
		roll *= 0.9997
		var env := minf(1.0, t / 0.04) * pow(0.02, t / dur)
		var crack := pow(0.0005, t / 0.35)
		var w := randf() * 2.0 - 1.0
		out[i] = (lo.step(w) * 3.2 * (0.5 + roll) + mid.step(w) * 1.4 * crack) * env
	return out

## Лодочный мотор: пилообразный гул с «тарахтением» цилиндра (петля 1 с, обороты — pitch_scale)
func _motor() -> PackedFloat32Array:
	var n := RATE
	var out := PackedFloat32Array()
	out.resize(n)
	var f := Biquad.new("lp", 900.0, 1.2, RATE)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += 62.0 / RATE
		var saw := fmod(ph, 1.0) * 2.0 - 1.0
		var chug := 0.7 + 0.3 * sin(t * TAU * 31.0)
		out[i] = f.step(saw * 0.7 * chug + (randf() * 2.0 - 1.0) * 0.18) * 0.9
	return out

## Автомобильный сигнал (0.28): два близких тона с «квакающим» фильтром; у мотоцикла — один, выше и короче
func _horn(f1: float, f2: float, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var flt := Biquad.new("bp", 1300.0, 1.4, RATE)
	var p1 := 0.0
	var p2 := 0.0
	for i in n:
		var t := float(i) / RATE
		p1 += f1 / RATE
		p2 += f2 / RATE
		var sq := (1.0 if fmod(p1, 1.0) < 0.5 else -1.0) * 0.5 + ((1.0 if fmod(p2, 1.0) < 0.5 else -1.0) * 0.5 if f2 > 0.0 else 0.0)
		var env := minf(1.0, t / 0.015) * clampf((dur - t) / 0.05, 0.0, 1.0)
		out[i] = flt.step(sq) * 0.55 * env
	return out

## Свист «фью-фьюить»: короткий подъём, пауза, подъём и долгий спад; немного дыхания
func _whistle() -> PackedFloat32Array:
	var dur := 1.05
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var breath := Biquad.new("hp", 2500.0, 0.7, RATE)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 0.0
		var env := 0.0
		if t < 0.3:
			var u := t / 0.3
			f = lerpf(1250.0, 2650.0, u * u)
			env = sin(PI * u)
		elif t > 0.4:
			var v := (t - 0.4) / (dur - 0.4)
			f = lerpf(1350.0, 2500.0, minf(1.0, v / 0.25)) if v < 0.25 else lerpf(2500.0, 1150.0, (v - 0.25) / 0.75)
			env = minf(1.0, v / 0.06) * pow(1.0 - v, 0.7)
		if f > 0.0:
			ph += f * (1.0 + 0.004 * sin(t * 38.0)) / RATE
		out[i] = (sin(ph * TAU) * 0.42 + breath.step(randf() * 2.0 - 1.0) * 0.05) * env
	return out

## Окрик «Эй!»: голос — импульсы связок через три резонанса (форманты «э» скользят к «й»), высота чуть вверх
func _hey() -> PackedFloat32Array:
	var dur := 0.5
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var fe := [560.0, 1750.0, 2500.0]      # «э»
	var fj := [300.0, 2250.0, 3000.0]      # «й»
	var amp := [1.0, 0.55, 0.25]
	var filt: Array = []
	for j in 3:
		filt.append(Biquad.new("bp", fe[j], 5.0 + j * 2.0, RATE))
	var ph := 0.0
	var peak := 0.001
	for i in n:
		var t := float(i) / RATE
		if i % 64 == 0:
			var k := clampf((t - 0.16) / 0.2, 0.0, 1.0)
			for j in 3:
				(filt[j] as Biquad).set_coef("bp", lerpf(fe[j], fj[j], k), 5.0 + j * 2.0, RATE)
		var f0 := 175.0 + 45.0 * sin(PI * minf(1.0, t / 0.42)) + 3.0 * sin(t * 33.0)
		ph += f0 / RATE
		var src := pow(1.0 - fmod(ph, 1.0), 3.0) * 2.0 - 0.5 + (randf() - 0.5) * 0.15
		var y := 0.0
		for j in 3:
			y += (filt[j] as Biquad).step(src) * float(amp[j])
		var env := minf(1.0, t / 0.03) * clampf((dur - t) / 0.16, 0.0, 1.0)
		out[i] = y * env
		peak = maxf(peak, absf(out[i]))
	for i in n:
		out[i] *= 0.7 / peak
	return out

func _build_all() -> void:
	var w := func(buf: PackedFloat32Array) -> AudioStreamWAV: return _to_wav(buf)
	streams["pistol"] = w.call(_mix(_noise(0.25, "lp", 2800, 0.7), _tone("sine", 200, 60, 0.15, 0.4)))
	streams["shotgun"] = w.call(_mix(_noise(0.5, "lp", 1800, 1.0), _tone("sine", 120, 40, 0.3, 0.6)))
	streams["rifle"] = w.call(_mix(_noise(0.45, "lp", 3500, 0.9), _tone("sine", 160, 50, 0.25, 0.5)))
	streams["swing"] = w.call(_noise(0.18, "bp", 900, 0.5, 0.05, 2.0))
	# лук: щелчок тетивы и короткий «твань», колокол тревоги в деревне
	streams["bow"] = w.call(_mix(_mix(_noise(0.05, "bp", 2400, 0.5, 0.001, 2.0), _tone("tri", 190, 150, 0.22, 0.35)), _noise(0.2, "bp", 700, 0.25, 0.01, 2.5), 0.02))
	streams["bell"] = w.call(_mix(_mix(_tone("sine", 660, 655, 1.4, 0.35), _tone("sine", 1320, 1310, 0.9, 0.15)), _mix(_tone("sine", 660, 655, 1.4, 0.3), _tone("sine", 1720, 1700, 0.6, 0.08)), 0.7))
	# рыбалка и животные
	streams["splash"] = w.call(_mix(_noise(0.35, "bp", 1100, 0.55, 0.004, 1.2), _noise(0.25, "lp", 380, 0.4, 0.01, 1.0), 0.03))
	streams["reel"] = w.call(_mix(_mix(_tone("square", 1500, 1400, 0.03, 0.06), _tone("square", 1500, 1400, 0.03, 0.06), 0.06), _mix(_tone("square", 1500, 1400, 0.03, 0.06), _tone("square", 1500, 1400, 0.03, 0.06), 0.06), 0.12))
	streams["grunt"] = w.call(_mix(_tone("saw", 110, 80, 0.28, 0.22), _noise(0.25, "lp", 420, 0.5, 0.02, 1.2)))
	streams["growl"] = w.call(_mix(_tone("saw", 95, 85, 0.6, 0.16), _noise(0.6, "bp", 300, 0.35, 0.08, 1.0)))
	# 0.33: пещеры — писк и хлопанье крыльев стаи летучих мышей, капель с потолка
	var bats := _noise(0.05, "bp", 650, 0.35, 0.002, 1.5)
	for i in 14:
		bats = _mix(bats, _noise(0.04, "bp", 600.0 + float(i % 4) * 120.0, 0.3, 0.002, 1.5), 0.045 * i)
	for i in 6:
		bats = _mix(bats, _tone("sine", 5200.0 - i * 150.0, 3800.0 - i * 100.0, 0.03, 0.08), 0.03 + 0.09 * i)
	streams["bats"] = w.call(bats)
	streams["drip"] = w.call(_mix(_tone("sine", 1900, 900, 0.07, 0.25), _tone("sine", 1200, 700, 0.18, 0.06), 0.03))
	streams["howl"] = w.call(_mix(_tone("sine", 420, 640, 1.0, 0.22), _tone("sine", 640, 380, 1.6, 0.2), 0.8))
	streams["hit"] = w.call(_mix(_noise(0.12, "lp", 600, 0.8), _tone("sine", 140, 60, 0.1, 0.4)))
	streams["hurt"] = w.call(_mix(_tone("saw", 220, 110, 0.25, 0.15), _noise(0.15, "lp", 500, 0.5)))
	streams["click"] = w.call(_tone("square", 1200, 800, 0.04, 0.1))
	streams["reload"] = w.call(_mix(_tone("square", 400, 300, 0.05, 0.12), _tone("square", 700, 600, 0.05, 0.12), 0.3))
	streams["pickup"] = w.call(_tone("sine", 600, 900, 0.12, 0.25))
	streams["coin"] = w.call(_mix(_tone("tri", 900, 1400, 0.1, 0.25), _tone("tri", 1300, 1800, 0.12, 0.2), 0.07))
	var eat := _noise(0.08, "bp", 1500, 0.4, 0.01, 3.0)
	streams["eat"] = w.call(_mix(_mix(eat, _noise(0.08, "bp", 1500, 0.4, 0.01, 3.0), 0.12), _noise(0.08, "bp", 1500, 0.4, 0.01, 3.0), 0.24))
	streams["open"] = w.call(_mix(_noise(0.3, "bp", 400, 0.5, 0.05, 3.0), _tone("saw", 90, 70, 0.3, 0.06)))
	streams["groan"] = [w.call(_groan()), w.call(_groan()), w.call(_groan()), w.call(_groan())]
	streams["burn"] = w.call(_noise(0.6, "hp", 2000, 0.25, 0.1))
	streams["fire_loop"] = _to_wav(_crackle(), true)
	streams["rise"] = w.call(_noise(1.2, "lp", 250, 0.8, 0.3))
	streams["step"] = [w.call(_noise(0.07, "lp", 350, 0.35, 0.005, 1.5)), w.call(_noise(0.07, "lp", 300, 0.35, 0.005, 1.5))]
	streams["step_water"] = w.call(_noise(0.1, "bp", 900, 0.25, 0.005, 1.5))
	streams["surf"] = _to_wav(_surf(), true)
	# добыча и крафт
	streams["chop"] = [w.call(_mix(_noise(0.16, "bp", 700, 0.7, 0.003, 2.5), _tone("sine", 180, 90, 0.1, 0.35))), w.call(_mix(_noise(0.16, "bp", 620, 0.7, 0.003, 2.5), _tone("sine", 160, 80, 0.1, 0.35)))]
	streams["mine"] = [w.call(_mix(_noise(0.12, "hp", 2400, 0.5, 0.002, 3.0), _tone("tri", 1900, 1500, 0.08, 0.18))), w.call(_mix(_noise(0.12, "hp", 2200, 0.5, 0.002, 3.0), _tone("tri", 1700, 1300, 0.08, 0.18)))]
	streams["timber"] = w.call(_mix(_tone("saw", 150, 70, 0.9, 0.1), _noise(0.9, "bp", 450, 0.35, 0.08, 1.0)))
	streams["thud"] = w.call(_mix(_noise(0.5, "lp", 260, 1.0, 0.003, 1.0), _tone("sine", 75, 38, 0.45, 0.7)))
	streams["craft"] = w.call(_mix(_tone("tri", 520, 780, 0.12, 0.2), _tone("tri", 780, 1040, 0.14, 0.18), 0.1))
	# события: гул самолёта, стук сердца раненого
	streams["plane"] = w.call(_plane())
	streams["heart"] = w.call(_mix(_tone("sine", 70, 42, 0.16, 0.8), _tone("sine", 62, 38, 0.16, 0.55), 0.24))
	streams["rain_loop"] = _to_wav(_rain(), true)
	streams["wind_loop"] = _to_wav(_wind(), true)
	streams["motor_loop"] = _to_wav(_motor(), true)
	streams["thunder"] = [w.call(_thunder()), w.call(_thunder())]
	streams["place"] = w.call(_mix(_noise(0.22, "lp", 500, 0.8, 0.005, 2.0), _tone("sine", 110, 70, 0.18, 0.4)))
	# 0.27: звуки эмоций — хлопок в ладоши, свист, окрик «эй!»
	streams["clap"] = [w.call(_mix(_noise(0.11, "bp", 1500, 1.1, 0.0008, 1.1), _noise(0.05, "hp", 3200, 0.35, 0.0005))),
		w.call(_mix(_noise(0.1, "bp", 1250, 1.1, 0.0008, 1.0), _noise(0.05, "hp", 2900, 0.35, 0.0005)))]
	streams["whistle"] = w.call(_whistle())
	streams["hey"] = w.call(_hey())
	streams["horn"] = w.call(_horn(405.0, 500.0, 0.6))
	streams["horn_bike"] = w.call(_horn(640.0, 0.0, 0.32))
