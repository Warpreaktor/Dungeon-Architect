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
	for item_id in ItemCatalog.RETIRED_ITEM_IDS:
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
	for item_id in ItemCatalog.RETIRED_ITEM_IDS:
		assert(session.developer_add_item(item_id).is_empty())
		assert(session.developer_create_equipment(item_id, {}).is_empty())
		assert(session.developer_create_equipment(item_id, {}, true).is_empty())
		var empty_slot := session.inventory_slot_ids().find("")
		assert(empty_slot >= 0)
		assert(not session.developer_can_create_at(item_id, {}, 1, "bag", empty_slot))
		assert(session.developer_create_at(item_id, {}, 1, "bag", empty_slot).is_empty())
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

	var view := (load("res://scenes/ui/inventory/inventory_view.tscn") as PackedScene).instantiate() as InventoryView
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


func _test_legacy_floor() -> void:
	var first := _map()
	var second := _map()
	var session := GameSession.start_for_party(first, ["varg", "luma"])
	var fallen := session.party[1]
	assert(fallen.personal_armament.set_upgrade_level("reinforcement", 1))
	var armament := fallen.personal_armament.to_snapshot()
	fallen.health = 0
	assert(session.record_casualties() == [fallen])
	assert(session.add_party_member("luma"))
	assert(session.party[1].personal_armament.upgrade_levels.is_empty())
	assert(session.party[1].instance_id != fallen.instance_id)
	assert(session.enter_map(second))
	var snapshot := session.progress_snapshot()
	snapshot.version = ProgressSnapshotCodec.MERCHANT_FORMAT_VERSION
	var floor: Dictionary = snapshot.floors[first.map_id]
	floor.ground_loot = [
		{"id": "ground_1", "x": 3, "y": 3, "loot": [{"item_id": "sword", "quantity": 1}, {"item_id": "gold", "quantity": 7}]},
		{"id": "ground_2", "x": 4, "y": 3, "loot": [{"item_id": "shield", "quantity": 1}], "hero_id": "luma", "fallen_instance_id": fallen.instance_id}
	]
	floor.ground_loot[1].x = 2
	floor.ground_loot[1].y = 2
	snapshot.ground_loot_counter = 2
	snapshot.party.fallen_locations[0].equipment_at_death["off_hand"] = "shield"
	snapshot.party.fallen_locations[0]["shield_durabilities_at_death"] = {"shield": 1}
	var original := snapshot.duplicate(true)
	var maps := {first.map_id: first, second.map_id: second}
	var restored := GameSession.from_progress_snapshot(snapshot, maps)
	assert(restored != null and snapshot == original)
	assert(restored.fallen_heroes[0].personal_armament.to_snapshot() == armament)
	assert(restored.party[1].personal_armament.upgrade_levels.is_empty())
	assert(restored.enter_map(first))
	assert(restored.ground_container_by_id("ground_1").loot == [{"item_id": "gold", "quantity": 7}])
	assert(restored.ground_container_by_id("ground_2").is_empty())
	var migrated := restored.progress_snapshot()
	assert(not migrated.party.fallen_locations[0].has("shield_durabilities_at_death"))
	assert(migrated.party.fallen_locations[0].equipment_at_death.is_empty())
	assert(GameSession.from_progress_snapshot(migrated, maps) != null)


func _test_legacy_battle() -> void:
	var dungeon := _map()
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var session := GameSession.start_for(dungeon, "varg")
	assert(session._receive_item("helmet_leather", 1) == 1)
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.has_pending_encounter())
	var encoded := BattleCheckpoint.encode(session.active_combat)
	var checkpoint: Dictionary = JSON.to_native(encoded, false)
	var entry: Dictionary = checkpoint.actors.hero
	var legacy: Dictionary = entry.hero_items[0].duplicate(true)
	legacy.item_id = "sword"
	legacy.instance_id = "item_999"
	entry.hero_items.append(legacy)
	entry.wear[legacy.instance_id] = 1
	var restored := BattleCheckpoint.restore(JSON.from_native(checkpoint), session)
	assert(restored != null)
	assert(BattleCheckpoint.encode(restored) == encoded)

	entry["monster_items"] = []
	var state: Dictionary = checkpoint.state
	var event := {"type": "attack", "shield_blocked": 3, "shield_wear": 2, "shield_durability_after": 0, "shield_durability_max": 2, "shield_broken": "shield", "hp_damage": 1}
	state.events.append(event.duplicate())
	state.last_phase_events.append(event.duplicate())
	checkpoint.raid_event_cursor = state.events.size()
	var old_events := BattleCheckpoint.restore(JSON.from_native(checkpoint), session)
	assert(old_events != null and old_events.raid_event_cursor == checkpoint.raid_event_cursor)
	for events in [old_events.battle_state.events, old_events.battle_state.last_phase_events]:
		var migrated: Dictionary = events.back()
		assert(BattleImpactProfile.block_damage(migrated) == event.shield_blocked)
		assert(migrated.hp_damage == event.hp_damage)
		for key in event:
			if key.begins_with("shield_"):
				assert(not migrated.has(key))
	assert(not JSON.to_native(BattleCheckpoint.encode(old_events), false).actors.hero.has("monster_items"))
