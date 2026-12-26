extends SceneTree


func _initialize() -> void:
	_test_profiles()
	_test_catalog()
	_test_overrides_and_round_trip()
	_test_invalid_settings()
	print("Dungeon trap parameters: OK")
	quit()


func _test_profiles() -> void:
	var ids := ["creaking_floorboards", "cunning_traps", "toothed_dungeon", "sapper_nightmare"]
	assert(DungeonTrapCatalog.list_ids().filter(func(id: String) -> bool: return id in ids) == ids)
	var previous_target := -1
	var previous_budget := -1.0
	var previous_distance := DungeonMap.MAX_SIZE * DungeonMap.MAX_SIZE
	var previous_patterns := 0
	for id in ids:
		var profile := DungeonTrapCatalog.definition(id)
		assert(profile != null and profile.validation_error().is_empty())
		var result := DungeonTrapParameters.prepare(id)
		assert(result.ok)
		var parameters: DungeonTrapParameters = result.parameters
		assert(parameters.trap_target(1000) > previous_target)
		assert(parameters.danger_budget(100.0) > previous_budget)
		assert(profile.trap_min_distance <= previous_distance)
		assert(parameters.allowed_pattern_ids().size() >= previous_patterns)
		assert(profile.reward_guard_probability < 1.0 and profile.door_guard_probability < 1.0)
		assert(profile.entrance_protection_distance > 0)
		assert(parameters.trap_target(0) == 0)
		assert(parameters.danger_budget(0.0) == 0.0)
		assert(parameters.to_dict() == {"profile_id": id, "settings": profile.settings()})
		previous_target = parameters.trap_target(1000)
		previous_budget = parameters.danger_budget(100.0)
		previous_distance = profile.trap_min_distance
		previous_patterns = parameters.allowed_pattern_ids().size()
		print("%s: %d / 1000, budget %.2f, patterns %d" % [id, previous_target, previous_budget, previous_patterns])
	assert(DungeonTrapCatalog.definition("creaking_floorboards").pattern_weights["double_trap"] == 0.0)
	assert(DungeonTrapCatalog.definition("sapper_nightmare").pattern_weights["double_trap"] > 0.0)


func _test_catalog() -> void:
	assert(TrapCatalog.definition("unknown") == null)
	assert(TrapCatalog.get_trap("unknown").trap_id == TrapCatalog.DEFAULT_TRAP_ID)
	assert(TrapCatalog.definition(SlidingPlates.TRIGGER) != null)
	assert(not DungeonTrapCatalog.is_eligible(SlidingPlates.TRIGGER))
	assert(not DungeonTrapCatalog.is_eligible("unknown"))
	assert("door_crossbow" in DungeonTrapCatalog.eligible_trap_ids("door"))
	assert("door_crossbow" not in DungeonTrapCatalog.eligible_trap_ids("floor"))
	assert("spikes" in DungeonTrapCatalog.eligible_trap_ids("floor"))
	assert("stone_slab" in DungeonTrapCatalog.eligible_trap_ids("floor"))
	assert("spikes" not in DungeonTrapCatalog.eligible_trap_ids("door"))
	assert(TrapCatalog.definition("stone_slab").placement_constraint == "narrow_passage")
	for resource_id in ResourceCatalog.list_ids(TrapCatalog.DIRECTORY):
		var trap := ResourceCatalog.load_by_id(TrapCatalog.DIRECTORY, resource_id) as TrapDefinition
		assert(TrapCatalog.definition(trap.trap_id) == trap)
	var custom := TrapDefinition.new()
	custom.trap_id = "new_trap"
	custom.display_name = "Ловушка"
	assert(not DungeonTrapCatalog.supports_definition(custom))
	custom.generation_placement_supported = true
	assert(DungeonTrapCatalog.supports_definition(custom))
	custom.blocks_path = true
	assert(not DungeonTrapCatalog.supports_definition(custom))
	custom.blocks_path = false
	custom.placement_constraint = "special_geometry"
	assert(not DungeonTrapCatalog.supports_definition(custom))
	custom.placement_constraint = "any"
	custom.generation_weight = NAN
	assert(not DungeonTrapCatalog.supports_definition(custom))
	custom.generation_weight = 1.0
	custom.dedicated_tool = true
	assert(not DungeonTrapCatalog.supports_definition(custom))


func _test_overrides_and_round_trip() -> void:
	var overrides := {"distribution_id": "progressive", "trap_weights": {"spikes": 2, "door_crossbow": 0}, "pattern_weights": {"corridor_single": 2}, "density": 0.1, "max_traps": 5}
	var original := DungeonTrapCatalog.definition("cunning_traps").settings()
	var result := DungeonTrapParameters.prepare("cunning_traps", overrides)
	assert(result.ok)
	var parameters: DungeonTrapParameters = result.parameters
	assert(parameters.allowed_trap_ids() == ["spikes"])
	assert(parameters.allowed_trap_ids("door").is_empty())
	assert(parameters.trap_target(1000) == 5)
	assert(parameters.trap_target(20) == 2)
	assert(parameters.trap_target(-1) == -1)
	assert(parameters.trap_weight("spikes") == 2.0 and parameters.trap_weight("stone_slab") == 0.0)
	assert(parameters.allowed_pattern_ids() == ["corridor_single"])
	assert(parameters.pattern_weight("door") == 0.0)
	assert(DungeonTrapCatalog.definition("cunning_traps").settings() == original)
	var snapshot := parameters.to_dict()
	var parsed: Variant = JSON.parse_string(JSON.stringify(snapshot))
	var restored := DungeonTrapParameters.restore(parsed)
	assert(restored.ok and restored.parameters.to_dict() == snapshot)
	var legacy := snapshot.duplicate(true)
	legacy.settings.erase("door_guard_probability")
	assert(DungeonTrapParameters.restore(legacy).parameters.to_dict() == snapshot)
	overrides.trap_weights["spikes"] = 0
	assert(parameters.trap_weight("spikes") == 2.0)
	snapshot.settings.trap_weights["spikes"] = 0
	assert(parameters.trap_weight("spikes") == 2.0)
	for override in [{"enabled": false}, {"trap_weights": {}}, {"trap_weights": {"spikes": 0}}, {"pattern_weights": {}}, {"max_traps": 0}]:
		var empty := DungeonTrapParameters.prepare("cunning_traps", override)
		assert(empty.ok and empty.parameters.trap_target(1000) == 0)
	var disabled: DungeonTrapParameters = DungeonTrapParameters.prepare("cunning_traps", {"enabled": false}).parameters
	assert(disabled.danger_budget(100.0) == 0.0 and disabled.allowed_trap_ids().is_empty() and disabled.allowed_pattern_ids().is_empty())


func _test_invalid_settings() -> void:
	assert(not DungeonTrapParameters.prepare("unknown").ok)
	assert(not DungeonTrapParameters.prepare("../cunning_traps").ok)
	for override in [
		{"enabled": 1}, {"density": -0.01}, {"density": true}, {"density": INF}, {"density": 1.01},
		{"danger_budget_multiplier": NAN}, {"danger_budget_multiplier": -1}, {"max_traps": 0.5},
		{"trap_min_distance": -1}, {"safe_after_combat_distance": 2.5}, {"entrance_protection_distance": 1000000000},
		{"max_consecutive_pattern_repeats": 0}, {"max_consecutive_type_repeats": 1.5},
		{"monster_combination_probability": 1.1}, {"reward_guard_probability": -0.1}, {"door_guard_probability": 1.1},
		{"distribution_id": "unknown"}, {"unknown_field": 0}, {"trap_weights": []},
		{"trap_weights": {"unknown": 1}}, {"trap_weights": {SlidingPlates.TRIGGER: 1}},
		{"trap_weights": {"spikes": -1}}, {"trap_weights": {"spikes": NAN}},
		{"trap_weights": {"spikes": 1e308, "stone_slab": 1e308}},
		{"pattern_weights": {"Bad ID": 1}}, {"pattern_weights": {"corridor_single": INF}}, {"pattern_weights": {"door": -1}}
	]:
		assert(not DungeonTrapParameters.prepare("cunning_traps", override).ok, str(override))
	var parameters: DungeonTrapParameters = DungeonTrapParameters.prepare().parameters
	assert(parameters.danger_budget(-1.0) == -1.0)
	assert(parameters.danger_budget(INF) == -1.0)
	var snapshot := parameters.to_dict()
	snapshot.settings.erase("enabled")
	assert(not DungeonTrapParameters.restore(snapshot).ok)
	assert(not DungeonTrapParameters.restore({}).ok)
	var profile := DungeonTrapCatalog.definition("cunning_traps").duplicate(true) as DungeonTrapProfile
	profile.trap_weight_overrides["unknown"] = 1.0
	assert(not profile.validation_error().is_empty())
