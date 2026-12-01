extends Area2D

## Unified pickup item (COIN / FUEL) with RigidBody2D check and pop-and-fade collect tween.

enum ItemType { COIN, FUEL }

@export var item_type: ItemType = ItemType.COIN
@export var coin_value: int = 5

var collected: bool = false
var _bob_phase: float = 0.0
var _base_y: float = 0.0


func _ready() -> void:
	_base_y = position.y
	_bob_phase = fmod(position.x * 0.015, TAU) if item_type == ItemType.COIN else 0.0
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if collected:
		return
	var speed: float = 4.0 if item_type == ItemType.COIN else 3.4
	var amp: float = 4.5 if item_type == ItemType.COIN else 5.0
	_bob_phase += delta * speed
	position.y = _base_y + sin(_bob_phase) * amp
	if item_type == ItemType.COIN:
		queue_redraw()


func _draw() -> void:
	if item_type == ItemType.COIN:
		var spin_scale: float = 0.55 + 0.45 * absf(cos(_bob_phase * 0.8))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(spin_scale, 1.0))
		draw_circle(Vector2.ZERO, 15.0, Color("#FFB300"))
		draw_circle(Vector2.ZERO, 11.5, Color("#FFD54F"))
		draw_arc(Vector2.ZERO, 15.0, 0.0, TAU, 18, Color("#795548"), 2.0)
		draw_rect(Rect2(-2.2, -6.5, 4.4, 13.0), Color("#FF8F00"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		# Subtle outer glow
		draw_circle(Vector2.ZERO, 26.0, Color(1.0, 0.35, 0.25, 0.22))
		# Red jerrycan body
		var can_pts: PackedVector2Array = PackedVector2Array([
			Vector2(-15.0, -14.0),
			Vector2(4.0, -14.0),
			Vector2(15.0, -6.0),
			Vector2(15.0, 18.0),
			Vector2(-15.0, 18.0),
		])
		draw_colored_polygon(can_pts, Color("#E53935"))
		var closed: PackedVector2Array = can_pts.duplicate()
		closed.append(can_pts[0])
		draw_polyline(closed, Color("#212121"), 2.4, true)
		draw_rect(Rect2(-10.0, -10.0, 10.0, 5.0), Color("#B71C1C"))
		draw_rect(Rect2(6.0, -18.0, 7.0, 6.0), Color("#FFCA28"))
		draw_line(Vector2(-7.0, 2.0), Vector2(7.0, 12.0), Color("#FFCDD2"), 3.0)
		draw_line(Vector2(7.0, 2.0), Vector2(-7.0, 12.0), Color("#FFCDD2"), 3.0)


func _on_body_entered(body: Node2D) -> void:
	if collected:
		return
	if body is RigidBody2D:
		collected = true
		set_deferred("monitoring", false)
		if item_type == ItemType.COIN:
			GameManager.collect_coin(coin_value)
		elif item_type == ItemType.FUEL:
			GameManager.collect_fuel()

		var tween: Tween = create_tween()
		tween.tween_property(self, "scale", Vector2(1.5, 1.5), 0.12)
		tween.parallel().tween_property(self, "modulate:a", 0.0, 0.12)
		tween.tween_callback(queue_free)
