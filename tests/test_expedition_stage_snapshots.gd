extends SceneTree

var _store: ProgressSaveStore


func _initialize() -> void:
	call_deferred("_run")


func _canonical(data: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true)


func _roundtrip(session: GameSession) -> GameSession:
	var before := _canonical(session.progress_snapshot())
	assert(before != "{}")
	assert(_store.save_game(session, {}, 1), _store.last_error)
	var restored := _store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null, _store.last_error)
	assert(_canonical(restored.progress_snapshot()) == before)
	return restored


func _blank(id: String) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var map_ref := DungeonMap.create_blank(size.x, size.y)
	map_ref.map_id = id
	assert(map_ref.place_entity("player_spawn", 2, 2))
	assert(map_ref.place_entity("stairs_down", 3, 2))
	return map_ref


func _generated_map() -> DungeonMap:
	var parameters: DungeonGenerationParameters = DungeonGenerationParameters.prepare(AdventureProfile.default_profile().size_profile.minimum_size, DungeonGenerationCatalog.DEFAULT_PROFILE_ID, 317).parameters
	var generated := DungeonGenerationService.generate(parameters)
	assert(generated.ok)
	var map_ref: DungeonMap = generated.draft.map_data
	map_ref.map_id = "stage_generated"
	var population := DungeonPopulationParameters.prepare("rustles", {"density": 1.0, "max_monsters": 2, "monster_weights": {"skeleton": 1.0}})
	assert(population.ok and map_ref.set_random_population_configuration(true, population.parameters))
	var treasure := DungeonTreasureParameters.prepare("treasury", {"source_density": 0.15, "max_sources": 5, "budget_multiplier": 8.0})
	assert(treasure.ok and map_ref.set_random_treasure_configuration(true, treasure.parameters, "uniform", ["chest"]))
	var traps := DungeonTrapParameters.prepare("sapper_nightmare", {"density": 1.0, "danger_budget_multiplier": 5.0, "max_traps": 16})
	assert(traps.ok and map_ref.set_random_trap_configuration(true, traps.parameters))
	return map_ref


func _legacy_restore(session: GameSession) -> GameSession:
	var old := session.progress_snapshot()
	for field in ["offer_request", "generation", "shop"]:
		old.expedition.erase(field)
	var restored := GameSession.from_progress_snapshot(old, {})
	assert(restored != null)
	return restored


func _run() -> void:
	var directory := "user://stage_snapshots_%d" % Time.get_ticks_usec()
	_store = ProgressSaveStore.new(directory.path_join("saves"), directory.path_join("campaigns"))
	var session := GameSession.create_adventure(null, 42, "inferno")
	session = _roundtrip(session)
	assert(session.party.is_empty() and session.gold == session.adventure_profile.starting_gold)
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	var profile := session.adventure_profile.duplicate() as AdventureProfile
	profile.size_profile = profile.size_profile.duplicate() as AdventureSizeProfile
	session.adventure_profile = profile
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var offer_request := session.expedition.offer_request()
	session = _roundtrip(session)
	assert(_canonical(session.expedition.offer_request()) == _canonical(offer_request))
	assert(_legacy_restore(session).expedition.offer_request().seed == offer_request.seed)
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(_canonical(session.expedition.offer_request()) == _canonical(offer_request))
	var map_ref := _generated_map()
	var maps: Array[DungeonMap] = [map_ref, _blank("stage_b"), _blank("stage_c")]
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	session = _roundtrip(session)
	var offers := _canonical(session.expedition.offers())
	assert(session.adventure_confirm_selection(session.expedition.revision, map_ref.map_id))
	var pending := session.expedition.generation_request()
	var old := _legacy_restore(session)
	assert(old.expedition.generation_request().job.status == ExpeditionPreparation.PENDING)
	assert(old.expedition.generation_request().job.seed == pending.job.seed)
	var shop := session.expedition.shop_snapshot()
	assert(shop.initialized and not session.adventure_ensure_shop(session.expedition.revision))
	var potion: Dictionary = shop.stock[0]
	assert(ExpeditionShopState.after_purchase(shop, potion.id, potion.remaining + 1).is_empty())
	var price: int = potion.price
	potion.price = 1
	assert(session.expedition.shop_snapshot().stock[0].price == price)
	shop = session.expedition.shop_snapshot()
	assert(session._receive_item(potion.item_id, 1) == 1)
	session.gold -= price
	session.expedition._shop = ExpeditionShopState.after_purchase(shop, potion.id, 1)
	session.hero.health -= 4
	assert(session.execute(GameAction.use_item(potion.item_id, session.hero, session.inventory_slot_ids().find(potion.item_id))).accepted)
	assert(session._receive_item("armor_reinforced_leather", 1, [5]) == 1)
	var armor_index := session.inventory_slot_ids().find("armor_reinforced_leather")
	if armor_index >= 0:
		var id := session.inventory_instance_id(armor_index)
		session.repair_item_durability(id)
	var current_party := _canonical(session.party_state_snapshot())
	var expected_shop := _canonical(session.expedition.shop_snapshot())
	var untouched := _canonical(pending)
	session = _roundtrip(session)
	assert(_canonical(session.party_state_snapshot()) == current_party)
	assert(_canonical(session.expedition.shop_snapshot()) == expected_shop)
	assert(_canonical(session.expedition.generation_request()) == untouched)
	var cancel := GenerationCancellation.new()
	cancel.cancel()
	assert(ExpeditionPreparation.compute(pending, cancel).is_empty())
	var computed := ExpeditionPreparation.compute(pending)
	assert(not computed.is_empty())
	assert(not computed.content.population.instances.is_empty() and not computed.content.rewards.instances.is_empty())
	assert(not computed.content.traps.instances.is_empty())
	assert(_canonical(ExpeditionPreparation.compute(session.expedition.generation_request())) == _canonical(computed))
	var foreign := computed.duplicate(true)
	foreign.input_signature = "foreign"
	assert(not session.adventure_publish_generation(session.expedition.revision, foreign))
	assert(session.adventure_publish_generation(session.expedition.revision, computed))
	assert(not session.adventure_publish_generation(session.expedition.revision, computed))
	session = _roundtrip(session)
	assert(session.expedition.generation_request().job.status == ExpeditionPreparation.READY)
	var old_return := session.progress_snapshot()
	old_return.expedition.stage = ExpeditionState.HIRE
	var locked := GameSession.from_progress_snapshot(old_return, {})
	assert(locked != null and locked.expedition.stage == ExpeditionState.PREPARATION)
	assert(_canonical(locked.party_state_snapshot()) == current_party)
	assert(_canonical(locked.expedition.shop_snapshot()) == expected_shop)
	assert(_canonical(locked.expedition.generation_request().job.result) == _canonical(computed.content))
	var revision := session.expedition.revision
	assert(not session.adventure_back(revision, ExpeditionState.SELECTION))
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(not session.adventure_confirm_selection(session.expedition.revision, map_ref.map_id))
	assert(_canonical(session.expedition.generation_request().job.result) == _canonical(computed.content))
	assert(_canonical(session.expedition.shop_snapshot()) == expected_shop and _canonical(session.expedition.offers()) == offers)
	var invalid := session.progress_snapshot()
	invalid.expedition.generation.result.population.instances.clear()
	invalid.expedition.generation.status = ExpeditionPreparation.PENDING
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = session.progress_snapshot()
	invalid.expedition.shop.stock[0].remaining = -1
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = session.progress_snapshot()
	invalid.expedition.generation.seed = "43"
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = session.progress_snapshot()
	invalid.expedition.generation.result.population.seed = "43"
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = session.progress_snapshot()
	invalid.expedition.generation.clear()
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = session.progress_snapshot()
	invalid.expedition.selected_map.name = "other"
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.expedition.generation_request().is_empty())
	assert(_canonical(session.population_instances(map_ref.map_id)) == _canonical(computed.content.population.instances))
	assert(_canonical(session.generated_reward_instances(map_ref.map_id)) == _canonical(computed.content.rewards.instances))
	assert(_canonical(DungeonTrapSessionLayout.encode(session.generated_trap_layout(map_ref.map_id))) == _canonical(computed.content.traps))
	session = _roundtrip(session)
	assert(session.can_open_game_screen() and _canonical(session.expedition.shop_snapshot()) == expected_shop)
	assert(_legacy_restore(session).can_open_game_screen())
	_test_changed_selection()
	print("Expedition intermediate snapshots OK")
	quit()


func _test_changed_selection() -> void:
	var session := GameSession.create_adventure(null, 81, "inferno")
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	assert(session.adventure_publish_offers(session.expedition.revision, [_blank("a"), _blank("b"), _blank("c")]))
	assert(session.adventure_confirm_selection(session.expedition.revision, "a"))
	var original_shop := session.expedition.shop_snapshot()
	assert(original_shop.initialized)
	var old_result := ExpeditionPreparation.compute(session.expedition.generation_request())
	var old_id: String = old_result.job_id
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_confirm_selection(session.expedition.revision, "b", "quiet_descent"))
	assert(not session.adventure_confirm_selection(session.expedition.revision, "b"))
	assert(session.expedition.generation_request().job.id == old_id)
	assert(session.adventure_publish_generation(session.expedition.revision, old_result))
	assert(session.expedition.shop_snapshot() == original_shop)
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.move_by(1, 0) and session.is_completed)
	assert(session.adventure_credit_exit(session.expedition.revision))
	var saved := GameSession.from_progress_snapshot(session.progress_snapshot(), {})
	assert(saved != null and saved.expedition.is_compact_credit() and not saved.expedition.shop_snapshot().initialized)
	var seed := saved.expedition.shop_seed()
	assert(saved.adventure_next_raid(saved.expedition.revision))
	assert(not saved.expedition.shop_snapshot().initialized and saved.expedition.shop_seed() != seed)
	assert(saved.expedition.generation_request().is_empty() and saved.expedition.offer_request().is_empty())
