extends Node2D

## Open-top driver renderer with G-force head bobbing and visceral neck-snap crash animation.

var seat_offset: Vector2 = Vector2(-6.0, -18.0)
var accent_color: Color = Color("#FFD54F")
var suit_color: Color = Color("#1E88E5")
var head_bob_y: float = 0.0
var head_tilt: float = 0.0
var neck_broken: bool = false
var _snap_progress: float = 0.0
var _snap_dir: float = 1.0


func configure(p_seat: Vector2, p_suit: Color, p_accent: Color) -> void:
	seat_offset = p_seat
	suit_color = p_suit
	accent_color = p_accent
	reset_driver()


func reset_driver() -> void:
	neck_broken = false
	_snap_progress = 0.0
	head_bob_y = 0.0
	head_tilt = 0.0
	queue_redraw()


func trigger_neck_snap(dir_sign: float = 1.0) -> void:
	if neck_broken:
		return
	neck_broken = true
	_snap_dir = -1.0 if dir_sign < 0.0 else 1.0
	_snap_progress = 0.01
	queue_redraw()


func update_dynamics(delta: float, vert_g: float, pitch_vel: float) -> void:
	if neck_broken:
		if _snap_progress < 1.0:
			_snap_progress = minf(_snap_progress + delta * 8.5, 1.0)
			queue_redraw()
		return
	var target_bob: float = clampf(vert_g * 0.008, -4.5, 5.5)
	var target_tilt: float = clampf(-pitch_vel * 0.055, -0.26, 0.26)
	head_bob_y = lerpf(head_bob_y, target_bob, clampf(delta * 14.0, 0.0, 1.0))
	head_tilt = lerpf(head_tilt, target_tilt, clampf(delta * 12.0, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	var base: Vector2 = seat_offset
	var outline: Color = Color("#15191D")

	# Racing seat headrest & torso inside open cabin
	draw_rect(Rect2(base.x - 11.0, base.y - 16.0, 8.0, 22.0), Color("#263238"))
	var torso: PackedVector2Array = PackedVector2Array([
		Vector2(base.x - 7.0, base.y + 8.0),
		Vector2(base.x - 8.0, base.y - 10.0),
		Vector2(base.x + 8.0, base.y - 10.0),
		Vector2(base.x + 10.0, base.y + 8.0),
	])
	draw_colored_polygon(torso, suit_color)
	draw_line(Vector2(base.x - 4.0, base.y - 9.0), Vector2(base.x + 4.0, base.y + 5.0), accent_color, 3.0)

	# Driver arms gripping steering wheel ahead
	var elbow: Vector2 = base + Vector2(9.0, -4.0)
	var hands: Vector2 = base + Vector2(21.0, -8.0)
	draw_line(base + Vector2(3.0, -7.0), elbow, suit_color.darkened(0.15), 5.0)
	draw_line(elbow, hands, suit_color, 4.5)
	draw_circle(hands, 3.2, Color("#ECEFF1"))

	# Neck joint connecting shoulders to protruding head
	var neck_base: Vector2 = base + Vector2(0.0, -10.0)
	var head_center: Vector2 = base + Vector2(1.0, -23.0 + head_bob_y)
	var draw_angle: float = head_tilt

	if neck_broken:
		var t: float = ease(_snap_progress, 0.35)
		head_center = base + Vector2(lerpf(1.0, 9.0 * _snap_dir, t), lerpf(-23.0, -11.0, t))
		draw_angle = lerpf(head_tilt, 1.95 * _snap_dir, t)
		# Snapped neck shock lines & red bruise glow
		draw_circle(neck_base + Vector2(0.0, -3.0), 7.5 * t, Color(0.95, 0.15, 0.15, 0.45))
		draw_line(neck_base, head_center, Color("#FF8A80"), 4.2)
		var spark_c: Vector2 = neck_base + Vector2(3.0 * _snap_dir, -5.0)
		for sp_i: int in range(5):
			var sa: float = (TAU / 5.0) * float(sp_i) + 0.3
			draw_line(spark_c + Vector2.from_angle(sa) * 5.0, spark_c + Vector2.from_angle(sa) * 14.0, Color("#FFEB3B"), 2.2)
	else:
		draw_line(neck_base, head_center + Vector2(0.0, 8.0), Color("#F5CBA7"), 5.5)

	# Protruding head + open-face/full-face racing helmet
	draw_set_transform(head_center, draw_angle, Vector2.ONE)
	draw_circle(Vector2.ZERO, 12.5, Color("#ECEFF1"))
	draw_arc(Vector2.ZERO, 12.5, -PI * 0.9, PI * 0.35, 20, accent_color, 3.5)
	draw_arc(Vector2.ZERO, 12.5, 0.0, TAU, 24, outline, 2.2)
	# Racing stripe over helmet crown
	draw_arc(Vector2.ZERO, 9.0, -PI * 0.85, -PI * 0.15, 14, suit_color, 3.0)

	# Face & visor window protruding forward
	var visor: Rect2 = Rect2(1.5, -5.5, 10.5, 8.5)
	draw_rect(visor, Color("#FFE0BD") if neck_broken else Color("#1565C0"))
	draw_rect(visor, outline, false, 1.6)
	if neck_broken:
		# Cracked visor lines + dead X eyes + grimace
		draw_line(Vector2(3.5, -3.5), Vector2(6.5, -0.5), Color("#B71C1C"), 1.8)
		draw_line(Vector2(6.5, -3.5), Vector2(3.5, -0.5), Color("#B71C1C"), 1.8)
		draw_line(Vector2(8.0, -3.5), Vector2(10.8, -0.5), Color("#B71C1C"), 1.8)
		draw_line(Vector2(10.8, -3.5), Vector2(8.0, -0.5), Color("#B71C1C"), 1.8)
		draw_line(Vector2(2.0, -5.0), Vector2(11.5, 2.0), Color(1, 1, 1, 0.85), 1.4)
		draw_line(Vector2(4.0, 2.0), Vector2(9.5, 1.0), Color("#7F0000"), 1.8)
	else:
		draw_line(Vector2(3.5, -3.5), Vector2(10.0, -3.5), Color(0.7, 0.92, 1.0, 0.75), 2.0)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
