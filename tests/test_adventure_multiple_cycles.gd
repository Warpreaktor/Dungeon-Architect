extends SceneTree

const CATEGORY := PlaythroughCategory.ADVENTURE
const PREPARE := preload("res://tests/adventure_test_preparation.gd")


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _reload(store: ProgressSaveStore, session: GameSession) -> GameSession:
	if session._autosave != null:
		assert(session.flush_autosave())
	assert(store.save_game(session, {}, 1), store.last_error)
	var snapshot := session.progress_snapshot()
	var restored := store.load_game({}, CATEGORY, 1)
	assert(restored != null and _canonical(restored.progress_snapshot()) == _canonical(snapshot))
	return restored


func _hire(session: GameSession, id: String) -> HeroState:
	var gold := session.gold
	assert(session.adventure_hire(session.expedition.revision, id))
	assert(session.gold == gold - session.adventure_profile.hire_price(id))
	return session.party.back()


func _prepare_raid(session: GameSession) -> Array[Vector2i]:
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var job := session.adventure_offer_geometry_job()
	assert(not job.is_empty())
	var generated := AdventureGeometryAdapter.generate(job)
	assert(generated.ok, str(generated.get("error", "")))
	var maps: Array[DungeonMap] = generated.maps
	assert(maps.size() == session.adventure_profile.offer_count)
	var chosen := maps[0]
	for dungeon in maps:
		assert(not AdventureOfferPassport.describe(dungeon.to_dict()).is_empty())
		if dungeon.width * dungeon.height > chosen.width * chosen.height:
			chosen = dungeon
	var path := DungeonReachability.shortest_spatial_route(chosen, chosen.find_entity_position("player_spawn"), chosen.find_entity_position("stairs_down"))
	assert(path.size() >= 4)
	# Controlled encounter and reward on the generated geometry; balance is not being measured here.
	var free: Array[Vector2i] = []
	for index in range(1, path.size() - 1):
		if chosen.entities_at(path[index].x, path[index].y).is_empty():
			free.append(path[index])
	assert(free.size() >= 3, str(path))
	var chest := free[0]
	var trap := free[1]
	var monster := free[2]
	assert(chosen.place_entity("chest", chest.x, chest.y, {}, "cycle_chest"))
	assert(chosen.set_chest_contents("cycle_chest", ["gold"], session.adventure_profile.default_hire_price * 3))
	assert(chosen.place_entity("trap", trap.x, trap.y, {"trap_id": "spikes", "hidden": false}, "cycle_trap"))
	assert(chosen.place_entity("monster", monster.x, monster.y, {"monster_id": "skeleton"}, "cycle_enemy"))
	chosen.metadata.erase(AdventureOfferPassport.METADATA_KEY)
	chosen.map_id = "cycle_%s_%d" % [session.expedition.expedition_id, session.expedition.next_raid_number]
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.expedition.offer_passports().size() == maps.size())
	assert(session.adventure_confirm_selection(session.expedition.revision, chosen.map_id))
	assert(session.expedition.stage == ExpeditionState.PREPARATION)
	var bought := false
	for offer in session.expedition.shop_snapshot().stock:
		var quote := ShopTradeService.buy_quote(session, "stock", offer.id)
		if quote.get("available", false):
			var before := session.gold
			assert(ShopTradeService.buy(session, quote))
			assert(session.gold == before - quote.price)
			bought = true
			break
	assert(bought)
	assert(PREPARE.prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.map_data.map_id == chosen.map_id and session.expedition.offers().size() == 1)
	session.defer_cell_arrival = false
	return path


func _finish_battle(session: GameSession, casualty: String, terminal: bool) -> void:
	var combat := session.active_combat
	assert(combat != null)
	var battle := combat.battle_state
	var enemy := battle.get_enemy()
	for actor_id in battle.hero_ids():
		if terminal or combat.hero_sources[actor_id].instance_id == casualty:
			var actor := battle.get_participant(actor_id)
			battle.events.append(AbilityExecutor.apply_damage(enemy, actor, actor.health + 10000, "", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false))
	if not terminal:
		var actor := battle.get_hero()
		for id in battle.enemy_ids():
			var target := battle.get_participant(id)
			battle.events.append(AbilityExecutor.apply_damage(actor, target, target.health + 10000, "", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false))
	battle.update_outcome()
	assert(battle.is_defeat if terminal else battle.is_victory)
	# Resolve the outcome through the same command boundary used by the game screen.
	var result := session.execute(GameAction.new(GameAction.Kind.BATTLE_PREPARE))
	assert(result.battle_finished and result.accepted)


func _walk(session: GameSession, path: Array[Vector2i], casualty: String = "", terminal: bool = false) -> void:
	var killed := false
	for index in range(1, path.size()):
		var target := path[index]
		for attempt in range(20):
			if session.player_pos == target or session.is_completed or session.is_party_defeated():
				break
			if session.has_pending_encounter():
				var fixture := session.encounter_monster_id == "cycle_enemy"
				_finish_battle(session, casualty if fixture else "", terminal and fixture)
				killed = killed or fixture
			elif session.pending_interaction != null:
				var pending := session.pending_interaction
				var choice := "avoid" if pending.kind == PendingInteraction.Kind.TRAP_CHOICE else "continue"
				if not pending.allows(choice, -1):
					for option in pending.presentation.get("choices", {}):
						if option != "cancel" and pending.allows(option, -1):
							choice = option
							break
				assert(session.execute(GameAction.choose(pending.id, choice)).accepted)
			else:
				var delta := target - session.player_pos
				assert(absi(delta.x) + absi(delta.y) == 1)
				session.execute(GameAction.move(delta))
		if session.is_party_defeated():
			break
		assert(session.player_pos == target, str({"pos": session.player_pos, "target": target, "message": session.last_event_message}))
	assert(killed and session.opened_chests.has("cycle_chest"))
	assert(session.revealed_traps.has("cycle_trap") or session.discharged_traps.has("cycle_trap") or session.disarmed_traps.has("cycle_trap"))
	assert(session.is_party_defeated() if terminal else session.can_confirm_adventure_exit())


func _run_expedition(store: ProgressSaveStore, session: GameSession, difficulty: String) -> String:
	var id := session.expedition.expedition_id
	var hero_ids := session.adventure_profile.available_hero_ids()
	var survivor_id := session.hero.instance_id
	var area := 0
	var sizes := {}
	var fallen_id := ""
	for raid in range(1, 4):
		assert(session.expedition.next_raid_number == raid and session.expedition.difficulty_id == difficulty)
		assert(not session.adventure_confirm_difficulty(session.expedition.revision, difficulty, "Другая экспедиция"))
		if raid == 2:
			fallen_id = _hire(session, hero_ids[1]).instance_id
		elif raid == 3:
			var replacement := _hire(session, hero_ids[1])
			assert(replacement.instance_id != fallen_id and replacement.instance_id != survivor_id)
		var path := _prepare_raid(session)
		var width := session.map_data.width
		var height := session.map_data.height
		sizes[Vector2i(width, height)] = true
		session = _reload(store, session)
		session.defer_cell_arrival = false
		_walk(session, path, fallen_id if raid == 2 else "", raid == 3)
		if raid == 3:
			assert(session.expedition.stage == ExpeditionState.RESULT and session.is_party_defeated())
			assert(session.adventure_statistics().completed_count == 2 and session.adventure_statistics().completed_area == area)
			session.enable_autosave(store, {})
			assert(session.checkpoint(), store.last_error)
			break
		assert(session.party.size() == 1 and session.hero.instance_id == survivor_id)
		area += width * height
		assert(session.adventure_credit_exit(session.expedition.revision))
		assert(not session.adventure_credit_exit(session.expedition.revision))
		assert(session.adventure_statistics().completed_count == raid and session.adventure_statistics().completed_area == area)
		session = _reload(store, session)
		assert(session.adventure_next_raid(session.expedition.revision))
		assert(session.map_data == null and session.expedition.stage == ExpeditionState.HIRE)
		print(difficulty, ": completed raid ", raid, " (", width, "x", height, "), wallet ", session.gold)
	assert(sizes.size() > 1)
	assert(store.load_game({}, CATEGORY, 1) == null)
	var record := store.load_adventure_result(id)
	assert(record.difficulty_id == difficulty and record.history.size() == 2 and record.statistics.completed_area == area)
	assert(record.statistics.heroes_lost == 3 and record.statistics.monsters_defeated >= 2)
	return id


func _run() -> void:
	var folder := "user://multiple_cycles_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(folder)
	var profiles := AdventureProfile.default_profile().difficulty_settings.profiles
	for index in range(profiles.size()):
		var difficulty := profiles[index].difficulty_id
		var app := load("res://scenes/app.tscn").instantiate() as Control
		root.add_child(app)
		var menu: MainMenu = app._active_screen
		await menu.transition_finished
		menu._save_store = store
		menu._open_mode_menu(CATEGORY)
		menu._open_slots(true)
		menu._slot_chosen(1, store.slot_token(CATEGORY, 1))
		var session := menu._adventure_stage_session
		assert(session != null and session.expedition.needs_difficulty())
		var seed_value := 4100 + index
		session.expedition.expedition_id = "expedition_%032x" % seed_value
		session.expedition.random.seed = seed_value
		session.trap_random.seed = seed_value
		session._population_run_seed = seed_value
		menu._adventure_name.text = "Сквозной поход %d" % index
		menu._adventure_difficulty_picker.select_difficulty(difficulty)
		menu._update_adventure_continue()
		menu._confirm_adventure_choice()
		assert(menu._hero_selection.visible and session.expedition.difficulty_id == difficulty)
		var picker := menu._hero_selection
		picker._focus_hero(session.adventure_profile.available_hero_ids()[0])
		picker._catalog.hero_add_requested.emit(picker._focused_id)
		assert(session.party.size() == 1 and session.gold == session.adventure_profile.starting_gold - session.adventure_profile.hire_price(session.hero.definition.hero_id))
		session = _reload(store, session)
		app.queue_free()
		await process_frame
		var id := _run_expedition(store, session, difficulty)
		var ranked := AdventureRecordRanking.category(store.list_adventure_results(), difficulty)
		assert(ranked.size() == 1 and ranked[0].expedition_id == id and ranked[0].place == 1)
		print(difficulty, ": rehire and terminal record OK")
	assert(store.list_adventure_results().size() == profiles.size())
	print("Multiple expedition cycles: all four profiles OK")
	quit()
