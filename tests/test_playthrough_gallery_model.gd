extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_partial_entries()
	_test_store_entries()
	print("Save gallery: normalized metadata, category isolation, legacy timestamps, backup and refreshed progress OK")
	quit()


func _test_partial_entries() -> void:
	var category := PlaythroughCategory.ADVENTURE
	var timestamp := int(Time.get_unix_time_from_datetime_string("2026-03-29T01:15:00")) * 1000
	var raw: Array[Dictionary] = [
		{"slot_id": 4, "token": "four", "available": true, "order": timestamp, "raid": 2, "hero_ids": ["varg", null, 2, "", "unknown"], "expedition_name": "  Отряд  ", "map_name": "Лабиринт", "stage": ExpeditionState.CREDIT},
		{"slot_id": 1, "token": "one", "available": true, "order": timestamp, "expedition_name": null, "map_name": 42, "stage": "unknown", "hero_ids": "varg", "raid": "bad"},
		{"slot_id": 2, "token": "two", "available": false, "order": NAN, "hero_ids": ["varg"]},
		{"slot_id": 3, "token": ""},
		{"slot_id": 5, "token": null},
		{"slot_id": 6, "token": "foreign", "category": PlaythroughCategory.CAMPAIGN},
		{"slot_id": null, "token": "bad"},
		{"slot_id": 7, "token": "seven", "available": "true", "order": INF},
	]
	var cards := PlaythroughGalleryModel.cards_for(category, raw)
	assert(cards.size() == 4 and cards[0].slot_id == 1 and cards[1].slot_id == 4)
	assert(cards[0].heading == "Сохранение" and cards[0].location.is_empty() and cards[0].stage_text.is_empty())
	assert(cards[0].hero_ids.is_empty() and cards[0].raid == 0)
	assert(cards[1].heading == "Отряд" and cards[1].location == "Лабиринт" and cards[1].raid == 2)
	assert(cards[1].hero_ids == ["varg", "unknown"] and cards[1].stage_text == "Зачёт прохождения")
	assert(cards[1].saved_at == "29.03.2026 · 01:15 UTC")
	assert(cards[2].heading == "Недоступное сохранение" and cards[2].stage_text == "Продолжение недоступно")
	assert(cards[2].hero_ids.is_empty() and cards[2].saved_at.is_empty() and cards[3].saved_at.is_empty() and not cards[3].available)
	cards[1].hero_ids.clear()
	assert(raw[0].hero_ids.size() == 5 and not raw[0].has("heading"))
	assert(PlaythroughGalleryModel.cards_for(PlaythroughCategory.EDITOR_TEST, raw).is_empty())


func _test_store_entries() -> void:
	var campaign := PlaythroughCategory.CAMPAIGN
	var adventure := PlaythroughCategory.ADVENTURE
	var store := ProgressSaveStore.new("user://gallery_model/saves", "user://gallery_model/campaigns")
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "gallery_legacy"
	map.display_name = "Старый лабиринт"
	assert(map.place_entity("player_spawn", 2, 2))
	var maps := {map.map_id: map}
	var session := GameSession.start_for(map)
	var snapshot := session.progress_snapshot()
	snapshot.erase("playthrough_category")
	assert(DirAccess.make_dir_recursive_absolute(store.directory) == OK)
	var legacy_path := store.slot_path(campaign, 1)
	var file := FileAccess.open(legacy_path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(snapshot))
	file = null
	var original := FileAccess.get_file_as_string(legacy_path)
	var legacy := PlaythroughGalleryModel.cards_for(campaign, store.list_slots(maps, campaign))
	assert(legacy.size() == 1 and legacy[0].available and legacy[0].heading == map.display_name)
	assert(legacy[0].order == FileAccess.get_modified_time(legacy_path) * 1000 and not legacy[0].saved_at.is_empty())
	assert(legacy[0].hero_ids == [session.hero.definition.hero_id])
	assert(FileAccess.get_file_as_string(legacy_path) == original)
	assert(store.load_game(maps, campaign, 1) != null)
	var first := GameSession.create_adventure(null, 123, "quiet_descent", "Первый отряд")
	var second := GameSession.create_adventure(null, 456, "quiet_descent", "Второй отряд")
	assert(store.save_game(first, {}, 1), store.last_error)
	assert(store.save_game(second, {}, 2), store.last_error)
	var cards := PlaythroughGalleryModel.cards_for(adventure, store.list_slots({}, adventure))
	assert(cards.size() == 2 and cards[0].slot_id == 2 and cards[1].slot_id == 1)
	assert(cards[1].heading == first.expedition.expedition_name and cards[1].stage == ExpeditionState.HIRE and cards[1].hero_ids.is_empty())
	var initial := cards[1].duplicate(true)
	assert(first.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(first.adventure_finish_hiring(first.expedition.revision))
	assert(store.save_game(first, {}), store.last_error)
	cards = PlaythroughGalleryModel.cards_for(adventure, store.list_slots({}, adventure))
	assert(cards[0].slot_id == 1 and cards[0].order > initial.order and cards[0].token != initial.token)
	assert(cards[0].stage == ExpeditionState.OFFERS and cards[0].stage_text == "Формирование предложений")
	assert(cards[0].hero_ids == [HeroCatalog.DEFAULT_HERO_ID])
	assert(cards[0].location.is_empty() and cards[0].raid == 1)
	var primary := store.slot_path(adventure, 1)
	var backup := store.slot_path(adventure, 1, ProgressSaveStore.BACKUP_FILE)
	var backup_bytes := FileAccess.get_file_as_string(backup)
	file = FileAccess.open(primary, FileAccess.WRITE)
	assert(file != null)
	file.store_string("broken")
	file = null
	cards = PlaythroughGalleryModel.cards_for(adventure, store.list_slots({}, adventure))
	assert(cards[1].slot_id == 1 and cards[1].available and cards[1].order == initial.order)
	assert(cards[1].stage == ExpeditionState.HIRE and cards[1].hero_ids.is_empty())
	assert(FileAccess.get_file_as_string(backup) == backup_bytes and FileAccess.get_file_as_string(primary) == "broken")
	assert(store.load_game({}, adventure, 1).expedition.stage == ExpeditionState.HIRE)
	assert(PlaythroughGalleryModel.cards_for(campaign, store.list_slots({}, adventure)).is_empty())
	assert(FileAccess.get_file_as_string(legacy_path) == original)
	assert(store.delete_slot(adventure, 1, cards[1].token))
	assert(PlaythroughGalleryModel.cards_for(adventure, store.list_slots({}, adventure)).size() == 1)
	assert(store.slot_occupied(campaign, 1))
	_test_stage_progression(store, second)


func _test_stage_progression(store: ProgressSaveStore, session: GameSession) -> void:
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	_check_stage(store, session, ExpeditionState.OFFERS, "", 1)
	var offers: Array[DungeonMap] = []
	for index in range(session.adventure_profile.offer_count):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var dungeon := DungeonMap.create_blank(size.x, size.y)
		dungeon.map_id = "gallery_raid_%d" % index
		dungeon.display_name = "Катакомбы %d" % index
		assert(dungeon.place_entity("player_spawn", 2, 2))
		assert(dungeon.place_entity("stairs_down", 3, 2))
		offers.append(dungeon)
	assert(session.adventure_publish_offers(session.expedition.revision, offers))
	_check_stage(store, session, ExpeditionState.SELECTION, "", 1)
	assert(session.adventure_confirm_selection(session.expedition.revision, offers[0].map_id))
	_check_stage(store, session, ExpeditionState.PREPARATION, offers[0].display_name, 1)
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	_check_stage(store, session, ExpeditionState.EXPLORATION, offers[0].display_name, 1)
	assert(session.move_by(1, 0) and session.can_confirm_adventure_exit())
	assert(session.adventure_credit_exit(session.expedition.revision))
	assert(session.map_data == null and session.expedition.selected_map() == null)
	_check_stage(store, session, ExpeditionState.CREDIT, offers[0].display_name, 1)
	assert(session.adventure_next_raid(session.expedition.revision))
	_check_stage(store, session, ExpeditionState.HIRE, "", 2)


func _check_stage(store: ProgressSaveStore, session: GameSession, stage: String, location: String, raid: int) -> void:
	assert(store.save_game(session, {}), store.last_error)
	var category := PlaythroughCategory.ADVENTURE
	var cards := PlaythroughGalleryModel.cards_for(category, store.list_slots({}, category))
	assert(cards.size() == 1 and cards[0].slot_id == session.save_slot_id())
	assert(cards[0].stage == stage and cards[0].stage_text == PlaythroughGalleryModel.stage_name(stage))
	assert(cards[0].location == location and cards[0].raid == raid)
	assert(cards[0].heading == session.expedition.expedition_name and cards[0].hero_ids == [HeroCatalog.DEFAULT_HERO_ID])
	var resumed := store.load_game({}, category, session.save_slot_id())
	assert(resumed != null and resumed.expedition.stage == stage and resumed.expedition.expedition_id == session.expedition.expedition_id)
