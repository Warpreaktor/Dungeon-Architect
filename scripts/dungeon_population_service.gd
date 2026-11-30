class_name DungeonPopulationService
extends RefCounted

const ALGORITHM_VERSION := 5


static func generate(map_snapshot: DungeonMap, parameters: DungeonPopulationParameters, seed_value: int, replace_editor: bool = false, additional_entrances: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null) -> Dictionary:
	var input := _prepare(map_snapshot, parameters, replace_editor, additional_entrances, reserved_cells, initial_keys, cancellation)
	if not input["ok"]:
		return _failure(input["error"], seed_value)
	var budget: Dictionary = input["budget"]
	var placement := DungeonPopulationPlacement.place(budget, parameters, seed_value, cancellation)
	if not placement["ok"]:
		return _failure(placement["error"], seed_value)
	var encounters: Array[Dictionary] = placement["encounters"]
	var occupied_ids: Dictionary = input["ids"].duplicate()
	var serial := 0
	for encounter in encounters:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled", seed_value)
		var id := _entity_id(seed_value, serial)
		while occupied_ids.has(id):
			serial += 1
			id = _entity_id(seed_value, serial)
		encounter["id"] = id
		occupied_ids[id] = true
		serial += 1
	var draft := {
		"algorithm_version": ALGORITHM_VERSION,
		"distribution_id": parameters.to_dict()["settings"]["distribution_id"],
		"seed": seed_value,
		"encounters": encounters,
		"replace_ids": budget["replace_ids"],
		"retained_count": budget["retained_count"],
		"planned_count": placement["planned_count"],
		"placed_count": placement["placed_count"]
	}
	var validation := DungeonPopulationValidator.validate(budget, parameters, draft, input["ids"], cancellation)
	if not validation["ok"]:
		return _failure(validation["error"], seed_value, validation)
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled", seed_value)
	return {"ok": true, "seed": seed_value, "draft": draft, "validation": validation}


static func validate_draft(map_snapshot: DungeonMap, parameters: DungeonPopulationParameters, draft: Dictionary, replace_editor: bool = false, additional_entrances: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return DungeonPopulationValidator.failure("cancelled")
	if draft.get("algorithm_version") != ALGORITHM_VERSION or not draft.get("seed") is int:
		return DungeonPopulationValidator.failure("invalid_version_or_seed")
	var input := _prepare(map_snapshot, parameters, replace_editor, additional_entrances, reserved_cells, initial_keys, cancellation)
	if not input["ok"]:
		return DungeonPopulationValidator.failure(input["error"])
	return DungeonPopulationValidator.validate(input["budget"], parameters, draft, input["ids"], cancellation)


static func _prepare(map_snapshot: DungeonMap, parameters: DungeonPopulationParameters, replace_editor: bool, additional_entrances: Array[Vector2i], reserved_cells: Array[Vector2i], initial_keys: Dictionary, cancellation: GenerationCancellation) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return {"ok": false, "error": "cancelled"}
	if map_snapshot == null or parameters == null or parameters.to_dict().get("settings", {}).is_empty():
		return {"ok": false, "error": "invalid_input"}
	var ids := {}
	for entity in map_snapshot.entities:
		if GenerationCancellation.requested(cancellation):
			return {"ok": false, "error": "cancelled"}
		var id := str(entity["id"])
		if id.is_empty() or ids.has(id):
			return {"ok": false, "error": "invalid_source_ids"}
		ids[id] = true
	var entrances := additional_entrances
	if entrances.is_empty() and map_snapshot.find_entity_position("player_spawn") == DungeonPopulationGeometry.NO_CELL:
		var entry := _editor_fallback_entry(map_snapshot, reserved_cells, cancellation)
		if entry != DungeonPopulationGeometry.NO_CELL:
			entrances = [entry]
	var budget := DungeonPopulationBudget.calculate(map_snapshot, parameters, replace_editor, entrances, reserved_cells, initial_keys, cancellation)
	if not budget["ok"]:
		return budget
	return {"ok": true, "budget": budget, "ids": ids}


static func _editor_fallback_entry(map_snapshot: DungeonMap, reserved_cells: Array[Vector2i], cancellation: GenerationCancellation) -> Vector2i:
	var occupied := {}
	for entity in map_snapshot.entities:
		occupied[Vector2i(int(entity["x"]), int(entity["y"]))] = true
	for cell in reserved_cells:
		occupied[cell] = true
	for y in range(map_snapshot.height):
		if GenerationCancellation.requested(cancellation):
			return DungeonPopulationGeometry.NO_CELL
		for x in range(map_snapshot.width):
			var cell := Vector2i(x, y)
			if not occupied.has(cell) and map_snapshot.get_terrain(x, y) == "floor" and not map_snapshot.is_monster_wander_forbidden(cell) and not map_snapshot.sliding_plates_reserves(cell):
				return cell
	return DungeonPopulationGeometry.NO_CELL


static func _entity_id(seed_value: int, serial: int) -> String:
	return "population_%016x_%d" % [seed_value, serial]


static func _failure(error: String, seed_value: int, validation: Dictionary = {}) -> Dictionary:
	return {"ok": false, "error": error, "seed": seed_value, "validation": DungeonPopulationValidator.failure(error) if validation.is_empty() else validation}
