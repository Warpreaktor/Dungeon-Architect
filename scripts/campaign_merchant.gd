class_name CampaignMerchant
extends RefCounted


static func seed_for(session: GameSession, map_id: String) -> int:
	return GameSession._floor_generation_seed(session._population_run_seed, map_id, "merchant")


static func assortment_raid(session: GameSession, profile: AdventureProgressionProfile) -> int:
	session._ensure_monster_states()
	var encounters: Dictionary = session._monster_entities_by_floor.get(session.map_data.map_id, {})
	var raid := 1
	for tier in profile.tiers:
		if tier.reward_victories <= encounters.size():
			raid = maxi(raid, tier.first_raid)
	for entity: Dictionary in encounters.values():
		for id in DungeonMap.monster_party_ids(entity):
			var monster := MonsterCatalog.definition(id)
			if monster == null:
				continue
			for tier in profile.tiers:
				var available: bool = float(tier.boss_weights.get(id, 0.0)) > 0.0 if monster.rank == MonsterDefinition.Rank.BOSS else (float(tier.rank_weights.get(monster.rank, 0.0)) > 0.0 and float(tier.species_weights.get(id, 1.0)) > 0.0)
				if available:
					raid = maxi(raid, tier.first_raid)
					break
	return raid


static func generate(session: GameSession, profile: AdventureProfile) -> Dictionary:
	var seed_value := seed_for(session, session.map_data.map_id)
	var assortment := profile.shop_profile.assortment_for_raid(profile.progression_profile, assortment_raid(session, profile.progression_profile), false, false)
	var shop := ExpeditionShopState.restore(AdventureShopGenerator.generate(assortment, seed_value, profile.shop_profile.price_context), seed_value)
	if shop.is_empty():
		return {}
	var serial := session._next_item_instance_number
	for offer: Dictionary in shop.stock:
		for instance: Dictionary in offer.instances:
			serial += 1
			instance.instance_id = "item_%d" % serial
	session._next_item_instance_number = serial
	return shop


static func valid_instances(shop: Dictionary, seen: Dictionary, serial: int) -> bool:
	for section in ["stock", "buyback"]:
		for offer: Dictionary in shop.get(section, []):
			for instance: Dictionary in offer.instances:
				var id: String = instance.instance_id
				var number := id.trim_prefix("item_")
				if not id.begins_with("item_") or not number.is_valid_int() or int(number) < 1 or int(number) > serial or seen.has(id):
					return false
				seen[id] = true
	return true
