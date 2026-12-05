class_name Trader
extends Actor
## Торговец за прилавком в деревне. Неуязвим.

var shop := ""
var home := Vector3.ZERO
var home_yaw := 0.0

func setup_trader(g, info: Dictionary) -> void:
	setup(g, "trader", info["pos"], {"hp": 9999.0, "yaw": info["facing"]})
	shop = info["shop"]
	faction = "trader"
	home = info["pos"]
	home_yaw = info["facing"]
	display_name = Items.SHOPS[shop]["title"]

func is_interactable() -> bool:
	return true

func take_damage(_a: float, _s: Object, _d: Vector3) -> void:
	pass

func ai(dt: float) -> void:
	var p = game.nearest_player(position, 6.0)
	if dist_to(home) > 0.5:
		move_to(home, 2.0, dt, 0.3, false)
	else:
		stop()
		if p != null:
			face_to(p.position, dt, 4.0)
		else:
			yaw += Actor.wrap_angle(home_yaw - yaw) * minf(1.0, dt * 2.0)
