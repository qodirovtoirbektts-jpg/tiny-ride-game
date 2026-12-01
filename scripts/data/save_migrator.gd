extends RefCounted

## Schema defaults, UUID generation, migration merging, and local leaderboard sorting.

const WEB_UUID_KEY: String = "tiny_ride_player_uuid"


static func get_default_upgrades() -> Dictionary:
	return {"engine": 1, "suspension": 1, "tires": 1, "fuel": 1}


static func build_default_data() -> Dictionary:
	var upgrades_map: Dictionary = {}
	for vid: String in GameConfig.VEHICLE_ORDER:
		upgrades_map[vid] = get_default_upgrades()
	return {
		"version": 1,
		"player_uuid": resolve_or_create_uuid(),
		"player_name": "Racer_" + str(randi_range(100, 999)),
		"coins": 0,
		"selected_vehicle": "buggy",
		"unlocked_vehicles": ["buggy"],
		"upgrades": upgrades_map,
		"best_distance": 0.0,
		"best_score": 0,
		"total_runs": 0,
		"total_flips": 0,
		"no_ads": false,
		"losses_since_ad": 0,
		"settings": {"sfx": true, "music": true, "vibration": true},
		"local_leaderboard": [],
	}


static func resolve_or_create_uuid() -> String:
	if OS.has_feature("web") and JavaScriptBridge != null:
		var existing: Variant = JavaScriptBridge.eval("window.localStorage.getItem('" + WEB_UUID_KEY + "')")
		if typeof(existing) == TYPE_STRING and not str(existing).is_empty():
			return str(existing)
		var generated: String = generate_uuid_v4()
		JavaScriptBridge.eval("window.localStorage.setItem('" + WEB_UUID_KEY + "', '" + generated + "')")
		return generated
	var os_id: String = OS.get_unique_id()
	return os_id.sha256_text().substr(0, 32) if not os_id.is_empty() else generate_uuid_v4()


static func generate_uuid_v4() -> String:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var bytes: PackedByteArray = PackedByteArray()
	for i: int in range(16):
		bytes.append(rng.randi_range(0, 255))
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex: String = bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]


static func merge_loaded_data(target: Dictionary, loaded: Dictionary) -> void:
	for key: Variant in loaded.keys():
		var k: String = str(key)
		if k == "upgrades" and typeof(loaded[key]) == TYPE_DICTIONARY:
			var loaded_up: Dictionary = loaded[key] as Dictionary
			var target_up: Dictionary = target["upgrades"] as Dictionary
			for vid: String in GameConfig.VEHICLE_ORDER:
				if loaded_up.has(vid) and typeof(loaded_up[vid]) == TYPE_DICTIONARY:
					var vu: Dictionary = loaded_up[vid] as Dictionary
					var clean_vu: Dictionary = get_default_upgrades()
					for uk: String in GameConfig.UPGRADE_KEYS:
						clean_vu[uk] = clampi(int(vu.get(uk, 1)), 1, GameConfig.MAX_UPGRADE_LEVEL)
					target_up[vid] = clean_vu
		elif k == "settings" and typeof(loaded[key]) == TYPE_DICTIONARY:
			var loaded_s: Dictionary = loaded[key] as Dictionary
			var target_s: Dictionary = target["settings"] as Dictionary
			for sk: String in ["sfx", "music", "vibration"]:
				if loaded_s.has(sk):
					target_s[sk] = bool(loaded_s[sk])
		elif target.has(k):
			target[k] = loaded[key]


static func record_local_leaderboard_entry(data: Dictionary, distance_meters: float, score: int) -> void:
	var board: Array = data.get("local_leaderboard", []) as Array
	var uuid: String = str(data.get("player_uuid", ""))
	var p_name: String = str(data.get("player_name", "Racer"))
	var veh: String = str(data.get("selected_vehicle", "buggy"))
	var updated: bool = false

	for i: int in range(board.size()):
		var row: Dictionary = board[i] as Dictionary
		var row_id: String = str(row.get("device_id", row.get("player_uuid", "")))
		if row_id == uuid:
			row["device_id"] = uuid
			row["username"] = p_name
			if distance_meters > float(row.get("best_distance", 0.0)):
				row["best_distance"] = snappedf(distance_meters, 0.1)
				row["vehicle_used"] = veh
			if score > int(row.get("best_score", 0)):
				row["best_score"] = score
			board[i] = row
			updated = true
			break

	if not updated:
		board.append({
			"device_id": uuid,
			"username": p_name,
			"track_id": "valley_01",
			"best_distance": snappedf(distance_meters, 0.1),
			"best_score": score,
			"vehicle_used": veh,
		})

	board.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("best_distance", 0.0)) > float(b.get("best_distance", 0.0))
	)
	if board.size() > 20:
		board.resize(20)
	data["local_leaderboard"] = board
