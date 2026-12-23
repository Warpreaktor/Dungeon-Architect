extends SceneTree


class CancelDuringRewards extends GenerationCancellation:
	var checks := 0

	func is_cancelled() -> bool:
		checks += 1
		return checks > 25 or super.is_cancelled()


func _initialize() -> void:
	call_deferred("_run")


func _rng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func _map(id: String, enabled: bool = true) -> DungeonMap:
	var dungeon := DungeonMap.create_blank(18, 12)
	dungeon.map_id = id
	assert(dungeon.place_entity("player_spawn", 1, 1, {}, "entry"))
	assert(dungeon.place_entity("stairs_down", 16, 10, {}, "exit"))
	var prepared := DungeonTreasureParameters.prepare("treasury", {"source_density": 0.15, "max_sources": 8, "budget_multiplier": 8.0})
	assert(prepared.ok)
	assert(dungeon.set_random_treasure_configuration(enabled, prepared.parameters, "progressive", ["chest"]))
	return dungeon


func _run() -> void:
	var first := _map("reward_first")
	var second := _map("reward_second")
	var disabled := _map("reward_disabled", false)
	var population := DungeonPopulationParameters.prepare("rustles", {"max_monsters": 4})
	assert(population.ok)
	assert(first.set_random_population_configuration(true, population.parameters))
	var before := first.to_dict().duplicate(true)
	var rng := _rng(42)
	var state := rng.state
	var session := GameSession.start_for(first, HeroCatalog.DEFAULT_HERO_ID, false, rng)
	assert(session != null and not session.population_instances(first.map_id).is_empty())
	var rewards := session.generated_reward_instances(first.map_id)
	assert(not rewards.is_empty())
	assert(first.to_dict() == before and rng.state == state)
	var repeated := GameSession.start_for(first, HeroCatalog.DEFAULT_HERO_ID, false, _rng(42))
	assert(repeated != null and repeated.generated_reward_instances(first.map_id) == rewards)
	var other := GameSession.start_for(first, HeroCatalog.DEFAULT_HERO_ID, false, _rng(43))
	assert(other != null and other.generated_reward_instances(first.map_id) != rewards)
	var id: String = rewards.keys()[0]
	var entity: Dictionary = rewards[id]
	assert(DungeonRewardSourceOrigin.of(entity) == DungeonRewardSourceOrigin.SESSION)
	assert(session.entities_at(entity.x, entity.y).any(func(candidate: Dictionary) -> bool: return candidate.id == id))
	assert(first.entities_at(entity.x, entity.y).all(func(candidate: Dictionary) -> bool: return candidate.id != id))
	session._open_chest(entity)
	assert(session.is_chest_open(entity))
	var events := session.take_message_events()
	var payload := DungeonRewardPayload.from_entity(entity)
	var granted: Array = events.back().loot
	assert(granted.size() == payload.fixed_rewards.size())
	for index in range(granted.size()):
		assert(granted[index].item_id == payload.fixed_rewards[index].item_id and granted[index].quantity == payload.fixed_rewards[index].quantity)
		if granted[index].has("instances"):
			for unit in range(granted[index].instances.size()):
				var actual: Dictionary = granted[index].instances[unit].duplicate(true)
				var planned: Dictionary = payload.fixed_rewards[index].instances[unit]
				actual.instance_id = planned.instance_id
				assert(_json(actual) == _json(planned))
	var inventory := session.carried_items.duplicate(true)
	session._open_chest(entity)
	assert(session.carried_items == inventory)
	var before_cancel := session.progress_snapshot()
	assert(not session.enter_map(second, CancelDuringRewards.new()))
	assert(session.progress_snapshot() == before_cancel and session.generated_reward_instances(second.map_id).is_empty())
	assert(session.enter_map(second))
	var next_rewards := session.generated_reward_instances(second.map_id)
	assert(not next_rewards.is_empty())
	var next_entity: Dictionary = next_rewards.values()[0]
	var target := Vector2i(next_entity.x, next_entity.y)
	while session.player_pos.x != target.x:
		assert(session.move_by(signi(target.x - session.player_pos.x), 0))
	while session.player_pos.y != target.y:
		assert(session.move_by(0, signi(target.y - session.player_pos.y)))
	assert(session.is_chest_open(next_entity))
	assert(session.enter_map(first))
	assert(session.generated_reward_instances(first.map_id) == rewards and session.is_chest_open(entity))
	var maps := {first.map_id: first, second.map_id: second, disabled.map_id: disabled}
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), maps)
	assert(restored != null)
	assert(_json(restored.generated_reward_instances(first.map_id)) == _json(rewards) and restored.is_chest_open(entity))
	assert(restored.enter_map(second) and _json(restored.generated_reward_instances(second.map_id)) == _json(next_rewards))
	assert(restored.enter_map(disabled) and restored.generated_reward_instances(disabled.map_id).is_empty())
	var store := ProgressSaveStore.new("user://reward_session_%d" % Time.get_ticks_usec())
	assert(store.save_game(session, maps), store.last_error)
	var loaded := store.load_game(maps)
	assert(loaded != null and loaded.is_chest_open(entity))
	assert(_json(loaded.generated_reward_instances(first.map_id)) == _json(rewards))
	var bad := snapshot.duplicate(true)
	bad.floors[first.map_id].generated_rewards.instances[id].x = -1
	assert(GameSession.from_progress_snapshot(bad, maps) == null)
	var legacy := snapshot.duplicate(true)
	legacy.version = ProgressSnapshotCodec.POPULATION_FORMAT_VERSION
	for floor in legacy.floors.values():
		floor.erase("generated_rewards")
	var old := GameSession.from_progress_snapshot(legacy, maps)
	assert(old != null and old.generated_reward_instances(first.map_id).is_empty())
	assert(old.enter_map(second) and old.generated_reward_instances(second.map_id).is_empty())
	var test_a := GameSession.start_for_party(first, [HeroCatalog.DEFAULT_HERO_ID], false, _rng(100), true, null, -7)
	var test_b := GameSession.start_for_party(first, [HeroCatalog.DEFAULT_HERO_ID], false, _rng(200), true, null, -7)
	assert(test_a != null and test_b != null and test_a.generated_reward_instances(first.map_id) == test_b.generated_reward_instances(first.map_id))
	assert(test_a.progress_snapshot().is_empty() and first.to_dict() == before)
	var loadout := GameSession.create_forecast_party([HeroCatalog.DEFAULT_HERO_ID])
	loadout._receive_item("key", 1)
	var loadout_state := loadout.party_state_snapshot()
	var test_loadout := GameSession.start_for_party(first, [HeroCatalog.DEFAULT_HERO_ID], false, _rng(200), true, null, -7, loadout_state)
	assert(test_loadout != null and test_loadout.carried_items.get("key") == 1 and test_loadout.party_state_snapshot() == loadout_state)
	assert(GameSession.start_for(second, HeroCatalog.DEFAULT_HERO_ID, false, _rng(99), CancelDuringRewards.new()) == null)
	var config_map := DungeonMap.from_dict(_json(first.to_dict()))
	assert(config_map != null and config_map.random_treasure_configuration().enabled)
	assert(config_map.random_treasure_configuration().parameters.to_dict() == first.random_treasure_configuration().parameters.to_dict())
	await _test_panel()
	print("Dungeon reward session: OK; generated ", rewards.size(), ", next ", next_rewards.size())
	quit()


func _json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func _test_panel() -> void:
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var map := _map("reward_ui", false)
	editor._set_map(map)
	assert(editor._treasure_settings_panel == null)
	editor._open_settings()
	var panel: EditorTreasurePanel = editor._treasure_settings_panel
	assert(not panel._enabled.button_pressed and not panel._form.visible)
	panel._enabled.button_pressed = true
	panel._advanced.button_pressed = true
	panel._form._fields["max_sources"].get_line_edit().text = "3"
	panel._form.select_sources(["weapon_rack"])
	DungeonPopulationSettingsForm.select_distribution(panel._distribution, "uniform")
	panel._apply()
	var configuration := map.random_treasure_configuration()
	assert(configuration.enabled and configuration.source_ids == ["weapon_rack"] and configuration.distribution_id == "uniform")
	assert(configuration.parameters.to_dict().settings.max_sources == 3)
	assert(not map.random_population_configuration().enabled)
	var saved: DungeonMap = editor._read_map(editor._current_map_save_path())
	assert(saved != null and saved.random_treasure_configuration().parameters.to_dict() == configuration.parameters.to_dict())
	assert(saved.random_treasure_configuration().source_ids == configuration.source_ids)
	editor._settings_dialog.hide()
	editor._open_settings()
	assert(panel._enabled.button_pressed and panel._form.source_ids() == ["weapon_rack"])
	panel._enabled.button_pressed = false
	panel._apply()
	assert(not map.random_treasure_configuration().enabled)
	editor.queue_free()
	await process_frame
	storage.cleanup()
