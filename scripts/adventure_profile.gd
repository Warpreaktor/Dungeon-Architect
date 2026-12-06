class_name AdventureProfile
extends Resource

const DEFAULT_PATH := "res://data/adventure/default.tres"
const MAX_OFFER_COUNT := 32

@export_range(0, 999999, 1, "or_greater") var starting_gold: int
@export_range(0, 999999, 1, "or_greater") var default_hire_price: int
@export var hero_hire_prices: Dictionary[String, int] = {}
@export var unavailable_hero_ids: Array[String] = []
@export var max_party_size: int
@export_range(1, MAX_OFFER_COUNT, 1) var offer_count: int
@export var size_profile: AdventureSizeProfile
@export var offer_profile: AdventureOfferProfile
@export var difficulty_settings: AdventureDifficultySettings
@export var progression_profile: AdventureProgressionProfile
@export var shop_profile: AdventureShopProfile
@export var save_profile: PlaythroughSaveProfile


static func default_profile() -> AdventureProfile:
	var profile := load(DEFAULT_PATH) as AdventureProfile
	return profile if profile != null and profile.validation_error().is_empty() else null


func available_hero_ids() -> Array[String]:
	var ids: Array[String] = []
	for hero_id in HeroCatalog.list_ids():
		if is_hero_available(hero_id):
			ids.append(hero_id)
	return ids


func is_hero_available(hero_id: String) -> bool:
	return HeroCatalog.has(hero_id) and not unavailable_hero_ids.has(hero_id)


func hire_price(hero_id: String) -> int:
	if not HeroCatalog.has(hero_id):
		return -1
	return hero_hire_prices.get(hero_id, default_hire_price)


func validation_error() -> String:
	if starting_gold < 0 or default_hire_price < 0:
		return "invalid_budget"
	for hero_id in hero_hire_prices:
		if not HeroCatalog.has(hero_id) or hero_hire_prices[hero_id] < 0:
			return "invalid_hire_price"
	var seen: Dictionary[String, bool] = {}
	for hero_id in unavailable_hero_ids:
		if not HeroCatalog.has(hero_id) or seen.has(hero_id):
			return "invalid_hero_availability"
		seen[hero_id] = true
	if available_hero_ids().is_empty():
		return "no_available_heroes"
	if max_party_size < 1 or max_party_size > HeroPartyRules.MAX_PARTY_SIZE:
		return "invalid_party_size"
	if offer_count < 1 or offer_count > MAX_OFFER_COUNT:
		return "invalid_offer_count"
	if size_profile == null or not size_profile.is_valid():
		return "invalid_size_profile"
	if offer_profile == null or not offer_profile.is_valid():
		return "invalid_offer_profile"
	if difficulty_settings == null or not difficulty_settings.is_valid():
		return "invalid_difficulty_settings"
	if progression_profile == null or not progression_profile.is_valid():
		return "invalid_progression_profile"
	if shop_profile == null:
		return "missing_shop_profile"
	if not shop_profile.is_valid(progression_profile):
		return "invalid_shop_profile"
	if save_profile == null or not save_profile.is_valid():
		return "invalid_save_profile"
	return ""
