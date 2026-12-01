extends Control

## Multitouch TouchScreenButton (passby_press=true) + mouse-friendly arcade pedal (180x160, scales to 0.92).

signal pedal_state_changed(is_pressed: bool)

@export var pedal_label: String = "GAS"
@export var base_color: Color = Color("#2E7D32")
@export var accent_color: Color = Color("#66BB6A")

var is_pressed: bool = false
var _touch_btn: TouchScreenButton
var _touch_shape: RectangleShape2D
var _touch_pressed: bool = false
var _mouse_pressed: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(180.0, 160.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_touch_btn = TouchScreenButton.new()
	_touch_btn.passby_press = true
	_touch_btn.visibility_mode = TouchScreenButton.VISIBILITY_ALWAYS
	_touch_shape = RectangleShape2D.new()
	_touch_shape.size = Vector2(180.0, 160.0)
	_touch_btn.shape = _touch_shape
	_touch_btn.pressed.connect(_on_touch_btn_pressed)
	_touch_btn.released.connect(_on_touch_btn_released)
	add_child(_touch_btn)
	resized.connect(_update_layout)
	visibility_changed.connect(func() -> void:
		if not visible:
			reset_pedal()
	)
	_update_layout()


func _update_layout() -> void:
	var eff: Vector2 = Vector2(maxf(size.x, 180.0), maxf(size.y, 160.0))
	if _touch_btn != null and _touch_shape != null:
		_touch_shape.size = eff
		_touch_btn.position = eff * 0.5


func reset_pedal() -> void:
	_touch_pressed = false
	_mouse_pressed = false
	_refresh_pressed()


func _on_touch_btn_pressed() -> void:
	_touch_pressed = true
	_refresh_pressed()


func _on_touch_btn_released() -> void:
	_touch_pressed = false
	_refresh_pressed()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.device != InputEvent.DEVICE_ID_EMULATION:
			_mouse_pressed = mb.pressed
			_refresh_pressed()
			accept_event()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.device != InputEvent.DEVICE_ID_EMULATION and not mb.pressed and _mouse_pressed:
			_mouse_pressed = false
			_refresh_pressed()


func _refresh_pressed() -> void:
	var next_val: bool = _touch_pressed or _mouse_pressed
	if is_pressed == next_val:
		return
	is_pressed = next_val
	queue_redraw()
	pedal_state_changed.emit(is_pressed)


func _draw() -> void:
	if is_pressed:
		draw_set_transform(size * 0.5, 0.0, Vector2(0.92, 0.92))
	var r: Rect2 = Rect2(-size * 0.5 if is_pressed else Vector2.ZERO, size)
	var col: Color = base_color.darkened(0.16) if is_pressed else base_color
	var rim: Color = accent_color if is_pressed else base_color.darkened(0.45)

	draw_rect(r, Color(0, 0, 0, 0.35), true)
	var inner: Rect2 = r.grow(-4.0)
	draw_rect(inner, col, true)
	draw_rect(inner, rim, false, 4.0)

	for i: int in range(4):
		var y: float = lerpf(r.position.y + 26.0, r.position.y + size.y - 52.0, float(i) / 3.0)
		draw_line(Vector2(r.position.x + 24.0, y), Vector2(r.position.x + size.x - 24.0, y), Color(1, 1, 1, 0.18), 6.0)

	var font: Font = ThemeDB.fallback_font
	if font != null:
		draw_string(font, Vector2(r.position.x, r.position.y + size.y - 20.0), pedal_label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Color.WHITE)
	if is_pressed:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
