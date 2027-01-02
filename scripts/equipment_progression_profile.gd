class_name EquipmentProgressionProfile
extends Resource

@export var profile_id: String
@export var equipment_slot: ItemDefinition.EquipmentSlot = ItemDefinition.EquipmentSlot.NONE
@export var base_vectors: Dictionary[String, EquipmentProgressionVector] = {}
@export var specialization_groups: Array[EquipmentProgressionGroup] = []


func validation_error() -> String:
	if not ResourceCatalog.is_valid_id(profile_id):
		return "Invalid equipment progression profile ID"
	if equipment_slot == ItemDefinition.EquipmentSlot.NONE or equipment_slot not in ItemDefinition.EquipmentSlot.values():
		return "Invalid equipment progression slot: %s" % profile_id
	var seen := {}
	var error := _validate_vectors(base_vectors, seen)
	if not error.is_empty():
		return error
	for group in specialization_groups:
		if group == null or group.vectors.is_empty():
			return "Empty equipment progression specialization group: %s" % profile_id
		error = _validate_vectors(group.vectors, seen)
		if not error.is_empty():
			return error
	if seen.has("health_bonus") and seen.has("energy_bonus"):
		return "Health and energy require separate equipment profiles: %s" % profile_id
	return ""


func _validate_vectors(vectors: Dictionary[String, EquipmentProgressionVector], seen: Dictionary) -> String:
	for field in vectors:
		if field not in ItemMagicCatalog.EQUIPMENT_FIELDS or seen.has(field):
			return "Unknown or duplicate equipment progression field: %s/%s" % [profile_id, field]
		if field == "health_bonus" and equipment_slot != ItemDefinition.EquipmentSlot.BELT:
			return "Health progression requires a belt: %s" % profile_id
		var vector: EquipmentProgressionVector = vectors[field]
		if vector == null or not vector.is_valid():
			return "Invalid equipment progression vector: %s/%s" % [profile_id, field]
		seen[field] = true
	return ""


func base_stat_tier(field: String, item_tier: int) -> int:
	var vector: EquipmentProgressionVector = base_vectors.get(field)
	return vector.tier_at(item_tier) if vector != null else 0


func base_value(field: String, item_tier: int) -> int:
	if not base_vectors.has(field):
		return 0
	return EquipmentStatTierTable.DEFAULT.value_for(field, base_stat_tier(field, item_tier))


func specialization_chance(item_tier: int) -> int:
	return 0 if specialization_stat_tiers(item_tier).is_empty() else EquipmentSpecialization.RULES.chance_for_grade(item_tier)


func specialization_stat_tiers(item_tier: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for group in specialization_groups:
		var options := {}
		for field in group.vectors:
			var tier := group.vectors[field].tier_at(item_tier)
			if tier > 0:
				options[field] = tier
		if not options.is_empty():
			result.append(options)
	return result


func specialization_options(item_tier: int) -> Array[EquipmentSpecializationGroup]:
	var result: Array[EquipmentSpecializationGroup] = []
	for tiers in specialization_stat_tiers(item_tier):
		var group := EquipmentSpecializationGroup.new()
		for field in tiers:
			var value := EquipmentStatTierTable.DEFAULT.value_for(field, tiers[field])
			if value > 0:
				group.options[field] = Vector2i(value, value)
		if not group.options.is_empty():
			result.append(group)
	return result
