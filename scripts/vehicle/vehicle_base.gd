extends Node2D

## Physics vehicle controller: drive/brake, air rotation, fuel drain, roof crash, and stuck nudge.

signal crashed
signal hard_landing(impact_velocity: float)
signal stuck_state_changed(is_stuck: bool)

const RigBuilder: Script = preload("res://scripts/vehicle/vehicle_rig_builder.gd")
const StuntTracker: Script = preload("res://scripts/vehicle/vehicle_stunt_tracker.gd")

@onready var chassis: RigidBody2D = $Chassis
@onready var body_visual: Node2D = $Chassis/BodyVisual
@onready var driver_visual: Node2D = $Chassis/DriverVisual
@onready var roof_sensor: Area2D = $Chassis/RoofSensor
@onready var nitro_particles: CPUParticles2D = $Chassis/NitroParticles
@onready var spark_particles: CPUParticles2D = $Chassis/SparkParticles
@onready var rear_wheel: RigidBody2D = $RearWheel
@onready var front_wheel: RigidBody2D = $FrontWheel
@onready var ground_ray_rear: RayCast2D = $GroundRayRear
@onready var ground_ray_front: RayCast2D = $GroundRayFront

var vehicle_id: String = "buggy"
var stats: Dictionary = {}
var front_grounded: bool = false
var rear_grounded: bool = false
var nitro_timer: float = 0.0

var _stunts: RefCounted = StuntTracker.new()
var _wheels: Array[RigidBody2D] = []
var _is_crashed: bool = false
var _spawn_grace_timer: float = 0.35
var _roof_overlap_count: int = 0
var _roof_contact_timer: float = 0.0
var _front_land_time: float = -10.0
var _rear_land_time: float = -10.0
var _elapsed_time: float = 0.0
var _last_ground_normal: Vector2 = Vector2.UP
var _stuck_timer: float = 0.0
var _is_stuck_emitted: bool = false
var _out_of_fuel_coast_timer: float = 0.0
var _prev_vel_y: float = 0.0


func _ready() -> void:
	chassis.continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	rear_wheel.continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	front_wheel.continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	_wheels = [rear_wheel, front_wheel]
	roof_sensor.body_entered.connect(func(_b: Node2D) -> void: _roof_overlap_count += 1)
	roof_sensor.body_exited.connect(func(_b: Node2D) -> void: _roof_overlap_count = maxi(_roof_overlap_count - 1, 0))
	GameManager.camera_mode_changed.connect(_on_camera_mode_changed)
	_on_camera_mode_changed(GameManager.camera_mode)


func _on_camera_mode_changed(mode: int) -> void:
	var show_ext: bool = mode != GameManager.CameraMode.COCKPIT_INTERIOR
	body_visual.visible = show_ext
	driver_visual.visible = show_ext
	rear_wheel.visible = show_ext
	front_wheel.visible = show_ext


func setup_vehicle(p_vehicle_id: String, upgrades: Dictionary) -> void:
	vehicle_id = p_vehicle_id
	stats = GameConfig.get_effective_vehicle_stats(vehicle_id, upgrades)
	RigBuilder.setup_rig(self, vehicle_id, stats)
	_reset_runtime_flags()


func reset_for_revive(world_pos: Vector2) -> void:
	RigBuilder.revive_rig(self, stats, world_pos)
	_reset_runtime_flags()


func _reset_runtime_flags() -> void:
	_is_crashed = false
	_spawn_grace_timer = 0.35
	_roof_overlap_count = 0
	_roof_contact_timer = 0.0
	_front_land_time = -10.0
	_rear_land_time = -10.0
	_stuck_timer = 0.0
	_set_stuck(false)
	_out_of_fuel_coast_timer = 0.0
	_prev_vel_y = 0.0
	nitro_timer = 0.0
	driver_visual.call("reset_driver")
	_stunts.call("reset", chassis.rotation)


func nudge() -> void:
	if _is_crashed:
		return
	chassis.apply_central_impulse(Vector2(170.0, -440.0) * float(stats.get("mass", 1.0)))
	chassis.angular_velocity = -chassis.rotation * 4.0
	_stuck_timer = 0.0
	_set_stuck(false)


func get_speed() -> float:
	return chassis.linear_velocity.length()


func get_max_speed() -> float:
	return float(stats.get("max_speed", 900.0))


func _physics_process(delta: float) -> void:
	_elapsed_time += delta
	if _spawn_grace_timer > 0.0:
		_spawn_grace_timer -= delta

	_update_ground_rays()
	RigBuilder.apply_suspension_dynamics(self, delta)
	var vert_g: float = (chassis.linear_velocity.y - _prev_vel_y) / maxf(delta, 0.001)
	_prev_vel_y = chassis.linear_velocity.y
	driver_visual.call("update_dynamics", delta, vert_g, chassis.angular_velocity)
	body_visual.call("update_suspension_points", chassis.to_local(rear_wheel.global_position), chassis.to_local(front_wheel.global_position), nitro_timer > 0.0)

	if _is_crashed or GameManager.current_state != GameManager.State.PLAYING:
		_stunts.set("prev_chassis_rot", chassis.rotation)
		return

	_check_roof_crash(delta)
	if _is_crashed:
		return

	if nitro_timer > 0.0:
		nitro_timer = maxf(nitro_timer - delta, 0.0)
	nitro_particles.emitting = nitro_timer > 0.0

	var gas_pressed: bool = Input.is_action_pressed("gas") or Input.is_action_pressed("ui_right") or GameManager.is_gas_pressed
	var brake_pressed: bool = Input.is_action_pressed("brake") or Input.is_action_pressed("ui_left") or GameManager.is_brake_pressed

	_update_fuel(delta, gas_pressed, brake_pressed)
	RigBuilder.apply_drive_controls(self, delta, gas_pressed, brake_pressed)

	var stunt_out: Dictionary = _stunts.call("step", delta, chassis, spark_particles, front_grounded, rear_grounded, _front_land_time, _rear_land_time, _last_ground_normal) as Dictionary
	if float(stunt_out["hard_impact"]) > 0.0:
		hard_landing.emit(float(stunt_out["hard_impact"]))
	if bool(stunt_out["grant_nitro"]):
		nitro_timer = GameConfig.PERFECT_LANDING_NITRO_DURATION

	_process_stuck_detector(delta)
	_update_engine_sound(gas_pressed and not brake_pressed)


func _update_ground_rays() -> void:
	ground_ray_rear.global_position = rear_wheel.global_position
	ground_ray_rear.global_rotation = 0.0
	ground_ray_rear.force_raycast_update()
	ground_ray_front.global_position = front_wheel.global_position
	ground_ray_front.global_rotation = 0.0
	ground_ray_front.force_raycast_update()

	var new_rear: bool = ground_ray_rear.is_colliding()
	var new_front: bool = ground_ray_front.is_colliding()
	if new_rear and not rear_grounded:
		_rear_land_time = _elapsed_time
	if new_front and not front_grounded:
		_front_land_time = _elapsed_time
	if new_front:
		_last_ground_normal = ground_ray_front.get_collision_normal()
	elif new_rear:
		_last_ground_normal = ground_ray_rear.get_collision_normal()
	rear_grounded = new_rear
	front_grounded = new_front


func _update_fuel(delta: float, gas_pressed: bool, brake_pressed: bool) -> void:
	var fuel: float = GameManager.run_fuel_seconds
	if fuel > 0.0:
		var drain: float = 1.0 if gas_pressed else (0.45 if brake_pressed else 0.12)
		GameManager.run_fuel_seconds = maxf(fuel - drain * delta, 0.0)
		if GameManager.run_fuel_seconds > 0.0 and GameManager.get_fuel_ratio() < 0.25:
			AudioManager.play_low_fuel_warning()
	else:
		_out_of_fuel_coast_timer = _out_of_fuel_coast_timer + delta if chassis.linear_velocity.length() < 40.0 else 0.0
		if _out_of_fuel_coast_timer >= 1.0:
			GameManager.trigger_game_over(GameManager.GameOverReason.OUT_OF_FUEL)


func _check_roof_crash(delta: float) -> void:
	if _spawn_grace_timer > 0.0:
		_roof_contact_timer = 0.0
		return
	if _roof_overlap_count > 0 or roof_sensor.has_overlapping_bodies():
		_roof_contact_timer += delta
		if chassis.linear_velocity.length() < GameConfig.ROOF_CRASH_SPEED_THRESHOLD or _roof_contact_timer >= GameConfig.ROOF_CRASH_HOLD_TIME:
			_trigger_crash()
	else:
		_roof_contact_timer = 0.0


func _trigger_crash() -> void:
	if _is_crashed:
		return
	_is_crashed = true
	_set_stuck(false)
	driver_visual.call("trigger_neck_snap", 1.0 if chassis.angular_velocity >= 0.0 else -1.0)
	spark_particles.restart()
	AudioManager.play_neck_snap()
	crashed.emit()
	GameManager.trigger_game_over(GameManager.GameOverReason.CRASH)


func _process_stuck_detector(delta: float) -> void:
	if (front_grounded or rear_grounded) and GameManager.run_fuel_seconds > 0.0 and chassis.linear_velocity.length() < GameConfig.STUCK_SPEED_THRESHOLD:
		_stuck_timer += delta
		if _stuck_timer >= GameConfig.STUCK_WAIT_SECONDS:
			_set_stuck(true)
	else:
		_stuck_timer = 0.0
		_set_stuck(false)


func _set_stuck(val: bool) -> void:
	if _is_stuck_emitted != val:
		_is_stuck_emitted = val
		stuck_state_changed.emit(val)


func _update_engine_sound(gas_active: bool) -> void:
	var w_rad: float = maxf(float(stats.get("wheel_radius", 22.0)), 1.0)
	var wheel_rpm: float = ((absf(rear_wheel.angular_velocity) + absf(front_wheel.angular_velocity)) * 0.5) * 60.0 / TAU
	AudioManager.update_engine(wheel_rpm, (get_max_speed() / w_rad) * 60.0 / TAU, gas_active and GameManager.run_fuel_seconds > 0.0)
