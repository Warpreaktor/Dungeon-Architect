extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session() -> GameSession:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	return GameSession.start_for_party(dungeon, ["greb", "varg"])


func _run() -> void:
	for item_id in ItemCatalog.ids_by_category(ItemDefinition.Category.EQUIPMENT):
		var session := _session()
		var item := ItemCatalog.get_item(item_id)
		var slots := EquipmentSlotRules.matching_slots(item)
		assert(session._receive_item(item_id, 1) == 1)
		if item.equipment_slot in [ItemDefinition.EquipmentSlot.WEAPON, ItemDefinition.EquipmentSlot.SHIELD]:
			assert(slots.is_empty())
			var index := session.inventory_slot_ids().find(item_id)
			assert(index >= 0)
			assert(session.preferred_equipment_slot(index).is_empty())
			assert(not session.equip_item(item_id))
			continue
		assert(not slots.is_empty())
		assert(session.equipment_item_id(slots[0]) == item_id)
		assert(session.inventory_slot_ids().find(item_id) == -1)
		var id := session.equipment_instance_id(slots[0])
		assert(session.item_instance(id).item_id == item_id)
		assert(session.unequip_equipment_slot(slots[0]))
		var index := session.inventory_slot_ids().find(item_id)
		assert(session.inventory_instance_id(index) == id)
		assert(session.preferred_equipment_slot(index) == slots[0])
		assert(session.equip_item(item_id))
		assert(session.equipment_instance_id(slots[0]) == id)
	var full := _session()
	var fill_count := full.inventory_slot_ids().size() + 1
	assert(full._receive_item("helmet_leather", fill_count) == fill_count)
	assert(full._receive_item("armor_chain_shirt", 1) == 1)
	assert(full.equipment_item_id("body") == "armor_chain_shirt")
	assert(full._receive_item("armor_iron_cuirass", 1) == 0)
	full._append_ground_loot(full.player_pos, [{"item_id": "ring_copper_wire", "quantity": 3}])
	var container := full.ground_container_at(full.player_pos)
	var ground_id: String = container["id"]
	var records: Array = container["loot"][1]["instances"]
	assert(full.take_ground_loot(ground_id, 1) == 1)
	assert(full.equipment_instance_id("ring_left") == records[0]["instance_id"])
	assert(full.take_ground_loot(ground_id, 1) == 1)
	assert(full.equipment_instance_id("ring_right") == records[1]["instance_id"])
	assert(not full.can_take_ground_loot(ground_id, 1))
	assert(full.inventory_slot_ids().find("") == -1)
	print("Quick equipment: OK")
	quit()
