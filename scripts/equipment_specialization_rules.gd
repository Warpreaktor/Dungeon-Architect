class_name EquipmentSpecializationRules
extends Resource

@export var grade_chances: PackedInt32Array = PackedInt32Array()
@export var slot_fields: Dictionary[int, PackedStringArray] = {}
@export var slot_exclusive_fields: Dictionary[int, PackedStringArray] = {}


func is_valid() -> bool:
	if grade_chances.size() != 4 or grade_chances[0] != 0 or grade_chances[-1] != 100:
		return false
	var previous := 0
	for chance in grade_chances:
		if chance < previous or chance > 100:
			return false
		previous = chance
	for slot in slot_fields:
		if slot == ItemDefinition.EquipmentSlot.NONE or slot not in ItemDefinition.EquipmentSlot.values():
			return false
		for field in slot_fields[slot]:
			if field not in ItemMagicCatalog.EQUIPMENT_FIELDS or (field == "health_bonus" and slot != ItemDefinition.EquipmentSlot.BELT):
				return false
	for slot in slot_exclusive_fields:
		if not slot_fields.has(slot):
			return false
		for field in slot_exclusive_fields[slot]:
			if field not in slot_fields[slot]:
				return false
	return true


func chance_for_grade(grade: int) -> int:
	return grade_chances[mini(grade - 1, grade_chances.size() - 1)] if grade > 0 and not grade_chances.is_empty() else 0


func accepts(item: ItemDefinition) -> bool:
	if item == null or item.specialization_grade < 1 or not is_valid():
		return false
	if item.specialization_groups.is_empty():
		return true
	if item.category != ItemDefinition.Category.EQUIPMENT:
		return false
	var allowed: PackedStringArray = slot_fields.get(item.equipment_slot, PackedStringArray())
	var exclusive: PackedStringArray = slot_exclusive_fields.get(item.equipment_slot, PackedStringArray())
	var exclusive_group_seen := false
	var seen := {}
	for group in item.specialization_groups:
		if group == null or group.options.is_empty():
			return false
		var contains_exclusive := false
		for field in group.options:
			var bounds: Vector2i = group.options[field]
			if field not in allowed or seen.has(field) or bounds.x <= 0 or bounds.y < bounds.x:
				return false
			seen[field] = true
			contains_exclusive = contains_exclusive or field in exclusive
		if contains_exclusive:
			if exclusive_group_seen:
				return false
			exclusive_group_seen = true
	return true
