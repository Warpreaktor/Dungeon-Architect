extends SceneTree


func _initialize() -> void:
	assert(ItemPriceService.RULES.is_valid())
	_test_catalog()
	_test_quality_and_magic()
	_test_condition()
	_test_context()
	_test_rounding_and_invalid()
	print("Item prices: OK")
	quit()


func _test_catalog() -> void:
	var counts: Dictionary = {}
	var priced := 0
	var excluded := 0
	for id in ItemCatalog.all_ids():
		var item := ItemCatalog.get_item(id)
		var tradeable: bool = item.category in [ItemDefinition.Category.CONSUMABLE, ItemDefinition.Category.EQUIPMENT] and id not in ItemCatalog.STARTER_ONLY_EQUIPMENT_IDS
		var quote := ItemPriceService.quote(item)
		assert(ItemPriceService.is_tradeable(item) == tradeable and quote.valid == tradeable, id)
		if not tradeable:
			assert(item.base_price == 0 and item.trade_category == ItemDefinition.TradeCategory.NONE, id)
			excluded += 1
			continue
		assert(item.base_price > 0 and quote.buy_price == item.base_price, id)
		assert(quote.sell_price == floori(float(item.base_price * ItemPriceService.RULES.sell_percent) / 100.0), id)
		assert(quote.buy_price > quote.sell_price and quote.sell_price >= 0, id)
		var category := ItemDefinition.TradeCategory.POTION
		if item.category == ItemDefinition.Category.EQUIPMENT:
			match item.equipment_slot:
				ItemDefinition.EquipmentSlot.WEAPON: category = ItemDefinition.TradeCategory.WEAPON
				ItemDefinition.EquipmentSlot.SHIELD: category = ItemDefinition.TradeCategory.SHIELD
				ItemDefinition.EquipmentSlot.NECK, ItemDefinition.EquipmentSlot.RING: category = ItemDefinition.TradeCategory.ACCESSORY
				_: category = ItemDefinition.TradeCategory.ARMOR
			var instance := ItemInstance.create("catalog", item)
			assert(ItemPriceService.quote(item, instance).buy_price == quote.buy_price, id)
		assert(item.trade_category == category, id)
		counts[category] = int(counts.get(category, 0)) + 1
		priced += 1
	for family in ["health", "strength", "vitality", "vision", "energy"]:
		var small := ItemCatalog.get_item("potion_%s_small" % family)
		var medium := ItemCatalog.get_item("potion_%s_medium" % family)
		var large := ItemCatalog.get_item("potion_%s_large" % family)
		assert(small.base_price < medium.base_price and medium.base_price < large.base_price)
	assert(ItemCatalog.get_item("sword").base_price < ItemCatalog.get_item("greatsword").base_price)
	var starter_budget := AdventureProfile.default_profile().starting_gold - AdventureProfile.default_profile().default_hire_price
	assert(ItemPriceService.quote(ItemCatalog.get_item("sword")).buy_price + ItemPriceService.quote(ItemCatalog.get_item("wooden_shield")).buy_price + ItemPriceService.quote(ItemCatalog.get_item("potion_health_small"), null, 2).buy_price <= starter_budget)
	print("Priced: ", priced, ", excluded: ", excluded, ", categories: ", counts)


func _test_quality_and_magic() -> void:
	var sword := ItemCatalog.get_item("sword")
	var basic := ItemInstance.create("basic", sword)
	var improved := basic.configured_copy({"quality_id": "masterwork", "rarity": ItemInstance.Rarity.COMMON, "affix_ids": [], "modifiers": {}}, true)
	assert(improved != null)
	var low := improved.configured_copy({"quality_id": improved.quality_id, "rarity": ItemInstance.Rarity.MAGIC, "affix_ids": ["edge"], "modifiers": {"weapon_damage": ItemMagicCatalog.affix("edge").minimum_value}}, true)
	var high := improved.configured_copy({"quality_id": improved.quality_id, "rarity": ItemInstance.Rarity.MAGIC, "affix_ids": ["edge"], "modifiers": {"weapon_damage": ItemMagicCatalog.affix("edge").maximum_value}}, true)
	assert(low != null and high != null)
	var rare := high.configured_copy({"quality_id": high.quality_id, "rarity": ItemInstance.Rarity.RARE, "affix_ids": ["edge", "keen"], "modifiers": {"weapon_damage": ItemMagicCatalog.affix("edge").maximum_value, "accuracy_bonus_percent": ItemMagicCatalog.affix("keen").minimum_value}}, true)
	assert(rare != null)
	var prices: Array[int] = []
	for instance in [basic, improved, low, high, rare]:
		var before: Dictionary = instance.to_dict()
		var quote := ItemPriceService.quote(sword, instance)
		assert(quote.valid and quote.instance_id == instance.instance_id)
		assert(prices.is_empty() or quote.buy_price > prices.back())
		prices.append(quote.buy_price)
		assert(instance.to_dict() == before)
		var restored := ItemInstance.from_dict(JSON.parse_string(JSON.stringify(before)))
		assert(restored != null and ItemPriceService.quote(sword, restored) == quote)
	print("Sword standard / masterwork / magic low / magic high / rare: ", prices)


func _test_condition() -> void:
	for id in ["sword", "shield", "armor_iron_cuirass"]:
		var item := ItemCatalog.get_item(id)
		var instance := ItemInstance.create("wear", item)
		var full := ItemPriceService.quote(item, instance)
		var max_durability := ItemDurabilityService.maximum(item, instance)
		ItemDurabilityService.set_current(instance, item, floori(max_durability / 2.0))
		var worn := ItemPriceService.quote(item, instance)
		assert(worn.valid and worn.assessed_value < full.assessed_value and worn.condition < full.condition)
		ItemDurabilityService.set_current(instance, item, 0)
		var broken := ItemPriceService.quote(item, instance)
		assert(broken.assessed_value < worn.assessed_value and broken.sell_price <= worn.sell_price)
		var restored := ItemDurabilityService.repair({"wear": instance}, "wear")
		assert(restored > 0)
		var repaired := ItemPriceService.quote(item, instance)
		assert(repaired.assessed_value > broken.assessed_value and repaired.assessed_value < full.assessed_value)
		instance.durability_limit = 0
		instance.durability = 0
		var exhausted := ItemPriceService.quote(item, instance)
		assert(exhausted.valid and exhausted.sell_price == 0 and exhausted.assessed_value == 0)
	var ring := ItemCatalog.get_item("ring_wooden")
	assert(ItemPriceService.quote(ring, ItemInstance.create("ring", ring)).condition == 1.0)


func _test_context() -> void:
	var context := TradePriceContext.new()
	context.category_buy_percent = {ItemDefinition.TradeCategory.WEAPON: 80, ItemDefinition.TradeCategory.POTION: 125}
	context.category_sell_percent = {ItemDefinition.TradeCategory.WEAPON: 50}
	var sword := ItemCatalog.get_item("sword")
	var shield := ItemCatalog.get_item("wooden_shield")
	var potion := ItemCatalog.get_item("potion_health_small")
	assert(ItemPriceService.quote(sword, null, 1, context).buy_price == ceili(sword.base_price * 0.8))
	assert(ItemPriceService.quote(potion, null, 1, context).buy_price == ceili(potion.base_price * 1.25))
	assert(ItemPriceService.quote(shield, null, 1, context) == ItemPriceService.quote(shield))
	assert(ItemPriceService.quote(sword, null, 1, context).sell_price == floori(sword.base_price * 0.15))
	assert(ItemPriceService.quote(sword).buy_price == sword.base_price)
	var cheapest := TradePriceContext.new()
	cheapest.buy_percent = ItemPriceService.RULES.minimum_buy_percent
	var expensive := TradePriceContext.new()
	expensive.sell_percent = ItemPriceService.RULES.maximum_sell_percent
	for id in ItemCatalog.all_ids():
		var item := ItemCatalog.get_item(id)
		if not ItemPriceService.is_tradeable(item):
			continue
		assert(ItemPriceService.quote(item, null, 1, expensive).sell_price < ItemPriceService.quote(item, null, 1, cheapest).buy_price, id)
	var custom := ItemPriceService.RULES.duplicate(true) as TradePriceRules
	custom.sell_percent = 10
	assert(ItemPriceService.quote(sword, null, 1, null, custom).sell_price == floori(sword.base_price * 0.1))
	var changed := sword.duplicate() as ItemDefinition
	changed.base_price *= 2
	assert(ItemPriceService.quote(changed).buy_price == sword.base_price * 2)
	assert(ItemPriceService.quote(sword).buy_price == sword.base_price)


func _test_rounding_and_invalid() -> void:
	var item := ItemCatalog.get_item("potion_health_small")
	var quote := ItemPriceService.quote(item, null, 7)
	assert(quote.valid and quote.buy_price == quote.unit_buy_price * 7 and quote.sell_price == quote.unit_sell_price * 7)
	assert(not ItemPriceService.quote(item, null, 0).valid)
	assert(not ItemPriceService.quote(item, null, -1).valid)
	assert(not ItemPriceService.quote(item, null, ItemPriceService.MAX_AMOUNT).valid)
	assert(not ItemPriceService.quote(null).valid)
	var sword := ItemCatalog.get_item("sword")
	var instance := ItemInstance.create("sword", sword)
	assert(not ItemPriceService.quote(sword, instance, 2).valid)
	assert(not ItemPriceService.quote(item, instance).valid)
	assert(not ItemPriceService.quote(ItemCatalog.get_item("shield"), instance).valid)
	var rules := ItemPriceService.RULES.duplicate(true) as TradePriceRules
	rules.modifier_coin_weights.erase("health_bonus")
	assert(not ItemPriceService.quote(item, null, 1, null, rules).valid)
	var context := TradePriceContext.new()
	context.buy_percent = 1
	assert(not ItemPriceService.quote(item, null, 1, context).valid)
	context.buy_percent = 100
	context.category_sell_percent = {ItemDefinition.TradeCategory.POTION: -1}
	assert(not ItemPriceService.quote(item, null, 1, context).valid)
	var protected := ItemCatalog.get_item("key").duplicate() as ItemDefinition
	protected.trade_category = ItemDefinition.TradeCategory.POTION
	protected.base_price = 100
	assert(not ItemPriceService.quote(protected).valid)
