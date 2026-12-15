extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := AdventureProfile.default_profile()
	assert(profile != null)
	var magic_count := 0
	var generated_count := 0
	for step in profile.progression_profile.tiers:
		var assortment := profile.shop_profile.assortment_for_raid(profile.progression_profile, step.first_raid)
		var previous: Array = []
		var changed := false
		for seed_value in range(32):
			var seed_id := 123456789012345 + seed_value
			var shop := AdventureShopGenerator.generate(assortment, seed_id)
			assert(not shop.is_empty() and shop.stock.size() == assortment.stock_slots)
			assert(shop == AdventureShopGenerator.generate(assortment, seed_id))
			var restored := ExpeditionShopState.restore(JSON.parse_string(JSON.stringify(shop)), seed_id)
			assert(not restored.is_empty())
			assert(_canonical(shop) == _canonical(restored))
			var seen := {}
			var effects := {}
			var ids: Array = []
			for entry in shop.stock:
				var item := ItemCatalog.get_item(entry.item_id)
				assert(assortment.item_weights.has(item.item_id) and not seen.has(item.item_id))
				seen[item.item_id] = true
				ids.append(item.item_id)
				var bounds: Vector2i = assortment.quantity_ranges[item.trade_category]
				assert(entry.remaining >= bounds.x and entry.remaining <= bounds.y)
				var instance: ItemInstance = null
				if item.category == ItemDefinition.Category.EQUIPMENT:
					assert(entry.instances.size() == 1 and entry.remaining == 1)
					instance = ItemInstance.from_dict(entry.instances[0])
					assert(instance != null and instance.durability == ItemDurabilityService.maximum(item, instance))
					var variants: Dictionary = assortment.equipment_variants[item.item_id]
					assert(variants.quality_weights.has(instance.quality_id) and variants.rarity_weights.has(instance.rarity))
					assert(instance.rarity in [ItemInstance.Rarity.COMMON, ItemInstance.Rarity.MAGIC] and instance.unique_id.is_empty())
					if instance.rarity == ItemInstance.Rarity.MAGIC:
						magic_count += 1
				else:
					assert(entry.instances.is_empty())
					effects[item.consumable_effect] = true
				assert(entry.price == ItemPriceService.quote(item, instance).unit_buy_price and entry.price > 0)
			assert(effects.has(ItemDefinition.ConsumableEffect.HEAL) and effects.has(ItemDefinition.ConsumableEffect.ENERGY))
			changed = changed or (not previous.is_empty() and previous != ids)
			previous = ids
			generated_count += 1
		assert(changed)
	var early := profile.shop_profile.assortment_for_raid(profile.progression_profile, 1)
	var invalid := early.duplicate(true)
	invalid.item_weights.erase("potion_energy_small")
	assert(AdventureShopGenerator.generate(invalid, 10).is_empty())
	invalid = early.duplicate(true)
	invalid.stock_slots = 1
	assert(AdventureShopGenerator.generate(invalid, 10).is_empty())
	assert(magic_count > 0)
	_test_custom_stock(early)
	_test_energy()
	_test_session()
	print("Adventure shop generation OK: ", generated_count, " shops; ", magic_count, " magic items")
	quit()


func _test_custom_stock(assortment: Dictionary) -> void:
	var custom := assortment.duplicate(true)
	custom.stock_slots = 3
	custom.item_weights = {"armor_canvas_jacket": 1, "potion_health_small": 1, "potion_energy_small": 1}
	custom.quantity_ranges[ItemDefinition.TradeCategory.ARMOR] = Vector2i(2, 2)
	var context := TradePriceContext.new()
	context.category_buy_percent = {ItemDefinition.TradeCategory.ARMOR: 80}
	var shop := AdventureShopGenerator.generate(custom, 45, context)
	assert(not shop.is_empty())
	var entry: Dictionary = shop.stock[2]
	assert(entry.item_id == "armor_canvas_jacket" and entry.remaining == 2 and entry.instances.size() == 2)
	assert(entry.instances[0].instance_id != entry.instances[1].instance_id)
	for data in entry.instances:
		var instance := ItemInstance.from_dict(data)
		assert(instance != null and entry.price == ItemPriceService.quote(ItemCatalog.get_item("armor_canvas_jacket"), instance, 1, context).unit_buy_price)
	var after := ExpeditionShopState.after_purchase(shop, entry.id, 1)
	assert(after.stock[2].remaining == 1 and after.stock[2].instances[0] == entry.instances[1])


func _canonical(data: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true)


func _test_energy() -> void:
	var map_ref := DungeonMap.create_blank(5, 5)
	assert(map_ref.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for(map_ref, "varg")
	assert(session._receive_item("potion_energy_small", 3) == 3)
	var item := ItemCatalog.get_item("potion_energy_small")
	assert(item != null and item.icon != null and DescriptionTemplate.unresolved_tokens(item.get_description()).is_empty())
	assert(not session.use_item(item.item_id).used and session.carried_items[item.item_id] == 3)
	session.hero.energy = 0
	var hp := session.hero.health
	assert(session.use_item(item.item_id).used)
	assert(session.hero.energy == mini(item.effect_value, session.hero.definition.max_energy) and session.hero.health == hp)
	assert(session.carried_items[item.item_id] == 2)
	var battle := BattleState.begin(MonsterCatalog.get_monster("lobar"), session.hero)
	var actor := battle.get_hero()
	actor.change_energy(-actor.current_energy())
	assert(session.use_combat_item(item.item_id, battle).used)
	assert(actor.current_energy() == mini(item.effect_value, actor.max_energy) and actor.current_energy() == session.hero.energy)
	assert(session.carried_items[item.item_id] == 1)
	actor.change_energy(actor.max_energy)
	assert(not session.use_combat_item(item.item_id, battle).used and session.carried_items[item.item_id] == 1)
	assert(battle.flow.start_phase())
	actor.change_energy(-actor.current_energy())
	assert(not session.use_combat_item(item.item_id, battle).used and session.carried_items[item.item_id] == 1)


func _test_session() -> void:
	var session := GameSession.create_adventure(null, 42, "inferno")
	assert(session.add_party_member("varg"))
	assert(session.adventure_generate_shop_stock().is_empty())
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(3):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map_ref := DungeonMap.create_blank(size.x, size.y)
		map_ref.map_id = "shop_test_%d" % index
		assert(map_ref.place_entity("player_spawn", 2, 2))
		assert(map_ref.place_entity("stairs_down", 3, 2))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	var before := session.party_state_snapshot()
	var stock := session.adventure_generate_shop_stock()
	assert(not stock.is_empty() and session.expedition.shop_snapshot().initialized)
	assert(session.party_state_snapshot() == before)
	assert(not session.adventure_ensure_shop(session.expedition.revision))
	assert(session.adventure_generate_shop_stock() == session.expedition.shop_snapshot())
