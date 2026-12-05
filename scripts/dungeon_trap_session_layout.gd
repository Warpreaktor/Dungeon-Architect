class_name DungeonTrapSessionLayout
extends RefCounted


static func empty() -> Dictionary:
	return {"initialized": true, "floor_traps": [], "door_traps": []}


static func from_draft(draft: Dictionary, seed_value: int) -> Dictionary:
	var layout := empty()
	layout["seed"] = str(seed_value)
	layout["algorithm_version"] = DungeonTrapGenerationService.ALGORITHM_VERSION
	for placement: Dictionary in draft.get("floor_traps", []):
		layout.floor_traps.append({"id": placement.id, "trap_id": placement.trap_id, "x": placement.cell.x, "y": placement.cell.y})
	for placement: Dictionary in draft.get("door_traps", []):
		layout.door_traps.append({"door_id": placement.door_id, "trap_id": placement.trap_id, "x": placement.cell.x, "y": placement.cell.y})
	return layout


static func restore(raw: Variant, floor_map: DungeonMap, population: Dictionary, rewards: Dictionary) -> Dictionary:
	if not raw is Dictionary or not raw.get("initialized") is bool or not raw.initialized or not raw.get("floor_traps") is Array or not raw.get("door_traps") is Array:
		return {}
	if raw.has("seed") != raw.has("algorithm_version"):
		return {}
	if raw.has("seed") and (not ProgressSnapshotCodec.valid_random_integer(raw.seed) or not ProgressSnapshotCodec._is_integer(raw.algorithm_version) or raw.algorithm_version < 1):
		return {}
	var count: int = raw.floor_traps.size() + raw.door_traps.size()
	if count > floor_map.width * floor_map.height or (count > 0 and not raw.has("seed")):
		return {}
	var layout := empty()
	if raw.has("seed"):
		layout["seed"] = raw.seed
		layout["algorithm_version"] = int(raw.algorithm_version)
	if count == 0:
		return layout
	var snapshot := DungeonFloorGenerationSnapshot.create(floor_map, population, rewards)
	var occupied := {}
	var ids := {}
	for entity: Dictionary in snapshot.entities:
		ids[entity.id] = true
	for field in ["floor_traps", "door_traps"]:
		var floor_trap: bool = field == "floor_traps"
		var id_key: String = "id" if floor_trap else "door_id"
		for placement: Variant in raw[field]:
			if not placement is Dictionary or placement.size() != 4 or not placement.get(id_key) is String or placement[id_key].is_empty() or not placement.get("trap_id") is String:
				return {}
			if not ProgressSnapshotCodec._valid_cell([placement.get("x"), placement.get("y")], snapshot):
				return {}
			var cell := Vector2i(int(placement.x), int(placement.y))
			var definition := TrapCatalog.definition(placement.trap_id)
			if not DungeonTrapCatalog.supports_definition(definition) or not definition.can_attach_to("floor" if floor_trap else "door"):
				return {}
			if occupied.has(cell) or snapshot.get_terrain(cell.x, cell.y) != "floor" or snapshot.sliding_plates_reserves(cell) or not snapshot.trap_placement_error(definition, cell).is_empty():
				return {}
			var entities := snapshot.entities_at(cell.x, cell.y)
			if floor_trap:
				if ids.has(placement.id) or not entities.is_empty():
					return {}
				ids[placement.id] = true
			else:
				if entities.size() != 1 or entities[0].get("type") != "door" or entities[0].id != placement.door_id or DungeonMap.is_secret_door(entities[0]) or entities[0].properties.has("trap"):
					return {}
			occupied[cell] = true
			layout[field].append({id_key: placement[id_key], "trap_id": placement.trap_id, "x": cell.x, "y": cell.y})
	return layout


static func materialize(floor_map: DungeonMap, layout: Dictionary) -> DungeonMap:
	if layout.floor_traps.is_empty() and layout.door_traps.is_empty():
		return floor_map
	var draft := {"floor_traps": [], "door_traps": []}
	var generated_ids := {}
	for field in ["floor_traps", "door_traps"]:
		for placement: Dictionary in layout[field]:
			var record := placement.duplicate()
			record["cell"] = Vector2i(placement.x, placement.y)
			draft[field].append(record)
			generated_ids[placement.get("id", placement.get("door_id"))] = true
	var copy := DungeonTrapGenerationService.materialize_draft(floor_map, draft)
	if copy == null:
		return null
	for entity: Dictionary in copy.entities:
		if not generated_ids.has(entity.id):
			continue
		if entity.type == "trap":
			entity.properties[DungeonTrapOrigin.KEY] = DungeonTrapOrigin.SESSION
		else:
			entity.properties.trap[DungeonTrapOrigin.KEY] = DungeonTrapOrigin.SESSION
	return copy
