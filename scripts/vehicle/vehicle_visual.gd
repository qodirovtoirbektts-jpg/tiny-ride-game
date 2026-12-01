extends Node2D

## Procedural 2.5D-styled shaded vector renderer for all 5 vehicle models plus live suspension arms.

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
	var dark_body: Color = primary_color.darkened(0.32)
	var highlight_body: Color = primary_color.lightened(0.24)
	var outline: Color = Color("#1A1F24")

	# Suspension struts drawn in chassis local space directly to live wheel centers
	_draw_strut(Vector2(-hw * 0.62, 0.0), rear_wheel_local)
	_draw_strut(Vector2(hw * 0.62, 0.0), front_wheel_local)

	# Exhaust pipe + subtle glow if nitro active
	draw_rect(Rect2(-hw - 10.0, hh * 0.15, 14.0, 7.0), Color("#37474F"))
	if nitro_active:
		var flame: PackedVector2Array = PackedVector2Array([
			Vector2(-hw - 10.0, hh * 0.12),
			Vector2(-hw - 42.0, hh * 0.30),
			Vector2(-hw - 10.0, hh * 0.48),
		])
		draw_colored_polygon(flame, Color("#29B6F6"))
		var core: PackedVector2Array = PackedVector2Array([
			Vector2(-hw - 10.0, hh * 0.20),
			Vector2(-hw - 28.0, hh * 0.30),
			Vector2(-hw - 10.0, hh * 0.40),
		])
		draw_colored_polygon(core, Color("#E1F5FE"))

	# Model-specific silhouette & cabin
	match vehicle_id:
		"rally":
			var body_pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw, hh),
				Vector2(-hw - 4.0, -hh * 0.3),
				Vector2(-hw * 0.55, -hh * 1.35),
				Vector2(hw * 0.20, -hh * 1.35),
				Vector2(hw * 0.80, -hh * 0.35),
				Vector2(hw + 4.0, hh * 0.4),
				Vector2(hw - 4.0, hh),
			])
			_draw_shaded_hull(body_pts, primary_color, highlight_body, dark_body, outline)
			# Rear wing
			draw_colored_polygon(PackedVector2Array([
				Vector2(-hw - 8.0, -hh * 1.15),
				Vector2(-hw * 0.72, -hh * 1.15),
				Vector2(-hw * 0.65, -hh * 0.65),
				Vector2(-hw - 2.0, -hh * 0.65),
			]), accent_color)
			_draw_window(PackedVector2Array([
				Vector2(-hw * 0.46, -hh * 1.12),
				Vector2(hw * 0.16, -hh * 1.12),
				Vector2(hw * 0.62, -hh * 0.35),
				Vector2(-hw * 0.52, -hh * 0.35),
			]))
		"monster":
			var body_pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw, hh * 0.85),
				Vector2(-hw, -hh * 0.45),
				Vector2(-hw * 0.45, -hh * 0.45),
				Vector2(-hw * 0.30, -hh * 1.35),
				Vector2(hw * 0.38, -hh * 1.35),
				Vector2(hw * 0.62, -hh * 0.45),
				Vector2(hw + 4.0, -hh * 0.35),
				Vector2(hw, hh * 0.85),
			])
			_draw_shaded_hull(body_pts, primary_color, highlight_body, dark_body, outline)
			_draw_window(PackedVector2Array([
				Vector2(-hw * 0.24, -hh * 1.15),
				Vector2(hw * 0.32, -hh * 1.15),
				Vector2(hw * 0.50, -hh * 0.45),
				Vector2(-hw * 0.28, -hh * 0.45),
			]))
			draw_rect(Rect2(-hw * 0.85, -hh * 0.15, hw * 1.7, 7.0), accent_color)
		"cyber":
			var body_pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw + 6.0, hh),
				Vector2(-hw, 0.0),
				Vector2(-hw * 0.48, -hh * 1.25),
				Vector2(hw * 0.15, -hh * 1.35),
				Vector2(hw, -hh * 0.15),
				Vector2(hw - 6.0, hh),
			])
			_draw_shaded_hull(body_pts, primary_color, highlight_body, dark_body, outline)
			draw_line(Vector2(-hw * 0.9, 0.0), Vector2(hw * 0.9, -hh * 0.1), accent_color, 3.0)
			_draw_window(PackedVector2Array([
				Vector2(-hw * 0.38, -hh * 1.05),
				Vector2(hw * 0.12, -hh * 1.12),
				Vector2(hw * 0.68, -hh * 0.20),
				Vector2(-hw * 0.42, -hh * 0.20),
			]))
		"formula":
			var body_pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw, hh),
				Vector2(-hw - 8.0, -hh * 0.45),
				Vector2(-hw * 0.4, -hh * 0.55),
				Vector2(-hw * 0.15, -hh * 1.25),
				Vector2(hw * 0.25, -hh * 0.80),
				Vector2(hw + 10.0, hh * 0.20),
				Vector2(hw + 6.0, hh),
			])
			_draw_shaded_hull(body_pts, primary_color, highlight_body, dark_body, outline)
			# Front & rear aero wings
			draw_rect(Rect2(-hw - 12.0, -hh * 1.25, 18.0, 6.0), accent_color)
			draw_rect(Rect2(hw - 2.0, hh * 0.35, 16.0, 5.0), accent_color)
			# Driver helmet
			draw_circle(Vector2(-2.0, -hh * 0.85), 9.0, Color("#FFFFFF"))
			draw_arc(Vector2(-2.0, -hh * 0.85), 9.0, 0.0, TAU, 18, outline, 2.0)
			draw_rect(Rect2(0.0, -hh * 1.0, 7.0, 5.0), Color("#1565C0"))
		_:
			# Starter Buggy: tubular roll cage + punchy offroad chassis
			var body_pts: PackedVector2Array = PackedVector2Array([
				Vector2(-hw + 4.0, hh),
				Vector2(-hw, -hh * 0.35),
				Vector2(-hw * 0.35, -hh * 0.45),
				Vector2(hw * 0.45, -hh * 0.45),
				Vector2(hw, hh * 0.15),
				Vector2(hw - 6.0, hh),
			])
			_draw_shaded_hull(body_pts, primary_color, highlight_body, dark_body, outline)
			# Roll cage bars
			var cage: PackedVector2Array = PackedVector2Array([
				Vector2(-hw * 0.52, -hh * 0.40),
				Vector2(-hw * 0.28, -hh * 1.45),
				Vector2(hw * 0.24, -hh * 1.45),
				Vector2(hw * 0.52, -hh * 0.40),
			])
			draw_polyline(cage, Color("#263238"), 5.0, true)
			draw_polyline(cage, accent_color, 2.2, true)
			# Helmet inside roll cage
			draw_circle(Vector2(-4.0, -hh * 0.90), 9.5, Color("#ECEFF1"))
			draw_arc(Vector2(-4.0, -hh * 0.90), 9.5, 0.0, TAU, 18, outline, 2.0)
			draw_rect(Rect2(-2.0, -hh * 1.05, 8.0, 5.5), Color("#212121"))

	# Headlight at front nose
	draw_circle(Vector2(hw - 4.0, -hh * 0.05), 5.0, Color("#FFF59D"))
	draw_arc(Vector2(hw - 4.0, -hh * 0.05), 5.0, 0.0, TAU, 14, outline, 1.5)


func _draw_strut(top_pt: Vector2, wheel_pt: Vector2) -> void:
	draw_line(top_pt, wheel_pt, Color("#37474F"), 7.0)
	draw_line(top_pt, wheel_pt, Color("#B0BEC5"), 3.0)
	# Coil spring zig-zag visual
	var dir: Vector2 = wheel_pt - top_pt
	var len: float = dir.length()
	if len < 4.0:
		return
	var u: Vector2 = dir / len
	var perp: Vector2 = Vector2(-u.y, u.x)
	var pts: PackedVector2Array = PackedVector2Array()
	var coils: int = 6
	for i: int in range(coils + 1):
		var t: float = lerpf(0.18, 0.82, float(i) / float(coils))
		var side: float = 0.0 if (i == 0 or i == coils) else (5.5 if i % 2 == 0 else -5.5)
		pts.append(top_pt + dir * t + perp * side)
	draw_polyline(pts, accent_color, 2.2)


func _draw_shaded_hull(pts: PackedVector2Array, base: Color, hi: Color, lo: Color, outline: Color) -> void:
	draw_colored_polygon(pts, base)
	# Lower shadow band
	var shadow_pts: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		shadow_pts.append(Vector2(p.x, maxf(p.y, 2.0)))
	draw_colored_polygon(shadow_pts, Color(lo.r, lo.g, lo.b, 0.55))
	# Top bevel highlight strip
	if pts.size() >= 4:
		draw_line(pts[1], pts[2], hi, 3.0)
		draw_line(pts[2], pts[3], hi, 3.0)
	var closed: PackedVector2Array = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, outline, 2.8, true)


func _draw_window(pts: PackedVector2Array) -> void:
	draw_colored_polygon(pts, Color("#81D4FA", 0.92))
	var closed: PackedVector2Array = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, Color("#1A1F24"), 2.0, true)
