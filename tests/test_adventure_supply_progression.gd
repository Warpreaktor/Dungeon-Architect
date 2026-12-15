extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := AdventureProfile.default_profile()
	assert(profile != null)
	var progression := profile.progression_profile
	var shop := profile.shop_profile
	var previous: Array = []
	var random_count := 0
	var planned_count := 0
	var rng := RandomNumberGenerator.new()
	for step in progression.tiers:
		var raid := step.first_raid
		var supply := shop.reward_supply_for_raid(progression, raid)
		var assortment := shop.assortment_for_raid(progression, raid)
		for id in previous:
			assert(id in supply.item_ids)
		for id in assortment.item_weights:
			assert(id in supply.item_ids)
		for id in supply.item_ids:
			var item := ItemCatalog.get_item(id)
			if raid < progression.tiers[2].first_raid:
				assert(item.equipment_slot not in [ItemDefinition.EquipmentSlot.RING, ItemDefinition.EquipmentSlot.NECK])
				assert(item.equipment_slot != ItemDefinition.EquipmentSlot.HEAD or item.perception_bonus <= 0)
			if raid == 1:
				assert(item.weapon_damage <= 2 and item.defense_bonus <= 2 and item.armor_bonus == 0)
				assert(item.item_id not in ["potion_strength_small", "potion_vision_small", "potion_health_medium", "potion_energy_medium"])
		assert(("potion_strength_large" in supply.item_ids) == (raid >= progression.tiers[5].first_raid))
		assert(("helmet_miner" in supply.item_ids) == (raid >= progression.tiers[3].first_raid))
		assert(("helmet_buried_king" in supply.item_ids) == (raid >= progression.tiers.back().first_raid))
		for seed_value in range(24):
			var stock := AdventureShopGenerator.generate(assortment, seed_value)
			assert(not stock.is_empty())
			for offer in stock.stock:
				assert(offer.item_id in supply.item_ids)
			for id in LootProfileCatalog.list_ids():
				var loot := LootProfileCatalog.get_profile(id)
				rng.seed = seed_value
				for level in range(1, LootProfile.REWARD_LEVELS.size() + 1):
					for depth in [0.0, 0.5, 1.0]:
						var context := {"effective_depth": depth, "reward_supply": supply}
						for reward in loot.roll(rng, 100000, 100000, level, context):
							assert(reward.item_id in supply.item_ids)
							if reward.has("loot_stage"):
								assert(reward.loot_stage == supply.loot_stage)
							random_count += 1
		# High budget and maximum depth deliberately cannot bypass supply.
		var map := DungeonMap.create_blank(12, 8)
		assert(map.place_entity("player_spawn", 1, 1))
		assert(map.place_entity("stairs_down", 10, 6))
		var cells: Array[Vector2i] = [Vector2i(3, 2), Vector2i(5, 4), Vector2i(9, 6)]
		var parameters := DungeonTreasureParameters.prepare("treasury").parameters as DungeonTreasureParameters
		for seed_value in range(8):
			var context := {"reference_budget": 10000.0, "reference_ceiling": 10000.0, "floor_depth": 10000, "victories": 10000, "reward_supply": supply}
			var result := DungeonRewardBudget.plan(map, cells, parameters, context, seed_value)
			assert(result.ok and result.allocated > 0.0)
			for allocation in result.allocations:
				for reward in allocation.rewards:
					assert(reward.item_id in supply.item_ids)
					for data in reward.get("instances", []):
						var instance := ItemInstance.from_dict(data)
						assert(instance != null)
						assert(ItemMagicCatalog.quality(instance.quality_id).minimum_loot_stage <= supply.loot_stage)
						assert(ItemMagicCatalog.rarity(instance.rarity).minimum_loot_stage <= supply.loot_stage)
					planned_count += 1
		previous = supply.item_ids
		print("Supply ", step.tier_id, ": ", supply.item_ids.size(), " reward types, ", assortment.item_weights.size(), " trade types")
	_test_runtime(profile)
	print("Adventure supply: ", random_count, " random reward entries; ", planned_count, " planned entries")
	quit()


func _test_runtime(profile: AdventureProfile) -> void:
	var session := GameSession.create_adventure(profile, 42, "cursed_catacombs")
	assert(session.adventure_hire(session.expedition.revision, "varg"))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(profile.offer_count):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map := DungeonMap.create_blank(size.x, size.y)
		map.map_id = "supply_%d" % index
		assert(map.place_entity("player_spawn", 1, 1))
		assert(map.place_entity("stairs_down", 8, 8))
		maps.append(map)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	var request := session.expedition.generation_request()
	var supply: Dictionary = request.job.progression.reward_supply
	assert(supply == profile.shop_profile.reward_supply_for_raid(profile.progression_profile, 1))
	var snapshot := session.progress_snapshot()
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), {})
	assert(restored != null and restored.expedition.generation_request().job.progression.reward_supply == supply)
	session = restored
	var generated := ExpeditionPreparation.compute(session.expedition.generation_request())
	assert(not generated.is_empty())
	assert(not generated.content.rewards.instances.is_empty())
	for entity: Dictionary in generated.content.rewards.instances.values():
		var payload := DungeonRewardPayload.from_entity(entity)
		assert(payload != null)
		for reward in payload.fixed_rewards:
			assert(reward.item_id in supply.item_ids)
	assert(session.adventure_publish_generation(session.expedition.revision, generated))
	assert(session.adventure_confirm_departure(session.expedition.revision))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.expedition.active_progression().reward_supply == supply)
	restored = GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot(), "", true, true)), {})
	assert(restored != null and restored.expedition.active_progression().reward_supply == supply)
	session = restored
	var chest := {"id": "chest_test", "type": "chest", "x": 8, "y": 7, "properties": {"loot_mode": "random", "loot_level": 3, "loot_profile_id": "boss"}}
	var count := 0
	for seed_value in range(32):
		session.trap_random.seed = seed_value
		for reward in session._resolve_source_rewards(chest):
			assert(reward.item_id in supply.item_ids)
			count += 1
	assert(count > 0)
