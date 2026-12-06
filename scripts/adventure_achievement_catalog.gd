class_name AdventureAchievementCatalog
extends Resource

@export var definitions: Array[AdventureAchievementDefinition] = []


func earned_ids(statistics: Dictionary, previous: Array[String]) -> Array[String]:
	var result := previous.duplicate()
	for definition in definitions:
		if definition != null and not result.has(definition.achievement_id) and definition.is_earned(statistics):
			result.append(definition.achievement_id)
	return result


func definition(achievement_id: String) -> AdventureAchievementDefinition:
	for entry in definitions:
		if entry != null and entry.achievement_id == achievement_id:
			return entry
	return null
