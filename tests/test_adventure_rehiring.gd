extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _offers(session: GameSession) -> Array[DungeonMap]:
	var maps: Array[DungeonMap] = []
	for index in range(session.adventure_profile.offer_count):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var dungeon := DungeonMap.create_blank(size.x, size.y)
		dungeon.map_id = "rehire_%d_%d" % [session.expedition.next_raid_number, index]
		assert(dungeon.place_entity("player_spawn", 2, 2))
		assert(dungeon.place_entity("stairs_down", 3, 2))
		assert(dungeon.place_entity("chest", 2, 3))
		assert(dungeon.set_chest_contents(dungeon.entities_at(2, 3)[0].id, ["gold"], 150))
		maps.append(dungeon)
	return maps


func _enter_raid(session: GameSession, picker: HeroSelection) -> void:
	picker._confirm_party()
	assert(picker._hire_confirmation.visible and session.expedition.stage == ExpeditionState.HIRE)
	picker._hire_confirmation.get_ok_button().pressed.emit()
	assert(session.expedition.stage == ExpeditionState.OFFERS)
	var maps := _offers(session)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))


func _loot_and_exit(session: GameSession) -> void:
	session.defer_cell_arrival = false
	var gold := session.gold
	assert(session.execute(GameAction.move(Vector2i.DOWN)).accepted)
	assert(session.gold == gold + 150)
	assert(session.execute(GameAction.move(Vector2i.UP)).accepted)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.is_completed)


func _assert_hiring(menu: MainMenu, session: GameSession, number: int) -> void:
	assert(menu._hero_selection.visible and not menu._home.visible)
	assert(menu._adventure_stage_session == session)
	assert(session.expedition.stage == ExpeditionState.HIRE and session.expedition.next_raid_number == number)
	assert(session.map_data == null and session.expedition.offers().is_empty())
	assert(session.expedition.shop_snapshot().stock.is_empty())
	assert(menu._hero_selection._hire_budget.text.contains(str(session.gold)))
	assert(not menu._hero_selection._start_button.disabled)


func _run() -> void:
	var folder := "user://rehiring_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	var category := PlaythroughCategory.ADVENTURE
	var session := GameSession.create_adventure(null, 1734, "quiet_descent")
	var expedition_id := session.expedition.expedition_id
	assert(store.save_game(session, {}, 1))
	var neighbor := GameSession.create_adventure(null, 1735, "quiet_descent")
	assert(store.save_game(neighbor, {}, 2))
	var neighbor_token := store.slot_token(category, 2)
	var app := (load("res://scenes/app.tscn") as PackedScene).instantiate()
	root.add_child(app)
	var menu: MainMenu = app._active_screen
	await menu.transition_finished
	menu._save_store = store
	menu._resume_session(session)
	var picker := menu._hero_selection
	var ids := HeroCatalog.list_ids()
	picker._focus_hero(ids[0])
	picker._catalog.hero_add_requested.emit(picker._focused_id)
	assert(session.party.size() == 1)
	var original := session.hero
	var original_id := original.instance_id
	assert(session._receive_item("shield", 1, [5]) == 1)
	assert(session._receive_item("potion", 2) == 2)
	original.health -= 4
	original.energy -= 3
	original.bonus_action_slots += 1
	original.learned_ability_ids.append("hunter_shot")
	var shield_id := session.equipment_instance_id("off_hand", original)
	assert(not shield_id.is_empty() and session.item_instance(shield_id).durability == 5)
	_enter_raid(session, picker)
	app._open_resumed_game(session)
	await process_frame
	await process_frame
	var game: Control = app._active_screen
	assert(game.game_session == session)
	_loot_and_exit(session)
	var survivor_snapshot := _canonical(original.to_snapshot())
	var gold := session.gold
	game._show_victory_view()
	assert(game._victory_view != null)
	# A failed save must leave the credit retryable without crediting twice.
	assert(session.flush_autosave())
	var directory := store.directory
	var blocker := folder.path_join("blocked")
	var file := FileAccess.open(blocker, FileAccess.WRITE)
	assert(file != null)
	file.close()
	store.directory = blocker
	game._victory_view.retry_requested.emit()
	assert(app._active_screen == game and session.expedition.stage == ExpeditionState.CREDIT)
	assert(session.expedition.completed_count == 1)
	store.directory = directory
	game._victory_view.retry_requested.emit()
	menu = app._active_screen as MainMenu
	assert(menu != null)
	await menu.transition_finished
	assert(menu._adventure_results.visible and not menu._hero_selection.visible)
	assert(session.expedition.stage == ExpeditionState.CREDIT and session.expedition.completed_count == 1)
	assert(store.load_game({}, category, 1).expedition.stage == ExpeditionState.CREDIT)
	store.directory = blocker
	menu._adventure_results._continue.pressed.emit()
	assert(menu._adventure_results.visible and menu._adventure_results._error.visible)
	assert(session.expedition.stage == ExpeditionState.CREDIT and session.expedition.completed_count == 1)
	store.directory = directory
	menu._adventure_results._continue.pressed.emit()
	menu._adventure_results._continue.pressed.emit()
	assert(not menu._adventure_results.visible)
	_assert_hiring(menu, session, 2)
	assert(_canonical(original.to_snapshot()) == survivor_snapshot and session.gold == gold)
	assert(session.item_instance(shield_id).durability == 5)
	assert(session.hero.instance_id == original_id and session.expedition.expedition_id == expedition_id)
	assert(store.load_game({}, category, 1).expedition.stage == ExpeditionState.HIRE)
	picker = menu._hero_selection
	picker._focus_hero(ids[0])
	assert(not picker._can_add_hero(picker._focused_id))
	assert(not picker._can_remove_hero(ids[0]))
	picker._remove_hero(ids[0])
	assert(session.hero.instance_id == original_id and session.gold == gold)
	picker._focus_hero(ids[1])
	assert(picker._can_add_hero(picker._focused_id))
	picker._catalog.hero_add_requested.emit(picker._focused_id)
	var fallen := session.party[1]
	var fallen_id := fallen.instance_id
	assert(session.gold == gold - session.adventure_profile.hire_price(ids[1]))
	assert(fallen.equipped_instance_ids.is_empty())
	assert(_canonical(original.to_snapshot()) == survivor_snapshot)
	fallen.bonus_action_slots += 1
	fallen.learned_ability_ids.append("hunter_shot")
	_enter_raid(session, picker)
	app._open_resumed_game(session)
	await process_frame
	await process_frame
	game = app._active_screen
	assert(game.game_session == session and session.party.size() == 2)
	fallen.health = 0
	assert(session.record_casualties() == [fallen])
	assert(not session.adventure_hire(session.expedition.revision, ids[1]))
	_loot_and_exit(session)
	assert(session.adventure_credit_exit(session.expedition.revision))
	assert(session.flush_autosave())
	gold = session.gold
	survivor_snapshot = _canonical(original.to_snapshot())
	var inventory := _canonical(session.inventory_slot_ids())
	var carried := _canonical(session.carried_items)
	var seed := session.expedition.random.seed
	# Explicit exit keeps the durable credit for the next load.
	game._stop_play_mode()
	menu = app._active_screen as MainMenu
	assert(menu != null and session.expedition.stage == ExpeditionState.CREDIT and menu._home.visible)
	await menu.transition_finished
	menu._save_store = store
	menu._open_mode_menu(category)
	menu._slots._choose(menu._slots._entries[0])
	var restored := menu._adventure_stage_session
	assert(restored != session)
	assert(menu._adventure_results.visible and not menu._hero_selection.visible)
	assert(restored.expedition.stage == ExpeditionState.CREDIT and restored.expedition.completed_count == 2)
	assert(_canonical(restored.adventure_raid_summary()) == _canonical(session.adventure_raid_summary()))
	menu._adventure_results._leave.pressed.emit()
	assert(menu._home.visible and not menu._adventure_results.visible)
	menu._open_mode_menu(category)
	menu._slots._choose(menu._slots._entries[0])
	restored = menu._adventure_stage_session
	assert(menu._adventure_results.visible and restored.expedition.stage == ExpeditionState.CREDIT)
	menu._adventure_results._continue.pressed.emit()
	_assert_hiring(menu, restored, 3)
	assert(restored.expedition.completed_count == 2 and restored.expedition.history.size() == 2)
	assert(restored.expedition.expedition_id == expedition_id and restored.expedition.random.seed == seed)
	assert(restored.party.size() == 1 and restored.fallen_heroes.is_empty())
	assert(_canonical(restored.hero.to_snapshot()) == survivor_snapshot)
	assert(restored.gold == gold and _canonical(restored.inventory_slot_ids()) == inventory)
	assert(_canonical(restored.carried_items) == carried)
	assert(restored.item_instance(shield_id).durability == 5)
	picker = menu._hero_selection
	assert(picker.selected_party() == [ids[0]])
	picker._focus_hero(ids[1])
	assert(picker._can_add_hero(picker._focused_id))
	picker._catalog.hero_add_requested.emit(picker._focused_id)
	var replacement := restored.party[1]
	assert(replacement.instance_id != fallen_id and replacement.instance_id != original_id)
	var fresh := HeroState.new(replacement.definition)
	var expected := fresh.to_snapshot()
	expected.instance_id = replacement.instance_id
	assert(_canonical(replacement.to_snapshot()) == _canonical(expected))
	assert(restored.gold == gold - restored.adventure_profile.hire_price(ids[1]))
	assert(_canonical(restored.hero.to_snapshot()) == survivor_snapshot)
	assert(_canonical(restored.inventory_slot_ids()) == inventory and _canonical(restored.carried_items) == carried)
	picker._focus_hero(ids[2])
	assert(picker._can_add_hero(picker._focused_id))
	picker._catalog.hero_add_requested.emit(picker._focused_id)
	assert(restored.party.size() == 3 and picker.selected_party() == [ids[0], ids[1], ids[2]])
	assert(restored.gold == gold - restored.adventure_profile.hire_price(ids[1]) - restored.adventure_profile.hire_price(ids[2]))
	assert(_canonical(restored.hero.to_snapshot()) == survivor_snapshot)
	assert(restored.flush_autosave())
	var saved := store.load_game({}, category, 1)
	assert(saved != null and _canonical(saved.party_state_snapshot()) == _canonical(restored.party_state_snapshot()))
	assert(store.slot_token(category, 2) == neighbor_token)
	assert(saved.expedition.completed_count == 2 and saved.expedition.stage == ExpeditionState.HIRE)
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
		audio.stop_ambience(0.0)
	app.queue_free()
	await process_frame
	print("Adventure rehiring: two raids, credit retry, restart, original roster and item instances, paid replacement OK")
	quit()
