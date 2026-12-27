extends SceneTree


func _geometry(size: Vector2i, label: String) -> DungeonMap:
	var prepared := DungeonGenerationParameters.prepare_adventure(size, "catacombs", 317)
	assert(prepared.ok, label + str(prepared))
	var generated := DungeonGenerationService.generate(prepared.parameters)
	assert(generated.ok, label + str(generated.get("error")))
	var dungeon: DungeonMap = generated.draft.map_data
	dungeon.map_id = "background_" + label
	return dungeon


func _party(profile: AdventureProfile, difficulty_id: String, raid: int, full: bool, previous_size: Vector2i) -> GameSession:
	var session := GameSession.create_adventure(profile, 9007199254740993, difficulty_id)
	assert(session != null)
	assert(session.adventure_hire(session.expedition.revision, HeroCatalog.DEFAULT_HERO_ID))
	if full:
		session.gold = 10000
		for hero_id in profile.available_hero_ids():
			if hero_id != HeroCatalog.DEFAULT_HERO_ID and session.party.size() < profile.max_party_size:
				assert(session.adventure_hire(session.expedition.revision, hero_id))
		session.hero.health = 1
		session.hero.energy = 0
		assert(session._receive_item("potion_energy_small", 2) == 2)
	for previous in range(1, raid):
		session.expedition._history.append({"raid_number": previous, "map_id": "completed_%d" % previous, "difficulty_id": difficulty_id, "statistics": {"width": previous_size.x, "height": previous_size.y}})
	return session


func _roundtrip(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func _select(session: GameSession, selected: DungeonMap) -> void:
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = [selected]
	for index in range(1, session.adventure_profile.offer_count):
		var other := DungeonMap.create_blank(selected.width, selected.height)
		other.map_id = "%s_unused_%d" % [selected.map_id, index]
		assert(other.place_entity("player_spawn", 1, 1, {}, "entry"))
		assert(other.place_entity("stairs_down", 2, 1, {}, "exit"))
		maps.append(other)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, selected.map_id))


func _case(profile: AdventureProfile, difficulty: AdventureDifficultyProfile, tier: AdventureProgressionTier, raid: int, previous_size: Vector2i, size: Vector2i, repeat: bool) -> void:
	var label := "%s_%s_%dx%d_raid%d" % [difficulty.difficulty_id, tier.tier_id, size.x, size.y, raid]
	print("Background case: ", label)
	var selected := _geometry(size, label)
	var solo := _party(profile, difficulty.difficulty_id, raid, false, previous_size)
	_select(solo, selected)
	var request := solo.expedition.generation_request()
	var job: Dictionary = request.job
	var offers := solo.expedition.offers()
	var full := _party(profile, difficulty.difficulty_id, raid, true, previous_size)
	var alternative := ExpeditionPreparation.create(full, selected, difficulty.difficulty_id)
	assert(not alternative.is_empty(), label)
	assert(solo.party_state_snapshot() != full.party_state_snapshot(), label)
	for field in ["seed", "geometry", "party", "progression", "difficulty_configuration", "algorithm_versions"]:
		assert(job[field] == alternative[field], label + ": " + field)
	assert(job.progression.tier_id == tier.tier_id and job.progression.reward_depth == tier.reward_depth and job.progression.reward_victories == tier.reward_victories, label)
	assert(not job.progression.boss_id.is_empty() == (raid % profile.progression_profile.boss_interval == 0), label)
	var worker := ExpeditionGenerationWorker.new()
	assert(worker.start(request, solo.expedition.revision, solo.get_instance_id()) == OK, label)
	assert(worker.start(request, solo.expedition.revision) == ERR_BUSY, label)
	# Change live resources while the frozen request is running.
	solo.gold += 17
	solo.hero.health = 1
	solo.hero.energy = 0
	var party_after := solo.party_state_snapshot()
	var shop := solo.expedition.shop_snapshot()
	var completion := {}
	var deadline := Time.get_ticks_msec() + 180000
	while completion.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
		completion = worker.poll()
	if completion.is_empty():
		worker.shutdown()
	assert(not completion.is_empty() and not completion.cancelled and not completion.result.is_empty(), label)
	assert(completion.scope == ExpeditionGenerationWorker.scope_for(job, solo.expedition.revision, solo.get_instance_id()), label)
	var result: Dictionary = completion.result
	assert(solo.expedition.generation_request() == request and solo.party_state_snapshot() == party_after and solo.expedition.shop_snapshot() == shop, label)
	assert(not full.adventure_publish_generation(full.expedition.revision, result), label)
	if repeat:
		var repeated := ExpeditionPreparation.compute(ExpeditionPreparation.request(_roundtrip(alternative)))
		assert(not repeated.is_empty() and ExpeditionPreparation._signature(repeated.content) == ExpeditionPreparation._signature(result.content), label)
	assert(solo.adventure_publish_generation(solo.expedition.revision, result), label)
	assert(not solo.adventure_publish_generation(solo.expedition.revision, result), label)
	assert(solo.expedition.offers() == offers and solo.expedition.shop_snapshot() == shop and solo.party_state_snapshot() == party_after, label)
	var ready := solo.expedition.generation_request()
	assert(ready.job.status == ExpeditionPreparation.READY and ExpeditionPreparation.compute(ready).is_empty(), label)
	assert(ExpeditionPreparation._signature(ready.job.result) == ExpeditionPreparation._signature(result.content), label)
	var restored := GameSession.from_progress_snapshot(_roundtrip(solo.progress_snapshot()), {})
	assert(restored != null, label)
	assert(ExpeditionPreparation._signature(restored.expedition.generation_request()) == ExpeditionPreparation._signature(ready), label)
	assert(restored.adventure_begin_exploration(restored.expedition.revision), label)
	assert(restored.map_data.map_id == selected.map_id and restored.map_data.terrain == selected.terrain, label)
	assert(restored.population_instances(selected.map_id) == result.content.population.instances, label)
	assert(not restored.adventure_begin_exploration(restored.expedition.revision), label)
	print("Background completed: ", label, ", attempt ", int(result.content.get("attempt", 0)) + 1, ", encounters ", result.content.population.instances.size(), ", rewards ", result.content.rewards.instances.size(), ", traps ", result.content.traps.instances.size())


func run_profile(difficulty_id: String) -> void:
	var profile := AdventureProfile.default_profile()
	assert(profile != null)
	var difficulty := profile.difficulty_settings.profile(difficulty_id)
	assert(difficulty != null)
	var difficulty_index := profile.difficulty_settings.profiles.find(difficulty)
	var cases := 0
	for tier in profile.progression_profile.tiers:
		var raid := tier.first_raid
		var previous_size := Vector2i.ZERO
		for previous in range(1, raid):
			var bounds := profile.size_profile.range_after(previous_size)
			previous_size = bounds.max_size if difficulty_index > 0 else bounds.min_size
		var bounds := profile.size_profile.range_after(previous_size)
		var lower: Vector2i = bounds.min_size
		var upper: Vector2i = bounds.max_size
		var size := upper if difficulty_index % 2 == 0 else Vector2i(lower.x, upper.y)
		await _case(profile, difficulty, tier, raid, previous_size, size, cases == 0)
		cases += 1
	print("Adventure background matrix ", difficulty_id, ": ", cases, " cases OK")
	quit()
