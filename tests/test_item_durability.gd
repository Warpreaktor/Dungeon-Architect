extends SceneTree


func _initialize() -> void:
	_test_profiles()
	_test_instances()
	_test_migration()
	_test_session()
	_test_progress_roundtrip()
	print("Item durability: OK")
	quit()


func _test_profiles() -> void:
	var sword := ItemCatalog.get_item("sword")
	var armor := ItemCatalog.get_item("armor_iron_cuirass")
	assert(ItemDurabilityService.tracks(sword) and ItemDurabilityService.tracks(armor))
	assert(ItemDurabilityService.nominal_maximum(sword) > 0)
	assert(ItemDurabilityService.nominal_maximum(armor) > 0)
	var normal := ItemDurabilityService.wear_parameters(sword)
	var armored := ItemDurabilityService.wear_parameters(sword, true)
	assert(normal.x > 0 and normal.y > 0 and armored.x > normal.x and armored.y > normal.y)
	for item_id in ItemCatalog.all_ids():
		var item := ItemCatalog.get_item(item_id)
		if item.category != ItemDefinition.Category.EQUIPMENT:
			assert(not ItemDurabilityService.tracks(item))
			continue
		if item.equipment_slot in [ItemDefinition.EquipmentSlot.NECK, ItemDefinition.EquipmentSlot.RING] or item_id == "burolom_drill":
			assert(item.durability_profile != null and not ItemDurabilityService.tracks(item))
		else:
			assert(item.durability_profile != null and ItemDurabilityService.nominal_maximum(item) > 0, item_id)


func _test_instances() -> void:
	var sword := ItemCatalog.get_item("sword")
	var original := sword.base_durability()
	var nonrepairable := sword.duplicate() as ItemDefinition
	nonrepairable.durability_profile = sword.durability_profile.duplicate() as ItemDurabilityProfile
	nonrepairable.durability_profile.repairable = false
	assert(not ItemDurabilityService.can_repair(ItemInstance.create("nonrepairable", nonrepairable, 0), nonrepairable))
	assert(sword.durability_profile.repairable)
	var first := ItemInstance.create("first", sword)
	var second := ItemInstance.create("second", sword)
	var ring := ItemInstance.create("ring", ItemCatalog.get_item("ring_wooden"))
	var instances := {first.instance_id: first, second.instance_id: second, ring.instance_id: ring}
	var maximum := first.stat("max_durability")
	assert(first.durability == maximum and second.durability == maximum)
	assert(ItemDurabilityService.damage(instances, "missing", 5) == 0)
	assert(ItemDurabilityService.damage(instances, "first", -5) == 0)
	assert(ItemDurabilityService.damage(instances, "first", maximum + 10) == maximum)
	assert(first.durability == 0 and ItemDurabilityService.is_broken(first, sword))
	assert(second.durability == maximum and sword.base_durability() == original)
	assert(ItemDurabilityService.damage(instances, "first", 1) == 0)
	assert(ItemDurabilityService.damage(instances, "ring", 10) == 0)
	assert(not ItemDurabilityService.is_broken(ring, ItemCatalog.get_item(ring.item_id)))
	assert(ItemDurabilityService.repair(instances, "ring") == 0)
	var repaired := ItemDurabilityService.repair(instances, "first")
	assert(repaired == maximum - sword.durability_profile.repair_maximum_loss)
	assert(first.stat("max_durability") == repaired and first.durability == repaired)
	assert(ItemDurabilityService.repair(instances, "first") == 0)
	var restored := ItemInstance.from_dict(first.to_dict())
	assert(restored != null and restored.to_dict() == first.to_dict())
	var damaged := ItemInstance.create("terminal", sword, 0)
	damaged.durability_limit = sword.durability_profile.repair_maximum_loss
	instances[damaged.instance_id] = damaged
	assert(ItemDurabilityService.is_broken(damaged, sword) and not ItemDurabilityService.can_repair(damaged, sword))
	var before := damaged.to_dict()
	assert(ItemDurabilityService.repair(instances, damaged.instance_id) == 0 and damaged.to_dict() == before)
	var options := {"quality_id": "masterwork", "rarity": ItemInstance.Rarity.COMMON, "affix_ids": [], "modifiers": {}}
	var edited := first.configured_copy(options)
	assert(edited != null and edited.durability_limit == first.durability_limit and edited.durability == first.durability)
	var fresh := first.configured_copy(options, true)
	assert(fresh != null and fresh.durability == fresh.stat("max_durability") and fresh.durability_limit == -1)


func _test_migration() -> void:
	for item_id in ["sword", "armor_iron_cuirass", "shield", "ring_wooden"]:
		var item := ItemCatalog.get_item(item_id)
		var instance := ItemInstance.create("legacy", item)
		var legacy := instance.to_dict()
		legacy.erase("durability_limit")
		legacy["durability"] = 2 if item_id == "shield" else 0
		var restored := ItemInstance.from_dict(legacy)
		assert(restored != null)
		assert(restored.durability == (2 if item_id == "shield" else restored.stat("max_durability")))
		if item_id != "shield" and ItemDurabilityService.tracks(item):
			assert(restored.durability > 0)
			restored.durability = 0
			var broken := ItemInstance.from_dict(restored.to_dict())
			assert(broken != null and broken.durability == 0)
	var shield := ItemCatalog.get_item("shield")
	var legacy := ItemInstance.create("legacy_high", shield).to_dict()
	legacy.erase("durability_limit")
	legacy["durability"] = 11
	var restored := ItemInstance.from_dict(legacy)
	assert(restored != null and restored.durability == 11 and restored.stat("max_durability") >= 11)
	var invalid := restored.to_dict()
	invalid["durability_limit"] = -2
	assert(ItemInstance.from_dict(invalid) == null)


func _test_session() -> void:
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for(map)
	assert(session._receive_item("sword", 2) == 2)
	assert(session._receive_item("shield", 2, [2, 4]) == 2)
	var sword_id := session.equipment_instance_id("main_hand")
	var bag_index := session.inventory_slot_ids().find("sword")
	var bag_sword_id := session.inventory_instance_id(bag_index)
	var sword := session.item_instance(sword_id)
	var maximum := sword.stat("max_durability")
	assert(session.damage_item_durability(sword_id, maximum) == maximum)
	assert(session.item_instance(bag_sword_id).durability == maximum)
	assert(session.transfer_inventory_item("bag", bag_index, "equipment", "main_hand"))
	assert(session.inventory_instance_id(bag_index) == sword_id)
	assert(session.item_instance(sword_id).durability == 0)
	var shield_id := session.equipment_instance_id("off_hand")
	assert(session.damage_item_durability(shield_id, 2) == 2)
	assert(session.hero.current_shield_durability("shield") == 0)
	assert(session.inventory_shield_durability(session.inventory_slot_ids().find("shield")) == 4)
	var snapshot := session.party_state_snapshot()
	var restored := GameSession.new()
	assert(restored.restore_party_state(snapshot))
	assert(restored.party_state_snapshot() == snapshot)
	assert(restored.repair_item_durability(shield_id) > 0)
	assert(restored.hero.current_shield_durability("shield") == restored.item_instance(shield_id).durability)
	assert(restored.repair_item_durability(sword_id) > 0)
	assert(restored.item_instance(bag_sword_id).durability == maximum)


func _test_progress_roundtrip() -> void:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "durability_roundtrip"
	assert(map.place_entity("player_spawn", 2, 2))
	var maps := {map.map_id: map}
	var session := GameSession.start_for(map)
	assert(session._receive_item("armor_iron_cuirass", 1) == 1)
	assert(session._receive_item("sword", 1) == 1)
	assert(session._receive_item("shield", 1, [3]) == 1)
	var armor_id := session.equipment_instance_id("body")
	var weapon_id := session.equipment_instance_id("main_hand")
	var shield_id := session.equipment_instance_id("off_hand")
	assert(session.damage_item_durability(armor_id, 5) == 5)
	assert(session.repair_item_durability(armor_id) > 0)
	assert(session.damage_item_durability(weapon_id, session.item_instance(weapon_id).durability) > 0)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored := GameSession.from_progress_snapshot(snapshot, maps)
	assert(restored != null)
	assert(restored.item_instance(armor_id).to_dict() == session.item_instance(armor_id).to_dict())
	assert(restored.item_instance(weapon_id).durability == 0)
	assert(restored.item_instance(shield_id).durability == 3)
	var legacy := snapshot.duplicate(true)
	for record in legacy["party"]["item_instances"]:
		record.erase("durability_limit")
		if record["item_id"] != "shield":
			record["durability"] = 0
	var migrated := GameSession.from_progress_snapshot(legacy, maps)
	assert(migrated != null)
	assert(migrated.item_instance(armor_id).durability == migrated.item_instance(armor_id).stat("max_durability"))
	assert(migrated.item_instance(weapon_id).durability == migrated.item_instance(weapon_id).stat("max_durability"))
	assert(migrated.item_instance(shield_id).durability == 3)
