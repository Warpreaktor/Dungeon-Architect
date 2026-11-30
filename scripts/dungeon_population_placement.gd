class_name DungeonPopulationPlacement
extends RefCounted


static func place(budget: Dictionary, parameters: DungeonPopulationParameters, seed_value: int) -> Dictionary:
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
	var encounters: Array[Dictionary] = []
	var occupied := {}
	var existing := geometry.monster_cells()
	for cell in existing:
		occupied[cell] = true
	var minimum_distance: int = settings["encounter_min_distance"]
	var distances := {}
	if remaining > 0:
		_update_distances(geometry, existing, minimum_distance, distances)
	var candidates := geometry.candidates()
	for index in range(candidates.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var cell := candidates[index]
		candidates[index] = candidates[other]
		candidates[other] = cell
	for cell in candidates:
		if remaining <= 0:
			break
		if distances.has(cell) or _narrow_neighbor(geometry, cell, occupied):
			continue
		var info := geometry.cell_info(cell)
		var kind: String = info["kind"]
		var group_limit := mini(remaining, int(settings["max_group_size"]))
		var requested := 1
		if kind == DungeonPopulationGeometry.ROOM and int(info["width"]) > 1 and group_limit > 1 and rng.randf() < float(settings["group_probability"]):
			requested = rng.randi_range(2, group_limit)
		var party := selector.draw_encounter(kind, requested)
		if party.is_empty():
			continue
		encounters.append({"cell": cell, "party": party})
		remaining -= party.size()
		occupied[cell] = true
		_update_distances(geometry, [cell], minimum_distance, distances)
	return {
		"ok": true,
		"encounters": encounters,
		"planned_count": budget["new_count"],
		"placed_count": int(budget["new_count"]) - remaining
	}


static func _narrow_neighbor(geometry: DungeonPopulationGeometry, cell: Vector2i, occupied: Dictionary) -> bool:
	var narrow := int(geometry.cell_info(cell)["width"]) <= 1
	for direction: Vector2i in DungeonPopulationGeometry.DIRECTIONS:
		var neighbor := cell + direction
		if occupied.has(neighbor) and (narrow or int(geometry.cell_info(neighbor).get("width", 0)) <= 1):
			return true
	return false


static func _update_distances(geometry: DungeonPopulationGeometry, sources: Array[Vector2i], minimum: int, distances: Dictionary) -> void:
	if minimum <= 0:
		return
	var queue: Array[Vector2i] = []
	for cell in sources:
		if distances.get(cell, -1) != 0:
			distances[cell] = 0
			queue.append(cell)
	var head := 0
	while head < queue.size():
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
