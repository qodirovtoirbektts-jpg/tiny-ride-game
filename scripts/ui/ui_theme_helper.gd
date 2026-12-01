extends RefCounted

## Shared StyleBox builders for crisp, high-contrast mobile arcade UI.

static func make_panel_style(bg: Color, border: Color = Color("#263238"), radius: int = 16, border_w: int = 3) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	return sb


static func style_button(btn: Button, bg: Color, text_col: Color = Color.WHITE, radius: int = 14, min_sz: Vector2 = Vector2(64, 64)) -> void:
	btn.custom_minimum_size = min_sz
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color("#90A4AE"))
	btn.add_theme_stylebox_override("normal", make_panel_style(bg, bg.darkened(0.45), radius, 3))
	btn.add_theme_stylebox_override("hover", make_panel_style(bg.lightened(0.10), bg.darkened(0.35), radius, 3))
	btn.add_theme_stylebox_override("pressed", make_panel_style(bg.darkened(0.15), bg.darkened(0.55), radius, 3))
	btn.add_theme_stylebox_override("disabled", make_panel_style(Color("#455A64", 0.7), Color("#263238"), radius, 2))
	btn.focus_mode = Control.FOCUS_NONE


static func style_progress_bar(bar: ProgressBar, fill_col: Color, bg_col: Color = Color("#1A232A")) -> void:
	var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
	bg_sb.bg_color = bg_col
	bg_sb.border_color = Color("#0F151A")
	bg_sb.set_border_width_all(2)
	bg_sb.set_corner_radius_all(8)
	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = fill_col
	fill_sb.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	bar.show_percentage = false
