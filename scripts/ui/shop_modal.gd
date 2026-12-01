extends Control

## Shop Modal: Free Rewarded Ad coins, coin bundles, and No Ads toggle fetched from GameManager.

signal closed

const UIThemeHelper: Script = preload("res://scripts/ui/ui_theme_helper.gd")

var _status_label: Label
var _no_ads_btn: Button
var _watch_free_btn: Button
var _free_reward_amount: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	GameManager.coins_changed.connect(func(_c: int) -> void: refresh_shop())
	GameManager.data_changed.connect(refresh_shop)


func _build_ui() -> void:
	var snap: Dictionary = GameManager.get_shop_snapshot()
	_free_reward_amount = int(snap["free_ad_coins"])

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.06, 0.10, 0.78)
	add_child(dim)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 420)
	card.add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(Color("#1A2B3C"), Color("#FFB300"), 20, 4))
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var hdr: HBoxContainer = HBoxContainer.new()
	vbox.add_child(hdr)

	var title: Label = Label.new()
	title.text = "TINY RIDE SHOP"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#FFD54F"))
	hdr.add_child(title)

	var close_btn: Button = Button.new()
	close_btn.text = "X"
	close_btn.add_theme_font_size_override("font_size", 22)
	UIThemeHelper.style_button(close_btn, Color("#C62828"), Color.WHITE, 12, Vector2(64, 64))
	close_btn.pressed.connect(func() -> void: AudioManager.play_ui_click(); visible = false; closed.emit())
	hdr.add_child(close_btn)

	_watch_free_btn = Button.new()
	_watch_free_btn.add_theme_font_size_override("font_size", 19)
	UIThemeHelper.style_button(_watch_free_btn, Color("#2E7D32"), Color.WHITE, 14, Vector2(400, 68))
	_watch_free_btn.pressed.connect(_on_free_ad_coins)
	vbox.add_child(_watch_free_btn)

	var packs_hbox: HBoxContainer = HBoxContainer.new()
	packs_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(packs_hbox)

	for p: Dictionary in snap["packs"] as Array[Dictionary]:
		var amount: int = int(p["coins"])
		var btn: Button = Button.new()
		btn.text = "%s\n+%d COINS\n(%s)" % [str(p["title"]), amount, str(p["price"])]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 15)
		UIThemeHelper.style_button(btn, Color("#1E88E5"), Color.WHITE, 14, Vector2(150, 96))
		btn.pressed.connect(func() -> void: _on_pack_pressed(amount))
		packs_hbox.add_child(btn)

	_no_ads_btn = Button.new()
	_no_ads_btn.add_theme_font_size_override("font_size", 19)
	UIThemeHelper.style_button(_no_ads_btn, Color("#8E24AA"), Color.WHITE, 14, Vector2(400, 68))
	_no_ads_btn.pressed.connect(_on_no_ads_pressed)
	vbox.add_child(_no_ads_btn)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 15)
	_status_label.add_theme_color_override("font_color", Color("#B0BEC5"))
	vbox.add_child(_status_label)
	refresh_shop()


func refresh_shop() -> void:
	if _no_ads_btn == null:
		return
	var snap: Dictionary = GameManager.get_shop_snapshot()
	_free_reward_amount = int(snap["free_ad_coins"])
	var ad_ok: bool = bool(snap["can_watch_ad"])
	_watch_free_btn.disabled = not ad_ok
	_watch_free_btn.text = ("FREE +%d COINS (Watch Ad)" % _free_reward_amount) if ad_ok else "FREE COINS (Offline)"

	if bool(snap["no_ads_owned"]):
		_no_ads_btn.disabled = true
		_no_ads_btn.text = "NO ADS OWNED"
	else:
		_no_ads_btn.disabled = false
		_no_ads_btn.text = "REMOVE BANNER & INTERSTITIAL ADS (%s)" % str(snap["no_ads_price"])


func _on_free_ad_coins() -> void:
	AudioManager.play_ui_click()
	AdService.show_rewarded("FREE +%d COINS" % _free_reward_amount, func(ok: bool) -> void:
		if ok:
			GameManager.grant_free_ad_coins()
			AudioManager.play_coin_pickup()
			_status_label.text = "Added +%d Coins!" % _free_reward_amount
		refresh_shop()
	)


func _on_pack_pressed(amount: int) -> void:
	AudioManager.play_ui_click()
	GameManager.purchase_coin_pack(amount)
	AudioManager.play_stunt(1)
	_status_label.text = ("Store purchase: +%d coins" if (OS.has_feature("android") or OS.has_feature("ios")) else "Demo grant: +%d coins") % amount


func _on_no_ads_pressed() -> void:
	AudioManager.play_ui_click()
	GameManager.purchase_no_ads()
	_status_label.text = "Ads disabled!"
	refresh_shop()
