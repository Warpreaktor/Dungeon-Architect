extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session(difficulty: String, seed_value: int, context: TradePriceContext = null) -> GameSession:
	var profile := AdventureProfile.default_profile().duplicate() as AdventureProfile
	profile.shop_profile = profile.shop_profile.duplicate() as AdventureShopProfile
	profile.shop_profile.price_context = context
	var session := GameSession.create_adventure(profile, seed_value, difficulty)
	assert(session.adventure_hire(session.expedition.revision, "varg"))
	assert(session.gold == profile.starting_gold - profile.hire_price("varg"))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(profile.offer_count):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map_ref := DungeonMap.create_blank(size.x, size.y)
		map_ref.map_id = "balance_%d" % index
		assert(map_ref.place_entity("player_spawn", 2, 2))
		assert(map_ref.place_entity("stairs_down", 3, 2))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	return session


func _context(buy: int, sell: int) -> TradePriceContext:
	var context := TradePriceContext.new()
	context.buy_percent = buy
	context.sell_percent = sell
	return context


func _contexts() -> Array[TradePriceContext]:
	var rules := ItemPriceService.RULES
	var categories := _context(100, 100)
	categories.category_buy_percent = {ItemDefinition.TradeCategory.ARMOR: rules.minimum_buy_percent, ItemDefinition.TradeCategory.POTION: rules.maximum_buy_percent}
	categories.category_sell_percent = {ItemDefinition.TradeCategory.ARMOR: rules.maximum_sell_percent, ItemDefinition.TradeCategory.POTION: 0}
	return [_context(100, 100), _context(rules.minimum_buy_percent, rules.maximum_sell_percent), _context(rules.maximum_buy_percent, 0), categories]


func _test_matrix() -> void:
	var profile := AdventureProfile.default_profile()
	var rules := ItemPriceService.RULES
	var cheapest := _context(rules.minimum_buy_percent, 0)
	var dearest_sale := _context(100, rules.maximum_sell_percent)
	var count := 0
	var item_count := 0
	for tier in profile.progression_profile.tiers:
		var assortment := profile.shop_profile.assortment_for_raid(profile.progression_profile, tier.first_raid)
		for sample in range(12):
			var seed_value := 7346153737 + sample
			var baseline := AdventureShopGenerator.generate(assortment, seed_value)
			for context in _contexts():
				var shop := AdventureShopGenerator.generate(assortment, seed_value, context)
				assert(shop.stock.size() == assortment.stock_slots)
				var effects := {}
				var ids := {}
				for index in range(shop.stock.size()):
					var entry: Dictionary = shop.stock[index]
					var original: Dictionary = baseline.stock[index]
					var item := ItemCatalog.get_item(entry.item_id)
					assert(entry.item_id == original.item_id and entry.remaining == original.remaining and entry.instances == original.instances)
					assert(not ids.has(entry.item_id))
					ids[entry.item_id] = true
					var instance := ItemInstance.from_dict(entry.instances[0]) if not entry.instances.is_empty() else null
					if instance != null:
						assert(instance.rarity in [ItemInstance.Rarity.COMMON, ItemInstance.Rarity.MAGIC] and instance.unique_id.is_empty())
					else:
						effects[item.consumable_effect] = true
					var price := ItemPriceService.quote(item, instance, 1, context)
					assert(price.valid and entry.price == price.buy_price and price.sell_price < price.buy_price)
					assert(ItemPriceService.quote(item, instance, 1, dearest_sale).sell_price < ItemPriceService.quote(item, instance, 1, cheapest).buy_price)
					item_count += 1
				assert(effects.has(ItemDefinition.ConsumableEffect.HEAL) and effects.has(ItemDefinition.ConsumableEffect.ENERGY))
				var restored := ExpeditionShopState.restore(JSON.parse_string(JSON.stringify(shop)), seed_value)
				assert(not restored.is_empty() and _canonical(restored) == _canonical(shop))
				count += 1
	print("Shop balance matrix: ", count, " shops; ", item_count, " offer checks")


func _canonical(data: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true)


func _potion_cost(amount: int, effect: int, assortment: Dictionary) -> int:
	var costs: Array[int] = [0]
	for missing in range(1, amount + 1):
		var best := ItemPriceService.MAX_AMOUNT
		for id in assortment.item_weights:
			var item := ItemCatalog.get_item(id)
			if item.category != ItemDefinition.Category.CONSUMABLE or item.consumable_effect != effect:
				continue
			var value := item.healing_amount if effect == ItemDefinition.ConsumableEffect.HEAL else item.effective_consumable_value()
			if value > 0:
				best = mini(best, ItemPriceService.quote(item).buy_price + costs[maxi(0, missing - value)])
		costs.append(best)
	return costs[amount]


func _test_budget() -> void:
	var profile := AdventureProfile.default_profile()
	var first := profile.shop_profile.assortment_for_raid(profile.progression_profile, 1)
	var last := profile.shop_profile.assortment_for_raid(profile.progression_profile, profile.progression_profile.tiers.back().first_raid)
	var price := profile.shop_profile.rest_price
	for id in profile.available_hero_ids():
		var hero := HeroCatalog.get_hero(id)
		for assortment in [first, last]:
			var small := _potion_cost(1, ItemDefinition.ConsumableEffect.HEAL, assortment) + _potion_cost(1, ItemDefinition.ConsumableEffect.ENERGY, assortment)
			var severe := _potion_cost(hero.max_health - 1, ItemDefinition.ConsumableEffect.HEAL, assortment) + _potion_cost(hero.max_energy, ItemDefinition.ConsumableEffect.ENERGY, assortment)
			assert(small < price and severe > price, id)
	var affordable_equipment_baskets := 0
	var budget := profile.starting_gold - profile.hire_price("varg")
	for sample in range(64):
		var shop := AdventureShopGenerator.generate(first, 631377 + sample)
		var health := ItemPriceService.MAX_AMOUNT
		var energy := ItemPriceService.MAX_AMOUNT
		var equipment := ItemPriceService.MAX_AMOUNT
		for entry: Dictionary in shop.stock:
			var item := ItemCatalog.get_item(entry.item_id)
			if item.consumable_effect == ItemDefinition.ConsumableEffect.HEAL:
				health = mini(health, entry.price)
			elif item.consumable_effect == ItemDefinition.ConsumableEffect.ENERGY:
				energy = mini(energy, entry.price)
			elif item.category == ItemDefinition.Category.EQUIPMENT:
				equipment = mini(equipment, entry.price)
		if equipment + health + energy <= budget:
			affordable_equipment_baskets += 1
		for id in profile.available_hero_ids():
			assert(health + energy + price <= profile.starting_gold - profile.hire_price(id))
	print("Starting budget: 64 shops; affordable equipment plus both potions: ", affordable_equipment_baskets)
	print("Rest cheaper for severe combined deficits, potions cheaper for small deficits")


func _test_transactions() -> void:
	var settings := AdventureProfile.default_profile().difficulty_settings
	var baselines := {}
	for difficulty in settings.profiles:
		for context in _contexts():
			var session := _session(difficulty.difficulty_id, 737737, context)
			var key := _canonical(context.to_snapshot())
			if baselines.has(key):
				assert(session.expedition.shop_snapshot() == baselines[key])
			else:
				baselines[key] = session.expedition.shop_snapshot()
			var offer: Dictionary = session.expedition.shop_snapshot().stock[0]
			var quote := ShopTradeService.buy_quote(session, "stock", offer.id)
			assert(quote.available)
			var gold := session.gold
			var foreign := _session(difficulty.difficulty_id, 737737, context)
			assert(foreign.expedition.expedition_id != session.expedition.expedition_id)
			assert(foreign.expedition.shop_snapshot() == session.expedition.shop_snapshot())
			var before := foreign.progress_snapshot()
			assert(not ShopTradeService.buy(foreign, quote) and foreign.progress_snapshot() == before)
			assert(ShopTradeService.buy(session, quote))
			assert(ShopTradeService.buy(foreign, ShopTradeService.buy_quote(foreign, "stock", offer.id)))
			var slot := session.inventory_slot_ids().find(offer.item_id)
			var sale := ShopTradeService.sell_quote(session, "bag", slot)
			assert(sale.available)
			before = foreign.progress_snapshot()
			assert(not ShopTradeService.sell(foreign, sale) and foreign.progress_snapshot() == before)
			assert(ShopTradeService.sell(session, sale))
			assert(session.gold < gold)
			var entry: Dictionary = session.expedition.shop_snapshot().buyback[0]
			var restored := GameSession.from_progress_snapshot(session.progress_snapshot(), {})
			assert(restored != null)
			assert(ShopTradeService.buy(restored, ShopTradeService.buy_quote(restored, "buyback", entry.id)))
			assert(restored.gold <= session.gold)
			assert(ShopTradeService.sell(restored, ShopTradeService.sell_quote(restored, "bag", slot)))
			assert(restored.gold <= session.gold and restored.gold < gold)
	print("Trade lifecycle: all difficulties and price contexts")


func _test_tooltip() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var session := _session("quiet_descent", 43145)
	var view := preload("res://scenes/ui/inventory/inventory_view.tscn").instantiate() as InventoryView
	root.add_child(view)
	await process_frame
	view.open_shop(session)
	var offer: Dictionary = session.expedition.shop_snapshot().stock[0]
	for frame in range(5):
		await process_frame
	view._inspect_offer("stock", offer.id)
	assert(view._item_tooltip.visible and view._price_footer.visible)
	assert(view._trade_price.text == str(offer.price) and not view._item_properties.text.contains("Цена:"))
	session.gold = 0
	for frame in range(5):
		await process_frame
	assert(view._item_tooltip.visible and view._item_properties.text.contains("Недостаточно золота"))
	assert(not view._shop_shelf._tiles[offer.id].quote.available)
	session.gold = offer.price
	for frame in range(5):
		await process_frame
	assert(view._item_tooltip.visible and not view._item_properties.text.contains("Недостаточно золота"))
	assert(view._shop_shelf._tiles[offer.id].quote.available)
	view._buy_offer("stock", offer.id)
	var slot := session.inventory_slot_ids().find(offer.item_id)
	assert(slot >= 0)
	view._on_bag_slot_activated(slot)
	assert(view._item_tooltip.visible)
	session.gold += 1
	for frame in range(5):
		await process_frame
	assert(view._item_tooltip.visible and view._price_footer.visible)
	assert(view._trade_price.text == str(ShopTradeService.sell_quote(session, "bag", slot).price))
	assert(not view._item_properties.text.contains("Продажа:"))
	var rest_price := session.adventure_profile.shop_profile.rest_price
	session.hero.health -= 1
	session.gold = rest_price
	view._inspect_shop_hero(0)
	for frame in range(5):
		await process_frame
	assert(view._rest_button.visible and not view._rest_button.disabled)
	session.adventure_profile.shop_profile.rest_price += 1
	for frame in range(5):
		await process_frame
	assert(view._item_tooltip.visible and view._rest_button.disabled and view._rest_button.tooltip_text.contains("Не хватает 1"))
	session.adventure_profile.shop_profile.rest_price = rest_price
	for frame in range(5):
		await process_frame
	assert(view._item_tooltip.visible and not view._rest_button.disabled)
	view.dismiss()
	view.queue_free()
	await process_frame


func _run() -> void:
	_test_matrix()
	_test_budget()
	_test_transactions()
	await _test_tooltip()
	print("Adventure shop balance: OK")
	quit()
