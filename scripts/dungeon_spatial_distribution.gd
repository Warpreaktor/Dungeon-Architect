class_name DungeonSpatialDistribution
extends RefCounted

var _complete := false
var _cells: Array[Vector2i] = []
var _weights: Dictionary = {}
var _quality: Dictionary = {}
var _total_weight := 0.0


static func analyze(progression: DungeonProgression, profile: DungeonDistributionProfile, candidates: Array[Vector2i], cancellation: GenerationCancellation = null) -> DungeonSpatialDistribution:
	if progression == null or not progression.is_complete():
		return DungeonSpatialDistribution.new()
	return analyze_depths(profile, candidates, progression.depth_at, cancellation)


static func analyze_depths(profile: DungeonDistributionProfile, candidates: Array[Vector2i], depth_at: Callable, cancellation: GenerationCancellation = null, weight_multipliers: Dictionary = {}) -> DungeonSpatialDistribution:
	var result := DungeonSpatialDistribution.new()
	if not depth_at.is_valid() or profile == null or not profile.validation_error().is_empty() or GenerationCancellation.requested(cancellation):
		return result
	for cell in candidates:
		if GenerationCancellation.requested(cancellation):
			return DungeonSpatialDistribution.new()
		if result._weights.has(cell):
			continue
		var depth := float(depth_at.call(cell))
		if depth == -1.0:
			continue
		if not is_finite(depth) or depth < 0.0 or depth > 1.0:
			return DungeonSpatialDistribution.new()
		var weight := profile.quantity_weight(depth) * float(weight_multipliers.get(cell, 1.0))
		var quality := profile.quality_ceiling(depth)
		if not is_finite(weight) or weight < 0.0 or not is_finite(quality):
			return DungeonSpatialDistribution.new()
		result._cells.append(cell)
		result._weights[cell] = weight
		result._quality[cell] = quality
	result._cells.sort_custom(_cell_before)
	for cell in result._cells:
		result._total_weight += float(result._weights[cell])
	if GenerationCancellation.requested(cancellation):
		return DungeonSpatialDistribution.new()
	result._complete = true
	return result


func is_complete() -> bool:
	return _complete


func cells() -> Array[Vector2i]:
	return _cells.duplicate()


func quantity_share_at(cell: Vector2i) -> float:
	if not _weights.has(cell):
		return 0.0
	if _total_weight == 0.0:
		return 1.0 / float(_cells.size())
	return float(_weights[cell]) / _total_weight


func quality_ceiling_at(cell: Vector2i) -> float:
	return float(_quality.get(cell, -1.0))


func ordered_cells(seed_value: int, cancellation: GenerationCancellation = null) -> Array[Vector2i]:
	var ordered: Array[Vector2i] = []
	if not _complete or GenerationCancellation.requested(cancellation):
		return ordered
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ranks: Dictionary = {}
	var zero_weight: Array[Vector2i] = []
	for cell in _cells:
		if GenerationCancellation.requested(cancellation):
			return []
		var weight: float = _weights[cell] if _total_weight > 0.0 else 1.0
		var roll := -log(maxf(rng.randf(), 0.000000000001))
		if weight > 0.0:
			ranks[cell] = roll / weight
			ordered.append(cell)
		else:
			ranks[cell] = roll
			zero_weight.append(cell)
	var rank_before := func(a: Vector2i, b: Vector2i) -> bool:
		var left: float = ranks[a]
		var right: float = ranks[b]
		return left < right if left != right else _cell_before(a, b)
	ordered.sort_custom(rank_before)
	zero_weight.sort_custom(rank_before)
	ordered.append_array(zero_weight)
	if GenerationCancellation.requested(cancellation):
		return []
	return ordered


static func _cell_before(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)
