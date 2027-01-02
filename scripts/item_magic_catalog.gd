class_name ItemMagicCatalog
extends RefCounted

static var _rules: ItemMagicRules
static var RULES: ItemMagicRules:
	get:
		prepare()
		return _rules
const SCALED_FIELDS: Array[String] = ["armor_bonus"]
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


static func stat_breakdown(item: ItemDefinition, instance: ItemInstance = null, fields: Array = EQUIPMENT_FIELDS) -> Dictionary:
	var result := {}
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
		return result
	if instance != null and instance.item_id != item.item_id:
		return result
	var quality_definition := quality(instance.quality_id if instance != null else RULES.default_quality_id)
	var scaling_percent := quality_definition.scaling_percent if quality_definition != null and quality_definition.accepts(item) else 100
	var specialization: Dictionary = EquipmentSpecialization.restored_values(item, instance.specialization_values) if instance != null and not instance.specialization_values.is_empty() else {}
	var affixes := _affix_values(item, instance)
	for field in fields:
		if field not in EQUIPMENT_FIELDS:
			continue
		var base := item.base_stat_value(field)
		var qualified := roundi(float(base) * scaling_percent / 100.0) if field in SCALED_FIELDS else base
		var special := int(specialization.get(field, 0))
		var magical := int(affixes.get(field, 0))
		var total := qualified + special + magical
		result[field] = {
			"base": base, "quality": qualified, "specialization": special, "affix": magical,
			"total": maxi(total, 0) if field in SCALED_FIELDS else total
		}
	return result


static func _affix_values(item: ItemDefinition, instance: ItemInstance) -> Dictionary:
	var result := {}
	if instance == null:
		return result
	var limits := {}
	for affix_id in instance.affix_ids:
		var definition := affix(affix_id)
		if definition == null or not definition.accepts(item) or not modifier_is_valid(item, definition.stat_id):
			continue
		var bounds: Vector2i = limits.get(definition.stat_id, Vector2i.ZERO)
		limits[definition.stat_id] = bounds + Vector2i(mini(definition.minimum_value, definition.maximum_value), maxi(definition.minimum_value, definition.maximum_value))
	for field in limits:
		var bounds: Vector2i = limits[field]
		if bounds == Vector2i.ZERO or not instance.modifiers.has(field):
			continue
		var candidate := int(instance.modifiers[field])
		if candidate >= bounds.x and candidate <= bounds.y:
			result[field] = candidate
	return result


static func effective_values(item: ItemDefinition, instance: ItemInstance = null, fields: Array = EQUIPMENT_FIELDS) -> Dictionary:
	var result := {}
	var breakdown := stat_breakdown(item, instance, fields)
	for field in fields:
		result[field] = int(breakdown.get(field, {}).get("total", 0))
	return result


static func effective_value(item: ItemDefinition, instance: ItemInstance, field: String) -> int:
	return int(effective_values(item, instance, [field])[field])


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
