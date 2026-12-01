extends CanvasLayer

## Smooth biome-tinted parallax sky, sun, clouds, and mountain silhouettes.

var _sky_top: Color = Color("#1E88E5")
var _sky_bottom: Color = Color("#B3E5FC")
var _hill_far: Color = Color("#66BB6A")
var _hill_near: Color = Color("#388E3C")

var _target_sky_top: Color = _sky_top
var _target_sky_bottom: Color = _sky_bottom
var _target_hill_far: Color = _hill_far
var _target_hill_near: Color = _hill_near

var _scroll_x: float = 0.0
var _canvas: Control


func _ready() -> void:
	layer = -10
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_canvas_draw)
	add_child(_canvas)


func set_biome(biome_data: Dictionary) -> void:
	_target_sky_top = biome_data.get("sky_top", Color("#1E88E5")) as Color
	_target_sky_bottom = biome_data.get("sky_bottom", Color("#B3E5FC")) as Color
	_target_hill_far = biome_data.get("hill_color_far", Color("#66BB6A")) as Color
	_target_hill_near = biome_data.get("hill_color_near", Color("#388E3C")) as Color


func update_scroll(world_x: float, delta: float) -> void:
	_scroll_x = world_x
	var t: float = clampf(delta * 2.5, 0.0, 1.0)
	_sky_top = _sky_top.lerp(_target_sky_top, t)
	_sky_bottom = _sky_bottom.lerp(_target_sky_bottom, t)
	_hill_far = _hill_far.lerp(_target_hill_far, t)
	_hill_near = _hill_near.lerp(_target_hill_near, t)
	_canvas.queue_redraw()


func _on_canvas_draw() -> void:
	var sz: Vector2 = _canvas.size
	if sz.x <= 0.0 or sz.y <= 0.0:
		return

	# Sky gradient bands
	var bands: int = 8
	for i: int in range(bands):
		var u0: float = float(i) / float(bands)
		var u1: float = float(i + 1) / float(bands)
		var c: Color = _sky_top.lerp(_sky_bottom, (u0 + u1) * 0.5)
		_canvas.draw_rect(Rect2(0.0, sz.y * u0, sz.x, sz.y * (u1 - u0) + 2.0), c)

	# Sun
	_canvas.draw_circle(Vector2(sz.x * 0.82, sz.y * 0.22), 54.0, Color(1.0, 0.97, 0.8, 0.25))
	_canvas.draw_circle(Vector2(sz.x * 0.82, sz.y * 0.22), 36.0, Color(1.0, 0.95, 0.72, 0.88))

	# Clouds
	for c_i: int in range(5):
		var cx: float = fmod(float(c_i) * 320.0 - _scroll_x * 0.04, sz.x + 260.0)
		if cx < -140.0:
			cx += sz.x + 260.0
		var cy: float = sz.y * (0.14 + float(c_i % 3) * 0.08)
		_canvas.draw_circle(Vector2(cx, cy), 26.0, Color(1, 1, 1, 0.72))
		_canvas.draw_circle(Vector2(cx + 24.0, cy - 8.0), 30.0, Color(1, 1, 1, 0.78))
		_canvas.draw_circle(Vector2(cx + 50.0, cy), 24.0, Color(1, 1, 1, 0.72))

	# Distant parallax ridges
	_draw_ridge_layer(sz, _scroll_x * 0.08, sz.y * 0.64, 72.0, 0.0055, _hill_far)
	_draw_ridge_layer(sz, _scroll_x * 0.16, sz.y * 0.76, 56.0, 0.0085, _hill_near)


func _draw_ridge_layer(sz: Vector2, offset_x: float, base_y: float, amp: float, freq: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	var step: float = 40.0
	var x: float = 0.0
	while x <= sz.x + step:
		var y: float = base_y + sin((x + offset_x) * freq) * amp + cos((x + offset_x) * freq * 1.9) * amp * 0.4
		pts.append(Vector2(x, y))
		x += step
	pts.append(Vector2(sz.x + step, sz.y))
	pts.append(Vector2(0.0, sz.y))
	_canvas.draw_colored_polygon(pts, col)
