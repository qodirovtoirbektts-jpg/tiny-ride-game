extends Control

## Pause Overlay Modal (PROCESS_MODE_ALWAYS): Resume, Restart, Garage, and quick Audio toggles.

signal resume_requested
signal restart_requested
signal garage_requested

const UIThemeHelper: Script = preload("res://scripts/ui/ui_theme_helper.gd")

var _sfx_btn: Button
var _music_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	card.custom_minimum_size = Vector2(440, 360)
	card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#1A2B3C"), Color("#546E7A"), 20, 4))
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	var title: Label = Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color("#90CAF9"))
	vbox.add_child(title)

	var resume_btn: Button = Button.new()
	resume_btn.text = "RESUME"
	resume_btn.add_theme_font_size_override("font_size", 22)
	UIThemeHelper.style_button(resume_btn, Color("#2E7D32"), Color.WHITE, 14, Vector2(280, 66))
	resume_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		resume_requested.emit()
	)
	vbox.add_child(resume_btn)

	var restart_btn: Button = Button.new()
	restart_btn.text = "RESTART"
	restart_btn.add_theme_font_size_override("font_size", 20)
	UIThemeHelper.style_button(restart_btn, Color("#FB8C00"), Color.WHITE, 14, Vector2(280, 64))
	restart_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		restart_requested.emit()
	)
	vbox.add_child(restart_btn)

	var garage_btn: Button = Button.new()
	garage_btn.text = "GARAGE"
	garage_btn.add_theme_font_size_override("font_size", 20)
	UIThemeHelper.style_button(garage_btn, Color("#455A64"), Color.WHITE, 14, Vector2(280, 64))
	garage_btn.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		garage_requested.emit()
	)
	vbox.add_child(garage_btn)

	var toggle_hbox: HBoxContainer = HBoxContainer.new()
	toggle_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(toggle_hbox)

	_sfx_btn = Button.new()
	_sfx_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(_sfx_btn, Color("#263238"), Color.WHITE, 12, Vector2(120, 64))
	_sfx_btn.pressed.connect(func() -> void:
		GameManager.set_setting("sfx", not GameManager.get_setting("sfx"))
		AudioManager.play_ui_click()
		refresh_toggles()
	)
	toggle_hbox.add_child(_sfx_btn)

	_music_btn = Button.new()
	_music_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(_music_btn, Color("#263238"), Color.WHITE, 12, Vector2(120, 64))
	_music_btn.pressed.connect(func() -> void:
		GameManager.set_setting("music", not GameManager.get_setting("music"))
		AudioManager.play_ui_click()
		refresh_toggles()
	)
	toggle_hbox.add_child(_music_btn)
	refresh_toggles()


func refresh_toggles() -> void:
	if _sfx_btn != null:
		_sfx_btn.text = "SFX: ON" if GameManager.get_setting("sfx") else "SFX: OFF"
	if _music_btn != null:
		_music_btn.text = "MUSIC: ON" if GameManager.get_setting("music") else "MUSIC: OFF"
