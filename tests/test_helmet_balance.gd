extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var helmets: Array[String] = []
	for id in ItemCatalog.equipment_ids():
		var item := ItemCatalog.get_item(id)
		if item.equipment_slot != ItemDefinition.EquipmentSlot.HEAD:
			continue
		helmets.append(id)
		assert(item.armor_bonus >= 1 and item.health_bonus == 0)
		assert(item.icon != null)
		for affix in ItemMagicCatalog.compatible_affixes(item):
			assert(affix.stat_id != "health_bonus")
		var instance := ItemInstance.create("item_1", item)
		assert(instance.stat("armor_bonus") >= 1 and instance.stat("health_bonus") == 0)
		assert(not item.get_description(instance).contains("HP"))
	assert(not helmets.is_empty())
	var leather := ItemCatalog.get_item("helmet_leather")
	assert(leather.icon.resource_path == "res://assets/icons/helmets/helmet_leather.png")
	var legacy := ItemInstance.create("item_1", leather).to_dict()
	legacy.rarity = ItemInstance.Rarity.MAGIC
	legacy.affix_ids = ["vigor"]
	legacy.modifiers = {"health_bonus": ItemMagicCatalog.affix("vigor").minimum_value}
	var normalized := ItemInstance.from_dict(legacy)
	assert(normalized != null and normalized.stat("health_bonus") == 0)
	assert(normalized.affix_ids.is_empty() and normalized.rarity == ItemInstance.Rarity.COMMON)
	assert(ItemInstance.from_dict(normalized.to_dict()) != null)
	assert(normalized.configured_copy(legacy) == null)
	assert(ItemMagicCatalog.affix("vigor").accepts(ItemCatalog.get_item("armor_chain_shirt")))
	_test_restore()
	_test_shop_and_battle_restore()
	print("Helmet balance OK: ", helmets.size(), " helmets")
	quit()


func _test_restore() -> void:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(dungeon, ["varg"])
	var baseline := session.hero.effective_max_health()
	var before := session.hero.equipment_bonus("armor_bonus")
	assert(session._receive_item("helmet_leather", 2) == 2)
	assert(session.hero.effective_max_health() == baseline)
	assert(session.hero.equipment_bonus("armor_bonus") == before + ItemCatalog.get_item("helmet_leather").armor_bonus)
	var snapshot := session.party_state_snapshot()
	var legacy_id: String = "leather_cap"
	assert(not ItemCatalog.has(legacy_id))
	snapshot.carried_items[legacy_id] = snapshot.carried_items["helmet_leather"]
	snapshot.carried_items.erase("helmet_leather")
	for index in range(snapshot.inventory_slots.size()):
		if snapshot.inventory_slots[index] == "helmet_leather":
			snapshot.inventory_slots[index] = legacy_id
	for record in snapshot.item_instances:
		if record.item_id == "helmet_leather":
			record.item_id = legacy_id
	snapshot.active_heroes[0].equipped_accessories.head = legacy_id
	var restored := GameSession.new()
	assert(restored.restore_party_state(snapshot))
	assert(restored.equipment_item_id("head").is_empty())
	assert(not restored.carried_items.has(legacy_id) and not restored.inventory_slot_ids().has(legacy_id))
	assert(not restored.party_state_snapshot().item_instances.any(func(record: Dictionary) -> bool: return record.item_id == legacy_id))
	var current := session.party_state_snapshot()
	current.active_heroes[0].health = baseline + 3
	assert(restored.restore_party_state(current))
	assert(restored.hero.health == restored.hero.effective_max_health())


func _test_shop_and_battle_restore() -> void:
	var item := ItemCatalog.get_item("helmet_leather")
	var record := ItemInstance.create("item_1", item).to_dict()
	var retired := record.duplicate(true)
	retired.item_id = "leather_cap"
	var shop := ExpeditionShopState.empty(7)
	shop.initialized = true
	shop.stock = [{"id": "old", "item_id": retired.item_id, "price": 8, "remaining": 1, "instances": [retired]}, {"id": "new", "item_id": item.item_id, "price": item.base_price, "remaining": 1, "instances": [record]}]
	var restored_shop := ExpeditionShopState.restore(shop, 7)
	assert(restored_shop.stock.size() == 1 and restored_shop.stock[0].item_id == item.item_id)
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var session := GameSession.start_for(dungeon, "varg")
	assert(session._receive_item(item.item_id, 1) == 1)
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.has_pending_encounter())
	var current := BattleCheckpoint.encode(session.active_combat)
	var checkpoint: Dictionary = JSON.to_native(current, false)
	var entry: Dictionary = checkpoint.actors.hero
	entry.fields.defense -= item.armor_bonus
	entry.fields._base_max_health += 3
	entry.fields.max_health += 3
	entry.fields.health += 3
	entry.hero.health += 3
	var restored := BattleCheckpoint.restore(JSON.from_native(checkpoint), session)
	assert(restored != null)
	assert(BattleCheckpoint.encode(restored) == current)
