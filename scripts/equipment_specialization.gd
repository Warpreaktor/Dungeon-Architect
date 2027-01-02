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
	if item == null or item.specialization_chance() == 0:
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s:%s:%d" % [item.item_id, instance_id, seed_value]).hash()
	if rng.randi_range(1, 100) > item.specialization_chance():
		return result
	for options in item.specialization_options():
		var fields := options.keys()
		fields.sort()
		var field: String = fields[rng.randi_range(0, fields.size() - 1)]
		result[field] = options[field]
	return result


static func expected_values(item: ItemDefinition) -> Dictionary:
	var result := {}
	if item == null or item.specialization_chance() == 0:
		return result
	var probability := float(item.specialization_chance()) / 100.0
	for options in item.specialization_options():
		for field in options:
			result[field] = probability * float(options[field]) / options.size()
	return result


static func restored_values(item: ItemDefinition, values: Dictionary) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	if item == null or item.specialization_chance() == 0:
		return result
	for options in item.specialization_options():
		for field in options:
			if int(values.get(field, 0)) > 0:
				result[field] = options[field]
				break
	return result


static func value(item: ItemDefinition, instance: ItemInstance, field: String) -> int:
	if instance == null or item == null or instance.item_id != item.item_id or not instance.specialization_values.has(field):
		return 0
	return int(restored_values(item, instance.specialization_values).get(field, 0))
