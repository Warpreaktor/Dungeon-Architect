extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _map(id: String, has_rewards: bool) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var dungeon := DungeonMap.create_blank(size.x, size.y)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("stairs_down", 3, 2, {}, "exit"))
	if has_rewards:
		assert(dungeon.set_chest_contents("exit", ["gold"], 19))
		assert(dungeon.place_entity("monster", 6, 6, {"monster_id": "skeleton"}, "optional_monster"))
	return dungeon


func _make_session(raid_number: int, has_rewards: bool) -> GameSession:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.size_profile = profile.size_profile.duplicate() as AdventureSizeProfile
	profile.size_profile.steps = []
	var session := GameSession.create_adventure(profile, 321, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	for raid in range(1, raid_number):
		session.expedition._history.append({"raid_number": raid, "map_id": "previous_%d" % raid, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = [_map("exit_a", has_rewards), _map("exit_b", false), _map("exit_c", false)]
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	return session


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _roundtrip(session: GameSession) -> GameSession:
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), {})
	assert(restored != null and _canonical(restored.progress_snapshot()) == _canonical(snapshot))
	return restored


func _test_boss() -> void:
	var session := _make_session(3, false)
	var revision := session.expedition.revision
	assert(not session.expedition.active_progression().boss_id.is_empty())
	assert(not session.can_confirm_adventure_exit())
	assert(not session.adventure_credit_exit(revision))
	assert(not session.move_by(1, 0) and session.has_pending_encounter())
	assert(not session.can_confirm_adventure_exit() and not session.adventure_credit_exit(revision))
	assert(session.expedition.completed_count == 2)
	assert(session.win_pending_encounter())
	assert(session.adventure_statistics().bosses_defeated == 1 and session.adventure_statistics().achievement_ids.has("first_boss"))
	assert(session.is_completed and session.can_confirm_adventure_exit())
	assert(session.expedition.completed_count == 2)
	session = _roundtrip(session)
	assert(session.can_confirm_adventure_exit())
	assert(session.execute(GameAction.cancel_exit()).accepted)
	assert(not session.can_confirm_adventure_exit() and not session.adventure_credit_exit(revision))
	assert(session.move_by(-1, 0) and session.move_by(1, 0))
	assert(session.can_confirm_adventure_exit())
	assert(session.adventure_credit_exit(revision))
	assert(session.expedition.completed_count == 3)
	assert(not session.adventure_credit_exit(revision))
	assert(not session.execute(GameAction.cancel_exit()).accepted)
	assert(not session.move_by(-1, 0))
	var restored := _roundtrip(session)
	assert(restored.expedition.completed_count == 3 and restored.adventure_statistics().bosses_defeated == 1)
	assert(restored.adventure_statistics().achievement_ids.count("first_boss") == 1)


func _run() -> void:
	var session := _make_session(1, true)
	var gold := session.gold
	var revision := session.expedition.revision
	var folder := "user://exit_confirmation_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	assert(store.save_game(session, {}, 1), store.last_error)
	session.enable_autosave(store, {}, true)
	assert(not session.can_confirm_adventure_exit() and not session.adventure_credit_exit(revision))
	var invalid := session.progress_snapshot()
	invalid.is_completed = true
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.can_confirm_adventure_exit())
	assert(session.gold == gold and session.claimed_exit_rewards.is_empty())
	assert(session.expedition.completed_count == 0 and session.expedition.stage == ExpeditionState.EXPLORATION)
	assert(session.flush_autosave())
	session = store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(session != null and session.can_confirm_adventure_exit() and session.expedition.completed_count == 0)
	session.enable_autosave(store, {}, true)
	var scene := load("res://scenes/ui/editor/editor.tscn") as PackedScene
	var screen := scene.instantiate()
	assert(screen.configure_for_resume(session))
	var completed: Array[GameSession] = []
	screen.adventure_raid_finished.connect(func(value: GameSession) -> void: completed.append(value))
	root.add_child(screen)
	screen.set_physics_process(false)
	await process_frame
	var view: VictoryView = screen._victory_view
	assert(view != null and view.is_exit_confirmation)
	assert(view._description.text == "Покинуть лабиринт и продолжить приключение?")
	assert(view._editor_button.text == "Остаться" and view._retry_button.text == "Покинуть")
	assert(view._exit_confirmation.get_cancel_button().has_focus())
	assert(not screen._movement_input_allowed())
	view._exit_confirmation.get_close_button().pressed.emit()
	assert(screen.game_session == session and screen._victory_view == null and screen._movement_input_allowed())
	assert(not session.is_completed and session.expedition.completed_count == 0 and session.player_pos == Vector2i(3, 2))
	assert(not session.adventure_credit_exit(revision) and completed.is_empty())
	assert(session.flush_autosave())
	var declined := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(declined != null and not declined.is_completed and declined.expedition.completed_count == 0)
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(Vector2i.LEFT)).accepted)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.can_confirm_adventure_exit())
	screen._show_victory_view()
	assert(screen._victory_view != null and screen._victory_view != view)
	view.retry_requested.emit()
	assert(session.expedition.completed_count == 0 and completed.is_empty())
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	screen._input(escape)
	assert(screen._victory_view == null and not session.is_completed and screen.game_session == session)
	assert(session.execute(GameAction.move(Vector2i.LEFT)).accepted)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.can_confirm_adventure_exit())
	screen._show_victory_view()
	assert(session.gold == gold and not session.removed_entities.has("optional_monster"))
	assert(not session.adventure_credit_exit(revision - 1))
	var confirming_view: VictoryView = screen._victory_view
	confirming_view._exit_confirmation.get_ok_button().pressed.emit()
	assert(completed == [session] and session.expedition.stage == ExpeditionState.CREDIT and session.expedition.completed_count == 1)
	confirming_view.retry_requested.emit()
	assert(completed == [session] and not session.adventure_credit_exit(revision))
	var credited := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(credited != null and credited.expedition.completed_count == 1 and credited.expedition.stage == ExpeditionState.CREDIT)
	assert(not credited.can_open_game_screen() and not credited.execute(GameAction.cancel_exit()).accepted)
	assert(credited.gold == gold)
	screen.queue_free()
	await process_frame
	_test_boss()
	print("Adventure exit: confirmation, cancellation, stale input, pending and credited saves, optional enemies, no exit bonus, mandatory boss OK")
	quit()
