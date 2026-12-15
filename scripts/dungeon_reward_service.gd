class_name DungeonRewardService
extends RefCounted

const ALGORITHM_VERSION := 3


static func prepare() -> void:
	ItemCatalog.prepare()
	LootProfileCatalog.prepare()
	for directory in [HeroCatalog.HERO_DIRECTORY, MonsterCatalog.DIRECTORY, AbilityCatalog.ABILITY_DIRECTORY,
		DungeonTreasureCatalog.DIRECTORY, DungeonPopulationCatalog.DIRECTORY, DungeonDistributionCatalog.DIRECTORY,
		DungeonRewardSourceCatalog.DIRECTORY]:
		ResourceCatalog.warm(directory, directory == AbilityCatalog.ABILITY_DIRECTORY)


static func generate(map_snapshot: DungeonMap, parameters: DungeonTreasureParameters, seed_value: int, replace_editor: bool = false, population_profile_id: String = DungeonPopulationCatalog.DEFAULT_PROFILE_ID, distribution_id: String = "progressive", source: GameSession = null, profile: DungeonHeroForecastProfile = null, entry_cells: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], cancellation: GenerationCancellation = null, progress: Dictionary = {}, source_ids: Array[String] = []) -> Dictionary:
	if profile == null:
		profile = DungeonHeroForecastProfile.default_profile()
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled", seed_value)
	var distribution := DungeonDistributionCatalog.definition(distribution_id)
	if map_snapshot == null or parameters == null or distribution == null or DungeonPopulationCatalog.definition(population_profile_id) == null or profile == null or not profile.is_valid():
		return _failure("invalid_input", seed_value)
	var allowed_sources := DungeonRewardPlacement._placement_sources(source_ids)
	var normalized_ids: Array[String] = []
	for definition in allowed_sources:
		normalized_ids.append(definition.source_id)
	if source_ids.any(func(id: String) -> bool: return id not in normalized_ids):
		return _failure("invalid_sources", seed_value)
	normalized_ids.sort()
	var restored := DungeonTreasureParameters.restore(parameters.to_dict())
	if not restored.ok:
		return _failure("invalid_parameters", seed_value)
	parameters = restored.parameters
	for cell in entry_cells:
		if not DungeonMap.valid_arrival_cell(map_snapshot, cell):
			return _failure("invalid_entry_cells", seed_value)
	var initial := DungeonHeroForecast.prepare_baseline(source, profile)
	if initial == null:
		return _failure("invalid_party", seed_value)
	var initial_keys := {}
	for id in LockCatalog.LOCK_IDS:
		initial_keys[id] = int(initial.carried_items.get(id, 0))
	var snapshot := map_snapshot.copy_for_population()
	var fingerprint := snapshot_fingerprint(snapshot)
	var occupied := {}
	var retained: Array[Dictionary] = []
	var replace_ids: Array[String] = []
	for entity in snapshot.entities:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled", seed_value)
		var id: Variant = entity.get("id")
		if not id is String or id.is_empty() or occupied.has(id):
			return _failure("invalid_source_ids", seed_value)
		occupied[id] = true
		if replace_editor and DungeonRewardSourceOrigin.is_replaceable(entity):
			replace_ids.append(id)
		else:
			retained.append(entity)
	replace_ids.sort()
	snapshot.entities = retained
	if snapshot.sliding_plates_is_shifted():
		snapshot.switch_sliding_plates({})
	var selection := DungeonRewardPlacement.select(snapshot, parameters, seed_value, initial_keys, reserved_cells, cancellation, distribution, DungeonRewardPlacement.RULES, entry_cells, normalized_ids)
	if not selection.ok:
		return _failure(selection.error, seed_value)
	var slot_sources := {}
	var available_sources := allowed_sources
	for slot in selection.slots:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled", seed_value)
		var ids: Array[String] = []
		for definition in DungeonRewardPlacement.sources_for_slot(slot, available_sources):
			ids.append(definition.source_id)
		slot_sources[slot.cell] = ids
	var resolved_progress := progress.duplicate(true)
	if not resolved_progress.has("floor_depth") and source == null:
		resolved_progress["floor_depth"] = snapshot.metadata.get("loot_depth", 0)
	var balance := DungeonExplorationBalance.plan(snapshot, selection.cells, parameters, population_profile_id, seed_value, source, profile, DungeonCombatLoad.RULES, cancellation, DungeonExplorationBalance.RULES, resolved_progress, entry_cells, distribution, slot_sources)
	if not balance.ok:
		return _failure(balance.error, seed_value)
	var allocation: Dictionary = balance.plan
	var resolved := DungeonRewardPlacement.resolve_sources(selection, allocation, seed_value, cancellation, normalized_ids)
	if not resolved.ok:
		return _failure(resolved.error, seed_value)
	var serial := 0
	for placement in resolved.placements:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled", seed_value)
		var id := _entity_id(seed_value, serial)
		while occupied.has(id):
			serial += 1
			id = _entity_id(seed_value, serial)
		placement["id"] = id
		occupied[id] = true
		serial += 1
	var placed_value := 0.0
	for placement in resolved.placements:
		placed_value += float(placement.value)
	var reason := "complete"
	if selection.target == 0:
		reason = "no_demand"
	elif selection.cells.is_empty():
		reason = "no_capacity"
	elif resolved.placements.is_empty() and allocation.available <= 0.0:
		reason = "budget_exhausted"
	elif resolved.placements.size() < selection.cells.size():
		reason = "reward_limited"
	elif resolved.placements.size() < selection.target:
		reason = "placement_limited"
	var draft := {"algorithm_version": ALGORITHM_VERSION, "seed": seed_value, "map_fingerprint": fingerprint,
		"parameters": parameters.to_dict(), "population_profile_id": population_profile_id, "distribution_id": distribution_id,
		"source_ids": normalized_ids, "replace_editor": replace_editor, "replace_ids": replace_ids, "placements": resolved.placements,
		"diagnostics": {"reason": reason, "target_count": selection.target, "retained_count": selection.existing_count,
			"selected_count": selection.cells.size(), "placed_count": resolved.placements.size(),
			"shortfall_count": selection.target - resolved.placements.size(), "guarded_target": selection.guarded_target,
			"guarded_count": resolved.placements.filter(func(slot: Dictionary) -> bool: return slot.guarded).size(),
			"budget": allocation.budget, "reserved_fixed": allocation.reserved_fixed, "reserved_random": allocation.reserved_random,
			"existing_over_budget": allocation.existing_over_budget, "available": allocation.available,
			"placed_value": placed_value, "unspent": maxf(float(allocation.available) - placed_value, 0.0),
			"unplaced_value": resolved.unplaced_value, "branch_budget_fraction": balance.branch_budget_fraction,
			"exploration_gain_available": balance.exploration_gain_available, "best_exploration_gain": balance.best_exploration_gain}}
	var validation := DungeonRewardValidator.validate(snapshot, parameters, draft, selection, allocation, cancellation)
	if not validation.ok:
		return _failure(validation.error, seed_value)
	return {"ok": true, "seed": seed_value, "draft": draft, "validation": validation}


static func validate_draft(map_snapshot: DungeonMap, parameters: DungeonTreasureParameters, draft: Dictionary, replace_editor: bool = false, population_profile_id: String = DungeonPopulationCatalog.DEFAULT_PROFILE_ID, distribution_id: String = "progressive", source: GameSession = null, profile: DungeonHeroForecastProfile = null, entry_cells: Array[Vector2i] = [], reserved_cells: Array[Vector2i] = [], cancellation: GenerationCancellation = null, progress: Dictionary = {}, source_ids: Array[String] = []) -> Dictionary:
	if profile == null:
		profile = DungeonHeroForecastProfile.default_profile()
	if GenerationCancellation.requested(cancellation):
		return DungeonRewardValidator.failure("cancelled")
	if map_snapshot == null or draft.get("algorithm_version") != ALGORITHM_VERSION or not draft.get("seed") is int:
		return DungeonRewardValidator.failure("invalid_version_or_seed")
	if draft.get("map_fingerprint") != snapshot_fingerprint(map_snapshot):
		return DungeonRewardValidator.failure("stale_map")
	if parameters == null or draft.get("parameters") != parameters.to_dict() or draft.get("replace_editor") != replace_editor or draft.get("population_profile_id") != population_profile_id or draft.get("distribution_id") != distribution_id:
		return DungeonRewardValidator.failure("invalid_or_stale_settings")
	var regenerated := generate(map_snapshot, parameters, draft.seed, replace_editor, population_profile_id, distribution_id, source, profile, entry_cells, reserved_cells, cancellation, progress, source_ids)
	if not regenerated.ok:
		return DungeonRewardValidator.failure(regenerated.error)
	if regenerated.draft != draft:
		return DungeonRewardValidator.failure("invalid_or_stale_draft")
	return regenerated.validation


static func snapshot_fingerprint(map_data: DungeonMap) -> String:
	return JSON.stringify([map_data.to_dict(), map_data.sliding_plates_is_shifted()]).sha256_text()


static func _entity_id(seed_value: int, serial: int) -> String:
	return "reward_%016x_%d" % [seed_value, serial]


static func _failure(reason: String, seed_value: int) -> Dictionary:
	return {"ok": false, "error": reason, "seed": seed_value, "validation": DungeonRewardValidator.failure(reason)}
