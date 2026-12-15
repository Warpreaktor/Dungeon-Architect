extends SceneTree

const CRASH := preload("res://tests/progress_crash_process.gd")
const CAMPAIGN := PlaythroughCategory.CAMPAIGN
const ADVENTURE := PlaythroughCategory.ADVENTURE
const SLOT := 1
const ADVENTURE_PHASES := ["purchase_pending", "purchase", "sale", "buyback", "raid_enter", "raid_exit", "raid_credit", "raid_next"]


func _initialize() -> void:
	call_deferred("_run")


func _store(folder: String) -> ProgressSaveStore:
	return ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _write(path: String, value: Variant) -> void:
	assert(ProgressSaveStore.write_temporary(path, _canonical(value)).is_empty())


func _maps(folder: String) -> Dictionary:
	var result := {}
	for data in JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("maps.json"))):
		var dungeon := DungeonMap.from_dict(data)
		assert(dungeon != null)
		result[dungeon.map_id] = dungeon
	return result


func _map(id: String) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var dungeon := DungeonMap.create_blank(size.x, size.y)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 2, 2))
	return dungeon


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "crash-child":
		_child(args[1], args[2])
		quit(2)
		return
	if not CRASH.supported():
		print("SKIP: forced process termination requires desktop subprocess support")
		quit()
		return
	var folder := "user://crash_events_%d" % Time.get_ticks_usec()
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	var first := _map("crash_first")
	var second := _map("crash_second")
	assert(first.place_entity("monster", 3, 2, {"monster_id": "skeleton"}, "crash_monster"))
	assert(first.set_monster_loot("crash_monster", ["gold"], 17, false))
	assert(first.place_entity("stairs_down", 4, 2, {}, "crash_stairs"))
	assert(first.set_exit_target("crash_stairs", second.map_id))
	_write(folder.path_join("maps.json"), [first.to_dict(), second.to_dict()])
	var maps := _maps(folder)
	var store := _store(folder)
	var campaign := GameSession.start_for_party(maps[first.map_id], ["varg", "petushan"])
	campaign.hero.agility = 100
	campaign.hero.strength = 5
	assert(store.save_game(campaign, maps, SLOT), store.last_error)
	var adventure := GameSession.create_adventure(null, 73945612124398173, "quiet_descent")
	assert(adventure.adventure_hire(adventure.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(adventure.adventure_finish_hiring(adventure.expedition.revision))
	var offers: Array[DungeonMap] = []
	for index in range(adventure.adventure_profile.offer_count):
		var offer := _map("crash_offer_%d" % index)
		assert(offer.place_entity("stairs_down", 3, 2))
		offers.append(offer)
	assert(adventure.adventure_publish_offers(adventure.expedition.revision, offers))
	assert(adventure.adventure_confirm_selection(adventure.expedition.revision, offers[0].map_id))
	assert(store.save_game(adventure, {}, SLOT), store.last_error)
	var untouched := _fill_other_slots(store, maps, first.map_id)
	assert(store.first_free_slot(CAMPAIGN) == 0 and store.first_free_slot(ADVENTURE) == 0)
	assert(not store.save_game(GameSession.start_for(maps[first.map_id]), maps))
	assert(not store.save_game(GameSession.create_adventure(null, 123, "inferno"), {}, 10))
	var phases := ["combat_start", "combat_prepared", "combat_turn", "combat_victory", "exit_pending", "floor_entered"] + ADVENTURE_PHASES
	for phase in phases:
		var category := ADVENTURE if phase in ADVENTURE_PHASES else CAMPAIGN
		var category_maps := maps if category == CAMPAIGN else {}
		store = _store(folder)
		var session := store.load_game(category_maps, category, SLOT)
		assert(session != null, store.last_error)
		_write(folder.path_join("expected_before.json"), session.progress_snapshot())
		if not CRASH.interrupt(get_script().resource_path, folder, phase):
			quit(1)
			return
		store = _store(folder)
		var restored := store.load_game(category_maps, category, SLOT)
		assert(restored != null, store.last_error)
		var expected := "expected_before.json" if phase == "purchase_pending" else "expected_after.json"
		assert(_canonical(restored.progress_snapshot()) == FileAccess.get_file_as_string(folder.path_join(expected)), phase)
		assert(not FileAccess.file_exists(store.slot_path(category, SLOT, ProgressSaveStore.TEMP_FILE)), phase)
		assert(_canonical(store.load_game(category_maps, category, SLOT).progress_snapshot()) == _canonical(restored.progress_snapshot()))
		_assert_other_slots(store, untouched)
		print("Restored committed snapshot: ", phase, " OK")
	assert(store.load_game(maps, CAMPAIGN, SLOT).map_data.map_id == second.map_id)
	assert(store.load_game(maps, CAMPAIGN, SLOT).gold == 17)
	var resumed := store.load_game({}, ADVENTURE, SLOT)
	assert(resumed.expedition.completed_count == 1 and resumed.expedition.next_raid_number == 2 and resumed.expedition.stage == ExpeditionState.HIRE)
	assert(store.list_adventure_results().is_empty())
	assert(store.list_slots(maps, CAMPAIGN).size() == 8 and store.list_slots({}, ADVENTURE).size() == 9)
	print("Crash events: combat, transitions, trade, raid credit, uncommitted write and all 17 slots OK")
	quit()


func _fill_other_slots(store: ProgressSaveStore, maps: Dictionary, map_id: String) -> Dictionary:
	var tokens := {}
	for category in [CAMPAIGN, ADVENTURE]:
		for slot in range(2, store.slot_limit(category) + 1):
			var run := GameSession.start_for(maps[map_id]) if category == CAMPAIGN else GameSession.create_adventure(null, 700 + slot, "inferno")
			run.gold = 100 + slot
			assert(store.save_game(run, maps if category == CAMPAIGN else {}, slot), store.last_error)
			tokens[Vector2i(0 if category == CAMPAIGN else 1, slot)] = store.slot_token(category, slot)
	return tokens


func _assert_other_slots(store: ProgressSaveStore, tokens: Dictionary) -> void:
	for key: Vector2i in tokens:
		assert(store.slot_token(CAMPAIGN if key.x == 0 else ADVENTURE, key.y) == tokens[key])


func _stock_quote(session: GameSession) -> Dictionary:
	for offer: Dictionary in session.expedition.shop_snapshot().stock:
		if ItemCatalog.get_item(offer.item_id).category == ItemDefinition.Category.CONSUMABLE:
			var quote := ShopTradeService.buy_quote(session, "stock", offer.id)
			if quote.get("available", false):
				return quote
	return {}


func _turn_action(session: GameSession, actor_id: String) -> GameAction:
	var state := session.active_combat.battle_state
	if actor_id in state.hero_ids():
		var actor := state.get_participant(actor_id)
		for id in AbilityCatalog.round_hero_ability_ids(actor):
			var ability := AbilityCatalog.get_ability(id)
			if AbilityCatalog.round_hero_unavailable_reason(actor, id).is_empty() and ability.category == AbilityDefinition.Category.ATTACK and state.create_context().target_ids(actor_id, ability).has("enemy"):
				return GameAction.battle_turn("enemy", id)
	return GameAction.battle_turn("", "")


func _child(folder: String, phase: String) -> void:
	var store := _store(folder)
	var category := ADVENTURE if phase in ADVENTURE_PHASES else CAMPAIGN
	var maps := _maps(folder) if category == CAMPAIGN else {}
	var session := store.load_game(maps, category, SLOT)
	assert(session != null, store.last_error)
	assert(_canonical(session.progress_snapshot()) == FileAccess.get_file_as_string(folder.path_join("expected_before.json")))
	session.enable_autosave(store, maps, true)
	match phase:
		"combat_start":
			assert(session.execute(GameAction.move(Vector2i.RIGHT)).status == GameActionResult.Status.BATTLE_STARTED)
		"combat_prepared":
			assert(session.active_combat != null)
			assert(session.execute(GameAction.new(GameAction.Kind.BATTLE_PREPARE)).accepted)
			var next := session.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT))
			assert(next.accepted and not next.battle_finished and not next.battle_next_actor.is_empty())
			_write(folder.path_join("actor.json"), next.battle_next_actor)
		"combat_turn":
			var actor: String = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("actor.json")))
			assert(session.active_combat.battle_state._prepared_turn_actor == actor)
			assert(session.execute(_turn_action(session, actor)).accepted)
		"combat_victory":
			for index in range(120):
				if session.active_combat == null:
					break
				var next := session.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT))
				assert(next.accepted)
				if next.battle_finished:
					break
				assert(session.execute(_turn_action(session, next.battle_next_actor)).accepted)
			assert(session.active_combat == null and session.removed_entities.has("crash_monster") and session.gold == 17)
		"exit_pending":
			assert(session.active_combat == null and session.gold == 17)
			assert(not session.execute(GameAction.battle_turn("enemy", "basic_strike")).accepted)
			assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.is_completed)
		"floor_entered":
			assert(session.is_completed and session.next_map_id() == "crash_second")
			assert(session.execute(GameAction.enter_floor(maps["crash_second"])).accepted)
			assert(not session.execute(GameAction.enter_floor(maps["crash_second"])).accepted)
		"purchase_pending", "purchase":
			var quote := _stock_quote(session)
			assert(not quote.is_empty())
			var gold := session.gold
			assert(ShopTradeService.buy(session, quote))
			assert(session.gold == gold - quote.price)
			if phase == "purchase_pending":
				assert(session._autosave._worker != null)
				var prepared: Dictionary = session._autosave._worker.wait_to_finish()
				assert(prepared.error.is_empty())
				assert(FileAccess.file_exists(store.slot_path(ADVENTURE, SLOT, ProgressSaveStore.TEMP_FILE)))
				CRASH.stop_here(folder, phase)
				return
			_write(folder.path_join("buy_quote.json"), quote)
		"sale":
			var buy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("buy_quote.json")))
			assert(not ShopTradeService.buy(session, buy))
			var index := session.inventory_slot_ids().find(buy.item_id)
			assert(index >= 0)
			var quote := ShopTradeService.sell_quote(session, "bag", index)
			assert(quote.available)
			var gold := session.gold
			assert(ShopTradeService.sell(session, quote) and session.gold == gold + quote.price)
			_write(folder.path_join("sale_quote.json"), quote)
		"buyback":
			var sale: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("sale_quote.json")))
			assert(not ShopTradeService.sell(session, sale))
			var buyback: Array = session.expedition.shop_snapshot().buyback
			assert(buyback.size() == 1)
			var quote := ShopTradeService.buy_quote(session, "buyback", buyback[0].id)
			assert(quote.available and ShopTradeService.buy(session, quote))
			assert(not ShopTradeService.buy(session, quote))
		"raid_enter":
			assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
			assert(session.adventure_begin_exploration(session.expedition.revision))
			assert(session.expedition.stage == ExpeditionState.EXPLORATION)
		"raid_exit":
			assert(session.expedition.completed_count == 0)
			assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.can_confirm_adventure_exit())
		"raid_credit":
			assert(session.can_confirm_adventure_exit())
			var revision := session.expedition.revision
			assert(session.adventure_credit_exit(revision))
			assert(session.expedition.completed_count == 1 and session.expedition.stage == ExpeditionState.CREDIT)
			assert(not session.adventure_credit_exit(revision))
		"raid_next":
			assert(session.expedition.completed_count == 1 and session.expedition.stage == ExpeditionState.CREDIT)
			assert(not session.adventure_credit_exit(session.expedition.revision))
			assert(session.adventure_next_raid(session.expedition.revision))
			assert(session.expedition.completed_count == 1 and session.expedition.stage == ExpeditionState.HIRE)
		_:
			assert(false, phase)
	assert(session._autosave.has_pending_write(), "Event did not request autosave: " + phase)
	var deadline := Time.get_ticks_msec() + 30000
	while session._autosave.has_pending_write() and Time.get_ticks_msec() < deadline:
		assert(session._autosave.poll(session), session._autosave.last_error)
		OS.delay_msec(5)
	assert(not session._autosave.has_pending_write() and session._autosave.last_error.is_empty())
	_write(folder.path_join("expected_after.json"), session.progress_snapshot())
	CRASH.stop_here(folder, phase)
