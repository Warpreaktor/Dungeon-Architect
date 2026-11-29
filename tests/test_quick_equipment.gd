extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session() -> GameSession:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	return GameSession.start_for_party(dungeon, ["petushan", "volcha"])


func _run() -> void:
	for item_id in ItemCatalog.ids_by_category(ItemDefinition.Category.EQUIPMENT):
		var session := _session()
		var item := ItemCatalog.get_item(item_id)
		var slots := EquipmentSlotRules.matching_slots(item)
		assert(not slots.is_empty())
		assert(session._receive_item(item_id, 1) == 1)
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
	assert(full._receive_item("sword", 41) == 41)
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
	var two_handed := _session()
	assert(two_handed._receive_item("warhammer", 1) == 1)
	assert(two_handed._receive_item("shield", 1, [4]) == 1)
	var shield_index := two_handed.inventory_slot_ids().find("shield")
	assert(shield_index >= 0 and two_handed.preferred_equipment_slot(shield_index).is_empty())
	assert(not two_handed.equip_item("shield"))
	assert(two_handed.inventory_shield_durability(shield_index) == 4)
	await _test_double_click()
	print("Quick equipment: OK")
	quit()


func _click(slot: InventoryGridSlot, double: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = slot.size * 0.5
	event.pressed = true
	event.double_click = double
	slot._gui_input(event)
	event.pressed = false
	event.double_click = false
	slot._gui_input(event)


func _test_double_click() -> void:
	var session := _session()
	assert(session._receive_item("armor_chain_shirt", 1) == 1)
	assert(session._receive_item("armor_iron_cuirass", 2) == 2)
	var old_id := session.equipment_instance_id("body")
	var index := session.inventory_slot_ids().find("armor_iron_cuirass")
	var new_id := session.inventory_instance_id(index)
	var instance := session.item_instance(new_id)
	instance.rarity = ItemInstance.Rarity.MAGIC
	instance.modifiers["armor_bonus"] = 2
	var record := instance.to_dict()
	var view := load("res://scenes/inventory_view.tscn").instantiate() as InventoryView
	root.add_child(view)
	view.open_for(session)
	await process_frame
	var slot := view._bag_slots[index]
	_click(slot, false)
	assert(session.equipment_instance_id("body") == old_id)
	_click(slot, true)
	assert(session.equipment_instance_id("body") == new_id)
	assert(session.inventory_instance_id(index) == old_id)
	assert(session.item_instance(new_id).to_dict() == record)
	assert(view._selected_equipped_slot == "body")
	view._select_member(session.party[1])
	_click(slot, false)
	_click(slot, true)
	assert(session.equipment_instance_id("body", session.party[1]) == old_id)
	assert(session.equipment_instance_id("body", session.party[0]) == new_id)
	assert(session.inventory_slot_ids()[index].is_empty())
	view.queue_free()
	await process_frame
