extends SceneTree


func _initialize() -> void:
	_test_spatial_context()
	_test_stage_scaling()
	_test_weights_and_profiles()
	_test_session_lifecycle()
	_test_fixed_rewards()
	print("Dungeon reward progression: OK")
	quit()


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _corridor() -> DungeonMap:
	var dungeon := DungeonMap.create_blank(24, 5)
	for row in dungeon.terrain:
		row.fill("wall")
	for x in range(1, 23):
		assert(dungeon.set_terrain(x, 2, "floor"))
	assert(dungeon.place_entity("player_spawn", 1, 2))
	return dungeon


func _test_spatial_context() -> void:
	var dungeon := _corridor()
	var before := dungeon.to_dict().duplicate(true)
	var clean := DungeonRewardProgression.analyze(dungeon)
	var early := clean.context_at(Vector2i(2, 2))
	var late := clean.context_at(Vector2i(22, 2))
	assert(early.depth < late.depth and early.quality_ceiling < late.quality_ceiling)
	var runtime := GameSession._population_entity("runtime", ["skeleton", "skeleton"], Vector2i(5, 2))
	var runtime_before := runtime.duplicate(true)
	var populated := DungeonRewardProgression.analyze(dungeon, {"runtime": runtime})
	var center := Vector2i(10, 2)
	assert(populated.context_at(center).depth == clean.context_at(center).depth)
	assert(populated.context_at(center).difficulty > clean.context_at(center).difficulty)
	assert(populated.context_at(center).quality_ceiling > clean.context_at(center).quality_ceiling)
	assert(runtime == runtime_before and dungeon.to_dict() == before)
	assert(clean.context_at(Vector2i.ZERO).effective_depth == 0.0)


func _test_stage_scaling() -> void:
	var table := ItemCatalog.LOOT_TABLE
	var rules := LootProfile.level_rules(1)
	var maximum := table.maximum_stage()
	assert(maximum > 0)
	assert(rules.stage_for(table, 0, 0, 0.0) == 0)
	assert(rules.stage_for(table, 100, 0, 0.0) == 0)
	assert(rules.stage_for(table, 0, 0, 1.0) == maximum)
	assert(rules.stage_for(table, 100, 0, 0.75) >= rules.stage_for(table, 0, 0, 0.75))
	assert(rules.stage_for(table, 0, 100, 0.0) == table.stage_for_progress(0, 100))
	assert(LootProfile.level_rules(3).stage_for(table, 0, 0, 0.0) == LootProfile.level_rules(3).minimum_stage)
	var custom := WeightedLootTable.new()
	custom.minimum_item_stage = {"sword": 20}
	assert(custom.maximum_stage() == 20 and rules.stage_for(custom, 0, 0, 1.0) == 20)


func _test_weights_and_profiles() -> void:
	var table := ItemCatalog.LOOT_TABLE
	var weights := {"sword": 1, "greatsword": 2, "key": 5, "potion_health_small": 3, "potion_health_large": 4, "gold": 10}
	var before := weights.duplicate()
	var minimum := DungeonRewardProgression.eligible_weights(weights, 0.0)
	var maximum := DungeonRewardProgression.eligible_weights(weights, 1.0)
	assert(minimum.has("sword") and not minimum.has("greatsword"))
	assert(minimum.has("potion_health_small") and not minimum.has("potion_health_large"))
	assert(maximum.has("greatsword") and maximum.has("potion_health_large"))
	assert(minimum.has("gold") and not maximum.has("key") and weights == before)
	var dungeon := _corridor()
	var model := DungeonRewardProgression.analyze(dungeon)
	var early := model.context_at(Vector2i(2, 2))
	var late := model.context_at(Vector2i(22, 2))
	var early_total := 0.0
	var late_total := 0.0
	for profile_id in LootProfileCatalog.list_ids():
		var profile := LootProfileCatalog.get_profile(profile_id)
		for seed_value in range(64):
			var rng := _rng(seed_value)
			var replay := _rng(seed_value)
			var early_filter := DungeonRewardProgression.eligible_weights.bind(float(early.quality_ceiling))
			var late_filter := DungeonRewardProgression.eligible_weights.bind(float(late.quality_ceiling))
			var first := profile.roll(rng, 0, 0, 1, early, early_filter)
			assert(first == profile.roll(replay, 0, 0, 1, early, early_filter) and rng.state == replay.state)
			var last := profile.roll(_rng(seed_value), 0, 0, 1, late, late_filter)
			var first_value := DungeonRewardValue.evaluate_rewards(first)
			var last_value := DungeonRewardValue.evaluate_rewards(last)
			assert(first_value.valid and last_value.valid)
			early_total += first_value.value
			late_total += last_value.value
			for reward in first:
				assert(table.allows(reward.item_id, 0))
				assert(ItemCatalog.get_item(reward.item_id).category != ItemDefinition.Category.QUEST)
				if reward.has("loot_stage"):
					assert(reward.loot_stage == 0)
	assert(late_total > early_total)
	print("Across all profiles, mean base reward value early / late: ", early_total / (64 * LootProfileCatalog.list_ids().size()), " / ", late_total / (64 * LootProfileCatalog.list_ids().size()))


func _test_session_lifecycle() -> void:
	var dungeon := _corridor()
	assert(dungeon.place_entity("chest", 2, 2, {"variant": "weapon_rack"}, "first"))
	assert(dungeon.set_chest_contents("first", ["key", "gold"], 7, true))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}, "enemy"))
	assert(dungeon.set_loot_profile("enemy", "weapon_rack"))
	assert(dungeon.place_entity("chest", 21, 2, {"variant": "weapon_rack"}, "last"))
	assert(dungeon.place_entity("stairs_down", 22, 2, {}, "exit"))
	assert(dungeon.set_chest_contents("exit", [], 5, true))
	var before := dungeon.to_dict().duplicate(true)
	var first: Dictionary = dungeon.entities_at(2, 2)[0]
	var last: Dictionary = dungeon.entities_at(21, 2)[0]
	var stairs: Dictionary = dungeon.entities_at(22, 2)[0]
	var session := GameSession.start_for(dungeon, "volcha", false, _rng(199))
	assert(session != null)
	assert(session.move_by(1, 0) and session.is_chest_open(first))
	var first_rewards: Array = session.take_message_events()[0].loot
	assert(first_rewards.size() == 3 and first_rewards[1].item_id == "key" and first_rewards[2] == {"item_id": "gold", "quantity": 7})
	var state := session.trap_random.state
	session._open_chest(first)
	assert(session.trap_random.state == state and session.take_message_events().is_empty())
	assert(not session.move_by(1, 0) and session.has_pending_encounter())
	assert(session.win_pending_encounter())
	var enemy_rewards: Array = session.take_message_events()[0].loot
	assert(enemy_rewards.size() == 1 and enemy_rewards[0].has("instances"))
	state = session.trap_random.state
	assert(not session.win_pending_encounter() and session.trap_random.state == state)
	var second := DungeonMap.create_blank(5, 5)
	assert(second.place_entity("player_spawn", 2, 2))
	var expected_context := session.reward_progression_at(Vector2i(21, 2))
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(snapshot, {dungeon.map_id: dungeon, second.map_id: second})
	assert(restored != null and restored.is_chest_open(first))
	assert(restored.reward_progression_at(Vector2i(21, 2)) == expected_context)
	assert(restored.trap_random.state == state)
	session._open_chest(last)
	restored._open_chest(last)
	assert(session.take_message_events() == restored.take_message_events())
	assert(session.trap_random.state == restored.trap_random.state)
	session._claim_exit_reward(stairs)
	assert(not session.take_message_events().is_empty())
	state = session.trap_random.state
	session._claim_exit_reward(stairs)
	assert(session.trap_random.state == state and session.take_message_events().is_empty())
	assert(session.enter_map(second) and session.enter_map(dungeon))
	assert(session.reward_progression_at(Vector2i(21, 2)) == expected_context)
	assert(session.is_chest_open(last) and session.is_chest_open(first))
	session._open_chest(last)
	session._claim_exit_reward(stairs)
	assert(session.trap_random.state == state and session.take_message_events().is_empty())
	assert(dungeon.to_dict() == before)


func _test_fixed_rewards() -> void:
	var dungeon := _corridor()
	assert(dungeon.place_entity("chest", 2, 2, {}, "fixed"))
	assert(dungeon.set_chest_contents("fixed", ["warhammer", "key", "gold"], 13, false))
	var source: Dictionary = dungeon.entities_at(2, 2)[0]
	var session := GameSession.start_for(dungeon, "volcha", false, _rng(123))
	var replay := GameSession.start_for(dungeon, "volcha", false, _rng(123))
	var expected := DungeonRewardPayload.from_entity(source).roll(replay.trap_random, replay.loot_victories, replay.loot_depth())
	for i in range(expected.size()):
		expected[i] = replay._materialize_reward(expected[i], replay.trap_random)
	assert(session._resolve_source_rewards(source) == expected and session.trap_random.state == replay.trap_random.state)
	assert(session._reward_progression == null)
