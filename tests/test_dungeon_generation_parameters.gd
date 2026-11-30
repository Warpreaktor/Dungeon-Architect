extends SceneTree


func _initialize() -> void:
	_test_profiles()
	_test_size_presets()
	_test_validation()
	_test_reproducibility()
	_test_independence()
	print("Dungeon generation parameters: OK")
	quit()


func _test_profiles() -> void:
	var ids := DungeonGenerationCatalog.list_ids()
	assert(ids.has("catacombs") and ids.has("burrows") and ids.has("interweaving"))
	for profile_id in ids:
		var profile := DungeonGenerationCatalog.definition(profile_id)
		assert(profile != null and profile.validation_error().is_empty())
		var result := DungeonGenerationParameters.prepare(Vector2i.ZERO, profile_id, 0)
		assert(result["ok"])
		var parameters: DungeonGenerationParameters = result["parameters"]
		var metadata := parameters.to_dict()
		assert(metadata["width"] == profile.default_size.x and metadata["height"] == profile.default_size.y)
		assert(metadata["strategy_id"] == profile.strategy_id and metadata["algorithm_version"] == profile.algorithm_version)
		assert(metadata["settings"] == profile.settings_for(profile.default_size))
		assert(DungeonGenerationParameters.prepare(Vector2i(profile.minimum_size, DungeonMap.MAX_SIZE), profile_id, 0)["ok"])
		assert(not DungeonGenerationParameters.prepare(Vector2i(profile.minimum_size - 1, profile.minimum_size), profile_id, 0)["ok"])
	assert(DungeonGenerationCatalog.definition("burrows").corridor_winding > DungeonGenerationCatalog.definition("catacombs").corridor_winding)
	assert(DungeonGenerationCatalog.definition("interweaving").loop_chance > DungeonGenerationCatalog.definition("catacombs").loop_chance)


func _test_size_presets() -> void:
	for profile_id in DungeonGenerationCatalog.list_ids():
		var profile := DungeonGenerationCatalog.definition(profile_id)
		var presets := profile.size_presets()
		assert(presets["medium"] == profile.default_size)
		assert(presets["small"].x < presets["medium"].x and presets["small"].y < presets["medium"].y)
		assert(presets["large"].x > presets["medium"].x and presets["large"].y > presets["medium"].y)
		for dimensions: Vector2i in presets.values():
			assert(profile.accepts_size(dimensions))
			var result := DungeonGenerationParameters.prepare(dimensions, profile_id, 42)
			assert(result["ok"])
			assert(DungeonGenerationService.generate(result["parameters"])["ok"])
	var profile := DungeonGenerationCatalog.definition("catacombs").duplicate() as DungeonGenerationProfile
	profile.small_size = Vector2i.ZERO
	profile.large_size = Vector2i(DungeonMap.MAX_SIZE + 1, DungeonMap.MAX_SIZE + 2)
	assert(profile.size_presets()["small"] == Vector2i(profile.minimum_size, profile.minimum_size))
	assert(profile.size_presets()["large"] == Vector2i(DungeonMap.MAX_SIZE, DungeonMap.MAX_SIZE))
	profile.default_size = Vector2i(40, 28)
	assert(profile.size_presets()["medium"] == profile.default_size)


func _test_validation() -> void:
	assert(DungeonGenerationParameters.prepare()["ok"])
	for size in [Vector2i(0, 32), Vector2i(-1, 32), Vector2i(32, DungeonMap.MAX_SIZE + 1)]:
		assert(DungeonGenerationParameters.prepare(size)["error"] == "invalid_size")
	assert(DungeonGenerationParameters.prepare(Vector2i.ZERO, "unknown")["error"] == "invalid_profile")
	for invalid_seed in [1.0, true, "", "1.2", "9223372036854775808", "-9223372036854775809", "01"]:
		assert(DungeonGenerationParameters.prepare(Vector2i.ZERO, "catacombs", invalid_seed)["error"] == "invalid_seed")
	var profile := DungeonGenerationCatalog.definition("catacombs").duplicate() as DungeonGenerationProfile
	profile.room_max_size = profile.room_min_size - 1
	assert(profile.validation_error() == "invalid_room_settings")
	profile = DungeonGenerationCatalog.definition("catacombs").duplicate() as DungeonGenerationProfile
	profile.loop_chance = NAN
	assert(profile.validation_error() == "invalid_probability")
	profile = DungeonGenerationCatalog.definition("catacombs").duplicate() as DungeonGenerationProfile
	profile.minimum_size = DungeonMap.MAX_SIZE + 1
	assert(profile.validation_error() == "invalid_profile_size")
	profile = DungeonGenerationCatalog.definition("catacombs").duplicate() as DungeonGenerationProfile
	profile.room_max_size = DungeonMap.MAX_SIZE
	var small_size := Vector2i(profile.minimum_size, profile.minimum_size)
	assert(profile.settings_for(small_size)["room_max_size"] == profile.minimum_size - 2)


func _test_reproducibility() -> void:
	for seed_value in [0, -1, 123456, "9223372036854775807", "-9223372036854775808", "9007199254740993", null]:
		var first: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(24, 36), "burrows", seed_value)["parameters"]
		var metadata := first.to_dict()
		var restored: Dictionary = JSON.parse_string(JSON.stringify(metadata))
		assert(restored["seed"] is String and restored["seed"] == metadata["seed"])
		if seed_value != null:
			assert(restored["seed"] == str(seed_value))
		var repeated: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i(24, 36), "burrows", restored["seed"])["parameters"]
		assert(repeated.to_dict() == metadata)
		var first_rng := first.create_rng()
		var repeated_rng := repeated.create_rng()
		for i in range(64):
			assert(first_rng.randi() == repeated_rng.randi())
	var a: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i.ZERO, "catacombs", 1)["parameters"]
	var b: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i.ZERO, "catacombs", 2)["parameters"]
	assert(a.create_rng().randi() != b.create_rng().randi())


func _test_independence() -> void:
	var profile := DungeonGenerationCatalog.definition("catacombs")
	var original_density := profile.room_density
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(Vector2i.ZERO, "catacombs", 42)["parameters"]
	var snapshot := parameters.to_dict()
	snapshot["settings"]["room_density"] = -1.0
	assert(parameters.to_dict()["settings"]["room_density"] == original_density)
	assert(profile.room_density == original_density)
	var rng := parameters.create_rng()
	var expected := parameters.create_rng().randi()
	assert(rng.randi() == expected)
	rng.randi()
	assert(parameters.create_rng().randi() == expected)
	seed(17)
	var global_expected := randi()
	seed(17)
	var randomized: DungeonGenerationParameters = DungeonGenerationParameters.prepare()["parameters"]
	randomized.create_rng().randi()
	assert(randi() == global_expected)
