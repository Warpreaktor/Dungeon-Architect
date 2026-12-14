extends SceneTree


func _initialize() -> void:
	_test_catalog()
	_test_independent_budgets()
	_test_scaled_values()
	_test_filters()
	_test_snapshot()
	_test_invalid()
	print("Dungeon treasure parameters: OK")
	quit()


func _parameters(overrides: Dictionary = {}, id: String = DungeonTreasureCatalog.DEFAULT_PROFILE_ID) -> DungeonTreasureParameters:
	var result := DungeonTreasureParameters.prepare(id, overrides)
	assert(result.ok, str(result))
	return result.parameters


func _test_catalog() -> void:
	var ids := DungeonTreasureCatalog.list_ids()
	assert(ids == ["crumbs", "stashes", "treasury", "dragon_hoard"])
	assert(DungeonTreasureCatalog.definition("missing") == null)
	assert(DungeonTreasureCatalog.definition("../crumbs") == null)
	var previous_count := -1
	var previous_budget := -1.0
	var reference_budget := 100.0
	for id in ids:
		var profile := DungeonTreasureCatalog.definition(id)
		assert(profile != null and profile.validation_error().is_empty())
		var parameters := _parameters({}, id)
		var count := parameters.source_target(1000)
		var budget := parameters.value_budget(reference_budget)
		assert(count > previous_count and budget > previous_budget)
		assert(parameters.source_target(0) == 0 and parameters.value_budget(0.0) == 0.0)
		assert(parameters.item_value_ceiling(reference_budget) == reference_budget)
		previous_count = count
		previous_budget = budget
		print("%s: sources=%d relative_budget=%.2f" % [profile.display_name, count, budget / reference_budget])


func _test_independent_budgets() -> void:
	var baseline := _parameters()
	var density := _parameters({"source_density": 0.4, "max_sources": 3})
	assert(density.source_target(1000) == 3 and density.source_target(2) <= 2)
	assert(density.value_budget(200.0) == baseline.value_budget(200.0))
	assert(density.item_value_ceiling(40.0) == baseline.item_value_ceiling(40.0))
	var budget := _parameters({"budget_multiplier": 4.0})
	assert(budget.source_target(1000) == baseline.source_target(1000))
	assert(budget.value_budget(200.0) == 800.0)
	assert(budget.item_value_ceiling(40.0) == baseline.item_value_ceiling(40.0))
	var quality := _parameters({"quality_ceiling": 0.25, "guarded_probability": 0.0})
	assert(quality.source_target(1000) == baseline.source_target(1000))
	assert(quality.value_budget(200.0) == baseline.value_budget(200.0))
	assert(quality.item_value_ceiling(40.0) == 10.0 and quality.guarded_probability() == 0.0)
	assert(_parameters({"source_density": 1.0}).source_target(120) == 120)
	assert(_parameters({"max_sources": 0}).source_target(120) == 0)
	assert(_parameters({"budget_multiplier": 0.0}).value_budget(200.0) == 0.0)


func _test_scaled_values() -> void:
	var parameters := _parameters({"quality_ceiling": 0.6}, "dragon_hoard")
	var progressive := DungeonDistributionCatalog.definition("progressive")
	var uniform := DungeonDistributionCatalog.definition("uniform")
	var item := ItemCatalog.get_item("armor_canvas_jacket")
	var original := DungeonRewardValue.evaluate_item(item)
	var stronger := item.duplicate(true) as ItemDefinition
	stronger.armor_bonus += 100
	var changed := DungeonRewardValue.evaluate_item(stronger)
	assert(changed.valid and changed.value > original.value)
	var ratio: float = changed.value / original.value
	assert(is_equal_approx(parameters.value_budget(changed.value), parameters.value_budget(original.value) * ratio))
	for depth in [0.0, 0.5, 1.0]:
		var ceiling := progressive.quality_ceiling(depth)
		assert(is_equal_approx(parameters.item_value_ceiling(changed.value, ceiling), parameters.item_value_ceiling(original.value, ceiling) * ratio))
		assert(parameters.item_value_ceiling(changed.value, ceiling) <= parameters.item_value_ceiling(changed.value, uniform.quality_ceiling(depth)))
	assert(parameters.item_value_ceiling(changed.value, progressive.quality_ceiling(0.0)) < parameters.item_value_ceiling(changed.value, progressive.quality_ceiling(1.0)))
	assert(DungeonRewardValue.evaluate_item(item) == original)
	var potion := ItemCatalog.get_item("potion_health_small")
	var improved := potion.duplicate(true) as ItemDefinition
	improved.healing_amount *= 100
	var base_value: float = DungeonRewardValue.evaluate_item(potion).value
	var improved_value: float = DungeonRewardValue.evaluate_item(improved).value
	assert(improved_value > base_value)
	assert(is_equal_approx(parameters.value_budget(improved_value) / parameters.value_budget(base_value), improved_value / base_value))


func _test_filters() -> void:
	var baseline := _parameters()
	for item_id in ItemCatalog.all_ids():
		var item := ItemCatalog.get_item(item_id)
		assert(baseline.allows_item(item_id) == (ItemCatalog.list_ids().has(item_id) and item.category != ItemDefinition.Category.QUEST))
	assert(not baseline.allows_item("key") and not baseline.allows_item("burolom_drill"))
	var params := _parameters({"category_weights": {"equipment": 2.0, "currency": 1.0},
		"equipment_slot_weights": {"body": 0.5, "head": 0.0}, "item_limits": {"armor_canvas_jacket": 2, "gold": 0}})
	assert(params.item_weight("armor_canvas_jacket") == 1.0 and params.allows_item("armor_canvas_jacket"))
	assert(not params.allows_item("helmet_canvas_hood") and not params.allows_item("potion_health_small") and not params.allows_item("gold"))
	assert(params.remaining_item_quantity("armor_canvas_jacket", 0) == 2 and params.remaining_item_quantity("armor_canvas_jacket", 1) == 1)
	assert(params.remaining_item_quantity("armor_canvas_jacket", 2) == 0 and params.remaining_item_quantity("armor_canvas_jacket", 3) == 0)
	assert(params.remaining_item_quantity("armor_leather_vest", 2) == -1)
	assert(params.remaining_item_quantity("missing", 0) == 0)
	assert(_parameters({"category_weights": {}}).allowed_item_ids().is_empty())
	var ids := params.allowed_item_ids()
	assert(ids.has("armor_canvas_jacket") and not ids.has("gold"))
	var sorted := ids.duplicate()
	sorted.sort()
	assert(ids == sorted)


func _test_snapshot() -> void:
	var profile := DungeonTreasureCatalog.definition(DungeonTreasureCatalog.DEFAULT_PROFILE_ID)
	var original := profile.settings()
	var weights := {"currency": 3.0}
	var limits := {"gold": 10}
	var parameters := _parameters({"category_weights": weights, "item_limits": limits, "max_sources": 12})
	weights.currency = 0.0
	limits.gold = 0
	assert(parameters.item_weight("gold") == 3.0 and parameters.item_limit("gold") == 10)
	var snapshot := parameters.to_dict()
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(snapshot))
	var restored := DungeonTreasureParameters.restore(decoded)
	assert(restored.ok and restored.parameters.to_dict() == snapshot)
	decoded.settings.equipment_slot_weights["weapon"] = 2.0
	decoded.settings.item_limits["sword"] = 3
	var migrated := DungeonTreasureParameters.restore(decoded)
	assert(migrated.ok and migrated.parameters.to_dict() == snapshot)
	snapshot.settings.item_limits.gold = 0
	assert(parameters.item_limit("gold") == 10)
	assert(profile.settings() == original)
	assert(not DungeonTreasureParameters.restore({"profile_id": profile.profile_id, "settings": {}}).ok)


func _test_invalid() -> void:
	for overrides in [{"source_density": -0.1}, {"source_density": 1.1}, {"quality_ceiling": NAN}, {"guarded_probability": true},
		{"budget_multiplier": INF}, {"budget_multiplier": -1}, {"max_sources": -2}, {"max_sources": 1.5}, {"max_sources": "10"},
		{"category_weights": {"quest": 1}}, {"category_weights": {"unknown": 1}}, {"category_weights": {"equipment": -1}},
		{"equipment_slot_weights": {"none": 1}}, {"equipment_slot_weights": {"weapon": INF}},
		{"category_weights": {"equipment": 1e200}, "equipment_slot_weights": {"body": 1e200}},
		{"item_limits": {"missing": 1}}, {"item_limits": {"key": 1}}, {"item_limits": {"gold": -1}}, {"item_limits": {"gold": 1.5}},
		{"distribution_id": "progressive"}, {"monster_density": 0.5}]:
		assert(not DungeonTreasureParameters.prepare(DungeonTreasureCatalog.DEFAULT_PROFILE_ID, overrides).ok, str(overrides))
	var params := _parameters()
	assert(params.source_target(-1) == -1 and params.value_budget(NAN) == -1.0 and params.value_budget(-1.0) == -1.0)
	assert(params.item_value_ceiling(-1.0) == -1.0 and params.item_value_ceiling(1.0, 1.1) == -1.0)
	assert(_parameters({"budget_multiplier": 1e200}).value_budget(1e200) == -1.0)
