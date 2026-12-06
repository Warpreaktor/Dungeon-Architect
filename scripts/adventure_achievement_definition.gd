class_name AdventureAchievementDefinition
extends Resource

@export var achievement_id: String
@export var title: String
@export var description_template: String
@export var metric: String
@export_range(1, 1000000, 1, "or_greater") var threshold: int = 1
@export var icon: Texture2D


func description() -> String:
	return DescriptionTemplate.render(description_template, DescriptionTemplate.numeric_values(self))


func is_earned(statistics: Dictionary) -> bool:
	var value: Variant = statistics.get(metric)
	return ResourceCatalog.is_valid_id(achievement_id) and not title.is_empty() and threshold > 0 and (value is int or value is float) and value >= threshold
