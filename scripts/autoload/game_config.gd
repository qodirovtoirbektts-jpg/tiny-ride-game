extends Node

## Central configuration, economy formulas, physics constants, and external service settings.

const Catalog: Script = preload("res://scripts/data/vehicle_catalog.gd")

const PIXELS_PER_METER: float = 60.0
const CHUNK_WIDTH: float = 2400.0
const CHUNK_POINT_STEP: float = 60.0
const FUEL_CAN_INTERVAL_METERS: float = 180.0

const MAX_UPGRADE_LEVEL: int = 20
const BASE_FUEL_SECONDS: float = 30.0
const FUEL_SECONDS_PER_LEVEL: float = 1.5

const FLIP_ANGLE_THRESHOLD_RAD: float = deg_to_rad(330.0)
const FLIP_SCORE_REWARD: int = 100
const FLIP_COIN_REWARD: int = 25
const PERFECT_LANDING_MIN_AIR_TIME: float = 0.8
const PERFECT_LANDING_MAX_ANGLE_DIFF_RAD: float = deg_to_rad(12.0)
const PERFECT_LANDING_SCORE_REWARD: int = 50
const PERFECT_LANDING_NITRO_DURATION: float = 1.2
const PERFECT_LANDING_NITRO_MULTIPLIER: float = 1.30
const AIRTIME_THRESHOLD_SECONDS: float = 1.2
const AIRTIME_TICK_SECONDS: float = 0.5
const AIRTIME_TICK_SCORE: int = 20

const ROOF_CRASH_SPEED_THRESHOLD: float = 120.0
const ROOF_CRASH_HOLD_TIME: float = 0.4
const CAMERA_SHAKE_IMPACT_THRESHOLD: float = 450.0
const CAMERA_SHAKE_DURATION: float = 0.15

const STUCK_WAIT_SECONDS: float = 5.0
const STUCK_SPEED_THRESHOLD: float = 28.0

const UPGRADE_KEYS: Array[String] = Catalog.UPGRADE_KEYS
const UPGRADE_META: Dictionary = Catalog.UPGRADE_META
const VEHICLE_ORDER: Array[String] = Catalog.VEHICLE_ORDER
const VEHICLES: Dictionary = Catalog.VEHICLES
const BIOMES: Array[Dictionary] = Catalog.BIOMES
const SHOP_FREE_AD_COINS: int = Catalog.SHOP_FREE_AD_COINS
const SHOP_NO_ADS_PRICE_LABEL: String = Catalog.SHOP_NO_ADS_PRICE_LABEL
const SHOP_PACKS: Array[Dictionary] = Catalog.SHOP_PACKS

var supabase_url: String = ""
var supabase_anon_key: String = ""
var admob_app_id_android: String = ""
var admob_banner_id_android: String = ""
var admob_interstitial_id_android: String = ""
var admob_rewarded_id_android: String = ""
var simulate_ads_when_no_plugin: bool = true


func _ready() -> void:
	_load_external_config()


func _load_external_config() -> void:
	var cfg_path: String = "res://config/services.cfg"
	if not FileAccess.file_exists(cfg_path):
		return
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(cfg_path) != OK:
		return
	supabase_url = str(cfg.get_value("supabase", "url", ""))
	supabase_anon_key = str(cfg.get_value("supabase", "anon_key", ""))
	admob_app_id_android = str(cfg.get_value("admob", "app_id_android", ""))
	admob_banner_id_android = str(cfg.get_value("admob", "banner_id_android", ""))
	admob_interstitial_id_android = str(cfg.get_value("admob", "interstitial_id_android", ""))
	admob_rewarded_id_android = str(cfg.get_value("admob", "rewarded_id_android", ""))
	simulate_ads_when_no_plugin = bool(cfg.get_value("admob", "simulate_ads_when_no_plugin", true))


static func get_upgrade_cost(level: int) -> int:
	var clamped_lvl: int = clampi(level, 1, MAX_UPGRADE_LEVEL)
	return roundi(150.0 * pow(1.38, float(clamped_lvl - 1)))


static func get_fuel_capacity_seconds(fuel_level: int) -> float:
	var clamped_lvl: int = clampi(fuel_level, 1, MAX_UPGRADE_LEVEL)
	return BASE_FUEL_SECONDS + float(clamped_lvl - 1) * FUEL_SECONDS_PER_LEVEL


static func get_vehicle_spec(vehicle_id: String) -> Dictionary:
	if VEHICLES.has(vehicle_id):
		return VEHICLES[vehicle_id] as Dictionary
	return VEHICLES["buggy"] as Dictionary


static func get_effective_vehicle_stats(vehicle_id: String, upgrades: Dictionary) -> Dictionary:
	var spec: Dictionary = get_vehicle_spec(vehicle_id)
	var eng_lvl: int = clampi(int(upgrades.get("engine", 1)), 1, MAX_UPGRADE_LEVEL)
	var susp_lvl: int = clampi(int(upgrades.get("suspension", 1)), 1, MAX_UPGRADE_LEVEL)
	var tire_lvl: int = clampi(int(upgrades.get("tires", 1)), 1, MAX_UPGRADE_LEVEL)
	var fuel_lvl: int = clampi(int(upgrades.get("fuel", 1)), 1, MAX_UPGRADE_LEVEL)

	var eng_ratio: float = float(eng_lvl - 1) / float(MAX_UPGRADE_LEVEL - 1)
	var susp_ratio: float = float(susp_lvl - 1) / float(MAX_UPGRADE_LEVEL - 1)
	var tire_ratio: float = float(tire_lvl - 1) / float(MAX_UPGRADE_LEVEL - 1)

	return {
		"max_speed": float(spec["base_speed"]) * (1.0 + eng_ratio * 0.48),
		"engine_torque": float(spec["engine_torque"]) * (1.0 + eng_ratio * 0.65),
		"mass": float(spec["mass"]),
		"air_rotation_power": float(spec["air_rotation_power"]) * (1.0 + susp_ratio * 0.15),
		"spring_stiffness": clampf(float(spec["spring_stiffness"]) * (0.88 + susp_ratio * 0.34), 550.0, 800.0),
		"spring_damping": clampf(float(spec["spring_damping"]) * (0.85 + susp_ratio * 0.35), 18.0, 35.0),
		"spring_rest_length": float(spec["spring_rest_length"]),
		"tire_friction": clampf(float(spec["base_friction"]) * (0.85 + tire_ratio * 0.35), 1.2, 2.0),
		"fuel_seconds": get_fuel_capacity_seconds(fuel_lvl),
		"wheel_radius": float(spec["wheel_radius"]),
		"wheel_offset_x": float(spec["wheel_offset_x"]),
		"wheel_offset_y": float(spec["wheel_offset_y"]),
		"chassis_size": spec["chassis_size"] as Vector2,
		"primary_color": spec["primary_color"] as Color,
		"accent_color": spec["accent_color"] as Color,
	}


static func get_biome_for_distance(distance_meters: float) -> Dictionary:
	var cycle_pos: float = fmod(maxf(distance_meters, 0.0), 1900.0)
	if cycle_pos < 600.0:
		return BIOMES[0]
	if cycle_pos < 1250.0:
		return BIOMES[1]
	return BIOMES[2]
