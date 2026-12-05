extends SceneTree


func _initialize() -> void:
	_test_runtime_gate()
	_test_instance_properties_and_snapshot()
	_test_item_constraints()
	_test_weapon_compatibility_in_loadout()
	print("Editor developer inventory: access, item instances and snapshot OK")
	quit()


func _test_runtime_gate() -> void:
	var dungeon: DungeonMap = DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session: GameSession = GameSession.start_for_party(dungeon, ["volcha", "burolom"])
	assert(session != null)
	assert(session.developer_add_item("sword") == {})
	assert(not session.developer_remove_bag_slot(0))
	if not OS.has_feature("editor"):
		assert(not DeveloperMode.is_available())
		assert(not DeveloperMode.is_enabled())
		assert(not DeveloperMode.set_enabled(true))
		session.is_editor_test = true
		assert(session.developer_add_item("sword") == {})


func _test_instance_properties_and_snapshot() -> void:
	var dungeon: DungeonMap = DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session: GameSession = GameSession.start_for_party(dungeon, ["volcha", "burolom"])
	assert(session._receive_item("armor_chain_shirt", 1) == 1)
	assert(session.unequip_equipment_slot("body"))
	var slot: int = session.inventory_slot_ids().find("armor_chain_shirt")
	assert(slot >= 0)
	var instance: ItemInstance = session.item_instance(session.inventory_instance_id(slot))
	assert(instance != null)
	instance.quality_id = "masterwork"
	instance.rarity = ItemInstance.Rarity.MAGIC
	instance.affix_ids = ["warding"]
	instance.modifiers = {"armor_bonus": 2}
	assert(ItemInstance.from_dict(instance.to_dict()) != null)
	var before: Dictionary = instance.to_dict()
	var snapshot: Dictionary = session.party_state_snapshot()
	var restored: GameSession = GameSession.start_for_party(dungeon, ["volcha", "burolom"])
	assert(restored.restore_party_state(snapshot))
	var restored_slot: int = restored.inventory_slot_ids().find("armor_chain_shirt")
	var restored_instance: ItemInstance = restored.item_instance(restored.inventory_instance_id(restored_slot))
	assert(restored_instance != null)
	assert(restored_instance.to_dict() == before)
	assert(restored.party.size() == 2)


func _test_item_constraints() -> void:
	var rules: ItemMagicRules = ItemMagicCatalog.RULES
	var sword: ItemDefinition = ItemCatalog.get_item("sword")
	var shield: ItemDefinition = ItemCatalog.get_item("shield")
	assert(rules != null and sword != null and shield != null)
	assert(ItemMagicCatalog.affix("edge").accepts(sword))
	assert(not ItemMagicCatalog.affix("edge").accepts(shield))
	assert(ItemMagicCatalog.affix("guard").accepts(shield))
	assert(not ItemMagicCatalog.affix("guard").accepts(sword))
	var snapshot: Dictionary = ItemInstance.create("item_77", sword).to_dict()
	snapshot["rarity"] = ItemInstance.Rarity.MAGIC
	snapshot["affix_ids"] = ["guard"]
	snapshot["modifiers"] = {"defense_bonus": 1}
	assert(ItemInstance.from_dict(snapshot) == null)


func _test_weapon_compatibility_in_loadout() -> void:
	if not DeveloperMode.is_available():
		return
	var was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(dungeon, ["volcha"], false, null, true)
	assert(session != null)
	assert(session.hero.save_action_slots(["", "volcha_wolf_lunge", ""]))
	var options := {"quality_id": "standard", "rarity": ItemInstance.Rarity.COMMON, "affix_ids": [], "modifiers": {}}
	var dagger_id := session.developer_create_equipment("dagger", options, true)
	assert(not dagger_id.is_empty())
	assert(session.equipment_instance_id("main_hand") == dagger_id)
	var snapshot := DeveloperMode.loadout_snapshot(session.party_state_snapshot(), ["volcha"])
	var restored := GameSession.start_for_party(dungeon, ["volcha"], false, null, true, null, null, snapshot)
	assert(restored != null)
	assert(restored.equipment_instance_id("main_hand") == dagger_id)
	assert(restored.hero.get_saved_action_slots() == ["", "volcha_wolf_lunge", ""])
	assert(AbilityCatalog.can_prepare(BattleParticipant.from_hero(restored.hero), "volcha_wolf_lunge"))
	var hammer_id := restored.developer_create_equipment("warhammer", options, true)
	assert(not hammer_id.is_empty())
	assert(not AbilityCatalog.can_prepare(BattleParticipant.from_hero(restored.hero), "volcha_wolf_lunge"))
	assert(restored.hero.get_saved_action_slots() == ["", "volcha_wolf_lunge", ""])
	assert(restored.item_instance(dagger_id) != null)
	assert(DeveloperMode.set_enabled(was_enabled))
	print("Editor loadout weapon compatibility: OK")


func _test_weapon_compatibility_in_loadout() -> void:
	if not DeveloperMode.is_available():
		return
	var was_enabled := DeveloperMode.is_enabled()
	assert(DeveloperMode.set_enabled(true))
	var dungeon := DungeonMap.create_blank(8, 8)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for_party(dungeon, ["volcha"], false, null, true)
	assert(session != null)
	assert(session.hero.save_action_slots(["", "volcha_wolf_lunge", ""]))
	var options := {"quality_id": "standard", "rarity": ItemInstance.Rarity.COMMON, "affix_ids": [], "modifiers": {}}
	var dagger_id := session.developer_create_equipment("dagger", options, true)
	assert(not dagger_id.is_empty())
	assert(session.equipment_instance_id("main_hand") == dagger_id)
	var snapshot := DeveloperMode.loadout_snapshot(session.party_state_snapshot(), ["volcha"])
	var restored := GameSession.start_for_party(dungeon, ["volcha"], false, null, true, null, null, snapshot)
	assert(restored != null)
	assert(restored.equipment_instance_id("main_hand") == dagger_id)
	assert(restored.hero.get_saved_action_slots() == ["", "volcha_wolf_lunge", ""])
	assert(AbilityCatalog.can_prepare(BattleParticipant.from_hero(restored.hero), "volcha_wolf_lunge"))
	var hammer_id := restored.developer_create_equipment("warhammer", options, true)
	assert(not hammer_id.is_empty())
	assert(not AbilityCatalog.can_prepare(BattleParticipant.from_hero(restored.hero), "volcha_wolf_lunge"))
	assert(restored.hero.get_saved_action_slots() == ["", "volcha_wolf_lunge", ""])
	assert(restored.item_instance(dagger_id) != null)
	assert(DeveloperMode.set_enabled(was_enabled))
	print("Editor loadout weapon compatibility: OK")
