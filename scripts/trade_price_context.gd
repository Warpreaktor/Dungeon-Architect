class_name TradePriceContext
extends Resource

@export_range(1, 1000, 1) var buy_percent: int = 100
@export_range(0, 1000, 1) var sell_percent: int = 100
@export var category_buy_percent: Dictionary[int, int] = {}
@export var category_sell_percent: Dictionary[int, int] = {}


func buying(category: int) -> int:
	return int(category_buy_percent.get(category, buy_percent))


func selling(category: int) -> int:
	return int(category_sell_percent.get(category, sell_percent))


func is_valid(rules: TradePriceRules) -> bool:
	if buy_percent < rules.minimum_buy_percent or buy_percent > rules.maximum_buy_percent or sell_percent < 0 or sell_percent > rules.maximum_sell_percent:
		return false
	for category in category_buy_percent:
		if not ItemDefinition.TradeCategory.values().has(category) or category == ItemDefinition.TradeCategory.NONE or buying(category) < rules.minimum_buy_percent or buying(category) > rules.maximum_buy_percent:
			return false
	for category in category_sell_percent:
		if not ItemDefinition.TradeCategory.values().has(category) or category == ItemDefinition.TradeCategory.NONE or selling(category) < 0 or selling(category) > rules.maximum_sell_percent:
			return false
	return true
