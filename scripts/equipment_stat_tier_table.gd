class_name EquipmentStatTierTable
extends Resource

static var _default: EquipmentStatTierTable
static var DEFAULT: EquipmentStatTierTable:
	get:
		if _default == null:
			_default = load("res://data/equipment_stat_tiers.tres") as EquipmentStatTierTable
		return _default

@export var scales: Dictionary[String, EquipmentStatTierScale] = {}


func validation_error() -> String:
	for field in ItemMagicCatalog.EQUIPMENT_FIELDS:
		if not scales.has(field):
			return "Missing equipment stat tier scale: %s" % field
	for field in scales:
		if field not in ItemMagicCatalog.EQUIPMENT_FIELDS:
			return "Unknown equipment stat: %s" % field
		var scale: EquipmentStatTierScale = scales[field]
		if scale == null or not scale.is_valid():
			return "Invalid equipment stat tier scale: %s" % field
	return ""


func value_for(field: String, tier: int) -> int:
	var scale: EquipmentStatTierScale = scales.get(field)
	if scale == null or tier < 0:
		push_error("Invalid equipment stat tier: %s (%d)" % [field, tier])
		return 0
	return scale.value_at(tier)
