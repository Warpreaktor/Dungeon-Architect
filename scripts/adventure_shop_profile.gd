class_name AdventureShopProfile
extends Resource

@export var guarantee_health_potions: bool
@export var guarantee_energy_potions: bool
@export var price_context: TradePriceContext
@export_range(1, 999999, 1, "or_greater") var rest_price: int
@export_range(1, 1000, 1) var repair_value_percent: int = 60
@export_range(1, 999999, 1, "or_greater") var repair_minimum_price: int = 1
@export var tiers: Array[AdventureShopTier] = []


func tier_by_id(tier_id: String) -> AdventureShopTier:
	for tier in tiers:
		if tier != null and tier.tier_id == tier_id:
			return tier
	return null


func tier_for_raid(progression: AdventureProgressionProfile, raid_number: int) -> AdventureShopTier:
	var step := progression.tier_for_raid(raid_number) if progression != null else null
	return tier_by_id(step.assortment_tier_id) if step != null else null


func _unlocked_items(progression: AdventureProgressionProfile, raid_number: int) -> Dictionary[String, int]:
	var unlocked: Dictionary[String, int] = {}
	if progression == null:
		return unlocked
	for step in progression.tiers:
		if step.first_raid > raid_number:
			break
		var tier := tier_by_id(step.assortment_tier_id)
		if tier == null:
			return {}
		unlocked.merge(tier.item_weights, true)
	return unlocked


func reward_supply_for_raid(progression: AdventureProgressionProfile, raid_number: int) -> Dictionary:
	var selected := tier_for_raid(progression, raid_number)
	if selected == null:
		return {}
	var ids := _unlocked_items(progression, raid_number)
	for step in progression.tiers:
		if step.first_raid > raid_number:
			break
		var tier := tier_by_id(step.assortment_tier_id)
		if tier == null:
			return {}
		for id in tier.loot_only_ids:
			ids[id] = 1
	for id in ItemCatalog.ids_by_category(ItemDefinition.Category.CURRENCY):
		ids[id] = 1
	var sorted_ids := ids.keys()
	sorted_ids.sort()
	return {"item_ids": sorted_ids, "loot_stage": selected.loot_stage}


func assortment_for_raid(progression: AdventureProgressionProfile, raid_number: int) -> Dictionary:
	var selected := tier_for_raid(progression, raid_number)
	if selected == null:
		return {}
	var unlocked := _unlocked_items(progression, raid_number)
	var item_weights: Dictionary[String, int] = {}
	var variants := {}
	var used_categories: Dictionary[int, int] = {}
	for id in unlocked:
		var item := ItemCatalog.get_item(id)
		if not ItemCatalog.is_listed(id) or not ItemPriceService.is_tradeable(item) or not selected.category_weights.has(item.trade_category):
			continue
		if item.category == ItemDefinition.Category.EQUIPMENT:
			var qualities := selected.quality_weights_for(item)
			var rarities := selected.rarity_weights_for(item)
			if qualities.is_empty() or rarities.is_empty():
				continue
			variants[id] = {"quality_weights": qualities, "rarity_weights": rarities}
		item_weights[id] = unlocked[id]
		used_categories[item.trade_category] = selected.category_weights[item.trade_category]
	return {"tier_id": selected.tier_id, "stock_slots": selected.stock_slots,
		"item_weights": item_weights, "category_weights": used_categories,
		"quantity_ranges": selected.quantity_ranges.duplicate(), "equipment_variants": variants,
		"guarantee_health_potions": guarantee_health_potions, "guarantee_energy_potions": guarantee_energy_potions}


func is_valid(progression: AdventureProgressionProfile) -> bool:
	if not repair_policy_valid() or rest_price <= 0 or rest_price > ItemPriceService.MAX_AMOUNT or progression == null or progression.tiers.is_empty() or tiers.is_empty() or (price_context != null and not price_context.is_valid(ItemPriceService.RULES)):
		return false
	var seen := {}
	for tier in tiers:
		if tier == null or not tier.is_valid() or seen.has(tier.tier_id):
			return false
		seen[tier.tier_id] = true
	for step in progression.tiers:
		if step == null or not seen.has(step.assortment_tier_id):
			return false
		var assortment := assortment_for_raid(progression, step.first_raid)
		if assortment.is_empty() or assortment.item_weights.size() < assortment.stock_slots or not AdventureShopGenerator.has_required_potions(assortment):
			return false
	return true


func repair_policy_valid() -> bool:
	return repair_value_percent > 0 and repair_value_percent <= 1000 and repair_minimum_price > 0 and repair_minimum_price <= ItemPriceService.MAX_AMOUNT
