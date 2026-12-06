extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_default_budget_and_save()
	_test_resource_prices_and_limits()
	_test_mode_and_stage_guards()
	_test_async_checkpoint()
	_test_reversible_hires()
	print("Adventure hiring: shared wallet, atomic guards, equipment and autosave OK")
	quit()


func _reject(session: GameSession, revision: int, id: String) -> void:
	var before := session.progress_snapshot()
	assert(not before.is_empty())
	assert(not session.adventure_hire(revision, id))
	assert(session.progress_snapshot() == before)


func _test_default_budget_and_save() -> void:
	var ids := HeroCatalog.list_ids()
	var store := ProgressSaveStore.new("user://hire_transaction")
	var session := GameSession.create_adventure(null, 42, "quiet_descent")
	var category := PlaythroughCategory.ADVENTURE
	assert(session.gold == 150 and session.party.is_empty())
	assert(store.save_game(session, {}, 1), store.last_error)
	session.enable_autosave(store, {})
	var revision := session.expedition.revision
	var original_token := store.slot_token(category, 1)
	_reject(session, revision + 1, ids[0])
	_reject(session, revision, "unknown_hero")
	assert(store.slot_token(category, 1) == original_token)
	assert(session.adventure_hire(revision, ids[0]))
	assert(session.gold == 50 and session.party.size() == 1)
	var first_id := session.hero.instance_id
	assert(session.hero.health == session.hero.max_health)
	assert(session.hero.equipped_instance_ids.is_empty() and session.carried_items.is_empty())
	var saved := store.load_game({}, category, 1)
	assert(saved != null and saved.gold == 50 and saved.hero.instance_id == first_id)
	assert(saved.party_state_snapshot() == session.party_state_snapshot())
	assert(store.slot_token(category, 1) != original_token)
	var token := store.slot_token(category, 1)
	_reject(session, revision, ids[0])
	_reject(session, revision, ids[1])
	assert(not session.add_party_member(ids[1]))
	assert(store.slot_token(category, 1) == token)
	session = saved
	session.enable_autosave(store, {})
	assert(session._receive_item("gold", 50) == 50)
	assert(session._receive_item("sword", 1) == 1)
	var inventory := session.inventory_slot_ids().duplicate()
	session.hero.health -= 1
	var health := session.hero.health
	assert(session.adventure_hire(session.expedition.revision, ids[1]))
	assert(session.gold == 0 and session.party.size() == 2)
	assert(session.hero.instance_id == first_id and session.hero.health == health)
	assert(session.party[1].instance_id != first_id and session.party[1].equipped_instance_ids.is_empty())
	assert(session.inventory_slot_ids() == inventory)
	saved = store.load_game({}, category, 1)
	assert(saved != null and saved.party_state_snapshot() == session.party_state_snapshot())
	assert(saved.expedition.stage == ExpeditionState.HIRE)
	_reject(saved, saved.expedition.revision, ids[1])
	assert(saved.expedition.random.state == session.expedition.random.state)


func _test_resource_prices_and_limits() -> void:
	var ids := HeroCatalog.list_ids()
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.starting_gold = 250
	profile.max_party_size = 2
	profile.default_hire_price = 73
	profile.hero_hire_prices = {}
	profile.hero_hire_prices[ids[0]] = 0
	profile.hero_hire_prices[ids[1]] = 125
	profile.unavailable_hero_ids = [ids[2]]
	var session := GameSession.create_adventure(profile, 77, "quiet_descent")
	assert(session != null)
	var revision := session.expedition.revision
	_reject(session, revision, ids[2])
	assert(session.adventure_hire(revision, ids[0]))
	assert(session.gold == 250)
	_reject(session, revision, ids[0])
	assert(session.adventure_hire(revision, ids[1]))
	assert(session.gold == 125 and session.party.size() == 2)
	_reject(session, revision, ids[3])
	assert(not session.add_party_member(ids[3]))


func _test_mode_and_stage_guards() -> void:
	var ids := HeroCatalog.list_ids()
	var session := GameSession.create_adventure(null, 99, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, ids[0]))
	assert(session._receive_item("gold", 150) == 150)
	var old_revision := session.expedition.revision
	assert(session.adventure_finish_hiring(old_revision))
	_reject(session, session.expedition.revision, ids[1])
	assert(not session.add_party_member(ids[1]))
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	_reject(session, old_revision, ids[1])
	_reject(session, session.expedition.revision, ids[1])
	assert(session.gold == 200 and session.party.size() == 1)
	var map_ref := DungeonMap.create_blank(8, 8)
	assert(map_ref.place_entity("player_spawn", 2, 2))
	var campaign := GameSession.start_for(map_ref, ids[0])
	assert(not campaign.adventure_hire(0, ids[1]))
	assert(campaign.add_party_member(ids[1]) and campaign.gold == 0)


func _test_async_checkpoint() -> void:
	var store := ProgressSaveStore.new("user://hire_async")
	var session := GameSession.create_adventure(null, 10, "quiet_descent")
	assert(store.save_game(session, {}, 1))
	session.enable_autosave(store, {}, true)
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.flush_autosave())
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and restored.gold == 50 and restored.party.size() == 1)
	assert(restored.hero.instance_id == session.hero.instance_id)


func _test_reversible_hires() -> void:
	var ids := HeroCatalog.list_ids()
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.starting_gold = 210
	profile.hero_hire_prices = {ids[0]: 42, ids[1]: 73}
	var session := GameSession.create_adventure(profile, 42, "quiet_descent")
	var revision := session.expedition.revision
	assert(session.adventure_hire(revision, ids[0]))
	assert(session.adventure_hire(revision, ids[1]))
	var first := session.hero
	var second := session.party[1]
	session.inventory_member = first
	assert(not session.adventure_cancel_hire(revision + 1, ids[0]))
	profile.hero_hire_prices[ids[0]] = 99
	assert(session.adventure_cancel_hire(revision, ids[0]))
	assert(session.gold == 137 and session.hero == second and session.inventory_member == second)
	assert(not session.adventure_cancel_hire(revision, ids[0]))
	assert(session.adventure_cancel_hire(revision, ids[1]))
	assert(session.gold == 210 and session.party.is_empty() and session.hero == null and session.inventory_member == null)
	assert(not session.adventure_finish_hiring(revision))
	assert(session.adventure_hire(revision, ids[0]))
	assert(session.hero.instance_id != first.instance_id)
	assert(session.adventure_finish_hiring(revision))
	assert(session.expedition._pending_hires.is_empty())
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(not session.adventure_cancel_hire(session.expedition.revision, ids[0]))
	assert(not session.adventure_hire(session.expedition.revision, ids[1]))
	assert(not session.adventure_cancel_hire(session.expedition.revision, ids[1]))
	assert(session.gold == 111 and session.party.size() == 1)
	var old_return := session.progress_snapshot()
	old_return.expedition.stage = ExpeditionState.HIRE
	var locked := GameSession.from_progress_snapshot(old_return, {})
	assert(locked != null and locked.expedition.stage == ExpeditionState.OFFERS)
	assert(locked.gold == session.gold and locked.hero.instance_id == session.hero.instance_id)
	assert(not locked.adventure_hire(locked.expedition.revision, ids[1]))

	var store := ProgressSaveStore.new("user://hire_refund_%d" % Time.get_ticks_usec())
	var saved := GameSession.create_adventure(null, 22, "quiet_descent")
	assert(store.save_game(saved, {}, 1))
	saved.enable_autosave(store, {})
	assert(saved.adventure_hire(saved.expedition.revision, ids[0]))
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and restored.adventure_cancel_hire(restored.expedition.revision, ids[0]))
	assert(restored.gold == restored.adventure_profile.starting_gold and restored.party.is_empty())
	var legacy := saved.progress_snapshot()
	legacy.expedition.erase("pending_hires")
	restored = GameSession.from_progress_snapshot(legacy, {})
	assert(restored != null and restored.adventure_cancel_hire(restored.expedition.revision, ids[0]))
	var corrupted := saved.progress_snapshot()
	corrupted.expedition.pending_hires[PlaythroughIdentity.create("hero_")] = 100
	assert(GameSession.from_progress_snapshot(corrupted, {}) == null)
	assert(saved.adventure_cancel_hire(saved.expedition.revision, ids[0]))
	assert(saved.flush_autosave())
	restored = store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and restored.gold == restored.adventure_profile.starting_gold and restored.party.is_empty())
