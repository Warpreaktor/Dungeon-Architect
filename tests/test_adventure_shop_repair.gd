extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session(difficulty: String = "quiet_descent") -> GameSession:
	var session := GameSession.create_adventure(null, 73945612124398173, difficulty)
	session.gold = 1000
	assert(session.add_party_member("varg"))
	assert(session.add_party_member("petushan"))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(3):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map_ref := DungeonMap.create_blank(size.x, size.y)
		map_ref.map_id = "repair_%d" % index
		assert(map_ref.place_entity("player_spawn", 2, 2))
		assert(map_ref.place_entity("stairs_down", 3, 2))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	return session


func _canonical(data: Variant) -> String:
	return JSON.stringify(ProgressSnapshotCodec._normalize_signature_numbers(data), "", true, true)


func _snapshot(session: GameSession) -> Dictionary:
	return {"party": session.party_state_snapshot(), "expedition": session.expedition.to_snapshot()}


func _reject(session: GameSession, quote: Dictionary) -> void:
	var before := _snapshot(session)
	assert(not ShopTradeService.repair(session, quote))
	assert(_snapshot(session) == before)


func _equipment(session: GameSession) -> Dictionary:
	assert(session._receive_item("gloves_tanned_leather", 3) == 3)
	assert(session._receive_item("helmet_leather", 3) == 3)
	assert(session._receive_item("armor_iron_cuirass", 1) == 1)
	assert(session._receive_item("ring_wooden", 1) == 1)
	var primary := session.hero
	var secondary := session.party[1]
	session.inventory_member = secondary
	assert(session.transfer_inventory_item("bag", session.inventory_slot_ids().find("gloves_tanned_leather"), "equipment", "gloves"))
	assert(session.transfer_inventory_item("bag", session.inventory_slot_ids().find("helmet_leather"), "equipment", "head"))
	var spare := session.inventory_instance_id(session.inventory_slot_ids().find("helmet_leather"))
	var primary_helmet := session.equipment_instance_id("head", primary)
	var secondary_gloves := session.equipment_instance_id("gloves", secondary)
	var secondary_helmet := session.equipment_instance_id("head", secondary)
	assert(not spare.is_empty() and not primary_helmet.is_empty() and not secondary_gloves.is_empty() and not secondary_helmet.is_empty())
	return {"spare": spare, "primary_helmet": primary_helmet, "secondary_gloves": secondary_gloves, "secondary_helmet": secondary_helmet,
		"armor": session.equipment_instance_id("body", primary), "ring": session.equipment_instance_id("ring_left", primary)}


func _damage(session: GameSession, id: String) -> void:
	assert(session.damage_item_durability(id, session.item_instance(id).durability) > 0)


func _test_catalog_prices() -> void:
	var profile := AdventureProfile.default_profile().shop_profile
	var context := TradePriceContext.new()
	context.buy_percent = ItemPriceService.RULES.minimum_buy_percent
	context.sell_percent = ItemPriceService.RULES.maximum_sell_percent
	var count := 0
	for id in ItemCatalog.all_ids():
		var item := ItemCatalog.get_item(id)
		if not ItemDurabilityService.tracks(item):
			continue
		var instance := ItemInstance.create("catalog_repair", item)
		var nominal := ItemDurabilityService.maximum(item, instance)
		assert(not ItemPriceService.repair_quote(instance, profile.repair_value_percent, profile.repair_minimum_price).valid)
		for current in range(nominal):
			ItemDurabilityService.set_current(instance, item, current)
			var before := instance.to_dict()
			var plan := ItemDurabilityService.repair_info(instance, item)
			var quote := ItemPriceService.repair_quote(instance, profile.repair_value_percent, profile.repair_minimum_price)
			assert(instance.to_dict() == before)
			if plan.status != ItemDurabilityService.RepairStatus.AVAILABLE:
				assert(not quote.valid)
				continue
			assert(quote.valid and quote.price > 0 and quote.plan == plan, id)
			var restored := ItemInstance.from_dict(quote.after)
			assert(restored != null and restored.durability_limit < nominal)
			var before_value := ItemPriceService.quote(item, instance, 1, context)
			var after_value := ItemPriceService.quote(item, restored, 1, context)
			assert(after_value.sell_price - before_value.sell_price <= quote.price, id)
			assert(after_value.sell_price <= before_value.buy_price + quote.price, id)
			count += 1
	print("Repairable catalog conditions: ", count)


func _test_repair() -> void:
	var session := _session()
	var ids := _equipment(session)
	var member := session.party[1]
	assert(ShopTradeService.repair_quote(session, "foreign").is_empty())
	assert(ShopTradeService.repair_all_quote(session, "foreign").is_empty())
	var full := ShopTradeService.repair_all_quote(session, member.instance_id)
	assert(not full.available and full.entries.is_empty() and full.price == 0)
	_reject(session, full)
	var not_tracked := ShopTradeService.repair_quote(session, ids.ring)
	assert(not not_tracked.available and not not_tracked.reason.is_empty())
	_reject(session, not_tracked)
	for id in [ids.primary_helmet, ids.secondary_gloves, ids.secondary_helmet, ids.spare, ids.armor]:
		_damage(session, id)
	var single := ShopTradeService.repair_quote(session, ids.secondary_gloves)
	var helmet := ShopTradeService.repair_quote(session, ids.secondary_helmet)
	var all := ShopTradeService.repair_all_quote(session, member.instance_id)
	assert(all.available and all.entries.size() == 2 and all.price == single.price + helmet.price)
	assert(all.price > 0)
	var forged := all.duplicate(true)
	forged.price = 1
	_reject(session, forged)
	forged = all.duplicate(true)
	forged.entries.pop_back()
	_reject(session, forged)
	session.gold = all.price - 1
	var blocked := ShopTradeService.repair_all_quote(session, member.instance_id)
	assert(not blocked.available and blocked.reason.contains("Недостаточно золота"))
	_reject(session, all)
	_reject(session, blocked)
	session.gold = all.price
	var before_spare := session.item_instance(ids.spare).to_dict()
	var before_primary := session.hero.to_snapshot()
	var before_armor := session.item_instance(ids.armor).to_dict()
	var before_helmet := session.item_instance(ids.primary_helmet).to_dict()
	var before_member := member.to_snapshot()
	var shop := session.expedition.shop_snapshot()
	var request := session.expedition.generation_request()
	var emitted: Array[String] = []
	session.item_durability_changed.connect(func(id: String): emitted.append(id))
	assert(ShopTradeService.repair(session, all))
	assert(session.gold == 0 and emitted.size() == 2)
	assert(session.adventure_statistics().repair_spent == all.price)
	for entry: Dictionary in all.entries:
		var instance := session.item_instance(entry.before.instance_id)
		assert(instance.to_dict() == entry.after and instance.durability_limit < entry.plan.maximum)
		assert(not ShopTradeService.repair_quote(session, instance.instance_id).available)
	assert(session.hero.to_snapshot() == before_primary and session.item_instance(ids.primary_helmet).to_dict() == before_helmet)
	assert(session.item_instance(ids.spare).to_dict() == before_spare and session.item_instance(ids.armor).to_dict() == before_armor)
	assert(member.equipped_instance_ids == before_member.equipped_instance_ids)
	assert(session.equipment_instance_id("head", member) == ids.secondary_helmet)
	shop.trade_revision += 1
	assert(session.expedition.shop_snapshot() == shop and session.expedition.generation_request() == request)
	_reject(session, all)
	_reject(session, single)
	assert(session.adventure_statistics().repair_spent == all.price)
	session.gold = 1000
	var bag_quote := ShopTradeService.repair_quote(session, ids.spare)
	assert(bag_quote.available and ShopTradeService.repair(session, bag_quote))
	assert(session.adventure_statistics().repair_spent == all.price + bag_quote.price)
	assert(session._bag_instance_ids.has(ids.spare) and session.item_instance(ids.spare).to_dict() == bag_quote.entries[0].after)
	assert(session.item_instance(ids.primary_helmet).to_dict() == before_helmet)
	assert(ShopTradeService.repair_quote(session, ids.armor).available)
	assert(ShopTradeService.repair(session, ShopTradeService.repair_quote(session, ids.armor)))
	var stale := ShopTradeService.repair_quote(session, ids.primary_helmet)
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_confirm_selection(session.expedition.revision, "repair_1"))
	assert(session.adventure_confirm_departure(session.expedition.revision))
	_reject(session, stale)


func _test_price_save_and_lifetime() -> void:
	var session := _session("inferno")
	var ids := _equipment(session)
	var id: String = ids.secondary_gloves
	var original := session.item_instance(id)
	var magic := original.configured_copy({"quality_id": "masterwork", "rarity": ItemInstance.Rarity.MAGIC, "affix_ids": ["vigor"], "modifiers": {"health_bonus": ItemMagicCatalog.affix("vigor").minimum_value}}, true)
	assert(magic != null)
	session._item_instances[id] = magic
	_damage(session, id)
	var profile := session.adventure_profile.duplicate() as AdventureProfile
	profile.shop_profile = profile.shop_profile.duplicate() as AdventureShopProfile
	session.adventure_profile = profile
	var quote := ShopTradeService.repair_quote(session, id)
	assert(quote.available)
	var rate := profile.shop_profile.repair_value_percent
	profile.shop_profile.repair_value_percent = rate * 2
	assert(ShopTradeService.repair_quote(session, id).price > quote.price)
	_reject(session, quote)
	profile.shop_profile.repair_value_percent = 0
	assert(not ShopTradeService.repair_quote(session, id).available)
	_reject(session, quote)
	profile.shop_profile.repair_value_percent = rate
	var directory := "user://shop_repair_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(directory.path_join("saves"), directory.path_join("campaigns"))
	assert(store.save_game(session, {}, 1), store.last_error)
	session.enable_autosave(store, {})
	var gold := session.gold
	assert(ShopTradeService.repair(session, quote))
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and restored.gold == gold - quote.price)
	assert(_canonical(restored.item_instance(id).to_dict()) == _canonical(quote.entries[0].after))
	assert(_canonical(restored.expedition.shop_snapshot()) == _canonical(session.expedition.shop_snapshot()))
	_reject(restored, quote)
	var helmet_id: String = ids.spare
	var item := ItemCatalog.get_item("helmet_leather")
	var helmet_instance := restored.item_instance(helmet_id)
	var limit := ItemDurabilityService.maximum(item, helmet_instance)
	var loss := item.durability_profile.repair_maximum_loss
	restored.gold = 1000
	while limit > loss:
		_damage(restored, helmet_id)
		var current := ShopTradeService.repair_quote(restored, helmet_id)
		assert(current.available and ShopTradeService.repair(restored, current))
		limit -= loss
		assert(helmet_instance.durability_limit == limit)
	_damage(restored, helmet_id)
	var exhausted := ShopTradeService.repair_quote(restored, helmet_id)
	assert(not exhausted.available and exhausted.reason.contains("исчерпан"))
	_reject(restored, exhausted)


func _settle() -> void:
	for frame in range(5):
		await process_frame


func _click(point: Vector2, touch: bool = false) -> void:
	for down in [true, false]:
		if touch:
			var event := InputEventScreenTouch.new()
			event.position = point
			event.pressed = down
			Input.parse_input_event(event)
		else:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = point
			event.global_position = point
			event.pressed = down
			Input.parse_input_event(event)
		await process_frame


func _test_ui() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var session := _session()
	var ids := _equipment(session)
	var member := session.party[1]
	_damage(session, ids.secondary_gloves)
	_damage(session, ids.secondary_helmet)
	_damage(session, ids.spare)
	var all := ShopTradeService.repair_all_quote(session, member.instance_id)
	session.gold = all.price - 1
	var view := preload("res://scenes/inventory_view.tscn").instantiate() as InventoryView
	root.add_child(view)
	await process_frame
	view.open_shop(session)
	await _settle()
	Input.emulate_mouse_from_touch = true
	for index in range(view._shop_owned_filter.item_count):
		if str(view._shop_owned_filter.get_item_metadata(index)) == member.instance_id:
			view._shop_owned_filter.select(index)
			view._select_shop_filter(index)
			break
	await _click(view._shop_services.get_global_rect().get_center(), true)
	await _settle()
	assert(view._item_tooltip.visible and view._repair_button.visible and view._repair_button.disabled)
	assert(view._repair_button.tooltip_text.contains("Недостаточно золота"))
	var before := _snapshot(session)
	await _click(view._repair_button.get_global_rect().get_center())
	view._repair_selected()
	assert(_snapshot(session) == before)
	var touch := InputEventScreenTouch.new()
	touch.position = view._repair_button.get_global_rect().get_center()
	touch.pressed = true
	Input.parse_input_event(touch)
	await create_timer(0.6).timeout
	assert(view._use_feedback.text.contains("Недостаточно золота"))
	touch = InputEventScreenTouch.new()
	touch.position = view._repair_button.get_global_rect().get_center()
	Input.parse_input_event(touch)
	await process_frame
	assert(_snapshot(session) == before)
	session.gold = all.price
	await _settle()
	assert(view._item_tooltip.visible and not view._repair_button.disabled)
	for dimensions in [Vector2i(640, 360), Vector2i(360, 640), Vector2i(600, 900)]:
		root.size = dimensions
		await _settle()
		if not view._item_tooltip.visible:
			view._open_shop_services()
			await _settle()
		assert(view._item_tooltip.visible and view._repair_button.visible)
		assert(root.get_visible_rect().grow(1).encloses(view._repair_button.get_global_rect()))
	root.size = Vector2i(1280, 800)
	await _settle()
	if not view._item_tooltip.visible:
		view._open_shop_services()
		await _settle()
	await _click(view._repair_button.get_global_rect().get_center(), true)
	await _settle()
	assert(session.gold == 0 and view._repair_button.disabled and view._gold_label.text == "0")
	assert(view._rest_button.visible and view._shop_hero_context == member)
	var index := session._bag_instance_ids.find(ids.spare)
	await _click(view._bag_slots[index].get_global_rect().get_center())
	await _settle()
	assert(view._item_tooltip.visible and view._repair_button.visible and view._repair_button.disabled)
	var single := ShopTradeService.repair_quote(session, ids.spare)
	session.gold = single.price
	await _settle()
	assert(view._item_tooltip.visible and not view._repair_button.disabled)
	await _click(view._repair_button.get_global_rect().get_center())
	await _settle()
	assert(session.gold == 0 and view._repair_button.disabled and session.item_instance(ids.spare).to_dict() == single.entries[0].after)
	view.dismiss()
	view.open_for(session)
	assert(not view._repair_button.visible)
	view.dismiss()
	view.queue_free()
	await process_frame


func _run() -> void:
	_test_catalog_prices()
	_test_repair()
	_test_price_save_and_lifetime()
	await _test_ui()
	print("Adventure shop repair: OK")
	quit()
