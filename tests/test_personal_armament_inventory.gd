extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _map() -> DungeonMap:
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	return dungeon


func _run() -> void:
	for hero_id in HeroCatalog.list_ids():
		var member := HeroState.new(HeroCatalog.get_hero(hero_id))
		assert(member.personal_armament != null)
		for method in ["equip_item", "unequip_item", "equip_weapon", "equip_shield", "register_shield", "consume_shield_block", "current_shield_durability"]:
			assert(not member.has_method(method))
		for key in ["equipped_weapon_id", "equipped_shield_id", "shield_durabilities", "last_shield_broken"]:
			assert(not member.to_snapshot().has(key))


	var session := GameSession.start_for_party(_map(), ["varg"], false, null, true)
	assert(session != null)
	assert(session._receive_item("potion_health_small", 1) == 1)
	assert(session._receive_item("helmet_leather", 1) == 1)
	assert(session.equipment_item_id("head") == "helmet_leather")
	assert(session.equipment_item_id("main_hand").is_empty())
	assert(session.equipment_item_id("off_hand").is_empty())
	var armament_before := session.hero.personal_armament.to_snapshot()
	var before_rejected := session.party_state_snapshot()
	for item_id in ItemCatalog.RETIRED_ARMAMENT_IDS:
		assert(not ItemCatalog.has(item_id) and not ItemCatalog.all_ids().has(item_id))
		assert(session._receive_item(item_id, 1) == 0)
		assert(not session.inventory_slot_ids().has(item_id))
		assert(not session.equip_item(item_id))
		assert(session.party_state_snapshot() == before_rejected)
	assert(not session.unequip_equipment_slot("main_hand"))
	assert(not session.unequip_equipment_slot("off_hand"))
	assert(not session._can_equip_layout({"main_hand": "sword", "off_hand": ""}))
	assert(not session._can_equip_layout({"main_hand": "", "off_hand": "shield"}))
	var developer_was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	for item_id in ItemCatalog.RETIRED_ARMAMENT_IDS:
		assert(session.developer_equipment_destination(ItemCatalog.get_item(item_id)).is_empty())
		for target in EquipmentSlotRules.SLOT_IDS + ["main_hand", "off_hand"]:
			assert(not session.developer_can_create_at(item_id, {}, 1, "equipment", target))
			assert(session.developer_create_at(item_id, {}, 1, "equipment", target).is_empty())
	assert(session.party_state_snapshot() == before_rejected)
	DeveloperMode.set_enabled(developer_was_enabled)
	assert(not session.can_transfer_inventory_item("equipment", "head", "equipment", "main_hand"))
	assert(session.unequip_equipment_slot("head"))
	assert(session.inventory_slot_ids().has("helmet_leather"))
	assert(session.equipment_item_id("head").is_empty())
	assert(session.equip_item("helmet_leather"))
	assert(session.equipment_item_id("head") == "helmet_leather")
	assert(session.hero.personal_armament.to_snapshot() == armament_before)
	for slot_id in ["main_hand", "off_hand"]:
		assert(not EquipmentSlotRules.is_slot(slot_id))
		assert(not EquipmentSlotRules.LABELS.has(slot_id) and not EquipmentSlotRules.SYMBOLS.has(slot_id))
		assert(session.equipment_instance_id(slot_id).is_empty())

	var view := (load("res://scenes/inventory_view.tscn") as PackedScene).instantiate() as InventoryView
	root.add_child(view)
	await process_frame
	view.open_for(session)
	assert(view._mannequin.slots.size() == EquipmentSlotRules.SLOT_IDS.size())
	for slot_id in view._mannequin.slots:
		assert(EquipmentSlotRules.is_slot(slot_id))
	var armament_control: PersonalArmamentControl = view._mannequin.armament_control
	assert(armament_control.icon == session.hero.personal_armament.definition.icon)
	await process_frame
	var point := armament_control.get_global_rect().get_center()
	assert(view._source_at(point).is_empty() and view._target_at(point).is_empty())
	armament_control.pressed.emit()
	assert(view._selected_armament and view._selected_equipped_slot.is_empty())
	assert(view._selected_instance_id.is_empty() and view._selected_item_id.is_empty())
	assert(view._item_tooltip.visible and not view._item_name.text.is_empty())
	assert(not view._equip_button.visible and not view._unequip_button.visible and not view._repair_button.visible)
	view._refresh_contents()
	assert(view._selected_armament and view._item_tooltip.visible)
	view._hide_item_tooltip()
	view._refresh_contents()
	assert(not view._item_tooltip.visible)
	view._on_bag_slot_activated(session.inventory_slot_ids().find("potion_health_small"))
	assert(not view._selected_armament and view._armament_upgrades.get_child_count() == 0)
	assert(session.hero.personal_armament.to_snapshot() == armament_before)
	view.queue_free()

	var old := GameSession.start_for_party(_map(), ["varg"])
	assert(old != null and old._receive_item("helmet_leather", 1) == 1)
	var expected := old.party_state_snapshot()
	var legacy_snapshot := expected.duplicate(true)
	var saved_hero: Dictionary = legacy_snapshot["active_heroes"][0]
	var index: int = legacy_snapshot.inventory_slots.find("")
	assert(index >= 0)
	legacy_snapshot.carried_items["sword"] = 1
	legacy_snapshot.carried_items["shield"] = 1
	legacy_snapshot.inventory_slots[index] = "sword"
	legacy_snapshot.bag_quantities[index] = 1
	for item_id in ["sword", "shield"]:
		legacy_snapshot.next_item_instance_number += 1
		var id := "item_%d" % legacy_snapshot.next_item_instance_number
		var record: Dictionary = expected.item_instances[0].duplicate(true)
		record.item_id = item_id
		record.instance_id = id
		legacy_snapshot.item_instances.append(record)
		if item_id == "sword":
			legacy_snapshot.bag_instance_ids[index] = id
		else:
			saved_hero.equipped_instance_ids["off_hand"] = id
			saved_hero.equipped_shield_id = item_id
	var original := legacy_snapshot.duplicate(true)
	var restored := GameSession.new()
	assert(restored.restore_party_state(legacy_snapshot))
	assert(restored.carried_items == old.carried_items)
	assert(restored.inventory_slot_ids() == old.inventory_slot_ids())
	assert(restored.equipment_item_id("head") == old.equipment_item_id("head"))
	assert(restored.hero.personal_armament.to_snapshot() == old.hero.personal_armament.to_snapshot())
	assert(legacy_snapshot == original)
	_test_legacy_floor()
	_test_legacy_battle()
	print("DA-4.27.5: personal armament slot, blocked equipment paths, armor and legacy migration OK")
	quit()
