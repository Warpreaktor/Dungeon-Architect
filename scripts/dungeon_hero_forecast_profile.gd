class_name DungeonHeroForecastProfile
extends Resource

const DUNGEON_REWARD_VALUE := preload("res://scripts/dungeon_reward_value.gd")

@export var hero_ids: Array[String] = []
@export var starting_rewards: Array[Dictionary] = []
@export_range(0.0, 1.0, 0.01) var heal_target_fraction: float = 1.0
@export var use_combat_buffs: bool = true
@export var auto_equip: bool = true


static func default_profile() -> DungeonHeroForecastProfile:
	return load("res://data/dungeon_hero_forecast_profile.tres") as DungeonHeroForecastProfile


func is_valid() -> bool:
	if not HeroPartyRules.new().accepts_party(hero_ids) or not is_finite(heal_target_fraction) or heal_target_fraction < 0.0 or heal_target_fraction > 1.0:
		return false
	for id in hero_ids:
		if not HeroCatalog.has(id):
			return false
	return DUNGEON_REWARD_VALUE.evaluate_rewards(starting_rewards).valid
