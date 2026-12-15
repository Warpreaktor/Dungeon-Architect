extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _reload(session: GameSession, store: ProgressSaveStore) -> GameSession:
	assert(session.flush_autosave(), store.last_error)
	var snapshot := _canonical(session.progress_snapshot())
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and _canonical(restored.progress_snapshot()) == snapshot)
	restored.enable_autosave(store, {})
	return restored


func _reject(session: GameSession, store: ProgressSaveStore, id: String) -> void:
	var before := _canonical(session.progress_snapshot())
	var token := store.slot_token(PlaythroughCategory.ADVENTURE, 1)
	assert(not ExpeditionFlow.can_hire(session, session.expedition.revision, id))
	assert(not session.adventure_hire(session.expedition.revision, id))
	assert(not session.add_party_member(id))
	assert(_canonical(session.progress_snapshot()) == before)
	assert(store.slot_token(PlaythroughCategory.ADVENTURE, 1) == token)


func _hire(session: GameSession, store: ProgressSaveStore, id: String) -> GameSession:
	var gold := session.gold
	var price := session.adventure_profile.hire_price(id)
	var inventory := _canonical(session.party_state_snapshot().item_instances)
	var items := _canonical(session.carried_items)
	var existing: Array[String] = []
	for member in session.party:
		existing.append(_canonical(member.to_snapshot()))
	assert(session.adventure_hire(session.expedition.revision, id))
	assert(session.gold == gold - price and session.party.size() == existing.size() + 1)
	var newcomer: HeroState = session.party.back()
	var expected := HeroState.new(HeroCatalog.get_hero(id)).to_snapshot()
	expected.instance_id = newcomer.instance_id
	assert(_canonical(newcomer.to_snapshot()) == _canonical(expected))
	assert(newcomer.equipped_instance_ids.is_empty())
	for index in range(existing.size()):
		assert(_canonical(session.party[index].to_snapshot()) == existing[index])
	assert(_canonical(session.party_state_snapshot().item_instances) == inventory)
	assert(_canonical(session.carried_items) == items)
	_reject(session, store, id)
	return _reload(session, store)


func _begin_raid(session: GameSession, reward: int) -> void:
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var offers: Array[DungeonMap] = []
	for index in range(session.adventure_profile.offer_count):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var dungeon := DungeonMap.create_blank(size.x, size.y)
		dungeon.map_id = "hire_acceptance_%d_%d" % [session.expedition.next_raid_number, index]
		assert(dungeon.place_entity("player_spawn", 2, 2))
		assert(dungeon.place_entity("stairs_down", 3, 2))
		assert(dungeon.place_entity("chest", 2, 3))
		assert(dungeon.set_chest_contents(dungeon.entities_at(2, 3)[0].id, ["gold"], reward))
		offers.append(dungeon)
	assert(session.adventure_publish_offers(session.expedition.revision, offers))
	assert(session.adventure_confirm_selection(session.expedition.revision, offers[0].map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	session.defer_cell_arrival = false
	var before := session.gold
	assert(session.execute(GameAction.move(Vector2i.DOWN)).accepted)
	assert(session.gold == before + reward)
	assert(session.execute(GameAction.move(Vector2i.UP)).accepted)


func _credit(session: GameSession, store: ProgressSaveStore) -> GameSession:
	var count := session.expedition.completed_count
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.is_completed)
	assert(session.adventure_credit_exit(session.expedition.revision))
	session = _reload(session, store)
	assert(session.adventure_next_raid(session.expedition.revision))
	assert(session.expedition.completed_count == count + 1)
	assert(session.fallen_heroes.is_empty() and session.map_data == null)
	return _reload(session, store)


func _test_roster(order: Array[String], seed_value: int) -> void:
	var profile := AdventureProfile.default_profile()
	var category := PlaythroughCategory.ADVENTURE
	var store := ProgressSaveStore.new("user://hire_acceptance_%d" % seed_value)
	var session := GameSession.create_adventure(null, seed_value, "quiet_descent")
	var expedition_id := session.expedition.expedition_id
	assert(store.save_game(session, {}, 1))
	session.enable_autosave(store, {})
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	session = _reload(session, store)
	assert(session.party.is_empty() and session.gold == profile.starting_gold)
	session = _hire(session, store, order[0])
	for index in range(1, order.size()):
		_reject(session, store, order[index])
	var price_sum := 0
	for index in range(1, profile.max_party_size):
		price_sum += profile.hire_price(order[index])
	_begin_raid(session, price_sum + profile.hire_price(order[0]))
	for id in order:
		_reject(session, store, id)
	assert(session._receive_item("shield", 2, [3, 5]) == 2)
	assert(session._receive_item("potion", 2) == 2)
	session.hero.health -= 1
	session.hero.energy -= 1
	session.hero.bonus_action_slots += 1
	assert(session.checkpoint())
	session = _credit(session, store)
	for index in range(1, profile.max_party_size):
		session = _hire(session, store, order[index])
	assert(session.party.size() == profile.max_party_size)
	var duplicate := session.progress_snapshot()
	var other_id: String = duplicate.party.active_heroes[1].instance_id
	duplicate.party.active_heroes[1] = HeroState.new(HeroCatalog.get_hero(order[0])).to_snapshot()
	duplicate.party.active_heroes[1].instance_id = other_id
	assert(GameSession.from_progress_snapshot(duplicate, {}) == null)
	for id in order:
		_reject(session, store, id)
	var original := session.party[0]
	var old_id := original.instance_id
	var fallen_shield := session.equipment_instance_id("off_hand", original)
	var fallen_item := _canonical(session.item_instance(fallen_shield).to_dict())
	var bag_slot := session.inventory_slot_ids().find("shield")
	assert(bag_slot >= 0)
	var survivor := session.party[1]
	session.inventory_member = survivor
	assert(session.transfer_inventory_item("bag", bag_slot, "equipment", "off_hand"))
	var survivor_shield := session.equipment_instance_id("off_hand", survivor)
	var survivor_item := _canonical(session.item_instance(survivor_shield).to_dict())
	assert(survivor_shield != fallen_shield)
	_begin_raid(session, profile.hire_price(order[0]))
	var balance := session.gold
	original.health = 0
	assert(session.record_casualties() == [original])
	assert(session.record_casualties().is_empty())
	assert(session.gold == balance and session.party.size() == profile.max_party_size - 1)
	assert(session.fallen_heroes.size() == 1 and session.hero == survivor)
	var corpse := session.ground_container_at(session.player_pos)
	assert(corpse.fallen_instance_id == old_id and _canonical(corpse.loot[0].instances[0]) == fallen_item)
	assert(session.item_instance(fallen_shield) == null)
	assert(session.take_ground_loot(corpse.id, 0) == 1)
	assert(session.inventory_instance_id(session.inventory_slot_ids().find("shield")) == fallen_shield)
	assert(_canonical(session.item_instance(fallen_shield).to_dict()) == fallen_item)
	assert(_canonical(session.item_instance(survivor_shield).to_dict()) == survivor_item)
	_reject(session, store, order[0])
	assert(session.checkpoint())
	session = _reload(session, store)
	session.defer_cell_arrival = false
	session = _credit(session, store)
	assert(session.expedition.completed_count == 2)
	assert(session.gold == balance and session.party.size() == profile.max_party_size - 1)
	assert(_canonical(session.item_instance(fallen_shield).to_dict()) == fallen_item)
	assert(_canonical(session.item_instance(survivor_shield).to_dict()) == survivor_item)
	session = _hire(session, store, order[0])
	assert(session.party.back().instance_id != old_id and session.party.size() == profile.max_party_size)
	assert(session.expedition.expedition_id == expedition_id and session.expedition.random.seed == seed_value)
	_begin_raid(session, 1)
	var all_members := session.party.duplicate()
	for member in all_members:
		member.health = 0
	assert(session.record_casualties() == all_members)
	assert(session.is_party_defeated() and session.party.is_empty())
	assert(session.expedition.stage == ExpeditionState.RESULT)
	for id in order:
		_reject(session, store, id)
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(not session.adventure_next_raid(session.expedition.revision))
	assert(session.checkpoint())
	assert(store.has_adventure_result(expedition_id))
	assert(not store.slot_occupied(category, 1) and store.load_game({}, category, 1) == null)


func _test_full_bag() -> void:
	var ids := HeroCatalog.list_ids()
	var store := ProgressSaveStore.new("user://hire_acceptance_full_bag")
	var session := GameSession.create_adventure(null, 18359, "quiet_descent")
	assert(store.save_game(session, {}, 1))
	session.enable_autosave(store, {})
	session = _hire(session, store, ids[0])
	_begin_raid(session, session.adventure_profile.hire_price(ids[1]))
	session = _credit(session, store)
	session = _hire(session, store, ids[1])
	_begin_raid(session, session.adventure_profile.hire_price(ids[0]))
	assert(session._receive_item("shield", 1, [5]) == 1)
	assert(session._receive_item("sword", GameSession.INVENTORY_SLOT_COUNT + 1) == GameSession.INVENTORY_SLOT_COUNT + 1)
	assert(not session.inventory_slot_ids().has(""))
	var lost: Dictionary[String, String] = {}
	for slot in ["main_hand", "off_hand"]:
		var instance_id := session.equipment_instance_id(slot, session.hero)
		lost[instance_id] = _canonical(session.item_instance(instance_id).to_dict())
	var fallen_id := session.hero.instance_id
	assert(session.checkpoint())
	session.hero.health = 0
	assert(session.record_casualties().size() == 1)
	assert(session.gold >= session.adventure_profile.hire_price(ids[0]))
	var ground := session.ground_container_at(session.player_pos)
	assert(ground.loot.size() == lost.size())
	for entry: Dictionary in ground.loot:
		assert(entry.instances.size() == 1)
		var instance: Dictionary = entry.instances[0]
		assert(lost[instance.instance_id] == _canonical(instance))
		assert(session.item_instance(instance.instance_id) == null)
	assert(session.checkpoint())
	session = _reload(session, store)
	session.defer_cell_arrival = false
	for index in range(lost.size()):
		ground = session.ground_container_at(session.player_pos)
		assert(session.take_ground_loot(ground.id, 0) == 1)
	assert(session.ground_container_at(session.player_pos).is_empty())
	for instance_id in lost:
		assert(_canonical(session.item_instance(instance_id).to_dict()) == lost[instance_id])
	assert(session.checkpoint())
	session = _credit(session, store)
	session = _hire(session, store, ids[0])
	assert(session.party.back().instance_id != fallen_id)
	assert(not session.inventory_slot_ids().has(""))
	for instance_id in lost:
		assert(_canonical(session.item_instance(instance_id).to_dict()) == lost[instance_id])


func _run() -> void:
	var ids := HeroCatalog.list_ids()
	assert(ids.size() >= AdventureProfile.default_profile().max_party_size)
	for index in range(ids.size()):
		var order: Array[String] = ids.duplicate()
		for offset in range(index):
			order.append(order.pop_front())
		_test_roster(order, 18350 + index)
	_test_full_bag()
	print("Adventure hire acceptance: all initial heroes, full rosters, two credited raids, item identity, paid replacements and terminal defeat OK")
	quit()
