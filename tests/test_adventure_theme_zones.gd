extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _request(size: Vector2i, seed_value: int) -> Dictionary:
	return {"seed": str(seed_value), "count": AdventureProfile.default_profile().offer_count,
		"min_size": [size.x, size.y], "max_size": [size.x, size.y]}


func _profile() -> AdventureOfferProfile:
	return AdventureProfile.default_profile().offer_profile.duplicate() as AdventureOfferProfile


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _test_zones() -> void:
	var profile := _profile()
	var count := 0
	var zone_counts := {}
	var max_elapsed := 0
	for size in [Vector2i(8, 8), Vector2i(8, 64), Vector2i(31, 33), Vector2i(32, 32), Vector2i(16, 64), Vector2i(32, 64), Vector2i(64, 64)]:
		for seed_value in [0, 1, 73, 901, 9007199254740993]:
			var request := _request(size, seed_value)
			request.variants = AdventureOfferParameters.choose(request, profile)
			var state := ExpeditionState.create(seed_value)
			var job := AdventureGeometryAdapter.prepare(request, state.expedition_id, 1, 1)
			var start := Time.get_ticks_usec()
			var generated := AdventureGeometryAdapter.generate(job)
			max_elapsed = maxi(max_elapsed, Time.get_ticks_usec() - start)
			assert(generated.ok, str(generated))
			for index in range(generated.maps.size()):
				var dungeon: DungeonMap = generated.maps[index]
				var variant: Dictionary = request.variants[index]
				var expected := mini(profile.zone_count(size), AdventureThemeCatalog.available_themes(variant.generation.profile_id).size())
				var reference: Dictionary = DungeonGenerationService.generate(job.inputs[index].parameters)
				assert(reference.ok)
				var draft: DungeonGenerationDraft = reference.draft
				assert(dungeon.terrain == draft.map_data.terrain and dungeon.entities == draft.map_data.entities)
				assert(DungeonGenerationValidator.validate_skeleton(dungeon).ok)
				assert(AdventureOfferPassport.matches_variant(dungeon.to_dict(), variant, dungeon.map_id))
				assert(AdventureOfferPassport.matches_materials(dungeon, variant))
				var zones: Dictionary = dungeon.metadata.get(AdventureThemeZones.METADATA_KEY, {})
				assert(expected == 1 if zones.is_empty() else zones.zones.size() == expected)
				zone_counts[expected] = zone_counts.get(expected, 0) + 1
				var seen := {}
				for y in range(dungeon.height):
					for x in range(dungeon.width):
						var cell := Vector2i(x, y)
						var zone := AdventureThemeZones.zone_at(dungeon, cell)
						assert(not zone.is_empty())
						seen[zone.id] = true
						assert(FloorTiles.atlas_for_cell(dungeon, cell) == FloorTiles.atlas(zone.floor_style_id))
						if dungeon.get_terrain(x, y) == "wall":
							assert(WallTiles.atlas_for_cell(dungeon, cell) == WallTiles.atlas(zone.wall_style_id))
				assert(seen.size() == expected)
				for room in draft.area_rooms:
					var owners := {}
					for y in range(room.position.y, room.end.y):
						for x in range(room.position.x, room.end.x):
							if dungeon.get_terrain(x, y) == "floor":
								owners[AdventureThemeZones.zone_at(dungeon, Vector2i(x, y)).id] = true
					assert(owners.size() == 1)
				var saved := DungeonMap.from_dict(JSON.parse_string(JSON.stringify(dungeon.to_dict(), "", true, true)))
				assert(saved != null and _canonical(saved.to_dict()) == _canonical(dungeon.to_dict()))
				assert(AdventureOfferPassport.matches_materials(saved, variant))
				count += 1
			if size == Vector2i(64, 64):
				var repeat := AdventureGeometryAdapter.generate(job)
				assert(repeat.ok)
				for index in range(repeat.maps.size()):
					assert(_canonical(repeat.maps[index].to_dict()) == _canonical(generated.maps[index].to_dict()))
	print("Theme zones: ", count, " maps; zone counts=", zone_counts, "; max batch time (us)=", max_elapsed)


func _test_policy() -> void:
	var profile := _profile()
	var request := _request(Vector2i(64, 64), 73)
	var unrestricted := AdventureOfferParameters.choose(request, profile)
	profile.max_zones = 1
	var single := AdventureOfferParameters.choose(request, profile)
	for index in range(single.size()):
		assert(not single[index].has("zone_palette"))
		assert(single[index].generation == unrestricted[index].generation and single[index].name == unrestricted[index].name and single[index].theme_id == unrestricted[index].theme_id)
	profile.max_zones = 3
	profile.theme_ids = ["stone_dungeon"]
	for variant in AdventureOfferParameters.choose(request, profile):
		assert(not variant.has("zone_palette"))
	profile.theme_ids = []
	profile.multi_zone_min_area = 64
	profile.zone_area_per_extra = 64
	var small_request := _request(Vector2i(8, 8), 73)
	assert(AdventureOfferParameters.choose(small_request, profile)[0].zone_palette.size() == 2)
	var state := ExpeditionState.create(73)
	small_request.variants = AdventureOfferParameters.choose(small_request, profile)
	var generated := AdventureGeometryAdapter.generate(AdventureGeometryAdapter.prepare(small_request, state.expedition_id, 1, 1))
	assert(generated.ok)
	for dungeon in generated.maps:
		assert(AdventureOfferPassport.matches_materials(dungeon, AdventureOfferPassport.describe(dungeon.to_dict())))
	profile.max_zones = AdventureThemeZones.MAX_ZONES + 1
	assert(not profile.is_valid())
	var author_map := DungeonMap.create_blank(8, 8)
	assert(AdventureThemeZones.zone_at(author_map, Vector2i(1, 1)).is_empty())
	print("Zone thresholds, single-theme fallback and unchanged geometry RNG OK")


func _assert_disconnected_zone_rejected(dungeon: DungeonMap, variant: Dictionary) -> void:
	var copy := dungeon.copy_for_population()
	var zone_data: Dictionary = copy.metadata[AdventureThemeZones.METADATA_KEY]
	var spawn := copy.find_entity_position("player_spawn")
	for y in range(1, copy.height - 1):
		for x in range(1, copy.width - 1):
			var cell := Vector2i(x, y)
			if cell == spawn or copy.get_terrain(x, y) != "floor" or zone_data.rows[y][x] != 0:
				continue
			var surrounded := true
			for direction in AdventureThemeZones.DIRECTIONS:
				var neighbor := cell + direction
				if zone_data.rows[neighbor.y][neighbor.x] != 0:
					surrounded = false
			if not surrounded:
				continue
			zone_data.rows[y][x] = 1
			copy.set_terrain(x, y, "floor", zone_data.zones[1].floor_style_id)
			assert(copy.terrain_style_at("floor", cell) == zone_data.zones[1].floor_style_id)
			AdventureOfferPassport.seal(copy, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
			assert(AdventureOfferPassport.matches_variant(copy.to_dict(), variant, copy.map_id))
			assert(not AdventureThemeZones.validate(copy, variant))
			assert(ExpeditionState._decode_map(copy.to_dict()) == null)
			return
	assert(false, "Missing isolated-zone test cell")


func _test_persistence() -> void:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.size_profile = AdventureSizeProfile.new()
	profile.size_profile.minimum_size = Vector2i(64, 64)
	profile.size_profile.maximum_size = Vector2i(64, 64)
	var session := GameSession.create_adventure(profile, 73, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var request := session.expedition.offer_request()
	var store := ProgressSaveStore.new("user://zones_saves", "user://zones_campaigns")
	assert(store.save_game(session, {}, 1), store.last_error)
	session = store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(session != null and _canonical(session.expedition.offer_request()) == _canonical(request))
	var result := AdventureGeometryAdapter.generate(session.adventure_offer_geometry_job())
	assert(result.ok)
	var first: DungeonMap = result.maps[0]
	var variant: Dictionary = request.variants[0]
	_assert_disconnected_zone_rejected(first, variant)
	var good: Dictionary = first.metadata[AdventureThemeZones.METADATA_KEY].duplicate(true)
	var zone_data: Dictionary = first.metadata[AdventureThemeZones.METADATA_KEY]
	zone_data.rows[0][0] = 999
	AdventureOfferPassport.seal(first, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
	assert(not session.adventure_publish_offer_geometry(result))
	first.metadata[AdventureThemeZones.METADATA_KEY] = good.duplicate(true)
	zone_data = first.metadata[AdventureThemeZones.METADATA_KEY]
	zone_data.zones[1].theme_id = "foreign_theme"
	AdventureOfferPassport.seal(first, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
	assert(not session.adventure_publish_offer_geometry(result))
	first.metadata[AdventureThemeZones.METADATA_KEY] = good.duplicate(true)
	var spawn := first.find_entity_position("player_spawn")
	first.metadata[AdventureThemeZones.METADATA_KEY].rows[spawn.y][spawn.x] = 1
	AdventureOfferPassport.seal(first, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
	assert(not session.adventure_publish_offer_geometry(result))
	first.metadata[AdventureThemeZones.METADATA_KEY] = good
	AdventureOfferPassport.seal(first, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
	assert(session.adventure_publish_offer_geometry(result))
	var fixed := _canonical(session.expedition.offers())
	assert(store.save_game(session, {}, 1), store.last_error)
	session = store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(session != null and _canonical(session.expedition.offers()) == fixed)
	assert(session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	assert(session.adventure_offer_geometry_job().is_empty() and _canonical(session.expedition.offers()) == fixed)
	var selected_id: String = session.expedition.offer_passports()[0].id
	assert(session.adventure_confirm_selection(session.expedition.revision, selected_id))
	assert(not ExpeditionPreparation.compute(session.expedition.generation_request()).is_empty())
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(_canonical(session.map_data.metadata[AdventureThemeZones.METADATA_KEY]) == _canonical(good))
	assert(store.save_game(session, {}, 1), store.last_error)
	session = store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(session != null and _canonical(session.map_data.metadata[AdventureThemeZones.METADATA_KEY]) == _canonical(good))
	print("Zone snapshot, invalid publication, return, preparation, entry and exploration reload OK")


func _test_asset_fallback() -> void:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.size_profile = AdventureSizeProfile.new()
	profile.size_profile.minimum_size = Vector2i(64, 64)
	profile.size_profile.maximum_size = Vector2i(64, 64)
	var session := GameSession.create_adventure(profile, 73, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var request := session.expedition.offer_request()
	var initial := AdventureGeometryAdapter.generate(session.adventure_offer_geometry_job())
	assert(initial.ok)
	var original := TerrainStyleCatalog.definition("ruined_walls")
	var broken := original.duplicate() as TerrainStyleDefinition
	broken.tile_set = null
	var cache: Dictionary = ResourceCatalog._resources_by_directory[TerrainStyleCatalog.DIRECTORY]
	cache[original.style_id] = broken
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {})
	assert(restored != null and _canonical(restored.expedition.offer_request()) == _canonical(request))
	var replacement := AdventureGeometryAdapter.generate(restored.adventure_offer_geometry_job())
	assert(replacement.ok and restored.adventure_publish_offer_geometry(replacement))
	for index in range(replacement.maps.size()):
		var dungeon: DungeonMap = replacement.maps[index]
		var old: DungeonMap = initial.maps[index]
		assert(dungeon.terrain == old.terrain and dungeon.entities == old.entities)
		assert(AdventureOfferPassport.matches_materials(dungeon, restored.expedition.offer_request().variants[index]))
		for entry in dungeon.terrain_styles():
			assert(entry.style != original.style_id)
	cache[original.style_id] = original
	assert(session.adventure_publish_offer_geometry(initial))
	var fixed := _canonical(session.expedition.offers())
	cache[original.style_id] = broken
	var saved := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {})
	assert(saved != null and _canonical(saved.expedition.offers()) == fixed)
	cache[original.style_id] = original
	print("Missing secondary materials resolved before generation; finished zones remain fixed")


func _run() -> void:
	_test_policy()
	_test_zones()
	_test_persistence()
	_test_asset_fallback()
	quit()
