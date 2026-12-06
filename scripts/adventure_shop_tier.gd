class_name AdventureShopTier
extends Resource

@export var tier_id: String
@export_range(1, 1000, 1) var stock_slots: int = 1
@export var item_weights: Dictionary[String, int] = {}
@export var loot_only_ids: Array[String] = []
@export_range(0, 99, 1) var loot_stage: int = 0
@export var category_weights: Dictionary[int, int] = {}
@export var quantity_ranges: Dictionary[int, Vector2i] = {}
@export var quality_weights: Dictionary[String, int] = {}
@export var rarity_weights: Dictionary[int, int] = {}


func is_valid() -> bool:
	if not ResourceCatalog.is_valid_id(tier_id) or stock_slots < 1 or stock_slots > 1000:
		return false
	if category_weights.is_empty() or quantity_ranges.size() != category_weights.size():
		return false
	for category in category_weights:
		if category == ItemDefinition.TradeCategory.NONE or category not in ItemDefinition.TradeCategory.values() or not _valid_weight(category_weights[category]):
			return false
		if not quantity_ranges.has(category):
			return false
		var bounds := quantity_ranges[category]
		if bounds.x < 1 or bounds.y < bounds.x or bounds.y > 9999:
			return false
	for id in item_weights:
		var item := ItemCatalog.get_item(id)
		if not ItemCatalog.is_listed(id) or not ItemPriceService.is_tradeable(item) or not _valid_weight(item_weights[id]):
			return false
	for id in loot_only_ids:
		if not DungeonTreasureCatalog.is_eligible_item(ItemCatalog.get_item(id)) or item_weights.has(id):
			return false
	if loot_stage < 0 or loot_stage > 99:
		return false
	if not quality_weights.has(ItemMagicCatalog.RULES.default_quality_id) or not rarity_weights.has(ItemInstance.Rarity.COMMON):
		return false
	for id in quality_weights:
		if ItemMagicCatalog.quality(id) == null or not _valid_weight(quality_weights[id]):
			return false
	for rarity in rarity_weights:
		if ItemMagicCatalog.rarity(rarity) == null or not _valid_weight(rarity_weights[rarity]):
			return false
	return true


static func _valid_weight(weight: int) -> bool:
	return weight > 0 and weight <= 10000


func quality_weights_for(item: ItemDefinition) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
		return result
	for id in quality_weights:
		var quality := ItemMagicCatalog.quality(id)
		if quality != null and quality.accepts(item) and quality_weights[id] > 0:
			result[id] = quality_weights[id]
	return result


func rarity_weights_for(item: ItemDefinition) -> Dictionary[int, int]:
	var result: Dictionary[int, int] = {}
	if item == null or item.category != ItemDefinition.Category.EQUIPMENT:
		return result
	var affix_count := ItemMagicCatalog.rollable_affixes(item).size()
	for id in rarity_weights:
		var rarity := ItemMagicCatalog.rarity(id)
		if rarity != null and rarity.accepts(item) and rarity.minimum_affixes <= affix_count and rarity_weights[id] > 0:
			result[id] = rarity_weights[id]
	return result
