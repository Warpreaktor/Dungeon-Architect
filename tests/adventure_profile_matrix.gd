extends SceneTree


func _map(size: Vector2i, architecture: String, seed_value: int) -> DungeonMap:
	var input := DungeonGenerationParameters.prepare_adventure(size, architecture, seed_value)
	assert(input.ok, str(input))
	var result := DungeonGenerationService.generate(input.parameters)
	assert(result.ok, str(result))
	var dungeon: DungeonMap = result.draft.map_data
	dungeon.map_id = "matrix_%s_%dx%d" % [architecture, size.x, size.y]
	assert(AdventureBossEncounter.exit_cell(dungeon) != DungeonPopulationGeometry.NO_CELL)
	return dungeon


func _session(profile: AdventureProfile, difficulty_id: String, raid: int, full: bool, seed_value: int = 9007199254740993) -> GameSession:
	var session := GameSession.create_adventure(profile, seed_value, difficulty_id)
	assert(session != null)
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	if full:
		session.gold = 10000
		for id in HeroCatalog.list_ids():
			if id != HeroCatalog.DEFAULT_HERO_ID:
				assert(session.adventure_hire(session.expedition.revision, id))
		assert(session._receive_item("sword", 1) == 1)
		assert(not session.inventory_slot_ids().has("sword") or session.equip_item("sword"))
		assert(session.hero.equipped_weapon_id == "sword")
		assert(session._receive_item("potion", 3) == 3)
		session.hero.health = 1
		session.hero.energy = 0
		session.loot_victories = 10000
	for index in range(1, raid):
		session.expedition._history.append({"raid_number": index, "map_id": "completed_%d" % index, "difficulty_id": difficulty_id, "statistics": {}})
	return session


func _roundtrip(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func _compute(job: Dictionary) -> Dictionary:
	return ExpeditionPreparation.compute(ExpeditionPreparation.request(job))


func _inspect(content: Dictionary, job: Dictionary, map_ref: DungeonMap) -> Dictionary:
	var config := DungeonPopulationConfiguration.from_metadata(job.difficulty_configuration)
	var settings: Dictionary = config.parameters.to_dict().settings
	var budget := DungeonPopulationBudget.calculate(map_ref, config.parameters)
	assert(budget.ok)
	var geometry: DungeonPopulationGeometry = budget.geometry
	var distribution: DungeonPopulationDistribution = budget.distribution
	var population: Dictionary = content.population
	var boss_seed := GameSession._floor_generation_seed(int(job.seed), map_ref.map_id, "boss")
	assert(AdventureBossEncounter.matches(population, map_ref, job.progression.boss_id, boss_seed))
	var stats := {"monsters": 0, "encounters": 0, "danger": 0.0, "early": 0.0, "reward_value": 0.0, "reward_sources": 0, "traps": 0, "bosses": 0, "area": geometry.area_cells().size(), "early_cells": 0, "late": 0.0, "mandatory_danger": 0.0, "species": {}, "group_sizes": {}}
	for cell in geometry.area_cells():
		stats.early_cells += int(geometry.depth_at(cell) <= 0.5)
	var occupied := {}
	for entity: Dictionary in population.instances.values():
		var cell := Vector2i(int(entity.x), int(entity.y))
		assert(not occupied.has(cell))
		occupied[cell] = true
		if AdventureBossEncounter.is_guard(entity, map_ref):
			stats.bosses += 1
			assert(MonsterGroupMovement.for_entity(entity, map_ref).radius == 0)
			continue
		assert(geometry.is_candidate(cell) and distribution.quality_at(cell) >= float(settings.local_quality_floor) - 0.00001)
		assert(not geometry.cell_info(cell).entrance_protected)
		var party := DungeonMap.monster_party_ids(entity)
		assert(party.size() <= distribution.group_limit_at(cell, settings.max_group_size))
		stats.encounters += 1
		stats.monsters += party.size()
		var group_key := str(party.size())
		stats.group_sizes[group_key] = int(stats.group_sizes.get(group_key, 0)) + 1
		for id in party:
			assert(not AdventureBossEncounter.is_boss_id(id) and float(settings.monster_weights.get(id, 0.0)) > 0.0)
			var cost := float(budget.danger_costs[id])
			stats.danger += cost
			stats.species[id] = int(stats.species.get(id, 0)) + 1
			if geometry.cell_info(cell).get("mandatory_route", false):
				stats.mandatory_danger += cost
			if geometry.depth_at(cell) <= 0.5:
				stats.early += cost
			else:
				stats.late += cost
	assert(stats.monsters <= budget.new_count and stats.encounters <= budget.new_encounters)
	assert(stats.danger <= budget.danger_budget + 0.00001)
	for entity: Dictionary in content.rewards.instances.values():
		var payload := DungeonRewardPayload.from_entity(entity)
		assert(payload != null and not payload.random_mode)
		var valuation := DungeonRewardValue.evaluate_rewards(payload.fixed_rewards)
		assert(valuation.valid and valuation.resolved)
		stats.reward_value += valuation.value
		stats.reward_sources += 1
	for trap: Dictionary in content.traps.instances:
		if trap.position.kind == "door":
			continue
		var cell := Vector2i(int(trap.position.x), int(trap.position.y))
		assert(not occupied.has(cell) and cell != map_ref.find_entity_position("player_spawn") and cell != map_ref.find_entity_position("stairs_down"))
	stats.traps = content.traps.instances.size()
	return stats


func _compute_population(job: Dictionary, map_ref: DungeonMap) -> Dictionary:
	var context := GameSession.new(PlaythroughCategory.ADVENTURE)
	assert(context.restore_party_state(job.party))
	context._population_run_seed = int(job.seed)
	var destination := map_ref.copy_for_population().copy_for_play()
	destination.metadata.merge(job.difficulty_configuration.duplicate(true), true)
	var population := context._prepare_floor_population(destination, destination.find_entity_position("player_spawn"), null)
	assert(not population.is_empty())
	var boss_id: String = job.progression.boss_id
	if not boss_id.is_empty():
		assert(AdventureBossEncounter.add(population, destination, boss_id, GameSession._floor_generation_seed(int(job.seed), map_ref.map_id, "boss")))
	var content := ExpeditionPreparation._encode_layers({"population": population, "rewards": GameSession._empty_generated_rewards(), "traps": DungeonTrapSessionLayout.empty()})
	assert(DungeonFloorContentService.validate(map_ref, content, job.difficulty_configuration).ok)
	return {"content": content}


func _case(profile: AdventureProfile, difficulty: AdventureDifficultyProfile, tier: AdventureProgressionTier, raid: int, map_ref: DungeonMap, seed_value: int = 9007199254740993, population_only: bool = false) -> Dictionary:
	var solo := _session(profile, difficulty.difficulty_id, raid, false, seed_value)
	var full := _session(profile, difficulty.difficulty_id, raid, true, seed_value)
	var source := map_ref.to_dict()
	var solo_before := solo.party_state_snapshot()
	var full_before := full.party_state_snapshot()
	assert(solo_before != full_before)
	var first := ExpeditionPreparation.create(solo, map_ref, difficulty.difficulty_id)
	var second := ExpeditionPreparation.create(full, map_ref, difficulty.difficulty_id)
	var label := "%s/%s/%s/raid %d" % [difficulty.difficulty_id, tier.tier_id, map_ref.map_id, raid]
	assert(not first.is_empty() and not second.is_empty(), label)
	assert(first.progression.tier_id == tier.tier_id and first.progression == second.progression, label)
	assert(first.party == second.party and first.difficulty_configuration == second.difficulty_configuration, label)
	assert(AdventureDifficultyProfile.restore_configuration(_roundtrip(tier.configuration(difficulty))) == first.difficulty_configuration, label)
	assert(first.progression.boss_id.is_empty() == (raid % profile.progression_profile.boss_interval != 0), label)
	var original := _compute_population(first, map_ref) if population_only else _compute(first)
	var repeated := _compute_population(_roundtrip(second), map_ref) if population_only else _compute(_roundtrip(second))
	assert(not original.is_empty() and not repeated.is_empty(), label)
	assert(ExpeditionPreparation._signature(original.content) == ExpeditionPreparation._signature(repeated.content), label)
	if not population_only:
		assert(not ExpeditionPreparation.decode_job_content(first, _roundtrip(original.content), map_ref).is_empty(), label)
	assert(int(original.content.get("attempt", 0)) < DungeonFloorContentService.MAX_ATTEMPTS, label)
	assert(map_ref.to_dict() == source and solo.party_state_snapshot() == solo_before and full.party_state_snapshot() == full_before, label)
	var stats := _inspect(original.content, first, map_ref)
	if population_only:
		for field in ["reward_value", "reward_sources", "traps"]:
			stats.erase(field)
	stats["attempts"] = int(original.content.get("attempt", 0)) + 1
	stats["content_hash"] = ExpeditionPreparation._signature(original.content)
	print(label, ": ", stats)
	return stats


func run_profile(difficulty_id: String) -> void:
	var profile := AdventureProfile.default_profile()
	assert(profile != null and profile.validation_error().is_empty())
	var progression := profile.progression_profile
	var compact := _map(Vector2i(8, 8), "burrows", 317)
	var regular := _map(Vector2i(24, 24), "catacombs", 317)
	var cases := 0
	for difficulty in profile.difficulty_settings.profiles:
		if difficulty.difficulty_id != difficulty_id:
			continue
		var baseline := difficulty.generation_configuration()
		var first_stats: Dictionary = {}
		var last_stats: Dictionary = {}
		for tier in progression.tiers:
			var raid := tier.first_raid
			if raid % progression.boss_interval == 0:
				raid += 1
			assert(progression.tier_for_raid(raid) == tier)
			var stats := _case(profile, difficulty, tier, raid, regular)
			if tier == progression.tiers.front():
				first_stats = stats
			if tier == progression.tiers.back():
				last_stats = stats
			var boss_raid := ceili(float(tier.first_raid) / progression.boss_interval) * progression.boss_interval
			assert(progression.tier_for_raid(boss_raid) == tier)
			_case(profile, difficulty, tier, boss_raid, compact)
			cases += 2
		assert(last_stats.danger > first_stats.danger and last_stats.early > first_stats.early, difficulty.difficulty_id)
		assert(difficulty.generation_configuration() == baseline)
		assert(progression.tier_for_raid(1000000) == progression.tiers.back())
	assert(cases == progression.tiers.size() * 2)
	print("Adventure profile matrix: ", cases, " cases, two parties per case OK")
	quit()
