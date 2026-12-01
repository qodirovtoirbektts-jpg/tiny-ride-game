extends CanvasLayer

## Debug-only performance & cheat overlay (F3 toggle; automatically freed in Release builds).

signal teleport_forward_requested(meters: float)

const UIThemeHelper: Script = preload("res://scripts/ui/ui_theme_helper.gd")

@onready var panel: PanelContainer = $PanelContainer
@onready var stats_label: Label = $PanelContainer/VBoxContainer/StatsLabel
@onready var btn_add_coins: Button = $PanelContainer/VBoxContainer/BtnAddCoins
@onready var btn_refill_fuel: Button = $PanelContainer/VBoxContainer/BtnRefillFuel
@onready var btn_teleport: Button = $PanelContainer/VBoxContainer/BtnTeleport

var update_timer: float = 0.0


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	panel.visible = false
	panel.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color(0.06, 0.09, 0.14, 0.90), Color("#4FC3F7"), 12, 2))
	stats_label.add_theme_font_size_override("font_size", 15)
	stats_label.add_theme_color_override("font_color", Color("#E0F7FA"))

	UIThemeHelper.style_button(btn_add_coins, Color("#FFB300"), Color("#111111"), 10, Vector2(180, 64))
	UIThemeHelper.style_button(btn_refill_fuel, Color("#43A047"), Color.WHITE, 10, Vector2(180, 64))
	UIThemeHelper.style_button(btn_teleport, Color("#1E88E5"), Color.WHITE, 10, Vector2(180, 64))

	btn_add_coins.pressed.connect(_on_btn_add_coins_pressed)
	btn_refill_fuel.pressed.connect(_on_btn_refill_fuel_pressed)
	btn_teleport.pressed.connect(_on_btn_teleport_pressed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_F3:
			panel.visible = not panel.visible
			if panel.visible:
				_refresh_metrics()


func _process(delta: float) -> void:
	if not panel.visible:
		return
	update_timer += delta
	if update_timer >= 0.25:
		update_timer = 0.0
		_refresh_metrics()


func _refresh_metrics() -> void:
	var fps: float = Engine.get_frames_per_second()
	var mem_mb: float = float(OS.get_static_memory_usage()) / 1048576.0
	var physics_objs: float = Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)
	var draw_calls: float = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var state_names: Array = GameManager.State.keys()
	var state_idx: int = int(GameManager.current_state)
	var state_str: String = str(state_names[state_idx]) if state_idx >= 0 and state_idx < state_names.size() else "UNKNOWN"

	stats_label.text = (
		"FPS: %d\n" +
		"RAM: %.1f MB\n" +
		"Physics Bodies: %d\n" +
		"Draw Calls: %d\n" +
		"State: %s"
	) % [int(fps), mem_mb, int(physics_objs), int(draw_calls), state_str]


func _on_btn_add_coins_pressed() -> void:
	GameManager.debug_add_coins(10000)


func _on_btn_refill_fuel_pressed() -> void:
	GameManager.debug_refill_fuel()


func _on_btn_teleport_pressed() -> void:
	teleport_forward_requested.emit(500.0)
