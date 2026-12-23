extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "armament_shop_ui"
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("merchant", 3, 2))
	assert(map.place_entity("stairs_down", 5, 2))
	var session := GameSession.start_for(map, "greb")
	var member: HeroState = session.hero
	var armament: PersonalArmamentDefinition = member.personal_armament.definition
	var upgrade: PersonalArmamentUpgradeDefinition = armament.allowed_upgrades[0]
	session.gold = upgrade.level_definition(1).gold_price * 2
	var scene := load("res://scenes/ui/inventory/inventory_view.tscn") as PackedScene
	var view := scene.instantiate() as InventoryView
	root.add_child(view)
	await process_frame
	view.open_for(session)
	view._mannequin.armament_control.pressed.emit()
	assert(view._selected_armament and view._selected_equipped_slot.is_empty())
	assert(view._item_tooltip.visible)
	assert(view._item_name.text == armament.display_name)
	assert(view._armament_upgrades.get_child_count() == armament.allowed_upgrades.size())
	assert(not view._item_properties.text.is_empty())
	assert(member.personal_armament.upgrade_levels.is_empty())
	view.dismiss()

	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	assert(session.pending_interaction != null and session.pending_interaction.kind == PendingInteraction.Kind.MERCHANT)
	assert(session.execute(GameAction.choose(session.pending_interaction.id, "visit_shop")).accepted)
	assert(session.merchant_shop_open)
	view.open_shop(session)
	view._shop_shelf._select_section("upgrades")
	assert(view._shop_mode and not view._bag_grid.visible and view._shop_owned_upgrades.visible)
	assert(view._shop_owned_upgrades.get_child_count() == 0)
	var tile := view._shop_shelf._upgrade_list.get_child(0) as ShopUpgradeTile
	assert(tile.member == member)
	tile.pressed.emit()
	assert(view._item_tooltip.visible and view._trade_action.disabled)
	var untouched := session.progress_snapshot()
	view._execute_trade_action()
	assert(session.progress_snapshot() == untouched)
	for index in range(view._shop_owned_filter.item_count):
		if str(view._shop_owned_filter.get_item_metadata(index)) == member.instance_id:
			view._shop_owned_filter.select(index)
			view._select_shop_filter(index)
			break
	assert(view._shop_filter_member == member)
	tile = view._shop_shelf._upgrade_list.get_child(0) as ShopUpgradeTile
	tile.pressed.emit()
	assert(view._item_tooltip.visible and view._trade_action.visible and not view._trade_action.disabled)
	var quote := PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade.upgrade_id)
	assert(view._trade_action_quote == quote)
	session.gold = 0
	var before_rejected := session.progress_snapshot()
	view._execute_trade_action()
	assert(session.progress_snapshot() == before_rejected)
	session.gold = int(quote.price) * 2
	view._process(0.0)
	tile = view._shop_shelf._upgrade_list.get_child(0) as ShopUpgradeTile
	tile.pressed.emit()
	quote = PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade.upgrade_id)
	var gold_before := session.gold
	var inventory_before := session.inventory_slot_ids()
	view._trade_action.pressed.emit()
	assert(session.gold == gold_before - int(quote.price))
	assert(member.personal_armament.upgrade_levels.get(upgrade.upgrade_id) == quote.next_level)
	assert(session.inventory_slot_ids() == inventory_before)
	assert(view._shop_owned_upgrades.get_child_count() == 1)
	var owned := view._shop_owned_upgrades.get_child(0) as ShopUpgradeTile
	assert(owned.owned and owned.member == member and owned.upgrade == upgrade)
	owned.pressed.emit()
	assert(view._item_tooltip.visible and not view._trade_action.visible)
	assert(not view._equip_button.visible and not view._unequip_button.visible and not view._repair_button.visible)
	view._shop_shelf._select_section("stock")
	assert(view._bag_grid.visible and not view._shop_owned_upgrades.visible)
	view._open_shop_services()
	assert(view._shop_hero_context == member and view._item_tooltip.visible)
	assert(view._armament_upgrades.get_child_count() == 0)
	view.dismiss()
	session.close_merchant_shop()
	view.open_for(session)
	view._mannequin.armament_control.pressed.emit()
	assert(view._item_name.text == armament.display_name)
	assert(not view._item_properties.text.is_empty())
	view.dismiss()
	view.queue_free()
	await process_frame
	print("DA-4.27.13: merchant purchase and read-only inventory inspection OK")
	quit()
