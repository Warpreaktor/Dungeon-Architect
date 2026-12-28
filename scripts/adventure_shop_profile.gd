class_name AdventureShopProfile
extends Resource

@export var guarantee_health_potions: bool
@export var guarantee_energy_potions: bool
@export var price_context: TradePriceContext
@export_range(1, 999999, 1, "or_greater") var rest_price: int
@export_range(1, 1000, 1) var repair_value_percent: int = 60
@export_range(1, 999999, 1, "or_greater") var repair_minimum_price: int = 1
@export var tiers: Array[AdventureShopTier] = []
@export var equipment_first_raids: Dictionary[int, int] = {}
@export var boss_required_slots: Array[int] = []
@export var shop_hard_gate_slots: Array[int] = []
@export var quality_first_raids: Dictionary[String, int] = {}
@export var rarity_first_raids: Dictionary[int, int] = {}
@export_range(0, 100, 1) var shop_lead_raids: int = 0
@export var armament_upgrade_first_raids: Array[int] = []


func armament_upgrade_available(level: int, raid_number: int) -> bool:
	if level < 1:
		return false
	if armament_upgrade_first_raids.is_empty():
		return true
	return level <= armament_upgrade_first_raids.size() and raid_number >= armament_upgrade_first_raids[level - 1]


func tier_by_id(tier_id: String) -> AdventureShopTier:
	for tier in tiers:
		if tier != null and tier.tier_id == tier_id:
			return tier
	return null


func tier_for_raid(progression: AdventureProgressionProfile, raid_number: int) -> AdventureShopTier:
	var step := progression.tier_for_raid(raid_number) if progression != null else null
	return tier_by_id(step.assortment_tier_id) if step != null else null


func _slot_origins(progression: AdventureProgressionProfile) -> Dictionary:
	var origins := {}
	for step in progression.tiers:
		var tier := tier_by_id(step.assortment_tier_id)
		if tier == null:
			continue
		for id in tier.item_weights:
			var item := ItemCatalog.get_item(id)
			if item != null and item.category == ItemDefinition.Category.EQUIPMENT and not origins.has(item.equipment_slot):
				origins[item.equipment_slot] = step.first_raid
	return origins


func _equipment_available(item: ItemDefinition, raid_number: int, first_boss_defeated: bool, lead: int) -> bool:
	var slot := item.equipment_slot
	if slot in boss_required_slots and not first_boss_defeated:
		return false
	var minimum: int = equipment_first_raids.get(slot, 1)
	if slot in boss_required_slots or slot in shop_hard_gate_slots:
		lead = 0
	return raid_number >= maxi(1, minimum - lead)


func _unlocked_items(progression: AdventureProgressionProfile, raid_number: int, first_boss_defeated: bool, merchant: bool, apply_gates: bool) -> Dictionary[String, int]:
	var unlocked: Dictionary[String, int] = {}
	if progression == null:
		return unlocked
	var origins := _slot_origins(progression) if apply_gates else {}
	var lead := shop_lead_raids if merchant and apply_gates else 0
	for step in progression.tiers:
		var tier := tier_by_id(step.assortment_tier_id)
		if tier == null:
			return {}
		for id in tier.item_weights:
			var item := ItemCatalog.get_item(id)
			if item == null:
				continue
			var first := step.first_raid
			if apply_gates and item.category == ItemDefinition.Category.EQUIPMENT:
				if not _equipment_available(item, raid_number, first_boss_defeated, lead):
					continue
				var slot := item.equipment_slot
				first = maxi(1, int(equipment_first_raids.get(slot, 1)) + step.first_raid - int(origins.get(slot, step.first_raid)) - lead)
			if raid_number >= first:
				unlocked[id] = tier.item_weights[id]
	return unlocked


func _quality_weights(item: ItemDefinition, raid_number: int, lead: int) -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for quality in ItemMagicCatalog.RULES.qualities:
		if quality == null or quality.roll_weight <= 0 or not quality.accepts(item):
			continue
		var first: int = quality_first_raids.get(quality.quality_id, 1 if quality.minimum_loot_stage == 0 else raid_number + lead + 1)
		if raid_number + lead >= first:
			result[quality.quality_id] = quality.roll_weight
	return result


func _rarity_weights(item: ItemDefinition, raid_number: int, lead: int) -> Dictionary[int, int]:
	var result: Dictionary[int, int] = {}
	var affix_count := ItemMagicCatalog.rollable_affixes(item).size()
	for rarity in ItemMagicCatalog.RULES.rarities:
		if rarity == null or rarity.roll_weight <= 0 or not rarity.accepts(item) or rarity.minimum_affixes > affix_count:
			continue
		var first: int = rarity_first_raids.get(rarity.tier, 1 if rarity.minimum_loot_stage == 0 else raid_number + lead + 1)
		if raid_number + lead >= first:
			result[rarity.tier] = rarity.roll_weight
	return result


func reward_supply_for_raid(progression: AdventureProgressionProfile, raid_number: int, first_boss_defeated: bool = false) -> Dictionary:
	var selected := tier_for_raid(progression, raid_number)
	if selected == null:
		return {}
	var ids := _unlocked_items(progression, raid_number, first_boss_defeated, false, true)
	for step in progression.tiers:
		if step.first_raid > raid_number:
			break
		var tier := tier_by_id(step.assortment_tier_id)
		if tier == null:
			return {}
		for id in tier.loot_only_ids:
			var item := ItemCatalog.get_item(id)
			if item != null and (item.category != ItemDefinition.Category.EQUIPMENT or _equipment_available(item, raid_number, first_boss_defeated, 0)):
				ids[id] = 1
	for id in ItemCatalog.ids_by_category(ItemDefinition.Category.CURRENCY):
		ids[id] = 1
	var sorted_ids := ids.keys()
	sorted_ids.sort()
	var stage := 0
	for quality in ItemMagicCatalog.RULES.qualities:
		if quality != null and quality.roll_weight > 0 and raid_number >= int(quality_first_raids.get(quality.quality_id, 1 if quality.minimum_loot_stage == 0 else raid_number + 1)):
			stage = maxi(stage, quality.minimum_loot_stage)
	var rarity_ceiling: int = ItemInstance.Rarity.COMMON
	for rarity in ItemMagicCatalog.RULES.rarities:
		if rarity != null and rarity.roll_weight > 0 and raid_number >= int(rarity_first_raids.get(rarity.tier, 1 if rarity.minimum_loot_stage == 0 else raid_number + 1)):
			rarity_ceiling = maxi(rarity_ceiling, rarity.tier)
	return {"item_ids": sorted_ids, "loot_stage": stage, "rarity_ceiling": int(rarity_ceiling)}


func assortment_for_raid(progression: AdventureProgressionProfile, raid_number: int, first_boss_defeated: bool = false, apply_gates: bool = true) -> Dictionary:
	var selected := tier_for_raid(progression, raid_number)
	if selected == null:
		return {}
	var unlocked := _unlocked_items(progression, raid_number, first_boss_defeated, true, apply_gates)
	var item_weights: Dictionary[String, int] = {}
	var variants := {}
	var used_categories: Dictionary[int, int] = {}
	for id in unlocked:
		var item := ItemCatalog.get_item(id)
		if not ItemCatalog.is_listed(id) or not ItemPriceService.is_tradeable(item) or not selected.category_weights.has(item.trade_category):
			continue
		if item.category == ItemDefinition.Category.EQUIPMENT:
			var qualities := _quality_weights(item, raid_number, shop_lead_raids) if apply_gates else selected.quality_weights_for(item)
			var rarities := _rarity_weights(item, raid_number, shop_lead_raids) if apply_gates else selected.rarity_weights_for(item)
			if qualities.is_empty() or rarities.is_empty():
				continue
			variants[id] = {"quality_weights": qualities, "rarity_weights": rarities}
		item_weights[id] = unlocked[id]
		used_categories[item.trade_category] = selected.category_weights[item.trade_category]
	return {"tier_id": selected.tier_id, "stock_slots": mini(selected.stock_slots, item_weights.size()) if apply_gates else selected.stock_slots,
		"item_weights": item_weights, "category_weights": used_categories,
		"quantity_ranges": selected.quantity_ranges.duplicate(), "equipment_variants": variants,
		"guarantee_health_potions": guarantee_health_potions, "guarantee_energy_potions": guarantee_energy_potions}


func filter_saved_stock(stock: Array, assortment: Dictionary) -> Array:
	if assortment.is_empty():
		return stock
	var filtered: Array = []
	for offer: Dictionary in stock:
		if not assortment.item_weights.has(offer.item_id):
			continue
		var allowed := true
		if assortment.equipment_variants.has(offer.item_id):
			var variants: Dictionary = assortment.equipment_variants[offer.item_id]
			for instance: Dictionary in offer.instances:
				if not variants.quality_weights.has(instance.quality_id) or not variants.rarity_weights.has(int(instance.rarity)):
					allowed = false
					break
		if allowed:
			filtered.append(offer)
	return filtered


func is_valid(progression: AdventureProgressionProfile) -> bool:
	if not repair_policy_valid() or rest_price <= 0 or rest_price > ItemPriceService.MAX_AMOUNT or progression == null or progression.tiers.is_empty() or tiers.is_empty() or (price_context != null and not price_context.is_valid(ItemPriceService.RULES)):
		return false
	if shop_lead_raids < 0:
		return false
	var previous_raid := 0
	for raid in armament_upgrade_first_raids:
		if raid <= previous_raid:
			return false
		previous_raid = raid
	for slot in equipment_first_raids:
		if slot == ItemDefinition.EquipmentSlot.NONE or slot not in ItemDefinition.EquipmentSlot.values() or equipment_first_raids[slot] < 1:
			return false
	for slot in boss_required_slots + shop_hard_gate_slots:
		if not equipment_first_raids.has(slot):
			return false
	for quality_id in quality_first_raids:
		if ItemMagicCatalog.quality(quality_id) == null or quality_first_raids[quality_id] < 1:
			return false
	for rarity in rarity_first_raids:
		if ItemMagicCatalog.rarity(rarity) == null or rarity_first_raids[rarity] < 1:
			return false
	var seen := {}
	for tier in tiers:
		if tier == null or not tier.is_valid() or seen.has(tier.tier_id):
			return false
		seen[tier.tier_id] = true
	for step in progression.tiers:
		if step == null or not seen.has(step.assortment_tier_id):
			return false
		for boss_defeated in [false, true]:
			var assortment := assortment_for_raid(progression, step.first_raid, boss_defeated)
			if assortment.is_empty() or assortment.stock_slots < 1 or not AdventureShopGenerator.has_required_potions(assortment):
				return false
	return true


func repair_policy_valid() -> bool:
	return repair_value_percent > 0 and repair_value_percent <= 1000 and repair_minimum_price > 0 and repair_minimum_price <= ItemPriceService.MAX_AMOUNT
