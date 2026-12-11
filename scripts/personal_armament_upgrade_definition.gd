class_name PersonalArmamentUpgradeDefinition
extends Resource

@export var upgrade_id: String = ""
@export var display_name: String = ""
@export_range(0, 999, 1) var physical_damage_per_level: int = 0
@export_range(0, 999, 1) var magical_damage_per_level: int = 0
@export_range(1, 999, 1) var maximum_level: int = 1

@export var levels: Array[PersonalArmamentUpgradeLevelDefinition] = []


func level_limit() -> int:
	return levels.size() if not levels.is_empty() else maximum_level


func level_definition(level: int) -> PersonalArmamentUpgradeLevelDefinition:
	return levels[level - 1] if level >= 1 and level <= levels.size() else null


func damage_bonus(level: int, magical: bool = false) -> int:
	var result := 0
	if not levels.is_empty():
		for index in range(mini(level, levels.size())):
			var tier: PersonalArmamentUpgradeLevelDefinition = levels[index]
			if tier != null:
				result += tier.magical_damage if magical else tier.physical_damage
		return result
	return level * (magical_damage_per_level if magical else physical_damage_per_level)
