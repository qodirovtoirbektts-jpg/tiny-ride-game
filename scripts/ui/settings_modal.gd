extends Control

## Settings Modal: SFX, Music, Vibration toggles, and persistent Player UUID / Sync status.

signal closed

const UIThemeHelper: Script = preload("res://scripts/ui/ui_theme_helper.gd")

var _sfx_btn: Button
var _music_btn: Button
var _vib_btn: Button
var _info_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.06, 0.10, 0.78)
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(460, 390)
	card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#1A2B3C"), Color("#546E7A"), 20, 4))
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var hdr: HBoxContainer = HBoxContainer.new()
	vbox.add_child(hdr)

	var title: Label = Label.new()
	title.text = "SETTINGS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#90CAF9"))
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

	_sfx_btn = Button.new()
	_sfx_btn.add_theme_font_size_override("font_size", 20)
	UIThemeHelper.style_button(_sfx_btn, Color("#263238"), Color.WHITE, 14, Vector2(360, 64))
	_sfx_btn.pressed.connect(func() -> void:
		GameManager.set_setting("sfx", not GameManager.get_setting("sfx"))
		AudioManager.play_ui_click()
		refresh_settings()
	)
	vbox.add_child(_sfx_btn)

	_music_btn = Button.new()
	_music_btn.add_theme_font_size_override("font_size", 20)
	UIThemeHelper.style_button(_music_btn, Color("#263238"), Color.WHITE, 14, Vector2(360, 64))
	_music_btn.pressed.connect(func() -> void:
		GameManager.set_setting("music", not GameManager.get_setting("music"))
		AudioManager.play_ui_click()
		refresh_settings()
	)
	vbox.add_child(_music_btn)

	_vib_btn = Button.new()
	_vib_btn.add_theme_font_size_override("font_size", 20)
	UIThemeHelper.style_button(_vib_btn, Color("#263238"), Color.WHITE, 14, Vector2(360, 64))
	_vib_btn.pressed.connect(func() -> void:
		GameManager.set_setting("vibration", not GameManager.get_setting("vibration"))
		AudioManager.play_ui_click()
		refresh_settings()
	)
	vbox.add_child(_vib_btn)

	_info_label = Label.new()
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.add_theme_font_size_override("font_size", 13)
	_info_label.add_theme_color_override("font_color", Color("#90A4AE"))
	vbox.add_child(_info_label)
	refresh_settings()


func refresh_settings() -> void:
	if _sfx_btn == null:
		return
	_sfx_btn.text = "SFX SOUND: ON" if GameManager.get_setting("sfx") else "SFX SOUND: OFF"
	_music_btn.text = "MUSIC: ON" if GameManager.get_setting("music") else "MUSIC: OFF"
	_vib_btn.text = "VIBRATION: ON" if GameManager.get_setting("vibration") else "VIBRATION: OFF"
	var net_txt: String = "Online" if BackendService.is_online() else "Offline"
	_info_label.text = "Player ID: %s\nNetwork: %s  |  Save: Encrypted" % [
		GameManager.get_player_uuid().substr(0, 12),
		net_txt,
	]
