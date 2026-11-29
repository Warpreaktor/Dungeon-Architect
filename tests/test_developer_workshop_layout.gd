extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var was_enabled := DeveloperMode.is_enabled()
	if not DeveloperMode.set_enabled(true):
		quit(1)
		return
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(dungeon, ["volcha", "burolom"], false, null, true)
	assert(session != null and session.is_editor_test)
	var dialog := DeveloperInventoryDialog.new()
	root.add_child(dialog)
	dialog.open_for(session)
	await process_frame
	await process_frame
	assert(dialog.visible)
	assert(dialog._hero_selector.get_child_count() == session.party.size())
	assert(dialog._mannequin.slots.size() == EquipmentSlotRules.SLOT_IDS.size())
	assert(dialog._bag_slots.size() == session.inventory_slot_ids().size())
	assert(dialog._catalog.item_count > 0)
	var helmet_index := -1
	for i in dialog._catalog.item_count:
		var definition := ItemCatalog.get_item(str(dialog._catalog.get_item_metadata(i)))
		assert(dialog._catalog.get_item_icon(i) == definition.icon)
		if definition.equipment_slot == ItemDefinition.EquipmentSlot.HEAD:
			helmet_index = i
	assert(helmet_index >= 0)
	var helmet_id := str(dialog._catalog.get_item_metadata(helmet_index))
	dialog._on_item_selected(helmet_index)
	dialog._add_item()
	var index := session.inventory_slot_ids().find(helmet_id)
	assert(index >= 0)
	var instance_id := session.inventory_instance_id(index)
	assert(not instance_id.is_empty())
	dialog._select_bag(index)
	assert(dialog._selected_location()["instance_id"] == instance_id)
	dialog._double_click_bag(index)
	assert(session.equipment_instance_id("head") == instance_id)
	assert(dialog._mannequin.slots["head"].item_id == helmet_id)
	var bag_before := session.inventory_slot_ids().duplicate()
	dialog._on_hero_selected(1)
	assert(session.inventory_member == session.party[1])
	assert(session.inventory_slot_ids() == bag_before)
	assert(dialog._mannequin.slots["head"].item_id == session.equipment_item_id("head"))
	dialog._on_hero_selected(0)
	assert(dialog._mannequin.slots["head"].item_id == helmet_id)
	for dimensions in [Vector2i(1200, 740), Vector2i(800, 650), Vector2i(480, 750)]:
		dialog.size = dimensions
		dialog._layout_workshop()
		await process_frame
		await process_frame
		assert(dialog._workspace.size.x <= dialog.size.x)
		assert(dialog._bag_grid.get_combined_minimum_size().x <= dialog._workspace.size.x)
		if dimensions.x == 1200:
			assert(not dialog._workspace.vertical and not dialog._right.vertical)
		elif dimensions.x == 800:
			assert(not dialog._workspace.vertical and dialog._right.vertical)
		else:
			assert(dialog._workspace.vertical and dialog._right.vertical)
	dialog.hide()
	assert(dialog._session == null)
	assert(session.inventory_member == null)
	dialog.queue_free()
	DeveloperMode.set_enabled(was_enabled)
	print("Developer workshop: layout, catalog, hero selection and equipment OK")
	quit()
