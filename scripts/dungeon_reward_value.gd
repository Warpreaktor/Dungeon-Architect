class_name DungeonRewardValue
extends RefCounted

static var _rules: DungeonRewardValueRules
static var RULES: DungeonRewardValueRules:
	get:
		if _rules == null:
			_rules = load("res://data/dungeon_reward_value_rules.tres") as DungeonRewardValueRules
		return _rules


static func evaluate_item(item: ItemDefinition, instance: ItemInstance = null, rules: DungeonRewardValueRules = null) -> Dictionary:
	if rules == null:
		rules = RULES
	if rules == null or not rules.is_valid():
		return _invalid("invalid_rules")
	return _evaluate_item(item, instance, rules)


static func _evaluate_item(item: ItemDefinition, instance: ItemInstance, rules: DungeonRewardValueRules, estimate_specialization: bool = false) -> Dictionary:
	if item == null or item.item_id.is_empty() or (instance != null and (instance.item_id != item.item_id or item.category != ItemDefinition.Category.EQUIPMENT or item.stackable)):
		return _invalid("invalid_item")
	var result := {"valid": true, "item_id": item.item_id, "category": item.category,
		"equipment_slot": item.equipment_slot, "consumable_effect": item.consumable_effect,
		"value": 0.0, "utility": 0.0, "full_utility": 0.0, "rarity_value": 0.0,
		"condition": 1.0, "repairable": false, "excluded": item.category == ItemDefinition.Category.QUEST,
		"quality_id": "", "rarity": ItemInstance.Rarity.COMMON, "contributions": {}, "stats": {}}
	if result.excluded:
		return result
	if not rules.category_values.has(item.category):
		return _invalid("unsupported_category")
	var contributions: Dictionary = result.contributions
	var stats: Dictionary = result.stats
	contributions["base"] = rules.category_values[item.category]
	if item.category == ItemDefinition.Category.EQUIPMENT:
		if item.stackable:
			return _invalid("invalid_equipment_variant")
		var expected := EquipmentSpecialization.expected_values(item) if instance == null or estimate_specialization else {}
		if instance == null:
			instance = ItemInstance.create("reward_value", item, -1, false)
		var quality_id := instance.quality_id
		var quality := ItemMagicCatalog.quality(quality_id)
		var rarity := instance.rarity
		var rarity_definition := ItemMagicCatalog.rarity(rarity)
		if quality == null or not quality.accepts(item) or rarity_definition == null or not rarity_definition.accepts(item) or not rules.rarity_premiums.has(rarity):
			return _invalid("invalid_equipment_variant")
		result.quality_id = quality_id
		result.rarity = rarity
		for field in ItemMagicCatalog.EQUIPMENT_FIELDS:
			stats[field] = ItemMagicCatalog.effective_value(item, instance, field)
			if expected.has(field):
				stats[field] += expected[field]
			contributions[field] = stats[field] * rules.equipment_stat_weights[field]
		var maximum := ItemDurabilityService.maximum(item, instance)
		stats["max_durability"] = maximum
		contributions["max_durability"] = maximum * rules.equipment_stat_weights["max_durability"]
		if ItemDurabilityService.tracks(item):
			result.repairable = ItemDurabilityService.can_repair(instance, item)
			result.condition = clampf(float(instance.durability) / maximum, 0.0, 1.0) if maximum > 0 else 0.0
	elif item.category == ItemDefinition.Category.CONSUMABLE:
		var effect := item.consumable_effect
		if effect == ItemDefinition.ConsumableEffect.NONE and item.healing_amount > 0:
			effect = ItemDefinition.ConsumableEffect.HEAL
		result.consumable_effect = effect
		if effect == ItemDefinition.ConsumableEffect.HEAL:
			stats["healing_amount"] = item.healing_amount
			contributions["effect"] = item.healing_amount * rules.consumable_effect_weights[effect]
		elif effect == ItemDefinition.ConsumableEffect.ENERGY:
			stats["effect_value"] = item.effective_consumable_value()
			contributions["effect"] = stats.effect_value * rules.consumable_effect_weights[effect]
		elif effect != ItemDefinition.ConsumableEffect.NONE:
			if not rules.consumable_effect_weights.has(effect):
				return _invalid("unsupported_consumable_effect")
			stats["effect_value"] = item.effective_consumable_value()
			stats["effect_duration_phases"] = item.effect_duration_phases
			contributions["effect"] = float(stats.effect_value) * item.effect_duration_phases * rules.consumable_effect_weights[effect]
	var full_utility := 0.0
	for contribution in contributions.values():
		full_utility += float(contribution)
	full_utility = maxf(full_utility, 0.0)
	var floor_value := rules.worn_value_floor if bool(result.repairable) else 0.0
	var utility := full_utility * lerpf(floor_value, 1.0, result.condition)
	var rarity_value := utility * rules.rarity_premiums[result.rarity] if item.category == ItemDefinition.Category.EQUIPMENT else 0.0
	if not is_finite(utility + rarity_value):
		return _invalid("non_finite_value")
	result.full_utility = full_utility
	result.utility = utility
	result.rarity_value = rarity_value
	result.value = utility + rarity_value
	return result


static func evaluate_rewards(rewards: Array, rules: DungeonRewardValueRules = RULES) -> Dictionary:
	if rules == null or not rules.is_valid():
		return _invalid("invalid_rules")
	var result := {"valid": true, "resolved": true, "value": 0.0, "utility": 0.0,
		"rarity_value": 0.0, "excluded_quantity": 0, "entries": []}
	var seen_instances: Dictionary = {}
	for raw in rewards:
		if not raw is Dictionary:
			return _invalid("invalid_reward")
		var entry := _evaluate_reward(raw, rules, seen_instances)
		if not entry.valid:
			return entry
		result.entries.append(entry)
		result.resolved = result.resolved and entry.resolved
		result.value += entry.value
		result.utility += entry.utility
		result.rarity_value += entry.rarity_value
		result.excluded_quantity += entry.excluded_quantity
	if not is_finite(result.value):
		return _invalid("non_finite_value")
	return result


static func _evaluate_reward(reward: Dictionary, rules: DungeonRewardValueRules, seen_instances: Dictionary) -> Dictionary:
	if not reward.get("item_id") is String or not _positive_integer(reward.get("quantity")):
		return _invalid("invalid_reward")
	var item := ItemCatalog.get_item(reward.item_id)
	if item == null:
		return _invalid("unknown_item")
	var quantity := int(reward.quantity)
	var equipment := item.category == ItemDefinition.Category.EQUIPMENT and not item.stackable
	var result := {"valid": true, "item_id": item.item_id, "quantity": quantity, "resolved": true,
		"value": 0.0, "utility": 0.0, "rarity_value": 0.0, "excluded_quantity": 0, "units": []}
	if reward.has("instances"):
		if not equipment or not reward.instances is Array or reward.instances.size() != quantity:
			return _invalid("invalid_instances")
		for record in reward.instances:
			var instance := ItemInstance.from_dict(record)
			if instance == null or instance.item_id != item.item_id or seen_instances.has(instance.instance_id):
				return _invalid("invalid_instance")
			seen_instances[instance.instance_id] = true
			if not _add_unit(result, _evaluate_item(item, instance, rules), 1):
				return _invalid("invalid_item")
	else:
		if reward.has("roll_magic") and not reward.roll_magic is bool:
			return _invalid("invalid_roll_flag")
		result.resolved = not (equipment and (reward.get("roll_magic", false) or not EquipmentSpecialization.expected_values(item).is_empty()))
		var durabilities: Variant = reward.get("durabilities", [])
		if not durabilities is Array or durabilities.size() > quantity or (not equipment and not durabilities.is_empty()):
			return _invalid("invalid_durabilities")
		for durability in durabilities:
			if not _nonnegative_integer(durability) and not (typeof(durability) in [TYPE_INT, TYPE_FLOAT] and durability == -1):
				return _invalid("invalid_durability")
			var instance := ItemInstance.create("reward_value", item, int(durability), false)
			if instance == null or not _add_unit(result, _evaluate_item(item, instance, rules, true), 1):
				return _invalid("invalid_item")
		var remaining: int = quantity - durabilities.size()
		if remaining > 0 and not _add_unit(result, _evaluate_item(item, null, rules), remaining):
			return _invalid("invalid_item")
	return result


static func _add_unit(result: Dictionary, unit: Dictionary, count: int) -> bool:
	if not unit.valid:
		return false
	result.units.append({"quantity": count, "assessment": unit})
	result.value += unit.value * count
	result.utility += unit.utility * count
	result.rarity_value += unit.rarity_value * count
	if unit.excluded:
		result.excluded_quantity += count
	return true


static func _nonnegative_integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) >= 0.0 and float(value) < 9007199254740992.0 and floorf(float(value)) == float(value)


static func _positive_integer(value: Variant) -> bool:
	return _nonnegative_integer(value) and value > 0


static func _invalid(reason: String) -> Dictionary:
	return {"valid": false, "resolved": false, "value": 0.0, "utility": 0.0, "error": reason}
