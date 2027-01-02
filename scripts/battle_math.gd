class_name BattleMath
extends RefCounted

const PERCENT_SCALE: int = 100
const RULES: BattleRules = preload("res://data/battle_rules.tres")
const USE_DEFAULT_BLOCK_ARMOR: int = -1


static func melee_power(weapon_damage: int, bonus_damage: int, strength: int) -> float:
	return float(weapon_damage + bonus_damage) + float(maxi(strength, 0)) * RULES.melee_strength_factor


static func ranged_power(weapon_damage: int, bonus_damage: int, agility: int) -> float:
	return float(weapon_damage + bonus_damage) + float(maxi(agility, 0)) * RULES.ranged_agility_factor


static func piercing_damage(incoming: int, armor_pierce_fraction: float) -> int:
	return ceili(float(maxi(incoming, 0)) * clampf(armor_pierce_fraction, 0.0, 1.0))


static func passive_armor_absorption(incoming: int, armor_rating: int, armor_pierce_fraction: float = 0.0) -> int:
	var raw := maxi(incoming, 0)
	var limit := floori(float(raw) * float(RULES.passive_armor_max_absorption_percent) / PERCENT_SCALE)
	var non_piercing := raw - piercing_damage(raw, armor_pierce_fraction)
	return mini(mini(limit, non_piercing), maxi(armor_rating, 0) * RULES.passive_armor_reduction_per_point)


static func accuracy_total(agility: int, bonus: int, status_modifier: int) -> int:
	return maxi(RULES.base_accuracy_percent + maxi(agility, 0) + bonus + status_modifier, 0)
