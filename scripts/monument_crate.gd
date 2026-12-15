@tool
class_name MonumentCrate
extends Node3D
## Контейнер с лутом в сцене монумента (scenes/monuments/<тип>.tscn, узел Crates).
## Двигайте и поворачивайте его в редакторе; Ctrl+D — ещё один такой же. Вид выбирается в инспекторе.

## Вид контейнера: бочка < ящик < сундук < военный ящик < запертый (elite); case_* — кейсы с ключ-картами
@export_enum("barrel", "wood", "chest", "military", "elite", "case_green", "case_blue", "case_red") var kind: String = "wood":
	set(v):
		kind = v
		_rebuild()
## Таблица лута: same — по виду контейнера; wreck — лут с корабля; card_* — кейс с ключ-картой; elite — лучшая добыча
@export_enum("same", "barrel", "wood", "chest", "military", "wreck", "card_green", "card_blue", "card_red", "elite") var loot: String = "same"
## Не пополняется после того, как его обыскали
@export var no_respawn := false
## Своё название (пусто — по таблице лута)
@export var title := ""
## Запертый ящик: секунд взлома (0 — открыт); во время взлома к нему идут мародёры
@export var hack_time := 0.0

func _ready() -> void:
	if Engine.is_editor_hint():
		_rebuild()

## Модель для редактора (не сохраняется в сцену: у неё нет владельца)
func _rebuild() -> void:
	if not is_inside_tree() or not Engine.is_editor_hint():
		return
	var old := get_node_or_null("_Model")
	if old != null:
		remove_child(old)
		old.queue_free()
	var n := Models.crate(kind, 0)
	n.name = "_Model"
	add_child(n)

func opts() -> Dictionary:
	var o := {}
	if loot != "same" and loot != "":
		o["loot"] = loot
	if no_respawn:
		o["no_respawn"] = true
	if title != "":
		o["name"] = title
	if hack_time > 0.0:
		o["hack"] = hack_time
	return o
