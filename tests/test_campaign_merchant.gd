extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _map(id: String) -> DungeonMap:
	var result := DungeonMap.create_blank(8, 8)
	result.map_id = id
	assert(result.place_entity("player_spawn", 2, 2))
	assert(result.place_entity("merchant", 3, 2))
	assert(result.place_entity("stairs_down", 5, 2))
	return result


func _canonical(value: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(value), "", true, true)


func _test_placement() -> void:
	var data := _map("merchant_placement")
	var merchant: Dictionary = data.entities_at(3, 2)[0]
	assert(merchant.properties.is_empty())
	assert(not data.place_entity("merchant", 4, 4))
	assert(not data.place_entity("chest", 3, 2))
	assert(not data.place_entity("trap", 3, 2))
	assert(not data.move_existing("merchant", merchant.id, Vector2i(3, 2), Vector2i(2, 2)))
	assert(data.move_existing("merchant", merchant.id, Vector2i(3, 2), Vector2i(4, 3)))
	assert(not data.move_existing("merchant", merchant.id, Vector2i(4, 3), Vector2i(0, 0)))
	var raw := data.to_dict()
	assert(DungeonMap.from_dict(JSON.parse_string(JSON.stringify(raw))) != null)
	var invalid := raw.duplicate(true)
	invalid.entities.append({"id": "second_merchant", "type": "merchant", "x": 4, "y": 4, "properties": {}})
	assert(DungeonMap.from_dict(invalid) == null)
	assert(data.erase_at(4, 3))
	assert(data.place_entity("merchant", 4, 4))


func _choose(session: GameSession, choice: String) -> void:
	assert(session.pending_interaction != null and session.pending_interaction.kind == PendingInteraction.Kind.MERCHANT)
	assert(session.execute(GameAction.choose(session.pending_interaction.id, choice)).accepted)


func _restore(session: GameSession, maps: Dictionary) -> GameSession:
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	var result := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(snapshot)), maps)
	assert(result != null)
	return result


func _test_trade() -> void:
	var first := _map("merchant_first")
	var second := _map("merchant_second")
	assert(first.set_exit_target(first.entities_at(5, 2)[0].id, second.map_id))
	var maps := {first.map_id: first, second.map_id: second}
	var original := _canonical(first.to_dict())
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234567
	var session := GameSession.start_for(first, "varg", false, rng)
	session.gold = 5000
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	assert(session.pending_interaction.presentation.text == "Хотите посетить магазин?")
	assert(not session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	session = _restore(session, maps)
	_choose(session, "cancel")
	assert(session._merchant_shop.is_empty() and not session.merchant_shop_open)
	assert(session.move_by(-1, 0) and session.move_by(1, 0))
	_choose(session, "visit_shop")
	assert(session.merchant_shop_open and not session.advance_monsters(100.0))
	assert(not session.move_by(1, 0))
	var stock := ShopTradeService._shop(session)
	assert(not stock.is_empty() and not stock.stock.is_empty())
	var equipment: Dictionary = {}
	for offer: Dictionary in stock.stock:
		if not offer.instances.is_empty():
			equipment = offer
			break
	assert(not equipment.is_empty())
	var quote := ShopTradeService.buy_quote(session, "stock", equipment.id)
	var before := session.gold
	assert(quote.available and ShopTradeService.buy(session, quote))
	assert(session.gold == before - quote.price and not ShopTradeService.buy(session, quote))
	var instance_id: String = quote.instance.instance_id
	assert(session.item_instance(instance_id) != null)
	session = _restore(session, maps)
	assert(session.merchant_shop_open and session.item_instance(instance_id) != null)
	var index := session._bag_instance_ids.find(instance_id)
	var sale := ShopTradeService.sell_quote(session, "bag", index)
	assert(sale.available and ShopTradeService.sell(session, sale))
	assert(session.item_instance(instance_id) == null and not ShopTradeService.sell(session, sale))
	var back: Dictionary = ShopTradeService._shop(session).buyback[0]
	assert(back.instances[0].instance_id == instance_id)
	assert(ShopTradeService.buy(session, ShopTradeService.buy_quote(session, "buyback", back.id)))
	assert(session.item_instance(instance_id) != null)
	assert(session._receive_item("armor_canvas_jacket", 1) == 1)
	var armor_id := session.inventory_instance_id(session.inventory_slot_ids().find("armor_canvas_jacket"))
	if armor_id.is_empty():
		armor_id = session.equipment_instance_id("body", session.hero)
	assert(not armor_id.is_empty() and session.item_instance(armor_id).item_id == "armor_canvas_jacket")
	assert(session.damage_item_durability(armor_id, session.item_instance(armor_id).durability) > 0)
	var repair := ShopTradeService.repair_quote(session, armor_id)
	assert(repair.available and ShopTradeService.repair(session, repair))
	session.hero.health = 1
	var rest := ShopTradeService.rest_quote(session, session.hero.instance_id)
	assert(rest.available and ShopTradeService.rest(session, rest))
	assert(session.hero.health == session.hero.effective_max_health())
	var state := _canonical(ShopTradeService._shop(session))
	var old_quote := ShopTradeService.buy_quote(session, "stock", equipment.id)
	session.close_merchant_shop()
	assert(session.player_pos == Vector2i(3, 2) and session.pending_interaction == null)
	assert(ShopTradeService._shop(session).is_empty() and not ShopTradeService.buy(session, old_quote))
	assert(session.move_by(1, 0) and session.move_by(1, 0))
	assert(session.enter_map(second))
	assert(session.move_by(1, 0))
	_choose(session, "visit_shop")
	assert(ShopTradeService._shop(session).seed != stock.seed)
	assert(not ShopTradeService.buy(session, old_quote))
	var second_state := _canonical(ShopTradeService._shop(session))
	session = _restore(session, maps)
	assert(session.merchant_shop_open and _canonical(ShopTradeService._shop(session)) == second_state)
	session.close_merchant_shop()
	assert(session.move_by(-1, 0) and session.enter_map(first))
	assert(session.move_by(-1, 0) and session.move_by(-1, 0))
	_choose(session, "visit_shop")
	assert(_canonical(ShopTradeService._shop(session)) == state)
	assert(_canonical(first.to_dict()) == original)
	var broken := session.progress_snapshot()
	broken.floors[first.map_id].merchant_shop.seed = "1"
	assert(GameSession.from_progress_snapshot(broken, maps) == null)


func _test_autosave() -> void:
	var data := _map("merchant_autosave")
	var maps := {data.map_id: data}
	var session := GameSession.start_for(data)
	session.gold = 5000
	var directory := "user://merchant_autosave_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(directory.path_join("saves"), directory.path_join("campaigns"))
	assert(store.save_game(session, maps, 1), store.last_error)
	session.enable_autosave(store, maps)
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	var loaded := store.load_game(maps, PlaythroughCategory.CAMPAIGN, 1)
	assert(loaded != null and loaded.pending_interaction != null, store.last_error)
	loaded.enable_autosave(store, maps)
	_choose(loaded, "visit_shop")
	var offer: Dictionary = loaded._merchant_shop.stock[0]
	var quote := ShopTradeService.buy_quote(loaded, "stock", offer.id)
	assert(quote.available and ShopTradeService.buy(loaded, quote))
	var after := _canonical(loaded._merchant_shop)
	var gold := loaded.gold
	loaded = store.load_game(maps, PlaythroughCategory.CAMPAIGN, 1)
	assert(loaded != null and loaded.merchant_shop_open and loaded.gold == gold and _canonical(loaded._merchant_shop) == after, store.last_error)
	loaded.enable_autosave(store, maps)
	loaded.close_merchant_shop()
	loaded = store.load_game(maps, PlaythroughCategory.CAMPAIGN, 1)
	assert(loaded != null and not loaded.merchant_shop_open and loaded.pending_interaction == null and loaded.player_pos == Vector2i(3, 2))


func _test_assortment_and_adventure_exclusion() -> void:
	var profile := AdventureProfile.default_profile()
	var data := _map("merchant_threats")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234567
	var session := GameSession.start_for(data, "varg", false, rng)
	var initial := CampaignMerchant.assortment_raid(session, profile.progression_profile)
	assert(ExpeditionState._decode_map(data.to_dict()) == null)
	assert(data.place_entity("monster", 4, 4, {"monster_id": "lobar"}))
	rng.seed = 1234567
	var second := GameSession.start_for(data, "varg", false, rng)
	assert(CampaignMerchant.assortment_raid(second, profile.progression_profile) > initial)
	assert(CampaignMerchant.seed_for(session, data.map_id) == CampaignMerchant.seed_for(second, data.map_id))


func _run() -> void:
	_test_placement()
	_test_trade()
	_test_autosave()
	_test_assortment_and_adventure_exclusion()
	print("Campaign merchant: placement, trade, persistence and independent floors OK")
	quit()
