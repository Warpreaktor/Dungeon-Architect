class_name TradePriceRules
extends Resource

@export_range(0, 100, 1) var sell_percent: int = 30
@export_range(1, 100, 1) var minimum_buy_percent: int = 50
@export_range(100, 1000, 1) var maximum_buy_percent: int = 300
@export_range(100, 1000, 1) var maximum_sell_percent: int = 300
@export_range(0, 100, 1) var repairable_condition_floor_percent: int = 15
@export var modifier_coin_weights: Dictionary[String, float] = {}


func is_valid() -> bool:
	if sell_percent < 0 or sell_percent > 100 or minimum_buy_percent < 1 or minimum_buy_percent > 100:
		return false
	if maximum_buy_percent < 100 or maximum_buy_percent > 1000 or maximum_sell_percent < 100 or maximum_sell_percent > 1000:
		return false
	if repairable_condition_floor_percent < 0 or repairable_condition_floor_percent > 100:
		return false
	for field in ItemMagicCatalog.EQUIPMENT_FIELDS:
		if not modifier_coin_weights.has(field):
			return false
		var weight: float = modifier_coin_weights[field]
		if not is_finite(weight) or weight < 0.0:
			return false
	return true
