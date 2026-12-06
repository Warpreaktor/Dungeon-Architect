extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _roundtrip(session: GameSession) -> GameSession:
	return GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {})


func _session(profile: AdventureProfile = null) -> GameSession:
	var session := GameSession.create_adventure(profile, 9007199254740993, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	return session


func _test_streams() -> void:
	var profile := AdventureProfile.default_profile().offer_profile.duplicate() as AdventureOfferProfile
	var request := {"seed": "9007199254740993", "count": 3, "min_size": [64, 64], "max_size": [64, 64]}
	var variants := AdventureOfferParameters.choose(request, profile)
	assert(variants.size() == request.count)
	var lexicon := AdventureNameGenerator.lexicon_for(profile.name_locale)
	var used := {}
	var seeds := {}
	for index in range(variants.size()):
		var variant := variants[index]
		var architecture: String = variant.generation.profile_id
		for domain in ["theme", "style", "names", "zones", "geometry"]:
			var rng := AdventureOfferParameters._offer_rng(request.seed, domain, index)
			assert(not seeds.has(rng.seed))
			seeds[rng.seed] = true
			assert(rng.seed == AdventureOfferParameters._domain_seed(request.seed, "%s:%d" % [domain, index]))
		var style := AdventureThemeCatalog.choose_materials(AdventureThemeCatalog.available_themes(architecture, profile.theme_ids),
			AdventureOfferParameters._offer_rng(request.seed, "theme", index), AdventureOfferParameters._offer_rng(request.seed, "style", index))
		for key in style:
			assert(style[key] == variant[key])
		var context := AdventureNameGenerator.context_for(architecture, style)
		assert(AdventureNameGenerator.generate(lexicon, context, AdventureOfferParameters._offer_rng(request.seed, "names", index), used) == variant.name)
		used[variant.name] = true
	profile.name_locale = "en"
	profile.max_zones = 1
	var other := AdventureOfferParameters.choose(request, profile)
	for index in range(other.size()):
		assert(other[index].generation == variants[index].generation)
		for key in ["theme_id", "floor_style_id", "wall_style_id"]:
			assert(other[index][key] == variants[index][key])
		assert(other[index].name != variants[index].name and not other[index].has("zone_palette"))
	print("Independent offer streams: ", seeds.size())


func _test_catalog_update() -> void:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.offer_profile = profile.offer_profile.duplicate() as AdventureOfferProfile
	profile.offer_profile.theme_ids = ["ruined_dungeon"]
	profile.offer_profile.max_zones = 1
	var session := _session(profile)
	var request := session.expedition.offer_request()
	var result := AdventureGeometryAdapter.generate(session.adventure_offer_geometry_job())
	assert(result.ok)
	var first: DungeonMap = result.maps[0]
	var variant: Dictionary = request.variants[0]
	var altered := first.copy_for_population()
	var styles := altered.terrain_styles().filter(func(entry: Dictionary) -> bool: return not (entry.kind == "floor" and entry.x == 0 and entry.y == 0))
	var wrong_floor := TerrainStyleCatalog.default_id("floor") if variant.floor_style_id != TerrainStyleCatalog.default_id("floor") else "small_cobblestone"
	styles.append({"x": 0, "y": 0, "kind": "floor", "style": wrong_floor})
	assert(altered.get_terrain(0, 0) == "wall" and altered.restore_terrain_styles(styles, true))
	AdventureOfferPassport.seal(altered, variant.floor_style_id, variant.wall_style_id, variant.theme_id)
	assert(not AdventureOfferPassport.matches_materials(altered, variant))
	assert(ExpeditionState._decode_map(altered.to_dict()) == null)
	var broken_floor := TerrainStyleCatalog.definition(variant.floor_style_id).duplicate() as TerrainStyleDefinition
	broken_floor.tile_set = null
	var broken_wall := TerrainStyleCatalog.definition(variant.wall_style_id).duplicate() as TerrainStyleDefinition
	broken_wall.tile_set = null
	var material_cache: Dictionary = ResourceCatalog._resources_by_directory[TerrainStyleCatalog.DIRECTORY]
	var old_floor: TerrainStyleDefinition = material_cache[variant.floor_style_id]
	var old_wall: TerrainStyleDefinition = material_cache[variant.wall_style_id]
	var theme_cache: Dictionary = ResourceCatalog._resources_by_directory[AdventureThemeCatalog.DIRECTORY]
	var old_theme: AdventureThemeDefinition = theme_cache[variant.theme_id]
	var disabled := old_theme.duplicate() as AdventureThemeDefinition
	disabled.enabled = false
	var new_theme := old_theme.duplicate(true) as AdventureThemeDefinition
	new_theme.theme_id = "new_test_theme"
	new_theme.display_name = "Новая тема"
	var new_floor := old_floor.duplicate() as TerrainStyleDefinition
	new_floor.style_id = "new_test_floor"
	new_theme.material_sets[0].floor_style_id = new_floor.style_id
	new_theme.material_sets = [new_theme.material_sets[0]]
	var ids: Array[String] = ResourceCatalog._ids_by_directory[AdventureThemeCatalog.DIRECTORY]
	ids.append(new_theme.theme_id)
	ids.sort()
	theme_cache[new_theme.theme_id] = new_theme
	material_cache[new_floor.style_id] = new_floor
	profile.offer_profile.theme_ids = [new_theme.theme_id]
	var new_variants := AdventureOfferParameters.choose(request, profile.offer_profile)
	assert(new_variants.size() == request.count)
	for entry in new_variants:
		assert(entry.theme_id == new_theme.theme_id and entry.floor_style_id == new_floor.style_id)
	var new_request := request.duplicate(true)
	new_request.variants = new_variants
	var new_result := AdventureGeometryAdapter.generate(AdventureGeometryAdapter.prepare(new_request, session.expedition.expedition_id, 1, session.expedition.revision))
	assert(new_result.ok)
	for index in range(new_result.maps.size()):
		var dungeon: DungeonMap = new_result.maps[index]
		assert(dungeon.terrain == result.maps[index].terrain and dungeon.entities == result.maps[index].entities)
		assert(dungeon.terrain_style_at("floor", Vector2i.ZERO) == new_floor.style_id)
	var lexicon_cache: Dictionary = ResourceCatalog._resources_by_directory[AdventureNameGenerator.DIRECTORY]
	var old_lexicon: AdventureNameLexicon = lexicon_cache[AdventureNameGenerator.DEFAULT_LOCALE]
	var changed := old_lexicon.duplicate(true) as AdventureNameLexicon
	changed.places = [{"id": "new_place", "text": "новое место", "agreement": "n"}]
	changed.templates = [{"pattern": "{place} {motif}"}]
	assert(changed.is_valid())
	lexicon_cache[AdventureNameGenerator.DEFAULT_LOCALE] = changed
	theme_cache[variant.theme_id] = disabled
	material_cache[variant.floor_style_id] = broken_floor
	material_cache[variant.wall_style_id] = broken_wall
	assert(session.adventure_publish_offer_geometry(result))
	var fixed := _canonical(session.expedition.offers())
	session = _roundtrip(session)
	assert(session != null and _canonical(session.expedition.offers()) == fixed)
	assert(_canonical(session.expedition.offer_request()) == _canonical(request))
	var restored := session.expedition.offered_map(first.map_id)
	assert(restored.display_name == first.display_name)
	assert(restored.terrain_styles() == first.terrain_styles())
	assert(WallTiles.atlas_for_cell(restored, Vector2i.ZERO) == WallTiles.atlas())
	assert(session.adventure_confirm_selection(session.expedition.revision, first.map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.map_data.display_name == first.display_name and session.map_data.terrain_styles() == first.terrain_styles())
	session = _roundtrip(session)
	assert(session != null and session.map_data.terrain_styles() == first.terrain_styles())
	material_cache[variant.floor_style_id] = old_floor
	material_cache[variant.wall_style_id] = old_wall
	theme_cache[variant.theme_id] = old_theme
	lexicon_cache[AdventureNameGenerator.DEFAULT_LOCALE] = old_lexicon
	ids.erase(new_theme.theme_id)
	theme_cache.erase(new_theme.theme_id)
	material_cache.erase(new_floor.style_id)
	assert(WallTiles.atlas_for_cell(session.map_data, Vector2i.ZERO) == old_wall.atlas())
	print("Catalog additions, dictionary replacement, removed assets, publication and exploration reload OK")


func _test_legacy_and_author_map() -> void:
	var session := _session()
	var snapshot := session.progress_snapshot()
	for variant in snapshot.expedition.offer_request.variants:
		variant.erase("theme_id")
		variant.erase("zone_palette")
		variant.erase("name")
		variant.floor_style_id = "small_cobblestone"
		variant.wall_style_id = "ruined_walls"
	session = GameSession.from_progress_snapshot(snapshot, {})
	assert(session != null)
	var result := AdventureGeometryAdapter.generate(session.adventure_offer_geometry_job())
	assert(result.ok and session.adventure_publish_offer_geometry(result))
	var fixed := _canonical(session.expedition.offers())
	var original := TerrainStyleCatalog.definition("ruined_walls")
	var missing := original.duplicate() as TerrainStyleDefinition
	missing.tile_set = null
	var cache: Dictionary = ResourceCatalog._resources_by_directory[TerrainStyleCatalog.DIRECTORY]
	cache[original.style_id] = missing
	session = _roundtrip(session)
	assert(session != null and _canonical(session.expedition.offers()) == fixed)
	var selected_id: String = session.expedition.offer_passports()[0].id
	assert(session.adventure_confirm_selection(session.expedition.revision, selected_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.map_data.terrain_style_at("wall", Vector2i.ZERO) == original.style_id)
	session = _roundtrip(session)
	assert(session != null and session.map_data.terrain_style_at("wall", Vector2i.ZERO) == original.style_id)
	cache[original.style_id] = original
	var author := DungeonMap.create_blank(12, 12)
	author.map_id = "author_decoration"
	author.display_name = "Авторский лабиринт"
	assert(author.place_entity("player_spawn", 2, 2))
	assert(author.place_entity("stairs_down", 9, 9))
	assert(author.set_terrain(3, 3, "floor", "small_cobblestone"))
	assert(author.set_terrain(0, 0, "wall", "ruined_walls"))
	var before := _canonical(author.to_dict())
	var campaign := GameSession.start_for(author)
	assert(campaign != null and campaign.playthrough_category() == PlaythroughCategory.CAMPAIGN)
	assert(_canonical(author.to_dict()) == before and _canonical(campaign.map_data.to_dict()) == before)
	assert(not campaign.map_data.metadata.has(AdventureOfferPassport.METADATA_KEY))
	print("Legacy sealed maps and author campaign decoration OK")


func _run() -> void:
	_test_streams()
	_test_catalog_update()
	_test_legacy_and_author_map()
	quit()
