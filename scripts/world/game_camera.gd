extends Camera2D

## Multi-mode adaptive Camera2D: Exterior Chase, Roof Overhead, and First-Person Cockpit View.

var target_node: Node2D = null
var max_speed_ref: float = 900.0
var camera_mode: int = GameManager.CameraMode.EXTERIOR_CHASE

var _shake_time_left: float = 0.0
var _shake_amplitude: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	position_smoothing_enabled = true
	position_smoothing_speed = 8.0
	zoom = Vector2.ONE
	camera_mode = GameManager.camera_mode
	ignore_rotation = (camera_mode == GameManager.CameraMode.EXTERIOR_CHASE)
	GameManager.camera_mode_changed.connect(_on_camera_mode_changed)


func _on_camera_mode_changed(new_mode: int) -> void:
	camera_mode = new_mode
	ignore_rotation = (camera_mode == GameManager.CameraMode.EXTERIOR_CHASE)
	if ignore_rotation:
		rotation = 0.0
	position_smoothing_speed = 14.0 if camera_mode == GameManager.CameraMode.COCKPIT_INTERIOR else 8.0


func set_target(p_target: Node2D, p_max_speed: float) -> void:
	target_node = p_target
	max_speed_ref = maxf(p_max_speed, 100.0)
	if target_node != null:
		global_position = target_node.global_position + Vector2(180.0, -40.0)
		rotation = 0.0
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
	var target_pos: Vector2 = target_node.global_position + Vector2(lerpf(150.0, 310.0, speed_ratio), -45.0)
	var target_rot: float = 0.0

	if camera_mode == GameManager.CameraMode.ROOF_OVERHEAD:
		target_zoom_val = lerpf(1.22, 0.96, speed_ratio)
		target_pos = target_node.to_global(Vector2(lerpf(90.0, 175.0, speed_ratio), -54.0))
		target_rot = target_node.global_rotation * 0.45
	elif camera_mode == GameManager.CameraMode.COCKPIT_INTERIOR:
		target_zoom_val = lerpf(1.28, 1.06, speed_ratio)
		target_pos = target_node.to_global(Vector2(lerpf(275.0, 375.0, speed_ratio), -26.0))
		target_rot = target_node.global_rotation * 0.78

	var next_z: float = lerpf(zoom.x, target_zoom_val, clampf(delta * 4.5, 0.0, 1.0))
	zoom = Vector2(next_z, next_z)
	global_position = target_pos
	rotation = lerp_angle(rotation, target_rot, clampf(delta * 8.0, 0.0, 1.0)) if not ignore_rotation else 0.0

	if _shake_time_left > 0.0:
		_shake_time_left = maxf(_shake_time_left - delta, 0.0)
		offset = Vector2(_rng.randf_range(-_shake_amplitude, _shake_amplitude), _rng.randf_range(-_shake_amplitude, _shake_amplitude))
	else:
		offset = Vector2.ZERO
