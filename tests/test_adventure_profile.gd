extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := AdventureProfile.default_profile()
	assert(profile != null)
	assert(profile.validation_error().is_empty())
	assert(profile.starting_gold == 150)
	assert(profile.default_hire_price == 100)
	assert(profile.max_party_size == 4)
	assert(profile.offer_count == 3)
	var hero_ids := HeroCatalog.list_ids()
	assert(not hero_ids.is_empty())
	for id in hero_ids:
		assert(profile.hire_price(id) == profile.default_hire_price)
	assert(profile.hire_price("unknown_hero") == -1)
	assert(profile.size_profile.minimum_size == Vector2i.ONE * profile.size_profile.initial_side)
	assert(profile.size_profile.maximum_size == Vector2i.ONE * profile.size_profile.maximum_side)
	assert(profile.size_profile.accepts_size(Vector2i(profile.size_profile.initial_side, profile.size_profile.maximum_side)))
	assert(profile.size_profile.accepts_size(Vector2i(profile.size_profile.maximum_side, profile.size_profile.initial_side)))
	assert(not profile.size_profile.accepts_size(Vector2i(profile.size_profile.maximum_side + 1, profile.size_profile.initial_side)))
	assert(not profile.size_profile.accepts_size(Vector2i(profile.size_profile.initial_side, profile.size_profile.initial_side - 1)))
	assert(not profile.size_profile.accepts_size(Vector2i(profile.size_profile.initial_side - 1, profile.size_profile.initial_side)))
	assert(profile.difficulty_settings.level_count == 4)
	assert(profile.shop_profile.guarantee_health_potions)
	assert(profile.shop_profile.guarantee_energy_potions)
	assert(profile.save_profile.slot_limit(PlaythroughCategory.CAMPAIGN) == 8)
	assert(profile.save_profile.slot_limit(PlaythroughCategory.ADVENTURE) == 9)
	assert(profile.save_profile.slot_limit(PlaythroughCategory.EDITOR_TEST) == 0)
	assert(profile.save_profile.slot_limit("unknown") == 0)
	_test_custom_profile(profile, hero_ids)
	print("Adventure profile OK")
	quit()


func _test_custom_profile(profile: AdventureProfile, hero_ids: Array[String]) -> void:
	var starting_size := profile.size_profile.minimum_size
	var custom := profile.duplicate() as AdventureProfile
	custom.starting_gold = 320
	custom.default_hire_price = 145
	custom.hero_hire_prices = {}
	custom.hero_hire_prices[hero_ids[0]] = 210
	custom.max_party_size = 2
	custom.offer_count = 5
	custom.size_profile = AdventureSizeProfile.new()
	custom.size_profile.initial_side = 10
	custom.size_profile.maximum_side = 50
	custom.difficulty_settings = AdventureDifficultySettings.new()
	custom.difficulty_settings.profiles.assign(profile.difficulty_settings.profiles)
	for index in range(2):
		var extra := profile.difficulty_settings.profiles[0].duplicate(true) as AdventureDifficultyProfile
		extra.difficulty_id = "custom_%d" % index
		custom.difficulty_settings.profiles.append(extra)
	custom.save_profile = PlaythroughSaveProfile.new()
	custom.save_profile.campaign_slots = 3
	custom.save_profile.adventure_slots = 7
	assert(custom.validation_error().is_empty())
	assert(custom.hire_price(hero_ids[0]) == 210)
	for id in hero_ids.slice(1):
		assert(custom.hire_price(id) == 145)
	assert(custom.size_profile.accepts_size(Vector2i(40, 50)))
	assert(not custom.size_profile.accepts_size(Vector2i(51, 50)))
	assert(custom.save_profile.slot_limit(PlaythroughCategory.ADVENTURE) == 7)
	var path := "user://custom_adventure_profile.tres"
	assert(ResourceSaver.save(custom, path) == OK)
	var reloaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AdventureProfile
	assert(reloaded != null and reloaded.validation_error().is_empty())
	assert(reloaded.starting_gold == 320 and reloaded.max_party_size == 2 and reloaded.offer_count == 5)
	assert(reloaded.hire_price(hero_ids[0]) == 210)
	assert(reloaded.size_profile.maximum_size == Vector2i(50, 50))
	assert(reloaded.difficulty_settings.level_count == 6)
	assert(profile.hire_price(hero_ids[0]) == profile.default_hire_price)
	assert(profile.hero_hire_prices.is_empty())
	assert(profile.size_profile.minimum_size == starting_size)
	assert(profile.difficulty_settings.level_count == 4)
	assert(profile.save_profile.adventure_slots == 9)
	custom.hero_hire_prices["unknown_hero"] = 1
	assert(custom.validation_error() == "invalid_hire_price")
	custom.hero_hire_prices.erase("unknown_hero")
	custom.starting_gold = -1
	assert(custom.validation_error() == "invalid_budget")
	custom.starting_gold = 320
	custom.max_party_size = HeroPartyRules.MAX_PARTY_SIZE + 1
	assert(custom.validation_error() == "invalid_party_size")
	custom.max_party_size = 2
	custom.offer_count = 0
	assert(custom.validation_error() == "invalid_offer_count")
	custom.offer_count = 5
	custom.size_profile.maximum_side = DungeonMap.MAX_SIZE + 1
	assert(custom.validation_error() == "invalid_size_profile")
	custom.size_profile.maximum_side = 50
	var custom_difficulties := custom.difficulty_settings.profiles.duplicate()
	custom.difficulty_settings.profiles.clear()
	assert(custom.validation_error() == "invalid_difficulty_settings")
	custom.difficulty_settings.profiles.assign(custom_difficulties)
	custom.shop_profile = null
	assert(custom.validation_error() == "missing_shop_profile")
	custom.shop_profile = profile.shop_profile
	custom.save_profile.campaign_slots = 0
	assert(custom.validation_error() == "invalid_save_profile")
