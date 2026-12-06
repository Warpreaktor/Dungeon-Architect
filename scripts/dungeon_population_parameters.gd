class_name DungeonPopulationParameters
extends RefCounted

const OPTIONAL_SETTINGS := ["local_quality_floor", "danger_per_cell", "group_size_weights"]

var _profile_id: String
var _settings: Dictionary


static func prepare(profile_id: String = DungeonPopulationCatalog.DEFAULT_PROFILE_ID, overrides: Dictionary = {}) -> Dictionary:
	var profile := DungeonPopulationCatalog.definition(profile_id)
	if profile == null:
		return {"ok": false, "error": "invalid_profile"}
	var settings := profile.settings()
	for key in overrides:
		if not settings.has(key) and key not in OPTIONAL_SETTINGS:
			return {"ok": false, "error": "unknown_setting"}
		settings[key] = overrides[key]
	var error := validate_settings(settings)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var parameters := DungeonPopulationParameters.new()
	parameters._profile_id = profile_id
	parameters._settings = _normalize(settings)
	return {"ok": true, "parameters": parameters}


static func validate_settings(settings: Dictionary) -> String:
	var distribution_id: Variant = settings.get("distribution_id")
	if not distribution_id is String or DungeonDistributionCatalog.definition(distribution_id) == null:
		return "invalid_distribution"
	for key in ["density", "group_probability", "room_area_weight"]:
		var value: Variant = settings.get(key)
		if not _number(value) or value < 0.0 or value > 1.0:
			return "invalid_probability"
	var encounter_density: Variant = settings.get("encounter_density")
	if not _number(encounter_density) or (encounter_density != -1.0 and (encounter_density < 0.0 or encounter_density > 1.0)):
		return "invalid_encounter_density"
	for key in ["entrance_protection_distance", "encounter_min_distance"]:
		if not _integer_in_range(settings.get(key), 0, DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE):
			return "invalid_distance"
	if not _integer_in_range(settings.get("max_group_size"), 1, MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS):
		return "invalid_group_size"
	var quality_floor: Variant = settings.get("local_quality_floor", 0.0)
	var danger_per_cell: Variant = settings.get("danger_per_cell", -1.0)
	if not _number(quality_floor) or quality_floor < 0.0 or quality_floor > 1.0:
		return "invalid_quality_floor"
	if not _number(danger_per_cell) or danger_per_cell < -1.0 or (danger_per_cell < 0.0 and danger_per_cell != -1.0):
		return "invalid_danger_budget"
	var group_weights: Variant = settings.get("group_size_weights", {})
	if not group_weights is Dictionary:
		return "invalid_group_weights"
	var total_group_weight := 0.0
	for size in group_weights:
		if not size is String or not size.is_valid_int() or not _integer_in_range(int(size), 2, MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS) or str(int(size)) != size or not _number(group_weights[size]) or group_weights[size] < 0.0:
			return "invalid_group_weights"
		total_group_weight += float(group_weights[size])
	if not is_finite(total_group_weight):
		return "invalid_group_weights"
	var capacity := DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE
	if not _integer_in_range(settings.get("max_monsters"), -1, capacity):
		return "invalid_monster_limit"
	var weights: Variant = settings.get("monster_weights")
	if not weights is Dictionary or not _valid_weights(weights):
		return "invalid_monster_weights"
	var limits: Variant = settings.get("monster_limits")
	if not limits is Dictionary:
		return "invalid_monster_limits"
	for id in limits:
		if not id is String or not DungeonPopulationCatalog.is_eligible(id) or not _integer_in_range(limits[id], 0, capacity):
			return "invalid_monster_limits"
	return ""


static func _valid_weights(weights: Dictionary) -> bool:
	var total := 0.0
	for id in weights:
		if not id is String or not DungeonPopulationCatalog.is_eligible(id):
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
	var normalized := settings.duplicate(true)
	for key in ["density", "group_probability", "encounter_density", "room_area_weight"]:
		normalized[key] = float(settings[key])
	for key in ["entrance_protection_distance", "encounter_min_distance", "max_group_size", "max_monsters"]:
		normalized[key] = int(settings[key])
	var weights := {}
	var ids: Array = settings["monster_weights"].keys()
	ids.sort()
	for id in ids:
		if settings["monster_weights"][id] > 0.0:
			weights[id] = float(settings["monster_weights"][id])
	normalized["monster_weights"] = weights
	var limits := {}
	ids = settings["monster_limits"].keys()
	ids.sort()
	for id in ids:
		limits[id] = int(settings["monster_limits"][id])
	normalized["monster_limits"] = limits
	for key in ["local_quality_floor", "danger_per_cell"]:
		if settings.has(key):
			normalized[key] = float(settings[key])
	if settings.has("group_size_weights"):
		var group_weights := {}
		ids = settings.group_size_weights.keys()
		ids.sort()
		for size in ids:
			group_weights[size] = float(settings.group_size_weights[size])
		normalized["group_size_weights"] = group_weights
	return normalized


func to_dict() -> Dictionary:
	return {"profile_id": _profile_id, "settings": _settings.duplicate(true)}


static func restore(value: Variant) -> Dictionary:
	if not value is Dictionary or value.size() != 2 or not value.get("profile_id") is String or not value.get("settings") is Dictionary:
		return {"ok": false, "error": "invalid_population_parameters"}
	var settings: Dictionary = value["settings"].duplicate(true)
	settings.merge({"encounter_density": -1.0, "room_area_weight": 1.0, "distribution_id": DungeonDistributionCatalog.DEFAULT_PROFILE_ID})
	var error := validate_settings(settings)
	if not error.is_empty():
		return {"ok": false, "error": error}
	return prepare(value["profile_id"], settings)
