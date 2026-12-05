class_name DungeonTrapParameters
extends RefCounted

const PROBABILITY_KEYS := ["density", "monster_combination_probability", "reward_guard_probability", "door_guard_probability"]
const DISTANCE_KEYS := ["entrance_protection_distance", "trap_min_distance", "safe_after_combat_distance"]
const REPEAT_KEYS := ["max_consecutive_pattern_repeats", "max_consecutive_type_repeats"]
const SETTING_KEYS := ["enabled", "distribution_id", "density", "danger_budget_multiplier", "max_traps", "entrance_protection_distance", "trap_min_distance", "safe_after_combat_distance", "monster_combination_probability", "reward_guard_probability", "door_guard_probability", "max_consecutive_pattern_repeats", "max_consecutive_type_repeats", "trap_weights", "pattern_weights"]

var _profile_id: String
var _settings: Dictionary


static func prepare(profile_id: String = DungeonTrapCatalog.DEFAULT_PROFILE_ID, overrides: Dictionary = {}) -> Dictionary:
	var profile := DungeonTrapCatalog.definition(profile_id)
	if profile == null:
		return {"ok": false, "error": "invalid_profile"}
	var settings := profile.settings()
	for key in overrides:
		if not settings.has(key):
			return {"ok": false, "error": "unknown_setting"}
		settings[key] = overrides[key]
	return _prepare_settings(profile_id, settings)


static func _prepare_settings(profile_id: String, settings: Dictionary) -> Dictionary:
	var error := validate_settings(settings)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var parameters := DungeonTrapParameters.new()
	parameters._profile_id = profile_id
	parameters._settings = _normalize(settings)
	return {"ok": true, "parameters": parameters}


static func validate_settings(settings: Dictionary) -> String:
	if settings.size() != SETTING_KEYS.size():
		return "invalid_settings"
	for key in SETTING_KEYS:
		if not settings.has(key):
			return "invalid_settings"
	if not settings.enabled is bool:
		return "invalid_enabled"
	if not settings.distribution_id is String or DungeonDistributionCatalog.definition(settings.distribution_id) == null:
		return "invalid_distribution"
	for key in PROBABILITY_KEYS:
		var value: Variant = settings[key]
		if not _number(value) or value < 0.0 or value > 1.0:
			return "invalid_probability"
	if not _number(settings.danger_budget_multiplier) or settings.danger_budget_multiplier < 0.0:
		return "invalid_danger_budget"
	var capacity := DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE
	if not _integer_in_range(settings.max_traps, -1, capacity):
		return "invalid_trap_limit"
	for key in DISTANCE_KEYS:
		if not _integer_in_range(settings[key], 0, capacity):
			return "invalid_distance"
	for key in REPEAT_KEYS:
		if not _integer_in_range(settings[key], 1, capacity):
			return "invalid_repeat_limit"
	if not _valid_weights(settings.trap_weights, true):
		return "invalid_trap_weights"
	if not _valid_weights(settings.pattern_weights, false):
		return "invalid_pattern_weights"
	return ""


static func _valid_weights(weights: Variant, trap_weights: bool) -> bool:
	if not weights is Dictionary:
		return false
	var total := 0.0
	for id in weights:
		if not id is String or not ResourceCatalog.is_valid_id(id):
			return false
		if trap_weights and not DungeonTrapCatalog.is_eligible(id):
			return false
		if not trap_weights and DungeonTrapPatternCatalog.definition(id) == null:
			return false
		if not _number(weights[id]) or weights[id] < 0.0:
			return false
		total += float(weights[id])
	return is_finite(total)


static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))


static func _integer_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	return _number(value) and value >= minimum and value <= maximum and value == floorf(float(value))


static func _normalize(settings: Dictionary) -> Dictionary:
	var normalized := {}
	for key in SETTING_KEYS:
		if key in DISTANCE_KEYS or key in REPEAT_KEYS or key == "max_traps":
			normalized[key] = int(settings[key])
		elif key in PROBABILITY_KEYS or key == "danger_budget_multiplier":
			normalized[key] = float(settings[key])
		elif key in ["trap_weights", "pattern_weights"]:
			var weights := {}
			var ids: Array = settings[key].keys()
			ids.sort()
			for id in ids:
				weights[id] = float(settings[key][id])
			normalized[key] = weights
		else:
			normalized[key] = settings[key]
	return normalized


func to_dict() -> Dictionary:
	return {"profile_id": _profile_id, "settings": _settings.duplicate(true)}


static func restore(value: Variant) -> Dictionary:
	if not value is Dictionary or value.size() != 2 or not value.get("profile_id") is String or not value.get("settings") is Dictionary:
		return {"ok": false, "error": "invalid_trap_parameters"}
	if DungeonTrapCatalog.definition(value.profile_id) == null:
		return {"ok": false, "error": "invalid_profile"}
	var settings: Dictionary = value.settings.duplicate(true)
	if not settings.has("door_guard_probability"):
		settings["door_guard_probability"] = DungeonTrapCatalog.definition(value.profile_id).door_guard_probability
	return _prepare_settings(value.profile_id, settings)


func trap_target(eligible_cell_count: int) -> int:
	if eligible_cell_count < 0 or eligible_cell_count > DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE:
		return -1
	if not _settings.enabled or allowed_trap_ids().is_empty() or not allowed_pattern_ids().any(func(id: String) -> bool: return DungeonTrapPatternCatalog.definition(id).trap_count > 0):
		return 0
	var target := roundi(float(eligible_cell_count) * float(_settings.density))
	return mini(target, int(_settings.max_traps)) if _settings.max_traps >= 0 else target


func danger_budget(reference_budget: float) -> float:
	if not is_finite(reference_budget) or reference_budget < 0.0:
		return -1.0
	if not _settings.enabled:
		return 0.0
	var budget := reference_budget * float(_settings.danger_budget_multiplier)
	return budget if is_finite(budget) else -1.0


func trap_weight(trap_id: String) -> float:
	if not _settings.enabled or not DungeonTrapCatalog.is_eligible(trap_id):
		return 0.0
	return float(_settings.trap_weights.get(trap_id, 0.0))


func pattern_weight(pattern_id: String) -> float:
	return float(_settings.pattern_weights.get(pattern_id, 0.0)) if _settings.enabled else 0.0


func allowed_trap_ids(placement: String = "") -> Array[String]:
	var ids: Array[String] = []
	for trap_id in DungeonTrapCatalog.eligible_trap_ids(placement):
		if trap_weight(trap_id) > 0.0:
			ids.append(trap_id)
	return ids


func allowed_pattern_ids() -> Array[String]:
	var ids: Array[String] = []
	for pattern_id in _settings.pattern_weights:
		if pattern_weight(pattern_id) > 0.0:
			ids.append(pattern_id)
	ids.sort()
	return ids
