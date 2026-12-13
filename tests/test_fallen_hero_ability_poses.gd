extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definition := MonsterCatalog.get_monster("fallen_hero")
	var profile := definition.combat_visual_profile
	assert(profile != null and profile.idle_rig != null)
	for entry in [
		["fallen_hero_dead_strike", "", "png"],
		["fallen_hero_rotten_bite", "rotten_bite/", "png"],
		["fallen_hero_battle_memory", "battle_memory/battle_memory_", "png"]
	]:
		var ability_id: String = entry[0]
		var folder: String = entry[1]
		var extension: String = entry[2]
		assert(profile.ability_poses.has(ability_id))
		for pose_name in [&"wind_up", &"strike"]:
			var pose := profile.resolve_pose(pose_name, ability_id)
			var path := "res://assets/combat_poses/fallen_hero/%s%s.%s" % [folder, pose_name, extension]
			assert(pose != null and pose.texture != null)
			assert(pose.texture.resource_path == path)
			assert(pose.ground_anchor.x >= 0.0 and pose.ground_anchor.x <= 1.0)
			assert(pose.ground_anchor.y >= 0.0 and pose.ground_anchor.y <= 1.0)
	assert(profile.resolve_pose(&"strike", "fallen_hero_dead_strike") != profile.resolve_pose(&"strike", "fallen_hero_rotten_bite"))
	assert(profile.resolve_pose(&"hurt", "fallen_hero_rotten_bite") == profile.hurt)
	assert(profile.resolve_pose(&"idle", "fallen_hero_rotten_bite") == profile.idle)
	assert(profile.resolve_pose(&"strike", "fallen_hero_battle_memory") != profile.strike)
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var combat := CombatSession.new(definition, hero, null, 4277)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280.0, 800.0)
	view.begin(combat, hero)
	await process_frame
	await process_frame
	view._create_impact_layer()
	var animator: BattleFigureAnimator = view._impact_animators["enemy"]
	for ability_id in ["fallen_hero_dead_strike", "fallen_hero_rotten_bite", "fallen_hero_battle_memory"]:
		for pose_name in [&"wind_up", &"strike"]:
			animator.set_pose(pose_name, ability_id)
			assert(animator.current_pose == profile.resolve_pose(pose_name, ability_id))
			assert(animator.is_rendering_pose(animator.current_pose))
		animator.reset()
	assert(combat.battle_state.get_enemy().health == definition.max_health)
	view._clear_impact_layer()
	view.queue_free()
	await process_frame
	print("Fallen warrior ability poses: OK")
	quit()
