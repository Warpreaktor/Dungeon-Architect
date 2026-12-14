class_name DungeonTreasureParameters
extends RefCounted

const SETTING_KEYS := ["source_density", "max_sources", "budget_multiplier", "quality_ceiling", "guarded_probability", "category_weights", "equipment_slot_weights", "item_limits"]
const MAX_EXACT_INTEGER := 9007199254740991

var _profile_id: String
var _settings: Dictionary
var _items: Dictionary


static func prepare(profile_id: String = DungeonTreasureCatalog.DEFAULT_PROFILE_ID, overrides: Dictionary = {}) -> Dictionary:
	var profile := DungeonTreasureCatalog.definition(profile_id)
	if profile == null:
		return {"ok": false, "error": "invalid_profile"}
	var settings := profile.settings()
	for key in overrides:
		if not settings.has(key):
			return {"ok": false, "error": "unknown_setting"}
		settings[key] = overrides[key]
	return _prepare_settings(profile_id, settings)


static func _prepare_settings(profile_id: String, settings: Dictionary) -> Dictionary:
	var items := DungeonTreasureCatalog.eligible_items()
	var error := _validate(settings, items)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var parameters := DungeonTreasureParameters.new()
	parameters._profile_id = profile_id
	parameters._settings = _normalize(settings)
	parameters._items = items
	return {"ok": true, "parameters": parameters}


static func validate_settings(settings: Dictionary) -> String:
	return _validate(settings, DungeonTreasureCatalog.eligible_items())


static func _validate(settings: Dictionary, items: Dictionary) -> String:
	if settings.size() != SETTING_KEYS.size():
		return "invalid_settings"
	for key in SETTING_KEYS:
		if not settings.has(key):
			return "invalid_settings"
	for key in ["source_density", "quality_ceiling", "guarded_probability"]:
		var value: Variant = settings[key]
		if not _number(value) or value < 0.0 or value > 1.0:
			return "invalid_probability"
	if not _number(settings.budget_multiplier) or settings.budget_multiplier < 0.0:
		return "invalid_budget_multiplier"
	if not _integer_in_range(settings.max_sources, -1, MAX_EXACT_INTEGER):
		return "invalid_source_limit"
	if not _valid_weights(settings.category_weights, DungeonTreasureCatalog.category_ids()):
		return "invalid_category_weights"
	if not _valid_weights(settings.equipment_slot_weights, DungeonTreasureCatalog.equipment_slot_ids()):
		return "invalid_equipment_slot_weights"
	var limits: Variant = settings.item_limits
	if not limits is Dictionary:
		return "invalid_item_limits"
	for item_id in limits:
		if not item_id is String or not items.has(item_id) or not _integer_in_range(limits[item_id], 0, MAX_EXACT_INTEGER):
			return "invalid_item_limits"
	var total := 0.0
	for item_id in items:
		if limits.get(item_id, -1) == 0:
			continue
		total += _weight_for_item(items[item_id], settings)
		if not is_finite(total):
			return "invalid_item_weights"
	return ""


static func _valid_weights(weights: Variant, ids: Array[String]) -> bool:
	if not weights is Dictionary:
		return false
	var total := 0.0
	for id in weights:
		if not id is String or not ids.has(id) or not _number(weights[id]) or weights[id] < 0.0:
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
		if key == "max_sources":
			normalized[key] = int(settings[key])
		elif key in ["category_weights", "equipment_slot_weights", "item_limits"]:
			var entries := {}
			var ids: Array = settings[key].keys()
			ids.sort()
			for id in ids:
				entries[id] = int(settings[key][id]) if key == "item_limits" else float(settings[key][id])
			normalized[key] = entries
		else:
			normalized[key] = float(settings[key])
	return normalized


func to_dict() -> Dictionary:
	return {"profile_id": _profile_id, "settings": _settings.duplicate(true)}


static func restore(value: Variant) -> Dictionary:
	if not value is Dictionary or value.size() != 2 or not value.get("profile_id") is String or not value.get("settings") is Dictionary:
		return {"ok": false, "error": "invalid_treasure_parameters"}
	if DungeonTreasureCatalog.definition(value.profile_id) == null:
		return {"ok": false, "error": "invalid_profile"}
	var settings: Dictionary = value.settings.duplicate(true)
	remove_retired_armament(settings)
	return _prepare_settings(value.profile_id, settings)


static func remove_retired_armament(settings: Dictionary) -> void:
	if settings.get("equipment_slot_weights") is Dictionary:
		settings.equipment_slot_weights.erase("weapon")
		settings.equipment_slot_weights.erase("shield")
	if settings.get("item_limits") is Dictionary:
		for id in ItemCatalog.RETIRED_ARMAMENT_IDS:
			settings.item_limits.erase(id)


func source_target(eligible_cell_count: int) -> int:
	if eligible_cell_count < 0 or eligible_cell_count > MAX_EXACT_INTEGER:
		return -1
	var target := roundi(float(eligible_cell_count) * float(_settings.source_density))
	return mini(target, int(_settings.max_sources)) if _settings.max_sources >= 0 else target


func value_budget(reference_budget: float) -> float:
	if not is_finite(reference_budget) or reference_budget < 0.0:
		return -1.0
	var budget := reference_budget * float(_settings.budget_multiplier)
	return budget if is_finite(budget) else -1.0


func item_value_ceiling(reference_ceiling: float, spatial_ceiling: float = 1.0) -> float:
	if not is_finite(reference_ceiling) or reference_ceiling < 0.0 or not is_finite(spatial_ceiling) or spatial_ceiling < 0.0 or spatial_ceiling > 1.0:
		return -1.0
	return reference_ceiling * float(_settings.quality_ceiling) * spatial_ceiling


func guarded_probability() -> float:
	return _settings.guarded_probability


func category_weight(category_id: String) -> float:
	return float(_settings.category_weights.get(category_id, 0.0))


func item_weight(item_id: String) -> float:
	var item := _items.get(item_id) as ItemDefinition
	if item == null or item_limit(item_id) == 0:
		return 0.0
	return _weight_for_item(item, _settings)


static func _weight_for_item(item: ItemDefinition, settings: Dictionary) -> float:
	var weight := float(settings.category_weights.get(DungeonTreasureCatalog.category_id(item.category), 0.0))
	if item.category == ItemDefinition.Category.EQUIPMENT:
		weight *= float(settings.equipment_slot_weights.get(DungeonTreasureCatalog.equipment_slot_id(item.equipment_slot), 1.0))
	return weight


func item_limit(item_id: String) -> int:
	return int(_settings.item_limits.get(item_id, -1)) if _items.has(item_id) else 0


func allows_item(item_id: String) -> bool:
	return item_weight(item_id) > 0.0


func remaining_item_quantity(item_id: String, assigned_quantity: int) -> int:
	if assigned_quantity < 0 or not allows_item(item_id):
		return 0
	var limit := item_limit(item_id)
	return -1 if limit < 0 else maxi(limit - assigned_quantity, 0)


func allowed_item_ids() -> Array[String]:
	var ids: Array[String] = []
	for item_id in _items:
		if allows_item(item_id):
			ids.append(item_id)
	ids.sort()
	return ids
