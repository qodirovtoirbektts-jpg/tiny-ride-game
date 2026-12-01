extends RefCounted

## Tracks airborne flips, combo multipliers, perfect landings (nitro boost), airtime, and impact velocity.

var was_airborne: bool = false
var air_time: float = 0.0
var air_angle_accum: float = 0.0
var prev_chassis_rot: float = 0.0
var pending_flips: int = 0
var last_flip_name: String = "BACKFLIP"
var airtime_tick_accum: float = 0.0
var max_fall_speed: float = 0.0
var perfect_awarded: bool = false


func reset(chassis_rot: float) -> void:
	was_airborne = false
	air_time = 0.0
	air_angle_accum = 0.0
	prev_chassis_rot = chassis_rot
	pending_flips = 0
	airtime_tick_accum = 0.0
	max_fall_speed = 0.0
	perfect_awarded = false


func step(
	delta: float,
	chassis: RigidBody2D,
	spark_particles: CPUParticles2D,
	front_grounded: bool,
	rear_grounded: bool,
	front_land_time: float,
	rear_land_time: float,
	ground_normal: Vector2
) -> Dictionary:
	var result: Dictionary = {"hard_impact": 0.0, "grant_nitro": false}
	var any_grounded: bool = front_grounded or rear_grounded
	var both_grounded: bool = front_grounded and rear_grounded

	if not any_grounded:
		if not was_airborne:
			reset(chassis.rotation)
			was_airborne = true
		air_time += delta
		max_fall_speed = maxf(max_fall_speed, chassis.linear_velocity.y)
		air_angle_accum += wrapf(chassis.rotation - prev_chassis_rot, -PI, PI)
		prev_chassis_rot = chassis.rotation

		var flips_now: int = int(floor(absf(air_angle_accum) / GameConfig.FLIP_ANGLE_THRESHOLD_RAD))
		if flips_now > pending_flips:
			pending_flips = flips_now
			last_flip_name = "FRONTFLIP" if air_angle_accum > 0.0 else "BACKFLIP"
			spark_particles.restart()
			AudioManager.play_stunt(pending_flips)

		if air_time > GameConfig.AIRTIME_THRESHOLD_SECONDS:
			airtime_tick_accum += delta
			AudioManager.set_wind_intensity(clampf((air_time - GameConfig.AIRTIME_THRESHOLD_SECONDS) / 1.5, 0.2, 1.0))
			if airtime_tick_accum >= GameConfig.AIRTIME_TICK_SECONDS:
				airtime_tick_accum -= GameConfig.AIRTIME_TICK_SECONDS
				GameManager.register_stunt("AIRTIME!", GameConfig.AIRTIME_TICK_SCORE, 0, 1, false)
		return result

	if was_airborne:
		AudioManager.set_wind_intensity(0.0)
		if max_fall_speed > 140.0:
			AudioManager.play_landing(max_fall_speed)
		if max_fall_speed > GameConfig.CAMERA_SHAKE_IMPACT_THRESHOLD:
			result["hard_impact"] = max_fall_speed

		if pending_flips > 0:
			var mult: int = mini(pending_flips, 4)
			var scale_m: int = mult if pending_flips >= 2 else 1
			var score_b: int = GameConfig.FLIP_SCORE_REWARD * pending_flips * scale_m
			var coin_b: int = GameConfig.FLIP_COIN_REWARD * pending_flips * scale_m
			var title: String = "%s x%d! +%d" % [last_flip_name, mult, coin_b] if pending_flips >= 2 else "%s! +%d" % [last_flip_name, coin_b]
			spark_particles.restart()
			GameManager.register_stunt(title, score_b, coin_b, pending_flips, true)

		was_airborne = false
		pending_flips = 0
		air_angle_accum = 0.0

	if both_grounded and not perfect_awarded and air_time > GameConfig.PERFECT_LANDING_MIN_AIR_TIME:
		if absf(front_land_time - rear_land_time) <= 0.14:
			var slope_angle: float = ground_normal.angle() + PI * 0.5
			if absf(angle_difference(chassis.rotation, slope_angle)) < GameConfig.PERFECT_LANDING_MAX_ANGLE_DIFF_RAD:
				perfect_awarded = true
				result["grant_nitro"] = true
				AudioManager.play_nitro()
				GameManager.register_stunt("PERFECT!", GameConfig.PERFECT_LANDING_SCORE_REWARD, 0, 1, false)
		air_time = 0.0
	elif both_grounded:
		air_time = 0.0

	prev_chassis_rot = chassis.rotation
	return result
