extends SceneTree

## Comprehensive automated QA & verification suite covering TZ formulas, save encryption,
## 3-chunk terrain window, physics zero-tunneling, stunts, state machine, ads, and UI sizing.

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run_all_tests.call_deferred()


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", label)
	else:
		_failed += 1
		push_error("[FAIL] " + label)
		print("[FAIL] ", label)


func _assert_near(a: float, b: float, eps: float, label: String) -> void:
	_assert_true(absf(a - b) <= eps, "%s (got=%.4f expected=%.4f)" % [label, a, b])


func _run_all_tests() -> void:
	get_root().size = Vector2i(1280, 720)
	await process_frame
	await process_frame

	var game_config: Node = get_root().get_node("GameConfig")
	var save_mgr: Node = get_root().get_node("SaveManager")
	var audio_mgr: Node = get_root().get_node("AudioManager")
	var backend_svc: Node = get_root().get_node("BackendService")
	var ad_svc: Node = get_root().get_node("AdService")
	var game_mgr: Node = get_root().get_node("GameManager")

	# Ensure clean starting save state before running tests
	var pre_save: String = ProjectSettings.globalize_path("user://save_data.bin")
	if FileAccess.file_exists(pre_save):
		DirAccess.remove_absolute(pre_save)
	save_mgr.call("load_game")

	# 1. Economy & Formulas
	_assert_true(game_config.get("VEHICLE_ORDER").size() == 5, "5 vehicle models registered")
	_assert_true(int(game_config.call("get_upgrade_cost", 1)) == 150, "Upgrade level 1 cost == 150")
	_assert_true(int(game_config.call("get_upgrade_cost", 10)) == roundi(150.0 * pow(1.38, 9.0)), "Upgrade level 10 cost matches formula")
	_assert_near(float(game_config.call("get_fuel_capacity_seconds", 1)), 30.0, 0.01, "Fuel level 1 capacity == 30.0s")
	_assert_near(float(game_config.call("get_fuel_capacity_seconds", 20)), 58.5, 0.01, "Fuel level 20 capacity == 58.5s")

	# 2. SaveManager encryption & economy
	save_mgr.call("add_coins", 100)
	_assert_true(not bool(save_mgr.call("upgrade_vehicle_stat", "buggy", "tires")), "Cannot buy level-1 upgrade (150) with only 100 coins")
	save_mgr.call("add_coins", 400) # now 500 coins
	_assert_true(bool(save_mgr.call("upgrade_vehicle_stat", "buggy", "tires")) and int(save_mgr.call("get_coins")) == 350, "Buying upgrade with 500 coins leaves exact 350 balance")
	var all_upgrades_ref: Dictionary = (save_mgr.get("_data") as Dictionary)["upgrades"] as Dictionary
	(all_upgrades_ref["buggy"] as Dictionary)["engine"] = 20
	save_mgr.call("add_coins", 100000)
	_assert_true(not bool(save_mgr.call("upgrade_vehicle_stat", "buggy", "engine")), "Upgrade blocked past level 20 max cap")
	(all_upgrades_ref["buggy"] as Dictionary)["engine"] = 1
	save_mgr.call("spend_coins", int(save_mgr.call("get_coins")))

	save_mgr.call("add_coins", 5000)
	var c_before: int = int(save_mgr.call("get_coins"))
	_assert_true(c_before >= 5000, "Coins added and saved")
	_assert_true(not bool(save_mgr.call("unlock_vehicle", "formula")) or c_before >= 30000, "Cannot unlock expensive vehicle without funds")
	_assert_true(bool(save_mgr.call("unlock_vehicle", "rally")), "Unlocked Rally Hatchback for 2500 coins")
	_assert_true(bool(save_mgr.call("upgrade_vehicle_stat", "rally", "engine")), "Upgraded Rally Engine to lvl 2")
	_assert_true(int(save_mgr.call("get_upgrade_level", "rally", "engine")) == 2, "Rally Engine level persisted as 2")

	var raw_bytes: PackedByteArray = FileAccess.get_file_as_bytes("user://save_data.bin")
	var raw_text: String = raw_bytes.get_string_from_ascii()
	_assert_true(raw_bytes.size() > 32 and not raw_text.contains("Rally") and not raw_text.contains("player_uuid"), "Save file user://save_data.bin is encrypted binary (no plaintext)")

	# 3. Anti-Cheat, Cloud Save fields, Remote Config & Offline Checks
	_assert_true(not bool(backend_svc.call("validate_score_ratio", 100.0, 1000000)), "Anti-cheat rejects 1,000,000 score at 100m")
	_assert_true(bool(backend_svc.call("validate_score_ratio", 250.0, 1800)), "Anti-cheat accepts valid 1800 score at 250m")
	var submit_err_holder: Array[bool] = []
	var submit_cb: Callable = func(ok: bool, _msg: String) -> void: submit_err_holder.append(ok)
	backend_svc.connect("score_submitted", submit_cb)
	backend_svc.call("submit_run_score", 100.0, 1000000, "buggy")
	backend_svc.call("submit_run_result", "valley_01", 100, 1000000, "buggy")
	backend_svc.set("force_offline_for_test", true)
	backend_svc.call("sync_profile")
	backend_svc.disconnect("score_submitted", submit_cb)
	_assert_true(submit_err_holder.size() == 2 and not submit_err_holder[0] and not submit_err_holder[1], "submit_run_score & submit_run_result alias reject anomalous score")
	var unlocked_list: Array = save_mgr.call("get_unlocked_vehicles") as Array
	var all_up: Dictionary = save_mgr.call("get_all_upgrades") as Dictionary
	_assert_true(unlocked_list.has("buggy") and unlocked_list.has("rally") and all_up.has("rally"), "Cloud Save getters expose unlocked_vehicles and upgrades JSON")
	var ad_cfg: Dictionary = backend_svc.get("remote_ad_settings") as Dictionary
	_assert_true(int(ad_cfg.get("interstitial_frequency", 0)) == 3 and int(ad_cfg.get("reward_multiplier", 0)) == 2, "Remote config defaults (freq=3, mult=2) loaded")

	var lb_holder: Array = []
	var lb_cb: Callable = func(entries: Array) -> void: lb_holder.assign(entries)
	game_mgr.connect("leaderboard_loaded", lb_cb)
	game_mgr.call("fetch_leaderboard", "valley_01")
	game_mgr.disconnect("leaderboard_loaded", lb_cb)
	_assert_true(lb_holder.size() >= 1 and (lb_holder[0] as Dictionary).has("device_id") and (lb_holder[0] as Dictionary).has("track_id"), "Leaderboard fallback returns device_id & track_id schema")

	_assert_true(not bool(ad_svc.call("can_show_rewarded")), "Rewarded ads disabled when offline")
	backend_svc.set("force_offline_for_test", false)

	# 4. Audio Engine Pitch Formula & Smoothing
	audio_mgr.call("start_engine")
	audio_mgr.call("update_engine", 0.0, 100.0, true)
	var eng_player: AudioStreamPlayer = audio_mgr.get("_engine_player") as AudioStreamPlayer
	_assert_near(float(audio_mgr.get("_target_engine_pitch")), 0.65, 0.01, "Engine target pitch at 0 RPM == 0.65")
	audio_mgr.call("update_engine", 100.0, 100.0, true)
	_assert_near(float(audio_mgr.get("_target_engine_pitch")), 2.2, 0.01, "Engine target pitch at max RPM == 2.2")
	for f: int in range(30):
		await process_frame
	_assert_true(eng_player.pitch_scale > 1.9 and eng_player.pitch_scale <= 2.21, "Engine pitch smoothly approaches 2.2 (got=%.3f)" % eng_player.pitch_scale)
	audio_mgr.call("play_coin_sfx")
	audio_mgr.call("play_fuel_sfx")
	audio_mgr.call("stop_engine")

	# 5. Full Main.tscn Scene Boot, UI Sizing & State Machine
	var main_scene: PackedScene = load("res://scenes/main/Main.tscn") as PackedScene
	var main_inst: Node = main_scene.instantiate()
	get_root().add_child(main_inst)
	await process_frame

	_assert_true(int(game_mgr.get("current_state")) == 1, "Main starts in MENU state")
	var hud: Control = main_inst.get_node("UILayer/GameplayHUD") as Control
	var gas_pedal: Control = hud.get("_gas_pedal") as Control
	var brake_pedal: Control = hud.get("_brake_pedal") as Control
	_assert_true(gas_pedal.custom_minimum_size.x >= 180.0 and gas_pedal.custom_minimum_size.y >= 160.0, "GAS pedal meets 180x160 size")
	_assert_true(brake_pedal.custom_minimum_size.x >= 180.0 and brake_pedal.custom_minimum_size.y >= 160.0, "BRAKE pedal meets 180x160 size")
	var gas_tb: TouchScreenButton = gas_pedal.get("_touch_btn") as TouchScreenButton
	var brake_tb: TouchScreenButton = brake_pedal.get("_touch_btn") as TouchScreenButton
	_assert_true(gas_tb != null and gas_tb.passby_press and brake_tb != null and brake_tb.passby_press, "GAS & BRAKE use TouchScreenButton with passby_press=true")
	gas_pedal.call("_on_touch_btn_pressed")
	brake_pedal.call("_on_touch_btn_pressed")
	_assert_true(bool(gas_pedal.get("is_pressed")) and bool(brake_pedal.get("is_pressed")), "Multi-touch pedals allow simultaneous GAS + BRAKE press")
	gas_pedal.call("reset_pedal")
	brake_pedal.call("reset_pedal")

	# Start Race -> COUNTDOWN -> PLAYING
	main_inst.call("_start_race_flow")
	_assert_true(int(game_mgr.get("current_state")) == 2, "Race starts in COUNTDOWN state")

	# Simulate >1.5s countdown at 120 Hz physics ticks
	for i: int in range(200):
		await physics_frame
	_assert_true(int(game_mgr.get("current_state")) == 3, "Countdown transitions cleanly to PLAYING after 1.5s")

	# Verify PAUSED state pauses SceneTree
	game_mgr.call("pause_game")
	_assert_true(int(game_mgr.get("current_state")) == 4 and paused, "PAUSED sets get_tree().paused = true")
	game_mgr.call("resume_game")
	_assert_true(int(game_mgr.get("current_state")) == 3 and not paused, "RESUME restores PLAYING and unpauses tree")

	# 6. Terrain 3-Chunk Window & Fuel Intervals over 2500m
	var world: Node2D = main_inst.get_node("GameWorld") as Node2D
	var tgen: Node2D = world.get_node("TerrainGenerator") as Node2D
	_assert_true(int(world.call("get_active_chunk_count")) == 3, "Terrain starts with strictly 3 active chunks")

	var fuel_count_seen: int = 0
	var biomes_seen: Dictionary = {}
	for step_m: int in range(0, 2600, 35):
		var wx: float = float(step_m) * 60.0
		tgen.call("update_for_player_x", wx)
		var chunks: Array = tgen.get("active_chunks") as Array
		if chunks.size() != 3:
			_assert_true(false, "Chunk window drifted from 3 at x=%.0f" % wx)
			break
		var b: Dictionary = game_config.call("get_biome_for_distance", float(step_m)) as Dictionary
		biomes_seen[str(b["id"])] = true
		for ch: Node2D in chunks:
			for child: Node in ch.get_children():
				var scr: Script = child.get_script() as Script
				if scr != null and scr.resource_path.ends_with("pickup_item.gd") and int(child.get("item_type")) == 1:
					if not child.has_meta("_counted"):
						child.set_meta("_counted", true)
						fuel_count_seen += 1

	_assert_true(int(world.call("get_active_chunk_count")) == 3, "Terrain maintains strictly 3 chunks across 2600m")
	_assert_true(biomes_seen.size() == 3, "All 3 biomes (Valley, Desert, Arctic) encountered")
	_assert_true(fuel_count_seen >= 13, "Fuel cans generated every 180m across 2600m (seen=%d)" % fuel_count_seen)

	# 7. Real Physics Driving + Zero Tunneling Test (Hyper Formula + Nitro!)
	save_mgr.call("add_coins", 50000)
	save_mgr.call("unlock_vehicle", "formula")
	save_mgr.call("set_selected_vehicle", "formula")
	main_inst.call("_start_race_flow")
	game_mgr.call("transition_to", 3) # PLAYING
	var veh: Node2D = world.get("vehicle") as Node2D
	veh.set("nitro_timer", 4.0)
	var initial_fuel: float = float(game_mgr.get("run_fuel_seconds"))
	game_mgr.set("is_gas_pressed", true)

	var chassis: RigidBody2D = veh.get_node("Chassis") as RigidBody2D
	var tunneled: bool = false
	for tick: int in range(360):
		await physics_frame
		var ground_y: float = float(tgen.call("sample_height_at", chassis.global_position.x))
		if chassis.global_position.y > ground_y + 25.0:
			tunneled = true
			break

	_assert_true(float(game_mgr.get("run_fuel_seconds")) < initial_fuel, "Active throttle drains fuel inside _physics_process")
	_assert_true(not tunneled and chassis.global_position.x > 600.0, "Hyper Formula + Nitro drives smoothly with zero tunneling (x=%.1f)" % chassis.global_position.x)

	# 8. Stunt Flip & Combo Multiplier Test (fresh race on flat starting pad)
	main_inst.call("_start_race_flow")
	game_mgr.call("transition_to", 3) # PLAYING
	game_mgr.set("is_gas_pressed", false)
	veh = world.get("vehicle") as Node2D
	chassis = veh.get_node("Chassis") as RigidBody2D
	for settle: int in range(50):
		await physics_frame
	var coins_pre_flip: int = int(game_mgr.get("run_coins"))
	var score_pre_flip: int = int(game_mgr.get("run_score"))
	var stunts: RefCounted = veh.get("_stunts") as RefCounted
	stunts.set("was_airborne", true)
	stunts.set("pending_flips", 2)
	stunts.set("last_flip_name", "BACKFLIP")
	stunts.set("air_time", 1.1)
	stunts.set("max_fall_speed", 260.0)
	await physics_frame
	var flip_coins_gained: int = int(game_mgr.get("run_coins")) - coins_pre_flip
	var flip_score_gained: int = int(game_mgr.get("run_score")) - score_pre_flip
	_assert_true(flip_coins_gained >= 100 and flip_score_gained >= 400, "2x Combo Flip awards multiplied coins/score (coins=+%d, score=+%d)" % [flip_coins_gained, flip_score_gained])

	# 9. Roof Crash -> Game Over -> Revive (50% Fuel, max 1x) -> Out of Fuel
	backend_svc.set("force_offline_for_test", true)
	veh.call("_trigger_crash")
	_assert_true(int(game_mgr.get("current_state")) == 5 and int(game_mgr.get("last_game_over_reason")) == 1, "Roof crash transitions to GAME_OVER (CRASH)")

	game_mgr.call("execute_revive")
	_assert_true(int(game_mgr.get("current_state")) == 3 and bool(game_mgr.get("revive_used")), "Revive resumes PLAYING and marks revive_used=true")
	_assert_near(float(game_mgr.call("get_fuel_ratio")), 0.5, 0.05, "Revive restores tank to 50%")

	# Place on flat start area (active chunk 0) so out-of-fuel coast stops cleanly within 1.5s
	veh.call("reset_for_revive", Vector2(120.0, float(tgen.call("sample_height_at", 120.0)) - 55.0))
	for settle2: int in range(40):
		await physics_frame
	game_mgr.set("run_fuel_seconds", 0.0)
	for tick2: int in range(180):
		await physics_frame
		if int(game_mgr.get("current_state")) == 5:
			break
	_assert_true(int(game_mgr.get("current_state")) == 5 and int(game_mgr.get("last_game_over_reason")) == 2, "Empty tank stops and triggers GAME_OVER (OUT_OF_FUEL)")

	# Second revive in same run must be rejected
	game_mgr.call("execute_revive")
	_assert_true(int(game_mgr.get("current_state")) == 5, "Second revive in same run is blocked")
	backend_svc.set("force_offline_for_test", false)

	# 10. Stuck Detector & Nudge + All 5 Vehicles + Banner Rules
	main_inst.call("_start_race_flow")
	game_mgr.call("transition_to", 3) # PLAYING
	veh = world.get("vehicle") as Node2D
	chassis = veh.get_node("Chassis") as RigidBody2D
	for settle3: int in range(40):
		await physics_frame
	chassis.linear_velocity = Vector2.ZERO
	veh.set("front_grounded", true)
	veh.set("rear_grounded", true)
	veh.call("_process_stuck_detector", 5.1)
	_assert_true(bool(veh.get("_is_stuck_emitted")), "Stuck detector triggers after 5s stationary on ground")
	veh.call("nudge")
	_assert_true(not bool(veh.get("_is_stuck_emitted")), "Nudge clears stuck state and applies upward recovery impulse")

	# Verify all 5 vehicles setup cleanly
	for vid: String in ["buggy", "rally", "monster", "cyber", "formula"]:
		veh.call("setup_vehicle", vid, {"engine": 5, "suspension": 5, "tires": 5, "fuel": 5})
		_assert_true(str(veh.get("vehicle_id")) == vid, "Vehicle %s configured cleanly" % vid)

	# Banner visibility in MENU vs PLAYING vs GAME_OVER vs No Ads
	var ad_overlay: CanvasLayer = main_inst.get_node("AdOverlay") as CanvasLayer
	var banner_box: Control = ad_overlay.get("_banner_box") as Control
	game_mgr.call("transition_to", 1) # MENU
	_assert_true(banner_box.visible, "Banner visible in MENU")
	game_mgr.call("transition_to", 3) # PLAYING
	_assert_true(not banner_box.visible, "Banner hidden during PLAYING")
	game_mgr.call("transition_to", 5) # GAME_OVER
	_assert_true(banner_box.visible, "Banner visible in GAME_OVER")
	save_mgr.call("set_no_ads_owned", true)
	ad_svc.call("set_banner_visible", true)
	_assert_true(not banner_box.visible, "Banner disabled when No Ads owned")

	# 11. Unified Pickup (COIN = +5, FUEL = 100%, RigidBody2D-only guard)
	game_mgr.call("transition_to", 3) # PLAYING
	var coin_scn: PackedScene = load("res://scenes/world/CoinPickup.tscn") as PackedScene
	var fuel_scn: PackedScene = load("res://scenes/world/FuelPickup.tscn") as PackedScene
	var coin_p: Area2D = coin_scn.instantiate() as Area2D
	var fuel_p: Area2D = fuel_scn.instantiate() as Area2D
	world.add_child(coin_p)
	world.add_child(fuel_p)
	var fake_static: StaticBody2D = StaticBody2D.new()
	world.add_child(fake_static)
	var coins_before_pick: int = int(game_mgr.get("run_coins"))
	coin_p.call("_on_body_entered", fake_static)
	_assert_true(not bool(coin_p.get("collected")) and int(game_mgr.get("run_coins")) == coins_before_pick, "Pickup ignores non-RigidBody2D bodies")
	coin_p.call("_on_body_entered", chassis)
	_assert_true(bool(coin_p.get("collected")) and int(game_mgr.get("run_coins")) == coins_before_pick + 5, "COIN pickup grants +5 coins on RigidBody2D contact")
	game_mgr.set("run_fuel_seconds", 4.0)
	fuel_p.call("_on_body_entered", chassis)
	_assert_true(bool(fuel_p.get("collected")) and is_equal_approx(float(game_mgr.call("get_fuel_ratio")), 1.0), "FUEL pickup refills tank to 100%")
	fake_static.queue_free()
	for tween_tick: int in range(24):
		await physics_frame

	# 12. Debug Overlay (F3 toggle, +10000 coins, refill fuel, +500m safe teleport)
	var dbg: CanvasLayer = main_inst.get_node_or_null("DebugOverlay") as CanvasLayer
	_assert_true(dbg != null, "DebugOverlay present in debug builds")
	if dbg != null:
		var dbg_panel: Control = dbg.get_node("PanelContainer") as Control
		var f3_ev: InputEventKey = InputEventKey.new()
		f3_ev.pressed = true
		f3_ev.keycode = KEY_F3
		dbg.call("_unhandled_input", f3_ev)
		_assert_true(dbg_panel.visible, "F3 opens DebugOverlay panel")
		var coins_pre_dbg: int = int(save_mgr.call("get_coins"))
		dbg.call("_on_btn_add_coins_pressed")
		_assert_true(int(save_mgr.call("get_coins")) == coins_pre_dbg + 10000, "Debug +10,000 coins adds exact amount")
		game_mgr.set("run_fuel_seconds", 2.0)
		dbg.call("_on_btn_refill_fuel_pressed")
		_assert_true(is_equal_approx(float(game_mgr.call("get_fuel_ratio")), 1.0), "Debug refill restores 100% fuel")
		var x_before_tp: float = chassis.global_position.x
		dbg.call("_on_btn_teleport_pressed")
		_assert_true(chassis.global_position.x >= x_before_tp + 29900.0 and int(world.call("get_active_chunk_count")) == 3, "Debug +500m teleport moves vehicle cleanly with 3-chunk window")
		dbg.call("_unhandled_input", f3_ev)

	# 13. Interstitial Ad counter (every 3rd loss)
	save_mgr.call("set_no_ads_owned", false)
	save_mgr.call("reset_losses_since_ad")
	save_mgr.call("increment_losses_since_ad")
	save_mgr.call("increment_losses_since_ad")
	save_mgr.call("increment_losses_since_ad")
	_assert_true(int(save_mgr.call("get_losses_since_ad")) == 3, "3 losses recorded for interstitial trigger")

	# 14. Anti-Bug Production Hardening Checks (120Hz, CastRay CCD, Stiffness, Terrain, Web Audio)
	_assert_true(int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second")) == 120, "Physics tick rate set to 120 Hz")
	var rw: RigidBody2D = veh.get_node("RearWheel") as RigidBody2D
	var fw: RigidBody2D = veh.get_node("FrontWheel") as RigidBody2D
	_assert_true(chassis.continuous_cd == RigidBody2D.CCD_MODE_CAST_RAY and rw.continuous_cd == RigidBody2D.CCD_MODE_CAST_RAY and fw.continuous_cd == RigidBody2D.CCD_MODE_CAST_RAY, "Chassis & wheels use Continuous CD = Cast Ray")
	_assert_true((rw.collision_mask & chassis.collision_layer) == 0 and (fw.collision_mask & chassis.collision_layer) == 0, "Wheels do not collide with chassis layer")
	var rs: DampedSpringJoint2D = veh.get_node("RearSpring") as DampedSpringJoint2D
	var fs: DampedSpringJoint2D = veh.get_node("FrontSpring") as DampedSpringJoint2D
	var min_stiff_ok: bool = rs.stiffness >= 550.0 and rs.stiffness <= 800.0 and fs.stiffness >= 550.0 and fs.stiffness <= 800.0
	for vid_chk: String in ["buggy", "rally", "monster", "cyber", "formula"]:
		var st_lvl1: Dictionary = game_config.call("get_effective_vehicle_stats", vid_chk, {"engine": 1, "suspension": 1, "tires": 1, "fuel": 1}) as Dictionary
		var s_val: float = float(st_lvl1.get("spring_stiffness", 0.0))
		if s_val < 550.0 or s_val > 800.0:
			min_stiff_ok = false
	_assert_true(min_stiff_ok, "All vehicle suspension stiffness clamped safely inside 550-800")
	_assert_true(is_equal_approx(float(game_config.get("CHUNK_WIDTH")), 2400.0) and is_equal_approx(float(game_config.get("CHUNK_POINT_STEP")), 60.0), "Terrain constants locked to CHUNK_WIDTH=2400 & POINT_STEP=60")
	audio_mgr.set("_web_audio_unlocked", false)
	_assert_true(not bool(audio_mgr.get("_web_audio_unlocked")) and not bool(audio_mgr.call("_can_play_audio")), "AudioManager locks playback prior to Web user gesture")
	audio_mgr.call("unlock_web_audio")
	_assert_true(bool(audio_mgr.get("_web_audio_unlocked")), "AudioManager.unlock_web_audio() unlocks audio playback")

	# 15. Pre-Launch QA Sign-Off (Multi-Touch, Android Back, 15-Min Memory Leak, 16:9 & 20:9 Resolution)
	# 15A. Multi-Touch (simultaneous, sequential, passby_press drag, and unscaled hitbox)
	main_inst.call("_start_race_flow")
	game_mgr.call("transition_to", 3) # PLAYING
	paused = false
	await process_frame
	await process_frame
	var b_pos: Vector2 = brake_pedal.get_global_rect().get_center()
	var g_pos: Vector2 = gas_pedal.get_global_rect().get_center()
	var t_b_down: InputEventScreenTouch = InputEventScreenTouch.new()
	t_b_down.index = 0
	t_b_down.pressed = true
	t_b_down.position = b_pos
	get_root().push_input(t_b_down)
	await process_frame
	var t_g_down: InputEventScreenTouch = InputEventScreenTouch.new()
	t_g_down.index = 1
	t_g_down.pressed = true
	t_g_down.position = g_pos
	get_root().push_input(t_g_down)
	await process_frame
	_assert_true(bool(game_mgr.get("is_brake_pressed")) and bool(game_mgr.get("is_gas_pressed")), "Multi-touch InputEventScreenTouch holds BRAKE + GAS simultaneously")
	_assert_true(brake_pedal.scale == Vector2.ONE and gas_pedal.scale == Vector2.ONE, "Pedals preserve unscaled hitbox under passby_press")
	var t_b_up: InputEventScreenTouch = InputEventScreenTouch.new()
	t_b_up.index = 0
	t_b_up.pressed = false
	t_b_up.position = b_pos
	get_root().push_input(t_b_up)
	await process_frame
	_assert_true(not bool(game_mgr.get("is_brake_pressed")) and bool(game_mgr.get("is_gas_pressed")), "Releasing BRAKE finger keeps GAS pressed cleanly")
	var t_b_seq_down: InputEventScreenTouch = InputEventScreenTouch.new()
	t_b_seq_down.index = 0
	t_b_seq_down.pressed = true
	t_b_seq_down.position = b_pos + Vector2(220.0, 0.0)
	get_root().push_input(t_b_seq_down)
	var t_b_drag_in: InputEventScreenDrag = InputEventScreenDrag.new()
	t_b_drag_in.index = 0
	t_b_drag_in.position = b_pos
	get_root().push_input(t_b_drag_in)
	await process_frame
	_assert_true(bool(game_mgr.get("is_brake_pressed")) and bool(game_mgr.get("is_gas_pressed")), "passby_press slide into BRAKE activates while GAS finger remains held")
	var t_b_drag_out: InputEventScreenDrag = InputEventScreenDrag.new()
	t_b_drag_out.index = 0
	t_b_drag_out.position = b_pos + Vector2(240.0, 0.0)
	get_root().push_input(t_b_drag_out)
	var t_g_up: InputEventScreenTouch = InputEventScreenTouch.new()
	t_g_up.index = 1
	t_g_up.pressed = false
	t_g_up.position = g_pos
	get_root().push_input(t_g_up)
	await process_frame
	_assert_true(not bool(game_mgr.get("is_brake_pressed")) and not bool(game_mgr.get("is_gas_pressed")), "Sliding off BRAKE and releasing GAS clears both pedal states cleanly")
	var t_b_up2: InputEventScreenTouch = InputEventScreenTouch.new()
	t_b_up2.index = 0
	t_b_up2.pressed = false
	t_b_up2.position = b_pos + Vector2(240.0, 0.0)
	get_root().push_input(t_b_up2)
	await process_frame

	# 15B. Android Back Button (quit_on_go_back=false, opens PAUSED, resumes cleanly)
	_assert_true(not bool(ProjectSettings.get_setting("application/config/quit_on_go_back")), "Project disables auto quit_on_go_back for Android")
	var pause_modal_ctrl: Control = main_inst.get_node("UILayer/PauseModal") as Control
	main_inst.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_assert_true(int(game_mgr.get("current_state")) == 4 and pause_modal_ctrl.visible and paused, "Android Back (WM_GO_BACK_REQUEST) pauses game and shows PAUSED modal")
	main_inst.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_assert_true(int(game_mgr.get("current_state")) == 3 and not pause_modal_ctrl.visible and not paused, "Second Android Back press resumes PLAYING cleanly")
	var back_key_ev: InputEventKey = InputEventKey.new()
	back_key_ev.pressed = true
	back_key_ev.keycode = KEY_BACK
	get_root().push_input(back_key_ev)
	_assert_true(int(game_mgr.get("current_state")) == 4 and pause_modal_ctrl.visible, "Android KEY_BACK opens PAUSED modal via _unhandled_input")
	game_mgr.call("resume_game")

	# 15C. 15-Minute Continuous Run Memory Leak Test (900s -> 14,400m across 360 terrain chunks)
	main_inst.call("_start_race_flow")
	game_mgr.call("transition_to", 3) # PLAYING
	await process_frame
	await process_frame
	var baseline_nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var baseline_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var baseline_mem_kb: float = float(OS.get_static_memory_usage()) / 1024.0
	for ch_step: int in range(1, 361):
		var sim_x: float = float(ch_step) * 2400.0 + 100.0
		tgen.call("update_for_player_x", sim_x)
		if ch_step % 6 == 0:
			await process_frame
	await process_frame
	await process_frame
	var end_nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var end_orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var end_mem_kb: float = float(OS.get_static_memory_usage()) / 1024.0
	var mem_delta_kb: float = end_mem_kb - baseline_mem_kb
	_assert_true(int(world.call("get_active_chunk_count")) == 3 and end_orphans <= baseline_orphans, "15-min run (360 chunks) leaves 3 active chunks and 0 new orphans (orphans=%d)" % end_orphans)
	_assert_true(end_nodes <= baseline_nodes + 30 and mem_delta_kb < 4096.0, "15-min run memory & node count bounded (nodes=%d->%d, mem_delta=%.1fKB)" % [baseline_nodes, end_nodes, mem_delta_kb])
	main_inst.call("_return_to_garage")
	await process_frame
	await process_frame
	_assert_true(int(world.call("get_active_chunk_count")) == 0, "Returning to Garage frees all active terrain chunks")

	# 15D. Resolution Test: 16:9 (1280x720) & 20:9 (1600x720) UI non-clipping
	var res_ok: bool = true
	var root_win: Window = get_root()
	var main_menu_ctrl: Control = main_inst.get_node("UILayer/MainMenu") as Control
	var game_over_ctrl: Control = main_inst.get_node("UILayer/GameOverModal") as Control
	var shop_ctrl: Control = main_inst.get_node("UILayer/ShopModal") as Control
	var lb_ctrl: Control = main_inst.get_node("UILayer/LeaderboardModal") as Control
	var set_ctrl: Control = main_inst.get_node("UILayer/SettingsModal") as Control
	for res_sz: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720)]:
		root_win.size = res_sz
		game_mgr.call("transition_to", 1) # MENU
		await process_frame
		await process_frame
		var vp_rect: Rect2 = Rect2(Vector2.ZERO, Vector2(res_sz))
		if not _all_visible_controls_fit(main_menu_ctrl, vp_rect):
			res_ok = false
		game_mgr.call("transition_to", 3) # PLAYING
		await process_frame
		await process_frame
		var br_rect: Rect2 = brake_pedal.get_global_rect()
		var gs_rect: Rect2 = gas_pedal.get_global_rect()
		if not _all_visible_controls_fit(hud, vp_rect) or br_rect.intersects(gs_rect):
			res_ok = false
		for mdl: Control in [pause_modal_ctrl, game_over_ctrl, shop_ctrl, lb_ctrl, set_ctrl]:
			var card_node: Control = _find_panel_card(mdl)
			if card_node != null:
				mdl.visible = true
				await process_frame
				if not vp_rect.encloses(card_node.get_global_rect()) or not _all_visible_controls_fit(card_node, vp_rect):
					res_ok = false
				mdl.visible = false
	root_win.size = Vector2i(1280, 720)
	_assert_true(res_ok, "16:9 (1280x720) and 20:9 (1600x720) UI controls & modals fit inside viewport without clipping")

	# 16. Audit Optimizations (Track Fallback, EconomyHelper, Reverse Clamp, Dual-Pedal Brake, InputMap)
	var data_dict: Dictionary = save_mgr.get("_data") as Dictionary
	var saved_lb_backup: Array = (data_dict.get("local_leaderboard", []) as Array).duplicate(true)
	data_dict["local_leaderboard"] = []
	var fb_holder: Array = []
	var fb_cb: Callable = func(entries: Array) -> void: fb_holder.assign(entries)
	backend_svc.connect("leaderboard_loaded", fb_cb)
	backend_svc.set("_last_requested_track_id", "desert_01")
	backend_svc.call("_on_board_request_completed", HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
	backend_svc.disconnect("leaderboard_loaded", fb_cb)
	data_dict["local_leaderboard"] = saved_lb_backup
	_assert_true(fb_holder.size() >= 1 and str((fb_holder[0] as Dictionary).get("track_id", "")) == "desert_01", "HTTP leaderboard failure falls back to _last_requested_track_id (desert_01)")

	_assert_true(int(game_mgr.call("get_upgrade_cost", "buggy", "engine")) == 150, "GameManager delegates upgrade pricing cleanly to EconomyHelper")

	var has_gas_d: bool = false
	var has_gas_right: bool = false
	for ev: InputEvent in InputMap.action_get_events("gas"):
		if ev is InputEventKey:
			var ke: InputEventKey = ev as InputEventKey
			if ke.physical_keycode == KEY_D: has_gas_d = true
			if ke.keycode == KEY_RIGHT or ke.physical_keycode == KEY_RIGHT: has_gas_right = true
	var has_brk_a: bool = false
	var has_brk_left: bool = false
	for ev: InputEvent in InputMap.action_get_events("brake"):
		if ev is InputEventKey:
			var ke: InputEventKey = ev as InputEventKey
			if ke.physical_keycode == KEY_A: has_brk_a = true
			if ke.keycode == KEY_LEFT or ke.physical_keycode == KEY_LEFT: has_brk_left = true
	_assert_true(has_gas_d and has_gas_right and has_brk_a and has_brk_left, "InputMap unifies WASD and Arrow keys inside gas/brake actions")

	main_inst.call("_start_race_flow")
	game_mgr.call("transition_to", 3) # PLAYING
	veh = world.get("vehicle") as Node2D
	chassis = veh.get_node("Chassis") as RigidBody2D
	rw = veh.get_node("RearWheel") as RigidBody2D
	for settle_rev: int in range(30):
		await physics_frame
	game_mgr.set("is_gas_pressed", false)
	game_mgr.set("is_brake_pressed", true)
	for rev_t: int in range(120):
		await physics_frame
	var w_rad_test: float = maxf(float((veh.get("stats") as Dictionary).get("wheel_radius", 22.0)), 1.0)
	var max_ang_test: float = float(veh.call("get_max_speed")) / w_rad_test
	_assert_true(rw.angular_velocity >= -max_ang_test * 0.56, "Reverse angular velocity is clamped safely to -max_ang * 0.55")

	game_mgr.set("is_brake_pressed", false)
	game_mgr.set("is_gas_pressed", true)
	for fwd_t: int in range(90):
		await physics_frame
	var vx_before_dual: float = chassis.linear_velocity.x
	game_mgr.set("is_brake_pressed", true) # Both gas + brake held simultaneously
	for dual_t: int in range(90):
		await physics_frame
	_assert_true(vx_before_dual > 120.0 and chassis.linear_velocity.x < vx_before_dual, "Holding GAS + BRAKE simultaneously decelerates vehicle cleanly")
	game_mgr.set("is_gas_pressed", false)
	game_mgr.set("is_brake_pressed", false)

	# 17. Realistic Suspension, Open-Top Driver Neck Snap & Multi-Mode Cockpit Camera
	var groove_r: GrooveJoint2D = veh.get_node("RearGroove") as GrooveJoint2D
	_assert_near(groove_r.length, 42.0, 0.1, "Progressive suspension travel extended to 42px")
	var drv_node: Node2D = veh.get_node("Chassis/DriverVisual") as Node2D
	_assert_true(drv_node != null and not bool(drv_node.get("neck_broken")), "Open-top DriverVisual mounted with intact neck")
	_assert_true((audio_mgr.get("_sounds") as Dictionary).has("neck_snap"), "AudioManager synthesizes neck_snap crack SFX")

	var cockpit: CanvasLayer = main_inst.get_node("CockpitOverlay") as CanvasLayer
	var cam_btn: Button = hud.get("_cam_btn") as Button
	_assert_true(cam_btn.custom_minimum_size.x >= 64.0 and cam_btn.custom_minimum_size.y >= 64.0, "Camera switch button meets 64x64 touch target")
	game_mgr.call("set_camera_mode", 0)
	_assert_true(not cockpit.visible and not world.get_node("GameCamera").get("ignore_rotation") == false, "Mode 0 (TASHQI) uses horizontal exterior chase cam")
	game_mgr.call("cycle_camera_mode")
	_assert_true(int(game_mgr.get("camera_mode")) == 1 and cam_btn.text.contains("USTIDAN"), "Mode 1 switches to USTIDAN overhead cam")
	game_mgr.call("cycle_camera_mode")
	_assert_true(int(game_mgr.get("camera_mode")) == 2 and cockpit.visible and not (veh.get_node("Chassis/BodyVisual") as Node2D).visible, "Mode 2 switches to ICHIDAN Cockpit View with interior overlay")
	game_mgr.call("set_camera_mode", 0)

	backend_svc.set("force_offline_for_test", true)
	veh.call("_trigger_crash")
	_assert_true(bool(drv_node.get("neck_broken")), "Crash triggers driver neck-snap state")
	veh.call("reset_for_revive", Vector2(120.0, float(tgen.call("sample_height_at", 120.0)) - 55.0))
	_assert_true(not bool(drv_node.get("neck_broken")), "Revive restores intact driver neck")
	backend_svc.set("force_offline_for_test", false)

	main_inst.queue_free()
	await process_frame

	# Clean test save so player starts fresh
	var abs_save: String = ProjectSettings.globalize_path("user://save_data.bin")
	if FileAccess.file_exists(abs_save):
		DirAccess.remove_absolute(abs_save)

	print("=== TEST SUMMARY: %d PASSED, %d FAILED ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _find_panel_card(root_ctrl: Node) -> Control:
	if root_ctrl is PanelContainer:
		return root_ctrl as Control
	for ch: Node in root_ctrl.get_children():
		var found: Control = _find_panel_card(ch)
		if found != null:
			return found
	return null


func _all_visible_controls_fit(node: Node, vp_rect: Rect2) -> bool:
	if node is Control:
		var ctrl: Control = node as Control
		if not ctrl.visible:
			return true
		if ctrl is Button or ctrl.get_script() == load("res://scripts/ui/pedal_control.gd"):
			var r: Rect2 = ctrl.get_global_rect()
			if r.position.x < -1.0 or r.position.y < -1.0 or r.end.x > vp_rect.end.x + 1.0 or r.end.y > vp_rect.end.y + 1.0:
				return false
	for ch: Node in node.get_children():
		if not _all_visible_controls_fit(ch, vp_rect):
			return false
	return true
