extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _session() -> GameSession:
	var map := DungeonMap.create_blank(8, 8)
	assert(map.place_entity("player_spawn", 2, 2))
	return GameSession.start_for_party(map, ["volcha", "burolom"], false, null, true)


func _options() -> Dictionary:
	return {"quality_id": ItemMagicCatalog.RULES.default_quality_id, "rarity": ItemInstance.Rarity.COMMON, "affix_ids": [], "modifiers": {}}


func _catalog_index(dialog: DeveloperInventoryDialog, id: String) -> int:
	for index in dialog._catalog.item_count:
		if dialog._catalog.get_item_metadata(index) == id:
			return index
	assert(false, id)
	return -1


func _run() -> void:
	var was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var session := _session()
	var dialog := DeveloperInventoryDialog.new()
	root.add_child(dialog)
	dialog.open_for(session)
	await process_frame
	await process_frame
	dialog._on_hero_selected(1)
	var other_member := session.party[0].equipped_instance_ids.duplicate(true)
	var sword_index := _catalog_index(dialog, "sword")
	dialog._on_item_selected(sword_index)
	dialog._select_metadata(dialog._quality_selector, "masterwork")
	dialog._select_metadata(dialog._rarity_selector, ItemInstance.Rarity.RARE)
	dialog._on_rarity_selected(dialog._rarity_selector.selected)
	dialog._roll_properties()
	var payload := dialog._catalog_payload(sword_index)
	assert(not payload.is_empty())
	var data := {"kind": "catalog", "slot": payload}
	var destination := session.inventory_slot_ids().find("")
	var bag_slot := dialog._bag_slots[destination]
	var head: EquipmentSlotControl = dialog._mannequin.slots["head"]
	var hand: EquipmentSlotControl = dialog._mannequin.slots["main_hand"]
	var before := session.party_state_snapshot()
	dialog._update_drag_highlights(data)
	assert(bag_slot._drag_drop_state == 1 and hand._drag_drop_state == 1 and head._drag_drop_state == 0)
	assert(not head._can_drop_data(Vector2.ZERO, data))
	dialog._transfer_item("catalog", payload, "equipment", "head")
	assert(session.party_state_snapshot() == before)
	assert(bag_slot._can_drop_data(Vector2.ZERO, data))
	bag_slot._drop_data(Vector2.ZERO, data)
	var first_id := session.inventory_instance_id(destination)
	var first := session.item_instance(first_id)
	assert(first != null and first.quality_id == "masterwork" and first.rarity == ItemInstance.Rarity.RARE)
	assert(first.modifiers == payload["options"]["modifiers"])
	assert(dialog._catalog_payload(sword_index) == payload)
	assert(hand._can_drop_data(Vector2.ZERO, data))
	hand._drop_data(Vector2.ZERO, data)
	var second_id := session.equipment_instance_id("main_hand")
	assert(second_id != first_id and session.item_instance(second_id).modifiers == first.modifiers)
	dialog._double_click_bag(destination)
	assert(session.equipment_instance_id("main_hand") == first_id)
	assert(session.inventory_instance_id(destination) == second_id)
	var free := session.inventory_slot_ids().find("")
	dialog._transfer_item("bag", destination, "bag", free)
	assert(session.inventory_instance_id(free) == second_id)
	dialog._transfer_item("equipment", "main_hand", "bag", free)
	assert(session.inventory_instance_id(free) == first_id and session.equipment_instance_id("main_hand") == second_id)
	var ring_id := ""
	for id in ItemCatalog.all_ids():
		if EquipmentSlotRules.accepts("ring_left", ItemCatalog.get_item(id)):
			ring_id = id
			break
	assert(not ring_id.is_empty())
	var ring_index := _catalog_index(dialog, ring_id)
	dialog._double_click_catalog(ring_index)
	dialog._double_click_catalog(ring_index)
	var left := session.equipment_instance_id("ring_left")
	var right := session.equipment_instance_id("ring_right")
	assert(not left.is_empty() and not right.is_empty() and left != right)
	dialog._transfer_item("equipment", "ring_left", "equipment", "ring_right")
	assert(session.equipment_instance_id("ring_left") == right and session.equipment_instance_id("ring_right") == left)
	var potion_index := _catalog_index(dialog, "potion")
	dialog._on_item_selected(potion_index)
	var potion := ItemCatalog.get_item("potion")
	dialog._quantity.value = potion.stack_limit() + 2
	var target := session.inventory_slot_ids().find("")
	var potion_payload := dialog._catalog_payload(potion_index)
	dialog._transfer_item("catalog", potion_payload, "bag", target)
	assert(session.inventory_slot_quantity(target) == potion.stack_limit())
	assert(session.carried_items["potion"] >= potion.stack_limit() + 2)
	var shield_result := session.developer_create_at("shield", _options(), 1, "equipment", "off_hand")
	assert(not shield_result.is_empty())
	var shield_id := str(shield_result["instance_id"])
	var shield := session.item_instance(shield_id)
	shield.durability = 2
	session.developer_refresh_shield(shield_id)
	var old_weapon := session.equipment_instance_id("main_hand")
	var empty_count := session.inventory_slot_ids().count("")
	assert(empty_count > 2)
	assert(session.developer_add_item("dagger", empty_count - 1).get("received") == empty_count - 1)
	before = session.party_state_snapshot()
	assert(not session.developer_can_create_at("greatsword", _options(), 1, "equipment", "main_hand"))
	assert(session.developer_create_at("greatsword", _options(), 1, "equipment", "main_hand").is_empty())
	assert(session.party_state_snapshot() == before)
	assert(session.developer_remove_bag_slot(session.inventory_slot_ids().find("dagger")))
	assert(session.developer_remove_bag_slot(session.inventory_slot_ids().find("dagger")))
	assert(session.developer_remove_bag_slot(session.inventory_slot_ids().find("dagger")))
	assert(not session.developer_create_at("greatsword", _options(), 1, "equipment", "main_hand").is_empty())
	assert(session.equipment_item_id("off_hand").is_empty())
	assert(session._bag_instance_ids.has(old_weapon) and session._bag_instance_ids.has(shield_id))
	assert(shield.durability == 2)
	assert(session.party[0].equipped_instance_ids == other_member)
	var displaced := session.inventory_slot_ids().find("potion")
	var count_before := int(session.carried_items["potion"])
	assert(not session.developer_create_at("dagger", _options(), 1, "bag", displaced).is_empty())
	assert(session.inventory_slot_ids()[displaced] == "dagger" and session.carried_items["potion"] == count_before)
	assert(session.developer_add_item("dagger", session.inventory_slot_ids().count("")).get("received") > 0)
	assert(session.inventory_slot_ids().count("") == 0)
	before = session.party_state_snapshot()
	assert(not session.developer_can_create_at("sword", _options(), 1, "equipment", "main_hand"))
	assert(session.developer_create_at("sword", _options(), 1, "equipment", "main_hand").is_empty())
	assert(session.developer_create_at("shield", _options(), 1, "equipment", "off_hand").is_empty())
	assert(session.developer_create_at("dagger", _options(), 1, "bag", 0).is_empty())
	assert(session.party_state_snapshot() == before)
	assert(session.developer_create_equipment("gold", {}, false).is_empty())
	assert(session.party_state_snapshot() == before)
	var gold_before := session.hero.gold
	var full_bag := session.inventory_slot_ids()
	assert(session.developer_can_create_at("gold", {}, 3, "bag", 0))
	assert(session.developer_create_at("gold", {}, 3, "bag", 0).get("received") == 3)
	assert(session.hero.gold == gold_before + 3 and session.inventory_slot_ids() == full_bag)
	before = session.party_state_snapshot()
	var restored := _session()
	assert(restored.restore_party_state(before))
	assert(restored.item_instance(shield_id).durability == 2)
	assert(restored.item_instance(first_id).to_dict() == first.to_dict())
	dialog.hide()
	dialog.queue_free()
	DeveloperMode.set_enabled(was_enabled)
	print("Workshop transfers: catalog drafts, drag targets, double clicks, swaps, rings, stacks, two-handed, full bag and restore OK")
	quit()
