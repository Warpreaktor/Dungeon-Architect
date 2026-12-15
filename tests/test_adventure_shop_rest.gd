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
		map_ref.map_id = "rest_%d" % index
		assert(map_ref.place_entity("player_spawn", 2, 2))
		assert(map_ref.place_entity("stairs_down", 3, 2))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	return session


func _snapshot(session: GameSession) -> Dictionary:
	return {"party": session.party_state_snapshot(), "expedition": session.expedition.to_snapshot()}


func _reject(session: GameSession, quote: Dictionary) -> void:
	var before := _snapshot(session)
	assert(not ShopTradeService.rest(session, quote))
	assert(_snapshot(session) == before)


func _test_rest() -> void:
	var session := _session()
	var price := session.adventure_profile.shop_profile.rest_price
	var small_pair: int = ItemPriceService.quote(ItemCatalog.get_item("potion_health_small")).unit_buy_price + ItemPriceService.quote(ItemCatalog.get_item("potion_energy_small")).unit_buy_price
	var medium_pair: int = ItemPriceService.quote(ItemCatalog.get_item("potion_health_medium")).unit_buy_price + ItemPriceService.quote(ItemCatalog.get_item("potion_energy_medium")).unit_buy_price
	assert(small_pair < price and price < medium_pair)
	var member := session.party[0]
	var other := session.party[1]
	assert(session._receive_item("amulet_clay_bead", 1) == 1)
	assert(session.equipment_item_id("neck") == "amulet_clay_bead")
	assert(member.effective_max_health() > member.max_health)
	member.health = member.effective_max_health()
	assert(not ShopTradeService.rest_quote(session, member.instance_id).available)
	_reject(session, ShopTradeService.rest_quote(session, member.instance_id))
	assert(ShopTradeService.rest_quote(session, "foreign_hero").is_empty())
	_reject(session, {"member_id": "foreign_hero"})
	member.health = 0
	assert(not ShopTradeService.rest_quote(session, member.instance_id).available)
	_reject(session, ShopTradeService.rest_quote(session, member.instance_id))
	member.health = 2
	member.energy = 1
	other.health -= 1
	other.energy -= 1
	session.gold = price - 1
	var blocked := ShopTradeService.rest_quote(session, member.instance_id)
	assert(not blocked.available and blocked.reason.contains("Недостаточно золота"))
	_reject(session, blocked)
	session.gold = price
	var quote := ShopTradeService.rest_quote(session, member.instance_id)
	assert(quote.available and quote.price == price)
	var forged := quote.duplicate(true)
	forged.price = 1
	_reject(session, forged)
	member.energy += 1
	_reject(session, quote)
	member.energy -= 1
	var generation := session.expedition.generation_request()
	var shop := session.expedition.shop_snapshot()
	var other_before := other.to_snapshot()
	var expected := member.to_snapshot()
	var revision := session.expedition.revision
	assert(ShopTradeService.rest(session, quote))
	assert(session.gold == 0 and session.expedition.revision == revision)
	assert(member.health == member.effective_max_health() and member.energy == member.definition.max_energy)
	expected.health = member.health
	expected.energy = member.energy
	assert(member.to_snapshot() == expected and other.to_snapshot() == other_before)
	shop.trade_revision += 1
	assert(session.expedition.shop_snapshot() == shop and session.expedition.generation_request() == generation)
	session.gold = price
	member.health = 2
	member.energy = 1
	_reject(session, quote)
	var fresh := ShopTradeService.rest_quote(session, member.instance_id)
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.SELECTION))
	assert(not session.adventure_confirm_selection(session.expedition.revision, "rest_1"))
	assert(session.adventure_confirm_departure(session.expedition.revision))
	_reject(session, fresh)


func _test_price_and_save() -> void:
	var session := _session("inferno")
	var member := session.party[0]
	var profile := session.adventure_profile.duplicate() as AdventureProfile
	profile.shop_profile = profile.shop_profile.duplicate() as AdventureShopProfile
	session.adventure_profile = profile
	var price := profile.shop_profile.rest_price
	assert(price == _session().adventure_profile.shop_profile.rest_price)
	member.energy = 0
	var quote := ShopTradeService.rest_quote(session, member.instance_id)
	assert(quote.available)
	profile.shop_profile.rest_price = 0
	assert(not ShopTradeService.rest_quote(session, member.instance_id).available)
	assert(profile.validation_error() == "invalid_shop_profile")
	_reject(session, quote)
	profile.shop_profile.rest_price = price + 1
	_reject(session, quote)
	profile.shop_profile.rest_price = price
	var directory := "user://shop_rest_%d" % Time.get_ticks_usec()
	var store := ProgressSaveStore.new(directory.path_join("saves"), directory.path_join("campaigns"))
	assert(store.save_game(session, {}, 1), store.last_error)
	session.enable_autosave(store, {})
	var gold := session.gold
	assert(ShopTradeService.rest(session, quote))
	var restored := store.load_game({}, PlaythroughCategory.ADVENTURE, 1)
	assert(restored != null and restored.gold == gold - price)
	assert(restored.party[0].health == member.health and restored.party[0].energy == member.energy)
	assert(restored.expedition.shop_snapshot() == session.expedition.shop_snapshot())
	_reject(restored, quote)
	restored.party[0].health -= 1
	var health_only := ShopTradeService.rest_quote(restored, restored.party[0].instance_id)
	assert(health_only.available and ShopTradeService.rest(restored, health_only))
	assert(restored.party[0].health == restored.party[0].effective_max_health())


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
	var member := session.party[1]
	var price := session.adventure_profile.shop_profile.rest_price
	member.health = 2
	member.energy = 0
	session.gold = price - 1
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
	assert(view._item_tooltip.visible and view._rest_button.visible and view._rest_button.disabled)
	assert(view._rest_button.tooltip_text.contains("Недостаточно золота"))
	var before := _snapshot(session)
	await _click(view._rest_button.get_global_rect().get_center())
	view._rest_selected()
	assert(_snapshot(session) == before)
	Input.emulate_mouse_from_touch = true
	var touch := InputEventScreenTouch.new()
	touch.position = view._rest_button.get_global_rect().get_center()
	touch.pressed = true
	Input.parse_input_event(touch)
	await create_timer(0.6).timeout
	assert(view._use_feedback.text.contains("Недостаточно золота"))
	touch = InputEventScreenTouch.new()
	touch.position = view._rest_button.get_global_rect().get_center()
	Input.parse_input_event(touch)
	await process_frame
	assert(_snapshot(session) == before)
	session.gold = price
	await _settle()
	assert(view._item_tooltip.visible and not view._rest_button.disabled)
	await _click(view._rest_button.get_global_rect().get_center(), true)
	await _settle()
	assert(session.gold == 0 and member.health == member.effective_max_health() and member.energy == member.definition.max_energy)
	assert(view._rest_button.disabled and view._rest_button.tooltip_text.contains("полностью"))
	assert(view._gold_label.text == "0")
	for dimensions in [Vector2i(640, 360), Vector2i(360, 640), Vector2i(600, 900)]:
		root.size = dimensions
		await _settle()
		if not view._item_tooltip.visible:
			view._open_shop_services()
			await _settle()
		assert(view._item_tooltip.visible and view._rest_button.visible)
		assert(root.get_visible_rect().grow(1).encloses(view._rest_button.get_global_rect()), str([dimensions, view._rest_button.get_global_rect(), view._item_tooltip.get_global_rect(), view._detail_scroll.size]))
	view.dismiss()
	view.open_for(session)
	assert(not view._rest_button.visible)
	view.dismiss()
	view.queue_free()
	await process_frame


func _run() -> void:
	_test_rest()
	_test_price_and_save()
	await _test_ui()
	print("Adventure shop rest: OK")
	quit()
