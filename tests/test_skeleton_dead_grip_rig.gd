extends SceneTree

const ID := "skeleton_dead_grip"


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
		var rig := player.player_for(&"dead_grip").get_parent()
		var grip_rig := rig.get_node("DeadGripRig") as Node2D
		var idle_rig := rig.get_node("Skeleton2D") as Skeleton2D
		var hand := grip_rig.find_child("FrontHand", true, false) as Bone2D
		assert(hand != null and player.has_animation(&"dead_grip") and player.has_animation(&"dead_grip_miss"))
		var length := player.get_animation(&"dead_grip").length
		player.play(&"dead_grip")
		player.pause()
		player.seek(length * 0.32, true)
		var raised := hand.global_position
		player.seek(length * 0.58, true)
		assert(grip_rig.visible and not idle_rig.visible and raised.distance_to(hand.global_position) > 50.0)
		player.play(&"idle")
		player.advance(0.0)
		assert(player.player_for(&"idle").get_parent().is_visible_in_tree() and not grip_rig.is_visible_in_tree())
		var snapshot := [state.rng.state, state.events.size(), state.get_hero().health]
		view._create_impact_layer()
		var actor: BattleFigureAnimator = view._impact_animators["enemy"]
		var target: BattleFigureAnimator = view._impact_animators["hero"]
		var home := actor.home
		var timing: BattleMeleeChoreography = actor.profile.ability_poses[ID].melee_choreography
		var tween := view.create_tween()
		tween.pause()
		assert(actor.queue_melee(tween, target, {"type": "grip", "ability_id": ID, "dodged": false}, timing, func() -> void: pass))
		tween.custom_step(10.0)
		assert(actor.held_ability_id == ID and actor.home.distance_to(home) > 1.0)
		assert(player.assigned_animation == &"dead_grip" and not player.is_playing())
		var release := view.create_tween()
		release.pause()
		actor.queue_grip_release(release, timing.recover_seconds)
		release.custom_step(10.0)
		assert(actor.held_ability_id.is_empty() and actor.figure.position.is_equal_approx(home))
		assert(snapshot == [state.rng.state, state.events.size(), state.get_hero().health])
		view._clear_impact_layer()
		state.get_enemy().accuracy_bonus = 100
		for attempt in range(10):
			assert(state.execute_ability("enemy", "hero", ID).success)
			if state.create_context().action_blocked("hero"):
				break
		assert(state.create_context().action_blocked("hero"))
		view._layout_party_cards()
		assert(view._grip_visuals.has("enemy"))
		var held: BattleFigureAnimator = view._grip_visuals["enemy"]
		var previous_position := held.figure.global_position
		view._create_impact_layer()
		var transferred: BattleFigureAnimator = view._impact_animators["enemy"]
		assert(transferred.held_ability_id == ID and (transferred.figure.position + view.global_position).is_equal_approx(previous_position))
		state.get_enemy().health = 0
		state.update_outcome()
		view._clear_impact_layer()
		view._sync_enemy_formation()
		assert(view._grip_visuals.is_empty())
		view.queue_free()
		await process_frame
	print("Dead grip rig: OK")
	quit()
