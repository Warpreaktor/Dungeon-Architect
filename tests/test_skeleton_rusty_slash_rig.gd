extends SceneTree

const ID := "skeleton_rusty_slash"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(720, 480)]:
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
		var player := BattleFigureLayout.idle_rig_player(view._enemy_portrait)
		var viewport := view._enemy_portrait.get_node("CombatIdleViewport") as SubViewport
		var profile: CombatVisualProfile = enemy.combat_visual_profile
		var poses: CombatVisualPoseSet = profile.ability_poses[ID]
		assert(poses.wind_up.texture != null and poses.wind_up.rig_animation.is_empty())
		assert(poses.strike.texture != null and poses.strike.rig_animation.is_empty() and poses.strike.rig_miss_animation.is_empty())
		assert(poses.strike == profile.strike and poses.wind_up == profile.wind_up)
		var wind_size := poses.wind_up.rendered_size(400.0 * profile.display_scale)
		var strike_size := poses.strike.rendered_size(400.0 * profile.display_scale)
		assert(wind_size.x > 0.0 and strike_size.x > 0.0)
		assert(poses.strike.has_contact_anchor())
		var actor: BattleFigureAnimator = view._impact_animators["enemy"]
		var target: BattleFigureAnimator = view._impact_animators["hero"]
		var other := BattleFigureLayout.idle_rig_player(view._portrait_for_id(BattleState.SUPPORT_ENEMY_ID))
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
			assert(actor.current_pose == poses.wind_up)
			assert(actor.figure.get_node("CombatPose").visible)
			for i in range(500):
				if not impacts.is_empty():
					break
				tween.custom_step(0.005)
			assert(impacts.size() == 1 and actor.state == BattleFigureAnimator.STRIKE)
			assert(actor.current_pose == poses.strike)
			assert(target.state == (BattleFigureAnimator.IDLE if miss else BattleFigureAnimator.HURT))
			assert(absf(impacts[0].y) < 0.2)
			assert(absf(absf(impacts[0].x) - (actor.reference_height * poses.melee_choreography.dodge_gap_fraction if miss else 0.0)) < 0.2)
			tween.custom_step(10.0)
			assert(actor.figure.position.is_equal_approx(actor.home) and player.assigned_animation == &"idle")
			assert(other.assigned_animation == &"idle")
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
		assert(player.assigned_animation == &"idle")
		view.queue_free()
		await process_frame
	print("Rusty slash static poses: authored wind-up/strike textures and combat contact flow OK")
	quit()
