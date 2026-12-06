class_name DungeonPopulationPlacement
extends RefCounted


static func place(budget: Dictionary, parameters: DungeonPopulationParameters, seed_value: int, cancellation: GenerationCancellation = null) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return {"ok": false, "error": "cancelled"}
	if not budget.get("ok", false) or parameters == null:
		return {"ok": false, "error": "invalid_input"}
	var geometry := budget.get("geometry") as DungeonPopulationGeometry
	var settings: Dictionary = parameters.to_dict().get("settings", {})
	if geometry == null or not geometry.is_complete() or settings.is_empty():
		return {"ok": false, "error": "invalid_input"}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var selector := DungeonPopulationSpeciesSelector.create(parameters, rng.randi(), budget["retained_by_type"])
	var remaining: int = budget["new_count"]
	var danger_remaining: float = budget.get("danger_budget", -1.0)
	var danger_costs: Dictionary = budget.get("danger_costs", {})
	var encounters: Array[Dictionary] = []
	var occupied := {}
	var existing := geometry.monster_cells()
	for cell in existing:
		occupied[cell] = true
	var minimum_distance: int = settings["encounter_min_distance"]
	var distances := {}
	if remaining > 0:
		update_distances(geometry, existing, minimum_distance, distances, cancellation)
	var distribution := budget.get("distribution") as DungeonPopulationDistribution
	if distribution == null or not distribution.is_complete():
		return {"ok": false, "error": "invalid_distribution"}
	var candidates := distribution.ordered_cells(rng.randi(), cancellation)
	for cell in candidates:
		if GenerationCancellation.requested(cancellation):
			return {"ok": false, "error": "cancelled"}
		if remaining <= 0 or encounters.size() >= int(budget["new_encounters"]):
			break
		if not can_place(geometry, cell, occupied, distances):
			continue
		var info := geometry.cell_info(cell)
		var kind: String = info["kind"]
		var quality := distribution.quality_at(cell)
		var group_limit := mini(remaining, distribution.group_limit_at(cell, int(settings["max_group_size"])))
		var requested := 1
		if supports_group_at(geometry, cell) and group_limit > 1 and rng.randf() < float(settings["group_probability"]) * quality:
			requested = draw_group_size(rng, group_limit, settings.get("group_size_weights", {}))
		var party := selector.draw_encounter(kind, requested, quality, danger_remaining, danger_costs)
		if party.is_empty():
			continue
		encounters.append({"cell": cell, "party": party})
		remaining -= party.size()
		if danger_remaining >= 0.0:
			for id in party:
				danger_remaining -= float(danger_costs.get(id, 0))
		occupied[cell] = true
		update_distances(geometry, [cell], minimum_distance, distances, cancellation)
	if GenerationCancellation.requested(cancellation):
		return {"ok": false, "error": "cancelled"}
	return {
		"ok": true,
		"encounters": encounters,
		"planned_count": budget["new_count"],
		"placed_count": int(budget["new_count"]) - remaining
	}


static func draw_group_size(rng: RandomNumberGenerator, limit: int, weights: Dictionary) -> int:
	if weights.is_empty():
		return rng.randi_range(2, limit)
	var total := 0.0
	for size in range(2, limit + 1):
		total += float(weights.get(str(size), 0.0))
	if total <= 0.0:
		return 1
	var roll := rng.randf() * total
	for size in range(2, limit + 1):
		roll -= float(weights.get(str(size), 0.0))
		if roll < 0.0:
			return size
	return 1


static func can_place(geometry: DungeonPopulationGeometry, cell: Vector2i, occupied: Dictionary, distances: Dictionary) -> bool:
	return geometry.is_candidate(cell) and not occupied.has(cell) and not distances.has(cell) and not _narrow_neighbor(geometry, cell, occupied)


static func supports_group_at(geometry: DungeonPopulationGeometry, cell: Vector2i) -> bool:
	var info := geometry.cell_info(cell)
	return info.get("kind") == DungeonPopulationGeometry.ROOM and int(info.get("width", 0)) > 1 and not info.get("mandatory_route", false)


static func _narrow_neighbor(geometry: DungeonPopulationGeometry, cell: Vector2i, occupied: Dictionary) -> bool:
	var narrow := int(geometry.cell_info(cell)["width"]) <= 1
	for direction: Vector2i in DungeonPopulationGeometry.DIRECTIONS:
		var neighbor := cell + direction
		if occupied.has(neighbor) and (narrow or int(geometry.cell_info(neighbor).get("width", 0)) <= 1):
			return true
	return false


static func update_distances(geometry: DungeonPopulationGeometry, sources: Array[Vector2i], minimum: int, distances: Dictionary, cancellation: GenerationCancellation = null) -> void:
	if minimum <= 0:
		return
	var queue: Array[Vector2i] = []
	for cell in sources:
		if distances.get(cell, -1) != 0:
			distances[cell] = 0
			queue.append(cell)
	var head := 0
	while head < queue.size():
		if head % 256 == 0 and GenerationCancellation.requested(cancellation):
			return
		var cell := queue[head]
		head += 1
		var distance: int = distances[cell]
		if distance + 1 >= minimum or (distance > 0 and geometry.is_route_terminal(cell)):
			continue
		for neighbor in geometry.route_neighbors(cell):
			if int(distances.get(neighbor, minimum)) <= distance + 1:
				continue
			distances[neighbor] = distance + 1
			queue.append(neighbor)
