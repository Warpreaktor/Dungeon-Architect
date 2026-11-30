extends SceneTree


func _initialize() -> void:
	_test_catalog()
	_test_same_budget()
	_test_candidates()
	_test_zero_weights()
	_test_invalid_and_cancelled()
	_test_large()
	print("Dungeon spatial distribution: OK")
	quit()


func _test_catalog() -> void:
	assert(DungeonDistributionCatalog.list_ids().has("uniform"))
	assert(DungeonDistributionCatalog.list_ids().has("progressive"))
	assert(DungeonDistributionCatalog.definition("missing") == null)
	assert(DungeonDistributionCatalog.definition("../uniform") == null)
	var uniform := DungeonDistributionCatalog.definition(DungeonDistributionCatalog.DEFAULT_PROFILE_ID)
	var progressive := DungeonDistributionCatalog.definition("progressive")
	assert(uniform != null and progressive != null)
	assert(uniform.quantity_weight(0.0) > 0.0)
	assert(uniform.quality_ceiling(0.0) == uniform.quality_ceiling(1.0))
	var previous_quantity := progressive.quantity_weight(0.0)
	var previous_quality := progressive.quality_ceiling(0.0)
	for step in range(1, 101):
		var depth := step / 100.0
		assert(is_equal_approx(uniform.quantity_weight(depth), uniform.quantity_weight(0.0)))
		assert(is_equal_approx(uniform.quality_ceiling(depth), uniform.quality_ceiling(0.0)))
		var quantity := progressive.quantity_weight(depth)
		var quality := progressive.quality_ceiling(depth)
		assert(quantity >= previous_quantity and quality >= previous_quality)
		previous_quantity = quantity
		previous_quality = quality
	assert(progressive.quantity_weight(0.0) < progressive.quantity_weight(1.0))
	assert(progressive.quality_ceiling(0.0) < progressive.quality_ceiling(1.0))
	assert(progressive.quality_ceiling(1.0) == uniform.quality_ceiling(1.0))


func _test_same_budget() -> void:
	var dungeon := DungeonMap.create_blank(102, 3)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	var before := JSON.stringify(dungeon.to_dict())
	var progression := DungeonProgression.analyze(dungeon)
	var candidates := progression.reachable_cells()
	assert(candidates.size() == 100)
	var uniform := DungeonSpatialDistribution.analyze(progression, DungeonDistributionCatalog.definition("uniform"), candidates)
	var progressive := DungeonSpatialDistribution.analyze(progression, DungeonDistributionCatalog.definition("progressive"), candidates)
	assert(uniform.is_complete() and progressive.is_complete())
	var uniform_share := 0.0
	var progressive_share := 0.0
	var early_share := 0.0
	var late_share := 0.0
	for cell in candidates:
		uniform_share += uniform.quantity_share_at(cell)
		progressive_share += progressive.quantity_share_at(cell)
		if progression.depth_at(cell) < 0.25:
			early_share += progressive.quantity_share_at(cell)
		if progression.depth_at(cell) >= 0.75:
			late_share += progressive.quantity_share_at(cell)
	assert(is_equal_approx(uniform_share, 1.0) and is_equal_approx(progressive_share, 1.0))
	assert(late_share > early_share * 2.0)
	const BUDGET := 20
	const RUNS := 64
	var uniform_depth := 0.0
	var progressive_depth := 0.0
	for seed_value in range(RUNS):
		var uniform_order := uniform.ordered_cells(seed_value)
		var progressive_order := progressive.ordered_cells(seed_value)
		assert(uniform_order.size() == candidates.size() and progressive_order.size() == candidates.size())
		assert(uniform_order.slice(0, BUDGET).size() == progressive_order.slice(0, BUDGET).size())
		for cell in uniform_order.slice(0, BUDGET):
			uniform_depth += progression.depth_at(cell)
		for cell in progressive_order.slice(0, BUDGET):
			progressive_depth += progression.depth_at(cell)
	uniform_depth /= BUDGET * RUNS
	progressive_depth /= BUDGET * RUNS
	assert(absf(uniform_depth - 0.5) < 0.07)
	assert(progressive_depth > uniform_depth + 0.10)
	assert(progressive.quality_ceiling_at(candidates.front()) < uniform.quality_ceiling_at(candidates.front()))
	assert(progressive.quality_ceiling_at(candidates.back()) > progressive.quality_ceiling_at(candidates.front()))
	assert(progressive.ordered_cells(-9223372036854775807) == progressive.ordered_cells(-9223372036854775807))
	assert(progressive.ordered_cells(123) != progressive.ordered_cells(124))
	assert(JSON.stringify(dungeon.to_dict()) == before)
	print("Mean placement depth: uniform=%.3f progressive=%.3f, budget=%d" % [uniform_depth, progressive_depth, BUDGET])


func _test_candidates() -> void:
	var dungeon := DungeonMap.create_blank(12, 12)
	assert(dungeon.place_entity("player_spawn", 1, 1))
	for y in range(1, 11):
		dungeon.set_terrain(6, y, "wall")
	var progression := DungeonProgression.analyze(dungeon)
	var profile := DungeonDistributionCatalog.definition("progressive")
	var candidates: Array[Vector2i] = [Vector2i(1, 1), Vector2i(3, 5), Vector2i(3, 5), Vector2i(5, 10), Vector2i(7, 1), Vector2i(0, 0)]
	var distribution := DungeonSpatialDistribution.analyze(progression, profile, candidates)
	assert(distribution.is_complete())
	assert(distribution.cells() == [Vector2i(1, 1), Vector2i(3, 5), Vector2i(5, 10)])
	assert(distribution.quantity_share_at(Vector2i(7, 1)) == 0.0)
	assert(distribution.quality_ceiling_at(Vector2i(7, 1)) == -1.0)
	candidates.reverse()
	var reversed := DungeonSpatialDistribution.analyze(progression, profile, candidates)
	assert(distribution.ordered_cells(42) == reversed.ordered_cells(42))
	var copy := distribution.cells()
	copy.clear()
	assert(distribution.cells().size() == 3)
	var empty := DungeonSpatialDistribution.analyze(progression, profile, [])
	assert(empty.is_complete() and empty.ordered_cells(42).is_empty())


func _constant_curve(value: float) -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, value))
	curve.add_point(Vector2(1.0, value))
	return curve


func _test_zero_weights() -> void:
	var profile := DungeonDistributionProfile.new()
	profile.profile_id = "custom"
	profile.display_name = "Custom"
	profile.quantity_curve = _constant_curve(0.0)
	profile.quality_curve = _constant_curve(0.5)
	var progression := DungeonProgression.analyze(DungeonMap.create_blank(10, 3))
	var candidates := progression.reachable_cells()
	var zero := DungeonSpatialDistribution.analyze(progression, profile, candidates)
	assert(zero.is_complete())
	assert(zero.ordered_cells(0).size() == candidates.size())
	assert(is_equal_approx(zero.quantity_share_at(candidates.front()), 1.0 / candidates.size()))
	profile.quantity_curve.add_point(Vector2(0.5, 1.0))
	var mixed := DungeonSpatialDistribution.analyze(progression, profile, candidates)
	assert(mixed.is_complete())
	var ordered := mixed.ordered_cells(17)
	assert(ordered.size() == candidates.size())
	assert(mixed.quantity_share_at(ordered[0]) > 0.0)
	assert(mixed.quantity_share_at(ordered[-1]) == 0.0 and mixed.quantity_share_at(ordered[-2]) == 0.0)
	assert(zero.quality_ceiling_at(candidates.front()) == 0.5)
	assert(is_equal_approx(zero.quantity_share_at(candidates.front()), 1.0 / candidates.size()))


func _test_invalid_and_cancelled() -> void:
	var progression := DungeonProgression.analyze(DungeonMap.create_blank(8, 8))
	var candidates := progression.reachable_cells()
	var profile := DungeonDistributionCatalog.definition("uniform")
	assert(not DungeonSpatialDistribution.analyze(null, profile, candidates).is_complete())
	assert(not DungeonSpatialDistribution.analyze(progression, null, candidates).is_complete())
	var invalid := profile.duplicate(true) as DungeonDistributionProfile
	invalid.quantity_curve = Curve.new()
	assert(not invalid.validation_error().is_empty())
	assert(not DungeonSpatialDistribution.analyze(progression, invalid, candidates).is_complete())
	var cancellation := GenerationCancellation.new()
	cancellation.cancel()
	assert(not DungeonSpatialDistribution.analyze(progression, profile, candidates, cancellation).is_complete())
	var distribution := DungeonSpatialDistribution.analyze(progression, profile, candidates)
	assert(distribution.ordered_cells(42, cancellation).is_empty())
	assert(distribution.ordered_cells(42).size() == candidates.size())


func _test_large() -> void:
	var dungeon := DungeonMap.create_blank(256, 256)
	var progression := DungeonProgression.analyze(dungeon)
	assert(progression.is_complete())
	var candidates := progression.reachable_cells()
	var start := Time.get_ticks_msec()
	var distribution := DungeonSpatialDistribution.analyze(progression, DungeonDistributionCatalog.definition("progressive"), candidates)
	assert(distribution.is_complete())
	var ordered := distribution.ordered_cells(125)
	assert(ordered.size() == candidates.size())
	var unique := {}
	for cell in ordered:
		unique[cell] = true
	assert(unique.size() == candidates.size())
	print("Spatial distribution: %d candidates in %d ms" % [candidates.size(), Time.get_ticks_msec() - start])
