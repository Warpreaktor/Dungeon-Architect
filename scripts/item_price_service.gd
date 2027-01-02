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
	if item == null or item.item_id.is_empty() or item.trade_category == ItemDefinition.TradeCategory.NONE or not ItemDefinition.TradeCategory.values().has(item.trade_category):
		return false
	if item.category == ItemDefinition.Category.EQUIPMENT:
		return item.validation_error().is_empty()
	return item.category == ItemDefinition.Category.CONSUMABLE and item.base_price > 0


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
			instance = ItemInstance.create("price_preview", item, false)
			if instance == null:
				return _invalid("invalid_equipment_variant")
	elif instance != null:
		return _invalid("invalid_item_variant")
	var value: float
	if item.category == ItemDefinition.Category.EQUIPMENT:
		var assessment := DungeonRewardValue.evaluate_item(item, instance)
		if not assessment.valid:
			return _invalid("invalid_equipment_variant")
		value = float(assessment.value) * rules.equipment_gold_per_value
	else:
		value = float(item.base_price)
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
		"quantity": quantity, "assessed_value": value,
		"unit_buy_price": unit_buy, "unit_sell_price": unit_sell,
		"buy_price": unit_buy * quantity, "sell_price": unit_sell * quantity}


@warning_ignore("integer_division")
static func _fits_amount(unit_price: int, quantity: int) -> bool:
	return unit_price == 0 or quantity <= MAX_AMOUNT / unit_price


static func _invalid(reason: String) -> Dictionary:
	return {"valid": false, "error": reason}
