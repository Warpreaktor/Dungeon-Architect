extends SceneTree

const KEY := DungeonPopulationConfiguration.METADATA_KEY


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_model()

	print("Dungeon population configuration: OK")
	quit()


func _test_model() -> void:
	var source := DungeonMap.create_blank(20, 20)
	assert(source.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(source.place_entity("monster", 5, 5, {"monster_id": "skeleton"}, "manual"))
	assert(source.place_population_monster(["skeleton", "hunter"], Vector2i(10, 10), "auto"))
	var legacy := source.to_dict().duplicate(true)
	var restored := DungeonMap.from_dict(legacy)
	assert(restored != null and not restored.random_population_configuration().enabled)
	assert(restored.to_dict() == legacy and not restored.metadata.has(KEY))
	var prepared := DungeonPopulationParameters.prepare("inferno", {"distribution_id": "progressive", "density": 0.123456789012345, "monster_weights": {"skeleton": 3.123456789012345, "kadavr": 1.0}, "monster_limits": {"skeleton": 4, "kadavr": 1}, "max_monsters": 9})
	var parameters: DungeonPopulationParameters = prepared["parameters"]
	assert(source.set_random_population_configuration(true, parameters))
	assert(not source.set_random_population_configuration(true, parameters))
	assert(source.entities == legacy["entities"] and source.terrain == legacy["terrain"])
	var config := source.random_population_configuration()
	assert(config.enabled and config.parameters.to_dict() == parameters.to_dict())
	var raw: Dictionary = source.to_dict().duplicate(true)
	assert(raw["metadata"][KEY].keys().size() == 2 and raw["metadata"][KEY]["parameters"].keys().size() == 2)
	assert(not raw["metadata"][KEY].has("seed") and not raw["metadata"][KEY].has("encounters"))
	var decoded := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(raw, "", true, true)))
	assert(decoded != null and decoded.random_population_configuration().enabled)
	assert(decoded.random_population_configuration().parameters.to_dict() == parameters.to_dict())
	assert(source.copy_for_population().random_population_configuration().parameters.to_dict() == parameters.to_dict())
	var old_raw := raw.duplicate(true)
	old_raw["metadata"][KEY]["parameters"]["settings"].erase("encounter_density")
	old_raw["metadata"][KEY]["parameters"]["settings"].erase("room_area_weight")
	old_raw["metadata"][KEY]["parameters"]["settings"].erase("distribution_id")
	var old_map := DungeonMap.from_dict(old_raw)
	var old_configuration := old_map.random_population_configuration()
	assert(old_configuration.enabled and old_map.to_dict() == old_raw)
	assert(old_configuration.parameters.to_dict()["settings"]["encounter_density"] == -1.0)
	assert(old_configuration.parameters.to_dict()["settings"]["distribution_id"] == DungeonDistributionCatalog.DEFAULT_PROFILE_ID)
	assert(old_configuration.parameters.to_dict()["settings"]["density"] == parameters.to_dict()["settings"]["density"])
	assert(source.set_random_population_configuration(false, parameters))
	assert(not source.random_population_configuration().enabled and source.random_population_configuration().parameters.to_dict() == parameters.to_dict())
	assert(source.set_random_population_configuration(true, source.random_population_configuration().parameters))
	var bad_parameters: Array = [null, [], {}, {"profile_id": "unknown", "settings": parameters.to_dict()["settings"]}, {"profile_id": "inferno", "settings": {}}, {"profile_id": "inferno", "settings": parameters.to_dict()["settings"], "seed": "42"}]
	for key in ["distribution_id", "density", "max_group_size", "monster_weights", "monster_limits"]:
		var invalid := parameters.to_dict()
		invalid["settings"][key] = null
		bad_parameters.append(invalid)
	var unknown := parameters.to_dict()
	unknown["settings"]["monster_weights"]["unknown"] = 1
	bad_parameters.append(unknown)
	var invalid_configurations: Array = [null, true, [], {}, {"enabled": "true", "parameters": parameters.to_dict()}, {"enabled": true, "parameters": parameters.to_dict(), "seed": "42"}]
	for bad in bad_parameters:
		invalid_configurations.append({"enabled": true, "parameters": bad})
	for bad in invalid_configurations:
		var invalid := legacy.duplicate(true)
		invalid["metadata"][KEY] = bad
		var map_ref := DungeonMap.from_dict(invalid)
		assert(map_ref != null and not map_ref.random_population_configuration().enabled)
		assert(map_ref.to_dict() == invalid, str(bad))
		assert(map_ref.random_population_configuration().parameters != null)
