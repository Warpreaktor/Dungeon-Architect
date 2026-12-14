extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "armament_shop_ui"
	assert(map.place_entity("player_spawn", 2, 2))
	assert(map.place_entity("merchant", 3, 2))
	assert(map.place_entity("stairs_down", 5, 2))
	var session := GameSession.start_for(map, "petushan")
	var member: HeroState = session.hero
	var armament: PersonalArmamentDefinition = member.personal_armament.definition
	var upgrade: PersonalArmamentUpgradeDefinition = armament.allowed_upgrades[0]
	session.gold = upgrade.level_definition(1).gold_price * 2
	var scene := load("res://scenes/inventory_view.tscn") as PackedScene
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
	view._mannequin.armament_control.pressed.emit()
	assert(view._shop_mode and view._item_tooltip.visible and view._selected_armament)
	session.gold += 1
	view._process(0.0)
	assert(view._item_tooltip.visible and view._selected_armament)
	var row: VBoxContainer = view._armament_upgrades.get_child(0) as VBoxContainer
	var purchase_button: Button
	for child in row.get_children():
		if child is Button:
			purchase_button = child
			break
	assert(purchase_button != null and not purchase_button.disabled)
	var quote := PersonalArmamentUpgradeService.quote(session, member.instance_id, upgrade.upgrade_id)
	var gold_before := session.gold
	purchase_button.pressed.emit()
	assert(session.gold == gold_before - int(quote.price))
	assert(member.personal_armament.upgrade_levels.get(upgrade.upgrade_id) == 1)
	assert(view._item_tooltip.visible and view._selected_armament)
	assert(view._item_name.text == armament.display_name)
	assert(not view._item_properties.text.is_empty())
	assert(not view._equip_button.visible and not view._unequip_button.visible and not view._repair_button.visible)
	view._inspect_shop_hero(0)
	assert(view._shop_hero_context == member and view._item_tooltip.visible)
	view._mannequin.armament_control.pressed.emit()
	assert(view._shop_hero_context == null and view._selected_armament)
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
