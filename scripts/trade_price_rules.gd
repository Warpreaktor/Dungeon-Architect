class_name TradePriceRules
extends Resource

@export_range(0, 100, 1) var sell_percent: int = 30
@export_range(1, 100, 1) var minimum_buy_percent: int = 50
@export_range(100, 1000, 1) var maximum_buy_percent: int = 300
@export_range(100, 1000, 1) var maximum_sell_percent: int = 300
@export var equipment_gold_per_value: float = 1.0


func is_valid() -> bool:
	if sell_percent < 0 or sell_percent > 100 or minimum_buy_percent < 1 or minimum_buy_percent > 100:
		return false
	if maximum_buy_percent < 100 or maximum_buy_percent > 1000 or maximum_sell_percent < 100 or maximum_sell_percent > 1000:
		return false
	return is_finite(equipment_gold_per_value) and equipment_gold_per_value > 0.0
