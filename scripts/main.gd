extends Node

## Top-level coordinator binding GameWorld, UI screens, modals, and GameManager states.

@onready var game_world: Node2D = $GameWorld
@onready var cockpit_overlay: CanvasLayer = $CockpitOverlay
@onready var main_menu: Control = $UILayer/MainMenu
@onready var gameplay_hud: Control = $UILayer/GameplayHUD
@onready var pause_modal: Control = $UILayer/PauseModal
@onready var game_over_modal: Control = $UILayer/GameOverModal
@onready var shop_modal: Control = $UILayer/ShopModal
@onready var leaderboard_modal: Control = $UILayer/LeaderboardModal
@onready var settings_modal: Control = $UILayer/SettingsModal
@onready var debug_overlay: CanvasLayer = $DebugOverlay


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	main_menu.play_pressed.connect(_start_race_flow)
	main_menu.open_shop_requested.connect(func() -> void:
		shop_modal.call("refresh_shop")
		shop_modal.visible = true
	)
	main_menu.open_leaderboard_requested.connect(func() -> void:
		leaderboard_modal.call("open_and_refresh")
	)
	main_menu.open_settings_requested.connect(func() -> void:
		settings_modal.call("refresh_settings")
		settings_modal.visible = true
	)

	gameplay_hud.pause_pressed.connect(func() -> void: GameManager.pause_game())
	gameplay_hud.nudge_pressed.connect(func() -> void: game_world.call("nudge_vehicle"))

	game_world.biome_announced.connect(func(b_name: String) -> void:
		gameplay_hud.call("set_biome_name", b_name)
	)
	game_world.stuck_button_changed.connect(func(vis: bool) -> void:
		gameplay_hud.call("set_nudge_visible", vis)
	)

	pause_modal.resume_requested.connect(func() -> void: GameManager.resume_game())
	pause_modal.restart_requested.connect(_start_race_flow)
	pause_modal.garage_requested.connect(_return_to_garage)

	game_over_modal.restart_requested.connect(_start_race_flow)
	game_over_modal.garage_requested.connect(_return_to_garage)
	if is_instance_valid(debug_overlay):
		debug_overlay.connect("teleport_forward_requested", func(m: float) -> void: game_world.call("debug_teleport_forward", m))

	GameManager.state_changed.connect(_on_state_changed)

	# Complete BOOT -> MENU transition
	_hide_all_modals()
	GameManager.transition_to(GameManager.State.MENU)


func _start_race_flow() -> void:
	_hide_all_modals()
	gameplay_hud.call("reset_hud")
	game_world.call("start_race")
	cockpit_overlay.call("set_vehicle", game_world.get("vehicle"))
	GameManager.start_new_run()


func _return_to_garage() -> void:
	_hide_all_modals()
	cockpit_overlay.call("set_vehicle", null)
	game_world.call("clear_race")
	GameManager.return_to_menu()


func _hide_all_modals() -> void:
	pause_modal.visible = false
	game_over_modal.visible = false
	shop_modal.visible = false
	leaderboard_modal.visible = false
	settings_modal.visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		handle_back_request()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_C:
		if GameManager.current_state == GameManager.State.COUNTDOWN or GameManager.current_state == GameManager.State.PLAYING:
			GameManager.cycle_camera_mode()
			get_viewport().set_input_as_handled()
			return
	var is_back_key: bool = event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_BACK
	if event.is_action_pressed("ui_cancel") or is_back_key:
		if handle_back_request():
			get_viewport().set_input_as_handled()


func handle_back_request() -> bool:
	if shop_modal.visible:
		shop_modal.visible = false
		return true
	if leaderboard_modal.visible:
		leaderboard_modal.visible = false
		return true
	if settings_modal.visible:
		settings_modal.visible = false
		return true
	if GameManager.current_state == GameManager.State.PLAYING or GameManager.current_state == GameManager.State.COUNTDOWN:
		GameManager.pause_game()
		return true
	if GameManager.current_state == GameManager.State.PAUSED:
		GameManager.resume_game()
		return true
	if GameManager.current_state == GameManager.State.GAME_OVER:
		_return_to_garage()
		return true
	return false


func _on_state_changed(new_state: GameManager.State, _prev: GameManager.State) -> void:
	match new_state:
		GameManager.State.MENU:
			main_menu.visible = true
			main_menu.call("refresh_ui")
			gameplay_hud.visible = false
			pause_modal.visible = false
			game_over_modal.visible = false
		GameManager.State.COUNTDOWN, GameManager.State.PLAYING:
			main_menu.visible = false
			gameplay_hud.visible = true
			pause_modal.visible = false
			game_over_modal.visible = false
		GameManager.State.PAUSED:
			main_menu.visible = false
			gameplay_hud.visible = true
			pause_modal.call("refresh_toggles")
			pause_modal.visible = true
			game_over_modal.visible = false
		GameManager.State.GAME_OVER:
			main_menu.visible = false
			gameplay_hud.visible = false
			pause_modal.visible = false
			game_over_modal.call("refresh_results")
			game_over_modal.visible = true
