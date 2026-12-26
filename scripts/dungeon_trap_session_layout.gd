class_name DungeonTrapSessionLayout
extends RefCounted

const ALGORITHM_VERSION := 4


static func empty() -> Dictionary:
	return {"initialized": true, "floor_traps": [], "door_traps": []}


static func from_draft(draft: Dictionary, seed_value: int) -> Dictionary:
	var layout := empty()
	layout["seed"] = str(seed_value)
	layout["algorithm_version"] = ALGORITHM_VERSION
	for field in ["floor_traps", "door_traps"]:
		var id_key: String = "id" if field == "floor_traps" else "door_id"
		for placement: Dictionary in draft.get(field, []):
			var definition := TrapCatalog.definition(placement.trap_id)
			layout[field].append({
				id_key: placement[id_key], "trap_id": placement.trap_id,
				"x": placement.cell.x, "y": placement.cell.y,
				"settings": TrapCatalog.normalize_settings(definition, placement.get("settings", {}))
			})
			if placement.has("edge_axis"):
				layout[field].back()["edge_axis"] = placement.edge_axis
	return layout


static func restore(raw: Variant, floor_map: DungeonMap, population: Dictionary, rewards: Dictionary, require_settings: bool = false) -> Dictionary:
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
	if snapshot.sliding_plates_is_shifted() and snapshot.switch_sliding_plates({}).is_empty():
		return {}
	var occupied := {}
	var ids := {}
	for entity: Dictionary in snapshot.entities:
		ids[entity.id] = true
	for field in ["floor_traps", "door_traps"]:
		var floor_trap: bool = field == "floor_traps"
		var id_key: String = "id" if floor_trap else "door_id"
		for placement: Variant in raw[field]:
			if not placement is Dictionary or placement.size() != (5 if placement.has("settings") else 4) + int(placement.has("edge_axis")) or not placement.get(id_key) is String or placement[id_key].is_empty() or not placement.get("trap_id") is String:
				return {}
			if placement.has("edge_axis") and (not floor_trap or placement.edge_axis not in ["x", "y"]):
				return {}
			if not ProgressSnapshotCodec._valid_cell([placement.get("x"), placement.get("y")], snapshot):
				return {}
			var cell := Vector2i(int(placement.x), int(placement.y))
			var definition := TrapCatalog.definition(placement.trap_id)
			if definition == null or definition.trap_id == SlidingPlates.TRIGGER or not definition.can_attach_to("edge" if floor_trap and placement.has("edge_axis") else ("floor" if floor_trap else "door")):
				return {}
			var settings: Variant = placement.get("settings", null)
			if placement.has("settings"):
				if not settings is Dictionary or settings.size() != 1 or not settings.get("hidden") is bool:
					return {}
			elif require_settings:
				return {}
			else:
				settings = TrapCatalog.normalize_settings(definition, {})
			if occupied.has(cell) or snapshot.get_terrain(cell.x, cell.y) != "floor" or snapshot.sliding_plates_reserves(cell) or (not snapshot.trap_placement_error(definition, cell).is_empty() if definition.placement != "edge" else not snapshot.edge_trap_error(cell, cell + DungeonMap.edge_direction(str(placement.get("edge_axis", "")))).is_empty()):
				return {}
			var entities := snapshot.entities_at(cell.x, cell.y)
			if floor_trap:
				if ids.has(placement.id) or not entities.is_empty():
					return {}
				ids[placement.id] = true
				if definition.placement == "edge" and not snapshot.place_edge_trap(placement.trap_id, cell, cell + DungeonMap.edge_direction(str(placement.edge_axis)), settings, placement.id, DungeonTrapOrigin.SESSION):
					return {}
			else:
				if entities.size() != 1 or entities[0].get("type") != "door" or entities[0].id != placement.door_id or DungeonMap.is_secret_door(entities[0]) or entities[0].properties.has("trap"):
					return {}
			occupied[cell] = true
			layout[field].append({id_key: placement[id_key], "trap_id": placement.trap_id, "x": cell.x, "y": cell.y, "settings": settings.duplicate(true)})
			if placement.has("edge_axis"):
				layout[field].back()["edge_axis"] = placement.edge_axis
	return layout


static func materialize(floor_map: DungeonMap, layout: Dictionary) -> DungeonMap:
	if layout.floor_traps.is_empty() and layout.door_traps.is_empty():
		return floor_map
	var copy := floor_map.copy_for_population()
	var shifted := copy.sliding_plates_is_shifted()
	if shifted and copy.switch_sliding_plates({}).is_empty():
		return null
	for placement: Dictionary in layout.floor_traps:
		if placement.has("edge_axis"):
			var cell := Vector2i(placement.x, placement.y)
			if not copy.place_edge_trap(placement.trap_id, cell, cell + DungeonMap.edge_direction(str(placement.edge_axis)), placement.settings, placement.id, DungeonTrapOrigin.SESSION):
				return null
			continue
		if not copy.place_entity("trap", placement.x, placement.y, {"trap_id": placement.trap_id}, placement.id):
			return null
		for entity: Dictionary in copy.entities_at(placement.x, placement.y):
			if entity.id == placement.id:
				entity.properties.merge(placement.settings, true)
				entity.properties[DungeonTrapOrigin.KEY] = DungeonTrapOrigin.SESSION
	for placement: Dictionary in layout.door_traps:
		if not copy.attach_door_trap(placement.door_id, placement.trap_id):
			return null
		for entity: Dictionary in copy.entities_at(placement.x, placement.y):
			if entity.id == placement.door_id:
				entity.properties.trap.merge(placement.settings, true)
				entity.properties.trap[DungeonTrapOrigin.KEY] = DungeonTrapOrigin.SESSION
	if shifted and copy.switch_sliding_plates({}).is_empty():
		return null
	return copy
