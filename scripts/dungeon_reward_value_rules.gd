class_name DungeonRewardValueRules
extends Resource

@export var category_values: Dictionary[int, float] = {}
@export var equipment_stat_weights: Dictionary[String, float] = {}
@export var consumable_effect_weights: Dictionary[int, float] = {}
@export var rarity_premiums: Dictionary[int, float] = {}
@export_range(0.0, 1.0, 0.01) var worn_value_floor: float = 0.0
@export_range(0.0, 1.0, 0.01) var two_handed_multiplier: float = 1.0


func is_valid() -> bool:
	for category in [ItemDefinition.Category.CURRENCY, ItemDefinition.Category.CONSUMABLE, ItemDefinition.Category.EQUIPMENT]:
		if not category_values.has(category):
			return false
	for field in ItemMagicCatalog.MODIFIER_FIELDS + ["max_durability"]:
		if not equipment_stat_weights.has(field):
			return false
	for effect in [ItemDefinition.ConsumableEffect.HEAL, ItemDefinition.ConsumableEffect.ATTACK, ItemDefinition.ConsumableEffect.RESIST, ItemDefinition.ConsumableEffect.VISION, ItemDefinition.ConsumableEffect.ENERGY]:
		if not consumable_effect_weights.has(effect):
			return false
	for rarity in [ItemInstance.Rarity.COMMON, ItemInstance.Rarity.MAGIC, ItemInstance.Rarity.RARE, ItemInstance.Rarity.UNIQUE]:
		if not rarity_premiums.has(rarity):
			return false
	for weights in [category_values, equipment_stat_weights, consumable_effect_weights, rarity_premiums]:
		for weight in weights.values():
			if not is_finite(weight) or weight < 0.0:
				return false
	return is_finite(worn_value_floor) and worn_value_floor >= 0.0 and worn_value_floor <= 1.0 and is_finite(two_handed_multiplier) and two_handed_multiplier >= 0.0 and two_handed_multiplier <= 1.0
