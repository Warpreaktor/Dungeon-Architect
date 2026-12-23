extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session() -> GameSession:
	var session := GameSession.create_adventure(null, 9007199254740993, "inferno")
	assert(session != null and session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	for raid in range(1, 18):
		session.expedition._history.append({"raid_number": raid, "map_id": "previous_%d" % raid, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var prepared := DungeonGenerationParameters.prepare(Vector2i(24, 24), "catacombs", 317)
	assert(prepared.ok)
	var geometry := DungeonGenerationService.generate(prepared.parameters)
	assert(geometry.ok)
	var selected: DungeonMap = geometry.draft.map_data
	selected.map_id = "worker_selected"
	var maps: Array[DungeonMap] = [selected]
	for index in range(2):
		var other := DungeonMap.create_blank(24, 24)
		other.map_id = "worker_unused_%d" % index
		assert(other.place_entity("player_spawn", 1, 1))
		assert(other.place_entity("stairs_down", 22, 22))
		maps.append(other)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, selected.map_id))
	return session


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var session := _session()
	var request := session.expedition.generation_request()
	var offers := session.expedition.offers()
	var worker := ExpeditionGenerationWorker.new()
	assert(worker.start(request, session.expedition.revision) == OK)
	assert(worker.start(request, session.expedition.revision) == ERR_BUSY)
	worker.cancel()
	worker.shutdown()
	assert(not worker.is_running() and worker.poll().is_empty())
	var folder := "user://generation_worker_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	assert(store.save_game(session, {}, 1), store.last_error)
	var menu: MainMenu = load("res://scenes/ui/menu/main_menu.tscn").instantiate()
	menu._save_store = store
	menu._maps_directory = folder.path_join("maps")
	root.add_child(menu)
	await menu.transition_finished
	menu._resume_session(session)
	assert(menu._shop_view.visible and menu._content_worker.is_running())
	assert(session.expedition.generation_request() == request and session.map_data == null)
	var launched: Array[GameSession] = []
	menu.continue_game_requested.connect(func(run: GameSession) -> void: launched.append(run))
	var offer_id := ""
	for offer: Dictionary in session.expedition.shop_snapshot().stock:
		if ItemCatalog.get_item(offer.item_id).category == ItemDefinition.Category.CONSUMABLE and offer.price <= session.gold:
			offer_id = offer.id
			break
	assert(not offer_id.is_empty())
	var quote := ShopTradeService.buy_quote(session, "stock", offer_id)
	var gold := session.gold
	for frame in range(3):
		await process_frame
	assert(menu._content_worker.is_running())
	var point: Vector2 = menu._shop_view._shop_shelf._tiles[offer_id].get_global_rect().get_center()
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = point
		click.global_position = point
		click.pressed = down
		click.double_click = down
		Input.parse_input_event(click)
		await process_frame
	assert(session.gold == gold - quote.price)
	var party_after := session.party_state_snapshot()
	var shop_after := session.expedition.shop_snapshot()
	assert(session.expedition.generation_request() == request)
	assert(menu._content_worker.is_running())
	var frames := 0
	var deadline := Time.get_ticks_msec() + 60000
	while menu._content_worker.is_running() and Time.get_ticks_msec() < deadline:
		await process_frame
		frames += 1
		if frames == 2:
			root.size = Vector2i(600, 900)
		if frames == 4:
			root.size = Vector2i(1280, 800)
	assert(frames > 4 and not menu._content_worker.is_running())
	assert(menu._shop_view.visible and launched.is_empty())
	var ready := session.expedition.generation_request()
	assert(ready.job.status == ExpeditionPreparation.READY and session.map_data == null)
	assert(session.party_state_snapshot() == party_after and session.expedition.shop_snapshot() == shop_after and session.expedition.offers() == offers)
	var expected := ExpeditionPreparation.compute(request)
	assert(not expected.is_empty() and expected.content == ready.job.result)
	assert(session.flush_autosave())
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null, store.last_error)
	assert(ExpeditionPreparation._signature(restored.expedition.generation_request()) == ExpeditionPreparation._signature(ready), "Saved generation differs")
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)
	session = restored
	menu._resume_session(session)
	assert(menu._shop_view.visible and not menu._content_worker.is_running())
	menu._start_adventure_from_shop()
	var launch_deadline := Time.get_ticks_msec() + 30000
	while session.expedition.stage == ExpeditionState.PREPARATION and Time.get_ticks_msec() < launch_deadline:
		await process_frame
	assert(launched.size() == 1 and launched[0] == session and session.expedition.stage == ExpeditionState.EXPLORATION)
	assert(session.map_data != null and session.gold == party_after.gold)
	menu._start_adventure_from_shop()
	assert(launched.size() == 1)
	assert(session.flush_autosave())
	menu._open_mode_menu(PlaythroughCategory.ADVENTURE)
	await _test_quick_start(menu)
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
	menu.queue_free()
	await process_frame
	print("Adventure generation worker: ", frames, " shop frames, purchase, deterministic publication, saved result, launch OK")
	quit()


func _test_quick_start(menu: MainMenu) -> void:
	var session := GameSession.create_adventure(null, 321, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(3):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map_ref := DungeonMap.create_blank(size.x, size.y)
		map_ref.map_id = "quick_worker_%d" % index
		assert(map_ref.place_entity("player_spawn", 1, 1, {}, "entry"))
		assert(map_ref.place_entity("stairs_down", 6, 6, {}, "exit"))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	var request := session.expedition.generation_request()
	seed(12345)
	var expected_random := randi()
	seed(12345)
	var worker := ExpeditionGenerationWorker.new()
	assert(worker.start(request, session.expedition.revision) == OK)
	var completion := worker.poll()
	var completion_deadline := Time.get_ticks_msec() + 30000
	while completion.is_empty() and Time.get_ticks_msec() < completion_deadline:
		await process_frame
		completion = worker.poll()
	assert(not completion.is_empty() and not completion.result.is_empty() and completion.verification != null)
	assert(completion.verification.matches(completion.result))
	var tampered: Dictionary = completion.result.duplicate(true)
	tampered.content.map.name = "Подмена"
	assert(not completion.verification.matches(tampered))
	assert(not session.adventure_publish_generation(session.expedition.revision, tampered, completion.verification))
	assert(randi() == expected_random, "Worker changed the global RNG")
	menu._resume_session(session)
	assert(menu._content_worker.is_running())
	menu._start_adventure_from_shop()
	menu._start_adventure_from_shop()
	assert(session.expedition.stage == ExpeditionState.PREPARATION and menu._adventure_launch_requested and menu._content_worker.is_running())
	var launched: Array[GameSession] = []
	var on_launch := func(run: GameSession) -> void: launched.append(run)
	menu.continue_game_requested.connect(on_launch)
	var deadline := Time.get_ticks_msec() + 30000
	while launched.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(launched.size() == 1 and launched[0] == session)
	assert(session.expedition.stage == ExpeditionState.EXPLORATION and not menu._content_worker.is_running())
	menu.continue_game_requested.disconnect(on_launch)
