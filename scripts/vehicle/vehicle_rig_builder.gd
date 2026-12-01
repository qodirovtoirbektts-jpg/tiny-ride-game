extends RefCounted

## Configures VehicleBase rigid bodies, joints, visuals, and PhysicsServer2D revive transforms.


static func setup_rig(v: Node2D, vehicle_id: String, stats: Dictionary) -> void:
	var chassis: RigidBody2D = v.get_node("Chassis") as RigidBody2D
	var ch_col: CollisionShape2D = v.get_node("Chassis/CollisionShape2D") as CollisionShape2D
	var roof_sensor: Area2D = v.get_node("Chassis/RoofSensor") as Area2D
	var roof_col: CollisionShape2D = v.get_node("Chassis/RoofSensor/CollisionShape2D") as CollisionShape2D
	var rear_hub: RigidBody2D = v.get_node("RearHub") as RigidBody2D
	var front_hub: RigidBody2D = v.get_node("FrontHub") as RigidBody2D
	var rear_wheel: RigidBody2D = v.get_node("RearWheel") as RigidBody2D
	var front_wheel: RigidBody2D = v.get_node("FrontWheel") as RigidBody2D

	var c_size: Vector2 = stats["chassis_size"] as Vector2
	var w_radius: float = float(stats["wheel_radius"])
	var w_ox: float = float(stats["wheel_offset_x"])
	var w_oy: float = float(stats["wheel_offset_y"])
	var mass_val: float = float(stats["mass"])

	chassis.mass = mass_val
	chassis.position = Vector2.ZERO
	chassis.rotation = 0.0
	chassis.linear_velocity = Vector2.ZERO
	chassis.angular_velocity = 0.0

	var ch_shape: RectangleShape2D = RectangleShape2D.new()
	ch_shape.size = c_size
	ch_col.shape = ch_shape

	var roof_shape: RectangleShape2D = RectangleShape2D.new()
	roof_shape.size = Vector2(c_size.x * 0.48, 22.0)
	roof_col.shape = roof_shape
	roof_sensor.position = Vector2(-c_size.x * 0.04, -c_size.y * 0.5 - 24.0)

	var wheel_mat: PhysicsMaterial = PhysicsMaterial.new()
	wheel_mat.friction = float(stats["tire_friction"])
	wheel_mat.rough = true
	wheel_mat.bounce = 0.04

	var w_shape: CircleShape2D = CircleShape2D.new()
	w_shape.radius = w_radius

	for wb: RigidBody2D in [rear_wheel, front_wheel]:
		wb.mass = 0.35 * mass_val
		wb.physics_material_override = wheel_mat
		wb.linear_velocity = Vector2.ZERO
		wb.angular_velocity = 0.0
		wb.rotation = 0.0

	for hb: RigidBody2D in [rear_hub, front_hub]:
		hb.mass = 0.15 * mass_val
		hb.linear_velocity = Vector2.ZERO
		hb.angular_velocity = 0.0
		hb.rotation = 0.0

	rear_hub.position = Vector2(-w_ox, w_oy)
	front_hub.position = Vector2(w_ox, w_oy)
	(v.get_node("RearWheel/CollisionShape2D") as CollisionShape2D).shape = w_shape
	(v.get_node("FrontWheel/CollisionShape2D") as CollisionShape2D).shape = w_shape
	rear_wheel.position = Vector2(-w_ox, w_oy)
	front_wheel.position = Vector2(w_ox, w_oy)

	configure_joints_at(v, stats, Vector2.ZERO)

	(v.get_node("GroundRayRear") as RayCast2D).target_position = Vector2(0.0, w_radius + 12.0)
	(v.get_node("GroundRayFront") as RayCast2D).target_position = Vector2(0.0, w_radius + 12.0)
	v.get_node("Chassis/BodyVisual").call("configure", vehicle_id, stats)
	var drv: Node2D = v.get_node_or_null("Chassis/DriverVisual") as Node2D
	if drv != null:
		drv.call("configure", Vector2(-c_size.x * 0.06, -c_size.y * 0.42), (stats["primary_color"] as Color).darkened(0.28), stats["accent_color"] as Color)
	v.get_node("RearWheel/WheelVisual").call("configure", w_radius, stats["accent_color"] as Color)
	v.get_node("FrontWheel/WheelVisual").call("configure", w_radius, stats["accent_color"] as Color)
	var nitro: CPUParticles2D = v.get_node("Chassis/NitroParticles") as CPUParticles2D
	nitro.position = Vector2(-c_size.x * 0.5 - 12.0, c_size.y * 0.15)
	nitro.emitting = false


static func revive_rig(v: Node2D, stats: Dictionary, world_pos: Vector2) -> void:
	var w_ox: float = float(stats["wheel_offset_x"])
	var w_oy: float = float(stats["wheel_offset_y"])
	for name_j: String in ["RearGroove", "FrontGroove", "RearSpring", "FrontSpring", "RearPin", "FrontPin"]:
		var j: Joint2D = v.get_node(name_j) as Joint2D
		j.node_a = NodePath("")
		j.node_b = NodePath("")

	sync_body_transform(v.get_node("Chassis") as RigidBody2D, world_pos)
	sync_body_transform(v.get_node("RearHub") as RigidBody2D, world_pos + Vector2(-w_ox, w_oy))
	sync_body_transform(v.get_node("FrontHub") as RigidBody2D, world_pos + Vector2(w_ox, w_oy))
	sync_body_transform(v.get_node("RearWheel") as RigidBody2D, world_pos + Vector2(-w_ox, w_oy))
	sync_body_transform(v.get_node("FrontWheel") as RigidBody2D, world_pos + Vector2(w_ox, w_oy))
	configure_joints_at(v, stats, v.to_local(world_pos))


static func configure_joints_at(v: Node2D, stats: Dictionary, origin: Vector2) -> void:
	var w_ox: float = float(stats["wheel_offset_x"])
	var w_oy: float = float(stats["wheel_offset_y"])
	var rest_len: float = float(stats["spring_rest_length"])
	var stiffness: float = float(stats["spring_stiffness"])
	var damping: float = float(stats["spring_damping"])

	var rg: GrooveJoint2D = v.get_node("RearGroove") as GrooveJoint2D
	var fg: GrooveJoint2D = v.get_node("FrontGroove") as GrooveJoint2D
	var rs: DampedSpringJoint2D = v.get_node("RearSpring") as DampedSpringJoint2D
	var fs: DampedSpringJoint2D = v.get_node("FrontSpring") as DampedSpringJoint2D
	var rp: PinJoint2D = v.get_node("RearPin") as PinJoint2D
	var fp: PinJoint2D = v.get_node("FrontPin") as PinJoint2D

	for j: Joint2D in [rg, fg, rs, fs, rp, fp]:
		j.node_a = NodePath("")
		j.node_b = NodePath("")
		j.rotation = 0.0

	rg.position = origin + Vector2(-w_ox, w_oy - 24.0); rg.length = 42.0; rg.initial_offset = 24.0
	fg.position = origin + Vector2(w_ox, w_oy - 24.0); fg.length = 42.0; fg.initial_offset = 24.0
	rs.position = origin + Vector2(-w_ox, w_oy - rest_len); rs.length = rest_len; rs.rest_length = rest_len; rs.stiffness = stiffness; rs.damping = damping
	fs.position = origin + Vector2(w_ox, w_oy - rest_len); fs.length = rest_len; fs.rest_length = rest_len; fs.stiffness = stiffness; fs.damping = damping
	rp.position = origin + Vector2(-w_ox, w_oy); rp.softness = 0.05
	fp.position = origin + Vector2(w_ox, w_oy); fp.softness = 0.05

	rg.node_a = NodePath("../Chassis"); rg.node_b = NodePath("../RearHub")
	fg.node_a = NodePath("../Chassis"); fg.node_b = NodePath("../FrontHub")
	rs.node_a = NodePath("../Chassis"); rs.node_b = NodePath("../RearHub")
	fs.node_a = NodePath("../Chassis"); fs.node_b = NodePath("../FrontHub")
	rp.node_a = NodePath("../RearHub"); rp.node_b = NodePath("../RearWheel")
	fp.node_a = NodePath("../FrontHub"); fp.node_b = NodePath("../FrontWheel")


static func sync_body_transform(body: RigidBody2D, world_pos: Vector2) -> void:
	body.global_position = world_pos
	body.global_rotation = 0.0
	body.linear_velocity = Vector2.ZERO
	body.angular_velocity = 0.0
	var rid: RID = body.get_rid()
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, world_pos))
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	PhysicsServer2D.body_set_state(rid, PhysicsServer2D.BODY_STATE_ANGULAR_VELOCITY, 0.0)


static func apply_drive_controls(v: Node2D, delta: float, gas_pressed: bool, brake_pressed: bool) -> void:
	var has_fuel: bool = GameManager.run_fuel_seconds > 0.0
	var any_grounded: bool = bool(v.get("front_grounded")) or bool(v.get("rear_grounded"))
	var stats: Dictionary = v.get("stats") as Dictionary
	var wheels: Array[RigidBody2D] = v.get("_wheels") as Array[RigidBody2D]
	var chassis: RigidBody2D = v.get("chassis") as RigidBody2D
	var nitro: bool = float(v.get("nitro_timer")) > 0.0
	var w_rad: float = maxf(float(stats.get("wheel_radius", 22.0)), 1.0)
	var max_ang: float = (float(v.call("get_max_speed")) * (GameConfig.PERFECT_LANDING_NITRO_MULTIPLIER if nitro else 1.0)) / w_rad
	var torque: float = float(stats.get("engine_torque", 16500.0)) * (1.25 if nitro else 1.0)
	var air_rot: float = float(stats.get("air_rotation_power", 15500.0))
	var min_rev: float = -max_ang * 0.55

	if gas_pressed and brake_pressed and has_fuel:
		if any_grounded:
			for wb: RigidBody2D in wheels:
				wb.angular_damp = 10.0
				if wb.angular_velocity > 1.0:
					wb.apply_torque_impulse(-torque * 0.85 * delta)
				elif wb.angular_velocity < -1.0:
					wb.apply_torque_impulse(torque * 0.85 * delta)
				else:
					wb.angular_velocity = 0.0
	elif brake_pressed and has_fuel:
		if any_grounded:
			var braking: bool = wheels[0].angular_velocity > 1.2 or wheels[1].angular_velocity > 1.2
			for wb: RigidBody2D in wheels:
				wb.angular_damp = 8.0 if braking else 0.6
				if braking or wb.angular_velocity > min_rev:
					wb.apply_torque_impulse(-torque * (0.7 if braking else 0.72) * delta)
				if wb.angular_velocity < min_rev:
					wb.angular_velocity = min_rev
		else:
			chassis.apply_torque(-air_rot)
	elif gas_pressed and has_fuel:
		if any_grounded:
			for wb: RigidBody2D in wheels:
				wb.angular_damp = 0.4
				if wb.angular_velocity < max_ang:
					wb.apply_torque_impulse(torque * delta)
				if wb.angular_velocity > max_ang:
					wb.angular_velocity = max_ang
		else:
			chassis.apply_torque(air_rot)
	else:
		wheels[0].angular_damp = 1.0
		wheels[1].angular_damp = 1.0


static func apply_suspension_dynamics(v: Node2D, _delta: float) -> void:
	var stats: Dictionary = v.get("stats") as Dictionary
	var chassis: RigidBody2D = v.get("chassis") as RigidBody2D
	var w_ox: float = float(stats.get("wheel_offset_x", 42.0))
	var w_oy: float = float(stats.get("wheel_offset_y", 24.0))
	var stiff: float = float(stats.get("spring_stiffness", 560.0))
	var wheels: Array[RigidBody2D] = v.get("_wheels") as Array[RigidBody2D]
	var offsets_x: Array[float] = [-w_ox, w_ox]
	for i: int in range(2):
		var wh_local: Vector2 = chassis.to_local(wheels[i].global_position)
		var travel: float = w_oy - wh_local.y
		if travel > 10.0:
			var comp: float = clampf((travel - 10.0) / 14.0, 0.0, 1.0)
			var up_dir: Vector2 = Vector2.UP.rotated(chassis.global_rotation)
			var boost: Vector2 = up_dir * (comp * comp * stiff * 2.4)
			chassis.apply_force(boost, Vector2(offsets_x[i], 0.0).rotated(chassis.global_rotation))
			wheels[i].apply_central_force(-boost * 0.45)
