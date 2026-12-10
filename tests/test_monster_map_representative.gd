extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var skeleton := MonsterCatalog.definition("skeleton")
	var fallen := MonsterCatalog.definition("fallen_hero")
	var spirit := MonsterCatalog.definition("lost_spirit")
	var hunter := MonsterCatalog.definition("hunter")
	assert(MonsterCatalog.strongest_by_tier(["skeleton", "hunter"]) == skeleton)
	assert(MonsterCatalog.strongest_by_tier(["hunter", "skeleton"]) == hunter)
	assert(MonsterCatalog.strongest_by_tier([]) == null)
	var dungeon := DungeonMap.create_blank(12, 12)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	var entity: Dictionary = dungeon.entities_at(3, 2)[0]
	var id: String = entity["id"]
	var party: Array[String] = ["skeleton", "fallen_hero", "lost_spirit"]
	assert(dungeon.set_monster_party(id, party))
	var canvas := DungeonCanvas.new()
	canvas.size = Vector2(640, 480)
	root.add_child(canvas)
	canvas.set_map(dungeon)
	assert(MonsterCatalog.from_entity(entity) == skeleton)
	assert(MonsterCatalog.map_representative(entity) == spirit)
	assert(canvas._monster_map_definition(entity) == spirit)
	assert(canvas._monster_map_texture(entity) == spirit.icon)
	assert(dungeon.set_monster_party(id, ["skeleton", "fallen_hero"]))
	assert(canvas._monster_map_texture(entity) == fallen.icon)
	assert(dungeon.set_monster_party(id, ["lost_spirit", "fallen_hero", "skeleton"]))
	assert(canvas._monster_map_texture(entity) == spirit.icon)
	assert(dungeon.set_monster_party(id, party))
	var restored := DungeonMap.from_dict(dungeon.to_dict())
	assert(restored != null)
	var restored_entity: Dictionary = restored.entities_at(3, 2)[0]
	assert(DungeonMap.monster_party_ids(restored_entity) == party)
	assert(MonsterCatalog.map_representative(restored_entity) == spirit)
	var session := GameSession.start_for(restored, "volcha")
	assert(session != null)
	canvas.set_game_session(session)
	var viewport: SubViewport = canvas._monster_rig_viewports[id]
	assert(viewport.get_child(0).scene_file_path == spirit.map_rig_scene.resource_path)
	assert(canvas._monster_map_texture(restored_entity) == viewport.get_texture())
	assert(not session.move_by(1, 0))
	assert(session.has_pending_encounter())
	var definitions := session.pending_monster_definitions()
	for index in range(party.size()):
		assert(definitions[index].monster_id == party[index])
	session.abandon_pending_encounter()
	var generated := session._stage_population_monster(party, Vector2i(8, 8))
	assert(not generated.is_empty())
	var generated_id: String = generated["id"]
	var original: SubViewport = canvas._monster_rig_viewports[generated_id]
	assert(original.get_child(0).scene_file_path == spirit.map_rig_scene.resource_path)
	assert(canvas._monster_map_texture(generated) == original.get_texture())
	session.player_pos = Vector2i(7, 8)
	var result := session.execute(GameAction.move(Vector2i.RIGHT))
	assert(result.status == GameActionResult.Status.BATTLE_STARTED)
	var battle := session.active_combat.battle_state
	var enemies := battle.enemy_ids()
	assert(enemies.size() == party.size())
	for index in range(party.size()):
		assert(battle.get_participant(enemies[index]).definition_id == party[index])
	battle.get_participant(enemies[2]).health = 0
	battle.update_outcome()
	session.abandon_pending_encounter()
	assert(canvas._monster_map_definition(generated) == fallen)
	viewport = canvas._monster_rig_viewports[generated_id]
	assert(viewport != original)
	assert(viewport.get_child(0).scene_file_path == fallen.map_rig_scene.resource_path)
	assert(canvas._monster_map_texture(generated) == viewport.get_texture())
	assert(DungeonMap.monster_party_ids(generated) == party)
	var loaded := GameSession.from_progress_snapshot(session.progress_snapshot(), {restored.map_id: restored})
	assert(loaded != null)
	canvas.set_game_session(loaded)
	viewport = canvas._monster_rig_viewports[generated_id]
	assert(viewport.get_child(0).scene_file_path == fallen.map_rig_scene.resource_path)
	assert(canvas._monster_map_texture(generated) == viewport.get_texture())
	loaded.player_pos = Vector2i(7, 8)
	result = loaded.execute(GameAction.move(Vector2i.RIGHT))
	assert(result.status == GameActionResult.Status.BATTLE_STARTED)
	battle = loaded.active_combat.battle_state
	enemies = battle.enemy_ids()
	assert(battle.get_participant(enemies[2]).health == 0)
	battle.get_participant(enemies[1]).health = 0
	battle.update_outcome()
	loaded.abandon_pending_encounter()
	assert(canvas._monster_map_definition(generated) == skeleton)
	viewport = canvas._monster_rig_viewports[generated_id]
	assert(viewport.get_child(0).scene_file_path == skeleton.map_rig_scene.resource_path)
	assert(canvas._monster_map_texture(generated) == viewport.get_texture())
	canvas.set_map(restored)
	assert(canvas._monster_rig_viewports.is_empty())
	assert(canvas._monster_map_texture(restored_entity) == spirit.icon)
	canvas.queue_free()
	await process_frame
	print("Monster map representative: OK")
	quit()
