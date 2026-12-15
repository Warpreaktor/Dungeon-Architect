extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _roundtrip(session: GameSession) -> GameSession:
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), {})
	assert(restored != null and _canonical(restored.progress_snapshot()) == _canonical(snapshot))
	return restored


func _start_raid(session: GameSession, with_contents: bool) -> void:
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(session.adventure_profile.offer_count):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var dungeon := DungeonMap.create_blank(size.x, size.y)
		dungeon.map_id = "statistics_%d_%d" % [session.expedition.next_raid_number, index]
		assert(dungeon.place_entity("player_spawn", 2, 2))
		assert(dungeon.place_entity("stairs_down", 3, 2))
		if with_contents:
			assert(dungeon.place_entity("chest", 2, 3, {}, "test_chest"))
			assert(dungeon.set_chest_contents("test_chest", ["gold"], 23))
			assert(dungeon.place_entity("monster", 6, 3, {"monster_id": "skeleton"}, "test_enemy"))
		maps.append(dungeon)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	session.defer_cell_arrival = false


func _check_event_attribution() -> void:
	var heroes: Array[HeroState] = [HeroState.new(HeroCatalog.get_hero(HeroCatalog.list_ids()[0])), HeroState.new(HeroCatalog.get_hero(HeroCatalog.list_ids()[1]))]
	var monsters: Array[MonsterDefinition] = [MonsterCatalog.get_monster("skeleton")]
	var combat := CombatSession.for_encounter(monsters, heroes[0], 991, heroes)
	var state := combat.battle_state
	var data := AdventureRaidStatistics.begin("event_test", heroes, 0)
	var actor := state.get_participant("hero")
	var target := state.get_participant("hero_2")
	var enemy := state.get_enemy()
	# Actual damage, not the overkill amount; an evaded attack and a block are independent counters.
	target.block_armor = 4
	var hit := AbilityExecutor.apply_damage(enemy, target, 4, "", null, 0.0, 0, AbilityDefinition.DamageDelivery.MELEE, false)
	state.events.append(hit)
	assert(hit.block_absorbed > 0)
	target.statuses["test_dodge"] = {"stat": AbilityEffectDefinition.Stat.DODGE_PERCENT, "modifier": 100, "stacks": 1}
	var dodge := AbilityExecutor.apply_damage(enemy, target, 10, "", state.rng, 0.0, -100, AbilityDefinition.DamageDelivery.MELEE, true)
	state.events.append(dodge)
	assert(dodge.dodged)
	var effect := AbilityEffectDefinition.new()
	effect.kind = AbilityEffectDefinition.Kind.APPLY_STATUS
	effect.status_id = "test_bleeding"
	effect.status_clock = AbilityEffectDefinition.Clock.OWNER_PHASE
	effect.duration_ticks = 3
	effect.tick_damage = 4
	effect.stack_policy = AbilityEffectDefinition.Stack.ADD
	effect.max_stacks = 2
	enemy.health = 6
	enemy.apply_status(effect, 0, actor.participant_id)
	enemy.apply_status(effect, 0, target.participant_id)
	state.events.append_array(enemy.owner_phase_status_damage_events(enemy.participant_id))
	assert(enemy.health == 0)
	AdventureRaidStatistics.record_battle(data, combat)
	assert(data.monsters_defeated == 1)
	assert(data.heroes[heroes[0].instance_id].damage_dealt == 4)
	assert(data.heroes[heroes[1].instance_id].damage_dealt == 2)
	assert(data.heroes[heroes[1].instance_id].kills == 1)
	assert(data.heroes[heroes[1].instance_id].dodges == 1)
	assert(data.heroes[heroes[1].instance_id].block_absorbed == hit.block_absorbed)
	var before := _canonical(data)
	AdventureRaidStatistics.record_battle(data, combat)
	assert(_canonical(data) == before)


func _play_battle(session: GameSession) -> GameSession:
	assert(session.has_pending_encounter() and session.active_combat != null)
	assert(session.execute(GameAction.new(GameAction.Kind.BATTLE_PREPARE)).accepted)
	var restored_once := false
	for index in range(120):
		var prepared := session.execute(GameAction.new(GameAction.Kind.BATTLE_NEXT))
		assert(prepared.accepted)
		if prepared.battle_finished:
			break
		var state := session.active_combat.battle_state
		var actor := state.get_participant(prepared.battle_next_actor)
		var ability_id := ""
		var target_id := ""
		if prepared.battle_next_actor in state.hero_ids():
			for id in AbilityCatalog.round_hero_ability_ids(actor):
				var ability := AbilityCatalog.get_ability(id)
				var targets := state.create_context().target_ids(prepared.battle_next_actor, ability)
				if AbilityCatalog.round_hero_unavailable_reason(actor, id).is_empty() and ability.category == AbilityDefinition.Category.ATTACK and not targets.is_empty():
					ability_id = id
					target_id = targets[0]
					break
			assert(not ability_id.is_empty())
		var turn := session.execute(GameAction.battle_turn(target_id, ability_id))
		assert(turn.accepted, str(turn.battle_result))
		if turn.battle_finished:
			break
		if not restored_once and session.active_combat.raid_event_cursor > 0:
			var before := session.expedition.raid_statistics()
			var cursor := session.active_combat.raid_event_cursor
			session = _roundtrip(session)
			assert(session.active_combat.raid_event_cursor == cursor)
			session.record_adventure_combat(session.active_combat)
			assert(_canonical(session.expedition.raid_statistics()) == _canonical(before))
			restored_once = true
	assert(restored_once and not session.has_pending_encounter() and not session.is_party_defeated())
	return session


func _run() -> void:
	_check_event_attribution()
	var session := GameSession.create_adventure(null, 991, "quiet_descent")
	session.gold = 300
	var ids := HeroCatalog.list_ids()
	assert(session.add_party_member(ids[0]) and session.add_party_member(ids[1]))
	var hero_id := session.party[0].instance_id
	var other_id := session.party[1].instance_id
	assert(session._receive_item("shield", 1, [5]) == 1)
	var shield_id := session.equipment_instance_id("off_hand", session.hero)
	assert(not shield_id.is_empty())
	assert(session._receive_item("potion", 1) == 1)
	_start_raid(session, true)
	var original_gold := session.gold
	assert(session.execute(GameAction.move(Vector2i.DOWN)).accepted)
	assert(session.gold == original_gold + 23)
	assert(session.expedition.raid_statistics().gold_found == 23)
	var old := session.progress_snapshot()
	old.expedition.erase("raid_statistics")
	var migrated := GameSession.from_progress_snapshot(old, {})
	assert(migrated != null and migrated.expedition.raid_statistics().partial)
	assert(migrated.expedition.raid_statistics().gold_found == 0)
	for index in range(4):
		if not session.has_pending_encounter():
			session.execute(GameAction.move(Vector2i.RIGHT))
	assert(session.has_pending_encounter())
	session = _play_battle(session)
	assert(session.expedition.raid_statistics().monsters_defeated >= 1)
	var raid := session.expedition.raid_statistics()
	assert(raid.heroes[hero_id].damage_dealt + raid.heroes[other_id].damage_dealt > 0)
	var casualty := session.party[1]
	assert(session._receive_item("shield", 1, [5]) == 1)
	session.inventory_member = casualty
	assert(session.transfer_inventory_item("bag", session.inventory_slot_ids().find("shield"), "equipment", "off_hand"))
	var lost_id := session.equipment_instance_id("off_hand", casualty)
	assert(not lost_id.is_empty())
	var death_cell := session.player_pos
	casualty.health = 0
	assert(session.record_casualties().size() == 1)
	assert(session.party.size() == 1)
	assert(session.item_instance(lost_id) == null)
	assert(session.ground_containers_at(death_cell).any(func(container: Dictionary) -> bool: return container.get("fallen_instance_id", "") == other_id))
	assert(session._receive_item("gold", 7) == 7)
	# Return along the cleared route, then confirm the exit once.
	session.defer_cell_arrival = false
	while session.player_pos.y > 2:
		assert(session.execute(GameAction.move(Vector2i.UP)).accepted)
	while session.player_pos.x > 3:
		assert(session.execute(GameAction.move(Vector2i.LEFT)).accepted)
	assert(session.can_confirm_adventure_exit())
	var before_gold := session.gold
	assert(session.expedition.raid_statistics().gold_found == before_gold - original_gold)
	var before_party := session.party_state_snapshot()
	var tier_id := str(session.expedition.active_progression().tier_id)
	var revision := session.expedition.revision
	assert(session.adventure_credit_exit(revision, {"gold_found": 9999}))
	assert(not session.adventure_credit_exit(revision))
	var summary := session.adventure_raid_summary()
	assert(summary.gold_found == before_gold - original_gold and summary.gold_found != 9999)
	assert(summary.heroes_lost == 1 and summary.heroes[other_id].fallen and not summary.heroes[hero_id].fallen)
	assert(summary.tier_id == tier_id and summary.explored_cells > 0)
	var aggregate := session.adventure_statistics()
	var expected_size := AdventureProfile.default_profile().size_profile.minimum_size
	assert(aggregate.completed_count == 1 and aggregate.completed_area == expected_size.x * expected_size.y)
	assert(aggregate.gold_found == summary.gold_found and aggregate.monsters_defeated == summary.monsters_defeated)
	assert(aggregate.heroes[other_id].fallen and aggregate.heroes[other_id].raids_completed == 0)
	assert(aggregate.heroes[hero_id].raids_completed == 1 and aggregate.achievement_ids.has("first_raid"))
	assert(session.fallen_heroes.is_empty() and session.fallen_hero_locations.is_empty())
	var after_credit := before_party.duplicate(true)
	after_credit.fallen_heroes = []
	after_credit.fallen_locations = []
	assert(_canonical(session.party_state_snapshot()) == _canonical(after_credit))
	session = _roundtrip(session)
	assert(_canonical(session.adventure_raid_summary()) == _canonical(summary))
	assert(_canonical(session.adventure_statistics()) == _canonical(aggregate))
	var corrupt := session.progress_snapshot()
	corrupt.expedition.history[0].statistics.gold_found = -1
	assert(GameSession.from_progress_snapshot(corrupt, {}) == null)
	assert(session.adventure_next_raid(session.expedition.revision))
	assert(session.gold == before_gold and session.expedition.raid_statistics().is_empty())
	assert(session.ground_loot_containers.is_empty() and session.item_instance(lost_id) == null)
	var carried := session.party_state_snapshot()
	for field in ["gold", "active_heroes", "carried_items", "inventory_slots", "bag_quantities", "item_instances", "bag_instance_ids"]:
		assert(_canonical(carried[field]) == _canonical(before_party[field]))
	assert(_canonical(session.expedition.history[0].statistics) == _canonical(summary))
	assert(session.add_party_member(ids[1]) and session.party[1].instance_id != other_id)
	_start_raid(session, false)
	assert(session.expedition.raid_statistics().gold_found == 0)
	assert(not session.expedition.raid_statistics().heroes.has(other_id))
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.can_confirm_adventure_exit())
	assert(session.adventure_credit_exit(session.expedition.revision))
	assert(session.adventure_raid_summary().steps == 1 and session.adventure_raid_summary().monsters_defeated == 0)
	var totals := session.adventure_statistics()
	assert(totals.completed_count == 2 and totals.completed_area == 200 and totals.gold_found == summary.gold_found)
	assert(totals.heroes[hero_id].raids_completed == 2 and totals.heroes[other_id].raids_participated == 1)
	assert(totals.achievement_ids.has("pacifist") and not totals.achievement_ids.has("no_losses"))
	assert(_canonical(session.expedition.history[0].statistics) == _canonical(summary))
	print("Adventure statistics: actual combat events, stacked damage, mid-battle reload, fallen heroes, credit and next raid OK")
	quit()
