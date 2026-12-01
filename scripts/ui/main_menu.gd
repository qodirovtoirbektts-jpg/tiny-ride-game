extends Control

## Main Menu & Garage controller wired exclusively through GameManager signals and snapshots.

signal play_pressed
signal open_shop_requested
signal open_leaderboard_requested
signal open_settings_requested

const Builder: Script = preload("res://scripts/ui/main_menu_builder.gd")

var _preview_idx: int = 0
var _vehicle_order: Array[String] = []
var _name_input: LineEdit
var _coins_label: Label
var _best_label: Label
var _vehicle_title: Label
var _vehicle_desc: Label
var _buy_btn: Button
var _play_btn: Button
var _garage_preview: Control
var _stat_bars: Dictionary = {}
var _upgrade_cards: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var snap: Dictionary = GameManager.get_garage_snapshot(GameManager.get_selected_vehicle())
	_vehicle_order = snap["vehicle_order"] as Array[String]
	var upgrade_keys: Array[String] = snap["upgrade_keys"] as Array[String]
	var upgrade_meta: Dictionary = snap["upgrade_meta"] as Dictionary

	var refs: Dictionary = Builder.build(self, upgrade_keys, upgrade_meta)
	_name_input = refs["name_input"] as LineEdit
	_coins_label = refs["coins_label"] as Label
	_best_label = refs["best_label"] as Label
	_vehicle_title = refs["vehicle_title"] as Label
	_vehicle_desc = refs["vehicle_desc"] as Label
	_buy_btn = refs["buy_btn"] as Button
	_play_btn = refs["play_btn"] as Button
	_garage_preview = refs["preview"] as Control
	_stat_bars = refs["stat_bars"] as Dictionary
	_upgrade_cards = refs["upgrade_cards"] as Dictionary

	_connect_signals(refs, upgrade_keys)
	_preview_idx = maxi(_vehicle_order.find(str(snap["selected_vehicle"])), 0)
	refresh_ui()


func _connect_signals(refs: Dictionary, upgrade_keys: Array[String]) -> void:
	_name_input.text_submitted.connect(func(txt: String) -> void: GameManager.set_player_name(txt))
	_name_input.focus_exited.connect(func() -> void: GameManager.set_player_name(_name_input.text))
	(refs["shop_btn"] as Button).pressed.connect(func() -> void: AudioManager.play_ui_click(); open_shop_requested.emit())
	(refs["lb_btn"] as Button).pressed.connect(func() -> void: AudioManager.play_ui_click(); open_leaderboard_requested.emit())
	(refs["set_btn"] as Button).pressed.connect(func() -> void: AudioManager.play_ui_click(); open_settings_requested.emit())
	(refs["prev_btn"] as Button).pressed.connect(func() -> void: _cycle_vehicle(-1))
	(refs["next_btn"] as Button).pressed.connect(func() -> void: _cycle_vehicle(1))
	_buy_btn.pressed.connect(_on_buy_vehicle_pressed)
	_play_btn.pressed.connect(_on_play_pressed)

	for ukey: String in upgrade_keys:
		var card: Dictionary = _upgrade_cards[ukey] as Dictionary
		(card["btn"] as Button).pressed.connect(func() -> void: _on_upgrade_pressed(ukey))

	GameManager.data_changed.connect(refresh_ui)
	GameManager.coins_changed.connect(func(_c: int) -> void: refresh_ui())
	GameManager.profile_changed.connect(func(_n: String) -> void: refresh_ui())


func _cycle_vehicle(delta_idx: int) -> void:
	AudioManager.play_ui_click()
	var total: int = _vehicle_order.size()
	_preview_idx = (_preview_idx + delta_idx + total) % total
	var vid: String = _vehicle_order[_preview_idx]
	GameManager.set_selected_vehicle(vid)
	refresh_ui()


func refresh_ui() -> void:
	if _coins_label == null or _vehicle_order.is_empty():
		return
	var vid: String = _vehicle_order[_preview_idx]
	var snap: Dictionary = GameManager.get_garage_snapshot(vid)
	var spec: Dictionary = snap["spec"] as Dictionary
	var unlocked: bool = bool(snap["unlocked"])
	var upgrades: Dictionary = snap["upgrades"] as Dictionary
	var eff: Dictionary = snap["effective_stats"] as Dictionary
	var coins: int = int(snap["coins"])

	if not _name_input.has_focus():
		_name_input.text = str(snap["player_name"])
	_coins_label.text = "%d COINS" % coins
	_best_label.text = "BEST: %.0f m" % float(snap["best_distance"])
	_vehicle_title.text = str(spec["name"])
	_vehicle_desc.text = "%s  |  Mass %.2fx  |  Air: %s" % [str(spec["feature"]), float(spec["mass"]), str(spec["air_rotation_label"])]
	_garage_preview.call("set_vehicle", vid, eff, not unlocked)

	if unlocked:
		_buy_btn.visible = false
		_play_btn.disabled = false
		_play_btn.text = "PLAY"
	else:
		var cost: int = int(spec["cost"])
		_buy_btn.visible = true
		_buy_btn.text = "UNLOCK %d" % cost
		_buy_btn.disabled = coins < cost
		_play_btn.disabled = true
		_play_btn.text = "LOCKED"

	(_stat_bars["speed"]["bar"] as ProgressBar).value = clampf(float(eff["max_speed"]) / 2450.0 * 100.0, 10.0, 100.0)
	(_stat_bars["speed"]["val"] as Label).text = "%d" % roundi(float(eff["max_speed"]))
	(_stat_bars["suspension"]["bar"] as ProgressBar).value = clampf((float(eff["spring_stiffness"]) - 400.0) / 400.0 * 100.0, 15.0, 100.0)
	(_stat_bars["suspension"]["val"] as Label).text = "%d" % roundi(float(eff["spring_stiffness"]))
	(_stat_bars["grip"]["bar"] as ProgressBar).value = clampf((float(eff["tire_friction"]) - 0.8) / 1.2 * 100.0, 15.0, 100.0)
	(_stat_bars["grip"]["val"] as Label).text = "%.2f" % float(eff["tire_friction"])
	(_stat_bars["fuel"]["bar"] as ProgressBar).value = clampf(float(eff["fuel_seconds"]) / 60.0 * 100.0, 15.0, 100.0)
	(_stat_bars["fuel"]["val"] as Label).text = "%.1fs" % float(eff["fuel_seconds"])

	var max_lvl: int = int(snap["max_upgrade_level"])
	var costs: Dictionary = snap["upgrade_costs"] as Dictionary
	for ukey: String in _upgrade_cards.keys():
		var card: Dictionary = _upgrade_cards[ukey] as Dictionary
		var btn: Button = card["btn"] as Button
		var lvl: int = int(upgrades.get(ukey, 1))
		(card["lvl"] as Label).text = "Lvl %d/%d" % [lvl, max_lvl]
		if not unlocked:
			btn.disabled = true
			(card["cost"] as Label).text = "LOCKED"
		elif lvl >= max_lvl:
			btn.disabled = true
			(card["cost"] as Label).text = "MAX"
		else:
			var up_cost: int = int(costs[ukey])
			(card["cost"] as Label).text = "%d COINS" % up_cost
			btn.disabled = coins < up_cost


func _on_buy_vehicle_pressed() -> void:
	if GameManager.unlock_vehicle(_vehicle_order[_preview_idx]):
		AudioManager.play_stunt(1)
		refresh_ui()


func _on_upgrade_pressed(ukey: String) -> void:
	if GameManager.upgrade_vehicle_stat(_vehicle_order[_preview_idx], ukey):
		AudioManager.play_coin_pickup()
		refresh_ui()


func _on_play_pressed() -> void:
	AudioManager.unlock_web_audio()
	var vid: String = _vehicle_order[_preview_idx]
	GameManager.set_selected_vehicle(vid)
	if GameManager.get_selected_vehicle() != vid:
		return
	AudioManager.play_ui_click()
	play_pressed.emit()
