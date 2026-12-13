extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var monster := MonsterCatalog.get_monster("fallen_hero")
	var profile := monster.combat_visual_profile
	var block_pose := profile.resolve_status_pose({"block": true})
	assert(block_pose != null and block_pose.rig_scene != null)
	assert(block_pose.rig_animation == &"guard")
	var rig := block_pose.rig_scene.instantiate() as Node2D
	root.add_child(rig)
	var player := rig.get_node("AnimationPlayer") as AnimationPlayer
	var skeleton := rig.get_node("Skeleton2D") as Skeleton2D
	var clip := player.get_animation(&"guard")
	assert(skeleton.get_bone_count() == 7)
	assert(clip.loop_mode == Animation.LOOP_LINEAR)
	assert(block_pose.rig_canvas_size == Vector2(800, 1000))
	var left_foot := skeleton.find_child("FrontLeg", true, false) as Bone2D
	var right_foot := skeleton.find_child("BackLeg", true, false) as Bone2D
	var chest := skeleton.find_child("Torso", true, false) as Bone2D
	player.seek(0.0, true)
	var foot_positions := [left_foot.global_transform, right_foot.global_transform]
	var chest_start := chest.position
	var moved := false
	for step in range(25):
		player.seek(clip.length * float(step)/24.0, true)
		assert(left_foot.global_transform.is_equal_approx(foot_positions[0]))
		assert(right_foot.global_transform.is_equal_approx(foot_positions[1]))
		moved = moved or not chest.position.is_equal_approx(chest_start)
	assert(moved)
	var expected_parts := ["back_leg", "front_leg", "torso", "cape", "free_arm", "sword_arm", "head"]
	var artwork_count := 0
	for part in expected_parts:
		var sprite := skeleton.find_child(part.to_pascal_case().replace(" ", "") + "Art", true, false) as Sprite2D
		assert(sprite != null and sprite.texture != null)
		assert(sprite.texture.resource_path == "res://assets/combat_poses/fallen_hero/meat_shield/meat_shield_rig/%s.png" % part)
		artwork_count += 1
	assert(artwork_count == 7)
	rig.queue_free()
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var combat := CombatSession.new(monster, hero, null, 4277)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280,800)
	view.begin(combat,hero)
	await process_frame
	await process_frame
	var actor := combat.battle_state.get_enemy()
	actor.block_armor = 2
	view._sync_grip_visuals()
	assert(view._grip_visuals.has("enemy"))
	var idle_guard: BattleFigureAnimator = view._grip_visuals["enemy"]
	assert(idle_guard.current_pose == block_pose)
	assert(idle_guard._status_player != null and idle_guard._status_player.is_playing())
	var status_size := BattleRigCanvas.display_size(idle_guard.reference_height, profile, block_pose, idle_guard._status_bounds)
	assert(idle_guard._pose_sprite.size.is_equal_approx(status_size))
	assert(status_size.y > idle_guard.reference_height)
	view._create_impact_layer()
	var animator: BattleFigureAnimator = view._impact_animators["enemy"]
	assert(animator.current_pose == block_pose)
	animator.set_pose(BattleFigureAnimator.WIND_UP,"fallen_hero_meat_shield")
	animator.set_pose(BattleFigureAnimator.STRIKE,"fallen_hero_meat_shield")
	view._display_phase_event({"type":"block", "actor_id":"enemy", "target_id":"enemy", "armor": 2})
	animator.reset()
	assert(animator.current_pose == block_pose)
	assert(animator._status_player.is_playing())
	view._display_phase_event({"type":"block_consumed", "actor_id":"hero", "target_id":"enemy", "armor": 0})
	assert(animator.current_pose == profile.resolve_pose(&"idle"))
	assert(not animator._status_player.is_playing())
	view._display_phase_event({"type":"block", "actor_id":"enemy", "target_id":"enemy", "armor": 2})
	assert(animator.current_pose == block_pose)
	view._display_phase_event({"type":"block_expired", "actor_id":"enemy", "target_id":"enemy"})
	assert(animator.current_pose == profile.resolve_pose(&"idle"))
	view._clear_impact_layer()
	actor.block_armor = 0
	view.queue_free()
	await process_frame
	print("Fallen Hero block stance: OK")
	quit()
