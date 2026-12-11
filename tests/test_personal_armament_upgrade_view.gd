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
	session.gold = 50
	var member: HeroState = session.hero
	var armament: PersonalArmamentDefinition = member.personal_armament.definition
	var upgrade: PersonalArmamentUpgradeDefinition = armament.allowed_upgrades[0]
	var scene := load("res://scenes/inventory_view.tscn") as PackedScene
	var view := scene.instantiate() as InventoryView
	root.add_child(view)
	await process_frame
	view.open_for(session)
	view._select_equipped("main_hand")
	assert(view._selected_equipped_slot == "main_hand")
	assert(view._item_tooltip.visible)
	assert(view._item_name.text == "Стальное перо")
	assert(view._armament_upgrades.get_child_count() == 1)
	assert(view._armament_upgrades.get_child(0).get_child_count() == 1)
	assert(view._item_properties.text.contains("Физический урон:"))
	assert(member.personal_armament.upgrade_levels.is_empty())
	view.dismiss()

	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted)
	assert(session.pending_interaction != null and session.pending_interaction.kind == PendingInteraction.Kind.MERCHANT)
	assert(session.execute(GameAction.choose(session.pending_interaction.id, "visit_shop")).accepted)
	assert(session.merchant_shop_open)
	view.open_shop(session)
	view._inspect_shop_hero(0)
	assert(view._shop_mode and view._item_tooltip.visible)
	assert(view._armament_upgrades.get_child_count() == 1)
	var row: VBoxContainer = view._armament_upgrades.get_child(0) as VBoxContainer
	assert(row.get_child_count() == 2)
	var purchase_button: Button = row.get_child(1) as Button
	assert(purchase_button != null and not purchase_button.disabled)
	assert(purchase_button.text.contains(str(upgrade.level_definition(1).gold_price)))
	purchase_button.pressed.emit()
	assert(session.gold == 25)
	assert(member.personal_armament.upgrade_levels.get(upgrade.upgrade_id) == 1)
	assert(view._gold_label.text == "25")
	assert(view._armament_upgrades.get_child_count() == 1)
	assert(view._armament_upgrades.get_child(0).get_child_count() == 2)
	var bonus_label: Label = view._armament_upgrades.get_child(0).get_child(1) as Label
	assert(bonus_label != null and bonus_label.text.contains("Физический урон +1"))
	assert(not view._item_tooltip.get_node("Content/EquipmentActions").get_children().any(func(node: Node) -> bool:
		return node is Button and (node as Button).text.contains("Улучшить")))
	view._select_equipped("main_hand")
	assert(view._item_name.text == armament.display_name)
	assert(view._item_properties.text.contains("Физический урон: 1"))
	view.dismiss()
	session.close_merchant_shop()
	view.open_for(session)
	view._select_equipped("main_hand")
	assert(view._armament_upgrades.get_child(0).get_child_count() == 2)
	assert(view._item_name.text == "Стальное перо")
	assert(view._item_properties.text.contains("Физический урон: 1"))
	view.dismiss()
	view.queue_free()
	await process_frame
	print("DA-4.27.13: merchant purchase and read-only inventory inspection OK")
	quit()
