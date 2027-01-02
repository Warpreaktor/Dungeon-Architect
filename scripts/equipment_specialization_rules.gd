class_name EquipmentSpecializationRules
extends Resource

@export var grade_chances: PackedInt32Array = PackedInt32Array()


func is_valid() -> bool:
	if grade_chances.is_empty() or grade_chances[0] != 0 or grade_chances[-1] != 100:
		return false
	var previous := 0
	for chance in grade_chances:
		if chance < previous or chance > 100:
			return false
		previous = chance
	return true


func chance_for_grade(grade: int) -> int:
	return grade_chances[mini(grade - 1, grade_chances.size() - 1)] if grade > 0 and not grade_chances.is_empty() else 0
