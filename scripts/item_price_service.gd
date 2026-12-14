class_name ItemPriceService
extends RefCounted

static var _rules: TradePriceRules
static var RULES: TradePriceRules:
	get:
		if _rules == null:
			_rules = load("res://data/trade_price_rules.tres") as TradePriceRules
		return _rules
const MAX_AMOUNT := 9007199254740991


static func is_tradeable(item: ItemDefinition) -> bool:
	return item != null and not item.item_id.is_empty() and item.base_price > 0 and item.category in [ItemDefinition.Category.CONSUMABLE, ItemDefinition.Category.EQUIPMENT] and item.trade_category != ItemDefinition.TradeCategory.NONE and ItemDefinition.TradeCategory.values().has(item.trade_category)


static func quote(item: ItemDefinition, instance: ItemInstance = null, quantity: int = 1, context: TradePriceContext = null, rules: TradePriceRules = RULES) -> Dictionary:
	if rules == null or not rules.is_valid() or (context != null and not context.is_valid(rules)):
		return _invalid("invalid_price_rules")
	if not is_tradeable(item):
		return _invalid("not_tradeable")
	if quantity <= 0 or quantity > MAX_AMOUNT:
		return _invalid("invalid_quantity")
	var instance_id := instance.instance_id if instance != null else ""
	if item.category == ItemDefinition.Category.EQUIPMENT:
		if item.stackable or quantity != 1 or (instance != null and instance.item_id != item.item_id):
			return _invalid("invalid_equipment_variant")
		if instance == null:
			instance = ItemInstance.create("price_preview", item)
			if instance == null:
				return _invalid("invalid_equipment_variant")
	elif instance != null:
		return _invalid("invalid_item_variant")
	var value := float(item.base_price)
	var condition := 1.0
	if instance != null:
		var quality := ItemMagicCatalog.quality(instance.quality_id)
		var rarity := ItemMagicCatalog.rarity(instance.rarity)
		if quality == null or not quality.accepts(item) or quality.trade_value_percent <= 0 or rarity == null or not rarity.accepts(item) or rarity.trade_value_percent <= 0:
			return _invalid("invalid_equipment_variant")
		value *= float(quality.trade_value_percent) / 100.0
		for field in ItemMagicCatalog.MODIFIER_FIELDS:
			if not ItemMagicCatalog.modifier_is_valid(item, field):
				continue
			var modifier := ItemMagicCatalog.effective_value(item, instance, field) - ItemMagicCatalog.quality_value(item, instance, field)
			value += float(modifier) * rules.modifier_coin_weights[field]
		value *= float(rarity.trade_value_percent) / 100.0
		condition = _condition(item, instance, rules)
		value *= condition
	if not is_finite(value):
		return _invalid("price_overflow")
	value = maxf(0.0, value)
	var buy_percent := context.buying(item.trade_category) if context != null else 100
	var sell_percent := context.selling(item.trade_category) if context != null else 100
	var buying := value * float(buy_percent) / 100.0
	var selling := value * float(rules.sell_percent) * float(sell_percent) / 10000.0
	if not is_finite(buying) or not is_finite(selling) or buying > float(MAX_AMOUNT) or selling > float(MAX_AMOUNT):
		return _invalid("price_overflow")
	var unit_buy := maxi(1, ceili(buying))
	# Ограничение выручки действует даже при смене ценового контекста.
	var cheapest_buy := maxi(1, ceili(value * float(rules.minimum_buy_percent) / 100.0))
	var unit_sell := clampi(floori(selling), 0, cheapest_buy - 1)
	if not _fits_amount(unit_buy, quantity) or not _fits_amount(unit_sell, quantity):
		return _invalid("price_overflow")
	return {"valid": true, "item_id": item.item_id, "instance_id": instance_id, "trade_category": item.trade_category,
		"quantity": quantity, "condition": condition, "assessed_value": value,
		"unit_buy_price": unit_buy, "unit_sell_price": unit_sell,
		"buy_price": unit_buy * quantity, "sell_price": unit_sell * quantity}


static func _condition(item: ItemDefinition, instance: ItemInstance, rules: TradePriceRules) -> float:
	if not ItemDurabilityService.tracks(item):
		return 1.0
	var nominal := ItemDurabilityService.nominal_maximum(item, instance)
	if nominal <= 0:
		return 0.0
	var limit := clampi(ItemDurabilityService.maximum(item, instance), 0, nominal)
	var current := clampi(instance.durability, 0, limit)
	var residual := 0.0
	if item.durability_profile != null and item.durability_profile.repairable and ItemDurabilityService.repair_target(instance, item) > 0:
		residual = float(limit - current) * float(rules.repairable_condition_floor_percent) / 100.0
	return (float(current) + residual) / float(nominal)


@warning_ignore("integer_division")
static func _fits_amount(unit_price: int, quantity: int) -> bool:
	return unit_price == 0 or quantity <= MAX_AMOUNT / unit_price


static func _invalid(reason: String) -> Dictionary:
	return {"valid": false, "error": reason}


static func repair_quote(instance: ItemInstance, value_percent: int, minimum_price: int, rules: TradePriceRules = RULES) -> Dictionary:
	if instance == null or value_percent <= 0 or value_percent > 1000 or minimum_price <= 0 or minimum_price > MAX_AMOUNT:
		return _invalid("invalid_repair_price")
	var item := ItemCatalog.get_item(instance.item_id)
	var plan := ItemDurabilityService.repair_info(instance, item)
	if plan.status != ItemDurabilityService.RepairStatus.AVAILABLE:
		return _invalid("repair_unavailable")
	var pristine := ItemInstance.from_dict(instance.to_dict())
	var repaired := ItemInstance.from_dict(instance.to_dict())
	if pristine == null or repaired == null:
		return _invalid("invalid_equipment_variant")
	ItemDurabilityService.initialize(pristine, item)
	if ItemDurabilityService.repair({repaired.instance_id: repaired}, repaired.instance_id) != plan.restored:
		return _invalid("repair_unavailable")
	var full := quote(item, pristine, 1, null, rules)
	var before := quote(item, instance, 1, null, rules)
	var after := quote(item, repaired, 1, null, rules)
	if not full.valid or not before.valid or not after.valid or pristine.durability <= 0:
		return _invalid("invalid_repair_price")
	var cost := float(full.assessed_value) * float(plan.restored) / float(pristine.durability) * float(value_percent) / 100.0
	# Не допускаем прибыли за счёт восстановления и последующей продажи вещи.
	var resale_gain := maxf(0.0, float(after.assessed_value) - float(before.assessed_value)) * minf(float(rules.minimum_buy_percent), float(rules.sell_percent) * float(rules.maximum_sell_percent) / 100.0) / 100.0
	cost = maxf(cost, resale_gain)
	if not is_finite(cost) or cost > float(MAX_AMOUNT):
		return _invalid("price_overflow")
	return {"valid": true, "price": maxi(minimum_price, ceili(cost)), "plan": plan, "before": instance.to_dict(), "after": repaired.to_dict()}
