extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _session(seed_value: int) -> GameSession:
	var session := GameSession.create_adventure(null, seed_value, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	return session


func _roundtrip(store: ProgressSaveStore, session: GameSession) -> GameSession:
	var before := _canonical(session.progress_snapshot())
	assert(before != "{}")
	assert(store.save_game(session, {}, 1), store.last_error)
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null, store.last_error)
	assert(_canonical(restored.progress_snapshot()) == before)
	return restored


func _run() -> void:
	var session := _session(9007199254740993)
	var request := session.expedition.offer_request()
	var variants: Array = request.variants
	var names := {}
	for variant in variants:
		assert(not variant.name.is_empty() and not names.has(variant.name))
		names[variant.name] = true
	assert(_session(9007199254740993).expedition.offer_request() == request)
	var other := _session(73)
	assert(other.expedition.offer_request().variants.map(func(variant: Dictionary) -> String: return variant.name) != variants.map(func(variant: Dictionary) -> String: return variant.name))
	var restricted := session.adventure_profile.offer_profile.duplicate() as AdventureOfferProfile
	restricted.architecture_ids = [restricted.architecture_ids[0]]
	restricted.theme_ids = [AdventureThemeCatalog.DEFAULT_ID]
	var restricted_variants := AdventureOfferParameters.choose(request, restricted)
	assert(restricted_variants.size() == variants.size())
	for index in range(variants.size()):
		assert(not restricted_variants[index].name.is_empty())
		assert(restricted_variants[index].generation.seed == variants[index].generation.seed)
	var folder := "user://offer_passport_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	session = _roundtrip(store, session)
	var job := session.adventure_offer_geometry_job()
	var result := AdventureGeometryAdapter.generate(job)
	assert(result.ok)
	var pending_snapshot := session.progress_snapshot()
	var before := _canonical(pending_snapshot)
	var first: DungeonMap = result.maps[0]
	var old_tile: String = first.terrain[0][0]
	first.terrain[0][0] = "floor" if old_tile == "wall" else "wall"
	assert(not session.adventure_publish_offer_geometry(result))
	first.terrain[0][0] = old_tile
	var old_name := first.display_name
	first.display_name = "Подмена названия"
	AdventureOfferPassport.seal(first, variants[0].floor_style_id, variants[0].wall_style_id, variants[0].theme_id)
	assert(not session.adventure_publish_offer_geometry(result))
	first.display_name = old_name
	AdventureOfferPassport.seal(first, variants[0].floor_style_id, variants[0].wall_style_id, variants[0].theme_id)
	result.maps[0] = result.maps[1]
	result.maps[1] = first
	assert(not session.adventure_publish_offer_geometry(result))
	assert(not session.adventure_publish_offers(session.expedition.revision, result.maps))
	result.maps[1] = result.maps[0]
	result.maps[0] = first
	assert(_canonical(session.progress_snapshot()) == before)
	assert(session.adventure_publish_offer_geometry(result))
	var snapshots := session.expedition.offers()
	var passports := session.expedition.offer_passports()
	assert(passports.size() == request.count)
	for index in range(passports.size()):
		var passport := passports[index]
		var variant: Dictionary = variants[index]
		assert(passport.id == AdventureOfferPassport.offer_id(session.expedition.expedition_id, 1, index))
		assert(passport.seed == variant.generation.seed and passport.name == variant.name)
		assert(passport.width == variant.generation.width and passport.height == variant.generation.height)
		assert(passport.architecture_id == variant.generation.profile_id and passport.theme_id == variant.theme_id)
		assert(passport.floor_style_id == variant.floor_style_id and passport.wall_style_id == variant.wall_style_id)
		assert(passport.signature.length() == 64)
	var selected_id: String = passports[1].id
	var selected := session.expedition.offered_map(selected_id)
	var fixed_map := _canonical(snapshots[1])
	assert(_canonical(selected.to_dict()) == fixed_map)
	selected.display_name = "Чужое имя"
	selected.terrain[0][0] = "floor"
	passports[1].name = "Чужое имя"
	first.display_name = "Чужое имя"
	assert(_canonical(session.expedition.offered_map(selected_id).to_dict()) == fixed_map)
	var pristine := _canonical(session.expedition.offers())
	var original := session.progress_snapshot()
	var generator := DungeonGenerationCatalog.definition(variants[1].generation.profile_id)
	var original_version := generator.algorithm_version
	generator.algorithm_version += 1
	assert(GameSession.from_progress_snapshot(pending_snapshot, {}) == null)
	var frozen := GameSession.from_progress_snapshot(original, {})
	assert(frozen != null and _canonical(frozen.expedition.offers()) == pristine)
	assert(frozen.adventure_offer_geometry_job().is_empty())
	assert(frozen.adventure_confirm_selection(frozen.expedition.revision, selected_id))
	assert(_canonical(frozen.expedition.generation_request().map) == fixed_map)
	assert(not ExpeditionPreparation.compute(frozen.expedition.generation_request()).is_empty())
	generator.algorithm_version = original_version
	for key in ["name", "terrain", "id"]:
		var invalid := original.duplicate(true)
		match key:
			"name": invalid.expedition.offers[1].name = "Другой лабиринт"
			"terrain": invalid.expedition.offers[1].terrain[0][0] = "floor"
			"id": invalid.expedition.offers[1].id = "foreign"
		assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	var invalid := original.duplicate(true)
	invalid.expedition.offers[1].metadata.erase(AdventureOfferPassport.METADATA_KEY)
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = original.duplicate(true)
	invalid.expedition.offer_request.variants[1].name = "Другой лабиринт"
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	var legacy := original.duplicate(true)
	for index in range(variants.size()):
		legacy.expedition.offer_request.variants[index].erase("name")
		legacy.expedition.offer_request.variants[index].erase("theme_id")
		legacy.expedition.offers[index].metadata.erase(AdventureOfferPassport.METADATA_KEY)
		legacy.expedition.offers[index].name = "Лабиринт %d" % (index + 1)
	var migrated := GameSession.from_progress_snapshot(legacy, {})
	assert(migrated != null and migrated.expedition.offer_passports().size() == request.count)
	assert(migrated.expedition.offer_passports()[1].name == "Лабиринт 2")
	assert(migrated.expedition.offer_passports()[1].seed == variants[1].generation.seed)
	assert(migrated.adventure_offer_geometry_job().is_empty())
	assert(_canonical(migrated.expedition.offers()) == _canonical(legacy.expedition.offers))
	session = _roundtrip(store, session)
	assert(session.adventure_confirm_selection(session.expedition.revision, selected_id))
	assert(_canonical(session.expedition.generation_request().map) == fixed_map)
	session = _roundtrip(store, session)
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(session.adventure_offer_geometry_job().is_empty())
	assert(_canonical(session.expedition.offers()) == pristine)
	assert(not session.adventure_confirm_selection(session.expedition.revision, selected_id))
	var content := ExpeditionPreparation.compute(session.expedition.generation_request())
	assert(not content.is_empty())
	assert(session.adventure_publish_generation(session.expedition.revision, content))
	session = _roundtrip(store, session)
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(_canonical(session.expedition.selected_map().to_dict()) == fixed_map)
	assert(session.map_data.terrain == snapshots[1].terrain)
	session = _roundtrip(store, session)
	assert(_canonical(session.expedition.offers()) == _canonical([snapshots[1]]))
	assert(_canonical(session.expedition.selected_map().to_dict()) == fixed_map)
	var exit_cell := session.map_data.find_entity_position("stairs_down")
	var route := DungeonReachability.shortest_spatial_route(session.map_data, session.player_pos, exit_cell)
	assert(route.size() >= 2)
	session.player_pos = route[route.size() - 2]
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(exit_cell - session.player_pos)).accepted and session.is_completed)
	assert(session.adventure_credit_exit(session.expedition.revision))
	session = _roundtrip(store, session)
	assert(session.expedition.stage == ExpeditionState.CREDIT and session.expedition.offers().is_empty())
	assert(session.map_data == null and session.expedition.selected_map() == null)
	assert(session.expedition.selected_map_id == selected_id and session.adventure_raid_summary().map_name == snapshots[1].name)
	assert(session.adventure_next_raid(session.expedition.revision))
	assert(session.expedition.offer_passports().is_empty() and session.expedition.offer_request().is_empty())
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var next := AdventureGeometryAdapter.generate(session.adventure_offer_geometry_job())
	assert(next.ok and session.adventure_publish_offer_geometry(next))
	assert(session.expedition.offer_passports()[1].id != selected_id)
	print("Offer passports: deterministic names, signature, request binding, frozen generator version, legacy snapshots, selection, exploration and credit OK")
	quit()
