extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _options(quality_id: String = "standard", tier: int = ItemInstance.Rarity.COMMON, affixes: Array = [], modifiers: Dictionary = {}) -> Dictionary:
	return {"quality_id": quality_id, "rarity": tier, "affix_ids": affixes, "modifiers": modifiers}


func _select_catalog(dialog: DeveloperInventoryDialog, item_id: String) -> void:
	for index in dialog._catalog.item_count:
		if dialog._catalog.get_item_metadata(index) == item_id:
			dialog._on_item_selected(index)
			return
	assert(false, item_id)


func _run() -> void:
	var previous_mode := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(map, ["volcha", "burolom"], false, null, true)
	assert(session != null)
	var dialog := DeveloperInventoryDialog.new()
	root.add_child(dialog)
	dialog.open_for(session)
	await process_frame
	dialog._on_hero_selected(1)
	var sword := ItemCatalog.get_item("sword")
	var base_damage := sword.weapon_damage
	var bag_before := session.inventory_slot_ids()
	var member_before := CharacterStats.hero_values(session.party[1])
	_select_catalog(dialog, "sword")
	dialog._select_metadata(dialog._quality_selector, "masterwork")
	dialog._select_metadata(dialog._rarity_selector, ItemInstance.Rarity.RARE)
	dialog._on_rarity_selected(dialog._rarity_selector.selected)
	assert(dialog._add_button.disabled and dialog._create_equip_button.disabled)
	assert(dialog._roll_button.visible and not dialog._roll_button.disabled)
	var gameplay_rng := session.trap_random.state
	dialog._roll_properties()
	assert(session.trap_random.state == gameplay_rng)
	var options := dialog._magic_options(sword)
	assert(not options.is_empty())
	var draft := dialog._draft_instance()
	assert(draft.affix_ids.size() >= ItemMagicCatalog.rarity(draft.rarity).minimum_affixes)
	assert(dialog._item_description.text == sword.get_description(draft))
	assert(not dialog._add_button.disabled and not dialog._create_equip_button.disabled)
	assert(session.inventory_slot_ids() == bag_before and CharacterStats.hero_values(session.party[1]) == member_before)
	dialog._add_item()
	var first_id := str(dialog._selected_location()["instance_id"])
	var first := session.item_instance(first_id)
	assert(first != null and first.rarity == ItemInstance.Rarity.RARE and first.quality_id == "masterwork")
	assert(first.modifiers == options["modifiers"])
	assert(dialog._apply_button.visible and not dialog._add_button.visible)
	var before := first.to_dict()
	dialog._select_metadata(dialog._quality_selector, "sturdy")
	dialog._refresh_draft_preview()
	assert(first.to_dict() == before)
	assert(dialog._item_description.text == sword.get_description(dialog._draft_instance()))
	dialog._apply_properties()
	assert(first.instance_id == first_id and first.quality_id == "sturdy" and first.modifiers == before["modifiers"])
	assert(sword.weapon_damage == base_damage)
	var first_saved := first.to_dict()
	dialog._new_template()
	dialog._create_and_equip()
	var second_id := session.equipment_instance_id("main_hand")
	assert(not second_id.is_empty() and second_id != first_id)
	assert(first.to_dict() == first_saved and session.equipment_instance_id("main_hand", session.party[0]) != second_id)
	var second := session.item_instance(second_id)
	var old_stats := CharacterStats.hero_values(session.party[1])
	dialog._select_metadata(dialog._quality_selector, "masterwork")
	dialog._refresh_draft_preview()
	dialog._apply_properties()
	assert(second.quality_id == "masterwork")
	assert(CharacterStats.hero_values(session.party[1])["melee_attack"] >= old_stats["melee_attack"])
	assert(first.to_dict() == first_saved)
	assert(dialog._selected_location()["instance_id"] == second_id)
	_select_catalog(dialog, "potion")
	dialog._quantity.value = 3
	assert(dialog._quality_selector.disabled and dialog._rarity_selector.disabled and not dialog._create_equip_button.visible)
	dialog._add_item()
	assert(session.inventory_slot_quantity(session.inventory_slot_ids().find("potion")) == 3)
	var shield_id := session.developer_create_equipment("shield", _options("masterwork", ItemInstance.Rarity.MAGIC, ["guard"], {"defense_bonus": 1}), true)
	assert(not shield_id.is_empty())
	var shield := session.item_instance(shield_id)
	assert(shield.durability == maxi(shield.stat("max_durability"), shield.stat("defense_bonus")))
	shield.durability = 2
	shield.unique_id = "preserved"
	session.developer_refresh_shield(shield_id)
	dialog._refresh_locations(shield_id)
	assert(dialog._rarity_selector.is_item_disabled(ItemInstance.Rarity.RARE))
	assert(dialog._affix_controls.has("guard") and not dialog._affix_controls.has("edge"))
	var guard: Dictionary = dialog._affix_controls["guard"]
	(guard["value"] as SpinBox).value = 2
	assert(shield.modifiers["defense_bonus"] == 1)
	dialog._apply_properties()
	assert(shield.modifiers["defense_bonus"] == 2 and shield.durability == 2 and shield.unique_id == "preserved")
	assert(session.party[1].current_shield_durability("shield") == 2)
	var saved := shield.to_dict()
	assert(not session.developer_update_equipment(shield_id, _options("standard", ItemInstance.Rarity.MAGIC, ["edge"], {"weapon_damage": 2})))
	assert(shield.to_dict() == saved)
	var before_invalid := session.party_state_snapshot()
	assert(session.developer_create_equipment("sword", _options("standard", ItemInstance.Rarity.RARE), false).is_empty())
	assert(session.party_state_snapshot() == before_invalid)
	assert(session.developer_add_item("dagger", session.inventory_slot_ids().count("")).get("received") > 0)
	assert(session.inventory_slot_ids().count("") == 0)
	var helmet := ""
	for id in ItemCatalog.list_ids():
		var item := ItemCatalog.get_item(id)
		if item.equipment_slot == ItemDefinition.EquipmentSlot.HEAD:
			helmet = id
			break
	assert(not helmet.is_empty())
	assert(session.equipment_item_id("head").is_empty())
	var helmet_id := session.developer_create_equipment(helmet, _options(), true)
	assert(not helmet_id.is_empty() and session.equipment_instance_id("head") == helmet_id)
	var full_snapshot := session.party_state_snapshot()
	assert(session.developer_create_equipment("sword", _options(), true).is_empty())
	assert(session.developer_create_equipment("greatsword", _options(), true).is_empty())
	assert(session.party_state_snapshot() == full_snapshot)
	dialog._on_hero_selected(0)
	assert(not session.developer_update_equipment(shield_id, _options()))
	assert(shield.to_dict() == saved)
	dialog.hide()
	dialog.queue_free()
	var restored := GameSession.start_for_party(map, ["volcha", "burolom"], false, null, true)
	assert(restored.restore_party_state(session.party_state_snapshot()))
	assert(restored.item_instance(shield_id).to_dict() == saved)
	assert(restored.item_instance(first_id).to_dict() == first_saved)
	DeveloperMode.set_enabled(previous_mode)
	print("Workshop constructor: draft, weighted rolls, instance editing, shield durability, stacks, full bag and snapshot OK")
	quit()
