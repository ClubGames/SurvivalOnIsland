class_name GestureWheel
extends RefCounted
## Колесо эмоций (0.26), как в Rust: держите [B], ведите мышью к жесту и отпустите клавишу (или щёлкните ЛКМ).
## Мышь остаётся захваченной: её движение двигает невидимый указатель от центра колеса, камера в это время не вертится.

const R_OUT := 250.0
const R_IN := 92.0
const DEAD := 40.0          # указатель ближе к центру — ничего не выбрано

var hud
var game
var ctl: Control
var open := false
var cursor := Vector2.ZERO
var sel := -1
var anim_t := 0.0

func _init(h) -> void:
	hud = h
	game = h.game

func build(parent: Control) -> void:
	ctl = Control.new()
	ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ctl.visible = false
	ctl.draw.connect(_draw)
	parent.add_child(ctl)

func show_wheel() -> void:
	open = true
	cursor = Vector2.ZERO
	sel = -1
	ctl.visible = true
	ctl.queue_redraw()

## Закрыть колесо; вернуть выбранный жест ("" — ничего)
func close() -> String:
	if not open:
		return ""
	open = false
	ctl.visible = false
	return String(Gestures.LIST[sel]["id"]) if sel >= 0 else ""

func move(rel: Vector2) -> void:
	cursor += rel
	if cursor.length() > R_OUT * 0.8:
		cursor = cursor.normalized() * R_OUT * 0.8
	sel = sector_at(cursor)
	ctl.queue_redraw()

## Какой сектор под указателем (сектор 0 — сверху, дальше по часовой)
static func sector_at(c: Vector2) -> int:
	if c.length() < DEAD:
		return -1
	var n := Gestures.LIST.size()
	var a := fposmod(atan2(c.x, -c.y) + PI / n, TAU)
	return int(a / TAU * n) % n

func tick(dt: float) -> void:
	if not open:
		return
	anim_t += dt
	ctl.queue_redraw()

func _draw() -> void:
	var c := ctl
	var ctr := c.size / 2.0
	var n := Gestures.LIST.size()
	var step := TAU / n
	c.draw_circle(ctr, R_OUT + 6.0, Color(0, 0, 0, 0.35))
	for i in n:
		var a0 := -PI / 2.0 - step / 2.0 + i * step
		var pts := PackedVector2Array()
		var seg := 14
		for j in seg + 1:
			var a := a0 + step * j / seg + 0.012
			pts.append(ctr + Vector2(cos(a), sin(a)) * R_OUT)
		for j in seg + 1:
			var a := a0 + step * (seg - j) / seg + 0.012
			pts.append(ctr + Vector2(cos(a), sin(a)) * R_IN)
		var on := i == sel
		c.draw_colored_polygon(pts, Color(0.95, 0.62, 0.22, 0.55) if on else Color(0.08, 0.09, 0.1, 0.62))
		var mid := a0 + step / 2.0
		var at := ctr + Vector2(cos(mid), sin(mid)) * (R_IN + R_OUT) * 0.5
		var id := String(Gestures.LIST[i]["id"])
		var gt := fmod(anim_t, Gestures.dur(id) - 0.35) + 0.3 if on else 0.9
		draw_figure(c, id, gt, at + Vector2(0, -8), 30.0, Color(1, 1, 1, 0.95) if on else Color(0.85, 0.85, 0.82, 0.8))
		var nm := String(Gestures.LIST[i]["name"])
		var fs := 15
		var w: float = hud.font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		c.draw_string(hud.font, at + Vector2(-w / 2.0, 42), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95) if on else Color(0.8, 0.8, 0.78, 0.85))
	# центр: название выбранного или подсказка
	c.draw_circle(ctr, R_IN - 8.0, Color(0.05, 0.05, 0.06, 0.7))
	var t1 := String(Gestures.LIST[sel]["name"]) if sel >= 0 else "Эмоции"
	var t2 := "отпустите [B]" if sel >= 0 else "ведите мышью"
	var w1: float = hud.font.get_string_size(t1, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var w2: float = hud.font.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	c.draw_string(hud.font, ctr + Vector2(-w1 / 2.0, 2), t1, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 0.86, 0.6))
	c.draw_string(hud.font, ctr + Vector2(-w2 / 2.0, 24), t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.75, 0.75, 0.72))
	# указатель
	c.draw_circle(ctr + cursor, 5.0, Color(1, 1, 1, 0.9))

## Человечек-пиктограмма в позе жеста (вид спереди чуть сбоку). s — размер головы ≈ s/3
static func draw_figure(c: CanvasItem, id: String, t: float, at: Vector2, s: float, col: Color) -> void:
	var d := Gestures.target(id, t)
	var pr := func(v: Vector3) -> Vector2:
		return at + Vector2(v.x + v.z * 0.35, -v.y - v.z * 0.12) * s
	var bob := float(d.get("bob", 0.0))
	var hz := float(d.get("hips_z", 0.0))
	var hb := Basis(Vector3(0, 0, 1), hz)
	var hip := Vector3(0, -0.15 + bob, 0)
	var neck := hip + hb * Vector3(0, 0.62, 0)
	var w := maxf(2.0, s * 0.11)
	# ноги
	var lg: Vector2 = d.get("legs", Vector2.ZERO)
	for side in [1.0, -1.0]:
		var lr: float = lg.x if side > 0.0 else lg.y
		var top := Vector3(side * 0.13, -0.15, 0)
		var foot := top + Basis(Vector3(1, 0, 0), lr) * Vector3(0, -0.9, 0)
		c.draw_line(pr.call(top), pr.call(foot), col, w, true)
	c.draw_line(pr.call(hip + Vector3(-0.13, 0, 0)), pr.call(hip + Vector3(0.13, 0, 0)), col, w, true)
	c.draw_line(pr.call(hip), pr.call(neck), col, w * 1.3, true)
	# руки: левая (+x) и правая (−x) из плеч
	for side in [1.0, -1.0]:
		var rot: Vector3 = d["al"] if side > 0.0 else d["ar"]
		var sh := hip + hb * Vector3(side * 0.3, 0.62, 0)
		var hand := sh + hb * Basis.from_euler(rot) * Vector3(0, -0.62, 0)
		c.draw_line(pr.call(sh), pr.call(hand), col, w, true)
		if side < 0.0 and int(d.get("thumb", 0)) != 0:
			c.draw_line(pr.call(hand), pr.call(hand + Vector3(0, 0.2 * float(d["thumb"]), 0)), col, w, true)
	c.draw_line(pr.call(hip + hb * Vector3(-0.3, 0.62, 0)), pr.call(hip + hb * Vector3(0.3, 0.62, 0)), col, w, true)
	var hd: Vector3 = d.get("head", Vector3.ZERO)
	var head := neck + hb * Basis(Vector3(0, 0, 1), hd.z) * Vector3(0, 0.25, 0)
	c.draw_circle(pr.call(head), s * 0.17, col)
