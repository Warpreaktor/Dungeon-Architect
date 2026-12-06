class_name DungeonPopulationBudget
extends RefCounted


static func calculate(map_data: DungeonMap, parameters: DungeonPopulationParameters, replace_editor: bool = false, additional_entrances: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], initial_keys: Dictionary = {}, cancellation: GenerationCancellation = null) -> Dictionary:
	if map_data == null or parameters == null:
		return {"ok": false, "error": "invalid_input"}
	var settings: Dictionary = parameters.to_dict().get("settings", {})
	if settings.is_empty():
		return {"ok": false, "error": "invalid_parameters"}
	if GenerationCancellation.requested(cancellation):
		return {"ok": false, "error": "cancelled"}
	var counts := {}
	var retained_count := 0
	var retained_encounters := 0
	var replaced_count := 0
	var replace_ids: Array[String] = []
	for entity in map_data.entities:
		if GenerationCancellation.requested(cancellation):
			return {"ok": false, "error": "cancelled"}
		if entity["type"] != "monster":
			continue
		var party := DungeonMap.monster_party_ids(entity)
		if replace_editor and MonsterPopulationOrigin.is_replaceable(entity):
			replace_ids.append(str(entity["id"]))
			replaced_count += party.size()
			continue
		retained_count += party.size()
		retained_encounters += 1
		for monster_id in party:
			counts[monster_id] = int(counts.get(monster_id, 0)) + 1
	var snapshot := map_data.copy_without_editor_population() if replace_editor else map_data
	var geometry := DungeonPopulationGeometry.analyze(snapshot, parameters, additional_entrances, reserved_cells, initial_keys, cancellation)
	if GenerationCancellation.requested(cancellation):
		return {"ok": false, "error": "cancelled"}
	if not geometry.is_complete():
		return {"ok": false, "error": "incomplete_geometry"}
	var area := geometry.area_cells()
	var area_count := area.size()
	var route_cells := 0
	for cell in area:
		if GenerationCancellation.requested(cancellation):
			return {"ok": false, "error": "cancelled"}
		if geometry.cell_info(cell)["kind"] != DungeonPopulationGeometry.ROOM:
			route_cells += 1
	var room_cells := area_count - route_cells
	var encounter_area := float(route_cells) + room_cells * float(settings["room_area_weight"])
	var target := floori(area_count * float(settings["density"]))
	var max_monsters: int = settings["max_monsters"]
	if max_monsters >= 0:
		target = mini(target, max_monsters)
	var distribution := DungeonPopulationDistribution.analyze(snapshot, geometry, settings, initial_keys, cancellation)
	if not distribution.is_complete():
		return {"ok": false, "error": "cancelled" if GenerationCancellation.requested(cancellation) else "incomplete_distribution"}
	var candidates := distribution.cells()
	var group_size := maxi(1, int(settings["max_group_size"])) if settings["group_probability"] > 0.0 else 1
	var slots_by_kind := {}
	var group_slots := 0
	for cell in candidates:
		if GenerationCancellation.requested(cancellation):
			return {"ok": false, "error": "cancelled"}
		var kind: String = geometry.cell_info(cell)["kind"]
		slots_by_kind[kind] = int(slots_by_kind.get(kind, 0)) + 1
		if group_size > 1 and DungeonPopulationPlacement.supports_group_at(geometry, cell):
			group_slots += 1
	replace_ids.sort()
	var capacity := _capacity(candidates.size(), group_slots, group_size, settings, counts, slots_by_kind)
	var target_encounters := -1
	var new_encounters := candidates.size()
	if float(settings["encounter_density"]) >= 0.0:
		target_encounters = mini(target, ceili(encounter_area * float(settings["encounter_density"])))
		new_encounters = mini(new_encounters, maxi(0, target_encounters - retained_encounters))
	var danger_budget := -1.0
	var danger_costs := {}
	if float(settings.get("danger_per_cell", -1.0)) >= 0.0:
		var ids: Array = settings.monster_weights.keys()
		for id in counts:
			if id not in ids:
				ids.append(id)
		danger_costs = DungeonRouteDifficulty.species_difficulties(ids)
		danger_budget = area_count * float(settings.danger_per_cell)
		for id in counts:
			danger_budget -= float(danger_costs.get(id, 0)) * int(counts[id])
		danger_budget = maxf(0.0, danger_budget)
	var encounter_capacity := new_encounters + mini(new_encounters, group_slots) * (group_size - 1)
	return {
		"ok": true,
		"geometry": geometry,
		"distribution": distribution,
		"area_count": area_count,
		"route_cells": route_cells,
		"room_cells": room_cells,
		"encounter_area": encounter_area,
		"target_encounters": target_encounters,
		"retained_encounters": retained_encounters,
		"new_encounters": new_encounters,
		"candidate_count": candidates.size(),
		"target_count": target,
		"retained_count": retained_count,
		"retained_by_type": counts,
		"replaced_count": replaced_count,
		"replace_ids": replace_ids,
		"capacity": capacity,
		"danger_budget": danger_budget,
		"danger_costs": danger_costs,
		"new_count": mini(maxi(0, target - retained_count), mini(capacity, encounter_capacity))
	}


static func _capacity(slots: int, group_slots: int, group_size: int, settings: Dictionary, counts: Dictionary, slots_by_kind: Dictionary) -> int:
	var maximum := slots + group_slots * (group_size - 1)
	var normal := 0
	var exclusive := 0
	var limits: Dictionary = settings["monster_limits"]
	for monster_id in settings["monster_weights"]:
		var definition := MonsterCatalog.definition(monster_id)
		if definition == null or not MonsterCatalog.valid_encounter([definition]):
			continue
		var available := 0
		var can_group := DungeonPopulationCatalog.supports_group(definition) and DungeonPopulationCatalog.supports_cell_kind(definition, DungeonPopulationGeometry.ROOM)
		for kind: String in slots_by_kind:
			if DungeonPopulationCatalog.supports_cell_kind(definition, kind):
				available += int(slots_by_kind[kind])
				if can_group and kind == DungeonPopulationGeometry.ROOM:
					available += group_slots * (group_size - 1)
		if limits.has(monster_id):
			available = mini(available, maxi(0, int(limits[monster_id]) - int(counts.get(monster_id, 0))))
		if not can_group:
			exclusive = mini(slots, exclusive + available)
		else:
			normal = mini(maximum, normal + available)
	var grouped := mini(normal, group_slots * group_size)
	var used_slots := ceili(float(grouped) / group_size) + normal - grouped
	return normal + mini(exclusive, slots - used_slots)
