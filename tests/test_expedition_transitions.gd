extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _map(id: String) -> DungeonMap:
	var size := AdventureProfile.default_profile().size_profile.minimum_size
	var map_ref := DungeonMap.create_blank(size.x, size.y)
	map_ref.map_id = id
	assert(map_ref.place_entity("player_spawn", 2, 2))
	assert(map_ref.place_entity("stairs_down", 3, 2))
	return map_ref


func _snapshot(session: GameSession) -> Dictionary:
	var result: Variant = JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true))
	assert(result is Dictionary and not result.is_empty())
	return result


func _restore(session: GameSession) -> GameSession:
	var before := _snapshot(session)
	var restored := GameSession.from_progress_snapshot(before, {})
	assert(restored != null and _snapshot(restored) == before)
	return restored


func _run() -> void:
	var session := GameSession.create_adventure(null, 123, "quiet_descent")
	var id := session.expedition.expedition_id
	var initial := _snapshot(session)
	assert(not session.adventure_finish_hiring(0))
	assert(not session.adventure_back(0, ExpeditionState.PREPARATION))
	assert(_snapshot(session) == initial)
	assert(session.add_party_member(HeroCatalog.list_ids()[0]))
	var hero_id := session.hero.instance_id
	var balance_after_hire := session.gold
	assert(balance_after_hire == initial.party.gold - session.adventure_profile.hire_price(session.hero.definition.hero_id))
	assert(session.adventure_finish_hiring(0))
	var first_request := session.expedition.revision
	var first_seed := session.expedition.next_offers_seed()
	assert(not session.adventure_finish_hiring(0))
	assert(session.adventure_can_suspend())
	session = _restore(session)
	assert(not session.adventure_back(first_request, ExpeditionState.HIRE))
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(session.expedition.next_offers_seed() == first_seed)
	var maps: Array[DungeonMap] = [_map("raid_1_a"), _map("raid_1_b"), _map("raid_1_c")]
	var before := _snapshot(session)
	assert(not session.adventure_publish_offers(first_request - 1, maps))
	assert(not session.adventure_publish_offers(session.expedition.revision, [maps[0], maps[0], maps[2]]))
	assert(not session.adventure_publish_offers(session.expedition.revision, [maps[0]]))
	assert(_snapshot(session) == before)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	session = _restore(session)
	var offers: Array = _snapshot(session).expedition.offers
	maps[0].set_terrain(5, 5, "wall")
	assert(session.expedition.offered_map("raid_1_a").get_terrain(5, 5) == "floor")
	assert(not session.adventure_confirm_selection(session.expedition.revision, "foreign"))
	assert(not session.adventure_confirm_selection(session.expedition.revision, "raid_1_a", ""))
	assert(session.adventure_confirm_selection(session.expedition.revision, "raid_1_a"))
	var first_preparation := session.expedition.revision
	session.gold -= 20
	assert(session._receive_item("potion", 1) == 1)
	session = _restore(session)
	assert(not session.adventure_back(first_preparation, ExpeditionState.SELECTION))
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(session.expedition.stage == ExpeditionState.PREPARATION)
	assert(_snapshot(session).expedition.offers == offers and session.expedition.selected_map_id == "raid_1_a")
	assert(not session.adventure_confirm_selection(session.expedition.revision, "raid_1_b", "inferno"))
	assert(not session.adventure_confirm_selection(session.expedition.revision, "raid_1_b"))
	assert(session.expedition.selected_difficulty_id == "quiet_descent")
	before = _snapshot(session)
	assert(not session.adventure_begin_exploration(first_preparation - 1))
	assert(not session.enter_map(maps[2]))
	var cancel := GenerationCancellation.new()
	cancel.cancel()
	assert(not session.adventure_begin_exploration(session.expedition.revision, cancel))
	assert(_snapshot(session) == before)
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.hero.instance_id == hero_id and session.gold == balance_after_hire - 20)
	assert(session.inventory_slot_ids().has("potion"))
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.PREPARATION))
	assert(not session.adventure_begin_exploration(session.expedition.revision))
	assert(not session.enter_map(maps[2]))
	assert(not session.adventure_credit_exit(session.expedition.revision))
	session = _restore(session)
	assert(session.move_by(1, 0) and session.is_completed)
	var credit_request := session.expedition.revision
	assert(session.adventure_credit_exit(credit_request, {"steps": session.steps}))
	assert(not session.adventure_credit_exit(credit_request))
	assert(session.expedition.completed_count == 1 and session.expedition.history[0].map_id == "raid_1_a")
	assert(session.expedition.history[0].difficulty_id == "quiet_descent")
	assert(session.expedition.next_raid_number == 2)
	assert(session.expedition.next_offers_seed() != first_seed)
	var history := session.expedition.history
	history.clear()
	assert(session.expedition.completed_count == 1)
	var invalid := _snapshot(session)
	invalid.expedition.stage = ExpeditionState.EXPLORATION
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = _snapshot(session)
	invalid.is_completed = false
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	invalid = _snapshot(session)
	invalid.expedition.history[0].map_id = "foreign"
	assert(GameSession.from_progress_snapshot(invalid, {}) == null)
	session.cancel_exit_transition()
	assert(session.is_completed)
	session = _restore(session)
	var continue_request := session.expedition.revision
	assert(session.adventure_next_raid(continue_request))
	assert(not session.adventure_next_raid(continue_request))
	assert(session.expedition.stage == ExpeditionState.HIRE and session.expedition.expedition_id == id)
	assert(session.map_data == null and session.expedition.offers().is_empty() and session.expedition.selected_map_id.is_empty())
	assert(session.hero.instance_id == hero_id and session.inventory_slot_ids().has("potion"))
	session = _restore(session)
	assert(session.adventure_finish_hiring(session.expedition.revision))
	assert(not session.adventure_publish_offers(session.expedition.revision, maps))
	var next_maps: Array[DungeonMap] = [_map("raid_2_a"), _map("raid_2_b"), _map("raid_2_c")]
	assert(session.adventure_publish_offers(session.expedition.revision, next_maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, "raid_2_a"))
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	session.hero.health = 0
	session.record_casualties()
	assert(session.expedition.stage == ExpeditionState.RESULT)
	assert(session.expedition.completed_count == 1 and session.gold == balance_after_hire - 20)
	assert(not session.adventure_next_raid(session.expedition.revision))
	assert(not session.adventure_finish_hiring(session.expedition.revision))
	assert(not session.add_party_member(HeroCatalog.list_ids()[0]))
	session = _restore(session)
	assert(session.expedition.stage == ExpeditionState.RESULT and session.is_party_defeated())
	var campaign := GameSession.start_for(_map("campaign"))
	assert(not campaign.adventure_finish_hiring(0) and not campaign.adventure_can_suspend())
	print("Expedition transitions OK")
	quit()
