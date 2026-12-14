extends SceneTree


const SLOT_ITEMS: Dictionary = {
	"head": "leather_cap",
	"neck": "plain_amulet",
	"body": "armor_canvas_jacket",
	"ring_left": "copper_ring",
	"ring_right": "copper_ring",
	"belt": "cloth_belt",
	"gloves": "leather_gloves",
	"boots": "leather_boots"
}


func _initialize() -> void:
	_test_weapon_compatibility()
	_test_all_slots_and_instances()
	_test_party_ownership_and_restore()
	_test_full_bag()
	print("DA-6.03: equipment slots and identities OK")
	quit()


func _session() -> GameSession:
	var dungeon: DungeonMap = DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	return GameSession.start_for_party(dungeon, ["petushan", "varg"])


func _assert_integrity(session: GameSession) -> void:
	var ids: Dictionary = {}
	var bag: Array[String] = session.inventory_slot_ids()
	for index in range(bag.size()):
		var item_id: String = bag[index]
		var definition: ItemDefinition = ItemCatalog.get_item(item_id)
		var instance_id: String = session.inventory_instance_id(index)
		if definition == null or definition.category != ItemDefinition.Category.EQUIPMENT:
			assert(instance_id.is_empty())
			continue
		assert(not instance_id.is_empty())
		assert(not ids.has(instance_id))
		ids[instance_id] = true
		assert(session.item_instance(instance_id).item_id == item_id)
	for member in session.party:
		for slot_id in EquipmentSlotRules.SLOT_IDS:
			var item_id: String = session._member_equipment_id(member, slot_id)
			var instance_id: String = session.equipment_instance_id(slot_id, member)
			assert(item_id.is_empty() == instance_id.is_empty())
			if item_id.is_empty():
				continue
			assert(EquipmentSlotRules.accepts(slot_id, ItemCatalog.get_item(item_id)))
			assert(not ids.has(instance_id))
			ids[instance_id] = true
			assert(session.item_instance(instance_id).item_id == item_id)
	assert(ids.size() == session._item_instances.size())
	for item_id in session.carried_items:
		var definition: ItemDefinition = ItemCatalog.get_item(str(item_id))
		if definition == null or definition.category != ItemDefinition.Category.EQUIPMENT:
			continue
		var count: int = bag.count(str(item_id))
		for member in session.party:
			count += session._equipment_snapshot(member).values().count(item_id)
		assert(count == int(session.carried_items[item_id]))


func _test_all_slots_and_instances() -> void:
	var session: GameSession = _session()
	assert(EquipmentSlotRules.SLOT_IDS.size() == SLOT_ITEMS.size())
	for slot_id in EquipmentSlotRules.SLOT_IDS:
		var item_id: String = SLOT_ITEMS[slot_id]
		var definition: ItemDefinition = ItemCatalog.get_item(item_id)
		assert(definition != null and not definition.stackable)
		assert(EquipmentSlotRules.accepts(slot_id, definition))
		assert(session._receive_item(item_id, 1) == 1)
		if session.equipment_item_id(slot_id).is_empty():
			var index: int = session.inventory_slot_ids().find(item_id)
			assert(index >= 0)
			var before_id: String = session.inventory_instance_id(index)
			assert(session.transfer_inventory_item("bag", index, "equipment", slot_id))
			assert(session.equipment_instance_id(slot_id) == before_id)
		assert(session.equipment_item_id(slot_id) == item_id)
	_assert_integrity(session)
	assert(session.inventory_slot_ids().count("copper_ring") == 0)
	assert(session._receive_item("copper_ring", 1) == 1)
	var third_slot: int = session.inventory_slot_ids().find("copper_ring")
	var new_ring_id: String = session.inventory_instance_id(third_slot)
	var old_ring_id: String = session.equipment_instance_id("ring_left")
	session.item_instance(new_ring_id).rarity = ItemInstance.Rarity.MAGIC
	session.item_instance(new_ring_id).modifiers["agility"] = 2
	assert(session.equip_item("copper_ring"))
	assert(session.equipment_instance_id("ring_left") == new_ring_id)
	assert(session.inventory_instance_id(third_slot) == old_ring_id)
	assert(session.item_instance(new_ring_id).modifiers["agility"] == 2)
	assert(not session.transfer_inventory_item("equipment", "ring_left", "equipment", "neck"))
	var empty: int = session.inventory_slot_ids().find("")
	assert(session.unequip_equipment_slot("ring_right"))
	assert(session.equipment_item_id("ring_right").is_empty())
	assert(session.inventory_slot_ids()[empty] == "copper_ring")
	assert(session.transfer_inventory_item("bag", empty, "equipment", "ring_right"))
	_assert_integrity(session)


func _test_party_ownership_and_restore() -> void:
	var session: GameSession = _session()
	var first: HeroState = session.party[0]
	var second: HeroState = session.party[1]
	assert(session._receive_item("leather_cap", 2) == 2)
	var first_id: String = session.equipment_instance_id("head", first)
	assert(not first_id.is_empty())
	session.inventory_member = second
	var second_slot: int = session.inventory_slot_ids().find("leather_cap")
	var second_id: String = session.inventory_instance_id(second_slot)
	assert(first_id != second_id)
	assert(session.transfer_inventory_item("bag", second_slot, "equipment", "head"))
	assert(session.equipment_instance_id("head", first) == first_id)
	assert(session.equipment_instance_id("head", second) == second_id)
	assert(session.inventory_slot_ids().count("leather_cap") == 0)
	assert(session._receive_item("cloth_belt", 1) == 1)
	assert(session.equipment_item_id("belt").is_empty())
	assert(session._member_equipment_id(first, "belt") == "cloth_belt")
	session.inventory_member = first
	assert(session.unequip_equipment_slot("belt"))
	session.inventory_member = second
	var belt_slot: int = session.inventory_slot_ids().find("cloth_belt")
	assert(session.transfer_inventory_item("bag", belt_slot, "equipment", "belt"))
	assert(session._member_equipment_id(first, "belt").is_empty())
	assert(session._member_equipment_id(second, "belt") == "cloth_belt")
	_assert_integrity(session)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(session.progress_snapshot()))
	var restored: GameSession = GameSession.from_progress_snapshot(snapshot, {session.map_data.map_id: session.map_data})
	assert(restored != null)
	assert(restored.equipment_instance_id("head", restored.party[0]) == first_id)
	assert(restored.equipment_instance_id("head", restored.party[1]) == second_id)
	assert(restored._member_equipment_id(restored.party[1], "belt") == "cloth_belt")
	_assert_integrity(restored)


func _test_full_bag() -> void:
	var session: GameSession = _session()
	var before_armament := session.hero.personal_armament.to_snapshot()
	assert(session._receive_item("leather_cap", 1) == 1)
	var original := session.equipment_instance_id("head")
	assert(not original.is_empty())
	var capacity := session.inventory_slot_ids().size()
	assert(session._receive_item("leather_cap", capacity) == capacity)
	assert(not session.inventory_slot_ids().has(""))
	var before := session.party_state_snapshot()
	assert(not session.unequip_equipment_slot("head"))
	assert(not session.transfer_inventory_item("bag", 0, "equipment", "main_hand"))
	assert(not session.transfer_inventory_item("equipment", "head", "equipment", "off_hand"))
	assert(session.party_state_snapshot() == before)
	var replacement := session.inventory_instance_id(0)
	assert(session.transfer_inventory_item("bag", 0, "equipment", "head"))
	assert(session.equipment_instance_id("head") == replacement)
	assert(session.inventory_instance_id(0) == original)
	assert(session.hero.personal_armament.to_snapshot() == before_armament)
	_assert_integrity(session)


func _test_weapon_compatibility() -> void:
	var workshop := WorkshopItemCatalog.new()
	workshop.load_items()
	var category := WorkshopItemCatalog.slot_category(ItemDefinition.EquipmentSlot.WEAPON)
	var one_handed := workshop.matching(category, WorkshopItemCatalog.WEAPON_ONE_HANDED, "")
	var two_handed := workshop.matching(category, WorkshopItemCatalog.WEAPON_TWO_HANDED, "")
	var ranged := workshop.matching(category, WorkshopItemCatalog.WEAPON_RANGED, "")
	for item_id in ItemCatalog.all_ids():
		var item := ItemCatalog.get_item(item_id)
		if item.equipment_slot != ItemDefinition.EquipmentSlot.WEAPON:
			assert(item.weapon_compatibility_tags().is_empty())
			continue
		assert(not item.weapon_type_id.is_empty(), item_id)
		var tags := item.weapon_compatibility_tags()
		assert(tags.has("two_handed") == item.two_handed)
		assert(tags.has("one_handed") != item.two_handed)
		assert(tags.has("ranged") == (item.weapon_kind == ItemDefinition.WeaponKind.RANGED))
		assert(tags.has("melee") == (item.weapon_kind == ItemDefinition.WeaponKind.MELEE))
		assert(not tags.has("heavy_melee") or (tags.has("melee") and tags.has("two_handed")))
		assert(not tags.has("short") or (tags.has("melee") and tags.has("one_handed")))
		assert((item in one_handed) == (tags.has("one_handed") and tags.has("melee")))
		assert((item in two_handed) == (tags.has("two_handed") and tags.has("melee")))
		assert((item in ranged) == tags.has("ranged"))
		var instance := ItemInstance.create("test:" + item_id, item)
		var restored := ItemInstance.from_dict(instance.to_dict())
		assert(restored != null and restored.item_id == item_id)
		assert(ItemCatalog.get_item(restored.item_id).weapon_compatibility_tags() == tags)
	assert(ItemCatalog.get_item("dagger").has_weapon_tags(PackedStringArray(["melee", "short", "one_handed"])))
	assert(not ItemCatalog.get_item("sword").has_weapon_tags(PackedStringArray(["short"])))
	assert(ItemCatalog.get_item("burolom_drill").has_weapon_tags(PackedStringArray(["heavy_melee", "two_handed"])))
	var legacy := ItemDefinition.new()
	legacy.equipment_slot = ItemDefinition.EquipmentSlot.WEAPON
	assert(not legacy.has_weapon_tags(PackedStringArray(["melee"])))
	legacy.weapon_type_id = "short_blade"
	legacy.weapon_traits = PackedStringArray(["short", "two_handed", "ranged"])
	assert(legacy.has_weapon_tags(PackedStringArray(["short", "melee", "one_handed"])))
	assert(not legacy.has_weapon_tags(PackedStringArray(["two_handed"])))
	assert(not legacy.has_weapon_tags(PackedStringArray(["ranged"])))
	print("Weapon compatibility catalog: OK")
