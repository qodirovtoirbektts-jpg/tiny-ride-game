extends Camera2D

## Speed-adaptive Camera2D with lookahead, smooth follow (8.0), zoom lerp (1.0 -> 0.72), and landing shake.

var target_node: Node2D = null
var max_speed_ref: float = 900.0

var _shake_time_left: float = 0.0
var _shake_amplitude: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	position_smoothing_enabled = true
	position_smoothing_speed = 8.0
	zoom = Vector2.ONE


func set_target(p_target: Node2D, p_max_speed: float) -> void:
	target_node = p_target
	max_speed_ref = maxf(p_max_speed, 100.0)
	if target_node != null:
		global_position = target_node.global_position + Vector2(180.0, -40.0)
		reset_smoothing()


func trigger_shake(impact_velocity: float) -> void:
	if impact_velocity <= GameConfig.CAMERA_SHAKE_IMPACT_THRESHOLD:
		return
	_shake_time_left = GameConfig.CAMERA_SHAKE_DURATION
	var t: float = clampf((impact_velocity - 450.0) / 500.0, 0.0, 1.0)
	_shake_amplitude = lerpf(4.0, 8.0, t)


func _process(delta: float) -> void:
	if target_node == null or not is_instance_valid(target_node):
		return

	var speed: float = 0.0
	if target_node is RigidBody2D:
		speed = (target_node as RigidBody2D).linear_velocity.length()

	var speed_ratio: float = clampf(speed / max_speed_ref, 0.0, 1.0)
	var target_zoom_val: float = lerpf(1.0, 0.72, speed_ratio)
	var next_z: float = lerpf(zoom.x, target_zoom_val, clampf(delta * 3.5, 0.0, 1.0))
	zoom = Vector2(next_z, next_z)

	# Lookahead shifts forward with velocity so obstacles appear 1.5-2s ahead
	var lookahead_x: float = lerpf(150.0, 310.0, speed_ratio)
	global_position = target_node.global_position + Vector2(lookahead_x, -45.0)

	if _shake_time_left > 0.0:
		_shake_time_left = maxf(_shake_time_left - delta, 0.0)
		offset = Vector2(
			_rng.randf_range(-_shake_amplitude, _shake_amplitude),
			_rng.randf_range(-_shake_amplitude, _shake_amplitude)
		)
	else:
		offset = Vector2.ZERO
