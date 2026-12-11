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
		assert(not member.equip_item(ItemCatalog.get_item("sword")))
		assert(not member.equip_item(ItemCatalog.get_item("shield")))
		assert(member.equipped_weapon_id.is_empty() and member.equipped_shield_id.is_empty())
		assert(not member.unequip_item(member.personal_armament.definition.armament_id))

	var session := GameSession.start_for_party(_map(), ["volcha"], false, null, true)
	assert(session != null)
	assert(session._receive_item("sword", 1) == 1)
	assert(session._receive_item("shield", 1) == 1)
	assert(session._receive_item("helmet_leather", 1) == 1)
	assert(session.equipment_item_id("head") == "helmet_leather")
	assert(session.equipment_item_id("main_hand").is_empty())
	assert(session.equipment_item_id("off_hand").is_empty())
	assert(session.inventory_slot_ids().has("sword"))
	assert(session.inventory_slot_ids().has("shield"))
	for item_id in ["sword", "shield"]:
		var bag_index := session.inventory_slot_ids().find(item_id)
		assert(bag_index >= 0)
		assert(session.preferred_equipment_slot(bag_index).is_empty())
		assert(not session.equip_item(item_id))
		for target in ["main_hand", "off_hand"]:
			assert(not session.can_transfer_inventory_item("bag", bag_index, "equipment", target))
			assert(not session.transfer_inventory_item("bag", bag_index, "equipment", target))
	assert(not session.unequip_equipment_slot("main_hand"))
	assert(not session.unequip_equipment_slot("off_hand"))
	assert(not session._can_equip_layout({"main_hand": "sword", "off_hand": ""}))
	assert(not session._can_equip_layout({"main_hand": "", "off_hand": "shield"}))
	var developer_was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	assert(session._planned_developer_creation(ItemCatalog.get_item("sword"), 1, "equipment", "main_hand").is_empty())
	assert(session._planned_developer_creation(ItemCatalog.get_item("shield"), 1, "equipment", "off_hand").is_empty())
	DeveloperMode.set_enabled(developer_was_enabled)
	assert(not session.can_transfer_inventory_item("equipment", "head", "equipment", "main_hand"))
	assert(session.unequip_equipment_slot("head"))
	assert(session.inventory_slot_ids().has("helmet_leather"))
	assert(session.equipment_item_id("head").is_empty())
	assert(session.equip_item("helmet_leather"))
	assert(session.equipment_item_id("head") == "helmet_leather")

	var view := (load("res://scenes/inventory_view.tscn") as PackedScene).instantiate() as InventoryView
	root.add_child(view)
	await process_frame
	view.open_for(session)
	assert(view._mannequin.slots.has("main_hand"))
	assert(not view._mannequin.slots.has("off_hand"))
	assert(not EquipmentSlotRules.SLOT_IDS.has("off_hand"))
	assert(view._mannequin.slots["main_hand"]._icon.texture == session.hero.personal_armament.definition.icon)
	view._select_equipped("main_hand")
	assert(view._selected_equipped_slot == "main_hand")
	assert(view._item_name.text == session.hero.personal_armament.definition.display_name)
	assert(not view._equip_button.visible and not view._unequip_button.visible)
	view.queue_free()

	var old := GameSession.start_for_party(_map(), ["volcha"])
	assert(old != null)
	assert(old._receive_item("sword", 1) == 1)
	assert(old._receive_item("shield", 1) == 1)
	var old_count := old.carried_items.duplicate(true)
	for slot_id in ["main_hand", "off_hand"]:
		var item_id: String = "sword" if slot_id == "main_hand" else "shield"
		var index: int = old.inventory_slot_ids().find(item_id)
		assert(index >= 0)
		old.hero.equipped_instance_ids[slot_id] = old.inventory_instance_id(index)
		old._inventory_order[index] = ""
		old._bag_quantities[index] = 0
		old._bag_instance_ids[index] = ""
		if slot_id == "main_hand":
			old.hero.equipped_weapon_id = item_id
		else:
			old.hero.equipped_shield_id = item_id
	var legacy_snapshot := old.party_state_snapshot()
	var restored := GameSession.new()
	assert(restored.restore_party_state(legacy_snapshot))
	assert(restored.carried_items == old_count)
	assert(restored.hero.equipped_weapon_id.is_empty() and restored.hero.equipped_shield_id.is_empty())
	assert(restored.hero.equipped_instance_ids.is_empty())
	assert(restored.inventory_slot_ids().has("sword") and restored.inventory_slot_ids().has("shield"))
	for item_id in ["sword", "shield"]:
		var index: int = restored.inventory_slot_ids().find(item_id)
		assert(restored.item_instance(restored.inventory_instance_id(index)).item_id == item_id)
	assert(legacy_snapshot["active_heroes"][0]["equipped_weapon_id"] == "sword")
	assert(legacy_snapshot["active_heroes"][0]["equipped_shield_id"] == "shield")
	assert(restored.hero.personal_armament.definition == HeroCatalog.get_hero("volcha").personal_armament)
	print("DA-4.27.5: personal armament slot, blocked equipment paths, armor and legacy migration OK")
	quit()
