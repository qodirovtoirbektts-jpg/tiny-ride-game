extends Control

## Game Over / Results modal: DRIVER DOWN! / OUT OF FUEL!, stats, 2X COINS, REVIVE, RESTART, GARAGE.

signal restart_requested
signal garage_requested

const SafeAreaScript: Script = preload("res://scripts/ui/safe_area_container.gd")
const UIThemeHelper: Script = preload("res://scripts/ui/ui_theme_helper.gd")

var _title_label: Label
var _stats_label: Label
var _double_btn: Button
var _revive_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.07, 0.12, 0.78)
	add_child(dim)

	var safe: MarginContainer = MarginContainer.new()
	safe.set_script(SafeAreaScript)
	safe.set("reserve_top_banner_when_visible", true)
	add_child(safe)

	var center: CenterContainer = CenterContainer.new()
	safe.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 420)
	card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#1A2B3C"), Color("#455A64"), 20, 4))
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 36)
	_title_label.add_theme_color_override("font_color", Color("#FF5252"))
	vbox.add_child(_title_label)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.add_theme_font_size_override("font_size", 20)
	_stats_label.add_theme_color_override("font_color", Color("#ECEFF1"))
	vbox.add_child(_stats_label)

	var reward_hbox: HBoxContainer = HBoxContainer.new()
	reward_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(reward_hbox)

	_double_btn = Button.new()
	_double_btn.text = "2X COINS (Watch Ad)"
	_double_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_double_btn.add_theme_font_size_override("font_size", 17)
	UIThemeHelper.style_button(_double_btn, Color("#FFB300"), Color("#111111"), 14, Vector2(220, 68))
	_double_btn.pressed.connect(_on_double_pressed)
	reward_hbox.add_child(_double_btn)

	_revive_btn = Button.new()
	_revive_btn.text = "REVIVE (Watch Ad)"
	_revive_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_revive_btn.add_theme_font_size_override("font_size", 17)
	UIThemeHelper.style_button(_revive_btn, Color("#00897B"), Color.WHITE, 14, Vector2(220, 68))
	_revive_btn.pressed.connect(_on_revive_pressed)
	reward_hbox.add_child(_revive_btn)

	var nav_hbox: HBoxContainer = HBoxContainer.new()
	nav_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(nav_hbox)

	var garage_btn: Button = Button.new()
	garage_btn.text = "GARAGE"
	garage_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	garage_btn.add_theme_font_size_override("font_size", 22)
	UIThemeHelper.style_button(garage_btn, Color("#455A64"), Color.WHITE, 14, Vector2(200, 72))
	garage_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		garage_requested.emit()
	)
	nav_hbox.add_child(garage_btn)

	var restart_btn: Button = Button.new()
	restart_btn.text = "RESTART"
	restart_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_btn.add_theme_font_size_override("font_size", 22)
	UIThemeHelper.style_button(restart_btn, Color("#2E7D32"), Color.WHITE, 14, Vector2(200, 72))
	restart_btn.pressed.connect(_on_restart_pressed)
	nav_hbox.add_child(restart_btn)


func refresh_results() -> void:
	if GameManager.last_game_over_reason == GameManager.GameOverReason.OUT_OF_FUEL:
		_title_label.text = "OUT OF FUEL!"
		_title_label.add_theme_color_override("font_color", Color("#FFCA28"))
	else:
		_title_label.text = "DRIVER DOWN! (NECK BROKEN)"
		_title_label.add_theme_color_override("font_color", Color("#FF5252"))

	var lines: Array[String] = [
		"Distance: %.1f m   (Best: %.1f m)" % [GameManager.run_distance_m, GameManager.get_best_distance()],
		"Coins Earned: +%d   |   Stunts Bonus: +%d pts" % [GameManager.run_coins, GameManager.run_stunt_score],
		"Total Run Score: %d" % GameManager.run_score,
	]
	_stats_label.text = "\n".join(lines)

	var ad_ok: bool = AdService.can_show_rewarded()
	_double_btn.disabled = GameManager.double_coins_used or GameManager.run_coins <= 0 or not ad_ok
	_double_btn.text = "2X CLAIMED!" if GameManager.double_coins_used else ("2X COINS (Offline)" if not ad_ok else "2X COINS (Watch Ad)")

	_revive_btn.disabled = GameManager.revive_used or not ad_ok
	_revive_btn.text = "REVIVE USED" if GameManager.revive_used else ("REVIVE (Offline)" if not ad_ok else "REVIVE (Watch Ad)")


func _on_double_pressed() -> void:
	AudioManager.play_ui_click()
	_double_btn.disabled = true
	AdService.show_rewarded("2X COINS REWARD", func(ok: bool) -> void:
		if ok:
			GameManager.claim_double_coins()
			AudioManager.play_stunt(2)
		refresh_results()
	)


func _on_revive_pressed() -> void:
	AudioManager.play_ui_click()
	_revive_btn.disabled = true
	AdService.show_rewarded("REVIVE VEHICLE", func(ok: bool) -> void:
		if ok:
			GameManager.execute_revive()
		else:
			refresh_results()
	)


func _on_restart_pressed() -> void:
	AudioManager.play_ui_click()
	AdService.maybe_show_interstitial_on_restart(func() -> void:
		restart_requested.emit()
	)
