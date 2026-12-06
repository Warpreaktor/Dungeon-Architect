extends SceneTree

const CHILD_SCRIPT := "res://tests/test_adventure_background_restart.gd"
const CRASH := preload("res://tests/progress_crash_process.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() == 3 and arguments[0] == "crash-child":
		await _child(arguments[2], arguments[1], true)
		quit(2)
		return
	if not arguments.is_empty():
		await _child(arguments[0], arguments[1])
		return
	if not CRASH.supported():
		print("SKIP: background restart requires desktop subprocess support")
		quit()
		return
	var directory := "user://background_restart_%d" % Time.get_ticks_usec()
	for phase in ["pending", "resume", "ready"]:
		var output: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"), "--script", CHILD_SCRIPT, "--", phase, directory], output, true)
		var report := "\n".join(output)
		print(report)
		assert(code == 0 and not report.contains("SCRIPT ERROR:") and not report.contains("ERROR:") and report.contains("Restart phase %s OK" % phase), phase)
	print("Adventure background restart: pending shutdown, resume, saved-ready shutdown and launch OK")
	var crash_directory := directory + "_crash"
	for phase in ["pending", "resume", "ready"]:
		if not CRASH.interrupt(CHILD_SCRIPT, crash_directory, phase, 120000):
			quit(1)
			return
	var store := ProgressSaveStore.new(crash_directory.path_join("saves"), crash_directory.path_join("campaigns"))
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and restored.expedition.stage == ExpeditionState.EXPLORATION and restored.map_data != null)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(crash_directory.path_join("pending_request.json")))
	var actual_party := restored.party_state_snapshot()
	actual_party.erase("inventory_member_index")
	saved.party.erase("inventory_member_index")
	assert(_canonical(actual_party) == _canonical(saved.party))
	print("Adventure background crash: pending worker, committed result and exploration restored OK")
	quit()


func _new_session() -> GameSession:
	var session := GameSession.create_adventure(null, 73945612124398173, "inferno")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	for previous in range(1, 9):
		session.expedition._history.append({"raid_number": previous, "map_id": "completed_%d" % previous, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var parameters := DungeonGenerationParameters.prepare_adventure(Vector2i(16, 16), "catacombs", 317)
	assert(parameters.ok)
	var generated := DungeonGenerationService.generate(parameters.parameters)
	assert(generated.ok)
	var selected: DungeonMap = generated.draft.map_data
	selected.map_id = "restart_selected"
	var maps: Array[DungeonMap] = [selected]
	for index in range(2):
		var other := DungeonMap.create_blank(16, 16)
		other.map_id = "restart_unused_%d" % index
		assert(other.place_entity("player_spawn", 1, 1, {}, "entry"))
		assert(other.place_entity("stairs_down", 2, 1, {}, "exit"))
		maps.append(other)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, selected.map_id))
	return session


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _child(phase: String, directory: String, forced: bool = false) -> void:
	var store := ProgressSaveStore.new(directory.path_join("saves"), directory.path_join("campaigns"))
	var request_file := directory.path_join("pending_request.json")
	var session: GameSession
	if phase == "pending":
		session = _new_session()
		assert(store.save_game(session, {}, 1), store.last_error)
	else:
		session = store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
		assert(session != null, store.last_error)
	var app := load("res://scenes/app.tscn").instantiate() as Control
	root.add_child(app)
	var menu: MainMenu = app._active_screen
	menu._save_store = store
	menu._maps_directory = directory.path_join("maps")
	await menu.transition_finished
	menu._resume_session(session)
	if phase == "pending":
		assert(menu._content_worker.is_running() and session.expedition.generation_request().job.status == ExpeditionPreparation.PENDING)
		var offer_id := ""
		for offer: Dictionary in session.expedition.shop_snapshot().stock:
			if ItemCatalog.get_item(offer.item_id).category == ItemDefinition.Category.CONSUMABLE and offer.price <= session.gold:
				offer_id = offer.id
				break
		assert(not offer_id.is_empty())
		var quote := ShopTradeService.buy_quote(session, "stock", offer_id)
		var initial_gold := session.gold
		assert(ShopTradeService.buy(session, quote))
		assert(session.gold == initial_gold - quote.price)
		assert(menu._content_worker.is_running())
		assert(session.expedition.generation_request().job.status == ExpeditionPreparation.PENDING)
		var file := FileAccess.open(request_file, FileAccess.WRITE)
		assert(file != null)
		file.store_string(JSON.stringify({"request": session.expedition.generation_request(), "shop": session.expedition.shop_snapshot(), "party": session.party_state_snapshot()}, "", true, true))
		file.close()
	elif phase == "resume":
		var snapshot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(request_file))
		var pending: Dictionary = snapshot.request
		assert(_canonical(session.expedition.shop_snapshot()) == _canonical(snapshot.shop))
		assert(_canonical(session.party_state_snapshot()) == _canonical(snapshot.party))
		assert(ExpeditionPreparation._signature(session.expedition.generation_request()) == ExpeditionPreparation._signature(pending))
		assert(menu._content_worker.is_running())
		var shop := session.expedition.shop_snapshot()
		var party := session.party_state_snapshot()
		var deadline := Time.get_ticks_msec() + 90000
		while menu._content_worker.is_running() and Time.get_ticks_msec() < deadline:
			await process_frame
		assert(not menu._content_worker.is_running())
		assert(session.expedition.generation_request().job.status == ExpeditionPreparation.READY)
		assert(session.expedition.shop_snapshot() == shop and session.party_state_snapshot() == party)
	elif phase == "ready":
		var snapshot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(request_file))
		var pending: Dictionary = snapshot.request
		assert(_canonical(session.expedition.shop_snapshot()) == _canonical(snapshot.shop))
		assert(_canonical(session.party_state_snapshot()) == _canonical(snapshot.party))
		var ready := session.expedition.generation_request()
		assert(ready.job.status == ExpeditionPreparation.READY and not menu._content_worker.is_running())
		var expected := ExpeditionPreparation.compute(pending)
		assert(not expected.is_empty() and ExpeditionPreparation._signature(expected.content) == ExpeditionPreparation._signature(ready.job.result))
		var gold := session.gold
		menu._start_adventure_from_shop()
		var launch_deadline := Time.get_ticks_msec() + 30000
		while session.expedition.stage == ExpeditionState.PREPARATION and Time.get_ticks_msec() < launch_deadline:
			await process_frame
		assert(session.expedition.stage == ExpeditionState.EXPLORATION and session.map_data != null)
		assert(app._active_screen != menu and session.gold == gold)
	else:
		assert(false, phase)
	print("Restart phase %s OK" % phase)
	if forced:
		assert(app._active_screen.save_before_exit())
		if phase == "pending":
			assert(menu._content_worker.is_running() and session.expedition.generation_request().job.status == ExpeditionPreparation.PENDING)
		CRASH.stop_here(directory, phase)
		return
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
