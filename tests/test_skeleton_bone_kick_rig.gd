extends SceneTree

const ID := "skeleton_bone_kick"

func _initialize() -> void:
	call_deferred("_run")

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
		var player := (BattleFigureLayout.rig_playback(view._enemy_portrait) as CombatRigController)
		var rig := player.player_for(&"bone_kick").get_parent()
		var kick := rig.get_node("BoneKickRig") as Node2D
		var idle := rig.get_node("Skeleton2D") as Skeleton2D
		var thigh := kick.find_child("KickThigh", true, false) as Bone2D
		var shin := kick.find_child("KickShin", true, false) as Bone2D
		var foot := kick.find_child("KickFoot", true, false) as Bone2D
		var support := kick.find_child("SupportFoot", true, false) as Bone2D
		assert(shin.get_parent() == thigh and foot.get_parent() == shin)
		var support_shin := kick.find_child("SupportShin", true, false) as Bone2D
		var leg_segments: Array[Bone2D] = [thigh, shin, foot, support_shin.get_parent() as Bone2D, support_shin, support]
		var segment_scales: Array[Vector2] = []
		player.play(&"bone_kick")
		player.pause()
		player.seek(0.42, true)
		var thigh_length := shin.position.length()
		var shin_length := foot.position.length()
		for segment in leg_segments:
			segment_scales.append((segment.get_node("Art") as Sprite2D).scale)
		for clip in [&"bone_kick", &"bone_kick_miss"]:
			player.play(clip)
			player.pause()
			for frame in range(101):
				player.seek(float(frame) / 100.0, true)
				assert(absf(shin.position.length() - thigh_length) < 0.01)
				assert(absf(foot.position.length() - shin_length) < 0.01)
				assert(absf(support_shin.position.length() - thigh_length) < 0.01)
				assert(absf(support.position.length() - shin_length) < 0.01)
				for i in range(leg_segments.size()):
					assert((leg_segments[i].get_node("Art") as Sprite2D).scale.is_equal_approx(segment_scales[i]))
		player.play(&"bone_kick")
		player.pause()
		player.seek(0.42, true)
		var bent := absf((shin.global_position - thigh.global_position).angle_to(foot.global_position - shin.global_position))
		var plant := support.global_position
		var raised := shin.global_position
		player.seek(0.60, true)
		var straight := absf((shin.global_position - thigh.global_position).angle_to(foot.global_position - shin.global_position))
		assert(kick.visible and not idle.visible and bent > 1.0 and straight < 0.30)
		assert(shin.global_position.y > raised.y + 80.0 and foot.global_position.x < shin.global_position.x - 75.0)
		assert(plant.distance_to(support.global_position) < 0.1)
		player.play(&"idle")
		player.advance(0.0)
		assert(player.player_for(&"idle").get_parent().is_visible_in_tree() and not kick.is_visible_in_tree())
		view._create_impact_layer()
		var actor: BattleFigureAnimator = view._impact_animators["enemy"]
		var target: BattleFigureAnimator = view._impact_animators["hero"]
		var poses: CombatVisualPoseSet = actor.profile.ability_poses[ID]
		var timing := poses.melee_choreography
		var other := (BattleFigureLayout.rig_playback(view._portrait_for_id(BattleState.SUPPORT_ENEMY_ID)) as CombatRigController)
		var snapshot := [state.rng.state, state.events.size(), state.get_hero().current_energy(), state.get_hero().health]
		for miss in [false, true]:
			var event := {"type": "attack", "actor_id": "enemy", "target_id": "hero", "ability_id": ID,
				"energy_loss": 0 if miss else 1, "energy_after": 2, "damage": 0, "hp_damage": 0, "dodged": miss}
			var impacts: Array[Vector2] = []
			var tween := view.create_tween()
			tween.pause()
			assert(actor.queue_melee(tween, target, event, view.melee_choreography, func() -> void:
				impacts.append(target.visible_point(actor.target_contact_point(target.current_pose, poses.strike)) - actor.visible_point(poses.strike.contact_anchor))
			))
			tween.custom_step(timing.windup_seconds * 0.9)
			assert(actor.state == BattleFigureAnimator.WIND_UP and kick.visible and impacts.is_empty())
			assert(player.assigned_animation == (&"bone_kick_miss" if miss else &"bone_kick"))
			for i in range(500):
				if not impacts.is_empty():
					break
				tween.custom_step(0.005)
			assert(impacts.size() == 1 and actor.state == BattleFigureAnimator.STRIKE and kick.visible)
			assert(target.state == (BattleFigureAnimator.IDLE if miss else BattleFigureAnimator.HURT))
			assert(absf(impacts[0].y) < 0.2)
			assert(absf(absf(impacts[0].x) - (actor.reference_height * timing.dodge_gap_fraction if miss else 0.0)) < 0.2)
			tween.custom_step(10.0)
			assert(actor.figure.position.is_equal_approx(actor.home) and player.player_for(&"idle").get_parent().is_visible_in_tree() and not kick.is_visible_in_tree())
			assert(player.assigned_animation == &"idle" and other.assigned_animation == &"idle")
		assert(snapshot == [state.rng.state, state.events.size(), state.get_hero().current_energy(), state.get_hero().health])
		view._playback = view.create_tween()
		view._playback.pause()
		var before_energy: int = view._visible_energy["hero"]
		view._queue_single_attack({"type":"attack", "actor_id":"enemy", "target_id":"hero", "ability_id":ID,
			"energy_loss":1,"energy_after":before_energy - 1,"hp_damage":0})
		assert(int(view._visible_energy["hero"]) == before_energy)
		for i in range(500):
			if is_instance_valid(view._active_impact_effect):
				break
			view._playback.custom_step(0.005)
		assert(is_instance_valid(view._active_impact_effect) and not view._active_impact_effect.show_slash)
		assert(int(view._visible_energy["hero"]) == before_energy - 1)
		view._cancel_playback()
		assert(player.assigned_animation == &"idle" and player.player_for(&"idle").get_parent().is_visible_in_tree() and not kick.is_visible_in_tree())
		view.queue_free()
		await process_frame
	print("Bone kick rig: knee, heel, contact, miss, recovery, energy display and isolation OK")
	quit()
