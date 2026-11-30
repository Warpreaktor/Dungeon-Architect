extends SceneTree


func _initialize() -> void:
	_test_catalog()
	_test_permissions()
	_test_overrides()
	_test_validation()
	print("Dungeon population parameters: OK")
	quit()


func _test_catalog() -> void:
	var ids := DungeonPopulationCatalog.list_ids()
	var standard_ids := ["rustles", "restless", "infested", "inferno"]
	assert(ids.filter(func(id: String) -> bool: return standard_ids.has(id)) == standard_ids)
	var previous_density := -1.0
	var previous_distance := DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE
	var previous_group := 0
	for profile_id in standard_ids:
		var profile := DungeonPopulationCatalog.definition(profile_id)
		assert(profile != null and profile.validation_error().is_empty())
		assert(profile.density > previous_density and profile.encounter_min_distance <= previous_distance)
		assert(profile.max_group_size >= previous_group and profile.max_group_size <= MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS)
		previous_density = profile.density
		previous_distance = profile.encounter_min_distance
		previous_group = profile.max_group_size
		var prepared := DungeonPopulationParameters.prepare(profile_id)
		assert(prepared["ok"])
		var parameters: DungeonPopulationParameters = prepared["parameters"]
		assert(parameters.to_dict()["profile_id"] == profile_id)
		assert(parameters.to_dict()["settings"] == profile.settings())
	assert(DungeonPopulationCatalog.definition("rustles").max_group_size == 1)
	assert(DungeonPopulationCatalog.definition("rustles").group_probability == 0.0)
	assert(DungeonPopulationCatalog.definition("unknown") == null)
	assert(MonsterCatalog.list_ids() == ResourceCatalog.list_ids(MonsterCatalog.DIRECTORY))
	for id in MonsterCatalog.list_ids():
		assert(MonsterCatalog.definition(id).monster_id == id)
	assert(MonsterCatalog.definition("unknown") == null)
	assert(MonsterCatalog.definition("small_monster") == null)
	assert(MonsterCatalog.get_monster("small_monster").monster_id == "rabbit_symbiont")
	assert(MonsterCatalog.get_monster("unknown").monster_id == MonsterCatalog.DEFAULT_MONSTER_ID)


func _test_permissions() -> void:
	var defaults := DungeonPopulationCatalog.default_monster_weights()
	assert(defaults.has("skeleton"))
	for id in MonsterCatalog.list_ids():
		var monster := MonsterCatalog.definition(id)
		var eligible := MonsterCatalog.list_placeable_ids().has(id)
		assert(DungeonPopulationCatalog.is_eligible(id) == eligible)
		assert(defaults.has(id) == (eligible and not DungeonPopulationCatalog.requires_permission(id) and monster.population_weight > 0.0))
	for id in ["lost_spirit", "kadavr", "rabbit_symbiont"]:
		assert(DungeonPopulationCatalog.requires_permission(id) and not defaults.has(id))
		var explicit := DungeonPopulationParameters.prepare("restless", {"monster_weights": {id: 1}})
		assert(explicit["ok"])
		assert(explicit["parameters"].to_dict()["settings"]["monster_weights"] == {id: 1.0})
	assert(not DungeonPopulationCatalog.is_eligible("rabbit_cadaver"))
	assert(not DungeonPopulationParameters.prepare("restless", {"monster_weights": {"rabbit_cadaver": 1}})["ok"])
	var skeleton := MonsterCatalog.definition("skeleton")
	var permission := skeleton.population_requires_permission
	var weight := skeleton.population_weight
	skeleton.population_requires_permission = true
	assert(not DungeonPopulationCatalog.default_monster_weights().has("skeleton"))
	skeleton.population_requires_permission = permission
	skeleton.population_weight = 3.5
	assert(DungeonPopulationCatalog.default_monster_weights()["skeleton"] == 3.5)
	skeleton.population_weight = weight


func _test_overrides() -> void:
	var overrides := {"density": 0.125, "max_monsters": 12, "entrance_protection_distance": 7.0,
		"max_group_size": 2, "group_probability": 0.5, "monster_weights": {"skeleton": 3, "hunter": 0},
		"monster_limits": {"skeleton": 6.0}}
	var result := DungeonPopulationParameters.prepare("restless", overrides)
	assert(result["ok"])
	var parameters: DungeonPopulationParameters = result["parameters"]
	var settings: Dictionary = parameters.to_dict()["settings"]
	assert(settings["density"] == 0.125 and settings["max_monsters"] == 12)
	assert(settings["entrance_protection_distance"] is int and settings["entrance_protection_distance"] == 7)
	assert(settings["monster_weights"] == {"skeleton": 3.0} and settings["monster_limits"] == {"skeleton": 6})
	overrides["monster_weights"]["skeleton"] = 99
	settings["monster_weights"]["skeleton"] = 100
	assert(parameters.to_dict()["settings"]["monster_weights"] == {"skeleton": 3.0})
	assert(DungeonPopulationParameters.prepare("restless", {"monster_weights": {}})["parameters"].to_dict()["settings"]["monster_weights"].is_empty())
	assert(DungeonPopulationParameters.prepare("restless", {"monster_weights": {"skeleton": 0}, "max_monsters": 0})["ok"])
	var legacy := parameters.to_dict()
	legacy["settings"].erase("encounter_density")
	legacy["settings"].erase("room_area_weight")
	var restored := DungeonPopulationParameters.restore(legacy)
	assert(restored["ok"])
	var restored_settings: Dictionary = restored["parameters"].to_dict()["settings"]
	assert(restored_settings["encounter_density"] == -1.0 and restored_settings["room_area_weight"] == 1.0)
	for key in legacy["settings"]:
		assert(restored_settings[key] == legacy["settings"][key])
	var profile := DungeonPopulationCatalog.definition("restless")
	var original_density := profile.density
	var original_weights := profile.monster_weight_overrides.duplicate(true)
	profile.density = 0.2
	profile.monster_weight_overrides = {"skeleton": 8.0, "hunter": 0.0}
	var updated := DungeonPopulationParameters.prepare("restless")
	assert(updated["ok"])
	var updated_settings: Dictionary = updated["parameters"].to_dict()["settings"]
	assert(updated_settings["density"] == profile.density and updated_settings["monster_weights"]["skeleton"] == 8.0)
	assert(not updated_settings["monster_weights"].has("hunter"))
	profile.density = original_density
	profile.monster_weight_overrides = original_weights


func _test_validation() -> void:
	assert(not DungeonPopulationParameters.prepare("unknown")["ok"])
	for overrides in [
		{"unknown": true}, {"encounter_density": -0.5}, {"encounter_density": NAN}, {"encounter_density": 1.1},
		{"room_area_weight": -0.1}, {"room_area_weight": 1.1}, {"room_area_weight": INF}, {"density": NAN}, {"density": INF}, {"density": -0.1}, {"density": 1.1}, {"density": true},
		{"group_probability": "0.5"}, {"group_probability": 2.0}, {"max_group_size": 0}, {"max_group_size": MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS + 1},
		{"max_monsters": -2}, {"max_monsters": 0.5}, {"max_monsters": DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE + 1},
		{"entrance_protection_distance": -1}, {"encounter_min_distance": 1.5},
		{"monster_weights": []}, {"monster_weights": {"unknown": 1}}, {"monster_weights": {"small_monster": 1}},
		{"monster_weights": {"skeleton": -1}}, {"monster_weights": {"skeleton": NAN}}, {"monster_weights": {"skeleton": INF}},
		{"monster_weights": {"skeleton": 1.0e308, "hunter": 1.0e308}}, {"monster_weights": {"skeleton": true}}, {"monster_weights": {1: 1}}, {"monster_limits": {"hunter": -1}},
		{"monster_limits": {"hunter": 1.5}}, {"monster_limits": {"unknown": 1}}, {"monster_limits": {"rabbit_cadaver": 1}}
	]:
		assert(not DungeonPopulationParameters.prepare("restless", overrides)["ok"], str(overrides))
	var profile := DungeonPopulationCatalog.definition("restless").duplicate(true) as DungeonPopulationProfile
	profile.profile_id = "../bad"
	assert(not profile.validation_error().is_empty())
	profile.profile_id = "custom"
	profile.monster_weight_overrides = {"missing": 0}
	assert(not profile.validation_error().is_empty())
	profile.monster_weight_overrides = {}
	profile.max_group_size = MonsterCatalog.MAX_ENCOUNTER_PARTICIPANTS + 1
	assert(not profile.validation_error().is_empty())
