class_name DungeonPopulationDistribution
extends RefCounted

var _spatial: DungeonSpatialDistribution
var _quality_floor := 0.0


static func analyze(map_data: DungeonMap, geometry: DungeonPopulationGeometry, settings: Dictionary, initial_keys: Dictionary, cancellation: GenerationCancellation = null) -> DungeonPopulationDistribution:
	var result := DungeonPopulationDistribution.new()
	result._quality_floor = float(settings.get("local_quality_floor", 0.0))
	var profile := DungeonDistributionCatalog.definition(settings["distribution_id"])
	if profile == null or GenerationCancellation.requested(cancellation):
		return result
	var difficulty: DungeonRouteDifficulty
	if profile.difficulty_influence > 0.0:
		difficulty = DungeonRouteDifficulty.analyze(map_data, geometry.entrances(), initial_keys, cancellation)
		if not difficulty.is_complete():
			return result
	var reward_neighbors := {}
	if profile.population_reward_affinity > 0.0 or profile.population_quiet_depth > 0.0:
		for entity in map_data.entities:
			if GenerationCancellation.requested(cancellation):
				return result
			if not DungeonRewardSourceCatalog.can_share_with_monster(entity) and entity["type"] not in ["potion", "gold"]:
				continue
			var cell := Vector2i(int(entity["x"]), int(entity["y"]))
			if geometry.depth_at(cell) < 0.0:
				continue
			for direction in DungeonPopulationGeometry.DIRECTIONS + [Vector2i.ZERO]:
				var neighbor: Vector2i = cell + direction
				var depth := geometry.depth_at(cell)
				reward_neighbors[neighbor] = minf(float(reward_neighbors.get(neighbor, 1.0)), depth)
	var candidates: Array[Vector2i] = []
	var multipliers := {}
	for cell in geometry.candidates():
		if GenerationCancellation.requested(cancellation):
			return result
		var depth := geometry.depth_at(cell)
		if profile.population_quiet_depth > 0.0 and (depth < profile.population_quiet_depth or float(reward_neighbors.get(cell, 1.0)) < profile.population_quiet_depth):
			continue
		candidates.append(cell)
		if reward_neighbors.has(cell):
			multipliers[cell] = 1.0 + profile.population_reward_affinity * (2.0 * float(reward_neighbors[cell]) - 1.0)
	var depth_at := func(cell: Vector2i) -> float:
		var depth := geometry.depth_at(cell)
		if difficulty == null or depth < 0.0:
			return depth
		return profile.effective_depth(depth, difficulty.relative_difficulty_at(cell))
	result._spatial = DungeonSpatialDistribution.analyze_depths(profile, candidates, depth_at, cancellation, multipliers)
	return result


func is_complete() -> bool:
	return _spatial != null and _spatial.is_complete()


func cells() -> Array[Vector2i]:
	return _spatial.cells() if is_complete() else []


func ordered_cells(seed_value: int, cancellation: GenerationCancellation = null) -> Array[Vector2i]:
	return _spatial.ordered_cells(seed_value, cancellation) if is_complete() else []


func quantity_share_at(cell: Vector2i) -> float:
	return _spatial.quantity_share_at(cell) if is_complete() else 0.0


func quality_at(cell: Vector2i) -> float:
	if not is_complete():
		return -1.0
	var quality := _spatial.quality_ceiling_at(cell)
	return lerpf(_quality_floor, 1.0, quality) if quality >= 0.0 else -1.0


func group_limit_at(cell: Vector2i, max_size: int) -> int:
	return 1 + ceili(float(maxi(0, max_size - 1)) * clampf(quality_at(cell), 0.0, 1.0))
