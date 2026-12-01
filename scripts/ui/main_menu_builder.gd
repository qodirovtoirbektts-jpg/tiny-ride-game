extends RefCounted

## Builds MainMenu layout widgets and returns a dictionary of typed references.

const SafeAreaScript: Script = preload("res://scripts/ui/safe_area_container.gd")
const PreviewScript: Script = preload("res://scripts/ui/garage_preview.gd")
const UIThemeHelper: Script = preload("res://scripts/ui/ui_theme_helper.gd")


static func build(owner: Control, upgrade_keys: Array[String], upgrade_meta: Dictionary) -> Dictionary:
	var refs: Dictionary = {}
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#162636")
	owner.add_child(bg)

	var safe: MarginContainer = MarginContainer.new()
	safe.set_script(SafeAreaScript)
	safe.set("reserve_top_banner_when_visible", true)
	owner.add_child(safe)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 10)
	safe.add_child(root_vbox)

	_build_top_bar(root_vbox, refs)
	_build_center_showroom(root_vbox, refs)
	_build_bottom_bar(root_vbox, refs, upgrade_keys, upgrade_meta)
	return refs


static func _build_top_bar(root_vbox: VBoxContainer, refs: Dictionary) -> void:
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	root_vbox.add_child(top_bar)

	var prof_panel: PanelContainer = PanelContainer.new()
	prof_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#1F3347"), Color("#375A7F")))
	top_bar.add_child(prof_panel)

	var prof_hbox: HBoxContainer = HBoxContainer.new()
	prof_hbox.add_theme_constant_override("separation", 8)
	prof_panel.add_child(prof_hbox)

	var tag: Label = _make_lbl("DRIVER:", 16, Color("#90CAF9"))
	prof_hbox.add_child(tag)

	var name_input: LineEdit = LineEdit.new()
	name_input.custom_minimum_size = Vector2(170, 42)
	name_input.max_length = 18
	prof_hbox.add_child(name_input)
	refs["name_input"] = name_input

	var best_lbl: Label = _make_lbl("", 18, Color("#FFD54F"))
	prof_hbox.add_child(best_lbl)
	refs["best_label"] = best_lbl

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	var coin_panel: PanelContainer = PanelContainer.new()
	coin_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#2D2412"), Color("#FFB300")))
	top_bar.add_child(coin_panel)

	var coin_hbox: HBoxContainer = HBoxContainer.new()
	coin_hbox.add_theme_constant_override("separation", 10)
	coin_panel.add_child(coin_hbox)

	var coins_lbl: Label = _make_lbl("", 22, Color("#FFD54F"))
	coin_hbox.add_child(coins_lbl)
	refs["coins_label"] = coins_lbl

	var plus_btn: Button = _make_btn("+", 24, Color("#43A047"), Color.WHITE, 12, Vector2(64, 64))
	coin_hbox.add_child(plus_btn)
	refs["shop_btn"] = plus_btn

	var lb_btn: Button = _make_btn("RANK", 16, Color("#FB8C00"), Color.WHITE, 14, Vector2(74, 64))
	top_bar.add_child(lb_btn)
	refs["lb_btn"] = lb_btn

	var set_btn: Button = _make_btn("SET", 16, Color("#546E7A"), Color.WHITE, 14, Vector2(70, 64))
	top_bar.add_child(set_btn)
	refs["set_btn"] = set_btn


static func _build_center_showroom(root_vbox: VBoxContainer, refs: Dictionary) -> void:
	var center_hbox: HBoxContainer = HBoxContainer.new()
	center_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_hbox.add_theme_constant_override("separation", 14)
	root_vbox.add_child(center_hbox)

	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.45
	left_col.add_theme_constant_override("separation", 8)
	center_hbox.add_child(left_col)

	var nav_hbox: HBoxContainer = HBoxContainer.new()
	nav_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav_hbox.add_theme_constant_override("separation", 10)
	left_col.add_child(nav_hbox)

	var prev_btn: Button = _make_btn("<", 28, Color("#2A445E"), Color.WHITE, 16, Vector2(68, 96))
	prev_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nav_hbox.add_child(prev_btn)
	refs["prev_btn"] = prev_btn

	var preview: Control = Control.new()
	preview.set_script(PreviewScript)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav_hbox.add_child(preview)
	refs["preview"] = preview

	var next_btn: Button = _make_btn(">", 28, Color("#2A445E"), Color.WHITE, 16, Vector2(68, 96))
	next_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nav_hbox.add_child(next_btn)
	refs["next_btn"] = next_btn

	var info_panel: PanelContainer = PanelContainer.new()
	info_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#1B2E40"), Color("#324E69")))
	left_col.add_child(info_panel)

	var info_hbox: HBoxContainer = HBoxContainer.new()
	info_hbox.add_theme_constant_override("separation", 12)
	info_panel.add_child(info_hbox)

	var title_vbox: VBoxContainer = VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_hbox.add_child(title_vbox)

	var v_title: Label = _make_lbl("", 24, Color.WHITE)
	title_vbox.add_child(v_title)
	refs["vehicle_title"] = v_title

	var v_desc: Label = _make_lbl("", 15, Color("#B0BEC5"))
	title_vbox.add_child(v_desc)
	refs["vehicle_desc"] = v_desc

	var buy_btn: Button = _make_btn("", 18, Color("#FFB300"), Color("#1A1A1A"), 14, Vector2(180, 64))
	info_hbox.add_child(buy_btn)
	refs["buy_btn"] = buy_btn

	var stats_panel: PanelContainer = PanelContainer.new()
	stats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_panel.size_flags_stretch_ratio = 0.85
	stats_panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#1A2B3C"), Color("#375A7F")))
	center_hbox.add_child(stats_panel)

	var stats_vbox: VBoxContainer = VBoxContainer.new()
	stats_vbox.add_theme_constant_override("separation", 12)
	stats_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	stats_panel.add_child(stats_vbox)

	stats_vbox.add_child(_make_lbl("VEHICLE SPECS", 18, Color("#90CAF9")))

	var stat_bars: Dictionary = {}
	for bd: Dictionary in [
		{"key": "speed", "label": "TOP SPEED", "color": Color("#FF7043")},
		{"key": "suspension", "label": "SUSPENSION", "color": Color("#42A5F5")},
		{"key": "grip", "label": "TIRE GRIP", "color": Color("#66BB6A")},
		{"key": "fuel", "label": "FUEL TANK", "color": Color("#FFCA28")},
	]:
		var row_vbox: VBoxContainer = VBoxContainer.new()
		row_vbox.add_theme_constant_override("separation", 4)
		stats_vbox.add_child(row_vbox)
		var lbl_hbox: HBoxContainer = HBoxContainer.new()
		row_vbox.add_child(lbl_hbox)
		var name_l: Label = _make_lbl(str(bd["label"]), 14)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl_hbox.add_child(name_l)
		var val_l: Label = _make_lbl("", 14)
		lbl_hbox.add_child(val_l)
		var pb: ProgressBar = ProgressBar.new()
		pb.custom_minimum_size = Vector2(0, 18)
		pb.max_value = 100.0
		UIThemeHelper.style_progress_bar(pb, bd["color"] as Color)
		row_vbox.add_child(pb)
		stat_bars[str(bd["key"])] = {"bar": pb, "val": val_l}
	refs["stat_bars"] = stat_bars


static func _make_btn(txt: String, font_sz: int, bg: Color, col: Color, radius: int, min_sz: Vector2) -> Button:
	var btn: Button = Button.new()
	btn.text = txt
	btn.add_theme_font_size_override("font_size", font_sz)
	UIThemeHelper.style_button(btn, bg, col, radius, min_sz)
	return btn


static func _make_lbl(txt: String, font_sz: int, col: Color = Color.WHITE, center_align: bool = false) -> Label:
	var lbl: Label = Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", col)
	if center_align:
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


static func _build_bottom_bar(root_vbox: VBoxContainer, refs: Dictionary, upgrade_keys: Array[String], upgrade_meta: Dictionary) -> void:
	var bottom_hbox: HBoxContainer = HBoxContainer.new()
	bottom_hbox.add_theme_constant_override("separation", 12)
	root_vbox.add_child(bottom_hbox)

	var cards: Dictionary = {}
	for ukey: String in upgrade_keys:
		var meta: Dictionary = upgrade_meta[ukey] as Dictionary
		var card_btn: Button = Button.new()
		card_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIThemeHelper.style_button(card_btn, Color("#20364B"), Color.WHITE, 14, Vector2(140, 108))
		bottom_hbox.add_child(card_btn)

		var cv: VBoxContainer = VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 2)
		card_btn.add_child(cv)

		var badge: Label = _make_lbl(str(meta["title"]), 16, meta["color"] as Color, true)
		var lvl_lbl: Label = _make_lbl("", 14, Color("#CFD8DC"), true)
		var cost_lbl: Label = _make_lbl("", 16, Color("#FFD54F"), true)
		cv.add_child(badge)
		cv.add_child(lvl_lbl)
		cv.add_child(cost_lbl)
		cards[ukey] = {"btn": card_btn, "lvl": lvl_lbl, "cost": cost_lbl}
	refs["upgrade_cards"] = cards

	var play_btn: Button = Button.new()
	play_btn.text = "PLAY"
	play_btn.add_theme_font_size_override("font_size", 32)
	UIThemeHelper.style_button(play_btn, Color("#2E7D32"), Color.WHITE, 18, Vector2(210, 108))
	bottom_hbox.add_child(play_btn)
	refs["play_btn"] = play_btn
