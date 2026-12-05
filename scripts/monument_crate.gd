@tool
class_name MonumentCrate
extends Node3D
## Контейнер с лутом в сцене монумента (scenes/monuments/<тип>.tscn, узел Crates).
## Двигайте и поворачивайте его в редакторе; Ctrl+D — ещё один такой же. Вид выбирается в инспекторе.

## Вид контейнера: бочка < ящик < сундук < военный ящик (чем дороже, тем лучше лут)
@export_enum("barrel", "wood", "chest", "military") var kind: String = "wood":
	set(v):
		kind = v
		_rebuild()
## Таблица лута: same — по виду контейнера; wreck — лут с корабля; можно взять и таблицу другого вида
@export_enum("same", "barrel", "wood", "chest", "military", "wreck") var loot: String = "same"
## Не пополняется после того, как его обыскали
@export var no_respawn := false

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
	return o
