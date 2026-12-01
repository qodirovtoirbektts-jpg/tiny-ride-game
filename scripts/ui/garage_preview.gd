extends Control

## Live animated garage preview of the selected vehicle with spinning wheels and ground bounce.

var _vehicle_id: String = "buggy"
var _stats: Dictionary = {}
var _body_visual: Node2D
var _driver_visual: Node2D
var _rear_wheel: Node2D
var _front_wheel: Node2D
var _stage: Node2D
var _spin_angle: float = 0.0
var _bounce_t: float = 0.0
var _is_locked: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(440.0, 210.0)
	_stage = Node2D.new()
	add_child(_stage)

	var body_script: Script = load("res://scripts/vehicle/vehicle_visual.gd") as Script
	var driver_script: Script = load("res://scripts/vehicle/driver_visual.gd") as Script
	var wheel_script: Script = load("res://scripts/vehicle/wheel_visual.gd") as Script

	_rear_wheel = Node2D.new()
	_rear_wheel.set_script(wheel_script)
	_stage.add_child(_rear_wheel)

	_front_wheel = Node2D.new()
	_front_wheel.set_script(wheel_script)
	_stage.add_child(_front_wheel)

	_driver_visual = Node2D.new()
	_driver_visual.set_script(driver_script)
	_stage.add_child(_driver_visual)

	_body_visual = Node2D.new()
	_body_visual.set_script(body_script)
	_stage.add_child(_body_visual)

	resized.connect(_layout_stage)
	var snap: Dictionary = GameManager.get_garage_snapshot("buggy")
	set_vehicle("buggy", snap["effective_stats"] as Dictionary, false)


func _layout_stage() -> void:
	if _stage != null:
		_stage.position = Vector2(size.x * 0.5, size.y * 0.54)
		_stage.scale = Vector2(1.45, 1.45)


func set_vehicle(p_id: String, eff_stats: Dictionary, p_locked: bool) -> void:
	_vehicle_id = p_id
	_is_locked = p_locked
	_stats = eff_stats

	var w_ox: float = float(_stats["wheel_offset_x"])
	var w_oy: float = float(_stats["wheel_offset_y"])
	var w_r: float = float(_stats["wheel_radius"])
	var accent: Color = _stats["accent_color"] as Color

	_rear_wheel.position = Vector2(-w_ox, w_oy)
	_front_wheel.position = Vector2(w_ox, w_oy)
	_rear_wheel.call("configure", w_r, accent)
	_front_wheel.call("configure", w_r, accent)
	_body_visual.call("configure", _vehicle_id, _stats)
	_body_visual.call("update_suspension_points", Vector2(-w_ox, w_oy), Vector2(w_ox, w_oy), false)
	var c_size: Vector2 = _stats.get("chassis_size", Vector2(126.0, 36.0)) as Vector2
	_driver_visual.call("configure", Vector2(-c_size.x * 0.06, -c_size.y * 0.42), (_stats["primary_color"] as Color).darkened(0.28), accent)
	_stage.modulate = Color(0.55, 0.58, 0.65, 0.85) if _is_locked else Color.WHITE
	_layout_stage()
	queue_redraw()


func _process(delta: float) -> void:
	_spin_angle += delta * (1.2 if _is_locked else 4.2)
	_bounce_t += delta * 3.4
	_rear_wheel.rotation = _spin_angle
	_front_wheel.rotation = _spin_angle
	var bob_y: float = sin(_bounce_t) * 2.5
	_body_visual.position.y = bob_y
	_driver_visual.position.y = bob_y
	var w_ox: float = float(_stats.get("wheel_offset_x", 42.0))
	var w_oy: float = float(_stats.get("wheel_offset_y", 24.0))
	_body_visual.call("update_suspension_points", Vector2(-w_ox, w_oy - bob_y), Vector2(w_ox, w_oy - bob_y), false)


func _draw() -> void:
	var floor_y: float = size.y * 0.54 + 62.0
	draw_rect(Rect2(24.0, floor_y, size.x - 48.0, 12.0), Color("#37474F"))
	draw_line(Vector2(24.0, floor_y), Vector2(size.x - 24.0, floor_y), Color("#78909C"), 3.0)
	draw_circle(Vector2(size.x * 0.5, floor_y - 2.0), 110.0, Color(0, 0, 0, 0.14))
