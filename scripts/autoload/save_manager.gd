extends Node

## Encrypted offline-first persistence (user://save_data.bin) and Web localStorage UUID support.

signal data_changed
signal coins_changed(new_coins: int)
signal profile_changed(new_name: String)

const Migrator: Script = preload("res://scripts/data/save_migrator.gd")
const SAVE_PATH: String = "user://save_data.bin"
const SAVE_SECRET: String = "TR_O2_2026_Secure_Key_9fA4!xQ"

var _data: Dictionary = {}


func _ready() -> void:
	load_game()


func load_game() -> void:
	_data = Migrator.build_default_data()
	if not FileAccess.file_exists(SAVE_PATH):
		save_game()
		return
	var file: FileAccess = FileAccess.open_encrypted_with_pass(SAVE_PATH, FileAccess.READ, SAVE_SECRET)
	if file == null:
		push_warning("SaveManager: Could not decrypt save file; resetting defaults.")
		save_game()
		return
	var raw_var: Variant = file.get_var(false)
	file.close()
	if typeof(raw_var) != TYPE_DICTIONARY:
		save_game()
		return
	Migrator.merge_loaded_data(_data, raw_var as Dictionary)
	if not is_vehicle_unlocked(get_selected_vehicle()):
		_data["selected_vehicle"] = "buggy"
	if str(_data.get("player_uuid", "")).is_empty():
		_data["player_uuid"] = Migrator.resolve_or_create_uuid()
	data_changed.emit()


func save_game() -> void:
	var file: FileAccess = FileAccess.open_encrypted_with_pass(SAVE_PATH, FileAccess.WRITE, SAVE_SECRET)
	if file == null:
		push_error("SaveManager: Failed to open save file: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_var(_data, false)
	file.close()


func get_player_uuid() -> String:
	return str(_data.get("player_uuid", ""))


func get_player_name() -> String:
	return str(_data.get("player_name", "Racer"))


func set_player_name(new_name: String) -> void:
	var trimmed: String = new_name.strip_edges().substr(0, 18)
	if trimmed.is_empty():
		return
	_data["player_name"] = trimmed
	save_game()
	profile_changed.emit(trimmed)
	data_changed.emit()


func get_coins() -> int:
	return int(_data.get("coins", 0))


func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	_data["coins"] = get_coins() + amount
	save_game()
	coins_changed.emit(get_coins())
	data_changed.emit()


func spend_coins(amount: int) -> bool:
	if amount < 0 or get_coins() < amount:
		return false
	_data["coins"] = get_coins() - amount
	save_game()
	coins_changed.emit(get_coins())
	data_changed.emit()
	return true


func get_selected_vehicle() -> String:
	return str(_data.get("selected_vehicle", "buggy"))


func set_selected_vehicle(vehicle_id: String) -> void:
	if not GameConfig.VEHICLES.has(vehicle_id) or not is_vehicle_unlocked(vehicle_id):
		return
	_data["selected_vehicle"] = vehicle_id
	save_game()
	data_changed.emit()


func is_vehicle_unlocked(vehicle_id: String) -> bool:
	var unlocked: Array = _data.get("unlocked_vehicles", ["buggy"]) as Array
	return unlocked.has(vehicle_id)


func unlock_vehicle(vehicle_id: String) -> bool:
	if not GameConfig.VEHICLES.has(vehicle_id):
		return false
	if is_vehicle_unlocked(vehicle_id):
		return true
	var cost: int = int((GameConfig.VEHICLES[vehicle_id] as Dictionary).get("cost", 0))
	if not spend_coins(cost):
		return false
	var unlocked: Array = _data.get("unlocked_vehicles", ["buggy"]) as Array
	unlocked.append(vehicle_id)
	_data["unlocked_vehicles"] = unlocked
	_data["selected_vehicle"] = vehicle_id
	save_game()
	data_changed.emit()
	return true


func get_vehicle_upgrades(vehicle_id: String) -> Dictionary:
	var all_up: Dictionary = _data.get("upgrades", {}) as Dictionary
	return all_up[vehicle_id] as Dictionary if all_up.has(vehicle_id) else Migrator.get_default_upgrades()


func get_unlocked_vehicles() -> Array:
	return (_data.get("unlocked_vehicles", ["buggy"]) as Array).duplicate()


func get_all_upgrades() -> Dictionary:
	return (_data.get("upgrades", {}) as Dictionary).duplicate(true)


func get_upgrade_level(vehicle_id: String, upgrade_key: String) -> int:
	return clampi(int(get_vehicle_upgrades(vehicle_id).get(upgrade_key, 1)), 1, GameConfig.MAX_UPGRADE_LEVEL)


func upgrade_vehicle_stat(vehicle_id: String, upgrade_key: String) -> bool:
	if not is_vehicle_unlocked(vehicle_id) or not GameConfig.UPGRADE_KEYS.has(upgrade_key):
		return false
	var current_lvl: int = get_upgrade_level(vehicle_id, upgrade_key)
	if current_lvl >= GameConfig.MAX_UPGRADE_LEVEL:
		return false
	if not spend_coins(GameConfig.get_upgrade_cost(current_lvl)):
		return false
	var all_up: Dictionary = _data["upgrades"] as Dictionary
	var vu: Dictionary = all_up.get(vehicle_id, Migrator.get_default_upgrades()) as Dictionary
	vu[upgrade_key] = current_lvl + 1
	all_up[vehicle_id] = vu
	_data["upgrades"] = all_up
	save_game()
	data_changed.emit()
	return true


func get_best_distance() -> float:
	return float(_data.get("best_distance", 0.0))


func get_best_score() -> int:
	return int(_data.get("best_score", 0))


func record_run_result(distance_meters: float, score: int, flips_count: int) -> void:
	_data["total_runs"] = int(_data.get("total_runs", 0)) + 1
	_data["total_flips"] = int(_data.get("total_flips", 0)) + flips_count
	if distance_meters > get_best_distance():
		_data["best_distance"] = snappedf(distance_meters, 0.1)
	if score > get_best_score():
		_data["best_score"] = score
	Migrator.record_local_leaderboard_entry(_data, distance_meters, score)
	save_game()
	data_changed.emit()


func get_local_leaderboard() -> Array:
	return (_data.get("local_leaderboard", []) as Array).duplicate(true)


func is_no_ads_owned() -> bool:
	return bool(_data.get("no_ads", false))


func set_no_ads_owned(owned: bool) -> void:
	_data["no_ads"] = owned
	save_game()
	data_changed.emit()


func get_losses_since_ad() -> int:
	return int(_data.get("losses_since_ad", 0))


func increment_losses_since_ad() -> int:
	var next_val: int = get_losses_since_ad() + 1
	_data["losses_since_ad"] = next_val
	save_game()
	return next_val


func reset_losses_since_ad() -> void:
	_data["losses_since_ad"] = 0
	save_game()


func get_setting(key: String) -> bool:
	return bool((_data.get("settings", {}) as Dictionary).get(key, true))


func set_setting(key: String, value: bool) -> void:
	var settings: Dictionary = _data.get("settings", {}) as Dictionary
	settings[key] = value
	_data["settings"] = settings
	save_game()
	data_changed.emit()
