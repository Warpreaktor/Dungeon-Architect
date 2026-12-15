extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _roundtrip(session: GameSession) -> GameSession:
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), {})
	assert(restored != null, "Restore failed")
	assert(_canonical(restored.progress_snapshot()) == _canonical(snapshot), "Snapshot changed")
	return restored


func _test_catalog() -> void:
	var catalog := AdventureExpeditionStatistics.AWARDS as AdventureAchievementCatalog
	var seen := {}
	var empty: Array[String] = []
	for definition in catalog.definitions:
		assert(ResourceCatalog.is_valid_id(definition.achievement_id) and not seen.has(definition.achievement_id))
		seen[definition.achievement_id] = true
		assert(not definition.title.is_empty() and not definition.description().is_empty() and not definition.description().contains("{threshold}"))
		assert(not definition.is_earned({definition.metric: definition.threshold - 1}))
		assert(definition.is_earned({definition.metric: definition.threshold}))
		assert(not definition.is_earned({definition.metric: "invalid"}))
		var granted := catalog.earned_ids({definition.metric: definition.threshold}, empty)
		assert(granted.has(definition.achievement_id))
		assert(catalog.earned_ids({}, granted) == granted)
		assert(catalog.earned_ids({definition.metric: definition.threshold}, granted) == granted)
		var configured := definition.duplicate() as AdventureAchievementDefinition
		configured.threshold += 1
		assert(not configured.is_earned({definition.metric: definition.threshold}))
		if definition.description_template.contains("{threshold}"):
			assert(configured.description() != definition.description())
	assert(catalog.earned_ids({}, empty).is_empty())
	assert(seen.size() == catalog.definitions.size())
	print("Resource achievement boundaries and persistence: ", seen.size())


func _summary(member: HeroState, map_ref: DungeonMap, kills: int, coins: int, fallen: bool = false) -> Dictionary:
	var members: Array[HeroState] = [member]
	var data := AdventureRaidStatistics.begin(map_ref.map_id, members, 0)
	data.monsters_defeated = kills
	data.gold_found = coins
	AdventureRaidStatistics.add_hero(data, member, "damage_dealt", kills * 3)
	AdventureRaidStatistics.add_hero(data, member, "kills", kills)
	AdventureRaidStatistics.add_hero(data, member, "potions_used", 2)
	var living: Array[HeroState] = []
	var dead: Array[HeroState] = []
	if fallen:
		dead.append(member)
	else:
		living.append(member)
	var mask: Array = []
	for y in range(map_ref.height):
		var row := []
		row.resize(map_ref.width)
		row.fill(true)
		mask.append(row)
	member.health = 0 if fallen else 1
	return AdventureRaidStatistics.summary(data, map_ref, {"revealed": mask}, living, dead, 2, "tier_1", {"theme_id": "crypt", "architecture_id": "rooms"})


func _test_aggregate() -> void:
	var state := ExpeditionState.create(51)
	assert(state._confirm_difficulty("quiet_descent"))
	var member := HeroState.new(HeroCatalog.get_hero(HeroCatalog.DEFAULT_HERO_ID))
	var map_ref := DungeonMap.create_blank(8, 8)
	for index in range(50):
		map_ref.map_id = "archive_%d" % index
		var summary := _summary(member, map_ref, 0 if index == 0 else 21, 20)
		state._history.append({"raid_number": index + 1, "map_id": map_ref.map_id, "difficulty_id": state.difficulty_id, "statistics": summary})
	var statistics := AdventureExpeditionStatistics.collect(state)
	assert(not statistics.partial)
	assert(statistics.completed_count == 50 and statistics.completed_area == 50 * 64)
	assert(statistics.largest_map.area == 64 and statistics.largest_map.map_id == "archive_0")
	assert(statistics.gold_found == 1000 and statistics.monsters_defeated == 49 * 21 and statistics.damage_dealt == 49 * 21 * 3)
	assert(statistics.potions_used == 100 and statistics.heroes[member.instance_id].raids_completed == 50)
	assert(statistics.lossless_prefix == 50 and statistics.solo_prefix == 50 and statistics.pacifist_raids == 1 and statistics.fully_explored_maps == 50)
	assert(statistics.themes.crypt == 50 and statistics.architectures.rooms == 50)
	var earned := AdventureExpeditionStatistics.refresh_achievements(state, statistics)
	for id in ["first_raid", "ten_raids", "fifty_raids", "hundred_monsters", "thousand_monsters", "gold_found", "potions", "solo", "no_losses", "pacifist", "last_hp", "full_explore"]:
		assert(earned.has(id), id)
	assert(not earned.has("first_defeat"))
	assert(AdventureExpeditionStatistics.refresh_achievements(state, statistics) == earned)
	var restored := ExpeditionState.from_snapshot(JSON.parse_string(JSON.stringify(state.to_snapshot(), "", true, true)))
	assert(restored != null and restored._statistics_context.achievement_ids == earned)
	assert(_canonical(AdventureExpeditionStatistics.collect(restored)) == _canonical(AdventureExpeditionStatistics.collect(state)))
	var last := HeroState.new(member.definition)
	state._stage = ExpeditionState.RESULT
	var active := _summary(last, DungeonMap.create_blank(16, 16), 5, 37, true)
	var final := AdventureExpeditionStatistics.collect(state, active)
	assert(final.completed_count == 50 and final.completed_area == statistics.completed_area and final.largest_map == statistics.largest_map)
	assert(final.gold_found == 1037 and final.monsters_defeated == 49 * 21 + 5 and final.heroes_lost == 1)
	assert(final.heroes[last.instance_id].fallen and final.heroes[last.instance_id].raids_participated == 1 and final.heroes[last.instance_id].raids_completed == 0)
	assert(final.heroes[member.instance_id].raids_completed == 50)
	var old := restored.to_snapshot()
	old.erase("statistics_context")
	old.history[0].statistics = {"width": 8, "height": 8}
	var legacy := ExpeditionState.from_snapshot(old)
	assert(legacy != null)
	var known := AdventureExpeditionStatistics.collect(legacy)
	assert(known.partial and known.completed_count == 50 and known.completed_area == 50 * 64)
	assert(known.pacifist_raids == 0 and known.lossless_prefix == 0 and known.solo_prefix == 0)
	var malformed := restored.to_snapshot()
	malformed.statistics_context.repair_spent = -1
	assert(ExpeditionState.from_snapshot(malformed) == null)
	malformed = restored.to_snapshot()
	malformed.statistics_context.achievement_ids.append(earned[0])
	assert(ExpeditionState.from_snapshot(malformed) == null)
	var another := ExpeditionState.create(51)
	assert(AdventureExpeditionStatistics.collect(another).achievement_ids.is_empty())


func _test_events() -> void:
	var session := GameSession.create_adventure(null, 14, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(session.adventure_profile.offer_count):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map_ref := DungeonMap.create_blank(size.x, size.y)
		map_ref.map_id = "events_%d" % index
		assert(map_ref.place_entity("player_spawn", 2, 2))
		assert(map_ref.place_entity("stairs_down", 3, 2))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	var previous := session.gold
	assert(session._receive_item("gold", 5000) == 5000)
	var stats := session.adventure_statistics()
	assert(stats.gold_found == 5000 and stats.peak_gold == previous + 5000 and stats.completed_count == 0 and stats.completed_area == 0)
	assert(stats.achievement_ids.has("gold_peak") and stats.achievement_ids.has("gold_found"))
	var instance := ItemInstance.create("item_1000", ItemCatalog.get_item("sword"))
	instance.rarity = ItemInstance.Rarity.UNIQUE
	instance.unique_id = "test_unique"
	session._next_item_instance_number = 1001
	assert(session._receive_reward({"item_id": instance.item_id, "quantity": 1, "instances": [instance.to_dict()]}, session.player_pos) == 1)
	assert(session.adventure_statistics().achievement_ids.has("unique_item"))
	var trap := TrapDefinition.new()
	trap.trap_id = "statistics_trap"
	for index in range(20):
		session._activate_trap(trap, "test_trap_%d" % index)
	assert(session.adventure_statistics().traps_triggered == 20 and session.adventure_statistics().achievement_ids.has("traps"))
	# Synthetic trap IDs must not leak into the persisted map state.
	for index in range(20):
		var id := "test_trap_%d" % index
		session.revealed_traps.erase(id)
		session.disarmed_traps.erase(id)
		session.discharged_traps.erase(id)
	var before := session.adventure_statistics()
	session = _roundtrip(session)
	assert(_canonical(session.adventure_statistics()) == _canonical(before))
	var legacy := session.progress_snapshot()
	legacy.expedition.erase("statistics_context")
	legacy.expedition.raid_statistics.erase("extended_partial")
	legacy.expedition.raid_statistics.erase("traps_triggered")
	legacy.expedition.raid_statistics.erase("bosses_defeated")
	legacy.expedition.raid_statistics.erase("last_stand_victories")
	var old := GameSession.from_progress_snapshot(legacy, {})
	assert(old != null and old.adventure_statistics().partial and old.adventure_statistics().traps_triggered == 0)
	assert(old.adventure_statistics().gold_found == 5000)
	assert(not old.adventure_statistics().achievement_ids.has("traps"))


func _test_last_stand() -> void:
	var members: Array[HeroState] = [HeroState.new(HeroCatalog.get_hero(HeroCatalog.DEFAULT_HERO_ID)), HeroState.new(HeroCatalog.get_hero(HeroCatalog.list_ids()[1]))]
	var data := AdventureRaidStatistics.begin("last_stand", members, 0)
	var battle := BattleState.begin_for_party(MonsterCatalog.get_monster("skeleton"), members, 52)
	var survivor := battle.hero_ids()[0]
	var casualty := battle.hero_ids()[1]
	battle.events.append({"type": "attack", "target_id": survivor, "hp_damage": 5, "hp_after": 1})
	battle.events.append({"type": "heal", "target_id": survivor, "healed": 5, "hp_after": 6})
	battle.events.append({"type": "attack", "target_id": casualty, "hp_damage": 10, "hp_after": 0})
	assert(not AdventureRaidStatistics._had_last_stand(battle))
	battle.events.append({"type": "status_tick", "target_id": survivor, "damage": 5, "hp_after": 1})
	battle.events.append({"type": "heal", "target_id": survivor, "healed": 5, "hp_after": 6})
	assert(AdventureRaidStatistics._had_last_stand(battle))
	AdventureRaidStatistics.record_victory(data, battle)
	assert(data.last_stand_victories == 0)
	battle.is_victory = true
	AdventureRaidStatistics.record_victory(data, battle)
	assert(data.last_stand_victories == 1)


func _run() -> void:
	_test_catalog()
	_test_aggregate()
	_test_events()
	_test_last_stand()
	print("Expedition statistics: history, active/final raid, achievements, migration, validated events and isolated runs OK")
	quit()
