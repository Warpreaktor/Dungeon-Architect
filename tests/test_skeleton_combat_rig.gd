extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _make_view(hero: HeroState, enemy: MonsterDefinition, count: int) -> BattleView:
	var monsters: Array[MonsterDefinition] = []
	for index in range(count):
		monsters.append(enemy)
	var combat := CombatSession.for_encounter(monsters, hero, 4277, [hero])
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	return view


func _run() -> void:
	var definition := MonsterCatalog.get_monster("skeleton")
	var profile := definition.combat_visual_profile
	assert(profile.idle_rig != null and profile.idle_rig_enabled)
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	hero.agility = 100
	var view := _make_view(hero, definition, 4)
	await process_frame
	await process_frame
	var state := view.current_battle_state()
	var original_rng := state.rng.state
	var original_events := state.events.size()
	var original_health := state.get_enemy().health
	var portrait := view._enemy_portrait
	var viewport := portrait.get_node("CombatIdleViewport") as SubViewport
	var player := viewport.get_node("SkeletonCombatRig") as CombatRigController
	var skeleton := player.player_for(&"idle").get_parent().get_node("Skeleton2D") as Skeleton2D
	assert(not portrait.flip_h)
	assert(skeleton.get_bone_count() == 23)
	assert(player.current_animation == &"idle" and player.is_playing())
	var animation := player.get_animation(&"idle")
	assert(animation.loop_mode == Animation.LOOP_LINEAR)
	for index in range(animation.get_track_count()):
		assert(animation.track_get_key_value(index, 0) == animation.track_get_key_value(index, animation.track_get_key_count(index) - 1))
	var foot_right := skeleton.find_child("RightFoot", true, false) as Bone2D
	var foot_left := skeleton.find_child("LeftFoot", true, false) as Bone2D
	var hand := skeleton.find_child("RightHand", true, false) as Bone2D
	var sword := skeleton.find_child("Sword", true, false) as Bone2D
	var free_hand := skeleton.find_child("LeftHand", true, false) as Bone2D
	var head := skeleton.find_child("Head", true, false) as Bone2D
	var cape := skeleton.find_child("CapeUpper", true, false) as Bone2D
	assert(sword.get_parent() == hand)
	assert(not free_hand.is_ancestor_of(sword))
	player.seek(0.0, true)
	var feet := [foot_right.global_position, foot_left.global_position]
	var head_rest := head.rotation
	var cape_rest := cape.rotation
	var sword_rest := hand.global_transform.affine_inverse() * sword.global_transform
	var head_moved := false
	var cape_moved := false
	for index in range(25):
		player.seek(animation.length * index / 25.0, true)
		assert(foot_right.global_position.is_equal_approx(feet[0]))
		assert(foot_left.global_position.is_equal_approx(feet[1]))
		assert((hand.global_transform.affine_inverse() * sword.global_transform).is_equal_approx(sword_rest))
		head_moved = head_moved or not is_equal_approx(head.rotation, head_rest)
		cape_moved = cape_moved or not is_equal_approx(cape.rotation, cape_rest)
	assert(head_moved and cape_moved)
	var other := view._portrait_for_id(BattleState.SUPPORT_ENEMY_ID)
	var other_player := BattleFigureLayout.rig_playback(other) as CombatRigController
	assert(other_player != null and other_player != player)
	other_player.seek(0.35, true)
	player.seek(0.9, true)
	assert(is_equal_approx(other_player.current_animation_position, 0.35))
	view._sync_enemy_formation()
	assert(portrait.get_node("CombatIdleViewport") == viewport)
	assert(is_equal_approx(player.current_animation_position, 0.9))
	view._create_impact_layer()
	var animator: BattleFigureAnimator = view._impact_animators["enemy"]
	for pose in [&"wind_up", &"strike", &"hurt"]:
		animator.set_pose(pose)
		assert(animator.is_rendering_pose(profile.resolve_pose(pose)))
		assert(not player.is_playing())
		animator.reset()
		assert(player.is_playing() and player.assigned_animation == &"idle")
		assert(not animator._pose_sprite.visible)
	animator.mark_defeated()
	assert(not player.is_playing())
	view._clear_impact_layer()
	assert(not player.is_playing())
	assert(state.rng.state == original_rng and state.events.size() == original_events and state.get_enemy().health == original_health)
	var disabled := profile.duplicate() as CombatVisualProfile
	disabled.idle_rig_enabled = false
	view._set_combat_figure(portrait, disabled, false)
	var fallback_viewport := portrait.get_node_or_null("CombatIdleViewport") as SubViewport
	assert(fallback_viewport != null and fallback_viewport.get_child(0) is CombatPoseScene)
	assert((portrait.texture as AtlasTexture).atlas == fallback_viewport.get_texture())
	var fallback := BattleFigureAnimator.new(portrait, profile)
	fallback.set_pose(&"wind_up", "skeleton_bone_kick")
	assert(fallback.current_pose == profile.resolve_pose(&"wind_up", "skeleton_bone_kick") and fallback._pose_sprite.visible)
	assert(fallback.is_rendering_pose(fallback.current_pose))
	fallback.set_pose(&"strike", "skeleton_grave_stare")
	assert(fallback.current_pose == profile.resolve_pose(&"strike", "skeleton_grave_stare") and fallback._pose_sprite.visible)
	fallback.set_pose(&"hurt")
	assert(fallback.current_pose == profile.hurt and fallback._pose_sprite.visible)
	assert(fallback.is_rendering_pose(profile.hurt))
	fallback.dispose()
	var faster := profile.duplicate() as CombatVisualProfile
	faster.idle_rig_speed = 2.0
	view._set_combat_figure(portrait, faster, false)
	assert(is_equal_approx((BattleFigureLayout.rig_playback(portrait) as CombatRigController).speed_scale, 2.0))
	view.queue_free()
	await process_frame
	view = _make_view(hero, definition, 1)
	await process_frame
	await process_frame
	assert((BattleFigureLayout.rig_playback(view._enemy_portrait) as CombatRigController).is_playing())
	view.queue_free()
	await process_frame
	print("Skeleton combat rig: OK")
	quit()
