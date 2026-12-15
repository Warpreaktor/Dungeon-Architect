extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var old_id := ProgressSnapshotCodec.LEGACY_CHARACTER_ID
	assert(not HeroCatalog.has(old_id))
	assert(not HeroCatalog.list_ids().has(old_id))
	var definition := HeroCatalog.get_hero("greb")
	assert(definition.hero_id == "greb" and definition.display_name == "Греб")
	assert(AbilityCatalog.validate_catalog().is_empty())
	for id in AbilityCatalog.list_ids():
		var ability := AbilityCatalog.get_ability(id)
		assert(ability != null and ability.ability_id == id)
		assert(ability.resource_path.get_base_dir() != AbilityCatalog.ABILITY_DIRECTORY)
		assert(ContentCatalog.get_resource(ContentCatalog.ABILITY, id) == ability)
		assert(not id.begins_with(old_id + "_"))
	for id in HeroCatalog.list_ids():
		for ability_id in HeroCatalog.get_hero(id).personal_ability_ids:
			assert(AbilityCatalog.get_ability(ability_id).resource_path.get_base_dir() == "res://abilities/heroes/" + id)
	for id in MonsterCatalog.list_ids():
		for ability_id in MonsterCatalog.get_monster(id).personal_ability_ids:
			assert(AbilityCatalog.get_ability(ability_id) != null)
	var eye := AbilityCatalog.get_ability("greb_not_in_brow_but_eye")
	assert(eye.resource_cost("energy") == 1)
	assert(AbilityIconCatalog.get_icon(eye.ability_id) == eye.icon)
	var actor := BattleParticipant.from_hero(HeroState.new(definition))
	actor.change_energy(1 - actor.current_energy())
	var enemy := BattleParticipant.from_monster(MonsterCatalog.get_monster("skeleton"))
	enemy.health = 100
	enemy.max_health = 100
	var context := BattleContext.new({"hero": actor, "enemy": enemy})
	assert(AbilityExecutor.execute(context, "hero", "enemy", eye.ability_id).success)
	assert(actor.current_energy() == 0)
	assert(not AbilityExecutor.execute(context, "hero", "enemy", eye.ability_id).success)

	var map_ref := DungeonMap.create_blank(12, 12)
	map_ref.map_id = "character_legacy_migration"
	assert(map_ref.place_entity("player_spawn", 2, 2))
	assert(map_ref.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var session := GameSession.start_for(map_ref, "greb")
	assert(session.hero.definition == definition)
	var original_slots := session.hero.get_saved_action_slots()
	session.hero.learned_ability_ids.append("guard")
	var old_hero: Dictionary = JSON.parse_string(JSON.stringify(session.hero.to_snapshot()).replace('"greb"', '"' + old_id + '"').replace('"greb_', '"' + old_id + '_').replace(old_id + "_crimson_spur", "greb_crimson_spur"))
	var restored_hero := HeroState.from_snapshot(old_hero)
	assert(restored_hero != null and restored_hero.definition == definition)
	assert(restored_hero.get_saved_action_slots() == original_slots)
	assert(restored_hero.learned_ability_ids.has("guard"))
	assert(old_hero.hero_id == old_id)

	var maps := {map_ref.map_id: map_ref}
	var store := ProgressSaveStore.new("user://greb_legacy_test_" + str(Time.get_ticks_usec()), "user://greb_legacy_test_defs")
	session.defer_cell_arrival = false
	assert(session.execute(GameAction.move(Vector2i.RIGHT)).accepted and session.has_pending_encounter())
	var snapshot := session.progress_snapshot()
	assert(not snapshot.is_empty())
	store.prepare_metadata(snapshot, session, 1)
	var legacy: Dictionary = JSON.parse_string(JSON.stringify(snapshot).replace('"greb"', '"' + old_id + '"').replace('"greb_', '"' + old_id + '_').replace(old_id + "_crimson_spur", "greb_crimson_spur"))
	var path := store.slot_path(PlaythroughCategory.CAMPAIGN, 1)
	assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir())) == OK)
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(ProgressSaveStore.serialize_checked(legacy))
	file.close()
	var restored := store.load_game(maps, PlaythroughCategory.CAMPAIGN, 1)
	assert(restored != null and restored.active_combat != null, store.last_error)
	assert(restored.hero.definition == definition)
	assert(restored.hero.get_saved_action_slots() == original_slots)
	var checkpoint: Dictionary = JSON.to_native(BattleCheckpoint.encode(restored.active_combat), false)
	assert(checkpoint.actors.hero.definition_id == "greb")
	assert(checkpoint.actors.hero.fields.personal_ability_ids == definition.personal_ability_ids)
	assert(store.save_game(restored, maps), store.last_error)
	assert(not FileAccess.get_file_as_string(path).contains(old_id))
	var custom := {"map_id": old_id, "expedition_name": old_id, "hero_id": old_id}
	var normalized: Dictionary = ProgressSnapshotCodec.migrate_character_ids(custom)
	assert(normalized.map_id == old_id and normalized.expedition_name == old_id and normalized.hero_id == "greb")
	var legacy_map := map_ref.to_dict()
	legacy_map.metadata[HeroPartyRules.METADATA_KEY] = {"allowed_ids": [old_id, "varg"], "required_ids": [old_id]}
	var normalized_map := DungeonMap.from_dict(legacy_map)
	assert(normalized_map != null)
	assert(HeroPartyRules.from_metadata(normalized_map.metadata).accepts_party(["greb"]))
	assert(normalized_map.metadata[HeroPartyRules.METADATA_KEY].allowed_ids == ["greb", "varg"])
	var typed_cards: Array[String] = [old_id + "_not_in_brow_but_eye"]
	var status_key := old_id + "_accuracy_down"
	var typed_fields := {"action_chain": typed_cards, "statuses": {status_key: {"ability_id": typed_cards[0], "label": status_key}}, "energy_cooldowns": {typed_cards[0]: 2}}
	var migrated: Dictionary = ProgressSnapshotCodec.migrate_character_ids(typed_fields)
	assert(migrated.action_chain.is_same_typed(typed_cards))
	assert(migrated.action_chain == [eye.ability_id])
	assert(migrated.statuses.greb_accuracy_down.ability_id == eye.ability_id)
	assert(migrated.statuses.greb_accuracy_down.label == "greb_accuracy_down")
	assert(migrated.energy_cooldowns[eye.ability_id] == 2)
	assert(typed_fields.statuses.has(status_key))
	print("Greb catalog, energy cost and legacy battle save: OK")
	quit()
