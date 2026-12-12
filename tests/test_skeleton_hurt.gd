extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(640, 360)]:
		await _check(dimensions)
	print("Skeleton hurt: static hit pose, miss, recovery and independent rigs OK")
	quit()


func _check(dimensions: Vector2) -> void:
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var enemy := MonsterCatalog.get_monster("skeleton")
	var monsters: Array[MonsterDefinition] = [enemy, enemy]
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = dimensions
	view.begin(CombatSession.for_encounter(monsters, hero, 4277, [hero]), hero)
	await process_frame
	await process_frame
	var state := view.current_battle_state()
	var player := (BattleFigureLayout.rig_playback(view._enemy_portrait) as CombatRigController)
	var other := (BattleFigureLayout.rig_playback(view._portrait_for_id(BattleState.SUPPORT_ENEMY_ID)) as CombatRigController)
	var pose := enemy.combat_visual_profile.hurt
	assert(pose.texture != null and pose.rig_animation.is_empty())
	assert(pose.texture.resource_path == "res://assets/combat_poses/skeleton/hurt.webp")
	assert(not player.has_animation(&"hurt") and not other.has_animation(&"hurt"))
	var snapshot := [state.rng.state, state.events.size(), state.get_enemy().health]
	view._create_impact_layer()
	var target: BattleFigureAnimator = view._impact_animators["enemy"]
	for miss in [false, true, false]:
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_single_attack({"type":"attack", "actor_id":"hero", "target_id":"enemy", "ability_id":"basic_strike",
			"damage":0 if miss else 1, "hp_damage":0 if miss else 1, "dodged":miss,
			"hp_after":state.get_enemy().health - (0 if miss else 1), "hp_max":state.get_enemy().max_health})
		var saw_hurt := false
		for index in range(500):
			if not view._playback.is_valid():
				break
			view._playback.custom_step(0.005)
			assert(other.assigned_animation == &"idle")
			if target.state == BattleFigureAnimator.HURT:
				saw_hurt = true
				assert(target.current_pose == pose)
				assert(target._pose_sprite.visible and target._pose_sprite.texture == pose.texture)
				assert(not player.is_playing())
		assert(saw_hurt == not miss)
		assert(not target._pose_sprite.visible)

		assert(player.assigned_animation == &"idle" and player.is_playing())
	assert(snapshot == [state.rng.state, state.events.size(), state.get_enemy().health])
	view._cancel_playback()
	view.queue_free()
	await process_frame
