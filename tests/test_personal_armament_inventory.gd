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
	assert(session._receive_item("sword", 1) == 1)
	assert(session._receive_item("shield", 1) == 1)
	assert(session._receive_item("helmet_leather", 1) == 1)
	assert(session.equipment_item_id("head") == "helmet_leather")
	assert(session.equipment_item_id("main_hand").is_empty())
	assert(session.equipment_item_id("off_hand").is_empty())
	assert(session.inventory_slot_ids().has("sword"))
	assert(session.inventory_slot_ids().has("shield"))
	var armament_before := session.hero.personal_armament.to_snapshot()
	var before_rejected := session.party_state_snapshot()
	for item_id in ["sword", "shield"]:
		var bag_index := session.inventory_slot_ids().find(item_id)
		assert(bag_index >= 0)
		assert(session.preferred_equipment_slot(bag_index).is_empty())
		assert(not session.equip_item(item_id))
		for target in EquipmentSlotRules.SLOT_IDS + ["main_hand", "off_hand"]:
			assert(not session.can_transfer_inventory_item("bag", bag_index, "equipment", target))
			assert(not session.transfer_inventory_item("bag", bag_index, "equipment", target))
			assert(not session.execute(GameAction.transfer_item("bag", bag_index, "equipment", target)).accepted)
		assert(session.party_state_snapshot() == before_rejected)
	assert(not session.unequip_equipment_slot("main_hand"))
	assert(not session.unequip_equipment_slot("off_hand"))
	assert(not session._can_equip_layout({"main_hand": "sword", "off_hand": ""}))
	assert(not session._can_equip_layout({"main_hand": "", "off_hand": "shield"}))
	var developer_was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	for item_id in ["sword", "shield"]:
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
	view._on_bag_slot_activated(session.inventory_slot_ids().find("sword"))
	assert(not view._selected_armament and view._armament_upgrades.get_child_count() == 0)
	assert(session.hero.personal_armament.to_snapshot() == armament_before)
	view.queue_free()

	var old := GameSession.start_for_party(_map(), ["varg"])
	assert(old != null)
	assert(old._receive_item("sword", 1) == 1)
	assert(old._receive_item("shield", 1) == 1)
	var old_count := old.carried_items.duplicate(true)
	var legacy_snapshot := old.party_state_snapshot()
	var saved_hero: Dictionary = legacy_snapshot["active_heroes"][0]
	for slot_id in ["main_hand", "off_hand"]:
		var item_id: String = "sword" if slot_id == "main_hand" else "shield"
		var index: int = old.inventory_slot_ids().find(item_id)
		assert(index >= 0)
		saved_hero["equipped_instance_ids"][slot_id] = old.inventory_instance_id(index)
		legacy_snapshot["inventory_slots"][index] = ""
		legacy_snapshot["bag_quantities"][index] = 0
		legacy_snapshot["bag_instance_ids"][index] = ""
		var key: String = "equipped_weapon_id" if slot_id == "main_hand" else "equipped_shield_id"
		saved_hero[key] = item_id
	var restored := GameSession.new()
	assert(restored.restore_party_state(legacy_snapshot))
	assert(restored.carried_items == old_count)
	assert(restored.equipment_item_id("main_hand").is_empty() and restored.equipment_item_id("off_hand").is_empty())
	assert(restored.hero.equipped_instance_ids.is_empty())
	assert(restored.inventory_slot_ids().has("sword") and restored.inventory_slot_ids().has("shield"))
	for item_id in ["sword", "shield"]:
		var index: int = restored.inventory_slot_ids().find(item_id)
		assert(restored.item_instance(restored.inventory_instance_id(index)).item_id == item_id)
	assert(legacy_snapshot["active_heroes"][0]["equipped_weapon_id"] == "sword")
	assert(legacy_snapshot["active_heroes"][0]["equipped_shield_id"] == "shield")
	assert(restored.hero.personal_armament.definition == HeroCatalog.get_hero("varg").personal_armament)
	print("DA-4.27.5: personal armament slot, blocked equipment paths, armor and legacy migration OK")
	quit()
