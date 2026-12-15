extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session() -> GameSession:
	var session := GameSession.create_adventure(null, 73945612124398173, "quiet_descent")
	session.gold = 1000
	assert(session.add_party_member("varg"))
	assert(session.add_party_member("petushan"))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(3):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map_ref := DungeonMap.create_blank(size.x, size.y)
		map_ref.map_id = "trade_%d" % index
		assert(map_ref.place_entity("player_spawn", 2, 2))
		assert(map_ref.place_entity("stairs_down", 3, 2))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	session.gold = 1000
	return session


func _canonical(data: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true)


func _snapshot(session: GameSession) -> Dictionary:
	return {"party": session.party_state_snapshot(), "expedition": session.expedition.to_snapshot()}


func _stock(session: GameSession, equipment: bool = false) -> Dictionary:
	for entry: Dictionary in session.expedition.shop_snapshot().stock:
		if entry.remaining > 0 and equipment == not entry.instances.is_empty():
			return entry
	return {}


func _rejected_buy(session: GameSession, quote: Dictionary, target: int = -1) -> void:
	var before := _snapshot(session)
	assert(not ShopTradeService.buy(session, quote, target))
	assert(_snapshot(session) == before)


func _rejected_sale(session: GameSession, quote: Dictionary) -> void:
	var before := _snapshot(session)
	assert(not ShopTradeService.sell(session, quote))
	assert(_snapshot(session) == before)


func _test_purchase_and_replay() -> void:
	var session := _session()
	var offer := _stock(session)
	assert(not offer.is_empty())
	var quote := ShopTradeService.buy_quote(session, "stock", offer.id)
	assert(quote.available)
	var forged := quote.duplicate(true)
	forged.price = 1 if quote.price != 1 else 2
	_rejected_buy(session, forged)
	_rejected_buy(session, quote, -2)
	_rejected_buy(session, quote, GameSession.INVENTORY_SLOT_COUNT)
	var gold := session.gold
	session.gold = quote.price - 1
	var blocked := ShopTradeService.buy_quote(session, "stock", offer.id)
	assert(not blocked.available and blocked.reason.contains("Недостаточно золота"))
	_rejected_buy(session, blocked)
	_rejected_buy(session, quote)
	session.gold = gold
	var revision := session.expedition.revision
	var generation := session.expedition._generation.duplicate(true)
	assert(ShopTradeService.buy(session, quote))
	assert(session.gold == gold - quote.price and session.expedition.revision == revision)
	assert(session.expedition._generation.duplicate(true) == generation)
	assert(session.expedition.shop_snapshot().trade_revision == quote.trade_revision + 1)
	_rejected_buy(session, quote)
	var index := session.inventory_slot_ids().find(offer.item_id)
	var sale := ShopTradeService.sell_quote(session, "bag", index)
	assert(sale.available)
	assert(ShopTradeService.sell(session, sale))
	_rejected_sale(session, sale)
	var entry: Dictionary = session.expedition.shop_snapshot().buyback[0]
	var back := ShopTradeService.buy_quote(session, "buyback", entry.id)
	assert(ShopTradeService.buy(session, back, index))
	_rejected_buy(session, back)
	_rejected_sale(session, sale)
	var new_sale := ShopTradeService.sell_quote(session, "bag", index)
	assert(ShopTradeService.sell(session, new_sale))
	assert(session.expedition.shop_snapshot().buyback[0].id != entry.id)
	_rejected_buy(session, back)
	assert(session.gold < gold)
	var stale := ShopTradeService.buy_quote(session, "stock", offer.id)
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_confirm_selection(session.expedition.revision, "trade_1"))
	assert(session.adventure_confirm_departure(session.expedition.revision))
	_rejected_buy(session, stale)


func _test_capacity_and_protection() -> void:
	var session := _session()
	var equip := _stock(session, true)
	assert(not equip.is_empty())
	var quote := ShopTradeService.buy_quote(session, "stock", equip.id)
	assert(session._receive_item("key", 1) == 1)
	var key_index := session.inventory_slot_ids().find("key")
	var key_quote := ShopTradeService.sell_quote(session, "bag", key_index)
	assert(not key_quote.available)
	_rejected_sale(session, key_quote)
	_rejected_buy(session, quote, key_index)
	assert(session._receive_item("helmet_leather", GameSession.INVENTORY_SLOT_COUNT + 1) > 0)
	assert(session.inventory_slot_ids().find("") == -1)
	var blocked := ShopTradeService.buy_quote(session, "stock", equip.id)
	assert(not blocked.available and blocked.reason == "Нет места в сумке")
	_rejected_buy(session, blocked)
	_rejected_buy(session, quote)
	var index := session.inventory_slot_ids().find("helmet_leather")
	var sale := ShopTradeService.sell_quote(session, "bag", index)
	assert(sale.available and sale.price > 0)
	session.gold = ItemPriceService.MAX_AMOUNT
	assert(not ShopTradeService.sell_quote(session, "bag", index).available)
	_rejected_sale(session, sale)
	session.gold = 1000
	assert(ShopTradeService.sell(session, ShopTradeService.sell_quote(session, "bag", index)))
	assert(ShopTradeService.buy(session, ShopTradeService.buy_quote(session, "stock", equip.id), index))
	var purchased := session.item_instance(session.inventory_instance_id(index))
	assert(purchased != null and purchased.instance_id.begins_with("item_"))
	var expected: Dictionary = equip.instances[0].duplicate(true)
	expected.instance_id = purchased.instance_id
	assert(_canonical(purchased.to_dict()) == _canonical(expected))
	var restored := GameSession.from_progress_snapshot(JSON.parse_string(JSON.stringify(session.progress_snapshot())), {})
	assert(restored != null and _canonical(restored.item_instance(purchased.instance_id).to_dict()) == _canonical(expected))


func _test_equipped_and_autosave() -> void:
	var session := _session()
	var item := ItemCatalog.get_item("helmet_leather")
	var basic := ItemInstance.create("item_1000", item)
	var instance := basic.configured_copy({"quality_id": "masterwork", "rarity": ItemInstance.Rarity.MAGIC, "affix_ids": ["warding"], "modifiers": {"armor_bonus": ItemMagicCatalog.affix("warding").minimum_value}}, true)
	assert(instance != null)
	ItemDurabilityService.set_current(instance, item, 3)
	session._next_item_instance_number = 1000
	assert(session._receive_reward({"item_id": item.item_id, "quantity": 1, "instances": [instance.to_dict()]}, Vector2i(-1, -1)) == 1)
	var index := session.inventory_slot_ids().find(item.item_id)
	var member := session.party[1]
	session.inventory_member = member
	if index < 0:
		session.inventory_member = session.hero
		assert(session.transfer_inventory_item("equipment", "head", "bag", session.inventory_slot_ids().find("")))
		index = session.inventory_slot_ids().find(item.item_id)
		session.inventory_member = member
	assert(index >= 0 and session.transfer_inventory_item("bag", index, "equipment", "head"))
	var equipped_id := session.equipment_instance_id("head", member)
	assert(equipped_id == instance.instance_id)
	var data := session.item_instance(equipped_id).to_dict()
	var quote := ShopTradeService.sell_quote(session, "equipment", "head")
	assert(quote.available)
	session.inventory_member = session.hero
	_rejected_sale(session, quote)
	session.inventory_member = member
	var previous_base := item.base_price
	item.base_price += 100
	_rejected_sale(session, quote)
	item.base_price = previous_base
	var directory := "user://shop_transactions_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(directory.path_join("saves"), directory.path_join("campaigns"))
	assert(store.save_game(session, {}, 1), store.last_error)
	session.enable_autosave(store, {})
	var before_gold := session.gold
	assert(ShopTradeService.sell(session, quote))
	assert(session.equipment_instance_id("head", member).is_empty())
	assert(session.item_instance(equipped_id) == null and session.gold == before_gold + quote.price)
	var saved := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(saved != null and saved.gold == session.gold and _canonical(saved.expedition.shop_snapshot()) == _canonical(session.expedition.shop_snapshot()))
	assert(saved.item_instance(equipped_id) == null)
	assert(saved.adventure_statistics().gold_from_sales == quote.price)
	var back: Dictionary = saved.expedition.shop_snapshot().buyback[0]
	assert(_canonical(back.instances[0]) == _canonical(data) and back.price >= back.sold_unit_price)
	saved.enable_autosave(store, {})
	var buyback := ShopTradeService.buy_quote(saved, "buyback", back.id)
	assert(ShopTradeService.buy(saved, buyback))
	assert(_canonical(saved.item_instance(equipped_id).to_dict()) == _canonical(data))
	var again := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(again != null and _canonical(again.item_instance(equipped_id).to_dict()) == _canonical(data) and again.expedition.shop_snapshot().buyback.is_empty())
	_rejected_buy(again, buyback)
	assert(again.gold <= before_gold)
	assert(again.adventure_statistics().gold_from_sales == quote.price)
	var legacy := again.progress_snapshot()
	legacy.expedition.shop.erase("trade_revision")
	assert(GameSession.from_progress_snapshot(legacy, {}) != null)
	legacy.expedition.shop.trade_revision = -1
	assert(GameSession.from_progress_snapshot(legacy, {}) == null)


func _test_equipment_purchase() -> void:
	var session := _session()
	var item := ItemCatalog.get_item("helmet_leather")
	assert(session._receive_item(item.item_id, 3) == 3)
	var indices := session.inventory_slot_ids()
	var first := indices.find(item.item_id)
	var second := indices.find(item.item_id, first + 1)
	assert(first >= 0 and second >= 0)
	var first_id := session.inventory_instance_id(first)
	var second_id := session.inventory_instance_id(second)
	var second_data := session.item_instance(second_id).to_dict()
	var free := indices.find("")
	assert(session.transfer_inventory_item("bag", first, "bag", free))
	var shop := session.expedition.shop_snapshot()
	var instance := ItemInstance.create("trade_helmet", item)
	var price := ItemPriceService.quote(item, instance)
	shop.stock.append({"id": "helmet_offer", "item_id": item.item_id, "price": price.buy_price, "remaining": 1, "instances": [instance.to_dict()]})
	session.expedition._shop = ExpeditionShopState.restore(shop, session.expedition.shop_seed())
	assert(ShopTradeService.buy(session, ShopTradeService.buy_quote(session, "stock", "helmet_offer"), first))
	var purchased_id := session.inventory_instance_id(first)
	assert(purchased_id != first_id and purchased_id != second_id)
	assert(session.inventory_instance_id(second) == second_id and session.inventory_instance_id(free) == first_id)
	assert(ShopTradeService.sell(session, ShopTradeService.sell_quote(session, "bag", first)))
	assert(session.item_instance(purchased_id) == null and session.item_instance(second_id).to_dict() == second_data)
	assert(session.inventory_instance_id(free) == first_id)


func _run() -> void:
	_test_purchase_and_replay()
	_test_capacity_and_protection()
	_test_equipped_and_autosave()
	_test_equipment_purchase()
	print("Adventure shop transactions: OK")
	quit()
