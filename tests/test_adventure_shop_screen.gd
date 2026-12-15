extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _settle() -> void:
	for frame in range(5):
		await process_frame


func _mouse_click(point: Vector2, double: bool = false) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		event.double_click = double and down
		Input.parse_input_event(event)
		await process_frame


func _touch_tap(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = point
		event.pressed = down
		event.index = 0
		Input.parse_input_event(event)
		await process_frame


func _press_key(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame


func _mouse_drag(source: Vector2, target: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.position = source
	press.global_position = source
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	var previous := source
	for point in [source.lerp(target, 0.2), source.lerp(target, 0.5), target]:
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		motion.relative = point - previous
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(motion)
		previous = point
		await process_frame
	assert(root.gui_is_dragging(), "Mouse drag did not start")
	var release := InputEventMouseButton.new()
	release.position = target
	release.global_position = target
	release.button_index = MOUSE_BUTTON_LEFT
	Input.parse_input_event(release)
	await _settle()


func _touch_drag(source: Vector2, target: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = source
	touch.pressed = true
	Input.parse_input_event(touch)
	await process_frame
	await create_timer(0.20).timeout
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = target
	drag.relative = target - source
	Input.parse_input_event(drag)
	await process_frame
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.position = target
	Input.parse_input_event(release)
	await _settle()


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var session := GameSession.create_adventure(null, 73945612124398173, "quiet_descent")
	assert(session.adventure_hire(session.expedition.revision, "varg"))
	session.gold = 1000
	assert(session.adventure_hire(session.expedition.revision, "petushan"))
	assert(session.adventure_finish_hiring(session.expedition.revision))
	var maps: Array[DungeonMap] = []
	for index in range(3):
		var size := AdventureProfile.default_profile().size_profile.minimum_size
		var map_ref := DungeonMap.create_blank(size.x, size.y)
		map_ref.map_id = "shop_screen_%d" % index
		assert(map_ref.place_entity("player_spawn", 2, 2))
		assert(map_ref.place_entity("stairs_down", 3, 2))
		maps.append(map_ref)
	assert(session.adventure_publish_offers(session.expedition.revision, maps))
	assert(session.adventure_confirm_selection(session.expedition.revision, maps[0].map_id))
	var view := preload("res://scenes/inventory_view.tscn").instantiate() as InventoryView
	root.add_child(view)
	await process_frame
	view.open_shop(session)
	await _settle()
	assert(view.visible and view._shop_mode and view._shop_shelf.visible)
	assert(not view._gold_bar.is_visible_in_tree() and view._shop_owned_gold.is_visible_in_tree())
	assert(view._shop_owned_gold_label.text == str(session.gold))
	assert(view._shop_footer.get_child_count() == 2)
	assert(not view._columns.visible and not view._hero_selector.visible)
	assert(view._shop_filter_member == null and view._shop_owned_filter.selected == 0)
	assert(view._bag_grid.get_parent() == view._shop_scroll)
	assert(view._shop_owned_panel.get_global_rect().end.x <= view._shop_vendor_panel.get_global_rect().position.x)
	assert(view._shop_scroll.get_global_rect().size.x > 0 and view._shop_shelf._scroll.get_global_rect().size.x > 0)
	assert(not session.adventure_back(session.expedition.revision, ExpeditionState.HIRE))
	var shop := session.expedition.shop_snapshot()
	assert(view._shop_shelf._tiles.size() == shop.stock.size())
	var potion: Dictionary
	for entry: Dictionary in shop.stock:
		if ItemCatalog.get_item(entry.item_id).category == ItemDefinition.Category.CONSUMABLE:
			potion = entry
			break
	assert(not potion.is_empty())
	var offer_id: String = potion.id
	session.gold = 0
	await process_frame
	await process_frame
	var tile: ShopOfferTile = view._shop_shelf._tiles[offer_id]
	assert(not tile.quote.available and tile.tooltip_text.contains("Недостаточно золота"))
	view._inspect_offer("stock", offer_id)
	assert(view._item_tooltip.visible and view._trade_action.visible and view._trade_action.disabled)
	view._buy_offer("stock", offer_id)
	assert(session.expedition.shop_snapshot() == shop and session.gold == 0)
	var blocked_snapshot := session.progress_snapshot()
	var blocked_point := tile.get_global_rect().get_center()
	await _mouse_click(blocked_point, true)
	Input.emulate_mouse_from_touch = true
	await _touch_tap(blocked_point)
	await _touch_tap(blocked_point)
	assert(tile._get_drag_data(Vector2.ZERO) == null)
	assert(not view._can_transfer("stock", offer_id, "bag", session.inventory_slot_ids().find("")))
	assert(session.progress_snapshot() == blocked_snapshot)
	session.gold = 1000
	await process_frame
	await process_frame
	assert(view._shop_shelf._tiles[offer_id].quote.available)
	var keyboard_tile := view._shop_shelf._tiles[offer_id] as ShopOfferTile
	keyboard_tile.grab_focus()
	await _press_key(KEY_ENTER)
	await _settle()
	assert(view._item_tooltip.visible and view._trade_action.visible)
	await _press_key(KEY_ESCAPE)
	assert(not view._item_tooltip.visible and keyboard_tile.has_focus())
	var before: int = session.gold
	var old_quantity: int = int(session.carried_items.get(potion.item_id, 0))
	var point: Vector2 = view._shop_shelf._tiles[offer_id].get_global_rect().get_center()
	await _mouse_click(point)
	assert(view._item_tooltip.visible)
	assert(view._shop_shelf._selected_offer_id == offer_id)
	var displayed := view._trade_action_quote.duplicate(true)
	assert(displayed == ShopTradeService.buy_quote(session, "stock", offer_id))
	session.gold = 0
	var stale_snapshot := session.progress_snapshot()
	view._execute_trade_action()
	assert(session.progress_snapshot() == stale_snapshot)
	session.gold = before
	await _settle()
	view._inspect_offer("stock", offer_id)
	for filter_index in range(view._shop_shelf._filter.item_count):
		if view._shop_shelf._filter.get_item_metadata(filter_index) == ItemDefinition.TradeCategory.POTION:
			view._shop_shelf._filter.select(filter_index)
			view._shop_shelf._select_category(filter_index)
			break
	assert(view._shop_shelf._selected_offer_id == offer_id)
	for filtered_tile: ShopOfferTile in view._shop_shelf._tiles.values():
		assert(ItemCatalog.get_item(filtered_tile.quote.item_id).trade_category == ItemDefinition.TradeCategory.POTION)
	view._shop_shelf._filter.select(0)
	view._shop_shelf._select_category(0)
	await _settle()
	point = view._shop_shelf._tiles[offer_id].get_global_rect().get_center()
	await _mouse_click(point, true)
	await _settle()
	assert(session.gold == before and view._trade_action.visible and not view._trade_action.disabled)
	await _mouse_click(view._trade_action.get_global_rect().get_center())
	assert(session.gold == before - potion.price)
	assert(view._shop_owned_gold_label.text == str(session.gold))
	assert(int(session.carried_items.get(potion.item_id, 0)) == old_quantity + 1)
	var index := session.inventory_slot_ids().find(potion.item_id)
	assert(index >= 0)
	Input.emulate_mouse_from_touch = true
	var bag_point := view._bag_slots[index].get_global_rect().get_center()
	await _touch_tap(bag_point)
	await _touch_tap(bag_point)
	await _settle()
	assert(int(session.carried_items.get(potion.item_id, 0)) == old_quantity + 1 and view._trade_action.visible)
	await _touch_tap(view._trade_action.get_global_rect().get_center())
	assert(int(session.carried_items.get(potion.item_id, 0)) == old_quantity)
	assert(session.expedition.shop_snapshot().buyback.size() == 1)
	view._shop_shelf._select_section("buyback")
	await _settle()
	var sold: Dictionary = session.expedition.shop_snapshot().buyback[0]
	assert(view._shop_shelf._tiles.has(sold.id))
	var sold_point: Vector2 = view._shop_shelf._tiles[sold.id].get_global_rect().get_center()
	await _touch_tap(sold_point)
	await _touch_tap(sold_point)
	await _settle()
	assert(not session.expedition.shop_snapshot().buyback.is_empty() and view._trade_action.visible)
	await _touch_tap(view._trade_action.get_global_rect().get_center())
	assert(session.expedition.shop_snapshot().buyback.is_empty())
	assert(int(session.carried_items.get(potion.item_id, 0)) == old_quantity + 1)
	view._shop_shelf._select_section("stock")
	await _settle()
	var equipment: Dictionary
	for entry: Dictionary in session.expedition.shop_snapshot().stock:
		if not entry.instances.is_empty():
			equipment = entry
			break
	assert(not equipment.is_empty())
	var free := session.inventory_slot_ids().find("")
	assert(view._can_transfer("stock", equipment.id, "bag", free))
	var equipment_point: Vector2 = view._shop_shelf._tiles[equipment.id].get_global_rect().get_center()
	var free_point := view._bag_slots[free].get_global_rect().get_center()
	await _mouse_drag(equipment_point, free_point)
	var instance_id: String = session.inventory_instance_id(free)
	assert(instance_id.begins_with("item_"))
	var instance_data := session.item_instance(instance_id).to_dict()
	var expected: Dictionary = equipment.instances[0].duplicate(true)
	expected.instance_id = instance_id
	assert(instance_data == expected)
	await _touch_drag(free_point, equipment_point)
	assert(session.item_instance(instance_id) == null)
	assert(session.expedition.shop_snapshot().buyback[0].instances[0] == instance_data)
	for dimensions in [Vector2i(1280, 800), Vector2i(640, 360), Vector2i(360, 640), Vector2i(600, 900), Vector2i(1920, 1080)]:
		root.size = dimensions
		await _settle()
		assert(root.get_visible_rect().grow(1).encloses(view._card.get_global_rect()))
		assert(root.get_visible_rect().grow(1).encloses(view._shop_footer.get_global_rect()))
		assert(view._bag_cell_size >= 28)
		if view._shop_pages.visible:
			assert(view._shop_owned_panel.visible != view._shop_vendor_panel.visible)
			var snapshot := session.progress_snapshot()
			for page in [0, 1]:
				view._select_shop_page(page)
				await _settle()
				var panel := view._shop_owned_panel if page == 0 else view._shop_vendor_panel
				var scroll := view._shop_scroll if page == 0 else view._shop_shelf._scroll
				assert(panel.visible and scroll.size.y > 0)
				assert(panel.get_global_rect().encloses(scroll.get_global_rect()))
			assert(session.progress_snapshot() == snapshot)
		else:
			assert(view._shop_owned_panel.visible and view._shop_vendor_panel.visible)
			assert(view._shop_owned_panel.get_global_rect().end.x <= view._shop_vendor_panel.get_global_rect().position.x)
			assert(view._shop_scroll.size.y > 0 and view._shop_shelf._scroll.size.y > 0)
			assert(view._shop_owned_panel.get_global_rect().encloses(view._shop_scroll.get_global_rect()))
			assert(view._shop_vendor_panel.get_global_rect().encloses(view._shop_shelf._scroll.get_global_rect()))
	root.size = Vector2i(360, 640)
	await _settle()
	view._select_shop_page(1)
	view._shop_shelf._select_section("buyback")
	await _settle()
	var return_offer: Dictionary = session.expedition.shop_snapshot().buyback[0]
	var return_gold := session.gold
	var return_quote := ShopTradeService.buy_quote(session, "buyback", return_offer.id)
	await _mouse_drag(view._shop_shelf._tiles[return_offer.id].get_global_rect().get_center(), view._shop_owned_page.get_global_rect().get_center())
	assert(session.gold == return_gold - return_quote.price)
	assert(session.item_instance(instance_id) != null)
	await _touch_tap(view._shop_owned_page.get_global_rect().get_center())
	await _settle()
	assert(view._shop_owned_panel.visible and not view._shop_vendor_panel.visible)
	var bought_slot := session._bag_instance_ids.find(instance_id)
	assert(bought_slot >= 0)
	var return_sale_quote := ShopTradeService.sell_quote(session, "bag", bought_slot)
	await _touch_drag(view._bag_slots[bought_slot].get_global_rect().get_center(), view._shop_vendor_page.get_global_rect().get_center())
	assert(session.item_instance(instance_id) == null and session.gold == return_gold - return_quote.price + return_sale_quote.price)
	view._shop_shelf._select_section("stock")
	root.size = Vector2i(1280, 800)
	await _settle()
	assert(session._receive_item("helmet_leather", 3) == 3)
	await _settle()
	var helmet_index := session.inventory_slot_ids().find("helmet_leather")
	var helmet_id := session.inventory_instance_id(helmet_index)
	var other_helmet_index := session.inventory_slot_ids().rfind("helmet_leather")
	var other_helmet_id := session.inventory_instance_id(other_helmet_index)
	assert(helmet_id != other_helmet_id)
	assert(view._bag_slots[helmet_index]._trade_card._quote == ShopTradeService.sell_quote(session, "bag", helmet_index))
	assert(view._bag_slots[other_helmet_index]._trade_card._instance.instance_id == other_helmet_id)
	view._on_bag_slot_activated(helmet_index)
	assert(view._equip_button.visible and view._equip_button.disabled)
	await _settle()
	var unequipped_snapshot := session.progress_snapshot()
	await _touch_tap(view._equip_button.get_global_rect().get_center())
	assert(view._use_feedback.text == view._equip_button.tooltip_text and session.progress_snapshot() == unequipped_snapshot)
	var member := session.party[1]
	for filter_index in range(view._shop_owned_filter.item_count):
		if str(view._shop_owned_filter.get_item_metadata(filter_index)) == member.instance_id:
			view._shop_owned_filter.select(filter_index)
			view._select_shop_filter(filter_index)
			break
	assert(view._shop_filter_member == member)
	assert(view._selected_instance_id == helmet_id)
	view._on_bag_slot_activated(helmet_index)
	assert(view._equip_button.visible and not view._equip_button.disabled)
	await _settle()
	await _touch_tap(view._equip_button.get_global_rect().get_center())
	assert(session.equipment_instance_id("head", member) == helmet_id)
	assert(view._shop_equipped_tiles.has(helmet_id))
	assert(view._shop_equipped_tiles[helmet_id]._trade_card._owner_name == member.definition.display_name)
	assert(session.inventory_instance_id(other_helmet_index) == other_helmet_id)
	assert(not view._bag_slots.any(func(slot: InventoryGridSlot) -> bool: return slot._trade_card._instance != null and slot._trade_card._instance.instance_id == helmet_id))
	view._shop_owned_filter.select(0)
	view._select_shop_filter(0)
	assert(view._shop_filter_member == null and view._shop_equipped_tiles.has(helmet_id))
	view._inspect_owned_equipment(helmet_id)
	for filter_index in range(view._shop_owned_filter.item_count):
		if view._shop_owned_filter.get_item_metadata(filter_index) == ItemDefinition.TradeCategory.POTION:
			view._shop_owned_filter.select(filter_index)
			view._select_shop_filter(filter_index)
			break
	assert(not view._shop_equipped_tiles.has(helmet_id) and view._selected_instance_id.is_empty())
	assert(not view._bag_slots[other_helmet_index].visible)
	view._shop_owned_filter.select(0)
	view._select_shop_filter(0)
	assert(view._shop_equipped_tiles.has(helmet_id) and view._bag_slots[other_helmet_index].visible)
	view._inspect_owned_equipment(helmet_id)
	assert(view._unequip_button.visible and view._selected_member == member)
	var before_sale := session.progress_snapshot()
	view._execute_trade_action()
	assert(view._shop_sale_confirmation.visible and session.progress_snapshot() == before_sale)
	var pending := view._pending_equipped_sale.duplicate(true)
	assert(pending.quote.instance.instance_id == helmet_id and pending.quote.member_id == member.instance_id)
	view._sell_item("owned_equipment", helmet_id)
	assert(view._pending_equipped_sale == pending and session.progress_snapshot() == before_sale)
	view._shop_sale_confirmation.canceled.emit()
	assert(not view._shop_sale_confirmation.visible and view._pending_equipped_sale.is_empty())
	assert(session.progress_snapshot() == before_sale)
	await _settle()
	var vendor_point := view._shop_shelf._scroll.get_global_rect().get_center()
	await _mouse_drag(view._shop_equipped_tiles[helmet_id].get_global_rect().get_center(), vendor_point)
	assert(view._shop_sale_confirmation.visible and session.progress_snapshot() == before_sale)
	view._shop_sale_confirmation.close_requested.emit()
	assert(not view._shop_sale_confirmation.visible and view._pending_equipped_sale.is_empty())
	assert(session.progress_snapshot() == before_sale)
	await _settle()
	await _touch_drag(view._shop_equipped_tiles[helmet_id].get_global_rect().get_center(), vendor_point)
	assert(view._shop_sale_confirmation.visible and session.progress_snapshot() == before_sale)
	assert(session.damage_item_durability(helmet_id, 1) > 0)
	var changed_snapshot := session.progress_snapshot()
	view._shop_sale_confirmation.confirmed.emit()
	view._shop_sale_confirmation.hide()
	assert(session.progress_snapshot() == changed_snapshot and view._pending_equipped_sale.is_empty())
	await _settle()
	view._inspect_owned_equipment(helmet_id)
	var sale_quote := view._trade_action_quote.duplicate(true)
	var gold_before_sale := session.gold
	view._execute_trade_action()
	assert(view._shop_sale_confirmation.visible)
	view._shop_sale_confirmation.confirmed.emit()
	view._shop_sale_confirmation.hide()
	assert(session.equipment_instance_id("head", member).is_empty() and session.item_instance(helmet_id) == null)
	assert(session.item_instance(other_helmet_id) != null)
	assert(session.gold == gold_before_sale + sale_quote.price)
	assert(session.expedition.shop_snapshot().buyback.any(func(entry: Dictionary) -> bool: return not entry.instances.is_empty() and entry.instances[0] == sale_quote.instance))
	var sold_snapshot := session.progress_snapshot()
	view._shop_sale_confirmation.confirmed.emit()
	assert(session.progress_snapshot() == sold_snapshot)
	assert(session._receive_item("key", 1) == 1)
	await _settle()
	var key_index := session.inventory_slot_ids().find("key")
	view._on_bag_slot_activated(key_index)
	assert(view._trade_action.visible and view._trade_action.disabled and not view._trade_action.tooltip_text.is_empty())
	var protected_snapshot := session.progress_snapshot()
	view._execute_trade_action()
	view._sell_item("bag", key_index)
	assert(not view._can_transfer("bag", key_index, "shop", ""))
	assert(session.progress_snapshot() == protected_snapshot)
	view._hide_item_tooltip()
	var initial_inventory := session.inventory_slot_ids()
	var initial_shop := session.expedition.shop_snapshot()
	var first_member := session.party[0]
	var upgrade := first_member.personal_armament.definition.allowed_upgrades[0]
	var second_state := member.personal_armament.to_snapshot()
	session.gold = PersonalArmamentUpgradeService.quote(session, first_member.instance_id, upgrade.upgrade_id).price * 2
	await _settle()
	var upgrade_tab := view._shop_shelf._tabs.get_child(2) as Button
	await _touch_tap(upgrade_tab.get_global_rect().get_center())
	await _settle()
	assert(view._shop_shelf.section == "upgrades" and upgrade_tab.button_pressed)
	assert(not view._bag_grid.visible and view._shop_owned_upgrades.visible)
	assert(view._shop_owned_upgrades.get_child_count() == 0)
	var offer_tile := view._shop_shelf._upgrade_list.get_child(0) as ShopUpgradeTile
	await _touch_tap(offer_tile.get_global_rect().get_center())
	await _settle()
	assert(view._trade_action.visible and view._trade_action.disabled)
	assert(view._shop_filter_member == null)
	assert(not view._can_transfer("bag", other_helmet_index, "shop", ""))
	for filter_index in range(view._shop_owned_filter.item_count):
		if str(view._shop_owned_filter.get_item_metadata(filter_index)) == first_member.instance_id:
			view._shop_owned_filter.select(filter_index)
			view._select_shop_filter(filter_index)
			break
	await _settle()
	assert(view._shop_shelf._upgrade_list.get_child_count() == first_member.personal_armament.definition.allowed_upgrades.size())
	offer_tile = view._shop_shelf._upgrade_list.get_child(0) as ShopUpgradeTile
	assert(offer_tile.member == first_member)
	await _mouse_click(offer_tile.get_global_rect().get_center())
	await _settle()
	var upgrade_quote := PersonalArmamentUpgradeService.quote(session, first_member.instance_id, upgrade.upgrade_id)
	var upgrade_gold := session.gold
	assert(view._trade_action_quote == upgrade_quote and not view._trade_action.disabled)
	await _touch_tap(view._trade_action.get_global_rect().get_center())
	await _settle()
	assert(session.gold == upgrade_gold - upgrade_quote.price)
	assert(first_member.personal_armament.upgrade_levels.get(upgrade.upgrade_id) == upgrade_quote.next_level)
	assert(member.personal_armament.to_snapshot() == second_state)
	assert(session.inventory_slot_ids() == initial_inventory)
	assert(session.expedition.shop_snapshot().stock == initial_shop.stock and session.expedition.shop_snapshot().buyback == initial_shop.buyback)
	assert(view._shop_owned_upgrades.get_child_count() == 1)
	var owned_upgrade := view._shop_owned_upgrades.get_child(0) as ShopUpgradeTile
	await _touch_tap(owned_upgrade.get_global_rect().get_center())
	await _settle()
	assert(view._item_tooltip.visible and not view._trade_action.visible)
	view._shop_shelf._select_section("buyback")
	await _settle()
	assert(view._bag_grid.visible and not view._shop_owned_upgrades.visible)
	view._shop_shelf._select_section("upgrades")
	await _settle()
	assert(view._shop_owned_upgrades.get_child_count() == 1)
	view._shop_shelf._select_section("stock")
	assert(session._receive_item("helmet_leather", session.inventory_slot_ids().count("") + 1) > 0)
	assert(not session.inventory_slot_ids().has(""))
	session.gold = 1000
	await _settle()
	var full_quote := ShopTradeService.buy_quote(session, "stock", equipment.id)
	if full_quote.is_empty() or full_quote.remaining == 0:
		for entry: Dictionary in session.expedition.shop_snapshot().stock:
			if not entry.instances.is_empty():
				full_quote = ShopTradeService.buy_quote(session, "stock", entry.id)
				break
	assert(not full_quote.is_empty() and full_quote.remaining > 0 and full_quote.price <= session.gold)
	assert(not full_quote.available and not full_quote.reason.is_empty())
	var full_snapshot := session.progress_snapshot()
	view._buy_offer("stock", full_quote.offer_id, -1, full_quote)
	assert(session.progress_snapshot() == full_snapshot)
	var recovered := GameSession.from_progress_snapshot(session.progress_snapshot(), {})
	assert(recovered != null and recovered.expedition.shop_snapshot() == session.expedition.shop_snapshot())
	assert(recovered.party[0].personal_armament.to_snapshot() == first_member.personal_armament.to_snapshot())
	var large_stock := session.expedition.shop_snapshot()
	for item_id in ItemCatalog.all_ids():
		var item := ItemCatalog.get_item(item_id)
		if not ItemPriceService.is_tradeable(item):
			continue
		var offer_name := "acceptance_" + item_id
		var instances: Array = []
		if item.category == ItemDefinition.Category.EQUIPMENT:
			instances.append(ItemInstance.create(offer_name, item).to_dict())
		large_stock.stock.append({"id": offer_name, "item_id": item_id, "price": ItemPriceService.quote(item).unit_buy_price, "remaining": 1, "instances": instances})
	session.expedition._shop = ExpeditionShopState.restore(large_stock, session.expedition.shop_seed())
	assert(not session.expedition._shop.is_empty())
	root.size = Vector2i(640, 360)
	await _settle()
	view._shop_shelf._filter.select(0)
	view._shop_shelf._select_category(0)
	view._refresh_contents()
	await _settle()
	assert(view._shop_shelf._tiles.size() == large_stock.stock.size())
	var before_scroll := session.progress_snapshot()
	var owned_scroll := view._shop_scroll.scroll_vertical
	var vendor_bar := view._shop_shelf._scroll.get_v_scroll_bar()
	assert(vendor_bar.max_value > vendor_bar.page)
	vendor_bar.value = vendor_bar.max_value
	await _settle()
	var last_tile := view._shop_shelf._grid.get_child(view._shop_shelf._grid.get_child_count() - 1) as Control
	assert(view._shop_shelf._scroll.get_global_rect().intersects(last_tile.get_global_rect()))
	assert(view._shop_scroll.scroll_vertical == owned_scroll and session.progress_snapshot() == before_scroll)
	view.dismiss()
	assert(not view.visible and not view._shop_shelf.visible and session.inventory_member == null)
	view.open_for(session)
	assert(not view._shop_mode and not view._shop_shelf.visible)
	assert(view._gold_bar.is_visible_in_tree() and not view._shop_owned_gold.is_visible_in_tree())
	assert(view._gold_label.text == str(session.gold))
	assert(view._bag_grid.get_parent() == view._bag and view._columns.visible and view._hero_selector.visible)
	view.dismiss()
	view.queue_free()
	await process_frame
	print("Adventure shop screen: OK")
	quit()
