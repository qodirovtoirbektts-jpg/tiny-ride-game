extends Node

## Async Supabase REST sync (Cloud Save, per-track leaderboard, remote_config) with offline-first fallback.

signal leaderboard_loaded(entries: Array)
signal remote_config_loaded(config: Dictionary)
signal sync_completed(success: bool, message: String)
signal score_submitted(success: bool, message: String)

const DEFAULT_TRACK_ID: String = "valley_01"

var force_offline_for_test: bool = false
var remote_ad_settings: Dictionary = {"interstitial_frequency": 3, "reward_multiplier": 2}
var remote_daily_bonus: Dictionary = {"coins": 250}

var _last_network_ok: bool = true
var _http_sync: HTTPRequest
var _http_board: HTTPRequest
var _http_config: HTTPRequest
var _http_submit: HTTPRequest
var _pending_sync: bool = false
var _last_requested_track_id: String = DEFAULT_TRACK_ID


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_http_sync = _make_http_client(_on_sync_request_completed)
	_http_board = _make_http_client(_on_board_request_completed)
	_http_config = _make_http_client(_on_config_request_completed)
	_http_submit = _make_http_client(_on_submit_request_completed)
	fetch_remote_config()


func _make_http_client(handler: Callable) -> HTTPRequest:
	var req: HTTPRequest = HTTPRequest.new()
	req.timeout = 8.0
	add_child(req)
	req.request_completed.connect(handler)
	return req


func is_online() -> bool:
	if force_offline_for_test:
		return false
	if OS.has_feature("web") and JavaScriptBridge != null:
		var nav_online: Variant = JavaScriptBridge.eval("Boolean(navigator.onLine)")
		return bool(nav_online) and _last_network_ok
	return _has_active_network_interface() and _last_network_ok


func _has_active_network_interface() -> bool:
	for addr: String in IP.get_local_addresses():
		if addr != "127.0.0.1" and addr != "::1" and not addr.begins_with("169.254.") and not addr.begins_with("fe80:") and not addr.is_empty():
			return true
	return false


func is_supabase_configured() -> bool:
	return not GameConfig.supabase_url.strip_edges().is_empty() and not GameConfig.supabase_anon_key.strip_edges().is_empty()


static func validate_score_ratio(distance_m: float, score: int) -> bool:
	if distance_m < 0.0 or score < 0:
		return false
	return float(score) <= maxf(distance_m, 10.0) * 120.0 + 2500.0


func _supabase_headers(include_json: bool = false) -> PackedStringArray:
	var h: PackedStringArray = PackedStringArray([
		"apikey: " + GameConfig.supabase_anon_key,
		"Authorization: Bearer " + GameConfig.supabase_anon_key,
	])
	if include_json:
		h.append("Content-Type: application/json")
		h.append("Prefer: return=minimal")
	return h


func sync_player_progress() -> void:
	if not is_online() or not is_supabase_configured():
		_pending_sync = true
		return
	if _http_sync.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_pending_sync = true
		return

	var base_url: String = GameConfig.supabase_url.trim_suffix("/")
	var endpoint: String = "%s/rest/v1/rpc/upsert_player_progress" % base_url
	var payload: Dictionary = {
		"p_device_id": SaveManager.get_player_uuid(),
		"p_username": SaveManager.get_player_name(),
		"p_coins": SaveManager.get_coins(),
		"p_selected_vehicle": SaveManager.get_selected_vehicle(),
		"p_unlocked_vehicles": SaveManager.get_unlocked_vehicles(),
		"p_upgrades": SaveManager.get_all_upgrades(),
		"p_no_ads": SaveManager.is_no_ads_owned(),
	}
	var err: Error = _http_sync.request(endpoint, _supabase_headers(true), HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		_pending_sync = true
		sync_completed.emit(false, error_string(err))


func sync_profile() -> void:
	sync_player_progress()


func fetch_leaderboard(track_id: String = DEFAULT_TRACK_ID, limit: int = 50) -> void:
	var clean_track: String = track_id.strip_edges()
	_last_requested_track_id = clean_track if not clean_track.is_empty() else DEFAULT_TRACK_ID
	if not is_online() or not is_supabase_configured():
		leaderboard_loaded.emit(_build_merged_local_leaderboard(_last_requested_track_id))
		return
	if _http_board.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		leaderboard_loaded.emit(_build_merged_local_leaderboard(_last_requested_track_id))
		return
	var base_url: String = GameConfig.supabase_url.trim_suffix("/")
	var endpoint: String = "%s/rest/v1/leaderboard?select=device_id,username,track_id,best_distance,best_score,vehicle_used&track_id=eq.%s&order=best_score.desc,best_distance.desc&limit=%d" % [base_url, _last_requested_track_id, limit]
	if _http_board.request(endpoint, _supabase_headers(), HTTPClient.METHOD_GET) != OK:
		leaderboard_loaded.emit(_build_merged_local_leaderboard(_last_requested_track_id))


func fetch_remote_config() -> void:
	if not is_online() or not is_supabase_configured():
		return
	if _http_config.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var base_url: String = GameConfig.supabase_url.trim_suffix("/")
	var endpoint: String = "%s/rest/v1/remote_config?select=key,value" % base_url
	_http_config.request(endpoint, _supabase_headers(), HTTPClient.METHOD_GET)


func submit_run_score(distance_m: float, score: int, vehicle_id: String, track_id: String = DEFAULT_TRACK_ID) -> void:
	if not validate_score_ratio(distance_m, score):
		score_submitted.emit(false, "Anti-cheat rejected run payload")
		return
	if not is_online() or not is_supabase_configured():
		return
	if _http_submit.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var base_url: String = GameConfig.supabase_url.trim_suffix("/")
	var endpoint: String = "%s/functions/v1/submit-score" % base_url
	var payload: Dictionary = {
		"device_id": SaveManager.get_player_uuid(),
		"username": SaveManager.get_player_name(),
		"track_id": track_id,
		"distance": roundi(distance_m),
		"score": score,
		"vehicle_used": vehicle_id,
	}
	var err: Error = _http_submit.request(endpoint, _supabase_headers(true), HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		score_submitted.emit(false, error_string(err))


func submit_run_result(track_id: String, distance: int, score: int, vehicle_used: String) -> void:
	submit_run_score(float(distance), score, vehicle_used, track_id)


func _build_merged_local_leaderboard(track_id: String) -> Array:
	var board: Array = SaveManager.get_local_leaderboard()
	if board.is_empty():
		board.append({
			"device_id": SaveManager.get_player_uuid(),
			"username": SaveManager.get_player_name(),
			"track_id": track_id,
			"best_distance": SaveManager.get_best_distance(),
			"best_score": SaveManager.get_best_score(),
			"vehicle_used": SaveManager.get_selected_vehicle(),
		})
	return board


func _on_sync_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_last_network_ok = result == HTTPRequest.RESULT_SUCCESS
	if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
		_pending_sync = false
		sync_completed.emit(true, "Synced")
	else:
		sync_completed.emit(false, "HTTP %d: %s" % [response_code, body.get_string_from_utf8()])


func _on_board_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_last_network_ok = result == HTTPRequest.RESULT_SUCCESS
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_ARRAY:
			leaderboard_loaded.emit(parsed as Array)
			return
	leaderboard_loaded.emit(_build_merged_local_leaderboard(_last_requested_track_id))


func _on_config_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_ARRAY:
		return
	var out: Dictionary = {}
	for item: Variant in parsed as Array:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = item as Dictionary
		var k: String = str(row.get("key", ""))
		var v: Variant = row.get("value", {})
		if k == "ad_settings" and typeof(v) == TYPE_DICTIONARY:
			remote_ad_settings = v as Dictionary
		elif k == "daily_bonus" and typeof(v) == TYPE_DICTIONARY:
			remote_daily_bonus = v as Dictionary
		out[k] = v
	remote_config_loaded.emit(out)


func _on_submit_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_last_network_ok = result == HTTPRequest.RESULT_SUCCESS
	var ok: bool = result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300
	score_submitted.emit(ok, "OK" if ok else "HTTP %d: %s" % [response_code, body.get_string_from_utf8()])
