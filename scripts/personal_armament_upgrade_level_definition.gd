class_name PersonalArmamentUpgradeLevelDefinition
extends Resource

@export_range(1, 999999, 1) var gold_price: int = 1
@export_range(0, 999, 1) var physical_damage: int = 0
@export_range(0, 999, 1) var magical_damage: int = 0
@export var required_upgrade_levels: Dictionary[String, int] = {}


func validation_error() -> String:
	if gold_price <= 0 or physical_damage < 0 or magical_damage < 0:
		return "Некорректные параметры модернизации"
	for upgrade_id in required_upgrade_levels:
		if upgrade_id.is_empty() or required_upgrade_levels[upgrade_id] <= 0:
			return "Некорректное требование модернизации"
	return ""
