extends SceneTree

const ADVENTURE := PlaythroughCategory.ADVENTURE
const CAMPAIGN := PlaythroughCategory.CAMPAIGN
const SEED_VALUE := 73945612124398173
const SLOT := 1


func _initialize() -> void:
	call_deferred("_run")


func _store(folder: String) -> ProgressSaveStore:
	return ProgressSaveStore.new(folder.path_join("saves"), folder.path_join("campaigns"))


func _canonical(data: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true)


func _map(id: String) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var dungeon := DungeonMap.create_blank(size.x, size.y)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("stairs_down", 3, 2))
	assert(dungeon.place_entity("chest", 2, 3))
	var chest: Dictionary = dungeon.entities_at(2, 3)[0]
	assert(dungeon.set_chest_contents(chest.id, ["gold"], 13))
	return dungeon


func _offers(session: GameSession) -> Array[DungeonMap]:
	var maps: Array[DungeonMap] = []
	for index in range(session.adventure_profile.offer_count):
		maps.append(_map("restart_%d_%d" % [session.expedition.next_raid_number, index]))
	return maps


func _write(path: String, data: String) -> void:
	assert(ProgressSaveStore.write_temporary(path, data).is_empty())


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "child":
		var success := _child(args[1], args[2])
		quit(0 if success else 1)
		return
	if not (OS.has_feature("linux") or OS.has_feature("windows") or OS.has_feature("macos")):
		print("Restart cycle requires desktop subprocess support")
		quit()
		return
	var folder := "user://restart_cycle_%d" % Time.get_ticks_usec()
	var store := _store(folder)
	var initial := GameSession.create_adventure(null, SEED_VALUE, "quiet_descent")
	assert(store.save_game(initial, {}, SLOT), store.last_error)
	var id := initial.expedition.expedition_id
	var campaign_map := _map("restart_campaign")
	var maps := {campaign_map.map_id: campaign_map}
	var campaign := GameSession.start_for(campaign_map)
	campaign.gold = 81
	assert(store.save_game(campaign, maps, SLOT))
	var neighbor := GameSession.create_adventure(null, SEED_VALUE, "quiet_descent")
	assert(store.save_game(neighbor, {}, 2))
	var neighbor_token := store.slot_token(ADVENTURE, 2)
	var campaign_token := store.slot_token(CAMPAIGN, SLOT)
	var stages := [ExpeditionState.OFFERS, ExpeditionState.SELECTION, ExpeditionState.PREPARATION,
		ExpeditionState.PREPARATION, ExpeditionState.PREPARATION, ExpeditionState.PREPARATION,
		ExpeditionState.EXPLORATION, ExpeditionState.EXPLORATION, ExpeditionState.CREDIT, ExpeditionState.HIRE]
	var commands := ["hire", "offers", "select", "shop", "return", "prepare", "enter", "loot", "credit", "next"]
	var session := initial
	var hero_instance_id := ""
	for index in range(commands.size()):
		_write(folder.path_join("expected.json"), _canonical(session.progress_snapshot()))
		if not _run_child(folder, commands[index]):
			quit(1)
			return
		store = _store(folder)
		session = store.load_game({}, ADVENTURE, SLOT)
		assert(session != null, store.last_error)
		assert(session.expedition.expedition_id == id and session.expedition.stage == stages[index])
		assert(session.expedition.random.seed == SEED_VALUE)
		if hero_instance_id.is_empty():
			hero_instance_id = session.hero.instance_id
		assert(session.hero.instance_id == hero_instance_id)
		assert(store.latest_slot_id({}, ADVENTURE) == SLOT)
		assert(store.latest_slot_id(maps, CAMPAIGN) == SLOT)
		assert(store.slot_token(ADVENTURE, 2) == neighbor_token and store.slot_token(CAMPAIGN, SLOT) == campaign_token)
		var token := store.slot_token(ADVENTURE, SLOT)
		assert(_canonical(store.load_game({}, ADVENTURE, SLOT).progress_snapshot()) == _canonical(session.progress_snapshot()))
		assert(store.slot_token(ADVENTURE, SLOT) == token)
		print("Restart cycle: ", commands[index], " OK")
	assert(session.expedition.completed_count == 1 and session.expedition.next_raid_number == 2)
	var old_primary := FileAccess.get_file_as_string(store.slot_path(ADVENTURE, SLOT))
	var old_backup := FileAccess.get_file_as_string(store.slot_path(ADVENTURE, SLOT, ProgressSaveStore.BACKUP_FILE))
	_write(folder.path_join("expected.json"), _canonical(session.progress_snapshot()))
	if not _run_child(folder, "defeat"):
		quit(1)
		return
	store = _store(folder)
	assert(store.has_adventure_result(id) and not store.slot_occupied(ADVENTURE, SLOT))
	var record_path := store.adventure_result_path(id)
	var record_bytes := FileAccess.get_file_as_string(record_path)
	var record: Dictionary = JSON.parse_string(record_bytes)
	assert(record.completed_count == 1 and record.history.size() == 1 and record.gold == session.gold)
	_write(store.slot_path(ADVENTURE, SLOT), old_primary)
	_write(store.slot_path(ADVENTURE, SLOT, ProgressSaveStore.BACKUP_FILE), old_backup)
	assert(store.load_game({}, ADVENTURE, SLOT) == null and not store.slot_occupied(ADVENTURE, SLOT))
	assert(store.latest_slot_id({}, ADVENTURE) == 2)
	assert(store.save_game(GameSession.create_adventure(null, SEED_VALUE, "quiet_descent"), {}, SLOT))
	assert(store.load_game({}, ADVENTURE, SLOT).expedition.expedition_id != id)
	assert(FileAccess.get_file_as_string(record_path) == record_bytes)
	assert(store.slot_token(ADVENTURE, 2) == neighbor_token and store.slot_token(CAMPAIGN, SLOT) == campaign_token)
	print("Restart cycle: defeat, recovery, record and slot reuse OK")
	quit()


func _run_child(folder: String, command: String) -> bool:
	var output: Array = []
	var args := PackedStringArray(["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/test_progress_restart_cycle.gd", "--", "child", folder, command])
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var log := "".join(output)
	if code != 0 or log.contains("ERROR:"):
		push_error("Restart cycle %s: %s" % [command, log])
		return false
	return true


func _child(folder: String, command: String) -> bool:
	var store := _store(folder)
	var session := store.load_game({}, ADVENTURE, SLOT)
	assert(session != null, store.last_error)
	assert(_canonical(session.progress_snapshot()) == FileAccess.get_file_as_string(folder.path_join("expected.json")))
	session.enable_autosave(store, {}, true)
	var revision := session.expedition.revision
	match command:
		"hire":
			assert(session.party.is_empty() and session.gold == session.adventure_profile.starting_gold)
			assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
			assert(session.adventure_finish_hiring(revision))
		"offers":
			var request := session.expedition.offer_request()
			assert(not request.is_empty())
			assert(session.adventure_publish_offers(revision, _offers(session)))
		"select":
			assert(session.adventure_confirm_selection(revision, "restart_1_0"))
		"shop":
			var shop := session.expedition.shop_snapshot()
			assert(shop.initialized)
			var potion: Dictionary = shop.stock[0]
			assert(session._receive_item(potion.item_id, 1) == 1)
			session.gold -= shop.stock[0].price
			session.expedition._shop = ExpeditionShopState.after_purchase(shop, potion.id, 1)
			assert(session._receive_item("shield", 1, [5]) == 1)
			session.hero.health -= 4
			assert(session.checkpoint())
		"return":
			var offers := _canonical(session.expedition.offers())
			var shop := _canonical(session.expedition.shop_snapshot())
			var job := _canonical(session.expedition.generation_request())
			var party := _canonical(session.party_state_snapshot())
			assert(not session.adventure_back(revision, ExpeditionState.HIRE))
			assert(not session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
			assert(not session.adventure_confirm_selection(session.expedition.revision, "restart_1_0"))
			assert(_canonical(session.expedition.offers()) == offers and _canonical(session.expedition.shop_snapshot()) == shop)
			assert(_canonical(session.expedition.generation_request()) == job and _canonical(session.party_state_snapshot()) == party)
		"prepare":
			var pending := session.expedition.generation_request()
			assert(pending.job.status == ExpeditionPreparation.PENDING)
			var result := ExpeditionPreparation.compute(pending)
			assert(not result.is_empty())
			assert(session.adventure_publish_generation(revision, result))
		"enter":
			assert(session.expedition.generation_request().job.status == ExpeditionPreparation.READY)
			assert(session.adventure_begin_exploration(revision))
		"loot":
			var gold := session.gold
			assert(session.execute(GameAction.move(Vector2i.DOWN)).accepted)
			assert(session.gold == gold + 13)
			assert(session.execute(GameAction.move(Vector2i.UP)).accepted)
		"credit":
			var gold := session.gold
			assert(session.execute(GameAction.move(Vector2i.DOWN)).accepted and session.gold == gold)
			assert(session.execute(GameAction.move(Vector2i.UP)).accepted)
			assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.is_completed)
			assert(session.adventure_credit_exit(revision))
			assert(not session.adventure_credit_exit(revision))
		"next":
			assert(session.adventure_next_raid(revision))
		"defeat":
			assert(session.adventure_finish_hiring(revision))
			assert(session.adventure_publish_offers(session.expedition.revision, _offers(session)))
			assert(session.adventure_confirm_selection(session.expedition.revision, "restart_2_0"))
			assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
			assert(session.adventure_begin_exploration(session.expedition.revision))
			assert(session.flush_autosave())
			session.hero.health = 0
			session.record_casualties()
			assert(session.expedition.stage == ExpeditionState.RESULT)
			assert(session.checkpoint())
			return not store.slot_occupied(ADVENTURE, SLOT)
		_:
			return false
	return session.flush_autosave()
