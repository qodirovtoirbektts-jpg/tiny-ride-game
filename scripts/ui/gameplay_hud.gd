extends Control

## Gameplay HUD wired exclusively via GameManager signals (fuel_changed, state_changed, run_metrics_updated).

signal pause_pressed
signal nudge_pressed

const Builder: Script = preload("res://scripts/ui/gameplay_hud_builder.gd")

var _fuel_bar: ProgressBar
var _fuel_fill_style: StyleBoxFlat
var _fuel_pct_label: Label
var _coins_label: Label
var _score_label: Label
var _distance_label: Label
var _best_label: Label
var _biome_label: Label
var _countdown_label: Label
var _stunt_label: Label
var _nudge_btn: Button
var _cam_btn: Button
var _brake_pedal: Control
var _gas_pedal: Control

var _fuel_ratio: float = 1.0
var _pulse_t: float = 0.0
var _stunt_timer: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var refs: Dictionary = Builder.build(self)
	_fuel_bar = refs["fuel_bar"] as ProgressBar
	_fuel_fill_style = refs["fuel_fill_style"] as StyleBoxFlat
	_fuel_pct_label = refs["fuel_pct_label"] as Label
	_coins_label = refs["coins_label"] as Label
	_score_label = refs["score_label"] as Label
	_distance_label = refs["distance_label"] as Label
	_best_label = refs["best_label"] as Label
	_biome_label = refs["biome_label"] as Label
	_countdown_label = refs["countdown_label"] as Label
	_stunt_label = refs["stunt_label"] as Label
	_nudge_btn = refs["nudge_btn"] as Button
	_cam_btn = refs["cam_btn"] as Button
	_brake_pedal = refs["brake_pedal"] as Control
	_gas_pedal = refs["gas_pedal"] as Control

	(refs["pause_btn"] as Button).pressed.connect(func() -> void: AudioManager.play_ui_click(); pause_pressed.emit())
	_cam_btn.pressed.connect(func() -> void: AudioManager.play_ui_click(); GameManager.cycle_camera_mode())
	_nudge_btn.pressed.connect(func() -> void: AudioManager.play_ui_click(); nudge_pressed.emit())
	_brake_pedal.connect("pedal_state_changed", func(p: bool) -> void: GameManager.is_brake_pressed = p)
	_gas_pedal.connect("pedal_state_changed", func(p: bool) -> void: GameManager.is_gas_pressed = p)

	GameManager.countdown_updated.connect(_on_countdown_updated)
	GameManager.fuel_changed.connect(_on_fuel_changed)
	GameManager.run_metrics_updated.connect(_on_run_metrics_updated)
	GameManager.stunt_triggered.connect(_on_stunt_triggered)
	GameManager.state_changed.connect(_on_state_changed)
	GameManager.camera_mode_changed.connect(_on_camera_mode_changed)
	_on_camera_mode_changed(GameManager.camera_mode)


func reset_hud() -> void:
	_on_fuel_changed(1.0)
	_coins_label.text = "COINS: 0"
	_score_label.text = "SCORE: 0"
	_distance_label.text = "0 m"
	_best_label.text = "BEST: %.0f m" % GameManager.get_best_distance()
	_biome_label.text = "Green Valley"
	_stunt_label.visible = false
	_nudge_btn.visible = false
	_brake_pedal.call("reset_pedal")
	_gas_pedal.call("reset_pedal")


func set_biome_name(b_name: String) -> void:
	if _biome_label != null:
		_biome_label.text = b_name
	show_announcement(b_name.to_upper(), Color("#80DEEA"))


func set_nudge_visible(vis: bool) -> void:
	if _nudge_btn != null:
		_nudge_btn.visible = vis


func show_announcement(text_val: String, color_val: Color = Color("#FFEB3B")) -> void:
	_stunt_label.text = text_val
	_stunt_label.add_theme_color_override("font_color", color_val)
	_stunt_label.visible = true
	_stunt_timer = 1.35


func _process(delta: float) -> void:
	if _stunt_timer > 0.0:
		_stunt_timer -= delta
		if _stunt_timer <= 0.0:
			_stunt_label.visible = false
	if _fuel_ratio < 0.25 and GameManager.current_state == GameManager.State.PLAYING:
		_pulse_t += delta * 10.0
		var pulse: float = 0.5 + 0.5 * sin(_pulse_t)
		_fuel_fill_style.bg_color = Color("#E53935").lerp(Color("#FF8A80"), pulse)
		_fuel_pct_label.add_theme_color_override("font_color", Color("#FF5252") if pulse > 0.5 else Color.WHITE)
	else:
		_fuel_pct_label.add_theme_color_override("font_color", Color.WHITE)


func _on_countdown_updated(label_text: String) -> void:
	_countdown_label.text = label_text
	_countdown_label.visible = true


func _on_state_changed(new_state: GameManager.State, _prev: GameManager.State) -> void:
	if new_state == GameManager.State.PLAYING:
		if _countdown_label.text == "GO!":
			get_tree().create_timer(0.45).timeout.connect(func() -> void:
				if GameManager.current_state == GameManager.State.PLAYING:
					_countdown_label.visible = false
			)
		else:
			_countdown_label.visible = false
	elif new_state == GameManager.State.COUNTDOWN:
		_countdown_label.visible = true
	elif new_state == GameManager.State.PAUSED:
		_brake_pedal.call("reset_pedal")
		_gas_pedal.call("reset_pedal")
	else:
		_countdown_label.visible = false
		_brake_pedal.call("reset_pedal")
		_gas_pedal.call("reset_pedal")


func _on_fuel_changed(fuel_ratio: float) -> void:
	_fuel_ratio = fuel_ratio
	_fuel_bar.value = fuel_ratio * 100.0
	_fuel_pct_label.text = "%d%%" % roundi(fuel_ratio * 100.0)
	if fuel_ratio >= 0.25:
		_fuel_fill_style.bg_color = Color("#43A047") if fuel_ratio >= 0.5 else Color("#FB8C00")


func _on_run_metrics_updated(distance_m: float, score: int, run_coins: int, _fuel_ratio: float) -> void:
	_coins_label.text = "COINS: %d" % run_coins
	_score_label.text = "SCORE: %d" % score
	_distance_label.text = "%.0f m" % distance_m


func _on_stunt_triggered(title: String, _coin_bonus: int, _score_bonus: int, _combo: int) -> void:
	show_announcement(title, Color("#69F0AE") if title == "PERFECT!" else Color("#FFEB3B"))


func _on_camera_mode_changed(mode: int) -> void:
	var labels: Array[String] = ["TASHQI", "USTIDAN", "ICHIDAN"]
	var name_txt: String = labels[clampi(mode, 0, 2)]
	if _cam_btn != null:
		_cam_btn.text = "CAM\n" + name_txt
	if visible and GameManager.current_state == GameManager.State.PLAYING:
		show_announcement("CAM: " + name_txt, Color("#4FC3F7"))
