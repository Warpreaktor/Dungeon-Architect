extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definitions: Array[CharacterVisualDefinition] = []
	var armaments: Array[PersonalArmamentDefinition] = []
	for id in HeroCatalog.list_ids():
		var hero := HeroCatalog.get_hero(id)
		definitions.append(hero)
		if hero.personal_armament != null:
			armaments.append(hero.personal_armament)
	for id in MonsterCatalog.list_ids():
		var monster := MonsterCatalog.definition(id)
		definitions.append(monster)
		if monster.personal_armament != null:
			armaments.append(monster.personal_armament)
	var portrait_paths: Array[String] = []
	var profile_paths: Array[String] = []
	var rig_paths: Array[String] = []
	for definition in definitions:
		var copy := definition.duplicate(true) as CharacterVisualDefinition
		assert(copy.combat_visual_profile_path == definition.combat_visual_profile_path)
		assert(copy.map_rig_scene_path == definition.map_rig_scene_path)
		if definition is MonsterDefinition:
			var monster := definition as MonsterDefinition
			assert((copy as MonsterDefinition).portrait_path == monster.portrait_path)
			if not monster.portrait_path.is_empty():
				portrait_paths.append(monster.portrait_path)
				for dependency in ResourceLoader.get_dependencies(monster.resource_path):
					assert(not dependency.ends_with(monster.portrait_path))
			if monster.battle_bond != null:
				var bond := monster.battle_bond
				assert((copy as MonsterDefinition).battle_bond.commander_separated_portrait_path == bond.commander_separated_portrait_path)
				if not bond.commander_separated_portrait_path.is_empty():
					portrait_paths.append(bond.commander_separated_portrait_path)
					for dependency in ResourceLoader.get_dependencies(bond.resource_path):
						assert(not dependency.ends_with(bond.commander_separated_portrait_path))
		if not definition.combat_visual_profile_path.is_empty():
			profile_paths.append(definition.combat_visual_profile_path)
		if not definition.map_rig_scene_path.is_empty():
			rig_paths.append(definition.map_rig_scene_path)
		for dependency in ResourceLoader.get_dependencies(definition.resource_path):
			assert(definition.combat_visual_profile_path.is_empty() or not dependency.ends_with(definition.combat_visual_profile_path))
			assert(definition.map_rig_scene_path.is_empty() or not dependency.ends_with(definition.map_rig_scene_path))
	assert(not profile_paths.is_empty() and not rig_paths.is_empty())
	assert(not portrait_paths.is_empty())
	_assert_cold(portrait_paths)
	_assert_cold(profile_paths)
	_assert_cold(rig_paths)
	var storage = preload("res://tests/editor_test_storage.gd").new()
	var editor: Node = load("res://scenes/ui/editor/editor.tscn").instantiate()
	storage.configure(editor)
	root.add_child(editor)
	await process_frame
	var dungeon := DungeonMap.create_blank(64, 64)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("stairs_down", 60, 60))
	assert(dungeon.place_entity("monster", 5, 5, {"monster_id": "skeleton"}))
	editor.call("_set_map", dungeon)
	await process_frame
	_assert_cold(portrait_paths)
	_assert_cold(profile_paths)
	_assert_cold(rig_paths)
	for armament in armaments:
		assert(not armament.combat_icon_path.is_empty())
		assert(not ResourceLoader.has_cached(armament.combat_icon_path), armament.combat_icon_path)
	_assert_cold_textures("res://assets/combat_poses")
	editor.queue_free()
	await process_frame
	storage.cleanup()
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var skeleton := MonsterCatalog.get_monster("skeleton")
	var enemies: Array[MonsterDefinition] = [skeleton]
	var heroes: Array[HeroState] = [hero]
	var combat := CombatSession.for_encounter(enemies, hero, 1255, heroes)
	_assert_cold(profile_paths)
	var battle := (load("res://scenes/ui/battle/battle_view.tscn") as PackedScene).instantiate() as BattleView
	root.add_child(battle)
	battle.begin(combat, hero)
	await process_frame
	assert(battle._hero_portrait.has_meta(&"combat_figure"))
	assert(battle._enemy_portrait.has_meta(&"combat_figure"))
	assert(ResourceLoader.has_cached(hero.definition.combat_visual_profile_path))
	assert(ResourceLoader.has_cached(skeleton.combat_visual_profile_path))
	for path in profile_paths:
		if path != hero.definition.combat_visual_profile_path and path != skeleton.combat_visual_profile_path:
			assert(not ResourceLoader.has_cached(path), path)
	for definition in definitions:
		if definition is MonsterDefinition:
			var monster := definition as MonsterDefinition
			var portrait := monster.portrait
			if not monster.portrait_path.is_empty():
				assert(portrait != null and portrait.resource_path == monster.portrait_path)
				assert(monster.portrait == portrait)
			else:
				assert(portrait == null)
			if monster.battle_bond != null:
				var separated := monster.battle_bond.commander_separated_portrait
				if not monster.battle_bond.commander_separated_portrait_path.is_empty():
					assert(separated != null and separated.resource_path == monster.battle_bond.commander_separated_portrait_path)
		var profile := definition.combat_visual_profile
		if not definition.combat_visual_profile_path.is_empty():
			assert(profile != null and profile.resource_path == definition.combat_visual_profile_path)
			assert(profile.idle != null)
			assert(definition.combat_visual_profile == profile)
		else:
			assert(profile == null)
		var rig := definition.map_rig_scene
		if not definition.map_rig_scene_path.is_empty():
			assert(rig != null and rig.resource_path == definition.map_rig_scene_path)
			assert(definition.map_rig_scene == rig)
		else:
			assert(rig == null)
	for armament in armaments:
		assert(armament.combat_icon != null)
	battle.queue_free()
	await process_frame
	print("Lazy visuals: cold editor, independent battle loads and valid catalog references OK")
	quit()


func _assert_cold(paths: Array[String]) -> void:
	for path in paths:
		assert(not ResourceLoader.has_cached(path), path)


func _assert_cold_textures(directory: String) -> void:
	for entry in ResourceLoader.list_directory(directory):
		if entry.ends_with("/"):
			_assert_cold_textures(directory.path_join(entry.trim_suffix("/")))
		elif entry.get_extension().to_lower() in ["png", "webp", "svg", "jpg", "jpeg"]:
			var path := directory.path_join(entry)
			assert(not ResourceLoader.has_cached(path), path)
