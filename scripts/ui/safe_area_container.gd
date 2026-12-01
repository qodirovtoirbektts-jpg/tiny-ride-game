extends MarginContainer

## Dynamically applies DisplayServer.get_display_safe_area() insets scaled to viewport coordinates.

@export var base_padding: int = 16
@export var reserve_top_banner_when_visible: bool = false

var _banner_extra_top: int = 0


func _ready() -> void:
	_pin_full_rect()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if reserve_top_banner_when_visible:
		AdService.banner_visibility_changed.connect(_on_banner_visibility_changed)
	get_viewport().size_changed.connect(update_safe_margins)
	visibility_changed.connect(update_safe_margins)
	update_safe_margins()


func _pin_full_rect() -> void:
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0


func _on_banner_visibility_changed(is_vis: bool) -> void:
	_banner_extra_top = 56 if is_vis else 0
	update_safe_margins()


func update_safe_margins() -> void:
	_pin_full_rect()
	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0:
		vp_size = Vector2(1280.0, 720.0)

	var left_px: float = 0.0
	var top_px: float = 0.0
	var right_px: float = 0.0
	var bottom_px: float = 0.0

	if win_size.x > 0 and win_size.y > 0 and safe_rect.size.x > 0 and safe_rect.size.y > 0:
		var sx: float = vp_size.x / float(win_size.x)
		var sy: float = vp_size.y / float(win_size.y)
		left_px = float(maxi(safe_rect.position.x, 0)) * sx
		top_px = float(maxi(safe_rect.position.y, 0)) * sy
		right_px = float(maxi(win_size.x - (safe_rect.position.x + safe_rect.size.x), 0)) * sx
		bottom_px = float(maxi(win_size.y - (safe_rect.position.y + safe_rect.size.y), 0)) * sy

	add_theme_constant_override("margin_left", maxi(base_padding, int(ceil(left_px))))
	add_theme_constant_override("margin_top", maxi(base_padding, int(ceil(top_px))) + _banner_extra_top)
	add_theme_constant_override("margin_right", maxi(base_padding, int(ceil(right_px))))
	add_theme_constant_override("margin_bottom", maxi(base_padding, int(ceil(bottom_px))))
