extends SceneTree

const ID := "skeleton_bone_kick"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(640, 360)]:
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
		assert(not player.has_animation(&"bone_kick") and not player.has_animation(&"bone_kick_miss"))
		assert(player.has_animation(&"idle") and not player.has_animation(&"bone_ram"))
		view._create_impact_layer()
		var actor: BattleFigureAnimator = view._impact_animators["enemy"]
		var target: BattleFigureAnimator = view._impact_animators["hero"]
		var poses: CombatVisualPoseSet = actor.profile.ability_poses[ID]
		var timing := poses.melee_choreography
		assert(poses.wind_up.texture.resource_path == "res://assets/combat_poses/skeleton/bone_kick/wind_up.webp")
		assert(poses.strike.texture.resource_path == "res://assets/combat_poses/skeleton/bone_kick/strike.webp")
		assert(poses.wind_up.rig_animation.is_empty() and poses.strike.rig_animation.is_empty())
		assert(poses.strike.rig_miss_animation.is_empty() and poses.strike.has_contact_anchor())
		for pose in [poses.wind_up, poses.strike]:
			assert(pose.texture.get_image().detect_alpha() != Image.ALPHA_NONE)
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
			assert(actor.state == BattleFigureAnimator.WIND_UP and impacts.is_empty())
			assert(actor._pose_sprite.visible and actor._pose_sprite.texture == poses.wind_up.texture)
			assert(not player.is_playing())
			assert((actor._pose_sprite.position + CombatVisualPose.point_offset(poses.wind_up.ground_anchor, actor._pose_sprite.size, actor.figure.flip_h)).is_equal_approx(actor.ground))
			for i in range(500):
				if not impacts.is_empty():
					break
				tween.custom_step(0.005)
			assert(impacts.size() == 1 and actor.state == BattleFigureAnimator.STRIKE)
			assert(actor._pose_sprite.visible and actor._pose_sprite.texture == poses.strike.texture)
			assert(not player.is_playing())
			assert((actor._pose_sprite.position + CombatVisualPose.point_offset(poses.strike.ground_anchor, actor._pose_sprite.size, actor.figure.flip_h)).is_equal_approx(actor.ground))
			assert(target.state == (BattleFigureAnimator.IDLE if miss else BattleFigureAnimator.HURT))
			assert(absf(impacts[0].y) < 0.2)
			assert(absf(absf(impacts[0].x) - (actor.reference_height * timing.dodge_gap_fraction if miss else 0.0)) < 0.2)
			tween.custom_step(10.0)
			assert(actor.figure.position.is_equal_approx(actor.home) and player.player_for(&"idle").get_parent().is_visible_in_tree() and not actor._pose_sprite.visible and player.is_playing())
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
		assert(player.assigned_animation == &"idle" and player.player_for(&"idle").get_parent().is_visible_in_tree() and not actor._pose_sprite.visible and player.is_playing())
		view.queue_free()
		await process_frame
	print("Bone kick: static poses, heel contact, miss, recovery, energy display and isolation OK")
	quit()
