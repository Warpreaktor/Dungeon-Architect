class_name DungeonPopulationValidator
extends RefCounted


static func validate(budget: Dictionary, parameters: DungeonPopulationParameters, draft: Dictionary, reserved_ids: Dictionary, cancellation: GenerationCancellation = null) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return failure("cancelled")
	if not budget.get("ok", false) or parameters == null:
		return failure("invalid_input")
	var geometry := budget.get("geometry") as DungeonPopulationGeometry
	var settings: Dictionary = parameters.to_dict().get("settings", {})
	if geometry == null or not geometry.is_complete() or settings.is_empty():
		return failure("invalid_input")
	if draft.get("distribution_id") != settings["distribution_id"]:
		return failure("invalid_distribution")
	if draft.get("planned_count") != budget["new_count"] or draft.get("retained_count") != budget["retained_count"] or draft.get("replace_ids") != budget["replace_ids"]:
		return failure("invalid_budget")
	var encounters: Variant = draft.get("encounters")
	if not encounters is Array or encounters.size() > int(budget["new_count"]):
		return failure("invalid_encounters")
	if encounters.size() > int(budget["new_encounters"]):
		return failure("exceeded_encounter_budget")
	var distribution := budget.get("distribution") as DungeonPopulationDistribution
	if distribution == null or not distribution.is_complete():
		return failure("invalid_distribution")
	var selector := DungeonPopulationSpeciesSelector.create(parameters, 0, budget["retained_by_type"])
	var occupied := {}
	var distances := {}
	var ids := reserved_ids.duplicate()
	var minimum: int = settings["encounter_min_distance"]
	var existing := geometry.monster_cells()
	for cell in existing:
		occupied[cell] = true
	if not encounters.is_empty():
		DungeonPopulationPlacement.update_distances(geometry, existing, minimum, distances, cancellation)
	var count := 0
	var danger_remaining: float = budget.get("danger_budget", -1.0)
	var danger_costs: Dictionary = budget.get("danger_costs", {})
	for index in range(encounters.size()):
		if GenerationCancellation.requested(cancellation):
			return failure("cancelled")
		var encounter: Variant = encounters[index]
		if not encounter is Dictionary:
			return failure("invalid_encounter", index)
		var id: Variant = encounter.get("id")
		if not id is String or id.is_empty() or ids.has(id):
			return failure("duplicate_or_invalid_id", index)
		var cell: Variant = encounter.get("cell")
		if not cell is Vector2i or not DungeonPopulationPlacement.can_place(geometry, cell, occupied, distances) or distribution.quality_at(cell) < 0.0:
			return failure("invalid_position", index)
		var raw_party: Variant = encounter.get("party")
		if not raw_party is Array or raw_party.is_empty() or raw_party.size() > distribution.group_limit_at(cell, int(settings["max_group_size"])):
			return failure("invalid_party", index)
		if raw_party.size() > 1 and not DungeonPopulationPlacement.supports_group_at(geometry, cell):
			return failure("invalid_group_position", index)
		var party: Array[String] = []
		for member in raw_party:
			if not member is String:
				return failure("invalid_party", index)
			party.append(member)
		if not selector.accept_encounter(geometry.cell_info(cell)["kind"], party):
			return failure("invalid_species_or_group", index)
		if danger_remaining >= 0.0:
			for member in party:
				danger_remaining -= float(danger_costs.get(member, 0))
			if danger_remaining < -0.000001:
				return failure("exceeded_danger_budget", index)
		count += party.size()
		if count > int(budget["new_count"]):
			return failure("exceeded_budget", index)
		ids[id] = true
		occupied[cell] = true
		DungeonPopulationPlacement.update_distances(geometry, [cell], minimum, distances, cancellation)
	if GenerationCancellation.requested(cancellation):
		return failure("cancelled")
	if draft.get("placed_count") != count:
		return failure("invalid_count")
	var demand := maxi(0, int(budget["target_count"]) - int(budget["retained_count"]))
	var reason := "complete"
	if demand == 0:
		reason = "no_demand"
	elif int(budget["target_encounters"]) >= 0 and encounters.size() >= int(budget["new_encounters"]) and count < demand:
		reason = "encounter_limited"
	elif int(budget["new_count"]) == 0:
		reason = "no_capacity"
	elif count < int(budget["new_count"]):
		reason = "placement_limited"
	elif count < demand:
		reason = "capacity_limited"
	return {
		"ok": true,
		"reason": reason,
		"target_count": budget["target_count"],
		"target_encounters": budget["target_encounters"],
		"retained_encounters": budget["retained_encounters"],
		"placed_encounters": encounters.size(),
		"candidate_count": budget["candidate_count"],
		"capacity": budget["capacity"],
		"replaced_count": budget["replaced_count"],
		"shortfall_count": demand - count
	}


static func failure(error: String, encounter_index: int = -1) -> Dictionary:
	return {"ok": false, "error": error, "encounter_index": encounter_index}
