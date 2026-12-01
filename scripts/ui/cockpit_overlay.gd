extends CanvasLayer

## First-person interior cockpit overlay showing vehicle hood, steering wheel, gauges, and windshield track view.

var _canvas: Control
var _vehicle: Node2D = null
var _primary_color: Color = Color("#FF7043")
var _accent_color: Color = Color("#FFD54F")
var _steer_angle: float = 0.0
var _hood_bounce_y: float = 0.0
var _speed_kmh: float = 0.0
var _rpm_ratio: float = 0.0
var _crashed: bool = false


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)
	GameManager.camera_mode_changed.connect(func(_m: int) -> void: _refresh_visibility())
	GameManager.state_changed.connect(func(_n: int, _p: int) -> void: _refresh_visibility())
	_refresh_visibility()


func set_vehicle(v: Node2D) -> void:
	_vehicle = v
	_crashed = false
	if v != null and is_instance_valid(v):
		var st: Dictionary = v.get("stats") as Dictionary
		_primary_color = st.get("primary_color", Color("#FF7043")) as Color
		_accent_color = st.get("accent_color", Color("#FFD54F")) as Color
	_refresh_visibility()


func _refresh_visibility() -> void:
	var st: int = int(GameManager.current_state)
	var in_race: bool = st == GameManager.State.COUNTDOWN or st == GameManager.State.PLAYING or st == GameManager.State.PAUSED or st == GameManager.State.GAME_OVER
	visible = in_race and GameManager.camera_mode == GameManager.CameraMode.COCKPIT_INTERIOR
	if visible and _canvas != null:
		_canvas.queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	var target_steer: float = 0.0
	if _vehicle != null and is_instance_valid(_vehicle):
		var ch: RigidBody2D = _vehicle.get_node_or_null("Chassis") as RigidBody2D
		if ch != null:
			var max_sp: float = maxf(float(_vehicle.call("get_max_speed")), 100.0)
			var spd: float = ch.linear_velocity.length()
			_speed_kmh = clampf(spd / 11.5, 0.0, 220.0)
			_rpm_ratio = clampf(spd / max_sp, 0.0, 1.0)
			_hood_bounce_y = clampf(ch.linear_velocity.y * 0.028, -14.0, 18.0)
			target_steer = clampf(ch.angular_velocity * 0.35 + (0.45 if GameManager.is_gas_pressed else (-0.45 if GameManager.is_brake_pressed else 0.0)), -0.9, 0.9)
		_crashed = bool(_vehicle.get("_is_crashed"))
	_steer_angle = lerpf(_steer_angle, target_steer, clampf(delta * 9.0, 0.0, 1.0))
	_canvas.queue_redraw()


func _on_draw() -> void:
	var sz: Vector2 = _canvas.size
	if sz.x <= 0.0 or sz.y <= 0.0:
		return

	# Sun visor strip & sloped left/right windshield A-pillars (center keeps real track completely clear!)
	_canvas.draw_rect(Rect2(0.0, 0.0, sz.x, 34.0), Color(0.06, 0.08, 0.11, 0.88))
	var left_pillar: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(88, 0), Vector2(44, sz.y * 0.78), Vector2(0, sz.y * 0.78)])
	var right_pillar: PackedVector2Array = PackedVector2Array([Vector2(sz.x - 88, 0), Vector2(sz.x, 0), Vector2(sz.x, sz.y * 0.78), Vector2(sz.x - 44, sz.y * 0.78)])
	_canvas.draw_colored_polygon(left_pillar, Color("#12171D"))
	_canvas.draw_colored_polygon(right_pillar, Color("#12171D"))

	# Subtle windshield glass reflections & top rearview mirror
	_canvas.draw_line(Vector2(sz.x * 0.14, 42.0), Vector2(sz.x * 0.09, sz.y * 0.45), Color(0.85, 0.96, 1.0, 0.08), 10.0)
	_canvas.draw_line(Vector2(sz.x * 0.86, 46.0), Vector2(sz.x * 0.90, sz.y * 0.40), Color(0.85, 0.96, 1.0, 0.07), 8.0)
	var mir: Rect2 = Rect2(sz.x * 0.5 - 76.0, 12.0, 152.0, 32.0)
	_canvas.draw_rect(mir, Color("#1E2832"))
	_canvas.draw_rect(mir.grow(-4.0), Color("#4FC3F7", 0.35))
	_canvas.draw_rect(mir, Color("#0A0D10"), false, 3.0)

	# Front hood (kapot) peeking below clear windshield above the road horizon
	var hood_y: float = sz.y * 0.71 + _hood_bounce_y
	var hood_poly: PackedVector2Array = PackedVector2Array([
		Vector2(sz.x * 0.18, sz.y * 0.84), Vector2(sz.x * 0.30, hood_y),
		Vector2(sz.x * 0.70, hood_y), Vector2(sz.x * 0.82, sz.y * 0.84),
	])
	_canvas.draw_colored_polygon(hood_poly, _primary_color)
	var stripe: PackedVector2Array = PackedVector2Array([
		Vector2(sz.x * 0.46, sz.y * 0.84), Vector2(sz.x * 0.475, hood_y),
		Vector2(sz.x * 0.525, hood_y), Vector2(sz.x * 0.54, sz.y * 0.84),
	])
	_canvas.draw_colored_polygon(stripe, _accent_color)
	_canvas.draw_line(Vector2(sz.x * 0.30, hood_y), Vector2(sz.x * 0.70, hood_y), _primary_color.lightened(0.35), 4.0)

	# Lower dashboard console
	_canvas.draw_rect(Rect2(0.0, sz.y * 0.80, sz.x, sz.y * 0.20), Color("#151B22"))
	_canvas.draw_line(Vector2(0.0, sz.y * 0.80), Vector2(sz.x, sz.y * 0.80), Color("#37474F"), 4.0)

	# Live rotating Steering Wheel (center-left) & instrument gauges (center)
	_draw_steering_wheel(Vector2(sz.x * 0.34, sz.y * 0.87), 86.0)
	_draw_gauges(Vector2(sz.x * 0.56, sz.y * 0.89))

	if _crashed:
		_draw_windshield_crack(sz)


func _draw_steering_wheel(center: Vector2, rad: float) -> void:
	_canvas.draw_set_transform(center, _steer_angle, Vector2.ONE)
	_canvas.draw_arc(Vector2.ZERO, rad, 0.0, TAU, 36, Color("#263238"), 15.0)
	_canvas.draw_arc(Vector2.ZERO, rad, -PI * 0.65, -PI * 0.35, 12, _accent_color, 8.0)
	_canvas.draw_line(Vector2(-rad + 6, 0), Vector2(rad - 6, 0), Color("#455A64"), 10.0)
	_canvas.draw_line(Vector2.ZERO, Vector2(0, rad - 6), Color("#455A64"), 10.0)
	_canvas.draw_circle(Vector2.ZERO, 22.0, Color("#1C242B"))
	_canvas.draw_circle(Vector2.ZERO, 10.0, _accent_color)
	# Gloved hands gripping 9 and 3 o'clock
	_canvas.draw_circle(Vector2(-rad + 2, -6), 12.0, Color("#37474F"))
	_canvas.draw_circle(Vector2(rad - 2, -6), 12.0, Color("#37474F"))
	_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_gauges(center: Vector2) -> void:
	for g_idx: int in range(2):
		var gc: Vector2 = center + Vector2(float(g_idx) * 116.0 - 44.0, 0.0)
		var val: float = _speed_kmh / 180.0 if g_idx == 0 else _rpm_ratio
		_canvas.draw_circle(gc, 42.0, Color("#0E1318"))
		_canvas.draw_arc(gc, 42.0, 0.0, TAU, 28, Color("#546E7A"), 3.0)
		_canvas.draw_arc(gc, 34.0, PI * 0.75, PI * 2.25, 22, Color("#4FC3F7") if g_idx == 0 else Color("#FF7043"), 4.0)
		var ang: float = lerpf(PI * 0.75, PI * 2.25, clampf(val, 0.0, 1.0))
		_canvas.draw_line(gc, gc + Vector2.from_angle(ang) * 30.0, Color("#FF5252"), 3.2)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		_canvas.draw_string(font, center + Vector2(-72.0, 28.0), "%d KM/H" % roundi(_speed_kmh), HORIZONTAL_ALIGNMENT_CENTER, 72.0, 13, Color("#E0F7FA"))
		_canvas.draw_string(font, center + Vector2(46.0, 28.0), "RPM", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 13, Color("#FFAB91"))


func _draw_windshield_crack(sz: Vector2) -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.85, 0.08, 0.08, 0.25))
	var origin: Vector2 = Vector2(sz.x * 0.44, sz.y * 0.36)
	for i: int in range(8):
		var a: float = (TAU / 8.0) * float(i) + 0.15
		_canvas.draw_line(origin, origin + Vector2.from_angle(a) * 260.0, Color(0.95, 0.98, 1.0, 0.75), 2.5)
	_canvas.draw_arc(origin, 54.0, 0.0, TAU, 24, Color(1, 1, 1, 0.6), 2.0)
	_canvas.draw_arc(origin, 118.0, 0.2, TAU - 0.3, 28, Color(1, 1, 1, 0.5), 1.8)
