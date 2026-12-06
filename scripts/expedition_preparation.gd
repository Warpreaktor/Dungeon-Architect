class_name ExpeditionPreparation
extends RefCounted

const PENDING := "pending"
const READY := "ready"


static func create(session: GameSession, map_ref: DungeonMap, difficulty_id: String) -> Dictionary:
	var job := {
		"id": PlaythroughIdentity.create("generation_"), "status": PENDING,
		"map_id": map_ref.map_id, "difficulty_id": difficulty_id,
		"raid_number": session.expedition.next_raid_number,
		"seed": str(session._population_run_seed), "party": {},
		"map_signature": _signature(map_ref.to_dict()),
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
			"auto_equip": tier.forecast.auto_equip}
		if not str(job.progression.boss_id).is_empty() and AdventureBossEncounter.exit_cell(map_ref) == DungeonPopulationGeometry.NO_CELL:
			return {}
	else:
		job.party = session.party_state_snapshot()
	return job


static func restore(raw: Variant, map_ref: DungeonMap, difficulty_id: String, raid_number: int) -> Dictionary:
	if not raw is Dictionary or map_ref == null or not PlaythroughIdentity.is_valid(raw.get("id"), "generation_"):
		return {}
	if raw.get("map_id") != map_ref.map_id or raw.get("map_signature") != _signature(map_ref.to_dict()) or raw.get("difficulty_id") != difficulty_id or not ProgressSnapshotCodec._is_integer(raw.get("raid_number")) or int(raw.raid_number) != raid_number:
		return {}
	if not ProgressSnapshotCodec.valid_random_integer(raw.get("seed")) or not raw.get("party") is Dictionary or not raw.get("result") is Dictionary:
		return {}
	if not ExpeditionState._json_value(raw) or not GameSession._valid_current_party_snapshot(raw.party):
		return {}
	var context := GameSession.new(PlaythroughCategory.ADVENTURE)
	if not context.restore_party_state(raw.party) or context.is_party_defeated() or not context.fallen_heroes.is_empty():
		return {}
	var result: Dictionary = raw.duplicate(true)
	if raw.has("difficulty_configuration"):
		var configuration := AdventureDifficultyProfile.restore_configuration(raw.difficulty_configuration)
		if configuration.is_empty():
			return {}
		result["difficulty_configuration"] = configuration
	if raw.has("progression"):
		var progression: Variant = raw.progression
		if not raw.has("difficulty_configuration") or not progression is Dictionary or not valid_progression(progression) or context.loot_victories != int(progression.reward_victories):
			return {}
		if not str(progression.boss_id).is_empty() and AdventureBossEncounter.exit_cell(map_ref) == DungeonPopulationGeometry.NO_CELL:
			return {}
		result.progression = normalize_progression(progression)
	if raw.get("status") == PENDING:
		if not raw.result.is_empty():
			return {}
	elif raw.get("status") == READY:
		var content := decode_content(raw.result, map_ref, int(raw.seed), result.get("progression", {}))
		if content.is_empty():
			return {}
		result.result = encode_content(content)
	else:
		return {}
	result.raid_number = raid_number
	return result


static func compute(request: Dictionary, cancellation: GenerationCancellation = null) -> Dictionary:
	if GenerationCancellation.requested(cancellation) or not request.get("map") is Dictionary:
		return {}
	var map_ref := ExpeditionState._decode_map(request.map)
	var input := restore(request.get("job"), map_ref, str(request.get("difficulty_id", "")), int(request.get("raid_number", 0)))
	if input.is_empty() or input.status != PENDING:
		return {}
	var context := GameSession.new(PlaythroughCategory.ADVENTURE)
	if not context.restore_party_state(input.party):
		return {}
	context._population_run_seed = int(input.seed)
	var destination := map_ref.copy_for_play()
	if destination == null:
		return {}
	if input.has("difficulty_configuration"):
		destination.metadata.merge(input.difficulty_configuration, true)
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
	var content := context._prepare_floor_content(destination, destination.find_entity_position("player_spawn"), cancellation, int(progression.get("reward_depth", 0)), false, null, {}, str(progression.get("boss_id", "")))
	if content.is_empty() or GenerationCancellation.requested(cancellation):
		return {}
	return {"job_id": input.id, "input_signature": input_signature(input), "content": encode_content(content)}


static func encode_content(content: Dictionary) -> Dictionary:
	var population: Dictionary = content.population.duplicate(true)
	for field in ["cells", "reserved_ids", "next_serial"]:
		population.erase(field)
	var rewards: Dictionary = content.rewards.duplicate(true)
	rewards.erase("cells")
	return {"population": population, "rewards": rewards, "traps": content.traps.duplicate(true)}


static func decode_content(raw: Dictionary, map_ref: DungeonMap, seed_value: int, progression: Dictionary = {}) -> Dictionary:
	if not ExpeditionState._json_value(raw) or map_ref == null:
		return {}
	for field in ["population", "rewards", "traps"]:
		var layout: Variant = raw.get(field)
		if not layout is Dictionary:
			return {}
		if layout.has("seed"):
			var expected_seed := GameSession._floor_generation_seed(seed_value, map_ref.map_id, "" if field == "population" else field)
			if layout.seed != str(expected_seed):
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
	return {"map": materialized, "population": GameSession._restore_population(destination, population), "rewards": GameSession._restore_generated_rewards(rewards), "traps": traps}


static func valid_progression(value: Dictionary) -> bool:
	if value.size() != 7 or not value.get("tier_id") is String or not ResourceCatalog.is_valid_id(value.tier_id):
		return false
	for key in ["reward_depth", "reward_victories"]:
		if not DungeonTreasureParameters._integer_in_range(value.get(key), 0, DungeonTreasureParameters.MAX_EXACT_INTEGER):
			return false
	if not value.get("boss_id") is String or (not value.boss_id.is_empty() and not AdventureBossEncounter.is_boss_id(value.boss_id)):
		return false
	var heal: Variant = value.get("heal_target_fraction")
	return DungeonPopulationParameters._number(heal) and heal >= 0.0 and heal <= 1.0 and value.get("use_combat_buffs") is bool and value.get("auto_equip") is bool


static func normalize_progression(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	for key in ["reward_depth", "reward_victories"]:
		result[key] = int(result[key])
	result.heal_target_fraction = float(result.heal_target_fraction)
	return result


static func _signature(data: Dictionary) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true).sha256_text()


static func input_signature(job: Dictionary) -> String:
	var input := job.duplicate(true)
	input.erase("status")
	input.erase("result")
	return _signature(input)
