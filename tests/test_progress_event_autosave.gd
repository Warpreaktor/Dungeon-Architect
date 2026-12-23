extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _map(id: String) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var map_ref := DungeonMap.create_blank(size.x, size.y)
	map_ref.map_id = id
	assert(map_ref.place_entity("player_spawn", 2, 2))
	return map_ref


func _resume(store: ProgressSaveStore, maps: Dictionary, category: String = PlaythroughCategory.CAMPAIGN) -> GameSession:
	var restored := store.load_game(maps, category, 1)
	assert(restored != null, store.last_error)
	if restored != null:
		restored.enable_autosave(store, maps)
	return restored


func _run() -> void:
	_test_campaign()
	_test_adventure()
	_test_casualty()
	_test_trap(false)
	_test_trap(true)
	print("Event autosave: chest, choice, combat and expedition transitions OK")
	quit()


func _test_campaign() -> void:
	var map_ref := _map("checkpoint_campaign")
	assert(map_ref.place_entity("chest", 2, 3))
	var chest: Dictionary = map_ref.entities_at(2, 3)[0]
	assert(map_ref.set_chest_contents(chest.id, ["gold"], 13))
	assert(map_ref.place_entity("portal_local", 3, 2, {"color": "blue"}))
	assert(map_ref.place_entity("portal_local", 6, 6, {"color": "blue"}))
	assert(map_ref.place_entity("monster", 4, 2, {"monster_id": "skeleton"}))
	var monster: Dictionary = map_ref.entities_at(4, 2)[0]
	assert(map_ref.set_monster_loot(monster.id, ["gold"], 17, false))
	var maps := {map_ref.map_id: map_ref}
	var store := ProgressSaveStore.new("user://event_campaign", "user://event_campaign_defs")
	var session := GameSession.start_for_party(map_ref, HeroCatalog.list_ids().slice(0, 2))
	assert(session._receive_item("sword", 1) == 1)
	assert(session._receive_item("potion", 2) == 2)
	session.hero.agility = 100
	session.hero.strength = 5
	assert(store.save_game(session, maps), store.last_error)
	session.enable_autosave(store, maps)
	session.defer_cell_arrival = true
	assert(session.execute(GameAction.move(Vector2i.DOWN)).accepted)
	assert(session.has_pending_arrival())
	assert(_resume(store, maps).gold == 0)
	assert(GameActionResolver.complete_arrival(session).accepted)
	session = _resume(store, maps)
	assert(session.gold == 13 and session.opened_chests.has(chest.id))
	assert(session.execute(GameAction.move(Vector2i.UP)).accepted)
	assert(session.execute(GameAction.move(Vector2i.DOWN)).accepted)
	assert(session.gold == 13)
	assert(session.execute(GameAction.move(Vector2i.UP)).accepted)
	var portal := session.execute(GameAction.move(Vector2i.RIGHT))
	assert(portal.status == GameActionResult.Status.AWAITING_INPUT)
	session = _resume(store, maps)
	assert(session.pending_interaction != null and session.pending_interaction.id == portal.interaction_id)
	assert(session.execute(GameAction.choose(portal.interaction_id, "cancel")).accepted)
	session = _resume(store, maps)
	assert(session.pending_interaction == null and not session.execute(GameAction.choose(portal.interaction_id, "cancel")).accepted)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).status == GameActionResult.Status.BATTLE_STARTED)
	session = _resume(store, maps)
	assert(session.active_combat != null)
	assert(session.execute(GameAction.new(GameAction.Kind.BATTLE_PREPARE)).accepted)
	var finished := false
	for index in range(120):
		var next := session.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT))
		if next.battle_finished:
			finished = true
			break
		var saved := _resume(store, maps)
		var state := session.active_combat.battle_state
		var copy := saved.active_combat.battle_state
		assert(state.rng.state == copy.rng.state and state.round_cursor == copy.round_cursor and state._prepared_turn_actor == copy._prepared_turn_actor)
		assert(BattleCheckpoint.encode(session.active_combat) == BattleCheckpoint.encode(saved.active_combat))
		var actor := state.get_participant(next.battle_next_actor)
		var action := GameAction.battle_turn("", "")
		if next.battle_next_actor in state.hero_ids():
			for id in AbilityCatalog.round_hero_ability_ids(actor):
				var ability := AbilityCatalog.get_ability(id)
				if AbilityCatalog.round_hero_unavailable_reason(actor, id).is_empty() and ability.category == AbilityDefinition.Category.ATTACK and state.create_context().target_ids(next.battle_next_actor, ability).has("enemy"):
					action = GameAction.battle_turn("enemy", id)
					break
		var expected := session.execute(action)
		var actual := saved.execute(action)
		assert(expected.accepted and actual.accepted)
		assert(expected.battle_result == actual.battle_result)
		assert(session.party_state_snapshot() == saved.party_state_snapshot())
		session = _resume(store, maps)
		if actual.battle_finished:
			finished = true
			break
	assert(finished and session.active_combat == null and session.removed_entities.has(monster.id))
	assert(session.gold == 30 and session.loot_victories == 1)
	assert(not session.execute(GameAction.battle_turn("enemy", "basic_strike")).accepted)
	assert(_resume(store, maps).gold == 30)


func _test_adventure() -> void:
	var store := ProgressSaveStore.new("user://event_adventure", "user://event_adventure_defs")
	var session := GameSession.create_adventure(null, 412, "quiet_descent")
	assert(store.save_game(session, {}, 1))
	session.enable_autosave(store, {})
	assert(session.add_party_member(HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	session = _resume(store, {}, PlaythroughCategory.ADVENTURE)
	assert(session.expedition.stage == ExpeditionState.OFFERS and session.gold == 50)
	var maps: Array[DungeonMap] = [_map("checkpoint_a"), _map("checkpoint_b"), _map("checkpoint_c")]
	for map_ref in maps:
		assert(map_ref.place_entity("stairs_down", 3, 2))
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	session = _resume(store, {}, PlaythroughCategory.ADVENTURE)
	assert(session.expedition.stage == ExpeditionState.PREPARATION)
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	session = _resume(store, {}, PlaythroughCategory.ADVENTURE)
	assert(session.expedition.stage == ExpeditionState.EXPLORATION)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.is_completed)
	session = _resume(store, {}, PlaythroughCategory.ADVENTURE)
	assert(session.is_completed)
	assert(session.adventure_credit_exit(session.expedition.revision))
	session = _resume(store, {}, PlaythroughCategory.ADVENTURE)
	assert(session.expedition.stage == ExpeditionState.CREDIT and session.expedition.completed_count == 1)
	assert(session.adventure_next_raid(session.expedition.revision))
	session = _resume(store, {}, PlaythroughCategory.ADVENTURE)
	assert(session.expedition.stage == ExpeditionState.HIRE and session.expedition.completed_count == 1)


func _test_casualty() -> void:
	var map_ref := _map("checkpoint_casualty")
	assert(map_ref.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var maps := {map_ref.map_id: map_ref}
	var store := ProgressSaveStore.new("user://event_casualty", "user://event_casualty_defs")
	var session := GameSession.start_for_party(map_ref, HeroCatalog.list_ids().slice(0, 2))
	session.party[1].agility = 100
	assert(store.save_game(session, maps))
	session.enable_autosave(store, maps)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).status == GameActionResult.Status.BATTLE_STARTED)
	assert(session.execute(GameAction.new(GameAction.Kind.BATTLE_PREPARE)).accepted)
	var state := session.active_combat.battle_state
	state.get_hero().receive_damage(100000, 1.0)
	session.active_combat.sync_hero_results()
	assert(session.party[0].health == 0 and session.party[1].health > 0)
	assert(session.checkpoint())
	var saved := _resume(store, maps)
	assert(saved.party[0].health == 0 and saved.party[1].health > 0)
	assert(BattleCheckpoint.encode(saved.active_combat) == BattleCheckpoint.encode(session.active_combat))
	var next := saved.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT))
	assert(next.accepted and next.battle_next_actor == "hero_2")
	saved = _resume(store, maps)
	var before := saved.active_combat.battle_state.round_turn_count
	var view := load("res://scenes/ui/battle/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.begin(saved.active_combat, saved.hero, saved)
	view._continue_round()
	assert(saved.active_combat.battle_state.round_turn_count == before)
	assert(view._round_next_actor() == "hero_2")
	view.free()


func _test_trap(critical_failure: bool) -> void:
	var suffix := "failure" if critical_failure else "success"
	var map_ref := _map("checkpoint_trap_" + suffix)
	assert(map_ref.place_entity("trap", 3, 2, {"trap_id": "spikes", "hidden": false}))
	var entity: Dictionary = map_ref.entities_at(3, 2)[0]
	var trap := TrapCatalog.from_entity(entity)
	var maps := {map_ref.map_id: map_ref}
	var store := ProgressSaveStore.new("user://event_trap_" + suffix, "user://event_trap_defs_" + suffix)
	var session := GameSession.start_for_party(map_ref, HeroCatalog.list_ids().slice(0, 2))
	session.party[1].agility = trap.disarm_difficulty + trap.check_die_sides
	var probe := RandomNumberGenerator.new()
	for seed_value in range(1000):
		probe.seed = seed_value
		var roll := probe.randi_range(1, trap.check_die_sides)
		if (roll == 1) == critical_failure:
			session.trap_random.seed = seed_value
			break
	var legacy := session.progress_snapshot()
	legacy.version = ProgressSnapshotCodec.EXPEDITION_FORMAT_VERSION
	legacy.erase("action_state")
	assert(GameSession.from_progress_snapshot(legacy, maps) != null)
	assert(store.save_game(session, maps))
	session.enable_autosave(store, maps)
	var choice := session.execute(GameAction.move(Vector2i.RIGHT))
	assert(choice.status == GameActionResult.Status.AWAITING_INPUT)
	var seed_state := session.trap_random.state
	session = _resume(store, maps)
	assert(session.trap_random.state == seed_state)
	assert(session.pending_interaction.id == choice.interaction_id and session.pending_interaction.actors.size() == 2)
	var result := session.execute(GameAction.choose(choice.interaction_id, "disarm", 1))
	assert(result.accepted)
	var after := session.trap_random.state
	assert(session.party[1].overworld_statuses.has("bleeding") == critical_failure)
	var party: Variant = JSON.parse_string(JSON.stringify(session.party_state_snapshot()))
	session = _resume(store, maps)
	assert(session.pending_interaction == null and session.trap_random.state == after)
	assert(JSON.parse_string(JSON.stringify(session.party_state_snapshot())) == party)
	assert(not session.execute(GameAction.choose(choice.interaction_id, "disarm", 1)).accepted)
	assert(session.trap_random.state == after)
