extends RefCounted

## Compatibility facade delegating directly to scripts/core/economy_helper.gd without duplication.

const Helper: Script = preload("res://scripts/core/economy_helper.gd")


static func get_garage_snapshot(vid: String) -> Dictionary: return Helper.get_garage_snapshot(vid)
static func get_shop_snapshot() -> Dictionary: return Helper.get_shop_snapshot()
static func unlock_vehicle(vid: String) -> bool: return Helper.unlock_vehicle(vid)
static func upgrade_vehicle_stat(vid: String, ukey: String) -> bool: return Helper.upgrade_vehicle_stat(vid, ukey)
