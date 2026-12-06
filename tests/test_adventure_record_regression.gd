extends SceneTree

const CATEGORY := PlaythroughCategory.ADVENTURE
const PREPARE := preload("res://tests/adventure_test_preparation.gd")
const NAME := "Орден дырявого щита"


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _reload(store: ProgressSaveStore, session: GameSession) -> GameSession:
	assert(store.save_game(session, {}, 1), store.last_error)
	var snapshot := session.progress_snapshot()
	var restored := ProgressSaveStore.new(store.directory).load_game({}, CATEGORY, 1)
	assert(restored != null)
	assert(_canonical(snapshot) == _canonical(restored.progress_snapshot()))
	return restored


func _start_raid(session: GameSession, size: int, with_enemy: bool) -> void:
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(session.adventure_profile.offer_count):
		var dungeon := DungeonMap.create_blank(size, size)
		dungeon.map_id = "records_%d_%d" % [session.expedition.next_raid_number, index]
		dungeon.display_name = "Лабиринт %d" % session.expedition.next_raid_number
		for row in dungeon.terrain:
			row.fill("wall")
		for x in range(2, 5):
			dungeon.terrain[2][x] = "floor"
		assert(dungeon.place_entity("player_spawn", 2, 2))
		assert(dungeon.place_entity("stairs_down", 4, 2))
		if with_enemy:
			assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}, "record_enemy"))
		maps.append(dungeon)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	assert(PREPARE.prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	session.defer_cell_arrival = false


func _win_encounter(session: GameSession) -> int:
	assert(session.has_pending_encounter() and session.active_combat != null)
	var combat := session.active_combat
	var battle := combat.battle_state
	var actor := battle.get_participant(battle.hero_ids()[0])
	var kills := 0
	for id in battle.enemy_ids():
		var enemy := battle.get_participant(id)
		var event := AbilityExecutor.apply_damage(actor, enemy, enemy.health + 10000, "", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
		assert(enemy.health == 0)
		battle.events.append(event)
		kills += 1
	battle.update_outcome()
	assert(battle.is_victory)
	session.record_adventure_combat(combat)
	var before := session.adventure_statistics()
	session.record_adventure_combat(combat)
	assert(_canonical(before) == _canonical(session.adventure_statistics()))
	assert(session.win_pending_encounter(battle))
	return kills


func _assert_locked(session: GameSession, difficulty: String, other: String) -> void:
	assert(session.expedition.difficulty_id == difficulty)
	assert(not session.adventure_confirm_difficulty(session.expedition.revision, other, "Другое имя"))
	assert(session.expedition.expedition_name == NAME)


func _run_expedition(store: ProgressSaveStore, difficulty: String, other: String, seed_value: int) -> String:
	var session := GameSession.create_adventure(null, seed_value)
	assert(session.adventure_confirm_difficulty(session.expedition.revision, difficulty, NAME))
	var id := session.expedition.expedition_id
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	session = _reload(store, session)
	_assert_locked(session, difficulty, other)
	_start_raid(session, 8, false)
	assert(session.move_by(1, 0))
	assert(session.move_by(1, 0) and session.can_confirm_adventure_exit())
	session = _reload(store, session)
	_assert_locked(session, difficulty, other)
	var revision := session.expedition.revision
	assert(session.adventure_credit_exit(revision))
	assert(not session.adventure_credit_exit(revision))
	assert(not session.adventure_credit_exit(session.expedition.revision))
	var credited := session.adventure_statistics()
	assert(credited.completed_count == 1 and credited.completed_area == 64)
	assert(credited.achievement_ids.has("first_raid"))
	session = _reload(store, session)
	assert(_canonical(credited) == _canonical(session.adventure_statistics()))
	assert(not session.adventure_credit_exit(session.expedition.revision))
	assert(session.adventure_next_raid(session.expedition.revision))
	_assert_locked(session, difficulty, other)
	_start_raid(session, 9, true)
	_assert_locked(session, difficulty, other)
	session.execute(GameAction.move(Vector2i.RIGHT))
	var kills := _win_encounter(session)
	assert(kills > 0)
	var reward := (AdventureExpeditionStatistics.AWARDS as AdventureAchievementCatalog).definition("gold_found").threshold
	assert(session._receive_item("gold", reward) == reward)
	var unfinished := session.adventure_statistics()
	assert(unfinished.completed_count == 1 and unfinished.completed_area == 64)
	assert(unfinished.largest_map.area == 64 and unfinished.monsters_defeated == credited.monsters_defeated + kills)
	assert(unfinished.gold_found >= credited.gold_found + reward and unfinished.achievement_ids.has("gold_found"))
	session = _reload(store, session)
	assert(_canonical(unfinished) == _canonical(session.adventure_statistics()))
	assert(not store.has_adventure_result(id))
	for member in session.party:
		member.health = 0
	assert(not session.record_casualties().is_empty())
	assert(session.expedition.stage == ExpeditionState.RESULT)
	var final_stats := session.adventure_statistics()
	assert(final_stats.completed_count == 1 and final_stats.completed_area == 64 and final_stats.monsters_defeated == unfinished.monsters_defeated)
	assert(final_stats.heroes_lost == 1 and not final_stats.achievement_ids.has("first_defeat"))
	session.enable_autosave(store, {})
	assert(session.checkpoint(), store.last_error)
	var record_path := store.adventure_result_path(id)
	var record_bytes := FileAccess.get_file_as_string(record_path)
	var reopened := ProgressSaveStore.new(store.directory)
	assert(reopened.load_game({}, CATEGORY, 1) == null and not reopened.slot_occupied(CATEGORY, 1))
	var details := reopened.load_adventure_result(id)
	assert(details.expedition_name == NAME and details.difficulty_id == difficulty and details.history.size() == 1)
	assert(details.history[0].map_id == "records_1_0" and details.last_raid_statistics.map_name == "Лабиринт 2")
	assert(_canonical(details.statistics) == _canonical(final_stats))
	assert(reopened.finalize_adventure(session))
	assert(FileAccess.get_file_as_string(record_path) == record_bytes)
	return id


func _run() -> void:
	var folder := "user://record_regression_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder)
	var profiles := AdventureProfile.default_profile().difficulty_settings.profiles
	var ids: Array[String] = []
	for index in range(profiles.size()):
		var difficulty := profiles[index].difficulty_id
		ids.append(_run_expedition(store, difficulty, profiles[(index + 1) % profiles.size()].difficulty_id, 800 + index))
		var rows := store.list_adventure_results()
		assert(rows.size() == ids.size())
		var ranked := AdventureRecordRanking.category(rows, difficulty)
		assert(ranked.size() == 1 and ranked[0].place == 1 and ranked[0].expedition_id == ids.back())
		print("Expedition lifecycle: ", difficulty, " OK")
	var active := GameSession.create_adventure(null, 999, profiles[0].difficulty_id, NAME)
	assert(store.save_game(active, {}, 1))
	assert(store.list_adventure_results().size() == profiles.size())
	assert(store.delete_slot(CATEGORY, 1, store.slot_token(CATEGORY, 1)))
	assert(store.list_adventure_results().size() == ids.size())
	print("Expedition record regression: credit, reload, final raid, achievements and four rankings OK")
	quit()
