extends SceneTree

const EditorStorage = preload("res://tests/editor_test_storage.gd")
const PARTY: Array[String] = ["varg", "burolom"]
var storage := EditorStorage.new()


func _initialize() -> void:
	call_deferred("_run")


func _map(id: String) -> DungeonMap:
	var map := DungeonMap.create_blank(8, 8)
	map.map_id = id
	assert(map.place_entity("player_spawn", 2, 2))
	return map


func _open_editor(map: DungeonMap) -> Control:
	var node: Control = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(node)
	root.add_child(node)
	node.call("_set_map", map)
	node.call("_on_test_party_selected", PARTY)
	return node


func _catalog_index(dialog: DeveloperInventoryDialog, item_id: String) -> int:
	for index in dialog._catalog.item_count:
		if dialog._catalog.get_item_metadata(index) == item_id:
			return index
	assert(false, item_id)
	return -1


func _snapshot(session: GameSession) -> Dictionary:
	return DeveloperMode.loadout_snapshot(session.party_state_snapshot(), PARTY)


func _run() -> void:
	assert(DeveloperMode.set_enabled(true))
	_test_legacy_loadout()
	var map := _map("workshop_%d" % Time.get_ticks_usec())
	var other := _map(map.map_id + "_other")
	var original_map := JSON.stringify(map.to_dict())
	var store := ProgressSaveStore.new(storage.directory.path_join("progress"))
	var ordinary := GameSession.start_for_party(map, PARTY)
	var maps := {map.map_id: map}
	assert(store.save_game(ordinary, maps))
	var save_path := storage.directory.path_join("progress").path_join(ProgressSaveStore.SAVE_FILE)
	var save_bytes := FileAccess.get_file_as_bytes(save_path)
	var editor := _open_editor(map)
	await process_frame
	editor.call("_open_developer_inventory")
	var dialog: DeveloperInventoryDialog = editor.get("_developer_inventory")
	var preview: GameSession = editor.get("_developer_preview")
	assert(dialog.visible and preview != null)
	var sword := _catalog_index(dialog, "sword")
	dialog._on_item_selected(sword)
	dialog._select_metadata(dialog._quality_selector, "masterwork")
	dialog._select_metadata(dialog._rarity_selector, ItemInstance.Rarity.RARE)
	dialog._on_rarity_selected(dialog._rarity_selector.selected)
	dialog._roll_properties()
	dialog._double_click_catalog(sword)
	var weapon_id := preview.equipment_instance_id("main_hand", preview.party[0])
	assert(preview.item_instance(weapon_id).rarity == ItemInstance.Rarity.RARE)
	dialog._on_hero_selected(1)
	dialog._double_click_catalog(sword)
	dialog._double_click_catalog(_catalog_index(dialog, "shield"))
	var shield_id := preview.equipment_instance_id("off_hand", preview.party[1])
	assert(not shield_id.is_empty())
	preview.item_instance(shield_id).durability = 2
	preview.developer_refresh_shield(shield_id)
	dialog._on_item_selected(_catalog_index(dialog, "potion"))
	dialog._quantity.value = ItemCatalog.get_item("potion").stack_limit() + 2
	dialog._add_item()
	var saved := _snapshot(preview)
	assert(DeveloperMode.loadout(map.map_id, PARTY) == saved)
	assert(saved["inventory_member_index"] == -1)
	assert(preview.inventory_member == preview.party[1])
	var stats: Array[Dictionary] = []
	for member in preview.party:
		stats.append(CharacterStats.hero_values(member))
	var source_weapon := preview.item_instance(weapon_id).to_dict()
	var source_shield := preview.item_instance(shield_id).to_dict()
	var loaded_copy := DeveloperMode.loadout(map.map_id, PARTY)
	loaded_copy["carried_items"].clear()
	assert(DeveloperMode.loadout(map.map_id, PARTY) == saved)
	editor.call("_start_play_mode")
	var trial: GameSession = editor.get("game_session")
	assert(trial != null and trial.is_editor_test and trial != preview)
	assert(not dialog.visible and dialog._session == null and trial.inventory_member == null)
	assert(_snapshot(trial) == saved)
	for index in trial.party.size():
		assert(CharacterStats.hero_values(trial.party[index]) == stats[index])
		var participant := BattleParticipant.from_hero(trial.party[index])
		assert(participant.effective_strength() == trial.party[index].effective_strength())
		assert(participant.weapon_damage(ItemDefinition.WeaponKind.MELEE) == BattleParticipant.from_hero(preview.party[index]).weapon_damage(ItemDefinition.WeaponKind.MELEE))
	assert(trial.item_instance(weapon_id) != preview.item_instance(weapon_id))
	trial.item_instance(shield_id).durability = 1
	trial.steps = 15
	assert(not store.save_game(trial, maps))
	assert(trial.progress_snapshot().is_empty())
	editor.call("_stop_play_mode", false)
	editor.call("_open_developer_inventory")
	assert(_snapshot(editor.get("_developer_preview")) == saved)
	assert(preview.item_instance(shield_id).to_dict() == source_shield)
	assert(preview.item_instance(weapon_id).to_dict() == source_weapon)
	editor.call("_set_map", other)
	assert(not dialog.visible and dialog._session == null)
	assert(DeveloperMode.loadout(other.map_id, PARTY).is_empty())
	editor.call("_open_developer_inventory")
	var other_preview: GameSession = editor.get("_developer_preview")
	assert(other_preview.inventory_slot_ids().find("potion") < 0)
	dialog._double_click_catalog(_catalog_index(dialog, "dagger"))
	assert(not DeveloperMode.loadout(other.map_id, PARTY).is_empty())
	editor.call("_set_map", map)
	editor.call("_open_developer_inventory")
	assert(_snapshot(editor.get("_developer_preview")) == saved)
	var reversed_party: Array[String] = ["burolom", "varg"]
	editor.call("_on_test_party_selected", reversed_party)
	assert(not dialog.visible and dialog._session == null)
	assert(DeveloperMode.loadout(map.map_id, reversed_party).is_empty())
	assert(not DeveloperMode.save_loadout(map.map_id, reversed_party, saved))
	editor.queue_free()
	await process_frame
	editor = _open_editor(map)
	await process_frame
	editor.call("_open_developer_inventory")
	assert(_snapshot(editor.get("_developer_preview")) == saved)
	editor.call("_set_developer_mode", false)
	assert(DeveloperMode.loadout(map.map_id, PARTY).is_empty())
	editor.call("_start_play_mode")
	trial = editor.get("game_session")
	assert(trial != null and trial.inventory_slot_ids().find("potion") < 0)
	editor.call("_stop_play_mode", false)
	editor.call("_set_developer_mode", true)
	editor.call("_open_developer_inventory")
	assert(_snapshot(editor.get("_developer_preview")) == saved)
	editor.queue_free()
	await process_frame
	var live: Control = load("res://scenes/ui/editor/editor.tscn").instantiate()
	live.call("configure_for_game", map, PARTY)
	root.add_child(live)
	await process_frame
	var live_session: GameSession = live.get("game_session")
	assert(live_session != null and not live_session.is_editor_test)
	assert(live.get("_developer_inventory") == null and live.call("_developer_session") == null)
	assert(live_session.inventory_slot_ids().find("potion") < 0)
	assert(live_session.developer_add_item("sword") == {})
	live.queue_free()
	await process_frame
	assert(FileAccess.get_file_as_bytes(save_path) == save_bytes)
	assert(JSON.stringify(map.to_dict()) == original_map)
	assert(DeveloperMode.loadout(map.map_id, PARTY) == saved)
	assert(DirAccess.remove_absolute(save_path) == OK)
	assert(DirAccess.remove_absolute(storage.directory.path_join("progress")) == OK)
	storage.cleanup()
	print("Workshop persistence: file roundtrip, test isolation, map and party keys, disabled mode and ordinary play OK")
	quit()


func _test_legacy_loadout() -> void:
	var map := _map("legacy_workshop_%d" % Time.get_ticks_usec())
	var session := GameSession.start_for_party(map, PARTY, false, null, true)
	assert(session.developer_add_item("potion", 3).get("received") == 3)
	assert(not session.developer_create_equipment("shield", {"quality_id": ItemMagicCatalog.RULES.default_quality_id, "rarity": ItemInstance.Rarity.COMMON, "affix_ids": [], "modifiers": {}}, true).is_empty())
	var shield_id := session.equipment_instance_id("off_hand")
	session.item_instance(shield_id).durability = 2
	session.developer_refresh_shield(shield_id)
	session.inventory_member = session.party[1]
	var legacy := session.party_state_snapshot()
	legacy.erase("item_instances")
	legacy.erase("bag_instance_ids")
	legacy.erase("next_item_instance_number")
	legacy.erase("bag_quantities")
	for member in legacy["active_heroes"]:
		member.erase("equipped_instance_ids")
	var config := ConfigFile.new()
	assert(config.load(DeveloperMode.SETTINGS_PATH) == OK)
	var key := DeveloperMode._loadout_key(map.map_id, PARTY)
	config.set_value(DeveloperMode.LOADOUT_SECTION, key, legacy)
	assert(config.save(DeveloperMode.SETTINGS_PATH) == OK)
	var restored := GameSession.start_for_party(map, PARTY, false, null, true)
	assert(restored.restore_party_state(DeveloperMode.loadout(map.map_id, PARTY)))
	assert(restored.inventory_member == null)
	assert(restored.carried_items == session.carried_items)
	assert(restored.inventory_slot_quantity(restored.inventory_slot_ids().find("potion")) == 3)
	assert(restored.item_instance(restored.equipment_instance_id("off_hand")).durability == 2)
	assert(DeveloperMode.save_loadout(map.map_id, PARTY, restored.party_state_snapshot()))
	assert(DeveloperMode.loadout(map.map_id, PARTY).has("item_instances"))
	var invalid := restored.party_state_snapshot()
	invalid["active_heroes"].reverse()
	assert(not DeveloperMode.save_loadout(map.map_id, PARTY, invalid))
	assert(DeveloperMode.loadout(map.map_id, PARTY) == _snapshot(restored))
