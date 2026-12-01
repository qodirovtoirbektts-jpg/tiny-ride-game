extends Node2D

## Realistic open-top 2.5D vehicle renderer with interior cockpit, dynamic A-arms, and coilover suspension.

var vehicle_id: String = "buggy"
var primary_color: Color = Color("#FF7043")
var accent_color: Color = Color("#FFD54F")
var chassis_size: Vector2 = Vector2(126.0, 36.0)
var nitro_active: bool = false
var rear_wheel_local: Vector2 = Vector2(-42.0, 24.0)
var front_wheel_local: Vector2 = Vector2(42.0, 24.0)


func configure(p_vehicle_id: String, stats: Dictionary) -> void:
	vehicle_id = p_vehicle_id
	primary_color = stats["primary_color"] as Color
	accent_color = stats["accent_color"] as Color
	chassis_size = stats["chassis_size"] as Vector2
	queue_redraw()


func update_suspension_points(rear_local: Vector2, front_local: Vector2, p_nitro: bool) -> void:
	rear_wheel_local = rear_local
	front_wheel_local = front_local
	nitro_active = p_nitro
	queue_redraw()


func _draw() -> void:
	var hw: float = chassis_size.x * 0.5
	var hh: float = chassis_size.y * 0.5
	var lo: Color = primary_color.darkened(0.35)
	var hi: Color = primary_color.lightened(0.28)
	var rim: Color = Color("#14181C")

	# Realistic articulated suspension arms + telescopic coilovers
	_draw_suspension(Vector2(-hw * 0.56, 2.0), Vector2(-hw * 0.18, hh * 0.72), rear_wheel_local)
	_draw_suspension(Vector2(hw * 0.56, 2.0), Vector2(hw * 0.18, hh * 0.72), front_wheel_local)

	# Exhaust & Nitro flame
	draw_rect(Rect2(-hw - 11.0, hh * 0.18, 15.0, 7.0), Color("#37474F"))
	if nitro_active:
		draw_colored_polygon(PackedVector2Array([Vector2(-hw - 10.0, hh * 0.10), Vector2(-hw - 46.0, hh * 0.34), Vector2(-hw - 10.0, hh * 0.54)]), Color("#29B6F6"))
		draw_colored_polygon(PackedVector2Array([Vector2(-hw - 10.0, hh * 0.22), Vector2(-hw - 30.0, hh * 0.34), Vector2(-hw - 10.0, hh * 0.44)]), Color("#E1F5FE"))

	# Open-top cabin interior backing (dashboard + steering column behind outer hull)
	_draw_open_cockpit_interior(hw, hh, rim)

	match vehicle_id:
		"rally":
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw, hh), Vector2(-hw - 5.0, -hh * 0.45), Vector2(-hw * 0.62, -hh * 0.95),
				Vector2(-hw * 0.35, -hh * 0.95), Vector2(-hw * 0.22, -hh * 0.35),
				Vector2(hw * 0.18, -hh * 0.35), Vector2(hw * 0.48, -hh * 0.95),
				Vector2(hw * 0.92, -hh * 0.25), Vector2(hw + 5.0, hh * 0.45), Vector2(hw - 4.0, hh),
			])
			_draw_shaded_hull(pts, primary_color, hi, lo, rim)
			draw_colored_polygon(PackedVector2Array([Vector2(-hw - 9.0, -hh * 1.12), Vector2(-hw * 0.74, -hh * 1.12), Vector2(-hw * 0.68, -hh * 0.58), Vector2(-hw - 2.0, -hh * 0.58)]), accent_color)
			_draw_windshield(Vector2(hw * 0.48, -hh * 0.95), Vector2(hw * 0.22, -hh * 1.42))
		"monster":
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw, hh * 0.85), Vector2(-hw, -hh * 0.55), Vector2(-hw * 0.52, -hh * 0.55),
				Vector2(-hw * 0.38, -hh * 0.90), Vector2(-hw * 0.24, -hh * 0.35),
				Vector2(hw * 0.25, -hh * 0.35), Vector2(hw * 0.46, -hh * 0.85),
				Vector2(hw + 5.0, -hh * 0.35), Vector2(hw, hh * 0.85),
			])
			_draw_shaded_hull(pts, primary_color, hi, lo, rim)
			draw_rect(Rect2(-hw * 0.85, -hh * 0.12, hw * 1.7, 7.0), accent_color)
			_draw_windshield(Vector2(hw * 0.46, -hh * 0.85), Vector2(hw * 0.20, -hh * 1.38))
		"cyber":
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw + 6.0, hh), Vector2(-hw, -hh * 0.30), Vector2(-hw * 0.55, -hh * 0.95),
				Vector2(-hw * 0.25, -hh * 0.40), Vector2(hw * 0.24, -hh * 0.40),
				Vector2(hw * 0.52, -hh * 0.90), Vector2(hw + 4.0, -hh * 0.15), Vector2(hw - 6.0, hh),
			])
			_draw_shaded_hull(pts, primary_color, hi, lo, rim)
			draw_line(Vector2(-hw * 0.92, -1.0), Vector2(hw * 0.92, -hh * 0.12), accent_color, 3.0)
			_draw_windshield(Vector2(hw * 0.52, -hh * 0.90), Vector2(hw * 0.20, -hh * 1.32))
		"formula":
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw, hh), Vector2(-hw - 8.0, -hh * 0.48), Vector2(-hw * 0.42, -hh * 0.65),
				Vector2(-hw * 0.20, -hh * 0.35), Vector2(hw * 0.26, -hh * 0.35),
				Vector2(hw * 0.48, -hh * 0.72), Vector2(hw + 12.0, hh * 0.24), Vector2(hw + 6.0, hh),
			])
			_draw_shaded_hull(pts, primary_color, hi, lo, rim)
			draw_rect(Rect2(-hw - 12.0, -hh * 1.25, 18.0, 6.0), accent_color)
			draw_rect(Rect2(hw - 2.0, hh * 0.35, 16.0, 5.0), accent_color)
			_draw_windshield(Vector2(hw * 0.46, -hh * 0.68), Vector2(hw * 0.24, -hh * 1.05))
		_:
			# Open-top Starter Buggy with exposed rear roll bar (top left open for protruding driver!)
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw + 4.0, hh), Vector2(-hw, -hh * 0.45), Vector2(-hw * 0.42, -hh * 0.60),
				Vector2(-hw * 0.24, -hh * 0.32), Vector2(hw * 0.24, -hh * 0.32),
				Vector2(hw * 0.52, -hh * 0.55), Vector2(hw + 2.0, hh * 0.15), Vector2(hw - 6.0, hh),
			])
			_draw_shaded_hull(pts, primary_color, hi, lo, rim)
			var rear_bar: PackedVector2Array = PackedVector2Array([Vector2(-hw * 0.52, -hh * 0.48), Vector2(-hw * 0.34, -hh * 1.48), Vector2(-hw * 0.18, -hh * 1.48)])
			draw_polyline(rear_bar, Color("#263238"), 5.2, true)
			draw_polyline(rear_bar, accent_color, 2.2, true)
			_draw_windshield(Vector2(hw * 0.50, -hh * 0.52), Vector2(hw * 0.26, -hh * 1.25))

	# Wheel well cutouts & headlight beam accent
	draw_circle(Vector2(rear_wheel_local.x, hh * 0.45), 11.0, Color("#0E1318", 0.55))
	draw_circle(Vector2(front_wheel_local.x, hh * 0.45), 11.0, Color("#0E1318", 0.55))
	draw_circle(Vector2(hw - 3.0, -hh * 0.05), 5.2, Color("#FFF59D"))
	draw_arc(Vector2(hw - 3.0, -hh * 0.05), 5.2, 0.0, TAU, 14, rim, 1.5)


func _draw_open_cockpit_interior(hw: float, hh: float, rim: Color) -> void:
	draw_rect(Rect2(-hw * 0.30, -hh * 0.92, hw * 0.68, hh * 0.72), Color("#1C252E"))
	# Dashboard & angled steering column inside open cabin
	draw_line(Vector2(hw * 0.26, -hh * 0.48), Vector2(hw * 0.14, -hh * 0.92), Color("#37474F"), 4.0)
	draw_line(Vector2(hw * 0.10, -hh * 1.02), Vector2(hw * 0.20, -hh * 0.80), rim, 4.2)


func _draw_windshield(base_pt: Vector2, top_pt: Vector2) -> void:
	draw_line(base_pt, top_pt, Color("#263238"), 4.2)
	draw_line(base_pt + Vector2(-1.5, 0.0), top_pt + Vector2(-1.5, 0.0), Color("#81D4FA", 0.78), 2.5)


func _draw_suspension(top_pt: Vector2, arm_pivot: Vector2, wheel_pt: Vector2) -> void:
	# Lower A-arm wishbone linking chassis belly to axle hub
	draw_line(arm_pivot, wheel_pt, Color("#263238"), 6.5)
	draw_line(arm_pivot, wheel_pt, Color("#607D8B"), 2.5)
	# Hydraulic damper body (upper sleeve) & chrome piston rod (lower)
	var mid_pt: Vector2 = top_pt.lerp(wheel_pt, 0.54)
	draw_line(top_pt, mid_pt, Color("#263238"), 8.5)
	draw_line(mid_pt, wheel_pt, Color("#CFD8DC"), 4.0)
	# Dynamic coil spring (visually compresses with travel!)
	var dir: Vector2 = wheel_pt - top_pt
	var len: float = dir.length()
	if len < 6.0:
		return
	var perp: Vector2 = Vector2(-dir.y, dir.x) / len
	var pts: PackedVector2Array = PackedVector2Array()
	var coils: int = 7
	for i: int in range(coils + 1):
		var t: float = lerpf(0.14, 0.84, float(i) / float(coils))
		var side: float = 0.0 if (i == 0 or i == coils) else (6.5 if i % 2 == 0 else -6.5)
		pts.append(top_pt + dir * t + perp * side)
	draw_polyline(pts, accent_color, 2.5)


func _draw_shaded_hull(pts: PackedVector2Array, base: Color, hi: Color, lo: Color, outline: Color) -> void:
	draw_colored_polygon(pts, base)
	var shadow_pts: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		shadow_pts.append(Vector2(p.x, maxf(p.y, 1.5)))
	draw_colored_polygon(shadow_pts, Color(lo.r, lo.g, lo.b, 0.58))
	if pts.size() >= 4:
		draw_line(pts[1], pts[2], hi, 3.0)
		draw_line(pts[2], pts[3], hi, 3.0)
	var closed: PackedVector2Array = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, outline, 2.8, true)
