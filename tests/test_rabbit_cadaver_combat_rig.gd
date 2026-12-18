extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var boss := MonsterCatalog.get_monster("rabbit_symbiont")
	var solo := MonsterCatalog.get_monster("rabbit_cadaver").combat_visual_profile
	assert(solo.uses_idle_rig())
	var bone_poses: CombatVisualPoseSet = solo.ability_poses[boss.battle_bond.solo_attack_ability_id]
	assert(bone_poses.wind_up.texture != null and bone_poses.strike.texture != null)
	var protect_poses: CombatVisualPoseSet = solo.ability_poses["rabbit_cadaver_protect"]
	assert(protect_poses.wind_up.texture != null and protect_poses.strike.texture != null)
	var protect_status: CombatVisualPose = solo.status_poses["rabbit_cadaver_protect"]
	assert(protect_status != null and protect_status.texture != null and protect_status.preserve_on_hurt)
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var combat := CombatSession.new(boss, hero, null, 4277)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	await process_frame
	assert(BattleFigureLayout.combat_profile(view._enemy_portrait) == boss.combat_visual_profile)
	var commander_id := combat.battle_state.bond_commander_id
	var split_id := combat.battle_state.battle_bond.split_ability_id
	var mounted_profile := boss.combat_visual_profile
	assert(mounted_profile.resolve_pose(&"wind_up", split_id) != mounted_profile.idle)
	combat.battle_state._bond_change_form(false)
	view._create_impact_layer()
	view._change_bond_visual(false, commander_id, split_id)
	await process_frame
	assert(BattleFigureLayout.combat_profile(view._enemy_portrait) == solo)
	var player := BattleFigureLayout.idle_rig_player(view._enemy_portrait)
	assert(player != null and player.is_playing())
	view._show_bond_landing(commander_id, split_id)
	var landing: BattleFigureAnimator = view._impact_animators[commander_id]
	assert(landing != view._impact_animators[combat.battle_state.bond_guardian_id])
	assert(landing.is_rendering_pose(landing.profile.resolve_pose(&"strike", split_id)))
	player.seek(1.0, true)
	view._reset_bond_landing(commander_id)
	view._clear_impact_layer()
	view._sync_enemy_formation()
	assert(BattleFigureLayout.idle_rig_player(view._enemy_portrait) == player)
	assert(is_equal_approx(player.current_animation_position, 1.0))
	var skeleton := player.get_parent().get_node("Skeleton2D") as Skeleton2D
	assert(skeleton.get_bone_count() == 5)
	player.seek(0.0, true)
	var left := skeleton.get_node("LeftLeg") as Bone2D
	var right := skeleton.get_node("RightLeg") as Bone2D
	var torso := skeleton.get_node("Torso") as Bone2D
	var left_start := left.global_transform
	var right_start := right.global_transform
	var torso_start := torso.position
	player.seek(1.3, true)
	assert(left.global_transform.is_equal_approx(left_start))
	assert(right.global_transform.is_equal_approx(right_start))
	assert(not torso.position.is_equal_approx(torso_start))
	var clip := player.get_animation(&"idle")
	assert(clip.loop_mode == Animation.LOOP_LINEAR)
	for index in clip.get_track_count():
		assert(clip.track_get_key_value(index, 0) == clip.track_get_key_value(index, clip.track_get_key_count(index) - 1))
	combat.battle_state._bond_change_form(true)
	view._sync_enemy_formation()
	assert(BattleFigureLayout.combat_profile(view._enemy_portrait) == boss.combat_visual_profile)
	combat.battle_state._bond_change_form(false)
	view._create_impact_layer()
	view._playback = view.create_tween()
	var split_events: Array[Dictionary] = [
		{"type": "action_start", "actor_id": commander_id, "ability_id": split_id},
		{"type": "bond_form_changed", "actor_id": commander_id, "mounted": false},
	]
	view._queue_clash_animation(split_events)
	await view._playback.finished
	assert(not view._mounted_display)
	assert(view._impact_animators[commander_id] != view._impact_animators[combat.battle_state.bond_guardian_id])
	assert(view._impact_animators[commander_id].state == &"idle")
	assert(BattleFigureLayout.idle_rig_player(view._enemy_portrait).is_playing())
	view._clear_impact_layer()
	print("Rabbit cadaver solo combat idle OK")
	view.queue_free()
	await process_frame
	quit()
