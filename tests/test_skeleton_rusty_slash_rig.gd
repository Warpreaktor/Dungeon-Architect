extends SceneTree

const ID := "skeleton_rusty_slash"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(720, 480)]:
		var hero := HeroState.new(HeroCatalog.get_hero("burolom"))
		var enemy := MonsterCatalog.get_monster("skeleton")
		var monsters: Array[MonsterDefinition] = [enemy, enemy]
		var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
		root.add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		view.size = dimensions
		view.begin(CombatSession.for_encounter(monsters, hero, 4277, [hero]), hero)
		await process_frame
		await process_frame
		var player := (BattleFigureLayout.rig_playback(view._enemy_portrait) as CombatRigController)
		var profile := enemy.combat_visual_profile
		var poses: CombatVisualPoseSet = profile.ability_poses[ID]
		assert(poses.wind_up.texture != null and poses.strike.texture != null)
		assert(poses.wind_up.rig_animation.is_empty() and poses.strike.rig_animation.is_empty())
		assert(poses.strike.rig_miss_animation.is_empty())
		assert(poses.strike == profile.strike and poses.wind_up == profile.wind_up)
		assert(not player.has_animation(&"rusty_slash") and not player.has_animation(&"rusty_slash_miss"))
		view._create_impact_layer()
		var actor: BattleFigureAnimator = view._impact_animators["enemy"]
		var target: BattleFigureAnimator = view._impact_animators["hero"]
		var other := (BattleFigureLayout.rig_playback(view._portrait_for_id(BattleState.SUPPORT_ENEMY_ID)) as CombatRigController)
		var state := view.current_battle_state()
		var snapshot := [state.rng.state, state.events.size(), state.get_hero().health]
		for miss in [false, true]:
			var event := {"type": "attack", "actor_id": "enemy", "target_id": "hero", "ability_id": ID,
				"damage": 0 if miss else 2, "hp_damage": 0 if miss else 2, "dodged": miss}
			var impacts: Array[Vector2] = []
			var tween := view.create_tween()
			tween.pause()
			assert(actor.queue_melee(tween, target, event, view.melee_choreography, func() -> void:
				impacts.append(target.visible_point(actor.target_contact_point(target.current_pose, poses.strike)) - actor.visible_point(poses.strike.contact_anchor))))
			tween.custom_step(poses.melee_choreography.windup_seconds * 0.9)
			assert(impacts.is_empty() and actor.state == BattleFigureAnimator.WIND_UP)
			assert(actor._pose_sprite.visible and actor._pose_sprite.texture == poses.wind_up.texture)
			assert(not player.is_playing())
			for i in range(500):
				if not impacts.is_empty():
					break
				tween.custom_step(0.005)
			assert(impacts.size() == 1 and actor.state == BattleFigureAnimator.STRIKE)
			assert(actor._pose_sprite.visible and actor._pose_sprite.texture == poses.strike.texture)
			assert(not player.is_playing())
			assert(target.state == (BattleFigureAnimator.IDLE if miss else BattleFigureAnimator.HURT))
			assert(absf(impacts[0].y) < 0.2)
			assert(absf(absf(impacts[0].x) - (actor.reference_height * poses.melee_choreography.dodge_gap_fraction if miss else 0.0)) < 0.2)
			tween.custom_step(10.0)
			assert(actor.figure.position.is_equal_approx(actor.home) and player.assigned_animation == &"idle")
			assert(not actor._pose_sprite.visible and other.assigned_animation == &"idle")
			assert(player.is_playing())
		assert(snapshot == [state.rng.state, state.events.size(), state.get_hero().health])
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_single_attack({"type":"attack", "actor_id":"enemy", "target_id":"hero", "ability_id":ID, "damage":1,"hp_damage":1})
		for i in range(500):
			if is_instance_valid(view._active_impact_effect):
				break
			view._playback.custom_step(0.005)
		assert(is_instance_valid(view._active_impact_effect) and not view._active_impact_effect.show_slash)
		view._cancel_playback()
		assert(player.assigned_animation == &"idle" and not actor._pose_sprite.visible and player.is_playing())
		view.queue_free()
		await process_frame
	print("Rusty slash: static poses, hit/miss, contact and interruption OK")
	quit()
