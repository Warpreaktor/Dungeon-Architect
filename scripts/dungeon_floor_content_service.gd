class_name DungeonFloorContentService
extends RefCounted

const MAX_ATTEMPTS := 32


static func attempt_seed(seed_value: int, map_id: String, attempt: int) -> int:
	if attempt == 0:
		return seed_value
	return GameSession._floor_generation_seed(seed_value, map_id, "content_retry:%d" % attempt)


static func generate(map_ref: DungeonMap, seed_value: int, build_attempt: Callable, cancellation: GenerationCancellation = null) -> Dictionary:
	var baseline := validate_geometry(map_ref, cancellation)
	if not baseline.ok:
		if not GenerationCancellation.requested(cancellation):
			push_warning("Floor content input %s: %s" % [map_ref.map_id if map_ref != null else "", baseline.error])
		return {}
	for attempt in range(MAX_ATTEMPTS):
		if GenerationCancellation.requested(cancellation):
			return {}
		var result: Dictionary = build_attempt.call(attempt_seed(seed_value, map_ref.map_id, attempt), attempt)
		if GenerationCancellation.requested(cancellation):
			return {}
		if result.get("ok", false):
			return result.content
		if attempt == 0 or ((attempt + 1) & attempt) == 0:
			push_warning("Floor content %s, attempt %d: %s" % [map_ref.map_id, attempt + 1, result.get("error", "invalid_content")])
	return {}


static func validate_geometry(map_ref: DungeonMap, cancellation: GenerationCancellation = null) -> Dictionary:
	if GenerationCancellation.requested(cancellation):
		return _failure("cancelled")
	if map_ref == null or map_ref.copy_for_play() == null:
		return _failure("invalid_geometry")
	var start := map_ref.find_entity_position("player_spawn")
	var exit := map_ref.find_entity_position("stairs_down")
	var spawn_count := 0
	var exit_count := 0
	var ids := {}
	for entity: Dictionary in map_ref.entities:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		if ids.has(entity.id) or str(entity.id).is_empty():
			return _failure("duplicate_entity_id")
		ids[entity.id] = true
		if entity.type == "player_spawn":
			spawn_count += 1
		if DungeonMap.is_exit(entity):
			exit_count += 1
	if spawn_count != 1 or exit_count != 1 or start == exit or not DungeonMap.valid_arrival_cell(map_ref, start) or map_ref.get_terrain(exit.x, exit.y) != "floor":
		return _failure("invalid_endpoints")
	var reach := DungeonReachability.analyze_from(map_ref, start, DungeonPopulationGeometry.NO_CELL, {}, true, cancellation, true)
	if not reach.complete:
		return _failure("incomplete_reachability")
	if not reach.possible.has(exit):
		return _failure("unreachable_exit")
	var secret := DungeonReachability.nonsecret_access(map_ref, [start], {}, cancellation)
	if not secret.ok or (secret.has_secrets and not secret.cells.has(exit)):
		return _failure("secret_required_exit")
	for entity: Dictionary in map_ref.entities:
		if not DungeonReachability.key_rewards(entity).is_empty() and not reach.possible.has(Vector2i(entity.x, entity.y)):
			return _failure("unreachable_key")
	return {"ok": true, "start": start, "exit": exit, "reach": reach}


static func validate(map_ref: DungeonMap, content: Dictionary, configuration: Variant = null, cancellation: GenerationCancellation = null) -> Dictionary:
	var baseline := validate_geometry(map_ref, cancellation)
	if not baseline.ok:
		return baseline
	var populated := DungeonFloorGenerationSnapshot.create(map_ref.copy_for_play(), content.population, content.rewards)
	populated = DungeonTrapSessionLayout.materialize(populated, content.traps)
	if populated == null:
		return _failure("invalid_trap_layout")
	var final := validate_geometry(populated, cancellation)
	if not final.ok:
		return final
	for cell in baseline.reach.possible:
		if not final.reach.possible.has(cell):
			return _failure("lost_reachable_cell")
	var configured := map_ref.copy_for_population()
	if configuration is Dictionary:
		configured.metadata.merge(configuration, true)
	var reward_config := configured.random_treasure_configuration()
	if configuration != null and not reward_config.enabled and not content.rewards.instances.is_empty():
		return _failure("unexpected_rewards")
	var population_config := configured.random_population_configuration()
	var population_settings: Dictionary = population_config.parameters.to_dict().settings if population_config.parameters != null else {}
	var trap_config := configured.random_trap_configuration()
	var trap_settings: Dictionary = trap_config.parameters.to_dict().settings if trap_config.parameters != null else {}
	var population_geometry: DungeonPopulationGeometry
	if configuration != null and not content.population.instances.is_empty():
		population_geometry = DungeonPopulationGeometry.analyze(configured, population_config.parameters, [baseline.start], [], {}, cancellation)
		if not population_geometry.is_complete():
			return _failure("incomplete_population_geometry")
	for entity: Dictionary in content.population.instances.values():
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		var cell := Vector2i(entity.x, entity.y)
		if not final.reach.possible.has(cell):
			return _failure("unreachable_monster")
		if AdventureBossEncounter.is_guard(entity, map_ref):
			continue
		var party := DungeonMap.monster_party_ids(entity)
		if configuration != null and (not population_config.enabled or not population_geometry.is_candidate(cell) or party.size() > int(population_settings.get("max_group_size", 0)) or (party.size() > 1 and not DungeonPopulationPlacement.supports_group_at(population_geometry, cell))):
			return _failure("invalid_population_position_or_group")
	var item_ids := {}
	for entity: Dictionary in populated.entities:
		if GenerationCancellation.requested(cancellation):
			return _failure("cancelled")
		if content.rewards.instances.has(entity.id) and not final.reach.possible.has(Vector2i(entity.x, entity.y)):
			return _failure("unreachable_reward")
		var stored: Variant = entity.properties.get(DungeonRewardPayload.INSTANCES_KEY, {})
		if not stored is Dictionary:
			return _failure("invalid_reward_instances")
		for records: Variant in stored.values():
			if not records is Array:
				return _failure("invalid_reward_instances")
			for record: Variant in records:
				if not record is Dictionary or not record.get("instance_id") is String or record.instance_id.is_empty():
					return _failure("invalid_reward_instance")
				var id: String = record.instance_id
				if item_ids.has(id):
					return _failure("duplicate_reward_instance")
				item_ids[id] = true
	var placements: Array = content.traps.floor_traps + content.traps.door_traps
	if configuration != null and not placements.is_empty():
		if not trap_config.enabled or not trap_settings.get("enabled", false):
			return _failure("unexpected_traps")
		var before_traps := DungeonFloorGenerationSnapshot.create(configured, content.population, content.rewards)
		var geometry := DungeonTrapGeometry.analyze(before_traps, trap_config.parameters, [baseline.start], [], {}, cancellation)
		if not geometry.is_complete():
			return _failure("incomplete_trap_geometry")
		for placement: Dictionary in placements:
			if not geometry.can_place(placement.trap_id, Vector2i(placement.x, placement.y)) or (placement.has("edge_axis") and not geometry.supports_axis(Vector2i(placement.x, placement.y), placement.edge_axis, placement.trap_id)):
				return _failure("invalid_trap_position")
	return _failure("cancelled") if GenerationCancellation.requested(cancellation) else {"ok": true}


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}
