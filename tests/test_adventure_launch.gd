extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _party_snapshot(session: GameSession) -> Dictionary:
	var snapshot := session.party_state_snapshot()
	snapshot.erase("inventory_member_index")
	return snapshot


func _map(map_id: String) -> DungeonMap:
	var map_ref := DungeonMap.create_blank(24, 24)
	map_ref.map_id = map_id
	assert(map_ref.place_entity("player_spawn", 2, 2, {}, "entry"))
	assert(map_ref.place_entity("stairs_down", 22, 22, {}, "exit"))
	return map_ref


func _make_session() -> GameSession:
	var session := GameSession.create_adventure(null, 9007199254740993, "inferno")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	for raid in range(1, 18):
		session.expedition._history.append({"raid_number": raid, "map_id": "previous_%d" % raid, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var parameters := DungeonGenerationParameters.prepare(Vector2i(24, 24), "catacombs", 317)
	assert(parameters.ok)
	var geometry := DungeonGenerationService.generate(parameters.parameters)
	assert(geometry.ok)
	var selected: DungeonMap = geometry.draft.map_data
	selected.map_id = "launch_selected"
	var maps: Array[DungeonMap] = [selected, _map("launch_unused_a"), _map("launch_unused_b")]
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, selected.map_id))
	return session


func _assert_layers(session: GameSession, content: Dictionary) -> void:
	var id := session.map_data.map_id
	assert(_canonical(session.map_data.to_dict()) == _canonical(content.map))
	assert(_canonical(session.population_instances(id)) == _canonical(content.population.instances))
	assert(_canonical(session.generated_reward_instances(id)) == _canonical(content.rewards.instances))
	assert(_canonical(DungeonTrapSessionLayout.encode(session.generated_trap_layout(id))) == _canonical(content.traps))
	for entity: Dictionary in content.population.instances.values():
		var state := session.monster_movement_state(entity.id)
		assert(state != null and state.current_cell == Vector2i(int(entity.x), int(entity.y)))
		assert(session.entities_at(int(entity.x), int(entity.y)).any(func(value: Dictionary) -> bool: return value.id == entity.id))
	for entity: Dictionary in content.rewards.instances.values():
		assert(session.entities_at(int(entity.x), int(entity.y)).any(func(value: Dictionary) -> bool: return value.id == entity.id))
	for trap: Dictionary in content.traps.instances:
		var cell := Vector2i(int(trap.position.x), int(trap.position.y))
		if trap.position.kind == "edge":
			var entity := session.map_data.edge_trap_between(cell, cell + DungeonMap.edge_direction(trap.position.axis))
			assert(not entity.is_empty() and entity.id == trap.id and DungeonMap.trap_id(entity) == trap.trap_id)
		else:
			var entities := session.map_data.entities_at(cell.x, cell.y).filter(func(value: Dictionary) -> bool: return value.id == trap.id)
			assert(entities.size() == 1 and TrapCatalog.from_placement(entities[0]).trap_id == trap.trap_id)


func _run() -> void:
	var session := _make_session()
	var request := session.expedition.generation_request()
	var pending := _canonical(session.progress_snapshot())
	assert(not session.adventure_begin_exploration(session.expedition.revision))
	assert(_canonical(session.progress_snapshot()) == pending and not session.can_open_game_screen())
	var result := ExpeditionPreparation.compute(request)
	assert(not result.is_empty())
	assert(session.adventure_publish_generation(session.expedition.revision, result))
	var content: Dictionary = session.expedition.generation_request().job.result
	assert(not content.population.instances.is_empty() and not content.rewards.instances.is_empty())
	assert(not content.traps.instances.is_empty())
	assert(not request.job.progression.boss_id.is_empty())
	var ready := _canonical(session.progress_snapshot())
	assert(not session.adventure_begin_exploration(session.expedition.revision - 1))
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	assert(not session.adventure_begin_exploration(session.expedition.revision, cancellation))
	assert(_canonical(session.progress_snapshot()) == ready)
	var broken := session.expedition._generation.result.map.duplicate(true) as Dictionary
	session.expedition._generation.result.map.id = "foreign"
	var invalid := _canonical(session.progress_snapshot())
	assert(not session.adventure_begin_exploration(session.expedition.revision))
	assert(session.map_data == null and _canonical(session.progress_snapshot()) == invalid)
	session.expedition._generation.result.map = broken
	assert(_canonical(session.progress_snapshot()) == ready)

	var folder := "user://adventure_launch_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var maps_directory := folder.path_join("maps")
	assert(DirAccess.make_dir_recursive_absolute(maps_directory) == OK)
	var author_map := _map("launch_selected")
	var author_path := maps_directory.path_join("author.json")
	var file := FileAccess.open(author_path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(JSON.stringify(author_map.to_dict()))
	file.close()
	var author_bytes := FileAccess.get_file_as_bytes(author_path)
	assert(store.save_game(session, {}, 1), store.last_error)
	session = store.load_game({author_map.map_id: author_map}, PlaythroughCategory.ADVENTURE, 1)
	assert(session != null and _canonical(session.progress_snapshot().expedition.generation.result) == _canonical(content))
	var app := load("res://scenes/app.tscn").instantiate() as Control
	root.add_child(app)
	var menu: MainMenu = app._active_screen
	menu._save_store = store
	menu._maps_directory = maps_directory
	await menu.transition_finished
	menu._resume_session(session)
	assert(menu._shop_view.visible and not menu._content_worker.is_running())
	var party := _canonical(_party_snapshot(session))
	var shop := _canonical(session.expedition.shop_snapshot())
	var selected := _canonical(session.expedition.selected_map().to_dict())
	menu._start_adventure_from_shop()
	var launch_deadline := Time.get_ticks_msec() + 30000
	while session.expedition.stage == ExpeditionState.PREPARATION and Time.get_ticks_msec() < launch_deadline:
		await process_frame
	var screen: Control = app._active_screen
	assert(screen != menu and screen.game_session == session and screen.is_play_mode and screen.standalone_game)
	screen.set_physics_process(false)
	assert(session.expedition.stage == ExpeditionState.EXPLORATION and session.expedition.generation_request().is_empty())
	assert(session.expedition.offers().size() == 1 and _canonical(session.expedition.selected_map().to_dict()) == selected)
	assert(_canonical(_party_snapshot(session)) == party, "Party state changed at launch")
	assert(_canonical(session.expedition.shop_snapshot()) == shop, "Shop changed at launch")
	assert(session.player_pos == session.map_data.find_entity_position("player_spawn"))
	assert(session.is_revealed(session.player_pos.x, session.player_pos.y) and not session.is_revealed(23, 23))
	assert(not session._adventure_boss_defeated())
	_assert_layers(session, content)
	var started := _canonical(session.progress_snapshot())
	assert(not session.adventure_begin_exploration(session.expedition.revision))
	assert(_canonical(session.progress_snapshot()) == started)
	var probe: Control = load("res://scenes/ui/editor/editor.tscn").instantiate()
	assert(probe.configure_for_resume(session))
	assert(not probe.configure_for_resume(session))
	probe.free()
	var origin := session.player_pos
	var steps := session.steps
	var moved := false
	session.defer_cell_arrival = false
	for direction in DungeonReachability.DIRECTIONS:
		var target: Vector2i = origin + direction
		if session.can_enter(target) and session.entities_at(target.x, target.y).is_empty():
			assert(session.execute(GameAction.move(direction)).accepted)
			assert(session.player_pos == target and session.steps == steps + 1)
			moved = true
			break
	assert(moved)
	started = _canonical(session.progress_snapshot())
	assert(session.flush_autosave())
	var restored := store.load_game({author_map.map_id: author_map}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and _canonical(restored.progress_snapshot()) == started)
	assert(restored.can_open_game_screen())
	_assert_layers(restored, content)
	app._open_menu()
	var resume_menu: MainMenu = app._active_screen
	resume_menu._save_store = store
	resume_menu._maps_directory = maps_directory
	await resume_menu.transition_finished
	resume_menu._resume_session(restored)
	var resumed: Control = app._active_screen
	resumed.set_physics_process(false)
	assert(resumed != resume_menu and resumed.game_session == restored and resumed.is_play_mode)
	assert(_canonical(restored.progress_snapshot()) == started)
	assert(SavedMapLibrary.load_all(maps_directory).size() == 1 and FileAccess.get_file_as_bytes(author_path) == author_bytes)
	assert(restored.flush_autosave())
	print("Adventure launch: ", content.population.instances.size(), " encounters, ", content.rewards.instances.size(), " rewards, ", content.traps.instances.size(), " traps; exact saved layers, movement and shared game screen OK")
	app.queue_free()
	await process_frame
	quit()
