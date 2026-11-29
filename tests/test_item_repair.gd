extends SceneTree

const Status = ItemDurabilityService.RepairStatus


func _initialize() -> void:
	_test_repair_policy()
	_test_lifetime()
	_test_magic_and_legacy()
	_test_session()
	print("Item repair: OK")
	quit()


func _test_repair_policy() -> void:
	var item := ItemCatalog.get_item("sword").duplicate() as ItemDefinition
	item.durability_profile = item.durability_profile.duplicate() as ItemDurabilityProfile
	var instance := ItemInstance.create("policy", item, 0)
	var before := instance.to_dict()
	item.durability_profile.repairable = false
	assert(ItemDurabilityService.repair_info(instance, item).status == Status.NOT_REPAIRABLE)
	item.durability_profile.repairable = true
	for loss in [0, -1]:
		item.durability_profile.repair_maximum_loss = loss
		assert(ItemDurabilityService.repair_info(instance, item).status == Status.INVALID_POLICY)
		assert(not ItemDurabilityService.can_repair(instance, item))
	item.durability_profile.repair_maximum_loss = 3
	var preview := ItemDurabilityService.repair_info(instance, item)
	assert(preview.status == Status.AVAILABLE and preview.target_maximum == preview.maximum - 3)
	assert(instance.to_dict() == before)
	assert(ItemDurabilityService.repair_info(instance, ItemCatalog.get_item("shield")).status == Status.NOT_FOUND)
	var ring := ItemInstance.create("ring", ItemCatalog.get_item("ring_wooden"))
	var instances := {"ring": ring, "wrong": instance}
	assert(ItemDurabilityService.repair_preview(instances, "ring").status == Status.NOT_TRACKED)
	for id in ["ring", "wrong", "missing", ""]:
		assert(ItemDurabilityService.repair(instances, id) == 0)
	assert(instance.to_dict() == before)


func _test_lifetime() -> void:
	for id in ["sword", "armor_iron_cuirass", "shield"]:
		var item := ItemCatalog.get_item(id)
		var instance := ItemInstance.create("repair", item)
		var other := ItemInstance.create("other", item)
		var instances := {"repair": instance, "other": other}
		var other_before := other.to_dict()
		var nominal := ItemDurabilityService.nominal_maximum(item, instance)
		var loss := item.durability_profile.repair_maximum_loss
		assert(ItemDurabilityService.repair_preview(instances, "repair").status == Status.FULL)
		assert(ItemDurabilityService.damage(instances, "repair", 1) == 1)
		var before := instance.to_dict()
		assert(ItemDurabilityService.repair_preview(instances, "repair").status == Status.NO_GAIN)
		assert(ItemDurabilityService.repair(instances, "repair") == 0 and instance.to_dict() == before)
		var count := 0
		while ItemDurabilityService.maximum(item, instance) > loss:
			var previous := ItemDurabilityService.maximum(item, instance)
			ItemDurabilityService.damage(instances, "repair", instance.durability)
			var broken := instance.to_dict()
			var preview := ItemDurabilityService.repair_preview(instances, "repair")
			assert(preview.status == Status.AVAILABLE and preview.target_maximum == previous - loss)
			assert(instance.to_dict() == broken)
			assert(ItemDurabilityService.repair(instances, "repair") == preview.restored)
			assert(instance.durability == previous - loss and instance.durability_limit == instance.durability)
			assert(ItemDurabilityService.repair(instances, "repair") == 0)
			instance = ItemInstance.from_dict(instance.to_dict())
			assert(instance != null and instance.durability_limit == previous - loss)
			instances["repair"] = instance
			count += 1
			assert(count <= nominal)
		ItemDurabilityService.damage(instances, "repair", instance.durability)
		before = instance.to_dict()
		assert(ItemDurabilityService.is_broken(instance, item))
		assert(ItemDurabilityService.repair_preview(instances, "repair").status == Status.EXHAUSTED)
		assert(ItemDurabilityService.repair(instances, "repair") == 0 and instance.to_dict() == before)
		assert(other.to_dict() == other_before)
		assert(ItemDurabilityService.nominal_maximum(item, instance) == nominal)


func _test_magic_and_legacy() -> void:
	var sword := ItemCatalog.get_item("sword")
	var template := ItemInstance.create("magic", sword)
	var options := {"quality_id": "masterwork", "rarity": ItemInstance.Rarity.RARE,
		"affix_ids": ["might", "keen"], "modifiers": {
			"strength_bonus": ItemMagicCatalog.affix("might").minimum_value,
			"accuracy_bonus_percent": ItemMagicCatalog.affix("keen").minimum_value}}
	var instance := template.configured_copy(options, true)
	assert(instance != null)
	var nominal := ItemDurabilityService.nominal_maximum(sword, instance)
	var instances := {"magic": instance}
	assert(ItemDurabilityService.damage(instances, "magic", nominal) == nominal)
	var before := instance.to_dict()
	var plan := ItemDurabilityService.repair_preview(instances, "magic")
	assert(plan.status == Status.AVAILABLE)
	assert(ItemDurabilityService.repair(instances, "magic") == plan.restored)
	before.durability = plan.target_maximum
	before.durability_limit = plan.target_maximum
	assert(instance.to_dict() == before)
	options.quality_id = "standard"
	var edited := instance.configured_copy(options)
	assert(edited != null and edited.durability_limit == instance.durability_limit)
	options.quality_id = "masterwork"
	edited = edited.configured_copy(options)
	assert(edited != null and edited.durability_limit == instance.durability_limit)
	var shield := ItemCatalog.get_item("shield")
	var nominal_shield := ItemDurabilityService.nominal_maximum(shield)
	var legacy := ItemInstance.create("legacy", shield, nominal_shield + 10)
	instances["legacy"] = legacy
	ItemDurabilityService.damage(instances, "legacy", legacy.durability)
	plan = ItemDurabilityService.repair_preview(instances, "legacy")
	assert(plan.maximum == nominal_shield + 10 and plan.target_maximum == nominal_shield - shield.durability_profile.repair_maximum_loss)
	assert(ItemDurabilityService.repair(instances, "legacy") == plan.restored)
	assert(ItemInstance.from_dict(legacy.to_dict()).to_dict() == legacy.to_dict())


func _test_session() -> void:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = "repair_floor"
	assert(map.place_entity("player_spawn", 2, 2))
	var other_map := DungeonMap.create_blank(8, 8)
	other_map.map_id = "repair_other"
	assert(other_map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(map, ["petushan", "volcha"])
	assert(session._receive_item("shield", 3, [2, 2, 2]) == 3)
	var primary_id := session.equipment_instance_id("off_hand", session.party[0])
	var bag_index := session.inventory_slot_ids().find("shield")
	var secondary_id := session.inventory_instance_id(bag_index)
	session.inventory_member = session.party[1]
	assert(session.transfer_inventory_item("bag", bag_index, "equipment", "off_hand"))
	assert(session.equipment_instance_id("off_hand", session.party[1]) == secondary_id)
	var spare_id := session.inventory_instance_id(session.inventory_slot_ids().find("shield"))
	var primary_before := session.item_instance(primary_id).to_dict()
	var spare_before := session.item_instance(spare_id).to_dict()
	var instance := session.item_instance(secondary_id)
	assert(session.damage_item_durability(secondary_id, instance.durability) > 0)
	var before := session.party_state_snapshot()
	assert(session.preview_item_repair("absent").status == Status.NOT_FOUND)
	assert(session.repair_item_durability("absent") == 0)
	assert(session.party_state_snapshot() == before)
	var plan := session.preview_item_repair(secondary_id)
	assert(plan.status == Status.AVAILABLE and session.party_state_snapshot() == before)
	assert(session.repair_item_durability(secondary_id) == plan.restored)
	assert(session.party[1].current_shield_durability("shield") == instance.durability)
	assert(session.item_instance(primary_id).to_dict() == primary_before)
	assert(session.item_instance(spare_id).to_dict() == spare_before)
	assert(session.hero.gold == int(before["active_heroes"][0]["gold"]))
	var repaired := instance.to_dict()
	assert(session.enter_map(other_map))
	var maps := {map.map_id: map, other_map.map_id: other_map}
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var loaded := GameSession.from_progress_snapshot(snapshot, maps)
	assert(loaded != null and loaded.item_instance(secondary_id).to_dict() == repaired)
	assert(loaded.enter_map(map))
	assert(loaded.item_instance(secondary_id).to_dict() == repaired)
	assert(loaded.repair_item_durability(secondary_id) == 0)
	assert(loaded.item_instance(primary_id).to_dict() == primary_before)
	assert(loaded.item_instance(spare_id).to_dict() == spare_before)
	var spare := loaded.item_instance(spare_id)
	assert(loaded.damage_item_durability(spare_id, spare.durability) > 0)
	plan = loaded.preview_item_repair(spare_id)
	assert(plan.status == Status.AVAILABLE)
	assert(loaded.repair_item_durability(spare_id) == plan.restored)
	assert(loaded.inventory_shield_durability(loaded.inventory_slot_ids().find("shield")) == spare.durability)
	assert(loaded.item_instance(primary_id).to_dict() == primary_before)
	assert(loaded.item_instance(secondary_id).to_dict() == repaired)
