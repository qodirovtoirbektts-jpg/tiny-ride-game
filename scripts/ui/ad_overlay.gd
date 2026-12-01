extends CanvasLayer

## Top Banner Ad strip (Menu & Game Over only) and Simulated AdMob Overlay when native plugin isn't attached.

const UIThemeHelper: Script = preload("res://scripts/ui/ui_theme_helper.gd")

var _banner_box: PanelContainer
var _sim_overlay: Control
var _sim_title: Label
var _sim_timer_label: Label

var _sim_active: bool = false
var _sim_kind: String = ""
var _sim_time_left: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	_build_ui()
	AdService.banner_visibility_changed.connect(_on_banner_visibility_changed)
	AdService.simulated_ad_requested.connect(_on_simulated_ad_requested)


func _build_ui() -> void:
	_banner_box = PanelContainer.new()
	_banner_box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_banner_box.custom_minimum_size = Vector2(0, 48)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color("#11171D")
	sb.border_color = Color("#37474F")
	sb.border_width_bottom = 2
	_banner_box.add_theme_stylebox_override("panel", sb)
	_banner_box.visible = false
	add_child(_banner_box)

	var b_lbl: Label = Label.new()
	b_lbl.text = "AD BANNER SLOT (MENU / GAME OVER ONLY)"
	b_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b_lbl.add_theme_font_size_override("font_size", 14)
	b_lbl.add_theme_color_override("font_color", Color("#90A4AE"))
	_banner_box.add_child(b_lbl)

	_sim_overlay = Control.new()
	_sim_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sim_overlay.visible = false
	add_child(_sim_overlay)

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.88)
	_sim_overlay.add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sim_overlay.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(420, 220)
	card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#1A232E"), Color("#FFB300"), 18, 4))
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	_sim_title = Label.new()
	_sim_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sim_title.add_theme_font_size_override("font_size", 24)
	_sim_title.add_theme_color_override("font_color", Color("#FFD54F"))
	vbox.add_child(_sim_title)

	_sim_timer_label = Label.new()
	_sim_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sim_timer_label.add_theme_font_size_override("font_size", 18)
	_sim_timer_label.add_theme_color_override("font_color", Color("#ECEFF1"))
	vbox.add_child(_sim_timer_label)


func _on_banner_visibility_changed(is_vis: bool) -> void:
	_banner_box.visible = is_vis


func _on_simulated_ad_requested(ad_kind: String, duration_sec: float) -> void:
	_sim_active = true
	_sim_kind = ad_kind
	_sim_time_left = duration_sec
	_sim_title.text = ad_kind
	_sim_timer_label.text = "Playing AdMob Preview... %.1fs" % _sim_time_left
	_sim_overlay.visible = true


func _process(delta: float) -> void:
	if not _sim_active:
		return
	_sim_time_left -= delta
	if _sim_time_left > 0.0:
		_sim_timer_label.text = "Playing AdMob Preview... %.1fs" % _sim_time_left
	else:
		_sim_active = false
		_sim_overlay.visible = false
		AdService.complete_simulated_ad(_sim_kind, true)
