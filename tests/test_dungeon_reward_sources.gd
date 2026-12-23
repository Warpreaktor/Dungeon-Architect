extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_catalog()
	_test_selection()
	_test_payloads()
	_test_retired_rewards()
	_test_session()
	await _test_editor()
	print("Dungeon reward sources: OK")
	quit()


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _ids(sources: Array[DungeonRewardSourceDefinition]) -> Array[String]:
	var result: Array[String] = []
	for source in sources:
		result.append(source.source_id)
	return result


func _reward(item_id: String, quantity: int = 1) -> Dictionary:
	return {"item_id": item_id, "quantity": quantity}


func _test_catalog() -> void:
	var containers := DungeonRewardSourceCatalog.container_sources()
	assert(not _ids(containers).has("weapon_rack"))
	assert(DungeonRewardSourceCatalog.definition("weapon_rack") == null)
	assert(_ids(DungeonRewardSourceCatalog.placement_sources()) == _ids(containers))
	var dungeon := DungeonMap.create_blank(12, 8)
	for i in range(containers.size()):
		var definition := containers[i]
		assert(definition.icon != null)
		assert(dungeon.place_entity(definition.entity_type, i + 2, 2, definition.placement_options()))
		var entity: Dictionary = dungeon.entities_at(i + 2, 2)[0]
		assert(DungeonRewardSourceCatalog.for_entity(entity) == definition)
		assert(DungeonMap.chest_variant_name(definition.source_id) == definition.display_name)
		assert(LootProfileCatalog.for_source(entity) == LootProfileCatalog.get_profile(definition.loot_profile_id))
	var snapshot := JSON.stringify(dungeon.to_dict())
	var restored := DungeonMap.from_dict(JSON.parse_string(snapshot))
	assert(restored != null and JSON.stringify(restored.to_dict()) == snapshot)
	assert(DungeonRewardSourceCatalog.for_entity({"type": "chest", "properties": {"variant": "unknown"}}) == containers[0])
	assert(DungeonRewardSourceCatalog.for_entity({"type": "monster", "properties": {"variant": "chest"}}).source_id == "monster")
	assert(DungeonRewardSourceCatalog.for_entity({"type": "door"}) == null)
	assert(DungeonRewardSourceCatalog.definition("../chest") == null)
	var canvas := DungeonCanvas.new()
	for definition in containers:
		assert(canvas._chest_texture({"type": definition.entity_type, "properties": definition.placement_options()}) == definition.icon)
	canvas.free()


func _test_selection() -> void:
	assert(_ids(DungeonRewardSourceCatalog.compatible_sources([_reward("gold")])) == ["chest", "chest_gold"])
	for id in ItemCatalog.RETIRED_ITEM_IDS:
		assert(DungeonRewardSourceCatalog.compatible_sources([_reward(id)]).is_empty())
	assert(_ids(DungeonRewardSourceCatalog.compatible_sources([_reward("armor_canvas_jacket")])) == ["chest", "armor_rack"])
	assert(_ids(DungeonRewardSourceCatalog.compatible_sources([_reward("ring_copper_wire")])) == ["chest", "jewelry_table"])
	assert(_ids(DungeonRewardSourceCatalog.compatible_sources([_reward("potion_health_small")])) == ["chest", "alchemy_table"])
	var mixed := [_reward("armor_canvas_jacket"), _reward("gold", 20), _reward("potion_health_small", 3)]
	assert(_ids(DungeonRewardSourceCatalog.compatible_sources(mixed)) == ["chest"])
	var before := mixed.duplicate(true)
	var rng := _rng(331)
	var replay := _rng(331)
	for i in range(64):
		assert(DungeonRewardSourceCatalog.choose(mixed, rng) == DungeonRewardSourceCatalog.choose(mixed, replay))
		assert(rng.state == replay.state)
	assert(mixed == before)
	for id in DungeonTreasureCatalog.eligible_items():
		assert("chest" in _ids(DungeonRewardSourceCatalog.compatible_sources([_reward(id)])), id)
	for invalid in [[], [_reward("key")], [_reward("burolom_drill")], [_reward("missing")], [_reward("gold", 0)], [{"item_id": "gold", "quantity": 0.5}], ["gold"]]:
		var state := rng.state
		assert(DungeonRewardSourceCatalog.choose(invalid, rng) == null)
		assert(rng.state == state)
	var additional := DungeonRewardSourceCatalog.definition("armor_rack").duplicate() as DungeonRewardSourceDefinition
	additional.source_id = "armor_pedestal"
	var candidates: Array[DungeonRewardSourceDefinition] = [additional]
	assert(DungeonRewardSourceCatalog.choose_from([_reward("armor_canvas_jacket")], candidates, rng) == additional)
	assert(DungeonRewardSourceCatalog.choose_from([_reward("gold")], candidates, rng) == null)
	additional.placement_weight = 0.0
	assert(DungeonRewardSourceCatalog.choose_from([_reward("armor_canvas_jacket")], candidates, rng) == null)
	var armor := ItemCatalog.get_item("armor_canvas_jacket").duplicate() as ItemDefinition
	armor.armor_bonus += 1
	assert(DungeonRewardSourceCatalog.definition("armor_rack").accepts_item(armor))


func _test_payloads() -> void:
	for definition in DungeonRewardSourceCatalog.definitions():
		var entity := {"type": definition.entity_type, "properties": definition.placement_options()}
		entity.properties["loot_mode"] = "random"
		var payload := DungeonRewardPayload.from_entity(entity)
		assert(payload != null and payload.random_mode and payload.fixed_rewards.is_empty())
		var profile := LootProfileCatalog.for_source(entity)
		assert(profile != null and payload.random_profile == profile)
		for level in range(1, LootProfile.REWARD_LEVELS.size() + 1):
			entity.properties["loot_level"] = level
			payload = DungeonRewardPayload.from_entity(entity)
			for seed_value in range(8):
				var rng := _rng(seed_value)
				var replay := _rng(seed_value)
				assert(payload.roll(rng, 4, 2) == profile.roll(replay, 4, 2, level))
				assert(rng.state == replay.state)
	var legacy := DungeonRewardPayload.from_entity({"type": "chest", "properties": {"reward": "key_yellow"}})
	assert(not legacy.random_mode and legacy.fixed_rewards == [_reward("key")])
	var empty_stairs := DungeonRewardPayload.from_entity({"type": "stairs_down"})
	assert(not empty_stairs.random_mode and empty_stairs.fixed_rewards.is_empty())
	assert(DungeonRewardPayload.from_entity({"type": "door"}) == null)
	var source := {"type": "monster", "properties": {"monster_id": "rabbit_symbiont", "loot_mode": "mixed", "loot_contents": ["gold", "armor_canvas_jacket"], "loot_item_quantities": {"gold": 23, "armor_canvas_jacket": 2}, "loot_level": 2}}
	var payload := DungeonRewardPayload.from_entity(source)
	assert(payload.random_profile == LootProfileCatalog.get_profile("boss"))
	assert(payload.fixed_rewards == [_reward("gold", 23), {"item_id": "armor_canvas_jacket", "quantity": 2, "roll_magic": true}])
	var before := source.duplicate(true)
	var rng := _rng(90)
	var replay := _rng(90)
	var expected := payload.random_profile.roll(replay, 0, 0, payload.level)
	expected.append(_reward("gold", 23))
	expected.append({"item_id": "armor_canvas_jacket", "quantity": 2, "roll_magic": true, "loot_stage": LootProfile.level_rules(payload.level).minimum_stage})
	assert(payload.roll(rng, 0, 0) == expected and rng.state == replay.state)
	assert(source == before and not payload.fixed_rewards.back().has("loot_stage"))


func _test_session() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("chest", 3, 2, {"variant": "armor_rack"}, "reward"))
	assert(dungeon.set_chest_contents("reward", ["key", "gold", "potion_health_small"], 13, true, false, {"key": 1, "gold": 13, "potion_health_small": 2}))
	assert(dungeon.set_loot_profile("reward", "armor_rack"))
	var chest: Dictionary = dungeon.entities_at(3, 2)[0]
	var before := dungeon.to_dict().duplicate(true)
	var session := GameSession.start_for(dungeon, "varg", false, _rng(789))
	var replay := GameSession.start_for(dungeon, "varg", false, _rng(789))
	var context := replay.reward_progression_at(Vector2i(3, 2))
	var expected := LootProfileCatalog.get_profile("armor_rack").roll(replay.trap_random, replay.loot_victories, replay.loot_depth(), 1, context, DungeonRewardProgression.eligible_weights.bind(float(context.quality_ceiling)))
	expected.append_array([_reward("key"), _reward("gold", 13), _reward("potion_health_small", 2)])
	for i in range(expected.size()):
		expected[i] = replay._materialize_reward(expected[i], replay.trap_random)
	var initial_gold: int = session.gold
	assert(session.move_by(1, 0))
	var events := session.take_message_events()
	assert(events.size() == 1 and events[0].loot == expected)
	assert(session.gold == initial_gold + 13 and session.trap_random.state == replay.trap_random.state)
	assert(session.is_chest_open(chest) and dungeon.to_dict() == before)
	var state := session.trap_random.state
	session._open_chest(chest)
	assert(session.trap_random.state == state and session.take_message_events().is_empty())
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(snapshot, {dungeon.map_id: dungeon})
	assert(restored != null and restored.is_chest_open(chest))
	state = restored.trap_random.state
	restored._open_chest(chest)
	assert(restored.trap_random.state == state and restored.gold == session.gold)
	assert(dungeon.to_dict() == before)


func _test_editor() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor := (load("res://scenes/ui/editor/editor.tscn") as PackedScene).instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var buttons: Dictionary = editor.get("_palette_buttons")
	assert(not buttons.has("chest:weapon_rack"))
	for definition in DungeonRewardSourceCatalog.container_sources():
		var id := definition.entity_type if definition.source_id == definition.entity_type else definition.entity_type + ":" + definition.source_id
		var button := buttons.get(id) as Button
		assert(button != null and button.icon == definition.icon and button.tooltip_text == definition.display_name)
	editor.queue_free()
	await process_frame
	storage.cleanup()


func _test_retired_rewards() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("chest", 2, 2))
	assert(dungeon.place_entity("chest", 3, 2))
	var raw := dungeon.to_dict()
	raw.entities[0].properties = {"variant": "weapon_rack", "contents": ["sword"], "item_quantities": {"sword": 1}}
	raw.entities[1].properties = {"contents": ["shield", "gold"], "item_quantities": {"shield": 1, "gold": 7}, "gold_amount": 7}
	var original := raw.duplicate(true)
	var restored := DungeonMap.from_dict(raw)
	assert(restored != null and raw == original)
	var first: Dictionary = restored.entities_at(2, 2)[0]
	var second: Dictionary = restored.entities_at(3, 2)[0]
	assert(DungeonMap.chest_variant(first) == "chest")
	assert(DungeonRewardPayload.from_entity(first).fixed_rewards.is_empty())
	assert(not DungeonRewardPayload.from_entity(first).random_mode)
	assert(DungeonRewardPayload.from_entity(second).fixed_rewards == [_reward("gold", 7)])
