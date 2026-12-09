extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(640, 360)]:
		await _check(dimensions)
	print("Skeleton hurt: contact, recoil, miss, recovery and independent rigs OK")
	quit()


func _check(dimensions: Vector2) -> void:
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
	var other := (BattleFigureLayout.rig_playback(view._portrait_for_id(BattleState.SUPPORT_ENEMY_ID)) as CombatRigController)
	var clip := enemy.combat_visual_profile.hurt.rig_animation
	assert(player.has_animation(clip) and other.has_animation(clip))
	var rig := player.player_for(&"hurt").get_parent()
	var chest := rig.get_node("Skeleton2D/Pelvis/Spine/Chest") as Bone2D
	var head := chest.get_node("Neck/Head") as Bone2D
	var cape := chest.get_node("CapeUpper/CapeTail") as Bone2D
	var hand := chest.get_node("RightUpperArm/RightForearm/RightHand") as Bone2D
	var sword := hand.get_node("Sword") as Bone2D
	var snapshot := [state.rng.state, state.events.size(), state.get_enemy().health]
	view._create_impact_layer()
	for miss in [false, true, false]:
		view._playback = view.create_tween()
		view._playback.pause()
		view._queue_single_attack({"type":"attack", "actor_id":"hero", "target_id":"enemy", "ability_id":"basic_strike",
			"damage":0 if miss else 1, "hp_damage":0 if miss else 1, "dodged":miss,
			"hp_after":state.get_enemy().health - (0 if miss else 1), "hp_max":state.get_enemy().max_health})
		var saw_hurt := false
		var saw_motion := false
		for index in range(500):
			if not view._playback.is_valid():
				break
			view._playback.custom_step(0.005)
			assert(other.assigned_animation == &"idle")
			if player.assigned_animation == clip:
				saw_hurt = true
				saw_motion = saw_motion or (chest.rotation > 0.02 and head.rotation > 0.02 and absf(cape.rotation) > 0.02)
				assert(sword.get_parent() == hand and sword.get_node("sword").visible)
		assert(saw_hurt == not miss and saw_motion == not miss)
		assert(player.assigned_animation == &"idle" and player.is_playing())
	assert(snapshot == [state.rng.state, state.events.size(), state.get_enemy().health])
	view._cancel_playback()
	view.queue_free()
	await process_frame
