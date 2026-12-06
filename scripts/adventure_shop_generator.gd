class_name AdventureShopGenerator
extends RefCounted


static func has_required_potions(assortment: Dictionary) -> bool:
	var required := _required_effects(assortment)
	if int(assortment.get("stock_slots", 0)) < required.size():
		return false
	for effect in required:
		if _potion_pool(assortment.get("item_weights", {}), effect).is_empty():
			return false
	return true


static func generate(assortment: Dictionary, seed_value: int, context: TradePriceContext = null) -> Dictionary:
	if assortment.is_empty() or not has_required_potions(assortment):
		return {}
	var remaining: Dictionary = assortment.item_weights.duplicate()
	var slots: int = assortment.stock_slots
	if slots < 1 or slots > remaining.size():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var stock: Array[Dictionary] = []
	for effect in _required_effects(assortment):
		var id: String = str(_draw(_potion_pool(remaining, effect), rng))
		if not _append_offer(stock, remaining, id, assortment, rng, seed_value, context):
			return {}
	while stock.size() < slots:
		var pools := {}
		var categories := {}
		for id in remaining:
			var item := ItemCatalog.get_item(id)
			if item == null or not assortment.category_weights.has(item.trade_category):
				return {}
			if not pools.has(item.trade_category):
				pools[item.trade_category] = {}
			pools[item.trade_category][id] = remaining[id]
			categories[item.trade_category] = assortment.category_weights[item.trade_category]
		var category: Variant = _draw(categories, rng)
		if category == null:
			return {}
		var id: String = str(_draw(pools[category], rng))
		if not _append_offer(stock, remaining, id, assortment, rng, seed_value, context):
			return {}
	var pricing := context if context != null else TradePriceContext.new()
	return {"seed": str(seed_value), "initialized": true, "trade_revision": 0, "stock": stock, "buyback": [], "price_context": pricing.to_snapshot()}


static func _required_effects(assortment: Dictionary) -> Array[int]:
	var result: Array[int] = []
	if assortment.get("guarantee_health_potions", false):
		result.append(ItemDefinition.ConsumableEffect.HEAL)
	if assortment.get("guarantee_energy_potions", false):
		result.append(ItemDefinition.ConsumableEffect.ENERGY)
	return result


static func _potion_pool(weights: Dictionary, effect: int) -> Dictionary:
	var result := {}
	for id in weights:
		var item := ItemCatalog.get_item(id)
		if item == null or item.category != ItemDefinition.Category.CONSUMABLE or not ItemPriceService.is_tradeable(item):
			continue
		if effect == ItemDefinition.ConsumableEffect.HEAL and item.consumable_effect in [effect, ItemDefinition.ConsumableEffect.NONE] and item.healing_amount > 0:
			result[id] = weights[id]
		elif effect == ItemDefinition.ConsumableEffect.ENERGY and item.consumable_effect == effect and item.effective_consumable_value() > 0:
			result[id] = weights[id]
	return result


static func _draw(weights: Dictionary, rng: RandomNumberGenerator) -> Variant:
	var keys := weights.keys()
	keys.sort()
	var total := 0
	for key in keys:
		total += maxi(int(weights[key]), 0)
	if total <= 0:
		return null
	var roll := rng.randi_range(1, total)
	for key in keys:
		roll -= maxi(int(weights[key]), 0)
		if roll <= 0:
			return key
	return null


static func _append_offer(stock: Array[Dictionary], remaining: Dictionary, id: String, assortment: Dictionary, rng: RandomNumberGenerator, seed_value: int, context: TradePriceContext) -> bool:
	if not remaining.has(id):
		return false
	var item := ItemCatalog.get_item(id)
	if not ItemPriceService.is_tradeable(item):
		return false
	var bounds: Vector2i = assortment.quantity_ranges.get(item.trade_category, Vector2i.ZERO)
	if bounds.x <= 0 or bounds.y < bounds.x:
		return false
	var quantity := rng.randi_range(bounds.x, bounds.y)
	var offer_id := "shop_%016x_%d" % [seed_value, stock.size()]
	var instances: Array[Dictionary] = []
	var instance: ItemInstance = null
	if item.category == ItemDefinition.Category.EQUIPMENT:
		if not assortment.equipment_variants.has(id):
			return false
		var variants: Dictionary = assortment.equipment_variants[id]
		var quality: Variant = _draw(variants.quality_weights, rng)
		var rarity: Variant = _draw(variants.rarity_weights, rng)
		if quality == null or rarity == null:
			return false
		instance = ItemInstance.create(offer_id + "_item", item)
		if instance == null:
			return false
		instance.quality_id = str(quality)
		instance.rarity = int(rarity)
		if not ItemMagicCatalog.roll_affixes(instance, item, rng):
			return false
		ItemDurabilityService.initialize(instance, item)
		for index in range(quantity):
			var data := instance.to_dict()
			data.instance_id = "%s_item_%d" % [offer_id, index]
			instances.append(data)
	var quote := ItemPriceService.quote(item, instance, 1, context)
	if not quote.valid:
		return false
	stock.append({"id": offer_id, "item_id": id, "price": quote.unit_buy_price, "remaining": quantity, "instances": instances})
	remaining.erase(id)
	return true
