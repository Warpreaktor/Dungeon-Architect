extends SceneTree

const FOLDERS := {
	ItemDefinition.EquipmentSlot.HEAD: "helmets",
	ItemDefinition.EquipmentSlot.BODY: "armor",
	ItemDefinition.EquipmentSlot.NECK: "amulets",
	ItemDefinition.EquipmentSlot.RING: "rings",
	ItemDefinition.EquipmentSlot.BELT: "belts",
	ItemDefinition.EquipmentSlot.GLOVES: "gloves",
	ItemDefinition.EquipmentSlot.BOOTS: "boots",
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var directory := ItemCatalog.ITEM_DIRECTORY
	assert(ResourceCatalog.list_ids(directory).is_empty())
	var ids := ItemCatalog.all_ids()
	var sorted := ids.duplicate()
	sorted.sort()
	assert(not ids.is_empty() and sorted == ids)
	var seen := {}
	for folder in ResourceLoader.list_directory(directory):
		assert(folder.ends_with("/"))
		var folder_path := directory.path_join(folder)
		for filename in ResourceLoader.list_directory(folder_path):
			assert(filename.ends_with(".tres"))
			var id := filename.trim_suffix(".tres")
			assert(not seen.has(id))
			seen[id] = true
			var item := ItemCatalog.get_item(id)
			assert(item != null and item.item_id == id)
			assert(item.resource_path == folder_path.path_join(filename))
			assert(ContentCatalog.get_resource(ContentCatalog.ITEM, id) == item)
			for issue in ContentWorkshopAudit.check_resource(ContentCatalog.ITEM, id, item):
				assert(issue.severity != ContentWorkshopAudit.ERROR, str(issue))
			var expected := ""
			match item.category:
				ItemDefinition.Category.EQUIPMENT:
					expected = str(FOLDERS[item.equipment_slot])
				ItemDefinition.Category.QUEST:
					expected = "keys"
				ItemDefinition.Category.CONSUMABLE:
					expected = "potions"
				ItemDefinition.Category.CURRENCY:
					expected = "currency"
			assert(folder == expected + "/")
			assert(ResourceLoader.has_cached(item.resource_path))
	assert(seen.size() == ids.size())
	for id in ids:
		assert(seen.has(id))
	for id in ItemCatalog.LOOT_TABLE.weights:
		assert(ItemCatalog.has(id))
	for id in ItemCatalog.LEGACY_UNLISTED_EQUIPMENT_IDS:
		assert(ItemCatalog.has(id) and not ItemCatalog.is_listed(id))
	assert(ItemCatalog.get_item("key_yellow") == ItemCatalog.get_item("key"))
	assert(ItemCatalog.get_item("leather_cap") == null)
	assert(ResourceCatalog.load_by_id(directory, "../rings/ring_wooden", true) == null)
	print("Item catalog: %d resources, category folders, stable IDs, loot and workshop access OK" % ids.size())
	quit()
