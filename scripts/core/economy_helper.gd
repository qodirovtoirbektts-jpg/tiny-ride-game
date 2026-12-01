extends RefCounted

## Upgrade cost, snapshot, balance, and transaction helpers extracted from GameManager.


static func get_upgrade_cost(level: int) -> int:
	return GameConfig.get_upgrade_cost(level)


static func get_vehicle_upgrade_cost(vid: String, ukey: String) -> int:
	var lvl: int = SaveManager.get_upgrade_level(vid, ukey)
	if lvl >= GameConfig.MAX_UPGRADE_LEVEL:
		return -1
	return GameConfig.get_upgrade_cost(lvl)


static func get_garage_snapshot(vid: String) -> Dictionary:
	var upgrades: Dictionary = SaveManager.get_vehicle_upgrades(vid)
	var costs: Dictionary = {}
	for ukey: String in GameConfig.UPGRADE_KEYS:
		costs[ukey] = GameConfig.get_upgrade_cost(SaveManager.get_upgrade_level(vid, ukey))
	return {
		"player_name": SaveManager.get_player_name(),
		"coins": SaveManager.get_coins(),
		"best_distance": SaveManager.get_best_distance(),
		"vehicle_order": GameConfig.VEHICLE_ORDER,
		"selected_vehicle": SaveManager.get_selected_vehicle(),
		"spec": GameConfig.get_vehicle_spec(vid),
		"unlocked": SaveManager.is_vehicle_unlocked(vid),
		"upgrades": upgrades,
		"effective_stats": GameConfig.get_effective_vehicle_stats(vid, upgrades),
		"upgrade_keys": GameConfig.UPGRADE_KEYS,
		"upgrade_meta": GameConfig.UPGRADE_META,
		"max_upgrade_level": GameConfig.MAX_UPGRADE_LEVEL,
		"upgrade_costs": costs,
	}


static func get_shop_snapshot() -> Dictionary:
	return {
		"packs": GameConfig.SHOP_PACKS,
		"free_ad_coins": GameConfig.SHOP_FREE_AD_COINS,
		"no_ads_price": GameConfig.SHOP_NO_ADS_PRICE_LABEL,
		"no_ads_owned": SaveManager.is_no_ads_owned(),
		"can_watch_ad": AdService.can_show_rewarded(),
	}


static func unlock_vehicle(vid: String) -> bool:
	var ok: bool = SaveManager.unlock_vehicle(vid)
	if ok:
		BackendService.sync_player_progress()
	return ok


static func upgrade_vehicle_stat(vid: String, ukey: String) -> bool:
	var ok: bool = SaveManager.upgrade_vehicle_stat(vid, ukey)
	if ok:
		BackendService.sync_player_progress()
	return ok


static func award_run_coins(value: int) -> int:
	if value <= 0:
		return 0
	SaveManager.add_coins(value)
	return value * 5


static func compute_double_coins_bonus(run_coins: int) -> int:
	var mult: int = maxi(int(BackendService.remote_ad_settings.get("reward_multiplier", 2)), 2)
	var bonus: int = run_coins * (mult - 1)
	SaveManager.add_coins(bonus)
	BackendService.sync_player_progress()
	return bonus


static func grant_free_ad_coins() -> void:
	SaveManager.add_coins(GameConfig.SHOP_FREE_AD_COINS)
	BackendService.sync_player_progress()


static func purchase_coin_pack(amount: int) -> void:
	SaveManager.add_coins(amount)
	BackendService.sync_player_progress()


static func purchase_no_ads() -> void:
	SaveManager.set_no_ads_owned(true)
	AdService.set_banner_visible(false)
	BackendService.sync_player_progress()


static func apply_state_effects(new_state: int) -> void:
	match new_state:
		0: # BOOT
			AdService.set_banner_visible(false)
		1: # MENU
			AudioManager.stop_engine()
			AudioManager.set_wind_intensity(0.0)
			AudioManager.play_menu_music()
			AdService.set_banner_visible(true)
		2: # COUNTDOWN
			AudioManager.start_engine()
			AudioManager.set_wind_intensity(0.0)
			AdService.set_banner_visible(false)
		3: # PLAYING
			AudioManager.start_engine()
			AudioManager.play_race_music()
			AdService.set_banner_visible(false)
		4: # PAUSED
			AudioManager.stop_engine()
			AudioManager.set_wind_intensity(0.0)
			SaveManager.save_game()
		5: # GAME_OVER
			AudioManager.stop_engine()
			AudioManager.set_wind_intensity(0.0)
			AdService.set_banner_visible(true)


static func get_active_fuel_capacity() -> float:
	var vid: String = SaveManager.get_selected_vehicle()
	var stats: Dictionary = GameConfig.get_effective_vehicle_stats(vid, SaveManager.get_vehicle_upgrades(vid))
	return float(stats["fuel_seconds"])


static func finalize_game_over(distance_m: float, score: int, flips: int) -> void:
	SaveManager.record_run_result(distance_m, score, flips)
	SaveManager.increment_losses_since_ad()
	BackendService.submit_run_score(distance_m, score, SaveManager.get_selected_vehicle())
	BackendService.sync_player_progress()
