extends RefCounted

## Builds GameplayHUD layout widgets and returns a dictionary of typed references.

const SafeAreaScript: Script = preload("res://scripts/ui/safe_area_container.gd")
const PedalScript: Script = preload("res://scripts/ui/pedal_control.gd")
const UIThemeHelper: Script = preload("res://scripts/ui/ui_theme_helper.gd")


static func build(owner: Control) -> Dictionary:
	var refs: Dictionary = {}
	var safe: MarginContainer = MarginContainer.new()
	safe.set_script(SafeAreaScript)
	safe.set("reserve_top_banner_when_visible", false)
	owner.add_child(safe)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(root_vbox)

	_build_top_hud(root_vbox, refs)
	_build_center_overlays(root_vbox, refs)
	_build_pedals(root_vbox, refs)
	return refs


static func _build_top_hud(root_vbox: VBoxContainer, refs: Dictionary) -> void:
	var top_hbox: HBoxContainer = HBoxContainer.new()
	top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hbox.add_theme_constant_override("separation", 12)
	root_vbox.add_child(top_hbox)

	var left_panel: PanelContainer = PanelContainer.new()
	left_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.08, 0.13, 0.19, 0.85), Color("#37474F"), 14, 2))
	top_hbox.add_child(left_panel)

	var left_vbox: VBoxContainer = VBoxContainer.new()
	left_vbox.add_theme_constant_override("separation", 6)
	left_panel.add_child(left_vbox)

	var fuel_row: HBoxContainer = HBoxContainer.new()
	fuel_row.add_theme_constant_override("separation", 8)
	left_vbox.add_child(fuel_row)

	var fuel_tag: Label = Label.new()
	fuel_tag.text = "FUEL"
	fuel_tag.add_theme_font_size_override("font_size", 15)
	fuel_tag.add_theme_color_override("font_color", Color("#FFCA28"))
	fuel_row.add_child(fuel_tag)

	var fuel_bar: ProgressBar = ProgressBar.new()
	fuel_bar.custom_minimum_size = Vector2(180, 20)
	fuel_bar.max_value = 100.0
	fuel_bar.value = 100.0
	fuel_bar.show_percentage = false
	var bg_sb: StyleBoxFlat = StyleBoxFlat.new()
	bg_sb.bg_color = Color("#1A232A")
	bg_sb.set_corner_radius_all(8)
	var fill_sb: StyleBoxFlat = StyleBoxFlat.new()
	fill_sb.bg_color = Color("#43A047")
	fill_sb.set_corner_radius_all(7)
	fuel_bar.add_theme_stylebox_override("background", bg_sb)
	fuel_bar.add_theme_stylebox_override("fill", fill_sb)
	fuel_row.add_child(fuel_bar)
	refs["fuel_bar"] = fuel_bar
	refs["fuel_fill_style"] = fill_sb

	var fuel_pct: Label = Label.new()
	fuel_pct.text = "100%"
	fuel_pct.custom_minimum_size = Vector2(46, 0)
	fuel_pct.add_theme_font_size_override("font_size", 15)
	fuel_row.add_child(fuel_pct)
	refs["fuel_pct_label"] = fuel_pct

	var stats_row: HBoxContainer = HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 16)
	left_vbox.add_child(stats_row)

	var coins_lbl: Label = Label.new()
	coins_lbl.text = "COINS: 0"
	coins_lbl.add_theme_font_size_override("font_size", 17)
	coins_lbl.add_theme_color_override("font_color", Color("#FFD54F"))
	stats_row.add_child(coins_lbl)
	refs["coins_label"] = coins_lbl

	var score_lbl: Label = Label.new()
	score_lbl.text = "SCORE: 0"
	score_lbl.add_theme_font_size_override("font_size", 17)
	score_lbl.add_theme_color_override("font_color", Color("#81D4FA"))
	stats_row.add_child(score_lbl)
	refs["score_label"] = score_lbl

	var sp_l: Control = Control.new()
	sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hbox.add_child(sp_l)

	var dist_panel: PanelContainer = PanelContainer.new()
	dist_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.08, 0.13, 0.19, 0.85), Color("#37474F"), 14, 2))
	top_hbox.add_child(dist_panel)

	var dist_vbox: VBoxContainer = VBoxContainer.new()
	dist_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	dist_panel.add_child(dist_vbox)

	var dist_lbl: Label = Label.new()
	dist_lbl.text = "0 m"
	dist_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dist_lbl.add_theme_font_size_override("font_size", 28)
	dist_vbox.add_child(dist_lbl)
	refs["distance_label"] = dist_lbl

	var sub_hbox: HBoxContainer = HBoxContainer.new()
	sub_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_hbox.add_theme_constant_override("separation", 12)
	dist_vbox.add_child(sub_hbox)

	var best_lbl: Label = Label.new()
	best_lbl.text = "BEST: 0 m"
	best_lbl.add_theme_font_size_override("font_size", 14)
	best_lbl.add_theme_color_override("font_color", Color("#FFD54F"))
	sub_hbox.add_child(best_lbl)
	refs["best_label"] = best_lbl

	var biome_lbl: Label = Label.new()
	biome_lbl.text = "Green Valley"
	biome_lbl.add_theme_font_size_override("font_size", 14)
	biome_lbl.add_theme_color_override("font_color", Color("#A5D6A7"))
	sub_hbox.add_child(biome_lbl)
	refs["biome_label"] = biome_lbl

	var sp_r: Control = Control.new()
	sp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_hbox.add_child(sp_r)

	var cam_btn: Button = Button.new()
	cam_btn.text = "CAM\nTASHQI"
	cam_btn.add_theme_font_size_override("font_size", 13)
	UIThemeHelper.style_button(cam_btn, Color("#1565C0"), Color.WHITE, 14, Vector2(76, 68))
	top_hbox.add_child(cam_btn)
	refs["cam_btn"] = cam_btn

	var pause_btn: Button = Button.new()
	pause_btn.text = "||"
	pause_btn.add_theme_font_size_override("font_size", 22)
	UIThemeHelper.style_button(pause_btn, Color("#37474F"), Color.WHITE, 14, Vector2(68, 68))
	top_hbox.add_child(pause_btn)
	refs["pause_btn"] = pause_btn


static func _build_center_overlays(root_vbox: VBoxContainer, refs: Dictionary) -> void:
	var mid_vbox: VBoxContainer = VBoxContainer.new()
	mid_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	mid_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_vbox.add_theme_constant_override("separation", 10)
	root_vbox.add_child(mid_vbox)

	var cd_lbl: Label = Label.new()
	cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cd_lbl.add_theme_font_size_override("font_size", 84)
	cd_lbl.add_theme_color_override("font_color", Color("#FFD54F"))
	cd_lbl.add_theme_color_override("font_outline_color", Color("#111111"))
	cd_lbl.add_theme_constant_override("outline_size", 8)
	cd_lbl.visible = false
	mid_vbox.add_child(cd_lbl)
	refs["countdown_label"] = cd_lbl

	var stunt_lbl: Label = Label.new()
	stunt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stunt_lbl.add_theme_font_size_override("font_size", 34)
	stunt_lbl.add_theme_color_override("font_color", Color("#FFEB3B"))
	stunt_lbl.add_theme_color_override("font_outline_color", Color("#111111"))
	stunt_lbl.add_theme_constant_override("outline_size", 6)
	stunt_lbl.visible = false
	mid_vbox.add_child(stunt_lbl)
	refs["stunt_label"] = stunt_lbl

	var nudge_btn: Button = Button.new()
	nudge_btn.text = "STUCK? TAP TO NUDGE"
	nudge_btn.add_theme_font_size_override("font_size", 18)
	nudge_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UIThemeHelper.style_button(nudge_btn, Color("#FB8C00"), Color("#111111"), 14, Vector2(260, 64))
	nudge_btn.visible = false
	mid_vbox.add_child(nudge_btn)
	refs["nudge_btn"] = nudge_btn


static func _build_pedals(root_vbox: VBoxContainer, refs: Dictionary) -> void:
	var bottom_hbox: HBoxContainer = HBoxContainer.new()
	bottom_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(bottom_hbox)

	var brake: Control = Control.new()
	brake.set_script(PedalScript)
	brake.set("pedal_label", "BRAKE")
	brake.set("base_color", Color("#C62828"))
	brake.set("accent_color", Color("#FF8A80"))
	bottom_hbox.add_child(brake)
	refs["brake_pedal"] = brake

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_hbox.add_child(sp)

	var gas: Control = Control.new()
	gas.set_script(PedalScript)
	gas.set("pedal_label", "GAS")
	gas.set("base_color", Color("#2E7D32"))
	gas.set("accent_color", Color("#69F0AE"))
	bottom_hbox.add_child(gas)
	refs["gas_pedal"] = gas
