extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _check_ability_pairs() -> void:
	for hero_id in HeroCatalog.list_ids():
		var hero: HeroDefinition = HeroCatalog.get_hero(hero_id)
		var profile: CombatVisualProfile = hero.combat_visual_profile
		assert(profile != null)
		for ability_id in hero.personal_ability_ids:
			assert(AbilityCatalog.get_ability(ability_id) != null)
			for phase in [&"wind_up", &"strike"]:
				var pose: CombatVisualPose = profile.resolve_pose(phase, ability_id)
				assert(pose != null)
				assert(pose.texture != null or not pose.rig_animation.is_empty())

	for monster_id in MonsterCatalog.list_ids():
		var monster: MonsterDefinition = MonsterCatalog.get_monster(monster_id)
		var profile: CombatVisualProfile = monster.combat_visual_profile
		if profile == null:
			continue
		for ability_id in monster.personal_ability_ids:
			for phase in [&"wind_up", &"strike"]:
				var pose: CombatVisualPose = profile.resolve_pose(phase, ability_id)
				assert(pose != null and (pose.texture != null or not pose.rig_animation.is_empty()))

	var greb: CombatVisualProfile = HeroCatalog.get_hero("petushan").combat_visual_profile
	var reference: Dictionary = {
		"petushan_peck_while_hot": "peck_while_hot",
		"petushan_not_in_brow_but_eye": "not_in_brow_but_eye"
	}
	for ability_id in reference:
		var phases: CombatVisualPoseSet = greb.ability_poses.get(ability_id)
		assert(phases != null and phases.wind_up != null and phases.strike != null)
		assert(phases.wind_up != phases.strike)
		for phase in [&"wind_up", &"strike"]:
			var pose: CombatVisualPose = greb.resolve_pose(phase, ability_id)
			assert(pose == phases.pose_for(phase))
			assert(pose.texture != null and pose.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
			assert(pose.texture.get_width() <= 1024 and pose.texture.get_height() <= 1024)
			assert(pose.texture.resource_path == "res://assets/combat_poses/petushan/%s/%s.png" % [reference[ability_id], phase])
			assert(CombatVisualProfile.texture_for(greb, null, phase, ability_id) == pose.texture)
		assert(phases.wind_up.texture != phases.strike.texture)
	assert(greb.resolve_pose(&"wind_up", "petushan_spur_under_rib") == greb.wind_up)
	assert(greb.resolve_pose(&"strike", "petushan_spur_under_rib") == greb.strike)


func _run() -> void:
	_check_ability_pairs()
	var hero := HeroState.new(HeroCatalog.get_hero("petushan"))
	var combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), hero, null, 908)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	await process_frame
	await process_frame
	view._create_impact_layer()
	var actor: BattleFigureAnimator = view._impact_animators["hero"]
	for ability_id in ["petushan_peck_while_hot", "petushan_not_in_brow_but_eye"]:
		actor.set_pose(BattleFigureAnimator.WIND_UP, ability_id)
		assert(actor.current_pose == actor.profile.ability_poses[ability_id].wind_up)
		assert(actor._pose_sprite.texture == actor.current_pose.texture)
		actor.set_pose(BattleFigureAnimator.STRIKE, ability_id)
		assert(actor.current_pose == actor.profile.ability_poses[ability_id].strike)
		assert(actor._pose_sprite.texture == actor.current_pose.texture)
		actor.reset()

	for ability_id in ["petushan_peck_while_hot", "petushan_not_in_brow_but_eye"]:
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_single_attack({"type": "attack", "actor_id": "hero", "target_id": "enemy", "ability_id": ability_id,
			"damage": 1, "hp_damage": 1, "hp_after": 5, "hp_max": 6})
		view._playback.custom_step(view.clash_windup_seconds * 0.5)
		assert(actor.state == BattleFigureAnimator.WIND_UP)
		assert(actor.current_pose == actor.profile.ability_poses[ability_id].wind_up)
		for step in range(100):
			if actor.state == BattleFigureAnimator.STRIKE:
				break
			view._playback.custom_step(0.02)
		assert(actor.state == BattleFigureAnimator.STRIKE)
		assert(actor.current_pose == actor.profile.ability_poses[ability_id].strike)
		view._playback.custom_step(10.0)
		assert(actor.state == BattleFigureAnimator.IDLE)

	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_clash_animation([{"type": "action_start", "actor_id": "hero", "ability_id": "petushan_feathers_up"}])
	view._playback.custom_step(view.clash_windup_seconds * 0.5)
	assert(actor.state == BattleFigureAnimator.WIND_UP)
	view._playback.custom_step(view.clash_windup_seconds * 0.6)
	assert(actor.state == BattleFigureAnimator.STRIKE)
	view._playback.custom_step(view.clash_hold_seconds + 0.5)
	assert(actor.state == BattleFigureAnimator.IDLE)

	view._playback = view.create_tween()
	view._playback.pause()
	view._queue_clash_animation([
		{"type": "action_start", "actor_id": "hero", "ability_id": "petushan_feathers_up"},
		{"type": "failed", "actor_id": "hero", "ability_id": "petushan_feathers_up"}
	])
	view._playback.custom_step(5.0)
	assert(actor.state == BattleFigureAnimator.IDLE)

	view._clear_impact_layer()
	view.queue_free()
	await process_frame

	var healer := HeroState.new(HeroCatalog.get_hero("luma"))
	var heal_combat := CombatSession.new(MonsterCatalog.get_monster("skeleton"), healer, null, 909)
	var heal_view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(heal_view)
	heal_view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	heal_view.size = Vector2(1280, 800)
	heal_view.begin(heal_combat, healer)
	await process_frame
	await process_frame
	heal_view._create_impact_layer()
	var caster: BattleFigureAnimator = heal_view._impact_animators["hero"]
	assert(AbilityCatalog.get_ability("luma_life_thread").category == AbilityDefinition.Category.SUPPORT)
	heal_view._playback = heal_view.create_tween()
	heal_view._playback.pause()
	heal_view._queue_clash_animation([{"type": "action_start", "actor_id": "hero", "ability_id": "luma_life_thread"}])
	heal_view._playback.custom_step(heal_view.clash_windup_seconds * 0.5)
	assert(caster.state == BattleFigureAnimator.WIND_UP)
	heal_view._playback.custom_step(heal_view.clash_windup_seconds * 0.6)
	assert(caster.state == BattleFigureAnimator.STRIKE)
	heal_view._playback.custom_step(heal_view.clash_hold_seconds + 0.5)
	assert(caster.state == BattleFigureAnimator.IDLE)
	heal_view._clear_impact_layer()
	heal_view.queue_free()
	await process_frame
	print("Ability wind_up and strike visual phases: OK")
	quit()
