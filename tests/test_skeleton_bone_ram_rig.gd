extends SceneTree

const ID := "skeleton_bone_ram"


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
		var before := [state.rng.state, state.events.duplicate(true), state.get_hero().health, state.get_enemy().health]
		var viewport := view._enemy_portrait.get_node("CombatIdleViewport") as SubViewport
		var player := viewport.get_child(0) as CombatRigController
		var rig := player.player_for(&"bone_ram").get_parent()
		var skeleton := rig.get_node("Skeleton2D") as Skeleton2D
		var other := (BattleFigureLayout.rig_playback(view._portrait_for_id(BattleState.SUPPORT_ENEMY_ID)) as CombatRigController)
		assert(skeleton.get_bone_count() == 24 and other != player)
		var hand := skeleton.find_child("RightHand", true, false) as Bone2D
		var sword := skeleton.find_child("Sword", true, false) as Bone2D
		var blade := rig.find_child("Ram_strike_sword", true, false) as Sprite2D
		var windup := rig.find_child("Ram_windup_head_helmet", true, false) as Sprite2D
		var strike := rig.find_child("Ram_strike_head_helmet", true, false) as Sprite2D
		var dust := rig.get_node("RamDust") as Sprite2D
		var right_foot := skeleton.find_child("RightFoot", true, false) as Bone2D
		assert(sword.get_parent() == hand and blade.get_parent() == sword)
		assert(not view._enemy_portrait.flip_h)
		player.play(&"bone_ram")
		player.pause()
		player.seek(0.25, true)
		assert(windup.visible and not strike.visible and not dust.visible)
		var standing := right_foot.global_position.y
		player.seek(0.49, true)
		assert(strike.visible and not windup.visible and blade.visible and dust.visible)
		assert(right_foot.global_position.y < standing - 10.0)
		player.play(&"idle")
		player.advance(0.0)
		assert(not windup.is_visible_in_tree() and not strike.is_visible_in_tree() and not dust.is_visible_in_tree() and not blade.is_visible_in_tree())
		view._create_impact_layer()
		var actor: BattleFigureAnimator = view._impact_animators["enemy"]
		var target: BattleFigureAnimator = view._impact_animators["hero"]
		var poses: CombatVisualPoseSet = actor.profile.ability_poses[ID]
		var timing := poses.melee_choreography
		for miss in [false, true]:
			var event := {"type": "attack", "actor_id": "enemy", "target_id": "hero", "ability_id": ID,
				"damage": 0, "hp_damage": 0, "equipment_damage_only": true, "armor_damaged": not miss, "missed": miss}
			var impacts: Array[Vector2] = []
			var tween := view.create_tween()
			tween.pause()
			assert(actor.queue_melee(tween, target, event, view.melee_choreography, func() -> void:
				var contact := actor.visible_point(poses.strike.contact_anchor)
				var target_point := target.visible_point(actor.target_contact_point(target.current_pose, poses.strike))
				impacts.append(target_point - contact)
			))
			tween.custom_step(timing.windup_seconds * 0.8)
			assert(actor.state == BattleFigureAnimator.WIND_UP and impacts.is_empty() and windup.visible)
			assert(actor._pose_sprite.texture == viewport.get_texture())
			assert(player.assigned_animation == (&"bone_ram_miss" if miss else &"bone_ram"))
			for index in range(500):
				if not impacts.is_empty():
					break
				tween.custom_step(0.005)
			assert(impacts.size() == 1 and actor.state == BattleFigureAnimator.STRIKE and strike.visible)
			assert(target.state == (BattleFigureAnimator.IDLE if miss else BattleFigureAnimator.HURT))
			assert(absf(impacts[0].y) < 0.2)
			assert(absf(absf(impacts[0].x) - (actor.reference_height * timing.dodge_gap_fraction if miss else 0.0)) < 0.2)
			tween.custom_step(10.0)
			assert(impacts.size() == 1 and player.assigned_animation == &"idle" and player.is_playing())
			assert(not strike.is_visible_in_tree() and not windup.is_visible_in_tree() and not dust.is_visible_in_tree())
			assert(actor.figure.position.is_equal_approx(actor.home))
			assert(other.assigned_animation == &"idle")
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_single_attack({"type":"attack", "actor_id":"enemy", "target_id":"hero", "ability_id":ID,"equipment_damage_only":true,"armor_damaged":true,"hp_damage":0})
		for index in range(500):
			if is_instance_valid(view._active_impact_effect):
				break
			view._playback.custom_step(0.005)
		assert(is_instance_valid(view._active_impact_effect) and not view._active_impact_effect.show_slash)
		view._cancel_playback()
		assert(player.assigned_animation == &"idle" and player.is_playing() and not dust.is_visible_in_tree() and not strike.is_visible_in_tree())
		assert(state.rng.state == before[0] and state.events == before[1])
		assert(state.get_hero().health == before[2] and state.get_enemy().health == before[3])
		view.queue_free()
		await process_frame
	print("Bone ram rig: windup, launch, contact, miss, cancellation and group isolation OK")
	quit()
