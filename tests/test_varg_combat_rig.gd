extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definition := HeroCatalog.get_hero("volcha")
	var profile := definition.combat_visual_profile
	assert(profile.idle_rig != null)
	var hero := HeroState.new(definition)
	hero.agility = 100
	var enemy := MonsterCatalog.get_monster("skeleton")
	var combat := CombatSession.new(enemy, hero, enemy, 4277)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	await process_frame
	await process_frame
	var portrait := view._hero_portrait
	var viewport := portrait.get_node("CombatIdleViewport") as SubViewport
	var rig := viewport.get_node("VargCombatRig") as CombatRigController
	var idle_rig := rig.get_node("IdleRig") as Node2D
	var skeleton := idle_rig.get_node("Skeleton2D") as Skeleton2D
	var player := rig.player_for(&"idle")
	assert(skeleton.get_bone_count() == 15)
	assert(idle_rig.find_children("*", "Skeleton2D", true, false).size() == 1)
	assert(rig.get_child_count() == 1)
	assert(player.current_animation == "idle" and player.is_playing())
	assert(player.get_animation("idle").loop_mode == Animation.LOOP_LINEAR)
	assert(not rig.has_animation(&"wolf_lunge"))
	assert(rig.has_animation(&"rebound_idle"))
	assert(not rig.has_animation(&"strike_and_rebound"))
	var attack_parts: Array[String] = ["Snarl", "LeadShoulder", "LeadForearm", "LeadGrip", "AttackCape", "AttackEmblem", "AttackTrailing", "SlashArc", "SlashSparks", "GroundDust"]
	var idle_parts: Array[String] = ["wolf_head", "left_arm", "left_knife", "right_arm", "right_knife", "cape"]
	for name in attack_parts:
		assert(idle_rig.find_child(name, true, false) == null)
	for name in idle_parts:
		assert((idle_rig.find_child(name, true, false) as Sprite2D).visible)
	var torso := skeleton.get_node("Pelvis/Torso") as Bone2D
	var foot := skeleton.get_node("Pelvis/NearThigh/NearShin/NearFoot") as Bone2D
	player.seek(0.0, true)
	var foot_position := foot.global_position
	var rotation := torso.rotation
	player.seek(0.75, true)
	assert(not is_equal_approx(torso.rotation, rotation))
	assert(foot.global_position.is_equal_approx(foot_position))
	var texture := portrait.texture as AtlasTexture
	assert(texture.atlas == viewport.get_texture())
	assert(texture.region.position.x > 0.0)
	assert(texture.region.end.x < viewport.size.x)
	assert(texture.get_size().is_equal_approx(BattleFigureLayout.idle_texture(profile).get_size()))
	assert((view._enemy_portrait.texture as AtlasTexture).atlas == (view._enemy_portrait.get_node("CombatIdleViewport") as SubViewport).get_texture())
	view._create_impact_layer()
	var animator: BattleFigureAnimator = view._impact_animators["hero"]
	assert(animator.figure.texture == texture)
	for state in [&"wind_up", &"strike", &"hurt"]:
		animator.set_pose(state)
		assert(animator._pose_sprite.visible)
		assert(animator._pose_sprite.texture == profile.resolve_pose(state).texture)
		assert(animator.figure.self_modulate.a == 0.0)
	animator.reset()
	assert(not animator._pose_sprite.visible and animator.figure.self_modulate.a == 1.0)
	var target: BattleFigureAnimator = view._impact_animators["enemy"]
	var ability_id := "volcha_wolf_lunge"
	var event := {"type": "attack", "actor_id": "hero", "target_id": "enemy", "ability_id": ability_id, "damage": 1, "hp_damage": 1, "hp_after": 5, "hp_max": 6}
	var choreography := BattleMeleeChoreography.new()
	var impacts: Array[int] = []
	var tween := view.create_tween()
	tween.pause()
	assert(animator.queue_melee(tween, target, event, choreography, func() -> void: impacts.append(1)))
	var windup_pose := profile.resolve_pose(&"wind_up", ability_id)
	var strike_pose := profile.resolve_pose(&"strike", ability_id)
	assert(windup_pose != null and strike_pose != null)
	assert(windup_pose.texture != null and strike_pose.texture != null)
	assert(windup_pose.rig_animation.is_empty() and strike_pose.rig_animation.is_empty())
	assert(windup_pose.texture.resource_path == "res://assets/combat_poses/varg/wolf_lunge/wind_up.webp")
	assert(strike_pose.texture.resource_path == "res://assets/combat_poses/varg/wolf_lunge/strike.webp")
	assert(CombatVisualProfile.texture_for(profile, null, &"wind_up", ability_id) == windup_pose.texture)
	assert(CombatVisualProfile.texture_for(profile, null, &"strike", ability_id) == strike_pose.texture)
	assert(windup_pose.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
	assert(strike_pose.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
	var rebound_pose := profile.resolve_pose(&"strike", "volcha_strike_and_rebound")
	assert(rebound_pose.rig_animation.is_empty())
	assert(rebound_pose.texture.resource_path == "res://assets/combat_poses/varg/strike_and_rebound/strike.webp")
	var rebound_windup := profile.resolve_pose(&"wind_up", "volcha_strike_and_rebound")
	assert(rebound_windup.rig_animation.is_empty())
	assert(rebound_windup.texture.resource_path == "res://assets/combat_poses/varg/strike_and_rebound/wind_up.webp")
	assert(rebound_pose.rig_hold_animation.is_empty())
	var status_pose := profile.resolve_status_pose({"volcha_rebound_dodge": {}})
	assert(status_pose != null and status_pose.rig_animation == &"rebound_idle")
	tween.custom_step(choreography.windup_seconds * 0.5)
	assert(animator.state == BattleFigureAnimator.WIND_UP)
	assert(animator.current_pose == windup_pose)
	assert(animator._pose_sprite.texture == windup_pose.texture)
	assert(animator._pose_sprite.size.is_equal_approx(windup_pose.rendered_size(animator.reference_height)))
	assert((animator._pose_sprite.position + CombatVisualPose.point_offset(windup_pose.ground_anchor, animator._pose_sprite.size, false)).is_equal_approx(animator.ground))
	for i in range(100):
		if animator.state == BattleFigureAnimator.STRIKE:
			break
		tween.custom_step(0.01)
	assert(animator.state == BattleFigureAnimator.STRIKE and impacts.size() == 1)
	assert(animator.current_pose == strike_pose and strike_pose.embedded_slash)
	assert(animator._pose_sprite.texture == strike_pose.texture)
	assert(animator._pose_sprite.size.is_equal_approx(strike_pose.rendered_size(animator.reference_height)))
	assert((animator._pose_sprite.position + CombatVisualPose.point_offset(strike_pose.ground_anchor, animator._pose_sprite.size, false)).is_equal_approx(animator.ground))
	for name in attack_parts:
		assert(idle_rig.find_child(name, true, false) == null)
	for name in idle_parts:
		assert((idle_rig.find_child(name, true, false) as Sprite2D).visible)
	assert(target.state == BattleFigureAnimator.HURT)
	tween.custom_step(5.0)
	assert(animator.state == BattleFigureAnimator.IDLE and player.current_animation == "idle" and player.is_playing())
	player.seek(0.0, true)
	assert(is_zero_approx(torso.rotation))
	assert(foot.global_position.is_equal_approx(foot_position))
	assert(not animator._pose_sprite.visible and animator.figure.self_modulate.a == 1.0)
	animator.set_pose(&"strike", ability_id)
	assert(animator._pose_sprite.texture == strike_pose.texture)
	animator.reset()
	animator.update_status_pose("volcha_rebound_dodge", true)
	assert(animator.current_pose == status_pose)
	assert(animator._pose_sprite.texture == viewport.get_texture())
	assert(animator._pose_sprite.visible and animator.figure.self_modulate.a == 0.0)
	animator.set_pose(&"strike", "volcha_strike_and_rebound")
	assert(animator._pose_sprite.texture == rebound_pose.texture)
	animator.reset()
	assert(animator.current_pose == status_pose)
	await process_frame
	await process_frame
	assert(rig.current_animation == "rebound_idle" and rig.is_playing())
	var stance_player := rig.player_for(&"rebound_idle")
	var stance_rig := stance_player.get_parent() as Node2D
	assert(stance_player.get_animation(&"rebound_idle").loop_mode == Animation.LOOP_LINEAR)
	assert(stance_rig.visible and not idle_rig.visible)
	assert(stance_rig.find_children("*", "Skeleton2D", true, false).size() == 1)
	var stance_skeleton := stance_rig.get_node("ReboundPose/Bones") as Skeleton2D
	assert(stance_skeleton.get_bone_count() == 10)
	var torso_joint := stance_skeleton.get_node("Pelvis/Torso") as Bone2D
	var pelvis_joint := stance_skeleton.get_node("Pelvis") as Bone2D
	for bone_name in ["Head", "BackArm", "FrontArm", "Cape"]:
		var joint := torso_joint.get_node(bone_name) as Bone2D
		assert(joint.global_position.distance_to(torso_joint.global_position) / maxf(stance_skeleton.global_transform.get_scale().x, 0.01) < 240.0)
	for bone_name in ["BackLeg", "FrontLeg", "Tail"]:
		var joint := pelvis_joint.get_node(bone_name) as Bone2D
		assert(joint.global_position.distance_to(pelvis_joint.global_position) / maxf(stance_skeleton.global_transform.get_scale().x, 0.01) < 290.0)
	var front_leg_joint := pelvis_joint.get_node("FrontLeg") as Bone2D
	assert(front_leg_joint.global_position.distance_to(torso_joint.global_position) / maxf(stance_skeleton.global_transform.get_scale().x, 0.01) < 210.0)
	var front_shin := front_leg_joint.get_node("FrontShin") as Bone2D
	var shin_sprite := front_shin.get_node("FrontLegSprite") as Sprite2D
	var knee_sprite := front_leg_joint.get_node("Knee") as Sprite2D
	assert(front_shin != null and shin_sprite != null and knee_sprite != null)
	assert(knee_sprite.z_index > shin_sprite.z_index)
	var anchored_sprites := {
		"Pelvis/Tail": "TailSprite",
		"Pelvis/BackLeg": "BackLegSprite",
		"Pelvis/FrontLeg": "Knee",
		"Pelvis/FrontLeg/FrontShin": "FrontLegSprite",
		"Pelvis/Torso": "TorsoSprite",
		"Pelvis/Torso/Cape": "CapeSprite",
		"Pelvis/Torso/BackArm": "BackArmSprite",
		"Pelvis/Torso/Head": "HeadSprite",
		"Pelvis/Torso/FrontArm": "FrontArmSprite"
	}
	for bone_path in anchored_sprites:
		var joint := stance_skeleton.get_node(str(bone_path)) as Bone2D
		var art := joint.get_node(str(anchored_sprites[bone_path])) as Sprite2D
		assert(joint != null and art != null)
		assert(art.get_rect().grow(32.0).has_point(art.to_local(joint.global_position)), str(bone_path))
		assert(joint.global_position.distance_to(art.global_position) / maxf(stance_skeleton.global_transform.get_scale().x, 0.01) < 235.0, str(bone_path))
	var torso_sprite := torso_joint.get_node("TorsoSprite") as Sprite2D
	var resting_torso := torso_sprite.global_position
	var resting_shin := shin_sprite.global_position
	front_shin.rotation = 0.15
	assert(shin_sprite.global_position.distance_to(resting_shin) > 1.0)
	assert(torso_sprite.global_position.distance_to(resting_torso) < 0.1)
	front_shin.rotation = 0.0
	for part_name in ["HeadSprite", "TorsoSprite", "BackArmSprite", "FrontArmSprite", "BackLegSprite", "FrontLegSprite", "CapeSprite", "TailSprite"]:
		var sprite := stance_skeleton.find_child(part_name, true, false) as Sprite2D
		assert(sprite != null and sprite.texture != null and sprite.get_parent() is Bone2D)
	stance_player.seek(0.0, true)
	var head_position := (torso_joint.get_node("Head") as Bone2D).global_position
	stance_player.seek(0.9, true)
	var movement := head_position.distance_to((torso_joint.get_node("Head") as Bone2D).global_position)
	assert(movement > 0.2 and movement < 10.0)
	animator.update_status_pose("volcha_rebound_dodge", false)
	assert(animator.current_pose == profile.idle)
	assert(not animator._pose_sprite.visible and animator.figure.self_modulate.a == 1.0)
	await process_frame
	assert(player.current_animation == "idle" and player.is_playing())
	view._clear_impact_layer()
	assert(player.current_animation == "idle" and player.is_playing())
	for name in attack_parts:
		assert(idle_rig.find_child(name, true, false) == null)
	for name in idle_parts:
		assert((idle_rig.find_child(name, true, false) as Sprite2D).visible)
	for side in ["Far", "Near"]:
		var arm := skeleton.get_node("Pelvis/Torso/" + side + "Arm") as Bone2D
		var dagger := arm.get_node(side + "Dagger") as Bone2D
		assert(arm.find_children("*", "Sprite2D", false, false).size() == 1)
		assert(dagger.find_children("*", "Sprite2D", false, false).size() == 1)
		assert(arm.find_children("*", "Bone2D", true, false).size() == 1)
	for animation_name in player.get_animation_list():
		var animation := player.get_animation(animation_name)
		for track in animation.get_track_count():
			assert(idle_rig.has_node(NodePath(str(animation.track_get_path(track)).get_slice(":", 0))))
	assert(portrait.modulate.a == 1.0)
	var actor := combat.battle_state.get_hero()
	var effect: AbilityEffectDefinition = AbilityCatalog.get_ability("volcha_strike_and_rebound").effects[1]
	actor.apply_status(effect, 0, actor.participant_id, combat.battle_state.round_number)
	view._is_playing_back = false
	view._layout_party_cards()
	var persistent: BattleFigureAnimator = view._grip_visuals.get("hero")
	assert(persistent != null and persistent.current_pose == status_pose)
	assert(persistent.held_ability_id.is_empty())
	assert(rig.assigned_animation == &"rebound_idle")
	view._create_impact_layer()
	var playback: BattleFigureAnimator = view._impact_animators["hero"]
	assert(playback.current_pose == status_pose)
	assert(playback._pose_sprite.texture == viewport.get_texture())
	actor.remove_status(effect.status_id)
	view._update_impact_status_pose({"target_id": "hero", "status_id": effect.status_id}, false)
	assert(playback.current_pose == profile.idle)
	assert(rig.assigned_animation == &"idle")
	view._clear_impact_layer()
	view._layout_party_cards()
	assert(not view._grip_visuals.has("hero"))
	assert(rig.assigned_animation == &"idle")
	view._set_combat_figure(portrait, profile, false)
	assert(portrait.flip_h)
	assert(portrait.get_node("CombatIdleViewport") == viewport)
	assert(portrait.find_children("CombatIdleViewport", "SubViewport", false, false).size() == 1)
	view._set_combat_figure(portrait, HeroCatalog.get_hero("petushan").combat_visual_profile, true)
	assert(portrait.get_node_or_null("CombatIdleViewport") != null and portrait.get_node("CombatIdleViewport") != viewport)
	view.queue_free()
	await process_frame
	print("Varg combat rig: OK")
	quit()
