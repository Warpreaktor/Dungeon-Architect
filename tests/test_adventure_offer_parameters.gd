extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _request(profile: AdventureProfile, completed: int, seed_value: int) -> Dictionary:
	var previous := Vector2i.ZERO
	for index in range(completed):
		var next: Vector2i = profile.size_profile.range_after(previous).max_size
		if next == previous:
			break
		previous = next
	var bounds := profile.size_profile.range_after(previous)
	return {"seed": str(seed_value), "count": profile.offer_count,
		"min_size": [bounds.min_size.x, bounds.min_size.y], "max_size": [bounds.max_size.x, bounds.max_size.y], "size_policy": AdventureOfferParameters.SIZE_POLICY_BOUNDS}


func _size(variant: Dictionary) -> Vector2i:
	return Vector2i(variant.generation.width, variant.generation.height)


func _verify_variants(request: Dictionary, profile: AdventureOfferProfile, variants: Array[Dictionary]) -> void:
	assert(variants.size() == request.count)
	var sizes := {}
	var shapes := {}
	var architectures := {}
	var seeds := {}
	for variant in variants:
		var size := _size(variant)
		var generation: Dictionary = variant.generation
		assert(size.x >= request.min_size[0] and size.x <= request.max_size[0])
		assert(size.y >= request.min_size[1] and size.y <= request.max_size[1])
		assert(profile.architecture_ids.has(generation.profile_id))
		assert(profile.theme_ids.is_empty() or profile.theme_ids.has(variant.theme_id))
		var theme := AdventureThemeCatalog.definition(variant.theme_id)
		assert(theme != null and theme.supports_architecture(generation.profile_id))
		assert(theme.available_material_sets().any(func(pair: AdventureThemeMaterials) -> bool: return pair.floor_style_id == variant.floor_style_id and pair.wall_style_id == variant.wall_style_id))
		assert(DungeonGenerationCatalog.definition(generation.profile_id).accepts_adventure_size(size))
		assert(not seeds.has(generation.seed))
		assert(not generation.has("density"))
		seeds[generation.seed] = true
		sizes[size] = true
		shapes[size.x == size.y] = true
		architectures[generation.profile_id] = true
	assert(sizes.size() == mini(request.count, (request.max_size[0] - request.min_size[0] + 1) * (request.max_size[1] - request.min_size[1] + 1)))
	assert(architectures.size() == mini(request.count, profile.architecture_ids.size()))
	if request.get("size_policy") == AdventureOfferParameters.SIZE_POLICY_BOUNDS and request.count >= 2:
		assert(sizes.has(Vector2i(request.min_size[0], request.min_size[1])))
		assert(sizes.has(Vector2i(request.max_size[0], request.max_size[1])))
		if request.count >= 3 and request.max_size[0] - request.min_size[0] == 2 and request.max_size[1] - request.min_size[1] == 2:
			assert(sizes.has(Vector2i(request.min_size[0] + 1, request.min_size[1] + 1)))
		if request.count >= 3 and request.min_size[0] == request.min_size[1] and request.max_size[0] == request.max_size[1] and request.max_size[0] - request.min_size[0] >= 3:
			assert(shapes.size() == 2)
	assert(AdventureOfferParameters.restore(request, JSON.parse_string(JSON.stringify(variants, "", true, true))) == variants)


func _test_progression(profile: AdventureProfile) -> void:
	var signatures := {}
	var samples := 0
	seed(431)
	var expected := randi()
	seed(431)
	for completed in [0, 1, 2, 4, 7, 11, 16, 23, 32, 44, 60, 80, 105, 1000]:
		for seed_value in [0, 1, 2, 3, 73, -45, 9007199254740993, -9223372036854775807]:
			var request := _request(profile, completed, seed_value)
			var variants := AdventureOfferParameters.choose(request, profile.offer_profile)
			_verify_variants(request, profile.offer_profile, variants)
			assert(variants == AdventureOfferParameters.choose(request, profile.offer_profile))
			if completed == 1:
				signatures[JSON.stringify(variants)] = true
			samples += 1
	assert(signatures.size() == 8 and randi() == expected)
	print("Offer parameter sets: ", samples, "; variants: ", samples * profile.offer_count)


func _test_custom_profile(profile: AdventureProfile) -> void:
	var custom := profile.offer_profile.duplicate() as AdventureOfferProfile
	custom.architecture_ids = [profile.offer_profile.architecture_ids[0]]
	custom.theme_ids = [AdventureThemeCatalog.DEFAULT_ID]
	assert(custom.is_valid())
	var request := _request(profile, 2, 777)
	request.count = 5
	var variants := AdventureOfferParameters.choose(request, custom)
	var unrestricted := AdventureOfferParameters.choose(request, profile.offer_profile)
	for index in range(variants.size()):
		assert(_size(variants[index]) == _size(unrestricted[index]))
		assert(variants[index].generation.seed == unrestricted[index].generation.seed)
	_verify_variants(request, custom, variants)
	var used := {}
	for variant in variants.slice(0, 4):
		used[_size(variant)] = true
	assert(used.size() == mini(4, (request.max_size[0] - request.min_size[0] + 1) * (request.max_size[1] - request.min_size[1] + 1)))
	var path := "user://adventure_offer_profile.tres"
	assert(ResourceSaver.save(custom, path) == OK)
	var restored := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AdventureOfferProfile
	assert(restored != null and AdventureOfferParameters.choose(request, restored) == variants)
	custom.architecture_ids = ["unknown_architecture"]
	assert(not custom.is_valid() and AdventureOfferParameters.choose(request, custom).is_empty())
	custom.architecture_ids = [profile.offer_profile.architecture_ids[0]]
	custom.theme_ids = ["invalid theme"]
	assert(not custom.is_valid())
	assert(AdventureOfferParameters.choose({}, profile.offer_profile).is_empty())
	request.min_size = [3, 3]
	request.max_size = [7, 7]
	assert(AdventureOfferParameters.choose(request, profile.offer_profile).is_empty())


func _test_architecture_filter(profile: AdventureProfile) -> void:
	var restricted := profile.duplicate() as AdventureProfile
	restricted.offer_profile = profile.offer_profile.duplicate() as AdventureOfferProfile
	var id := restricted.offer_profile.architecture_ids[0]
	var definition := DungeonGenerationCatalog.definition(id)
	var original := definition.compact_minimum_size
	definition.compact_minimum_size = 0
	restricted.size_profile = AdventureSizeProfile.new()
	restricted.size_profile.initial_side = 10
	restricted.size_profile.maximum_side = restricted.size_profile.initial_side
	var request := _request(restricted, 0, 23)
	var variants := AdventureOfferParameters.choose(request, profile.offer_profile)
	assert(variants.size() == request.count)
	for variant in variants:
		assert(variant.generation.profile_id != id)
	restricted.offer_profile.architecture_ids = [id]
	var session := GameSession.create_adventure(restricted, 23, "quiet_descent")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	var before := session.progress_snapshot()
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(session.progress_snapshot() == before)
	definition.compact_minimum_size = original
	assert(session.adventure_finish_hiring(session.expedition.revision))


func _test_frozen_request(profile: AdventureProfile) -> void:
	var session := GameSession.create_adventure(null, 9007199254740993, "quiet_descent")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	var random_state := session.expedition.random.state
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var request := session.expedition.offer_request()
	assert(session.expedition.random.state == random_state)
	assert(request.variants.size() == profile.offer_count)
	var snapshot := session.progress_snapshot()
	var definition := DungeonGenerationCatalog.definition(request.variants[0].generation.profile_id)
	var previous_density := definition.room_density
	definition.room_density = 1.0 - previous_density
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), {})
	definition.room_density = previous_density
	assert(restored != null and restored.expedition.offer_request() == request)
	var legacy := snapshot.duplicate(true)
	legacy.expedition.offer_request.erase("variants")
	var migrated := GameSession.from_progress_snapshot(legacy, {})
	assert(migrated != null and migrated.expedition.offer_request() == request)
	var copy := restored.expedition.offer_request()
	copy.variants[0].generation.seed = "123"
	assert(restored.expedition.offer_request() == request)
	var custom := profile.duplicate() as AdventureProfile
	custom.offer_profile = profile.offer_profile.duplicate() as AdventureOfferProfile
	custom.offer_profile.architecture_ids = [profile.offer_profile.architecture_ids[0]]
	custom.offer_profile.theme_ids = [AdventureThemeCatalog.DEFAULT_ID]
	custom.offer_count = 1
	restored.adventure_profile = custom
	assert(not restored.adventure_back(restored.expedition.revision, ExpeditionState.HIRE))
	assert(not restored.adventure_finish_hiring(restored.expedition.revision))
	assert(restored.expedition.offer_request() == request)
	for key in ["seed", "width", "profile_id"]:
		var broken := snapshot.duplicate(true)
		broken.expedition.offer_request.variants[0].generation[key] = "123" if key == "seed" else ("unknown" if key == "profile_id" else 65)
		assert(GameSession.from_progress_snapshot(broken, {}) == null)
	var broken := snapshot.duplicate(true)
	broken.expedition.offer_request.variants.pop_back()
	assert(GameSession.from_progress_snapshot(broken, {}) == null)
	broken = snapshot.duplicate(true)
	broken.expedition.offer_request.variants[0].floor_style_id = TerrainStyleCatalog.default_id("wall")
	assert(GameSession.from_progress_snapshot(broken, {}) == null)


func _test_compact_geometry(profile: AdventureProfile) -> void:
	var checked := 0
	for id in profile.offer_profile.architecture_ids:
		var definition := DungeonGenerationCatalog.definition(id)
		assert(definition.minimum_size > definition.compact_minimum_size)
		for width in range(definition.compact_minimum_size, definition.minimum_size):
			for height in range(definition.compact_minimum_size, definition.minimum_size):
				for seed_value in range(6):
					var size := Vector2i(width, height)
					assert(not DungeonGenerationParameters.prepare(size, id, seed_value).ok)
					var prepared := DungeonGenerationParameters.prepare_adventure(size, id, seed_value)
					assert(prepared.ok)
					var parameters: DungeonGenerationParameters = prepared.parameters
					var restored := DungeonGenerationParameters.restore(parameters.to_dict())
					assert(restored.ok)
					var result := DungeonGenerationService.generate(restored.parameters)
					assert(result.ok, "%s %s seed %s: %s" % [id, size, seed_value, result.get("error")])
					if not result.ok:
						continue
					var draft: DungeonGenerationDraft = result.draft
					assert(Vector2i(draft.map_data.width, draft.map_data.height) == size)
					assert(draft.map_data.map_id.is_empty() and result.validation.ok)
					checked += 1
		for size in [Vector2i(8, 12), Vector2i(12, 8), Vector2i(8, 14), Vector2i(14, 8), Vector2i(8, 64), Vector2i(64, 8)]:
			for seed_value in [0, 42]:
				var prepared := DungeonGenerationParameters.prepare_adventure(size, id, seed_value)
				assert(prepared.ok and not DungeonGenerationParameters.prepare(size, id, seed_value).ok)
				var result := DungeonGenerationService.generate(prepared.parameters)
				assert(result.ok, "%s %s seed %s: %s" % [id, size, seed_value, result.get("error")])
				checked += 1
		assert(not DungeonGenerationParameters.prepare_adventure(Vector2i(definition.compact_minimum_size - 1, definition.minimum_size), id, 42).ok)
	print("Compact geometry checks: ", checked)


func _run() -> void:
	var profile := AdventureProfile.default_profile()
	_test_progression(profile)
	_test_custom_profile(profile)
	_test_architecture_filter(profile)
	_test_frozen_request(profile)
	_test_compact_geometry(profile)
	print("Adventure offer parameters OK")
	quit()
