class_name ExpeditionPreparation
extends RefCounted

const PENDING := "pending"
const READY := "ready"
const CONTRACT_VERSION := 1
const LAYER_IDS := ["population", "rewards", "traps"]


static func algorithm_versions() -> Dictionary:
	return {"population": DungeonPopulationService.ALGORITHM_VERSION,
		"rewards": DungeonRewardService.ALGORITHM_VERSION, "traps": DungeonTrapSessionLayout.ALGORITHM_VERSION}


static func request(job: Dictionary) -> Dictionary:
	if job.is_empty():
		return {}
	return {"job": job.duplicate(true), "map": job.geometry.duplicate(true),
		"expedition_id": job.expedition_id, "difficulty_id": job.difficulty_id, "raid_number": job.raid_number}


static func create(session: GameSession, map_ref: DungeonMap, difficulty_id: String) -> Dictionary:
	if session == null or session.expedition == null or map_ref == null or session.adventure_profile == null:
		return {}
	var geometry := map_ref.to_dict().duplicate(true)
	var job := {
		"contract_version": CONTRACT_VERSION, "algorithm_versions": algorithm_versions(),
		"id": PlaythroughIdentity.create("generation_"), "status": PENDING,
		"expedition_id": session.expedition.expedition_id,
		"map_id": map_ref.map_id, "difficulty_id": difficulty_id,
		"completed_count": session.expedition.completed_count, "raid_number": session.expedition.next_raid_number,
		"seed": str(session._population_run_seed), "party": {},
		"geometry": geometry, "map_signature": _signature(geometry),
		"result": {}
	}
	var profile := session.adventure_profile.difficulty_settings.profile(difficulty_id)
	if profile != null:
		var progression := session.adventure_profile.progression_profile
		var tier := progression.tier_for_raid(job.raid_number)
		if tier == null:
			return {}
		var configuration := AdventureDifficultyProfile.restore_configuration(JSON.parse_string(JSON.stringify(tier.configuration(profile), "", true, true)))
		if configuration.is_empty():
			return {}
		var unlocked := progression.unlocked_trap_ids(job.raid_number, session.expedition._unlocked_traps)
		var weights: Dictionary = configuration[DungeonTrapConfiguration.METADATA_KEY].parameters.settings.trap_weights
		for id in weights:
			if id not in unlocked:
				weights[id] = 0.0
		job["difficulty_configuration"] = configuration
		var reference := GameSession.create_forecast_party(tier.forecast.hero_ids)
		if reference == null:
			return {}
		var seed_value := GameSession._floor_generation_seed(int(job.seed), map_ref.map_id, "reference_party")
		reference.trap_random.seed = seed_value
		for index in range(reference.party.size()):
			reference.party[index].instance_id = "hero_" + ("%d:%d" % [seed_value, index]).sha256_text().left(32)
		DungeonHeroForecast._receive_rewards(reference, tier.forecast.starting_rewards, {})
		if tier.forecast.auto_equip:
			DungeonHeroForecast._equip_upgrades(reference)
		reference.loot_victories = tier.reward_victories
		job.party = reference.party_state_snapshot()
		job["progression"] = {"tier_id": tier.tier_id, "reward_depth": tier.reward_depth, "reward_victories": tier.reward_victories,
			"boss_id": progression.boss_for_raid(job.raid_number, session.expedition._raid_seed("boss", job.raid_number)),
			"heal_target_fraction": tier.forecast.heal_target_fraction, "use_combat_buffs": tier.forecast.use_combat_buffs,
			"auto_equip": tier.forecast.auto_equip,
			"reward_supply": session.adventure_profile.shop_profile.reward_supply_for_raid(progression, job.raid_number, session.expedition.has_defeated_boss())}
		if not str(job.progression.boss_id).is_empty() and AdventureBossEncounter.exit_cell(map_ref) == DungeonPopulationGeometry.NO_CELL:
			return {}
	else:
		job.party = session.party_state_snapshot()
	job["input_hash"] = input_signature(job)
	return job


static func _valid_versions(value: Variant) -> bool:
	if not value is Dictionary or value.size() != LAYER_IDS.size():
		return false
	for key in LAYER_IDS:
		if not ProgressSnapshotCodec._is_integer(value.get(key)) or value[key] < 1:
			return false
	return true


static func _upgrade_legacy(raw: Dictionary, geometry: Dictionary, expedition_id: String, raid_number: int) -> Dictionary:
	for key in ["contract_version", "algorithm_versions", "expedition_id", "completed_count", "geometry", "input_hash"]:
		if raw.has(key):
			return {}
	var result := raw.duplicate(true)
	result["contract_version"] = CONTRACT_VERSION
	result["algorithm_versions"] = algorithm_versions()
	result["expedition_id"] = expedition_id
	result["completed_count"] = raid_number - 1
	result["geometry"] = geometry.duplicate(true)
	if result.get("status") is String and result.status == READY and result.get("result") is Dictionary:
		for key in LAYER_IDS:
			var layout: Variant = result.result.get(key)
			if layout is Dictionary and layout.has("algorithm_version"):
				result.algorithm_versions[key] = layout.algorithm_version
	result["input_hash"] = input_signature(result)
	return result


static func restore(raw: Variant, map_ref: DungeonMap, difficulty_id: String, raid_number: int, expedition_id: String) -> Dictionary:
	if not raw is Dictionary or map_ref == null or raid_number < 1 or not PlaythroughIdentity.is_valid(expedition_id, "expedition_") or not PlaythroughIdentity.is_valid(raw.get("id"), "generation_"):
		return {}
	var geometry := map_ref.to_dict()
	if not raw.get("map_id") is String or not raw.get("map_signature") is String or not raw.get("difficulty_id") is String:
		return {}
	if raw.map_id != map_ref.map_id or raw.difficulty_id != difficulty_id or not ProgressSnapshotCodec._is_integer(raw.get("raid_number")) or int(raw.raid_number) != raid_number:
		return {}
	var legacy: bool = not raw.has("contract_version")
	if legacy:
		if raw.map_signature != _signature(geometry):
			return {}
		raw = _upgrade_legacy(raw, geometry, expedition_id, raid_number)
	if not ExpeditionState._json_value(raw) or not valid_input(raw, expedition_id, map_ref.map_id, difficulty_id, raid_number):
		return {}
	var migrated := false
	if raw.map_signature != _signature(geometry):
		var previous_map := ExpeditionState._decode_map(raw.geometry)
		if previous_map == null or (previous_map._retired_armament_previous_entities.is_empty() and not previous_map._retired_armament_metadata_changed) or _signature(previous_map.to_dict()) != _signature(geometry):
			return {}
		migrated = true
	if not ProgressSnapshotCodec.valid_random_integer(raw.get("seed")) or not raw.get("party") is Dictionary or not raw.get("result") is Dictionary:
		return {}
	if not GameSession._valid_current_party_snapshot(raw.party):
		return {}
	var context := GameSession.new(PlaythroughCategory.ADVENTURE)
	if not context.restore_party_state(raw.party) or context.is_party_defeated() or not context.fallen_heroes.is_empty():
		return {}
	var result: Dictionary = raw.duplicate(true)
	if migrated:
		result.geometry = geometry
		result.map_signature = _signature(geometry)
	if _has_retired_party_data(raw.party):
		result.party = context.party_state_snapshot()
		migrated = true
	if raw.has("difficulty_configuration"):
		if not raw.difficulty_configuration is Dictionary:
			return {}
		var previous_configuration: Dictionary = raw.difficulty_configuration.duplicate(true)
		migrated = DungeonTreasureConfiguration.remove_retired_armament(previous_configuration) or migrated
		var configuration := AdventureDifficultyProfile.restore_configuration(previous_configuration)
		if configuration.is_empty():
			return {}
		result["difficulty_configuration"] = configuration
	if raw.has("progression"):
		if not raw.has("difficulty_configuration") or not raw.progression is Dictionary:
			return {}
		var progression := migrate_progression(raw.progression)
		migrated = migrated or progression != raw.progression
		if not valid_progression(progression) or context.loot_victories != int(progression.reward_victories):
			return {}
		if not str(progression.boss_id).is_empty() and AdventureBossEncounter.exit_cell(map_ref) == DungeonPopulationGeometry.NO_CELL:
			return {}
		result.progression = normalize_progression(progression)
	if not raw.get("status") is String:
		return {}
	if raw.status == PENDING:
		if not raw.result.is_empty():
			return {}
	elif raw.status == READY:
		var content := decode_job_content(result, raw.result, map_ref, legacy)
		if content.is_empty():
			return {}
		result.result = encode_content(content)
	else:
		return {}
	result.raid_number = raid_number
	result.completed_count = raid_number - 1
	result.contract_version = CONTRACT_VERSION
	for key in LAYER_IDS:
		result.algorithm_versions[key] = int(result.algorithm_versions[key])
	if migrated:
		result.input_hash = input_signature(result)
	elif result.input_hash != input_signature(result):
		return {}
	if result.status == PENDING and result.algorithm_versions.traps == 3:
		result.algorithm_versions.traps = DungeonTrapSessionLayout.ALGORITHM_VERSION
		result.input_hash = input_signature(result)
	return result


static func _has_retired_party_data(party: Dictionary) -> bool:
	for id in party.get("carried_items", {}):
		if ItemCatalog.RETIRED_ITEM_IDS.has(id):
			return true
	for member in party.get("active_heroes", []) + party.get("fallen_heroes", []):
		for key in ["equipped_weapon_id", "equipped_shield_id", "shield_durabilities", "last_shield_broken"]:
			if member.has(key):
				return true
	for location in party.get("fallen_locations", []):
		if location.has("shield_durabilities_at_death"):
			return true
		for item_id in location.get("equipment_at_death", {}).values():
			if ItemCatalog.RETIRED_ITEM_IDS.has(item_id):
				return true
	return false


static func valid_input(job: Dictionary, expedition_id: String, map_id: String, difficulty_id: String, raid_number: int) -> bool:
	for key in ["expedition_id", "map_id", "difficulty_id", "map_signature", "input_hash"]:
		if not job.get(key) is String:
			return false
	return ProgressSnapshotCodec._is_integer(job.get("contract_version")) and job.contract_version == CONTRACT_VERSION and _valid_versions(job.get("algorithm_versions")) \
		and PlaythroughIdentity.is_valid(job.get("id"), "generation_") and job.get("expedition_id") == expedition_id \
		and job.get("map_id") == map_id and job.get("difficulty_id") == difficulty_id \
		and ProgressSnapshotCodec._is_integer(job.get("raid_number")) and job.raid_number == raid_number \
		and ProgressSnapshotCodec._is_integer(job.get("completed_count")) and job.completed_count == raid_number - 1 \
		and job.get("geometry") is Dictionary and job.geometry.get("id") is String and job.geometry.id == map_id \
		and ProgressSnapshotCodec.valid_random_integer(job.get("seed")) \
		and job.get("party") is Dictionary and job.get("result") is Dictionary \
		and job.map_signature == _signature(job.geometry) and job.input_hash == input_signature(job)


static func prepare_worker() -> void:
	var trap_service: GDScript = load("res://scripts/dungeon_trap_generation_service.gd")
	trap_service.prepare()
	for directory in [TerrainStyleCatalog.DIRECTORY, EnergySourceCatalog.DIRECTORY, AdventureThemeCatalog.DIRECTORY, DungeonGenerationCatalog.DIRECTORY]:
		ResourceCatalog.warm(directory)
	ItemMagicCatalog.prepare()
	ResourceCatalog.warm(ItemCatalog.ITEM_DIRECTORY, true)


static func compute(request_data: Dictionary, cancellation: GenerationCancellation = null) -> Dictionary:
	if GenerationCancellation.requested(cancellation) or not request_data.get("map") is Dictionary or not request_data.get("job") is Dictionary:
		return {}
	if not ProgressSnapshotCodec._is_integer(request_data.job.get("contract_version")) or request_data.job.contract_version != CONTRACT_VERSION or not ProgressSnapshotCodec._is_integer(request_data.get("raid_number")) or not request_data.get("difficulty_id") is String or not request_data.get("expedition_id") is String:
		return {}
	var map_ref := ExpeditionState._decode_map(request_data.map)
	var input := restore(request_data.job, map_ref, request_data.difficulty_id, int(request_data.raid_number), request_data.expedition_id)
	if input.is_empty() or input.status != PENDING or input.algorithm_versions != algorithm_versions():
		return {}
	var verified := DungeonFloorContentService.generate(map_ref, int(input.seed), _compute_attempt.bind(input, map_ref, cancellation), cancellation)
	if verified.is_empty():
		return {}
	return {"job_id": input.id, "expedition_id": input.expedition_id, "raid_number": input.raid_number,
		"map_id": input.map_id, "input_signature": input.input_hash, "content": encode_content(verified)}


static func _compute_attempt(seed_value: int, attempt: int, input: Dictionary, map_ref: DungeonMap, cancellation: GenerationCancellation) -> Dictionary:
	var context := GameSession.new(PlaythroughCategory.ADVENTURE)
	if not context.restore_party_state(input.party):
		return {"ok": false, "error": "invalid_party"}
	context._population_run_seed = seed_value
	var destination := map_ref.copy_for_population().copy_for_play()
	if destination == null:
		return {"ok": false, "error": "invalid_geometry"}
	if input.has("difficulty_configuration"):
		destination.metadata.merge(input.difficulty_configuration.duplicate(true), true)
	var progression: Dictionary = input.get("progression", {})
	if not progression.is_empty():
		destination.metadata["loot_depth"] = int(progression.reward_depth)
		var forecast := DungeonHeroForecastProfile.new()
		for member in context.party:
			forecast.hero_ids.append(member.definition.hero_id)
		forecast.heal_target_fraction = progression.heal_target_fraction
		forecast.use_combat_buffs = progression.use_combat_buffs
		forecast.auto_equip = progression.auto_equip
		context._generation_forecast_profile = forecast
		context._generation_reward_supply = progression.get("reward_supply", {})
	var boss_seed := GameSession._floor_generation_seed(int(input.seed), map_ref.map_id, "boss")
	var content := context._prepare_floor_content(destination, destination.find_entity_position("player_spawn"), cancellation, 0, false, null, {}, str(progression.get("boss_id", "")), boss_seed)
	if content.is_empty() or GenerationCancellation.requested(cancellation):
		return {"ok": false, "error": "layer_generation_failed"}
	content["attempt"] = attempt
	var verified := decode_job_content(input, _encode_layers(content), map_ref, true, cancellation)
	if verified.is_empty() or GenerationCancellation.requested(cancellation):
		return {"ok": false, "error": "invalid_final_content"}
	return {"ok": true, "content": verified}


static func encode_content(content: Dictionary) -> Dictionary:
	var result := _encode_layers(content)
	result["map"] = content.map.to_dict().duplicate(true)
	return result


static func _encode_layers(content: Dictionary) -> Dictionary:
	var population: Dictionary = content.population.duplicate(true)
	for field in ["cells", "reserved_ids", "next_serial"]:
		population.erase(field)
	var rewards: Dictionary = content.rewards.duplicate(true)
	rewards.erase("cells")
	var result := {"population": population, "rewards": rewards, "traps": DungeonTrapSessionLayout.encode(content.traps)}
	if int(content.get("attempt", 0)) > 0:
		result["attempt"] = int(content.attempt)
	return result


static func matches_result(job: Dictionary, result: Dictionary, expedition_id: String, map_id: String, difficulty_id: String, raid_number: int) -> bool:
	for key in ["job_id", "expedition_id", "map_id", "input_signature"]:
		if not result.get(key) is String:
			return false
	if not ProgressSnapshotCodec._is_integer(result.get("raid_number")):
		return false
	return job.get("status") is String and job.status == PENDING and valid_input(job, expedition_id, map_id, difficulty_id, raid_number) \
		and result.get("job_id") == job.id and result.get("expedition_id") == expedition_id \
		and result.get("raid_number") == raid_number and result.get("map_id") == map_id \
		and result.get("input_signature") == job.input_hash and result.get("content") is Dictionary


static func decode_job_content(job: Dictionary, raw: Dictionary, map_ref: DungeonMap, allow_layers_only: bool = false, cancellation: GenerationCancellation = null) -> Dictionary:
	if map_ref == null or _signature(map_ref.to_dict()) != job.get("map_signature"):
		return {}
	if not allow_layers_only and not raw.get("map") is Dictionary:
		return {}
	for key in LAYER_IDS:
		var layout: Variant = raw.get(key)
		if not layout is Dictionary or (layout.has("algorithm_version") and (not ProgressSnapshotCodec._is_integer(layout.algorithm_version) or layout.algorithm_version != job.algorithm_versions[key])):
			return {}
	return decode_content(raw, map_ref, int(job.seed), job.get("progression", {}), job.get("difficulty_configuration", {}), cancellation)


static func decode_content(raw: Dictionary, map_ref: DungeonMap, seed_value: int, progression: Dictionary = {}, configuration: Variant = null, cancellation: GenerationCancellation = null) -> Dictionary:
	if not ExpeditionState._json_value(raw) or map_ref == null or GenerationCancellation.requested(cancellation):
		return {}
	var attempt: Variant = raw.get("attempt", 0)
	if not ProgressSnapshotCodec._is_integer(attempt) or attempt < 0 or attempt > 9007199254740991:
		return {}
	var attempt_seed := DungeonFloorContentService.attempt_seed(seed_value, map_ref.map_id, int(attempt))
	for field in LAYER_IDS:
		var layout: Variant = raw.get(field)
		if not layout is Dictionary:
			return {}
		if layout.has("seed"):
			var expected_seed := GameSession._floor_generation_seed(attempt_seed, map_ref.map_id, "" if field == "population" else field)
			if not layout.seed is String or layout.seed != str(expected_seed):
				return {}
	var destination := map_ref.copy_for_play()
	if destination == null:
		return {}
	var population := ProgressSnapshotCodec._decode_population(raw.get("population"), destination, {}, true)
	if population.is_empty() or not population.health.is_empty() or not population.defeated_cells.is_empty():
		return {}
	if not progression.is_empty() and not AdventureBossEncounter.matches(population, destination, progression.boss_id, GameSession._floor_generation_seed(seed_value, destination.map_id, "boss")):
		return {}
	var rewards := ProgressSnapshotCodec._decode_generated_rewards(raw.get("rewards"), destination, population.instances)
	if rewards.is_empty():
		return {}
	var traps := DungeonTrapSessionLayout.restore(raw.get("traps"), destination, population, rewards, true)
	if traps.is_empty():
		return {}
	var materialized := DungeonTrapSessionLayout.materialize(destination, traps)
	if materialized == null:
		return {}
	if raw.has("map"):
		if not raw.map is Dictionary:
			return {}
		if _signature(raw.map) != _signature(materialized.to_dict()):
			var previous_map := ExpeditionState._decode_map(raw.map)
			if previous_map == null or (previous_map._retired_armament_previous_entities.is_empty() and not previous_map._retired_armament_metadata_changed) or _signature(previous_map.to_dict()) != _signature(materialized.to_dict()):
				return {}
	var content := {"map": materialized, "population": GameSession._restore_population(destination, population), "rewards": GameSession._restore_generated_rewards(rewards), "traps": traps, "attempt": int(attempt)}
	var validation := DungeonFloorContentService.validate(map_ref, content, configuration, cancellation)
	if not validation.ok:
		if not GenerationCancellation.requested(cancellation):
			push_warning("Floor content validation %s: %s" % [map_ref.map_id, validation.error])
		return {}
	return content


static func migrate_progression(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	var supply: Variant = result.get("reward_supply")
	if supply is Dictionary and supply.get("item_ids") is Array:
		supply.item_ids = supply.item_ids.filter(func(id: Variant) -> bool: return not ItemCatalog.RETIRED_ITEM_IDS.has(id))
	return result


static func valid_progression(value: Dictionary) -> bool:
	if value.size() != (8 if value.has("reward_supply") else 7) or not value.get("tier_id") is String or not ResourceCatalog.is_valid_id(value.tier_id):
		return false
	for key in ["reward_depth", "reward_victories"]:
		if not DungeonTreasureParameters._integer_in_range(value.get(key), 0, DungeonTreasureParameters.MAX_EXACT_INTEGER):
			return false
	if not value.get("boss_id") is String or (not value.boss_id.is_empty() and not AdventureBossEncounter.is_boss_id(value.boss_id)):
		return false
	if value.has("reward_supply"):
		var supply: Variant = value.reward_supply
		if not supply is Dictionary or supply.size() != (3 if supply.has("rarity_ceiling") else 2) or not supply.get("item_ids") is Array or supply.item_ids.is_empty() or not DungeonTreasureParameters._integer_in_range(supply.get("loot_stage"), 0, 99):
			return false
		if supply.has("rarity_ceiling") and not DungeonTreasureParameters._integer_in_range(supply.rarity_ceiling, ItemInstance.Rarity.COMMON, ItemInstance.Rarity.UNIQUE):
			return false
		var seen := {}
		for id in supply.item_ids:
			if not id is String or not DungeonTreasureCatalog.is_eligible_item(ItemCatalog.get_item(id)) or seen.has(id):
				return false
			seen[id] = true
	var heal: Variant = value.get("heal_target_fraction")
	return DungeonPopulationParameters._number(heal) and heal >= 0.0 and heal <= 1.0 and value.get("use_combat_buffs") is bool and value.get("auto_equip") is bool


static func normalize_progression(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	for key in ["reward_depth", "reward_victories"]:
		result[key] = int(result[key])
	result.heal_target_fraction = float(result.heal_target_fraction)
	if result.has("reward_supply"):
		result.reward_supply.loot_stage = int(result.reward_supply.loot_stage)
		if result.reward_supply.has("rarity_ceiling"):
			result.reward_supply.rarity_ceiling = int(result.reward_supply.rarity_ceiling)
	return result


static func _signature(data: Dictionary) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true).sha256_text()


static func input_signature(job: Dictionary) -> String:
	var input := job.duplicate(true)
	input.erase("status")
	input.erase("result")
	input.erase("input_hash")
	return _signature(input)
