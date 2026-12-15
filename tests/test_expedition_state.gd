extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_new_expeditions()
	_test_preparation_and_world()
	_test_legacy_gold()
	print("Expedition state OK")
	quit()


func _json(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data, "", true, true))


func _restore(session: GameSession) -> GameSession:
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	var restored := GameSession.from_progress_snapshot(_json(snapshot), {})
	assert(restored != null)
	assert(_json(restored.progress_snapshot()) == _json(snapshot))
	return restored


func _test_new_expeditions() -> void:
	var profile := AdventureProfile.default_profile()
	var seed_value: int = 9007199254740993
	var first := GameSession.create_adventure(profile, seed_value, "quiet_descent")
	var second := GameSession.create_adventure(profile, seed_value, "quiet_descent")
	assert(first != null and second != null)
	assert(first.expedition.expedition_id != second.expedition.expedition_id)
	assert(first.expedition.stage == ExpeditionState.HIRE)
	assert(first.expedition.completed_count == 0 and first.expedition.next_raid_number == 1)
	assert(first.playthrough_category() == PlaythroughCategory.ADVENTURE)
	assert(first.gold == profile.starting_gold and first.party.is_empty() and first.map_data == null)
	assert(first.expedition.random.randi() == second.expedition.random.randi())
	first.gold -= 10
	var restored := _restore(first)
	assert(restored.expedition.random.seed == seed_value)
	assert(restored.expedition.random.randi() == first.expedition.random.randi())
	assert(restored.expedition.expedition_id == first.expedition.expedition_id)
	assert(restored.gold == profile.starting_gold - 10 and second.gold == profile.starting_gold)
	assert(first.party_state_snapshot()["active_heroes"].is_empty())
	var custom := profile.duplicate() as AdventureProfile
	custom.starting_gold = 270
	assert(GameSession.create_adventure(custom, 1, "quiet_descent").gold == 270)
	assert(GameSession.create_adventure(profile, "bad_seed", "quiet_descent") == null)
	var invalid := _json(first.progress_snapshot())
	invalid.expedition.next_raid_number = 2
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = _json(first.progress_snapshot())
	invalid.expedition.random_state = "9223372036854775808"
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = _json(first.progress_snapshot())
	invalid.playthrough_category = PlaythroughCategory.CAMPAIGN
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = _json(first.progress_snapshot())
	invalid.expedition.stage = ExpeditionState.EXPLORATION
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	var store := ProgressSaveStore.new("user://expedition_isolation/saves", "user://expedition_isolation/campaigns")
	assert(not store.save_game(first, {}))
	assert(not FileAccess.file_exists(store.directory.path_join(ProgressSaveStore.SAVE_FILE)))


func _map(id: String) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var map_ref := DungeonMap.create_blank(size.x, size.y)
	map_ref.map_id = id
	assert(map_ref.place_entity("player_spawn", 2, 2))
	assert(map_ref.place_entity("stairs_down", 6, 6))
	return map_ref


func _test_preparation_and_world() -> void:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.starting_gold = profile.default_hire_price * 3
	var session := GameSession.create_adventure(profile, 57, "quiet_descent")
	var ids := HeroCatalog.list_ids()
	assert(ids.size() >= 2)
	assert(session.add_party_member(ids[0]))
	assert(not session.add_party_member(ids[0]))
	assert(session.add_party_member(ids[1]))
	var first_id := session.party[0].instance_id
	var survivor_id := session.party[1].instance_id
	assert(first_id != survivor_id)
	assert(session._receive_item("shield", 1, [5]) == 1)
	assert(session._receive_item("potion", 2) == 2)
	assert(session._receive_item("gold", 31) == 31)
	var initial_gold := session.gold
	session.party[1].health -= 2
	session.party[1].energy = 1
	session.party[1].bonus_action_slots = 1
	session.inventory_member = session.party[1]
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var selected := _map("expedition_map")
	var offers: Array[DungeonMap] = [selected, _map("expedition_map_2"), _map("expedition_map_3")]
	assert(session.adventure_publish_offers(session.expedition.revision, offers))
	assert(session.adventure_confirm_selection(session.expedition.revision, selected.map_id))
	var before := _json(session.expedition.to_snapshot())
	selected.set_terrain(4, 4, "wall")
	session.expedition.selected_map().set_terrain(5, 5, "wall")
	assert(_json(session.expedition.to_snapshot()) == before)
	var restored := _restore(session)
	assert(restored.party[0].instance_id == first_id and restored.party[1].instance_id == survivor_id)
	assert(restored.party[1].health == session.party[1].health and restored.party[1].energy == 1)
	assert(restored.party[1].bonus_action_slots == 1 and restored.inventory_member == restored.party[1])
	assert(restored.gold == initial_gold)
	var invalid := _json(session.progress_snapshot())
	invalid.party.active_heroes[1].instance_id = first_id
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = _json(session.progress_snapshot())
	invalid.party.active_heroes[0].gold = 1
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = _json(session.progress_snapshot())
	invalid.expedition.offers[1] = invalid.expedition.offers[0]
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.move_by(1, 0))
	session.party[0].health = 0
	assert(session.record_casualties().size() == 1)
	assert(session.gold == initial_gold and session.party.size() == 1)
	assert(session.fallen_heroes[0].instance_id == first_id)
	var world := _restore(session)
	assert(world.player_pos == session.player_pos and world.hero.instance_id == survivor_id)
	assert(world.fallen_heroes[0].instance_id == first_id and world.gold == initial_gold)
	assert(world.inventory_slot_ids() == session.inventory_slot_ids())
	var foreign_map := _map(session.map_data.map_id)
	foreign_map.set_terrain(4, 4, "wall")
	var isolated := GameSession.from_progress_snapshot(_json(session.progress_snapshot()), {foreign_map.map_id: foreign_map})
	assert(isolated != null and isolated.map_data.get_terrain(4, 4) == "floor")
	world.hero.health = 0
	world.record_casualties()
	assert(world.gold == initial_gold and world.is_party_defeated())
	var terminal := _restore(world)
	assert(terminal.expedition.stage == ExpeditionState.RESULT and terminal.is_party_defeated())
	assert(not terminal.add_party_member(ids[0]))
	for index in range(3):
		assert(session.move_by(1, 0))
	for index in range(4):
		assert(session.move_by(0, 1))
	assert(session.adventure_credit_exit(session.expedition.revision, {"steps": session.steps}))
	assert(session.adventure_next_raid(session.expedition.revision))
	var balance_before_hire := session.gold
	assert(session.add_party_member(ids[0]))
	assert(session.gold == balance_before_hire - session.adventure_profile.hire_price(ids[0]))
	var replacement := session.party[1]
	assert(replacement.definition.hero_id == ids[0] and replacement.instance_id != first_id)
	assert(replacement.health == replacement.max_health and replacement.bonus_action_slots == 0)
	assert(not session.add_party_member(ids[1]))
	assert(_restore(session).party[1].instance_id == replacement.instance_id)


func _test_legacy_gold() -> void:
	var map_ref := _map("legacy_wallet")
	var ids := HeroCatalog.list_ids()
	var session := GameSession.start_for_party(map_ref, [ids[0], ids[1]])
	var snapshot := _json(session.progress_snapshot())
	snapshot.version = ProgressSnapshotCodec.TRAP_SETTINGS_FORMAT_VERSION
	snapshot.party.erase("gold")
	for member in snapshot.party.active_heroes:
		member.erase("instance_id")
	snapshot.party.active_heroes[0].gold = 17
	snapshot.party.active_heroes[1].gold = 23
	var maps := {map_ref.map_id: map_ref}
	var restored := GameSession.from_progress_snapshot(snapshot, maps)
	assert(restored != null and restored.gold == 40)
	assert(restored.party[0].instance_id != restored.party[1].instance_id)
	var before := _json(restored.progress_snapshot())
	assert(before.party.gold == 40 and not before.party.active_heroes[0].has("gold"))
	var again := GameSession.from_progress_snapshot(before, maps)
	assert(again != null and again.gold == 40 and _json(again.progress_snapshot()) == before)
	restored.party[0].health = 0
	restored.record_casualties()
	assert(restored.gold == 40 and restored.ground_loot_containers.size() == 1)
	assert(restored.ground_container_at(restored.player_pos).fallen_instance_id == restored.fallen_heroes[0].instance_id)
	var forecast := restored.copy_for_forecast()
	assert(forecast != null and forecast.gold == restored.gold)
	forecast.gold += 10
	assert(restored.gold == 40)
