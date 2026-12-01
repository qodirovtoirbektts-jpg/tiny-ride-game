extends Control

## Leaderboard Modal: fetches global Supabase entries or falls back cleanly to encrypted local leaderboard.

signal closed

const UIThemeHelper: Script = preload("res://scripts/ui/ui_theme_helper.gd")

var _status_label: Label
var _list_vbox: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	GameManager.leaderboard_loaded.connect(_on_leaderboard_loaded)


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.06, 0.10, 0.78)
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(620, 440)
	card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#1A2B3C"), Color("#FB8C00"), 20, 4))
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var hdr: HBoxContainer = HBoxContainer.new()
	vbox.add_child(hdr)

	var title: Label = Label.new()
	title.text = "LEADERBOARD"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#FFD54F"))
	hdr.add_child(title)

	var close_btn: Button = Button.new()
	close_btn.text = "X"
	close_btn.add_theme_font_size_override("font_size", 22)
	UIThemeHelper.style_button(close_btn, Color("#C62828"), Color.WHITE, 12, Vector2(64, 64))
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		visible = false
		closed.emit()
	)
	hdr.add_child(close_btn)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", Color("#90CAF9"))
	vbox.add_child(_status_label)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 290)
	vbox.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_vbox)


func open_and_refresh() -> void:
	visible = true
	if BackendService.is_online() and BackendService.is_supabase_configured():
		_status_label.text = "Syncing global rankings..."
	elif not BackendService.is_online():
		_status_label.text = "Offline mode — showing local records"
	else:
		_status_label.text = "Local records (configure Supabase in config/services.cfg for global)"
	GameManager.fetch_leaderboard("valley_01")


func _on_leaderboard_loaded(entries: Array) -> void:
	for child: Node in _list_vbox.get_children():
		child.queue_free()

	var my_uuid: String = GameManager.get_player_uuid()
	for i: int in range(entries.size()):
		var row: Dictionary = entries[i] as Dictionary
		var row_id: String = str(row.get("device_id", row.get("player_uuid", "")))
		var is_me: bool = row_id == my_uuid
		var panel: PanelContainer = PanelContainer.new()
		var bg: Color = Color("#27496D") if is_me else Color("#203244")
		panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(bg, Color("#455A64"), 10, 2))
		_list_vbox.add_child(panel)

		var hbox: HBoxContainer = HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 12)
		panel.add_child(hbox)

		var rank_l: Label = Label.new()
		rank_l.text = "#%d" % (i + 1)
		rank_l.custom_minimum_size = Vector2(44, 0)
		rank_l.add_theme_font_size_override("font_size", 18)
		rank_l.add_theme_color_override("font_color", Color("#FFD54F"))
		hbox.add_child(rank_l)

		var name_l: Label = Label.new()
		name_l.text = str(row.get("username", row.get("player_name", "Racer")))
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.add_theme_font_size_override("font_size", 18)
		hbox.add_child(name_l)

		var veh_l: Label = Label.new()
		veh_l.text = str(row.get("vehicle_used", row.get("vehicle", "buggy"))).to_upper()
		veh_l.add_theme_font_size_override("font_size", 14)
		veh_l.add_theme_color_override("font_color", Color("#90CAF9"))
		hbox.add_child(veh_l)

		var dist_l: Label = Label.new()
		dist_l.text = "%.1f m" % float(row.get("best_distance", 0.0))
		dist_l.custom_minimum_size = Vector2(95, 0)
		dist_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		dist_l.add_theme_font_size_override("font_size", 18)
		dist_l.add_theme_color_override("font_color", Color("#69F0AE"))
		hbox.add_child(dist_l)

		var score_l: Label = Label.new()
		score_l.text = "%d pts" % int(row.get("best_score", 0))
		score_l.custom_minimum_size = Vector2(100, 0)
		score_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		score_l.add_theme_font_size_override("font_size", 16)
		hbox.add_child(score_l)
