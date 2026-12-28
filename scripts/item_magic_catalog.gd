class_name ItemMagicCatalog
extends RefCounted

static var _rules: ItemMagicRules
static var RULES: ItemMagicRules:
	get:
		prepare()
		return _rules
const SCALED_FIELDS: Array[String] = ["armor_bonus", "max_durability"]
const MODIFIER_FIELDS: Array[String] = [
	"armor_bonus", "health_bonus", "strength_bonus",
	"agility_bonus", "perception_bonus", "dodge_bonus_percent", "accuracy_bonus_percent",
	"poison_resistance_percent"
]

const SPECIALIZATION_FIELDS: Array[String] = ["vision_bonus", "energy_bonus", "action_slot_bonus", "potion_slot_bonus"]
const EQUIPMENT_FIELDS: Array[String] = MODIFIER_FIELDS + SPECIALIZATION_FIELDS


static func prepare() -> void:
	if _rules == null:
		_rules = load("res://data/item_magic_rules.tres") as ItemMagicRules


static func quality(quality_id: String) -> ItemQualityDefinition:
	for entry in RULES.qualities:
		if entry != null and entry.quality_id == quality_id:
			return entry
	return null


static func rarity(tier: int) -> ItemRarityDefinition:
	for entry in RULES.rarities:
		if entry != null and entry.tier == tier:
			return entry
	return null


static func affix(affix_id: String) -> ItemAffixDefinition:
	for entry in RULES.affixes:
		if entry != null and entry.affix_id == affix_id:
			return entry
	return null


static func modifier_is_valid(item: ItemDefinition, key: String) -> bool:
	if item == null or not (MODIFIER_FIELDS.has(key) or key == "energy_bonus"):
		return false
	return true


static func quality_value(item: ItemDefinition, instance: ItemInstance, field: String) -> int:
	if item == null or not (field in EQUIPMENT_FIELDS or field == "max_durability"):
		return 0
	var base: int = 0
	if field == "max_durability":
		base = item.base_durability()
	elif field in MODIFIER_FIELDS and (field != "health_bonus" or item.equipment_slot == ItemDefinition.EquipmentSlot.BELT):
		base = int(item.get(field))
	return scaled_quality_value(item, instance, field, base)


static func scaled_quality_value(item: ItemDefinition, instance: ItemInstance, field: String, base: int) -> int:
	if instance != null and field in SCALED_FIELDS:
		var definition: ItemQualityDefinition = quality(instance.quality_id)
		if definition != null and definition.accepts(item):
			return roundi(float(base) * float(definition.scaling_percent) / 100.0)
	return base


static func effective_value(item: ItemDefinition, instance: ItemInstance, field: String) -> int:
	if field == "max_durability":
		return ItemDurabilityService.maximum(item, instance)
	if item == null or not (field in EQUIPMENT_FIELDS or field == "max_durability"):
		return 0
	var base: int = quality_value(item, instance, field)
	if instance == null:
		return base
	var modifier: int = 0
	if modifier_is_valid(item, field) and instance.modifiers.has(field):
		var minimum: int = 0
		var maximum: int = 0
		for affix_id in instance.affix_ids:
			var definition: ItemAffixDefinition = affix(affix_id)
			if definition != null and definition.stat_id == field and definition.accepts(item):
				minimum += mini(definition.minimum_value, definition.maximum_value)
				maximum += maxi(definition.minimum_value, definition.maximum_value)
		var candidate: int = int(instance.modifiers[field])
		if (minimum != 0 or maximum != 0) and candidate >= minimum and candidate <= maximum:
			modifier = candidate
	var value: int = base + modifier + EquipmentSpecialization.value(item, instance, field)
	return maxi(value, 0) if field in SCALED_FIELDS else value


static func display_name(item: ItemDefinition, _instance: ItemInstance) -> String:
	return item.display_name if item != null else ""


static func display_color(instance: ItemInstance) -> Color:
	var rarity_definition: ItemRarityDefinition = rarity(instance.rarity) if instance != null else null
	return rarity_definition.color if rarity_definition != null else Color.WHITE


static func affix_lines(instance: ItemInstance) -> PackedStringArray:
	var lines := PackedStringArray()
	if instance == null:
		return lines
	for affix_id in instance.affix_ids:
		var definition: ItemAffixDefinition = affix(affix_id)
		if definition != null and definition.accepts(ItemCatalog.get_item(instance.item_id)):
			lines.append(definition.display_name)
	return lines


static func _weight(entry: Resource, rarity_weights: Dictionary) -> int:
	if entry is ItemRarityDefinition:
		var rarity_definition: ItemRarityDefinition = entry as ItemRarityDefinition
		return maxi(int(rarity_weights.get(rarity_definition.tier, rarity_definition.roll_weight)), 0)
	return maxi(int(entry.get("roll_weight")), 0)


static func _draw(entries: Array, rng: RandomNumberGenerator, rarity_weights: Dictionary = {}) -> Resource:
	var total: int = 0
	for entry in entries:
		total += _weight(entry, rarity_weights)
	if total <= 0:
		return null
	var roll: int = rng.randi_range(1, total)
	for entry in entries:
		roll -= _weight(entry, rarity_weights)
		if roll <= 0:
			return entry
	return null


static func roll(instance: ItemInstance, item: ItemDefinition, rng: RandomNumberGenerator, loot_stage: int = -1, rarity_weights: Dictionary = {}) -> void:
	if instance == null or item == null or rng == null or item.category != ItemDefinition.Category.EQUIPMENT:
		return
	var qualities: Array = []
	for entry in RULES.qualities:
		if entry != null and entry.roll_weight > 0 and entry.accepts(item) and (loot_stage < 0 or loot_stage >= entry.minimum_loot_stage):
			qualities.append(entry)
	var selected_quality: ItemQualityDefinition = _draw(qualities, rng) as ItemQualityDefinition
	instance.quality_id = selected_quality.quality_id if selected_quality != null else RULES.default_quality_id
	var pool := rollable_affixes(item)
	var rarities: Array = []
	for entry in RULES.rarities:
		if entry != null and entry.roll_weight > 0 and entry.accepts(item) and (loot_stage < 0 or loot_stage >= entry.minimum_loot_stage) and (entry.minimum_affixes == 0 or pool.size() >= entry.minimum_affixes):
			rarities.append(entry)
	var selected_rarity: ItemRarityDefinition = _draw(rarities, rng, rarity_weights) as ItemRarityDefinition
	instance.rarity = selected_rarity.tier if selected_rarity != null else ItemInstance.Rarity.COMMON
	if selected_rarity == null:
		instance.modifiers.clear()
		instance.affix_ids.clear()
		return
	roll_affixes(instance, item, rng)


static func compatible_affixes(item: ItemDefinition) -> Array:
	var pool: Array = []
	for entry in RULES.affixes:
		if entry != null and modifier_is_valid(item, entry.stat_id) and entry.accepts(item):
			pool.append(entry)
	return pool


static func rollable_affixes(item: ItemDefinition) -> Array:
	return compatible_affixes(item).filter(func(entry: ItemAffixDefinition): return entry.roll_weight > 0)


static func roll_affixes(instance: ItemInstance, item: ItemDefinition, rng: RandomNumberGenerator) -> bool:
	if instance == null or item == null or rng == null:
		return false
	var selected_rarity := rarity(instance.rarity)
	var pool := rollable_affixes(item)
	if selected_rarity == null or not selected_rarity.accepts(item) or pool.size() < selected_rarity.minimum_affixes:
		return false
	instance.modifiers.clear()
	instance.affix_ids.clear()
	var count: int = mini(rng.randi_range(selected_rarity.minimum_affixes, maxi(selected_rarity.maximum_affixes, selected_rarity.minimum_affixes)), pool.size())
	for index in range(count):
		var selected: ItemAffixDefinition = _draw(pool, rng) as ItemAffixDefinition
		if selected == null:
			break
		instance.affix_ids.append(selected.affix_id)
		var modifier: int = rng.randi_range(mini(selected.minimum_value, selected.maximum_value), maxi(selected.minimum_value, selected.maximum_value))
		instance.modifiers[selected.stat_id] = int(instance.modifiers.get(selected.stat_id, 0)) + modifier
		pool.erase(selected)
	return true
