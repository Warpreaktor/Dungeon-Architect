extends SceneTree

const PREPARE := preload("res://tests/adventure_test_preparation.gd")
const RAIDS := 24
const HISTORY_SIZE := 1000


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _profile() -> AdventureProfile:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.size_profile = AdventureSizeProfile.new()
	profile.size_profile.minimum_size = Vector2i(8, 8)
	profile.size_profile.maximum_size = Vector2i(64, 64)
	profile.progression_profile = profile.progression_profile.duplicate() as AdventureProgressionProfile
	var tiers: Array[AdventureProgressionTier] = []
	for source in profile.progression_profile.tiers:
		var tier := source.duplicate() as AdventureProgressionTier
		tier.population_density_multiplier = 0.0
		tier.treasure_budget_multiplier = 0.0
		tier.trap_budget_multiplier = 0.0
		tiers.append(tier)
	profile.progression_profile.tiers = tiers
	profile.difficulty_settings = profile.difficulty_settings.duplicate() as AdventureDifficultySettings
	var difficulties: Array[AdventureDifficultyProfile] = []
	for source in profile.difficulty_settings.profiles:
		var difficulty := source.duplicate(true) as AdventureDifficultyProfile
		difficulty.treasure_overrides["max_sources"] = 0
		difficulty.trap_overrides["enabled"] = false
		difficulties.append(difficulty)
	profile.difficulty_settings.profiles = difficulties
	assert(profile.validation_error().is_empty())
	return profile


func _start_raid(session: GameSession, size: Vector2i) -> void:
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(session.adventure_profile.offer_count):
		var dungeon := DungeonMap.create_blank(size.x, size.y)
		dungeon.map_id = "compaction_%d_%d" % [session.expedition.next_raid_number, index]
		dungeon.display_name = "Катакомбы %d" % session.expedition.next_raid_number
		for row in dungeon.terrain:
			row.fill("wall")
		dungeon.terrain[2][2] = "floor"
		dungeon.terrain[2][3] = "floor"
		dungeon.terrain[3][2] = "floor"
		assert(dungeon.place_entity("player_spawn", 2, 2))
		assert(dungeon.place_entity("stairs_down", 3, 2))
		maps.append(dungeon)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	assert(PREPARE.prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	if not session.expedition.active_progression().get("boss_id", "").is_empty():
		assert(not session.move_by(1, 0) and session.has_pending_encounter())
		assert(session.win_pending_encounter())
	else:
		assert(session.move_by(1, 0))
	assert(session.can_confirm_adventure_exit())


func _assert_compact(session: GameSession, id: String) -> void:
	assert(session.expedition.is_compact_credit() and session.is_completed)
	assert(session.map_data == null and session.known_map(id) == null and session.current_exit().is_empty())
	assert(session.expedition.selected_map() == null and session.expedition.selected_map_id == id)
	assert(session.expedition.offers().is_empty() and session.expedition.offer_request().is_empty())
	assert(session.expedition.generation_request().is_empty() and session.expedition.active_progression().is_empty())
	assert(not session.expedition.shop_snapshot().initialized)
	assert(session.visited_floor_snapshots().is_empty() and session.revealed.is_empty() and session.visible.is_empty())
	assert(session._population_instances_by_floor.is_empty() and session._monster_movement_by_floor.is_empty())
	assert(session._monster_profiles_by_floor.is_empty() and session._monster_entities_by_floor.is_empty() and session._monster_cells_by_floor.is_empty())
	assert(session._reward_instances_by_floor.is_empty() and session._trap_layouts_by_floor.is_empty() and session._generation_reports_by_floor.is_empty())
	assert(session.ground_loot_containers.is_empty() and session.fallen_heroes.is_empty() and session.fallen_hero_locations.is_empty())
	assert(not session.can_open_game_screen() and not session.move_by(-1, 0))
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty() and snapshot.current_map_id.is_empty() and snapshot.floors.is_empty() and not snapshot.has("action_state"))
	assert(snapshot.expedition.selected_map == {"id": id})


func _legacy_credit(session: GameSession) -> Dictionary:
	var legacy := session.progress_snapshot()
	var state: Dictionary = legacy.expedition
	state.stage = ExpeditionState.CREDIT
	state.revision += 1
	state.history.append({"raid_number": state.next_raid_number, "map_id": session.map_data.map_id,
		"difficulty_id": state.difficulty_id, "statistics": session.adventure_raid_summary()})
	state.completed_count += 1
	state.next_raid_number += 1
	state.erase("raid_statistics")
	return legacy


func _test_migration(legacy: Dictionary, summary: Dictionary, id: String) -> void:
	var restored := GameSession.from_progress_snapshot(legacy, {})
	assert(restored != null)
	_assert_compact(restored, id)
	assert(_canonical(restored.adventure_raid_summary()) == _canonical(summary))
	var bad := legacy.duplicate(true)
	bad.floors[id].position = [0, 0]
	assert(GameSession.from_progress_snapshot(bad, {}) == null)
	var old := legacy.duplicate(true)
	old.expedition.history.back().statistics = {"steps": 1}
	var migrated := GameSession.from_progress_snapshot(old, {})
	assert(migrated != null)
	_assert_compact(migrated, id)
	var metadata := migrated.adventure_raid_summary()
	assert(metadata.map_name == summary.map_name and metadata.width == summary.width and metadata.height == summary.height)
	assert(not metadata.has("heroes") and not metadata.has("gold_found"))
	var view := (load("res://scenes/ui/adventure/adventure_raid_results.tscn") as PackedScene).instantiate() as AdventureRaidResults
	root.add_child(view)
	view.present(1, metadata, null)
	assert(view._map_name.text == summary.map_name and view._metrics.get_child_count() == 1 and view._partial.visible)
	view.free()


func _test_large_history(snapshot: Dictionary) -> void:
	var large := snapshot.duplicate(true)
	var records: Array = large.expedition.history
	var sample: Dictionary = records.back().duplicate(true)
	for number in range(records.size() + 1, HISTORY_SIZE + 1):
		var record := sample.duplicate(true)
		record.raid_number = number
		record.map_id = "historical_%d" % number
		records.append(record)
	large.expedition.completed_count = HISTORY_SIZE
	large.expedition.next_raid_number = HISTORY_SIZE + 1
	large.expedition.selected_map.id = records.back().map_id
	var seed := ExpeditionState.create(int(large.expedition.seed))._raid_seed("shop", HISTORY_SIZE)
	large.expedition.shop = ExpeditionShopState.empty(seed)
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(large, "", true, true)), {})
	assert(restored != null and restored.expedition.completed_count == HISTORY_SIZE)
	_assert_compact(restored, records.back().map_id)
	var encoded := _canonical(restored.progress_snapshot())
	assert(encoded.to_utf8_buffer().size() < HISTORY_SIZE * 4096)
	assert(restored.adventure_next_raid(restored.expedition.revision))
	assert(restored.expedition.completed_count == HISTORY_SIZE and restored.expedition.history.size() == HISTORY_SIZE)
	assert(restored.map_data == null and restored.expedition.selected_map_id.is_empty())
	print("Compact history ", HISTORY_SIZE, " records: ", encoded.to_utf8_buffer().size(), " bytes")


func _run() -> void:
	var profile := _profile()
	var session := GameSession.create_adventure(profile, 78661, "quiet_descent")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(session._receive_item("shield", 1, [5]) == 1)
	session.hero.health -= 2
	session.hero.energy -= 1
	var store := ProgressSaveStore.new("user://compaction/saves", "user://compaction/campaigns")
	var total_before := 0
	var total_after := 0
	for number in range(1, RAIDS + 1):
		var size := Vector2i(64, 64) if number == RAIDS else Vector2i(8, 8)
		_start_raid(session, size)
		var id := session.map_data.map_id
		var summary := session.adventure_raid_summary()
		var world: WeakRef = weakref(session.map_data)
		var before := session.progress_snapshot()
		var before_party := _canonical(before.party)
		var before_size := _canonical(before).to_utf8_buffer().size()
		var legacy := _legacy_credit(session) if number == 1 else {}
		if number == 1:
			assert(store.save_game(session, {}, 1), store.last_error)
		assert(session.adventure_credit_exit(session.expedition.revision))
		_assert_compact(session, id)
		assert(world.get_ref() == null, "Retained runtime map: %s" % id)
		assert(_canonical(session.adventure_raid_summary()) == _canonical(summary))
		assert(_canonical(session.party_state_snapshot()) == before_party)
		assert(not session.adventure_credit_exit(session.expedition.revision))
		var after := session.progress_snapshot()
		var after_size := _canonical(after).to_utf8_buffer().size()
		assert(after_size < before_size)
		total_before += before_size
		total_after += after_size
		if number == 1:
			_test_migration(legacy, summary, id)
			assert(store.save_game(session, {}, 1), store.last_error)
			var slots := store.list_slots({}, PlaythroughCategory.ADVENTURE)
			assert(slots[0].map_name == summary.map_name and slots[0].raid == 1)
			var corrupted := after.duplicate(true)
			corrupted.floors = before.floors
			assert(GameSession.from_progress_snapshot(corrupted, {}) == null)
			corrupted = after.duplicate(true)
			corrupted.expedition.selected_map.id = "foreign"
			assert(GameSession.from_progress_snapshot(corrupted, {}) == null)
			corrupted = after.duplicate(true)
			corrupted.is_completed = false
			assert(GameSession.from_progress_snapshot(corrupted, {}) == null)
		if number == RAIDS:
			_test_large_history(after)
			print("64x64 snapshot: ", before_size, " -> ", after_size, " bytes (includes ", number, " raid records)")
		var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(after, "", true, true)), {})
		assert(restored != null and _canonical(restored.progress_snapshot()) == _canonical(after))
		_assert_compact(restored, id)
		assert(restored.adventure_next_raid(restored.expedition.revision))
		assert(restored.expedition.completed_count == number and restored.expedition.history.size() == number)
		assert(restored.map_data == null and restored.expedition.selected_map_id.is_empty())
		restored.adventure_profile = profile
		session = restored
	print("Adventure history compaction: ", RAIDS, " raids, released map references, old credit migration, slot metadata and long history OK; total snapshots ", total_before, " -> ", total_after, " bytes")
	quit()
