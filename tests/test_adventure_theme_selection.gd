extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _profile(theme_ids: Array[String]) -> AdventureProfile:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.offer_profile = profile.offer_profile.duplicate() as AdventureOfferProfile
	profile.offer_profile.theme_ids = theme_ids
	return profile


func _request(seed_value: int, size: Vector2i) -> Dictionary:
	return {"seed": str(seed_value), "count": AdventureProfile.default_profile().offer_count,
		"min_size": [size.x, size.y], "max_size": [size.x, size.y]}


func _assert_materials(variant: Dictionary, dungeon: DungeonMap) -> void:
	var theme := AdventureThemeCatalog.definition(variant.theme_id)
	assert(theme != null and theme.supports_architecture(variant.generation.profile_id))
	assert(theme.available_material_sets().any(func(pair: AdventureThemeMaterials) -> bool: return pair.floor_style_id == variant.floor_style_id and pair.wall_style_id == variant.wall_style_id))
	assert(AdventureOfferPassport.describe(dungeon.to_dict()).theme_id == variant.theme_id)
	assert(AdventureOfferPassport.matches_materials(dungeon, variant))


func _test_geometry() -> void:
	var stone := _profile(["stone_dungeon"])
	var ruined := _profile(["ruined_dungeon"])
	var count := 0
	var changed_names := 0
	for size in [Vector2i(8, 8), Vector2i(9, 8), Vector2i(32, 24), Vector2i(64, 64)]:
		for seed_value in [0, 73, 901]:
			var request := _request(seed_value, size)
			var state := ExpeditionState.create(seed_value)
			var first := request.duplicate(true)
			var second := request.duplicate(true)
			first.variants = AdventureOfferParameters.choose(request, stone.offer_profile)
			second.variants = AdventureOfferParameters.choose(request, ruined.offer_profile)
			var a := AdventureGeometryAdapter.generate(AdventureGeometryAdapter.prepare(first, state.expedition_id, 1, 1))
			var b := AdventureGeometryAdapter.generate(AdventureGeometryAdapter.prepare(second, state.expedition_id, 1, 1))
			assert(a.ok and b.ok)
			for index in range(request.count):
				var av: Dictionary = first.variants[index]
				var bv: Dictionary = second.variants[index]
				var am: DungeonMap = a.maps[index]
				var bm: DungeonMap = b.maps[index]
				assert(av.generation == bv.generation)
				assert(am.display_name == av.name and bm.display_name == bv.name)
				if av.name != bv.name:
					changed_names += 1
				assert(am.terrain == bm.terrain and am.entities == bm.entities)
				assert(am.terrain_styles() != bm.terrain_styles())
				assert(DungeonGenerationValidator.validate_skeleton(am).ok and DungeonGenerationValidator.validate_skeleton(bm).ok)
				_assert_materials(av, am)
				_assert_materials(bv, bm)
				count += 1
	assert(changed_names > 0)
	print("Theme topology comparisons: ", count, "; changed names: ", changed_names)


func _test_selection() -> void:
	var profile := _profile(["paved_passages"])
	var request := _request(73, Vector2i(8, 8))
	var variants := AdventureOfferParameters.choose(request, profile.offer_profile)
	assert(variants.size() == request.count)
	for variant in variants:
		assert(variant.theme_id == "paved_passages" and variant.generation.profile_id != "burrows")
	profile.offer_profile.architecture_ids = ["burrows"]
	assert(AdventureOfferParameters.choose(request, profile.offer_profile).is_empty())
	profile.offer_profile.theme_ids = ["missing_theme"]
	assert(AdventureOfferParameters.choose(request, profile.offer_profile).is_empty())
	profile.offer_profile.theme_ids = []
	profile.offer_profile.architecture_ids = ["catacombs"]
	var theme_counts := {}
	var pair_counts := {}
	for seed_value in range(512):
		var chosen := AdventureOfferParameters.choose(_request(seed_value, Vector2i(8, 8)), profile.offer_profile)
		assert(chosen.size() == request.count)
		for variant in chosen:
			theme_counts[variant.theme_id] = theme_counts.get(variant.theme_id, 0) + 1
			if variant.theme_id == "ruined_dungeon":
				pair_counts[variant.floor_style_id] = pair_counts.get(variant.floor_style_id, 0) + 1
	var available := AdventureThemeCatalog.available_themes("catacombs")
	assert(theme_counts.size() == available.size())
	for theme in available:
		assert(theme_counts.has(theme.theme_id))
	assert(theme_counts.stone_dungeon > theme_counts.ruined_dungeon and theme_counts.stone_dungeon > theme_counts.paved_passages)
	assert(pair_counts.crypt_floor > pair_counts.small_cobblestone)
	print("Weighted themes: ", theme_counts, "; ruined pairs: ", pair_counts)


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _roundtrip(session: GameSession) -> GameSession:
	return GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {})


func _test_fallback_and_persistence() -> void:
	var session := GameSession.create_adventure(_profile(["ruined_dungeon"]), 73, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var request := session.expedition.offer_request()
	var original := TerrainStyleCatalog.definition("ruined_walls")
	var broken := original.duplicate() as TerrainStyleDefinition
	broken.tile_set = null
	var cache: Dictionary = ResourceCatalog._resources_by_directory[TerrainStyleCatalog.DIRECTORY]
	cache[original.style_id] = broken
	session = _roundtrip(session)
	assert(session != null and session.expedition.offer_request() == request)
	var job := session.adventure_offer_geometry_job()
	assert(not job.is_empty())
	for input in job.inputs:
		assert(input.theme_id == AdventureThemeCatalog.DEFAULT_ID and input.wall_style_id == TerrainStyleCatalog.default_id("wall") and input.floor_style_id == TerrainStyleCatalog.default_id("floor"))
	var result := AdventureGeometryAdapter.generate(job)
	assert(result.ok and session.adventure_publish_offer_geometry(result))
	for index in range(job.inputs.size()):
		var variant: Dictionary = session.expedition.offer_request().variants[index]
		assert(variant.theme_id == job.inputs[index].theme_id and variant.generation == request.variants[index].generation)
		_assert_materials(variant, result.maps[index])
	cache[original.style_id] = original
	var fixed := session.expedition.offers()
	session = _roundtrip(session)
	assert(session != null and _canonical(session.expedition.offers()) == _canonical(fixed))
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(_canonical(session.expedition.offers()) == _canonical(fixed) and session.adventure_offer_geometry_job().is_empty())
	var ready := GameSession.create_adventure(_profile(["ruined_dungeon"]), 73, "quiet_descent")
	assert(ready.adventure_hire(ready.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(ready.adventure_finish_hiring(ready.expedition.revision))
	var ready_result := AdventureGeometryAdapter.generate(ready.adventure_offer_geometry_job())
	assert(ready_result.ok)
	var map_ref: DungeonMap = ready_result.maps[0]
	var variant: Dictionary = ready.expedition.offer_request().variants[0]
	var cell := map_ref.find_entity_position("player_spawn")
	var changed := TerrainStyleCatalog.default_id("floor") if variant.floor_style_id != TerrainStyleCatalog.default_id("floor") else "small_cobblestone"
	assert(map_ref.set_terrain(cell.x, cell.y, "floor", changed))
	AdventureOfferPassport.seal(map_ref, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
	assert(not ready.adventure_publish_offer_geometry(ready_result))
	assert(map_ref.set_terrain(cell.x, cell.y, "floor", variant.floor_style_id))
	AdventureOfferPassport.seal(map_ref, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
	assert(ready.adventure_publish_offer_geometry(ready_result))
	var ready_fixed := ready.expedition.offers()
	cache[original.style_id] = broken
	ready = _roundtrip(ready)
	assert(ready != null and _canonical(ready.expedition.offers()) == _canonical(ready_fixed))
	var id: String = ready.expedition.offer_passports()[0].id
	var restored_map := ready.expedition.offered_map(id)
	assert(restored_map.terrain_style_at("wall", Vector2i.ZERO) == original.style_id)
	assert(WallTiles.atlas_for_cell(restored_map, Vector2i.ZERO) == WallTiles.atlas())
	assert(ready.adventure_confirm_selection(ready.expedition.revision, id))
	assert(not ExpeditionPreparation.compute(ready.expedition.generation_request()).is_empty())
	ready = _roundtrip(ready)
	assert(ready != null and _canonical(ready.expedition.offers()) == _canonical(ready_fixed))
	cache[original.style_id] = original
	assert(WallTiles.atlas_for_cell(ready.expedition.offered_map(id), Vector2i.ZERO) == original.atlas())
	assert(not ExpeditionPreparation.compute(ready.expedition.generation_request()).is_empty())
	print("Theme fallback, publication and saved snapshots OK")


func _test_legacy() -> void:
	var session := GameSession.create_adventure(null, 73, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var snapshot := session.progress_snapshot()
	for variant in snapshot.expedition.offer_request.variants:
		variant.erase("theme_id")
		variant.floor_style_id = "small_cobblestone"
		variant.wall_style_id = "ruined_walls"
	session = GameSession.from_progress_snapshot(snapshot, {})
	assert(session != null)
	var job := session.adventure_offer_geometry_job()
	var result := AdventureGeometryAdapter.generate(job)
	assert(result.ok and session.adventure_publish_offer_geometry(result))
	var fixed := _canonical(session.expedition.offers())
	session = _roundtrip(session)
	assert(session != null and _canonical(session.expedition.offers()) == fixed)
	for passport in session.expedition.offer_passports():
		assert(passport.theme_id == DungeonMap.DEFAULT_THEME and passport.floor_style_id == "small_cobblestone" and passport.wall_style_id == "ruined_walls")
	assert(session.adventure_confirm_selection(session.expedition.revision, session.expedition.offer_passports()[0].id))
	assert(not ExpeditionPreparation.compute(session.expedition.generation_request()).is_empty())
	print("Legacy pending and sealed offers OK")


func _run() -> void:
	_test_selection()
	_test_geometry()
	_test_fallback_and_persistence()
	_test_legacy()
	quit()
