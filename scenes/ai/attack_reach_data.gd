extends RefCounted
## Measured combat-reach geometry loaded from Godot's attack calibration sweep
## (tools/ai/calibrate_attacks.gd -> scenes/ai/calibrated_attacks.json).
## Keeps measured start/contact intervals separate from role comfort bands and detects stale
## calibration whenever a clip, weapon, rig scale, lunge/leap, or contact mask changes.

const CALIBRATION_PATH := "res://scenes/ai/calibrated_attacks.json"

static var _data: Dictionary = {}
static var _loaded := false


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(CALIBRATION_PATH):
		return
	var text := FileAccess.get_file_as_string(CALIBRATION_PATH)
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		_data = parsed


static func reload() -> void:
	_loaded = false
	_data.clear()
	ensure_loaded()


## Exact calibration family key for a foe instance (separates shieldbearer and bone_sentry).
static func scene_key_for(foe: Node) -> StringName:
	var role: StringName = foe.get("role") if "role" in foe else &"watcher"
	if role == &"shield":
		var rig := foe.get_node_or_null(^"Heading/Rig")
		if (rig != null and int(rig.get("body_style")) == 1) or String(foe.scene_file_path).contains("bone_sentry"):
			return &"bone_sentry"
		return &"shieldbearer"
	return role


static func lookup(foe: Node, move_id: StringName) -> Dictionary:
	ensure_loaded()
	var key := "%s:%s" % [scene_key_for(foe), move_id]
	if _data.has(key):
		return _data[key]
	return {}


static func all_entries() -> Dictionary:
	ensure_loaded()
	return _data


static func working_range(foe: Node, entry: Dictionary, attack: DuelAttack) -> Vector2:
	var cal := lookup(foe, entry.id)
	if not cal.is_empty() and float(cal.get("work_max", 0.0)) > 0.0:
		return Vector2(float(cal["work_min"]), float(cal["work_max"]))
	return entry.range


static func first_contact_time(foe: Node, entry: Dictionary, attack: DuelAttack) -> float:
	var cal := lookup(foe, entry.id)
	if not cal.is_empty() and float(cal.get("first_contact_s", 0.0)) > 0.0:
		return float(cal["first_contact_s"])
	return attack.windup + attack.active * 0.5 if attack != null else 0.45


static func is_stale(foe: Node, attack: DuelAttack, cal: Dictionary) -> bool:
	if cal.is_empty() or attack == null or not cal.has("signature"):
		return true
	var sig: Dictionary = cal["signature"]
	var rig := foe.get_node_or_null(^"Heading/Rig")
	var combat := foe.get_node_or_null(^"Combat")
	var rig_scale := snappedf(absf((rig as Node3D).scale.z), 0.001) if rig != null else 1.0
	var weapon_res = rig.get("weapon") if rig != null else null
	var weapon_path := String(weapon_res.resource_path) if weapon_res != null else ""
	if String(sig.get("clip", "")) != String(attack.clip):
		return true
	if String(sig.get("weapon", "")) != weapon_path:
		return true
	if absf(float(sig.get("scale", 0.0)) - rig_scale) > 0.005:
		return true
	if absf(float(sig.get("windup", 0.0)) - attack.windup) > 0.005:
		return true
	if absf(float(sig.get("active", 0.0)) - attack.active) > 0.005:
		return true
	if absf(float(sig.get("lunge", 0.0)) - attack.lunge_speed) > 0.05:
		return true
	if absf(float(sig.get("leap", 0.0)) - attack.leap) > 0.05:
		return true
	if absf(float(sig.get("projectile", 0.0)) - attack.projectile_speed) > 0.05:
		return true
	if combat != null and int(sig.get("contact_mask", -1)) != int(combat.opponent_mask):
		return true
	return false
