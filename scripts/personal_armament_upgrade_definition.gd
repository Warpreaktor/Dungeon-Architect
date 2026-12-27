class_name PersonalArmamentUpgradeDefinition
extends Resource

@export var upgrade_id: String = ""
@export var display_name: String = ""
@export var levels: Array[PersonalArmamentUpgradeLevelDefinition] = []


func level_limit() -> int:
	return levels.size()


func level_definition(level: int) -> PersonalArmamentUpgradeLevelDefinition:
	return levels[level - 1] if level >= 1 and level <= levels.size() else null


func validation_error() -> String:
	if upgrade_id.is_empty() or display_name.is_empty() or levels.is_empty():
		return "Некорректное определение модернизации"
	for index in range(levels.size()):
		var tier := levels[index]
		if tier == null:
			return "Не задан уровень модернизации %d" % (index + 1)
		var error := tier.validation_error()
		if not error.is_empty():
			return "%d: %s" % [index + 1, error]
		if int(tier.required_upgrade_levels.get(upgrade_id, 0)) > index:
			return "Недостижимое требование модернизации уровня %d" % (index + 1)
	return ""


func damage_bonus(level: int, magical: bool = false) -> int:
	var result := 0
	for index in range(clampi(level, 0, level_limit())):
		var tier := levels[index]
		if tier != null:
			result += tier.magical_damage if magical else tier.physical_damage
	return result
