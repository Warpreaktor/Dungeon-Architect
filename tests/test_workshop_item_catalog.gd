extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_new_resource()
	var model := WorkshopItemCatalog.new()
	model.load_items()
	assert(model.items.size() == ItemCatalog.all_ids().size())
	var categories := WorkshopItemCatalog.categories()
	var armor := WorkshopItemCatalog.slot_category(ItemDefinition.EquipmentSlot.BODY)
	var counted := 0
	for category in categories:
		if category == WorkshopItemCatalog.ALL:
			continue
		for item in model.matching(category, ""):
			assert(WorkshopItemCatalog.category_for(item) == category)
			assert(model.tooltip(item) == item.display_name + "\n" + item.get_description())
			counted += 1
	assert(counted == model.items.size())
	var all_armor := model.matching(armor, "")
	var item := ItemCatalog.get_item("armor_canvas_jacket")
	assert(model.matching(armor, "  " + item.display_name.to_upper() + " ").has(item))
	assert(model.sort_choices(armor).has("armor_bonus"))
	assert(not model.sort_choices(WorkshopItemCatalog.ALL).has("armor_bonus"))
	WorkshopItemCatalog.sort_items(all_armor, "armor_bonus")
	for i in range(1, all_armor.size()):
		assert(ItemMagicCatalog.effective_value(all_armor[i - 1], null, "armor_bonus") >= ItemMagicCatalog.effective_value(all_armor[i], null, "armor_bonus"))
	WorkshopItemCatalog.sort_items(all_armor, WorkshopItemCatalog.NAME)
	for i in range(1, all_armor.size()):
		assert(all_armor[i - 1].display_name.naturalnocasecmp_to(all_armor[i].display_name) <= 0)
	await _check_dialog(armor)
	print("Workshop catalog: category partition, search, sorting and selection preservation OK")
	quit()


func _check_dialog(armor: String) -> void:
	var previous_mode := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(map, ["varg", "burolom"], false, null, true)
	var dialog := DeveloperInventoryDialog.new()
	root.add_child(dialog)
	dialog.open_for(session)
	await process_frame
	dialog._on_hero_selected(1)
	var bag_before := session.inventory_slot_ids().duplicate()
	var equipped_before := session.equipment_item_id("body")
	dialog._on_catalog_category(armor)
	dialog._catalog_search.text = ItemCatalog.get_item("armor_canvas_jacket").display_name
	dialog._catalog_search.text_changed.emit(dialog._catalog_search.text)
	await process_frame
	assert(dialog._catalog.item_count > 0)
	var index := -1
	for i in dialog._catalog.item_count:
		if dialog._catalog.get_item_metadata(i) == "armor_canvas_jacket":
			index = i
	assert(index >= 0)
	dialog._on_item_selected(index)
	var quality_index := dialog._quality_selector.item_count - 1
	dialog._quality_selector.select(quality_index)
	if dialog._rarity_selector.item_count > 1:
		dialog._rarity_selector.select(1)
		dialog._on_rarity_selected(1)
	var affix_controls := dialog._affix_controls.duplicate()
	if not affix_controls.is_empty():
		var first: Dictionary = affix_controls.values()[0]
		(first["check"] as CheckBox).button_pressed = true
	var rarity_index := dialog._rarity_selector.selected
	dialog._catalog_search.text = "нет такого предмета 123456"
	dialog._on_catalog_query_changed(dialog._catalog_search.text)
	await process_frame
	assert(dialog._catalog.item_count == 0)
	assert(dialog._item_id == "armor_canvas_jacket")
	assert(dialog._quality_selector.selected == quality_index)
	assert(dialog._rarity_selector.selected == rarity_index)
	assert(dialog._affix_controls == affix_controls)
	if not affix_controls.is_empty():
		assert((affix_controls.values()[0]["check"] as CheckBox).button_pressed)
	dialog._catalog_search.text = ""
	dialog._on_catalog_query_changed("")
	await process_frame
	assert(dialog._catalog.get_selected_items().size() == 1)
	assert(dialog._catalog.get_item_metadata(dialog._catalog.get_selected_items()[0]) == "armor_canvas_jacket")
	for i in dialog._catalog_sort.item_count:
		if dialog._catalog_sort.get_item_metadata(i) == "armor_bonus":
			dialog._on_catalog_sort(i)
			break
	assert(dialog._catalog_sort_field == "armor_bonus")
	dialog._on_catalog_category(WorkshopItemCatalog.CONSUMABLES)
	assert(dialog._catalog.get_selected_items().is_empty())
	assert(dialog._item_id == "armor_canvas_jacket")
	dialog._on_catalog_category(WorkshopItemCatalog.ALL)
	assert(dialog._catalog_sort_field == WorkshopItemCatalog.NAME)
	assert(session.inventory_member == session.party[1])
	assert(session.inventory_slot_ids() == bag_before)
	assert(session.equipment_item_id("body") == equipped_before)
	assert(dialog._quality_selector.selected == quality_index)
	assert(dialog._rarity_selector.selected == rarity_index)
	dialog.hide()
	dialog.queue_free()
	DeveloperMode.set_enabled(previous_mode)


func _test_new_resource() -> void:
	var id := "workshop_catalog_probe_%d" % Time.get_ticks_usec()
	var directory := ItemCatalog.ITEM_DIRECTORY
	var path := directory.path_join(id + ".tres")
	var definition := ItemCatalog.get_item("armor_canvas_jacket").duplicate() as ItemDefinition
	definition.item_id = id
	definition.display_name = "Каталожный доспех"
	assert(ResourceSaver.save(definition, path) == OK)
	ResourceCatalog._ids_by_directory.erase(directory)
	var model := WorkshopItemCatalog.new()
	model.load_items()
	var matches := model.matching(WorkshopItemCatalog.slot_category(definition.equipment_slot), definition.display_name)
	var removed := DirAccess.remove_absolute(path)
	ResourceCatalog._ids_by_directory.erase(directory)
	if ResourceCatalog._resources_by_directory.has(directory):
		ResourceCatalog._resources_by_directory[directory].erase(id)
	assert(removed == OK)
	assert(matches.size() == 1 and matches[0].item_id == id)
	assert(matches[0].icon == definition.icon and not model.tooltip(matches[0]).is_empty())
