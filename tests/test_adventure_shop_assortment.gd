extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := AdventureProfile.default_profile()
	assert(profile != null)
	_test_progression(profile)
	_test_independence(profile)
	_test_custom_configuration(profile)
	print("Adventure shop assortment OK")
	quit()


func _test_progression(profile: AdventureProfile) -> void:
	var progression := profile.progression_profile
	var shop := profile.shop_profile
	assert(shop.is_valid(progression))
	assert(shop.assortment_for_raid(progression, 0).is_empty())
	var previous := {}
	var starts := range(1, 70)
	for index in range(starts.size()):
		var raid: int = starts[index]
		var tier := progression.tier_for_raid(raid)
		var assortment := shop.assortment_for_raid(progression, raid, true)
		assert(assortment.tier_id == tier.assortment_tier_id)
		assert(assortment.stock_slots == mini(shop.tier_by_id(tier.assortment_tier_id).stock_slots, assortment.item_weights.size()))
		assert(assortment.item_weights.size() >= assortment.stock_slots)
		assert(assortment.category_weights.has(ItemDefinition.TradeCategory.ACCESSORY) == (raid >= 21))
		assert(assortment.guarantee_health_potions and assortment.guarantee_energy_potions)
		for id in assortment.item_weights:
			var item := ItemCatalog.get_item(id)
			assert(ItemCatalog.is_listed(id) and ItemPriceService.is_tradeable(item))
			assert(assortment.item_weights[id] > 0)
			assert(assortment.category_weights[item.trade_category] > 0)
			var bounds: Vector2i = assortment.quantity_ranges[item.trade_category]
			assert(bounds.x >= 1 and bounds.y >= bounds.x)
			if item.category == ItemDefinition.Category.EQUIPMENT:
				assert(bounds == Vector2i.ONE)
				var slot := item.equipment_slot
				var first: int = shop.equipment_first_raids[slot]
				assert(raid >= first if slot in shop.shop_hard_gate_slots else raid + shop.shop_lead_raids >= first)
				if slot in shop.boss_required_slots:
					assert(not shop.assortment_for_raid(progression, raid, false).item_weights.has(id))
				var variants: Dictionary = assortment.equipment_variants[id]
				assert(not variants.quality_weights.is_empty() and not variants.rarity_weights.is_empty())
				for rarity_id in variants.rarity_weights:
					assert(rarity_id != ItemInstance.Rarity.UNIQUE)
					assert(raid + shop.shop_lead_raids >= shop.rarity_first_raids[rarity_id])
					var rarity := ItemMagicCatalog.rarity(rarity_id)
					assert(rarity.accepts(item) and rarity.minimum_affixes <= ItemMagicCatalog.rollable_affixes(item).size())
				for quality_id in variants.quality_weights:
					assert(ItemMagicCatalog.quality(quality_id).accepts(item))
					assert(raid + shop.shop_lead_raids >= shop.quality_first_raids[quality_id])
				if index == 0:
					assert(variants.rarity_weights.keys() == [ItemInstance.Rarity.COMMON])
					assert(variants.quality_weights.keys() == [ItemMagicCatalog.RULES.default_quality_id])
			else:
				assert(not assortment.equipment_variants.has(id))
		for forbidden in ["gold", "key", "burolom_drill", "helmet_buried_king", "leather_armor"]:
			assert(not assortment.item_weights.has(forbidden))
		for retired_id in ItemCatalog.RETIRED_ITEM_IDS:
			assert(not assortment.item_weights.has(retired_id))
			assert(not assortment.equipment_variants.has(retired_id))
		assert(assortment.item_weights.has("potion_health_small"))
		assert(assortment.item_weights.has("potion_health_medium") == (raid >= 4))
		assert(assortment.item_weights.has("potion_health_large") == (raid >= 15))
		if not previous.is_empty():
			assert(assortment.stock_slots >= previous.stock_slots)
			assert(assortment.item_weights.size() >= previous.item_weights.size())
			for id in previous.item_weights:
				assert(assortment.item_weights.has(id))
		print("Shop ", assortment.tier_id, ": candidates=", assortment.item_weights.size(), ", slots=", assortment.stock_slots)
		previous = assortment
	assert(shop.assortment_for_raid(progression, 1000000, true) == previous)
	assert(ItemCatalog.possible_loot_ids(100).has("helmet_buried_king"))
	assert(previous.equipment_variants.armor_canvas_jacket.rarity_weights.has(ItemInstance.Rarity.MAGIC))
	assert(previous.equipment_variants.armor_canvas_jacket.quality_weights.has("masterwork"))


func _test_independence(profile: AdventureProfile) -> void:
	var solo := GameSession.create_adventure(profile, 42, "quiet_descent")
	var full := GameSession.create_adventure(profile, 99, "inferno")
	assert(solo != null and full != null)
	assert(solo.add_party_member("varg"))
	full.gold = 99999
	for id in ["varg", "greb", "burolom", "luma"]:
		assert(full.add_party_member(id))
	full.hero.health = 1
	full.hero.energy = 0
	full.loot_victories = 10000
	assert(full._receive_item("potion", 3) == 3)
	for session in [solo, full]:
		for raid in range(1, 8):
			session.expedition._history.append({"raid_number": raid, "map_id": "old_%d" % raid, "difficulty_id": session.expedition.difficulty_id, "statistics": {}})
	var before_solo := solo.party_state_snapshot()
	var before_full := full.party_state_snapshot()
	var expected := solo.adventure_shop_assortment()
	assert(not expected.is_empty())
	assert(expected == full.adventure_shop_assortment())
	assert(expected.tier_id == profile.progression_profile.tier_for_raid(8).assortment_tier_id)
	var changed := full.adventure_shop_assortment()
	changed.item_weights.clear()
	changed.equipment_variants.armor_canvas_jacket.rarity_weights.clear()
	changed.quantity_ranges.clear()
	assert(expected == full.adventure_shop_assortment())
	assert(before_solo == solo.party_state_snapshot() and before_full == full.party_state_snapshot())
	assert(not solo.expedition.shop_snapshot().initialized and not full.expedition.shop_snapshot().initialized)
	assert(GameSession.create_adventure(profile, 42).adventure_shop_assortment().is_empty())


func _test_custom_configuration(profile: AdventureProfile) -> void:
	var custom := profile.duplicate() as AdventureProfile
	custom.shop_profile = profile.shop_profile.duplicate(true) as AdventureShopProfile
	custom.progression_profile = profile.progression_profile.duplicate(true) as AdventureProgressionProfile
	var step := profile.progression_profile.tiers[1].duplicate(true) as AdventureProgressionTier
	custom.progression_profile.tiers[1] = step
	step.first_raid = 5
	assert(custom.validation_error().is_empty())
	assert(custom.shop_profile.assortment_for_raid(custom.progression_profile, 4).tier_id == "tier_1")
	assert(custom.shop_profile.assortment_for_raid(custom.progression_profile, 5).tier_id == "tier_2")
	assert(profile.progression_profile.tiers[1].first_raid == 4)
	var original := custom.shop_profile.tiers[1]
	var extra := original.duplicate(true) as AdventureShopTier
	extra.tier_id = "custom_supply"
	extra.item_weights = {"armor_canvas_jacket": 20, "potion_health_medium": 5}
	extra.stock_slots = 11
	custom.shop_profile.tiers.append(extra)
	step.assortment_tier_id = extra.tier_id
	assert(custom.validation_error().is_empty())
	var result := custom.shop_profile.assortment_for_raid(custom.progression_profile, 5)
	assert(result.tier_id == extra.tier_id and result.stock_slots == mini(11, result.item_weights.size()) and result.item_weights.armor_canvas_jacket == 20)
	assert(result.item_weights.has("helmet_canvas_hood"))
	assert(not result.item_weights.has("armor_ranger_jacket"))
	assert(profile.shop_profile.tier_by_id("custom_supply") == null)
	extra.item_weights["key"] = 1
	assert(custom.validation_error() == "invalid_shop_profile")
	extra.item_weights.erase("key")
	extra.rarity_weights[999] = 1
	assert(custom.validation_error() == "invalid_shop_profile")
	extra.rarity_weights.erase(999)
	extra.quantity_ranges[ItemDefinition.TradeCategory.POTION] = Vector2i(3, 2)
	assert(custom.validation_error() == "invalid_shop_profile")
	extra.quantity_ranges[ItemDefinition.TradeCategory.POTION] = Vector2i(1, 2)
	step.assortment_tier_id = "missing"
	assert(custom.validation_error() == "invalid_shop_profile")
	step.assortment_tier_id = extra.tier_id
	assert(custom.validation_error().is_empty())
