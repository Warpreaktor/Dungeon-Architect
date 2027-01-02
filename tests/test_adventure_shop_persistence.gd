extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _canonical(data: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true)


func _offers(session: GameSession, prefix: String) -> void:
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(3):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map_ref := DungeonMap.create_blank(size.x, size.y)
		map_ref.map_id = prefix + str(index)
		assert(map_ref.place_entity("player_spawn", 2, 2))
		assert(map_ref.place_entity("stairs_down", 3, 2))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))


func _run() -> void:
	var session := GameSession.create_adventure(null, 73945612124398173, "quiet_descent")
	assert(session.add_party_member("varg"))
	var profile := session.adventure_profile.duplicate() as AdventureProfile
	profile.shop_profile = profile.shop_profile.duplicate() as AdventureShopProfile
	var context := TradePriceContext.new()
	context.category_buy_percent = {ItemDefinition.TradeCategory.ARMOR: 80}
	context.category_sell_percent = {ItemDefinition.TradeCategory.ARMOR: 110}
	profile.shop_profile.price_context = context
	session.adventure_profile = profile
	_offers(session, "first_")
	var rng_state := session.expedition.random.state
	assert(not session.adventure_ensure_shop(session.expedition.revision))
	var before := _canonical(session.progress_snapshot())
	context.buy_percent = 0
	assert(not session.adventure_confirm_selection(session.expedition.revision, "first_0"))
	assert(_canonical(session.progress_snapshot()) == before)
	context.buy_percent = 100
	assert(session.adventure_confirm_selection(session.expedition.revision, "first_0"))
	var shop := session.expedition.shop_snapshot()
	assert(shop.initialized and shop.stock.size() == session.adventure_shop_assortment().stock_slots)
	assert(shop.price_context == context.to_snapshot())
	assert(session.expedition.random.state == rng_state)
	assert(not session.adventure_ensure_shop(session.expedition.revision))
	var legacy := session.progress_snapshot()
	legacy.expedition.shop.erase("price_context")
	legacy.expedition.shop.erase("buyback")
	var old := GameSession.from_progress_snapshot(legacy, {})
	assert(old != null and old.expedition.shop_snapshot().stock == shop.stock)
	assert(old.expedition.shop_snapshot().price_context == TradePriceContext.new().to_snapshot())
	legacy.expedition.shop = ExpeditionShopState.empty(session.expedition.shop_seed())
	old = GameSession.from_progress_snapshot(legacy, {})
	assert(old != null and not old.expedition.shop_snapshot().initialized)
	assert(old.adventure_ensure_shop(old.expedition.revision))
	assert(not old.adventure_ensure_shop(old.expedition.revision))
	var original := _canonical(shop)
	context.buy_percent = 130
	context.category_buy_percent.clear()
	assert(_canonical(session.adventure_generate_shop_stock()) == original)
	var first: Dictionary = shop.stock[0]
	shop = ExpeditionShopState.after_purchase(shop, first.id, 1)
	assert(not shop.is_empty() and shop.stock[0].remaining == first.remaining - 1)
	var item := ItemCatalog.get_item("helmet_leather")
	var instance := ItemInstance.create("sold_helmet", item)
	var quote := ItemPriceService.quote(item, instance, 1, TradePriceContext.from_snapshot(shop.price_context))
	assert(quote.valid)
	var sold := {"id": "sold_offer", "item_id": item.item_id, "price": quote.unit_buy_price,
		"sold_unit_price": quote.unit_sell_price, "remaining": 1, "instances": [instance.to_dict()]}
	var buyback_shop := ExpeditionShopState.with_buyback_offer(shop, sold)
	assert(not buyback_shop.is_empty() and shop.buyback.is_empty())
	assert(buyback_shop.buyback[0].instances[0] == instance.to_dict())
	assert(ExpeditionShopState.with_buyback_offer(buyback_shop, sold).is_empty())
	var invalid := sold.duplicate(true)
	invalid.sold_unit_price = invalid.price + 1
	assert(ExpeditionShopState.with_buyback_offer(shop, invalid).is_empty())
	var duplicate_instance := sold.duplicate(true)
	duplicate_instance.id = "another_sale"
	assert(ExpeditionShopState.with_buyback_offer(buyback_shop, duplicate_instance).is_empty())
	var repurchased := ExpeditionShopState.after_purchase(buyback_shop, sold.id, 1, true)
	assert(repurchased.buyback.is_empty() and repurchased.stock == shop.stock)
	assert(ExpeditionShopState.after_purchase(repurchased, sold.id, 1, true).is_empty())
	session.expedition._shop = buyback_shop
	var expected := _canonical(buyback_shop)
	var directory := "user://shop_persistence_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(directory.path_join("saves"), directory.path_join("campaigns"))
	assert(store.save_game(session, {}, 1), store.last_error)
	var price_rules := ItemPriceService.RULES
	var previous_rate := price_rules.equipment_gold_per_value
	price_rules.equipment_gold_per_value *= 2.0
	session = store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	price_rules.equipment_gold_per_value = previous_rate
	assert(session != null and _canonical(session.expedition.shop_snapshot()) == expected)
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_confirm_selection(session.expedition.revision, "first_1"))
	assert(_canonical(session.expedition.shop_snapshot()) == expected)
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	assert(session.expedition.selected_map_id == "first_0")
	assert(_canonical(session.expedition.shop_snapshot()) == expected)
	var snapshot := session.progress_snapshot()
	snapshot.expedition.shop.price_context.category_buy_percent["invalid"] = 80
	assert(GameSession.from_progress_snapshot(snapshot, {}) == null)
	snapshot = session.progress_snapshot()
	snapshot.expedition.shop.buyback.append(snapshot.expedition.shop.buyback[0].duplicate(true))
	assert(GameSession.from_progress_snapshot(snapshot, {}) == null)
	var seed := session.expedition.shop_seed()
	assert(preload("res://tests/adventure_test_preparation.gd").prepare(session))
	assert(session.adventure_begin_exploration(session.expedition.revision))
	assert(session.move_by(1, 0) and session.is_completed)
	assert(session.adventure_credit_exit(session.expedition.revision))
	assert(not session.expedition.shop_snapshot().initialized and session.expedition.shop_snapshot().buyback.is_empty())
	assert(session.adventure_next_raid(session.expedition.revision))
	assert(not session.expedition.shop_snapshot().initialized and session.expedition.shop_snapshot().buyback.is_empty())
	assert(session.expedition.shop_seed() != seed)
	_offers(session, "second_")
	assert(session.adventure_confirm_selection(session.expedition.revision, "second_0"))
	assert(session.expedition.shop_snapshot().initialized and session.expedition.shop_snapshot().buyback.is_empty())
	assert(_canonical(session.expedition.shop_snapshot()) != expected)
	print("Adventure shop persistence OK")
	quit()
