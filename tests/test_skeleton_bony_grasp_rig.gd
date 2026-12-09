extends SceneTree

const ABILITY_ID := "skeleton_bony_grip"


func _initialize() -> void:
	call_deferred("_run")


func _check_turn_and_fall(player: CombatRigController, skeleton: Skeleton2D) -> void:
	var pelvis := skeleton.find_child("Pelvis", true, false) as Bone2D
	var chest := skeleton.find_child("Chest", true, false) as Bone2D
	var head := skeleton.find_child("Head", true, false) as Bone2D
	var left_hand := skeleton.find_child("LeftHand", true, false) as Bone2D
	var feet: Array[Bone2D] = [skeleton.find_child("LeftFoot", true, false), skeleton.find_child("RightFoot", true, false)]
	var rest_sprite := skeleton.find_child("head", true, false) as Sprite2D
	var profile_sprite := skeleton.find_child("Grasp_head_helmet", true, false) as Sprite2D
	var rest_scale := rest_sprite.scale
	var rest_position := rest_sprite.position
	for clip in [&"bony_grasp", &"bony_grasp_miss"]:
		player.play(clip)
		player.pause()
		player.seek(0.1298, true)
		var landmarks := [pelvis.global_position, head.global_position, left_hand.global_position]
		assert(rest_sprite.visible and not profile_sprite.visible)
		player.seek(0.1302, true)
		assert(profile_sprite.visible and not rest_sprite.visible)
		assert(pelvis.global_position.distance_to(landmarks[0]) < 8.0)
		assert(head.global_position.distance_to(landmarks[1]) < 8.0)
		assert(left_hand.global_position.distance_to(landmarks[2]) < 8.0)
		player.seek(0.455, true)
		var air_chest := chest.global_position
		var air_pelvis := pelvis.global_position
		assert(absf(air_chest.y - air_pelvis.y) < 70.0)
		assert(absf(air_chest.x - air_pelvis.x) > 160.0)
		for foot in feet:
			assert(foot.global_position.y < air_chest.y and foot.global_position.y < 800.0)
		player.seek(0.56, true)
		assert(chest.global_position.y - air_chest.y > 110.0)
		assert(absf(chest.global_position.y - pelvis.global_position.y) < 70.0)
		var far_foot_y := feet[1].global_position.y
		player.seek(0.66, true)
		assert(feet[1].global_position.y > far_foot_y + 20.0)
		player.play(&"idle")
		player.advance(0.0)
		var idle := player.player_for(&"idle").get_parent().get_node("Skeleton2D")
		var restored := idle.find_child(rest_sprite.name, true, false) as Sprite2D
		assert(restored.is_visible_in_tree() and not profile_sprite.is_visible_in_tree())
		assert(restored.scale.is_equal_approx(rest_scale))
		assert(restored.position.is_equal_approx(rest_position))


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(640, 360)]:
		var hero := HeroState.new(HeroCatalog.get_hero("volcha"))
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
		var before := [state.rng.state, state.events.duplicate(true), state.get_hero().health, state.get_enemy().health]
		var viewport := view._enemy_portrait.get_node("CombatIdleViewport") as SubViewport
		var player := viewport.get_child(0) as CombatRigController
		var rig := player.player_for(&"bony_grasp").get_parent()
		var skeleton := rig.get_node("Skeleton2D") as Skeleton2D
		var other := (BattleFigureLayout.rig_playback(view._portrait_for_id(BattleState.SUPPORT_ENEMY_ID)) as CombatRigController)
		assert(skeleton.get_bone_count() == 24 and other != player)
		var hand := skeleton.find_child("RightHand", true, false) as Bone2D
		var sword := skeleton.find_child("Sword", true, false) as Bone2D
		var claw := skeleton.find_child("LeftHand", true, false) as Bone2D
		var pelvis := skeleton.find_child("Pelvis", true, false) as Bone2D
		var finger := rig.find_child("Grasp_finger_top", true, false) as Sprite2D
		var dust := rig.get_node("GraspDust") as Sprite2D
		assert(sword.get_parent() == hand and finger.get_parent() == claw)
		assert(not view._enemy_portrait.flip_h)
		_check_turn_and_fall(player, skeleton)
		view._create_impact_layer()
		var actor: BattleFigureAnimator = view._impact_animators["enemy"]
		var target: BattleFigureAnimator = view._impact_animators["hero"]
		var poses: CombatVisualPoseSet = actor.profile.ability_poses[ABILITY_ID]
		var timing := poses.melee_choreography
		for miss in [false, true]:
			var event := {"type": "attack", "actor_id": "enemy", "target_id": "hero", "ability_id": ABILITY_ID,
				"damage": 0 if miss else 1, "hp_damage": 0 if miss else 1, "missed": miss}
			var impacts: Array[Vector2] = []
			var tween := view.create_tween()
			tween.pause()
			assert(actor.queue_melee(tween, target, event, view.melee_choreography, func() -> void:
				var contact := actor.visible_point(poses.strike.contact_anchor)
				var leg := target.visible_point(actor.target_contact_point(target.current_pose, poses.strike))
				impacts.append(leg - contact)
			))
			tween.custom_step(timing.windup_seconds * 0.5)
			assert(actor.state == BattleFigureAnimator.WIND_UP and impacts.is_empty())
			assert(actor._pose_sprite.texture == viewport.get_texture())
			assert(player.assigned_animation == (&"bony_grasp_miss" if miss else &"bony_grasp"))
			for index in range(500):
				if not impacts.is_empty():
					break
				tween.custom_step(0.005)
			assert(impacts.size() == 1 and actor.state == BattleFigureAnimator.STRIKE)
			assert(absf(pelvis.rotation) > 0.8 and dust.visible)
			assert(finger.visible and (is_zero_approx(finger.rotation) if miss else absf(finger.rotation) > 0.1))
			assert(sword.get_parent() == hand and (hand.global_transform.affine_inverse() * sword.global_transform).origin.length() > 0.0)
			assert(target.state == (BattleFigureAnimator.IDLE if miss else BattleFigureAnimator.HURT))
			assert(absf(impacts[0].y) < 0.2)
			assert(absf(absf(impacts[0].x) - (actor.reference_height * timing.dodge_gap_fraction if miss else 0.0)) < 0.2)
			tween.custom_step(10.0)
			assert(impacts.size() == 1 and player.assigned_animation == &"idle" and player.is_playing())
			assert(not finger.is_visible_in_tree() and not dust.is_visible_in_tree() and player.player_for(&"idle").get_parent().is_visible_in_tree())
			assert(actor.figure.position.is_equal_approx(actor.home))
			assert(other.assigned_animation == &"idle")
		# The real presentation pipeline uses the same event, including effect suppression.
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_single_attack({"type": "attack", "actor_id": "enemy", "target_id": "hero", "ability_id": ABILITY_ID, "hp_damage": 1})
		for index in range(500):
			if is_instance_valid(view._active_impact_effect):
				break
			view._playback.custom_step(0.005)
		assert(is_instance_valid(view._active_impact_effect) and not view._active_impact_effect.show_visual)
		view._cancel_playback()
		assert(player.assigned_animation == &"idle" and player.is_playing() and not dust.is_visible_in_tree() and not finger.is_visible_in_tree())
		assert(state.rng.state == before[0] and state.events == before[1])
		assert(state.get_hero().health == before[2] and state.get_enemy().health == before[3])
		view.queue_free()
		await process_frame
	print("Skeleton bony grasp: hit, miss, contact, recovery and cancellation OK")
	quit()
