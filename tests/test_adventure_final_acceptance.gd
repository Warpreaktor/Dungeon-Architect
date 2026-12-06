extends SceneTree

const CATEGORY := PlaythroughCategory.ADVENTURE
const EXPEDITION_NAME := "Приёмочный поход"
const DIFFICULTY := "quiet_descent"
var _store: ProgressSaveStore
var _app: Control


func _initialize() -> void:
	call_deferred("_run")


func _settle() -> void:
	for frame in range(5):
		await process_frame


func _until(predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 45000
	while not predicate.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true


func _menu() -> MainMenu:
	var menu: MainMenu = _app._active_screen
	menu._save_store = _store
	if menu._transitioning:
		await menu.transition_finished
	return menu


func _open_mode(menu: MainMenu) -> void:
	menu.get_node("%PlayButton").pressed.emit()
	if menu._transitioning:
		await menu.transition_finished
	menu.get_node("%AdventureButton").pressed.emit()
	if menu._transitioning:
		await menu.transition_finished
	assert(menu._mode_actions.visible and menu._selected_category == CATEGORY)


func _load_game(menu: MainMenu) -> Control:
	await _open_mode(menu)
	assert(not menu._continue_game_button.disabled)
	var menu_id := menu.get_instance_id()
	menu._continue_game_button.pressed.emit()
	assert(await _until(func() -> bool: return _app._active_screen.get_instance_id() != menu_id))
	var game: Control = _app._active_screen
	game.set_physics_process(false)
	await _settle()
	return game


func _launch_raid(menu: MainMenu) -> Control:
	var session := menu._adventure_stage_session
	assert(session.expedition.stage == ExpeditionState.HIRE and menu._hero_selection.visible)
	menu._hero_selection._start_button.pressed.emit()
	assert(menu._hero_selection._hire_confirmation.visible and session.expedition.stage == ExpeditionState.HIRE)
	menu._hero_selection._hire_confirmation.get_ok_button().pressed.emit()
	assert(await _until(func() -> bool: return session.expedition.stage == ExpeditionState.SELECTION))
	await _settle()
	assert(menu._adventure_offer_selection.visible)
	var offers := session.expedition.offer_passports()
	assert(offers.size() == session.adventure_profile.offer_count)
	menu._adventure_offer_selection._buttons[offers[0].id].pressed.emit()
	assert(not menu._adventure_continue.disabled)
	menu._adventure_continue.pressed.emit()
	assert(menu._shop_view.visible and session.expedition.stage == ExpeditionState.PREPARATION)
	var bought := false
	for offer in session.expedition.shop_snapshot().stock:
		var quote := ShopTradeService.buy_quote(session, "stock", offer.id)
		if quote.get("available", false):
			var gold := session.gold
			menu._shop_view._buy_offer("stock", offer.id)
			assert(session.gold == gold - quote.price)
			bought = true
			break
	if session.expedition.next_raid_number == 1:
		assert(bought)
	var menu_id := menu.get_instance_id()
	menu._shop_view.shop_start_requested.emit()
	assert(await _until(func() -> bool: return _app._active_screen.get_instance_id() != menu_id))
	var game: Control = _app._active_screen
	game.set_physics_process(false)
	assert(game.game_session == session and session.expedition.stage == ExpeditionState.EXPLORATION)
	assert(session.expedition.offers().size() == 1 and session.map_data != null)
	await _settle()
	return game


func _resolve_encounter(session: GameSession, terminal: bool) -> void:
	assert(session.active_combat != null)
	var battle := session.active_combat.battle_state
	var source := battle.get_enemy() if terminal else battle.get_hero()
	var targets := battle.hero_ids() if terminal else battle.enemy_ids()
	# Controlled outcomes keep the navigation and persistence scenario independent of balance.
	for id in targets:
		var target := battle.get_participant(id)
		battle.events.append(AbilityExecutor.apply_damage(source, target, target.health + 10000, "", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false))
	battle.update_outcome()
	assert(battle.is_defeat if terminal else battle.is_victory)
	var result := session.execute(GameAction.new(GameAction.Kind.BATTLE_PREPARE))
	assert(result.battle_finished and result.accepted)


func _walk(game: Control, terminal: bool = false) -> void:
	var session: GameSession = game.game_session
	session.defer_cell_arrival = false
	var exit := session.map_data.find_entity_position("stairs_down")
	var route := DungeonReachability.shortest_spatial_route(session.map_data, session.player_pos, exit)
	assert(route.size() >= 2)
	for index in range(1, route.size()):
		var target := route[index]
		for attempt in range(30):
			if session.has_pending_encounter():
				_resolve_encounter(session, terminal)
			elif session.pending_interaction != null:
				var pending := session.pending_interaction
				var choice := "avoid" if pending.kind == PendingInteraction.Kind.TRAP_CHOICE else "continue"
				if not pending.allows(choice, -1):
					for option in pending.presentation.get("choices", {}):
						if option != "cancel" and pending.allows(option, -1):
							choice = option
							break
				assert(session.execute(GameAction.choose(pending.id, choice)).accepted)
			elif session.is_party_defeated() or session.player_pos == target:
				break
			else:
				var delta := target - session.player_pos
				assert(absi(delta.x) + absi(delta.y) == 1)
				session.execute(GameAction.move(delta))
		if session.is_party_defeated():
			break
		assert(session.player_pos == target, str({"pos": session.player_pos, "target": target, "event": session.last_event_message}))
	if terminal:
		assert(session.is_party_defeated() and session.expedition.stage == ExpeditionState.RESULT)
		game._show_defeat_view(session.fallen_heroes)
	else:
		assert(session.can_confirm_adventure_exit())
		game._show_victory_view()


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var folder := "user://final_acceptance_%d" % Time.get_ticks_usec()
	_store = ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))
	_app = load("res://scenes/app.tscn").instantiate()
	root.add_child(_app)
	var menu := await _menu()
	await _open_mode(menu)
	menu._new_game_button.pressed.emit()
	if menu._transitioning:
		await menu.transition_finished
	assert(menu._slots.visible)
	menu._slots._primary.pressed.emit()
	var session := menu._adventure_stage_session
	assert(session != null and session.expedition.needs_difficulty())
	session.expedition.random.seed = 42
	session.trap_random.seed = 42
	session._population_run_seed = 42
	menu._adventure_name.text = EXPEDITION_NAME
	menu._adventure_name.text_changed.emit(EXPEDITION_NAME)
	menu._adventure_difficulty_picker.select(1)
	menu._adventure_difficulty_picker.item_selected.emit(1)
	menu._adventure_continue.pressed.emit()
	assert(session.expedition.difficulty_id == DIFFICULTY)
	menu._hero_selection._focus_hero(HeroCatalog.DEFAULT_HERO_ID)
	menu._hero_selection._catalog.hero_add_requested.emit(HeroCatalog.DEFAULT_HERO_ID)
	assert(session.party.size() == 1)
	var expedition_id := session.expedition.expedition_id
	var slot := session.save_slot_id()
	var completed_area := 0
	for raid in range(1, 4):
		var game := await _launch_raid(menu)
		session = game.game_session
		assert(session.expedition.next_raid_number == raid and session.expedition.difficulty_id == DIFFICULTY)
		if raid == 1:
			var saved_position := session.player_pos
			var saved_map := session.map_data.map_id
			var saved_gold := session.gold
			game._stop_play_mode()
			menu = await _menu()
			game = await _load_game(menu)
			session = game.game_session
			assert(session.player_pos == saved_position and session.map_data.map_id == saved_map and session.gold == saved_gold)
		if raid < 3:
			completed_area += session.map_data.width * session.map_data.height
		await _walk(game, raid == 3)
		var view: VictoryView = game._victory_view
		assert(view != null)
		if raid < 3:
			assert(view.is_exit_confirmation)
			view._retry_button.pressed.emit()
			menu = await _menu()
			assert(menu._adventure_results.visible and session.expedition.completed_count == raid)
			assert(session.adventure_statistics().completed_area == completed_area)
			menu._adventure_results._continue.pressed.emit()
			assert(menu._hero_selection.visible and session.expedition.stage == ExpeditionState.HIRE)
		else:
			assert(view._expedition_details.visible and view._expedition_details._map_name.text == EXPEDITION_NAME)
			assert(_store.load_adventure_result(expedition_id).statistics.completed_count == 2)
			view._expedition_details._leave.pressed.emit()
			menu = await _menu()
			await _open_mode(menu)
			assert(menu._continue_game_button.disabled and not _store.slot_occupied(CATEGORY, slot))
			menu.get_node("%RecordsButton").pressed.emit()
			var board := menu._record_board
			assert(board.visible and board._ranked.size() == 1 and board._ranked[0].expedition_id == expedition_id)
			board._rows.get_child(0).pressed.emit()
			assert(board._details.visible and board._details._map_name.text == EXPEDITION_NAME)
			assert(board._details._history_text.text.contains("2"))
		print("Acceptance raid ", raid, " completed")
	assert(_store.list_adventure_results().size() == 1)
	var audio := GameAudioManager.instance(self)
	if audio != null:
		audio.stop_music(0.0)
		audio.stop_ambience(0.0)
	_app.queue_free()
	await _settle()
	print("Final adventure acceptance: app navigation, generated raids, shop, reload, credit, defeat and record details OK")
	quit()
