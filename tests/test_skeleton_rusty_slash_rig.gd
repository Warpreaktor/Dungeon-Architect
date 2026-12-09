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
		var viewport := view._enemy_portrait.get_node("CombatIdleViewport") as SubViewport
		var rig := player.player_for(&"rusty_slash").get_parent()
		var skeleton := rig.get_node("Skeleton2D") as Skeleton2D
		var attack_rig := rig.get_node("RustyRig") as Skeleton2D
		var sword := attack_rig.find_child("Sword", true, false) as Bone2D
		var first_hand := attack_rig.find_child("HandA", true, false) as Bone2D
		var second_hand := attack_rig.find_child("HandB", true, false) as Bone2D
		var tip := sword.get_node("Tip") as Marker2D
		var head := attack_rig.find_child("Head", true, false) as Bone2D
		var rear_foot := attack_rig.find_child("RearFoot", true, false) as Bone2D
		var trail := rig.get_node("RustyTrail") as Sprite2D
		var dust := rig.get_node("RustyImpact") as Sprite2D
		assert(attack_rig.get_bone_count() >= 20)
		var wind_attachments := ["WindScarf", "WindShoulder", "WindTabard", "WindCapeMiddle", "WindCapeEnd"]
		var strike_attachments := ["StrikeScarf", "StrikeShoulder", "StrikeTabard", "StrikeCapeLower", "StrikeCapeMiddle", "StrikeCapeSmall", "StrikeCapeTorn", "StrikeCapeEdge"]
		for attachment_name in wind_attachments + strike_attachments:
			var attachment := attack_rig.find_child(attachment_name, true, false) as Node2D
			assert(attachment != null and attachment.get_parent() is Bone2D)
			assert(attachment.get_node("Sprite") is Sprite2D)
		for sprite in attack_rig.find_children("*", "Sprite2D", true, false):
			var texture_path: String = sprite.texture.resource_path
			assert(texture_path.begins_with("res://assets/combat_poses/skeleton/rusty_slash/windup/") or texture_path.begins_with("res://assets/combat_poses/skeleton/rusty_slash/strike/") or texture_path == "res://assets/combat_poses/skeleton/idle_rig/neck.png")
		assert(first_hand.get_parent() == sword and second_hand.get_parent() == sword)
		assert(player.has_animation(&"rusty_slash") and player.has_animation(&"rusty_slash_miss"))
		var profile := enemy.combat_visual_profile
		var poses: CombatVisualPoseSet = profile.ability_poses[ID]
		assert(poses.wind_up.texture == null and poses.strike.texture == null)
		assert(poses.strike == profile.strike and poses.wind_up == profile.wind_up)
		for miss in [false, true]:
			var clip := poses.strike.rig_miss_animation if miss else poses.strike.rig_animation
			player.play(clip)
			player.pause()
			var duration := player.get_animation(clip).length
			for frame in range(201):
				player.seek(duration * frame / 200.0, true)
				assert(first_hand.position.length() < 1.0)
				assert(second_hand.position.length() > 25.0 and second_hand.position.length() < 130.0)
				assert(Rect2(Vector2.ZERO, Vector2(viewport.size)).has_point(tip.global_position))
				if miss:
					assert(is_zero_approx(dust.modulate.a))
			player.seek(duration * poses.wind_up.rig_progress, true)
			assert(attack_rig.visible and is_equal_approx(attack_rig.modulate.a, 1.0))
			assert(is_zero_approx(skeleton.modulate.a))
			assert(tip.global_position.y < head.global_position.y)
			for attachment_name in wind_attachments:
				assert(is_equal_approx(attack_rig.find_child(attachment_name, true, false).modulate.a, 1.0))
			for attachment_name in strike_attachments:
				assert(is_zero_approx(attack_rig.find_child(attachment_name, true, false).modulate.a))
			var raised_grip := sword.global_position
			var raised_head := head.global_position
			player.seek(duration * poses.strike.rig_progress, true)
			assert(sword.global_position.y > raised_grip.y + 250.0)
			assert(head.global_position.x < raised_head.x - 100.0)
			assert(tip.global_position.y > head.global_position.y + 400.0)
			assert(rear_foot.global_position.x > head.global_position.x)
			assert(tip.global_position.distance_to(poses.strike.contact_anchor * Vector2(viewport.size)) < 2.0)
			assert(trail.modulate.a > 0.9)
			for attachment_name in strike_attachments:
				assert(is_equal_approx(attack_rig.find_child(attachment_name, true, false).modulate.a, 1.0))
			for attachment_name in wind_attachments:
				assert(is_zero_approx(attack_rig.find_child(attachment_name, true, false).modulate.a))
			assert(is_zero_approx(dust.modulate.a) if miss else dust.modulate.a > 0.9)
			player.seek(duration, true)
			assert(is_zero_approx(attack_rig.modulate.a) and is_equal_approx(skeleton.modulate.a, 1.0))
		player.play(poses.strike.rig_animation)
		player.seek(player.get_animation(poses.strike.rig_animation).length * 0.70, true)
		player.play(&"bone_kick")
		player.seek(0.0, true)
		assert(not attack_rig.is_visible_in_tree())
		assert(not trail.is_visible_in_tree() and not dust.is_visible_in_tree())
		player.play(&"idle")
		player.advance(0.0)
		assert(player.player_for(&"idle").get_parent().is_visible_in_tree())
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
			for i in range(500):
				if not impacts.is_empty():
					break
				tween.custom_step(0.005)
			assert(impacts.size() == 1 and actor.state == BattleFigureAnimator.STRIKE)
			assert(player.assigned_animation == (poses.strike.rig_miss_animation if miss else poses.strike.rig_animation))
			assert(target.state == (BattleFigureAnimator.IDLE if miss else BattleFigureAnimator.HURT))
			assert(absf(impacts[0].y) < 0.2)
			assert(absf(absf(impacts[0].x) - (actor.reference_height * poses.melee_choreography.dodge_gap_fraction if miss else 0.0)) < 0.2)
			tween.custom_step(10.0)
			assert(actor.figure.position.is_equal_approx(actor.home) and player.assigned_animation == &"idle")
			assert(not attack_rig.is_visible_in_tree() and other.assigned_animation == &"idle")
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
		assert(player.assigned_animation == &"idle" and not attack_rig.is_visible_in_tree() and not trail.is_visible_in_tree())
		view.queue_free()
		await process_frame
	print("Rusty slash: two-hand grip, authored pose trajectory, hit/miss, contact and interruption OK")
	quit()
