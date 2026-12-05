extends SceneTree


func _initialize() -> void:
	_test_profiles()
	_test_instances()
	_test_migration()
	_test_session()
	_test_progress_roundtrip()
	_test_critical_equipment()
	_test_critical_boundaries()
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
	assert(migrated.hero.critical_equipment().is_empty())


func _critical_slots(hero: HeroState) -> Array[String]:
	var slots: Array[String] = []
	for record in hero.critical_equipment():
		slots.append(record.slot_id)
	return slots


func _test_critical_equipment() -> void:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "critical_equipment_roundtrip"
	assert(map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(map, ["petushan", "volcha", "burolom", "luma"])
	var hero := session.party[0]
	var companion := session.party[1]
	assert(ItemDurabilityService.critical_equipment(null).is_empty())
	for member in session.party:
		assert(member.critical_equipment().is_empty())
	var items := {"main_hand": "sword", "off_hand": "shield", "head": "helmet_iron_shishak",
		"body": "armor_iron_cuirass", "gloves": "gloves_cloth_wraps", "boots": "boots_bast_shoes", "belt": "belt_rope"}
	assert(session._receive_item("ring_wooden", 1) == 1)
	assert(session._receive_item("amulet_river_pebble", 1) == 1)
	for slot_id in items:
		assert(session._receive_item(items[slot_id], 1) == 1)
		assert(not session.equipment_instance_id(slot_id, hero).is_empty())
	assert(hero.critical_equipment().is_empty())
	assert(session._receive_item("sword", 3) == 3)
	var spare_index := session.inventory_slot_ids().find("sword")
	var spare_id := session.inventory_instance_id(spare_index)
	assert(session.damage_item_durability(spare_id, session.item_instance(spare_id).durability) > 0)
	assert(hero.critical_equipment().is_empty())
	session.inventory_member = companion
	assert(session.transfer_inventory_item("bag", spare_index, "equipment", "main_hand"))
	assert(_critical_slots(companion) == ["main_hand"] and hero.critical_equipment().is_empty())
	for slot_id in items:
		var instance_id := session.equipment_instance_id(slot_id, hero)
		var instance := session.item_instance(instance_id)
		var boundary := ceili(float(instance.stat("max_durability")) * ItemDurabilityService.RULES.critical_percent / 100.0)
		assert(boundary > 0 and instance.durability > boundary)
		assert(session.damage_item_durability(instance_id, instance.durability - boundary) > 0)
		assert(not _critical_slots(hero).has(slot_id))
		assert(session.damage_item_durability(instance_id, 1) == 1)
		assert(_critical_slots(hero).has(slot_id))
	var records := hero.critical_equipment()
	assert(records.size() == items.size())
	for record in records:
		var instance := session.item_instance(record.instance_id)
		assert(record.item_id == items[record.slot_id] and record.instance_id == session.equipment_instance_id(record.slot_id, hero))
		assert(record.durability == instance.durability and record.maximum == instance.stat("max_durability"))
	var before := session.party_state_snapshot()
	assert(hero.critical_equipment() == records and session.party_state_snapshot() == before)
	records[0].durability = -123
	assert(hero.critical_equipment()[0].durability >= 0)
	assert(session.party[2].critical_equipment().is_empty() and session.party[3].critical_equipment().is_empty())
	session.inventory_member = hero
	var sword_id := session.equipment_instance_id("main_hand", hero)
	assert(session.damage_item_durability(sword_id, session.item_instance(sword_id).durability) > 0)
	assert(_critical_slots(hero).has("main_hand"))
	var fresh_index := session.inventory_slot_ids().find("sword")
	assert(session.transfer_inventory_item("bag", fresh_index, "equipment", "main_hand"))
	assert(not _critical_slots(hero).has("main_hand") and session.inventory_instance_id(fresh_index) == sword_id)
	assert(session.repair_item_durability(sword_id) > 0)
	var body_id := session.equipment_instance_id("body", hero)
	var armor := session.item_instance(body_id)
	for i in range(5):
		if armor.durability > 0:
			assert(session.damage_item_durability(body_id, armor.durability) > 0)
		assert(_critical_slots(hero).has("body"))
		assert(session.repair_item_durability(body_id) > 0)
		assert(not _critical_slots(hero).has("body"))
	assert(armor.durability_limit == 35)
	assert(session.damage_item_durability(body_id, armor.durability - 7) > 0)
	assert(not _critical_slots(hero).has("body"))
	assert(session.damage_item_durability(body_id, 1) == 1)
	assert(_critical_slots(hero).has("body"))
	assert(session.unequip_equipment_slot("body"))
	assert(not _critical_slots(hero).has("body"))
	assert(session.equip_item("armor_iron_cuirass") and _critical_slots(hero).has("body"))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var loaded := GameSession.from_progress_snapshot(saved, {map.map_id: map})
	assert(loaded != null)
	for index in range(session.party.size()):
		assert(loaded.party[index].critical_equipment() == session.party[index].critical_equipment())
	assert(loaded.repair_item_durability(body_id) > 0)
	assert(not _critical_slots(loaded.party[0]).has("body"))
	assert(_critical_slots(loaded.party[1]) == ["main_hand"])


func _test_critical_boundaries() -> void:
	var armor := ItemCatalog.get_item("armor_iron_cuirass")
	var instance := ItemInstance.create("critical", armor)
	var rules: EquipmentDurabilityRules = ItemDurabilityService.RULES
	var threshold: int = rules.critical_percent
	assert(threshold == 20)
	var masterwork := instance.configured_copy({"quality_id": "masterwork", "rarity": ItemInstance.Rarity.COMMON, "affix_ids": [], "modifiers": {}}, true)
	assert(masterwork != null and masterwork.durability > instance.durability)
	var quality_limit := masterwork.durability
	masterwork.durability = ceili(float(quality_limit) * threshold / 100.0) - 1
	assert(ItemDurabilityService.is_critical(masterwork, armor))
	masterwork.durability += 1
	assert(not ItemDurabilityService.is_critical(masterwork, armor))
	instance.durability_limit = 5
	instance.durability = 1
	assert(not ItemDurabilityService.is_critical(instance, armor))
	rules.critical_percent = 21
	assert(ItemDurabilityService.is_critical(instance, armor))
	rules.critical_percent = threshold
	instance.durability_limit = 0
	instance.durability = 0
	assert(ItemDurabilityService.is_critical(instance, armor))
	assert(not ItemDurabilityService.is_critical(instance, ItemCatalog.get_item("sword")))
	assert(not ItemDurabilityService.is_critical(null, armor))
	assert(not ItemDurabilityService.is_critical(instance, null))
	for id in ["ring_wooden", "amulet_river_pebble", "burolom_drill"]:
		var item := ItemCatalog.get_item(id)
		var untracked := ItemInstance.create(id, item)
		assert(untracked.durability == 0 and not ItemDurabilityService.is_critical(untracked, item))
	var hero := HeroState.new(HeroCatalog.get_hero("volcha"))
	hero.item_instances[instance.instance_id] = instance
	hero.equipped_instance_ids["body"] = instance.instance_id
	assert(hero.critical_equipment().is_empty())
	hero.equipped_accessories["body"] = armor.item_id
	assert(_critical_slots(hero) == ["body"])
	hero.equipped_accessories["body"] = "armor_chain_shirt"
	assert(hero.critical_equipment().is_empty())
	hero.equipped_accessories["body"] = armor.item_id
	hero.equipped_instance_ids["body"] = "missing"
	assert(hero.critical_equipment().is_empty())
