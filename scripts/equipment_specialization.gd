class_name EquipmentSpecialization
extends RefCounted

static var _rules: EquipmentSpecializationRules
static var RULES: EquipmentSpecializationRules:
	get:
		if _rules == null:
			_rules = load("res://data/equipment_specialization_rules.tres") as EquipmentSpecializationRules
		return _rules


static func roll(item: ItemDefinition, instance_id: String, seed_value: int = 0) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	if item == null or item.specialization_groups.is_empty() or not RULES.accepts(item):
		return result
	var chance := RULES.chance_for_grade(item.specialization_grade)
	if chance == 0:
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s:%s:%d" % [item.item_id, instance_id, seed_value]).hash()
	if rng.randi_range(1, 100) > chance:
		return result
	for group in item.specialization_groups:
		var fields := group.options.keys()
		fields.sort()
		var field: String = fields[rng.randi_range(0, fields.size() - 1)]
		var bounds: Vector2i = group.options[field]
		result[field] = rng.randi_range(bounds.x, bounds.y)
	return result


static func expected_values(item: ItemDefinition) -> Dictionary:
	var result := {}
	if item == null or item.specialization_groups.is_empty() or not RULES.accepts(item):
		return result
	var probability := float(RULES.chance_for_grade(item.specialization_grade)) / 100.0
	for group in item.specialization_groups:
		for field in group.options:
			var bounds: Vector2i = group.options[field]
			result[field] = probability * (float(bounds.x) + bounds.y) / (2.0 * group.options.size())
	return result


static func restored_values(item: ItemDefinition, values: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	if item == null or not RULES.accepts(item) or RULES.chance_for_grade(item.specialization_grade) == 0:
		return result
	for group in item.specialization_groups:
		for field in group.options:
			if values.has(field):
				var bounds: Vector2i = group.options[field]
				result[field] = clampi(int(values[field]), bounds.x, bounds.y)
				break
	return result


static func value(item: ItemDefinition, instance: ItemInstance, field: String) -> int:
	if instance == null or item == null or instance.item_id != item.item_id or not instance.specialization_values.has(field):
		return 0
	return int(restored_values(item, instance.specialization_values).get(field, 0))
