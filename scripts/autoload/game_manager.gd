extends Node

## Strict 6-state machine, run telemetry, and unified UI signal/economy coordinator.

enum State { BOOT, MENU, COUNTDOWN, PLAYING, PAUSED, GAME_OVER }
enum GameOverReason { NONE, CRASH, OUT_OF_FUEL }
enum CameraMode { EXTERIOR_CHASE, ROOF_OVERHEAD, COCKPIT_INTERIOR }

signal state_changed(new_state: State, previous_state: State)
signal coins_changed(new_coins: int)
signal fuel_changed(fuel_ratio: float)
signal data_changed
signal profile_changed(new_name: String)
signal countdown_updated(label_text: String)
signal run_metrics_updated(distance_m: float, score: int, run_coins: int, fuel_ratio: float)
signal stunt_triggered(title: String, coin_bonus: int, score_bonus: int, combo_count: int)
signal revive_requested
signal leaderboard_loaded(entries: Array)
signal camera_mode_changed(new_mode: int)

const EconomyHelper: Script = preload("res://scripts/core/economy_helper.gd")

var current_state: State = State.BOOT
var last_game_over_reason: GameOverReason = GameOverReason.NONE
var camera_mode: int = CameraMode.EXTERIOR_CHASE
var run_distance_m: float = 0.0
var run_score: int = 0
var run_coins: int = 0
var run_stunt_coins: int = 0
var run_stunt_score: int = 0
var run_flips: int = 0
var run_fuel_seconds: float = 30.0
var run_max_fuel_seconds: float = 30.0
var revive_used: bool = false
var double_coins_used: bool = false
var is_gas_pressed: bool = false
var is_brake_pressed: bool = false
var _countdown_elapsed: float = 0.0
var _countdown_stage: int = -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SaveManager.coins_changed.connect(func(c: int) -> void: coins_changed.emit(c))
	SaveManager.data_changed.connect(func() -> void: data_changed.emit())
	SaveManager.profile_changed.connect(func(n: String) -> void: profile_changed.emit(n))
	BackendService.leaderboard_loaded.connect(func(entries: Array) -> void: leaderboard_loaded.emit(entries))
	transition_to(State.BOOT)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if current_state == State.PLAYING or current_state == State.COUNTDOWN:
			pause_game()
		SaveManager.save_game()

func _process(delta: float) -> void:
	if current_state != State.COUNTDOWN:
		return
	_countdown_elapsed += delta
	var stage: int = 3 if _countdown_elapsed >= 1.2 else (2 if _countdown_elapsed >= 0.8 else (1 if _countdown_elapsed >= 0.4 else 0))
	if stage != _countdown_stage:
		_countdown_stage = stage
		countdown_updated.emit(["3", "2", "1", "GO!"][stage])
		AudioManager.play_countdown_tick(stage == 3)
	if _countdown_elapsed >= 1.5:
		transition_to(State.PLAYING)

func transition_to(new_state: State) -> void:
	if new_state == current_state and new_state != State.BOOT:
		return
	var prev: State = current_state
	current_state = new_state
	if is_inside_tree():
		get_tree().paused = (new_state == State.PAUSED)
	is_gas_pressed = false
	is_brake_pressed = false
	if new_state == State.COUNTDOWN:
		_countdown_elapsed = 0.0
		_countdown_stage = -1
	elif new_state == State.PLAYING:
		_countdown_elapsed = 1.5
	EconomyHelper.apply_state_effects(int(new_state))
	state_changed.emit(new_state, prev)

func start_new_run() -> void:
	last_game_over_reason = GameOverReason.NONE
	run_distance_m = 0.0; run_score = 0; run_coins = 0; run_stunt_coins = 0; run_stunt_score = 0; run_flips = 0
	run_max_fuel_seconds = EconomyHelper.get_active_fuel_capacity()
	run_fuel_seconds = run_max_fuel_seconds
	revive_used = false
	double_coins_used = false
	fuel_changed.emit(1.0)
	transition_to(State.COUNTDOWN)

func pause_game() -> void:
	if current_state == State.PLAYING or current_state == State.COUNTDOWN:
		transition_to(State.PAUSED)

func resume_game() -> void:
	if current_state == State.PAUSED:
		transition_to(State.COUNTDOWN if _countdown_elapsed < 1.5 else State.PLAYING)

func return_to_menu() -> void: transition_to(State.MENU)

func _emit_metrics(ratio: float = -1.0) -> void:
	var r: float = get_fuel_ratio() if ratio < 0.0 else ratio
	fuel_changed.emit(r)
	run_metrics_updated.emit(run_distance_m, run_score, run_coins, r)

func update_run_progress(distance_m: float, fuel_seconds: float) -> void:
	if current_state != State.PLAYING:
		return
	if distance_m > run_distance_m:
		run_score += int(floor(distance_m)) - int(floor(run_distance_m))
		run_distance_m = distance_m
	run_fuel_seconds = clampf(fuel_seconds, 0.0, run_max_fuel_seconds)
	_emit_metrics()

func collect_coin(value: int = 1) -> void:
	if current_state != State.PLAYING:
		return
	run_coins += value
	run_score += EconomyHelper.award_run_coins(value)
	AudioManager.play_coin_pickup()
	_emit_metrics()

func collect_fuel() -> void:
	if current_state != State.PLAYING:
		return
	run_fuel_seconds = run_max_fuel_seconds
	run_score += 25
	AudioManager.play_fuel_pickup()
	_emit_metrics(1.0)

func register_stunt(title: String, score_bonus: int, coin_bonus: int, combo_count: int = 1, is_flip: bool = false) -> void:
	if current_state != State.PLAYING:
		return
	run_score += score_bonus
	run_stunt_score += score_bonus
	if coin_bonus > 0:
		run_coins += coin_bonus
		run_stunt_coins += coin_bonus
		SaveManager.add_coins(coin_bonus)
	if is_flip:
		run_flips += combo_count
	stunt_triggered.emit(title, coin_bonus, score_bonus, combo_count)
	_emit_metrics()

func trigger_game_over(reason: GameOverReason) -> void:
	if current_state == State.GAME_OVER or current_state == State.MENU:
		return
	last_game_over_reason = reason
	AudioManager.play_crash() if reason == GameOverReason.CRASH else AudioManager.play_out_of_fuel()
	vibrate(180 if reason == GameOverReason.CRASH else 100)
	EconomyHelper.finalize_game_over(run_distance_m, run_score, run_flips)
	transition_to(State.GAME_OVER)

func claim_double_coins() -> int:
	if double_coins_used or run_coins <= 0:
		return 0
	double_coins_used = true
	var bonus: int = EconomyHelper.compute_double_coins_bonus(run_coins)
	run_coins += bonus
	return bonus

func execute_revive() -> void:
	if revive_used or current_state != State.GAME_OVER:
		return
	revive_used = true
	last_game_over_reason = GameOverReason.NONE
	run_fuel_seconds = run_max_fuel_seconds * 0.5
	fuel_changed.emit(0.5)
	revive_requested.emit()
	transition_to(State.PLAYING)

func get_fuel_ratio() -> float: return clampf(run_fuel_seconds / maxf(run_max_fuel_seconds, 0.01), 0.0, 1.0)
func cycle_camera_mode() -> void: set_camera_mode((camera_mode + 1) % 3)
func set_camera_mode(new_mode: int) -> void:
	camera_mode = clampi(new_mode, 0, 2)
	camera_mode_changed.emit(camera_mode)
func vibrate(duration_ms: int) -> void:
	if SaveManager.get_setting("vibration") and (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		Input.vibrate_handheld(duration_ms)

func get_upgrade_cost(vid: String, ukey: String) -> int: return EconomyHelper.get_vehicle_upgrade_cost(vid, ukey)
func buy_upgrade(vid: String, ukey: String) -> bool: return EconomyHelper.upgrade_vehicle_stat(vid, ukey)
func get_garage_snapshot(vid: String) -> Dictionary: return EconomyHelper.get_garage_snapshot(vid)
func get_shop_snapshot() -> Dictionary: return EconomyHelper.get_shop_snapshot()
func get_best_distance() -> float: return SaveManager.get_best_distance()
func get_player_uuid() -> String: return SaveManager.get_player_uuid()
func get_selected_vehicle() -> String: return SaveManager.get_selected_vehicle()
func set_selected_vehicle(vid: String) -> void: SaveManager.set_selected_vehicle(vid)
func set_player_name(new_name: String) -> void: SaveManager.set_player_name(new_name); BackendService.sync_player_progress()
func unlock_vehicle(vid: String) -> bool: return EconomyHelper.unlock_vehicle(vid)
func upgrade_vehicle_stat(vid: String, ukey: String) -> bool: return EconomyHelper.upgrade_vehicle_stat(vid, ukey)
func grant_free_ad_coins() -> void: EconomyHelper.grant_free_ad_coins()
func purchase_coin_pack(amount: int) -> void: EconomyHelper.purchase_coin_pack(amount)
func purchase_no_ads() -> void: EconomyHelper.purchase_no_ads()
func get_setting(key: String) -> bool: return SaveManager.get_setting(key)
func set_setting(key: String, val: bool) -> void: SaveManager.set_setting(key, val)
func fetch_leaderboard(track_id: String = "valley_01") -> void: BackendService.fetch_leaderboard(track_id, 50)
func debug_add_coins(amount: int) -> void: SaveManager.add_coins(amount)
func debug_refill_fuel() -> void: run_fuel_seconds = run_max_fuel_seconds; fuel_changed.emit(1.0)
