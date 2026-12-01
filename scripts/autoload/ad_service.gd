extends Node

## AdMob abstraction with Banner (Menu/GameOver only), Interstitial (every 3rd loss), and Rewarded (2X Coins & Revive).

signal banner_visibility_changed(visible: bool)
signal simulated_ad_requested(ad_kind: String, duration_sec: float)

var _native_admob: Object = null
var _pending_rewarded_callback: Callable
var _pending_interstitial_callback: Callable


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_detect_native_admob()


func _detect_native_admob() -> void:
	if Engine.has_singleton("PoingGodotAdMob"):
		_native_admob = Engine.get_singleton("PoingGodotAdMob")
	elif Engine.has_singleton("GodotAdMob"):
		_native_admob = Engine.get_singleton("GodotAdMob")


func is_ads_available() -> bool:
	if not BackendService.is_online():
		return false
	if _native_admob != null:
		return true
	return GameConfig.simulate_ads_when_no_plugin


func can_show_rewarded() -> bool:
	return is_ads_available()


func set_banner_visible(should_show: bool) -> void:
	var effective: bool = should_show and not SaveManager.is_no_ads_owned() and is_ads_available()
	if _native_admob != null:
		if effective and _native_admob.has_method("show_banner"):
			_native_admob.call("show_banner")
		elif not effective and _native_admob.has_method("hide_banner"):
			_native_admob.call("hide_banner")
	banner_visibility_changed.emit(effective)


func maybe_show_interstitial_on_restart(on_finished: Callable) -> void:
	if SaveManager.is_no_ads_owned() or not is_ads_available():
		on_finished.call()
		return
	var freq: int = maxi(int(BackendService.remote_ad_settings.get("interstitial_frequency", 3)), 1)
	if SaveManager.get_losses_since_ad() < freq:
		on_finished.call()
		return

	SaveManager.reset_losses_since_ad()
	_pending_interstitial_callback = on_finished
	if _native_admob != null and _native_admob.has_method("show_interstitial"):
		_native_admob.call("show_interstitial")
		# Fallback safety if plugin doesn't emit back in stub env
		get_tree().create_timer(0.1).timeout.connect(_finish_interstitial_if_pending)
		return

	simulated_ad_requested.emit("INTERSTITIAL AD", 1.5)


func show_rewarded(ad_title: String, on_completed: Callable) -> void:
	if not can_show_rewarded():
		on_completed.call(false)
		return
	_pending_rewarded_callback = on_completed
	if _native_admob != null and _native_admob.has_method("show_rewarded"):
		_native_admob.call("show_rewarded")
		return
	simulated_ad_requested.emit(ad_title, 2.0)


func complete_simulated_ad(ad_kind: String, succeeded: bool) -> void:
	if ad_kind == "INTERSTITIAL AD":
		_finish_interstitial_if_pending()
	else:
		if _pending_rewarded_callback.is_valid():
			var cb: Callable = _pending_rewarded_callback
			_pending_rewarded_callback = Callable()
			cb.call(succeeded)


func _finish_interstitial_if_pending() -> void:
	if _pending_interstitial_callback.is_valid():
		var cb: Callable = _pending_interstitial_callback
		_pending_interstitial_callback = Callable()
		cb.call()
