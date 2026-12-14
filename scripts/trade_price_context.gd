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


func to_snapshot() -> Dictionary:
	var buy_categories := {}
	var sell_categories := {}
	for category in category_buy_percent:
		buy_categories[str(category)] = category_buy_percent[category]
	for category in category_sell_percent:
		sell_categories[str(category)] = category_sell_percent[category]
	return {"buy_percent": buy_percent, "sell_percent": sell_percent,
		"category_buy_percent": buy_categories, "category_sell_percent": sell_categories}


static func from_snapshot(raw: Variant) -> TradePriceContext:
	if not raw is Dictionary or not _valid_percent(raw.get("buy_percent"), 1) or not _valid_percent(raw.get("sell_percent"), 0):
		return null
	var result := TradePriceContext.new()
	result.buy_percent = int(raw.buy_percent)
	result.sell_percent = int(raw.sell_percent)
	for field in ["category_buy_percent", "category_sell_percent"]:
		if not raw.get(field) is Dictionary:
			return null
		for key in raw[field]:
			if not key is String or not key.is_valid_int() or str(int(key)) != key:
				return null
			var category := int(key)
			if category in [1, 2]:
				continue
			if category == ItemDefinition.TradeCategory.NONE or not ItemDefinition.TradeCategory.values().has(category) or not _valid_percent(raw[field][key], 1 if field == "category_buy_percent" else 0):
				return null
			if field == "category_buy_percent":
				result.category_buy_percent[category] = int(raw[field][key])
			else:
				result.category_sell_percent[category] = int(raw[field][key])
	return result


static func _valid_percent(value: Variant, minimum: int) -> bool:
	return (value is int or value is float) and value >= minimum and value <= 1000 and float(value) == float(int(value))
