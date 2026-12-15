class_name Icons
extends RefCounted
## Иконки интерфейса: res://assets/icons/<id>.png (128x128, прозрачный фон).
## Если файла нет — используется символ-заглушка, так что недостающие иконки можно досылать по одной.

const DIR := "res://assets/icons/"

## Символы-заглушки для иконок интерфейса и карты (для предметов — поле icon в Items.ITEMS)
const GLYPHS := {
	"fists": "✊", "ui_health": "♥", "ui_food": "🍖", "ui_thirst": "💧", "ui_stamina": "⚡", "ui_air": "○",
	"ui_day": "☀", "ui_night": "☾", "ui_save": "💾", "ui_close": "✕", "ui_dice": "🎲",
	"map_wreck": "⚓", "map_village": "⌂", "map_bandit_base": "☠", "map_lighthouse": "♜", "map_radio": "⚡",
	"map_military": "✪", "map_ruins": "▙", "map_plane": "✈", "map_player": "▲", "chest": "▣",
}

## Символы в тексте сообщений, которые заменяются картинками
const INLINE := {"⚙": "scrap", "⌂": "map_village", "💾": "ui_save", "☠": "map_bandit_base"}

static var _cache := {}

static func tex(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var p := DIR + id + ".png"
	var t: Texture2D = null
	if ResourceLoader.exists(p):
		t = load(p) as Texture2D
	_cache[id] = t
	return t

static func has(id: String) -> bool:
	return tex(id) != null

static func glyph(id: String) -> String:
	if Items.ITEMS.has(id):
		return String(Items.ITEMS[id].get("icon", "?"))
	return String(GLYPHS.get(id, "•"))

## Квадратная картинка заданного размера (или символ, если иконки нет)
static func rect(id: String, size: float, color: Color = Color(0.95, 0.92, 0.85)) -> Control:
	var t := tex(id)
	if t != null:
		var r := TextureRect.new()
		r.texture = t
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.custom_minimum_size = Vector2(size, size)
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return r
	var l := Label.new()
	l.text = glyph(id)
	l.add_theme_font_size_override("font_size", int(size * 0.75))
	l.add_theme_color_override("font_color", color)
	l.custom_minimum_size = Vector2(size, size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## BBCode для RichTextLabel: картинка в строке текста
static func bb(id: String, size: int) -> String:
	if has(id):
		return "[img=%dx%d]%s%s.png[/img]" % [size, size, DIR, id]
	return glyph(id)

## Заменяет в тексте символы (⚙, ⌂ …) на картинки и экранирует квадратные скобки
static func rich(text: String, size: int) -> String:
	var s := text.replace("[", "[lb]")
	for g in INLINE:
		if s.contains(g):
			s = s.replace(g, bb(INLINE[g], size))
	return s

## Рисует иконку на Control в центре точки at (для карты); возвращает false, если иконки нет
static func draw_at(c: CanvasItem, id: String, at: Vector2, size: float, rot: float = 0.0) -> bool:
	var t := tex(id)
	if t == null:
		return false
	if rot == 0.0:
		c.draw_texture_rect(t, Rect2(at - Vector2(size, size) / 2.0, Vector2(size, size)), false)
	else:
		c.draw_set_transform(at, rot, Vector2.ONE)
		c.draw_texture_rect(t, Rect2(-Vector2(size, size) / 2.0, Vector2(size, size)), false)
		c.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true

## Иконка на кнопке; символ убирается из текста, если картинка есть
static func set_button(b: Button, id: String, max_w: int) -> void:
	var t := tex(id)
	if t == null:
		return
	b.icon = t
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", max_w)
