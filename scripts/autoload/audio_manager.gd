extends Node

## Audio playback manager with 10-channel SFX pool, smooth engine pitch, wind, music, and Web unlock.

const Synth: Script = preload("res://scripts/audio/audio_synthesizer.gd")

var _engine_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _sounds: Dictionary = {}

var _coin_combo: int = 0
var _last_coin_time_ms: int = 0
var _engine_active: bool = false
var _target_engine_pitch: float = 0.65
var _last_low_fuel_beep_ms: int = 0
var _web_audio_unlocked: bool = not OS.has_feature("web")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sounds = Synth.synthesize_sound_bank()
	_setup_players()
	SaveManager.data_changed.connect(_apply_settings)
	_apply_settings()


func _input(event: InputEvent) -> void:
	if not _web_audio_unlocked and (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey):
		if event.is_pressed():
			unlock_web_audio()


func unlock_web_audio() -> void:
	if _web_audio_unlocked:
		return
	_web_audio_unlocked = true
	_apply_settings()


func _process(delta: float) -> void:
	if _engine_active and _engine_player != null:
		_engine_player.pitch_scale = lerpf(_engine_player.pitch_scale, _target_engine_pitch, clampf(delta * 10.0, 0.0, 1.0))


func _exit_tree() -> void:
	for p: AudioStreamPlayer in [_engine_player, _wind_player, _music_player]:
		if p != null:
			p.stop()
			p.stream = null
	for sfx: AudioStreamPlayer in _sfx_players:
		sfx.stop()
		sfx.stream = null


func _setup_players() -> void:
	_engine_player = AudioStreamPlayer.new()
	_engine_player.name = "EnginePlayer"
	_engine_player.volume_db = -12.0
	_engine_player.stream = _sounds.get("engine") as AudioStreamWAV
	add_child(_engine_player)

	_wind_player = AudioStreamPlayer.new()
	_wind_player.name = "WindPlayer"
	_wind_player.volume_db = -40.0
	_wind_player.stream = _sounds.get("wind") as AudioStreamWAV
	add_child(_wind_player)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.volume_db = -16.0
	add_child(_music_player)

	for i: int in range(10):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.name = "SFX_%d" % i
		add_child(p)
		_sfx_players.append(p)


func _apply_settings() -> void:
	var sfx_on: bool = SaveManager.get_setting("sfx")
	var music_on: bool = SaveManager.get_setting("music")
	if not sfx_on:
		_engine_player.stop()
		_wind_player.stop()
	elif _engine_active and _can_play_audio() and not _engine_player.playing:
		_engine_player.play()
	if not music_on:
		_music_player.stop()
	elif _music_player.stream != null and _can_play_audio() and not _music_player.playing:
		_music_player.play()


func _can_play_audio() -> bool:
	return DisplayServer.get_name() != "headless" and _web_audio_unlocked


func _play_sfx(key: String, pitch: float = 1.0, vol_db: float = -4.0) -> void:
	var stream: AudioStreamWAV = _sounds.get(key) as AudioStreamWAV
	if not _can_play_audio() or not SaveManager.get_setting("sfx") or stream == null:
		return
	var p: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	p.stream = stream
	p.pitch_scale = clampf(pitch, 0.35, 3.0)
	p.volume_db = vol_db
	p.play()


func start_engine() -> void:
	_engine_active = true
	_target_engine_pitch = 0.65
	_engine_player.pitch_scale = 0.65
	if _can_play_audio() and SaveManager.get_setting("sfx") and not _engine_player.playing:
		_engine_player.play()


func stop_engine() -> void:
	_engine_active = false
	_target_engine_pitch = 0.65
	_engine_player.stop()


func update_engine(wheel_rpm: float, max_rpm: float, gas_active: bool) -> void:
	if not _engine_active or not SaveManager.get_setting("sfx"):
		return
	var ratio: float = clampf(absf(wheel_rpm) / maxf(max_rpm, 1.0), 0.0, 1.0)
	_target_engine_pitch = lerpf(0.65, 2.2, ratio)
	_engine_player.volume_db = -9.0 if gas_active else -16.0


func update_engine_rpm(speed_ratio: float, is_gas: bool) -> void:
	if not _engine_active or not SaveManager.get_setting("sfx"):
		return
	var target: float = lerpf(0.65, 2.2, clampf(speed_ratio, 0.0, 1.0))
	_target_engine_pitch = minf(target + 0.15, 2.35) if is_gas else target
	_engine_player.volume_db = -9.0 if is_gas else -16.0


func set_wind_intensity(intensity: float) -> void:
	if not _can_play_audio() or not SaveManager.get_setting("sfx") or intensity <= 0.02:
		if _wind_player.playing:
			_wind_player.stop()
		return
	if not _wind_player.playing:
		_wind_player.play()
	_wind_player.volume_db = lerpf(-30.0, -7.0, clampf(intensity, 0.0, 1.0))


func play_menu_music() -> void:
	var menu_stream: AudioStreamWAV = _sounds.get("music_menu") as AudioStreamWAV
	if _music_player.stream != menu_stream:
		_music_player.stream = menu_stream
	_music_player.volume_db = -18.0
	if _can_play_audio() and SaveManager.get_setting("music") and not _music_player.playing:
		_music_player.play()


func play_race_music() -> void:
	var race_stream: AudioStreamWAV = _sounds.get("music_race") as AudioStreamWAV
	if _music_player.stream != race_stream:
		_music_player.stream = race_stream
	_music_player.volume_db = -16.0
	if _can_play_audio() and SaveManager.get_setting("music"):
		_music_player.play()


func play_coin_pickup() -> void:
	var now: int = Time.get_ticks_msec()
	_coin_combo = mini(_coin_combo + 1, 7) if now - _last_coin_time_ms <= 1200 else 0
	_last_coin_time_ms = now
	_play_sfx("coin", lerpf(1.0, 1.5, float(_coin_combo) / 7.0), -5.0)


func play_coin_sfx() -> void: play_coin_pickup()
func play_fuel_pickup() -> void: _play_sfx("fuel", 1.0, -3.0)
func play_fuel_sfx() -> void: play_fuel_pickup()
func play_landing(impact_speed: float) -> void:
	var n: float = clampf((impact_speed - 120.0) / 650.0, 0.0, 1.0)
	_play_sfx("land", lerpf(1.15, 0.85, n), lerpf(-18.0, -2.0, n))
func play_stunt(combo_count: int) -> void:
	_play_sfx("stunt", clampf(1.0 + float(maxi(combo_count - 1, 0)) * 0.14, 1.0, 1.8), -2.0)
func play_nitro() -> void: _play_sfx("nitro", 1.1, -3.0)
func play_crash() -> void: _play_sfx("crash", 1.0, -2.0)
func play_neck_snap() -> void: _play_sfx("neck_snap", 1.0, 0.0)
func play_out_of_fuel() -> void: _play_sfx("low_fuel", 0.72, -3.0)
func play_low_fuel_warning() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_low_fuel_beep_ms >= 900:
		_last_low_fuel_beep_ms = now
		_play_sfx("low_fuel", 1.05, -8.0)
func play_ui_click() -> void: _play_sfx("click", 1.0, -7.0)
func play_countdown_tick(is_go: bool) -> void:
	_play_sfx("go" if is_go else "tick", 1.0, -4.0 if is_go else -6.0)
