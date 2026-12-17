extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var boss := MonsterCatalog.get_monster("rabbit_symbiont")
	var solo := MonsterCatalog.get_monster("rabbit_cadaver").combat_visual_profile
	assert(solo.uses_idle_rig())
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var combat := CombatSession.new(boss, hero, null, 4277)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	await process_frame
	assert(BattleFigureLayout.combat_profile(view._enemy_portrait) == boss.combat_visual_profile)
	combat.battle_state._bond_change_form(false)
	view._sync_enemy_formation()
	await process_frame
	assert(BattleFigureLayout.combat_profile(view._enemy_portrait) == solo)
	var player := BattleFigureLayout.idle_rig_player(view._enemy_portrait)
	assert(player != null and player.is_playing())
	var skeleton := player.get_parent().get_node("Skeleton2D") as Skeleton2D
	assert(skeleton.get_bone_count() == 5)
	player.seek(0.0, true)
	var left := skeleton.get_node("LeftLeg") as Bone2D
	var right := skeleton.get_node("RightLeg") as Bone2D
	var torso := skeleton.get_node("Torso") as Bone2D
	var left_start := left.global_transform
	var right_start := right.global_transform
	var torso_start := torso.position
	player.seek(1.3, true)
	assert(left.global_transform.is_equal_approx(left_start))
	assert(right.global_transform.is_equal_approx(right_start))
	assert(not torso.position.is_equal_approx(torso_start))
	var clip := player.get_animation(&"idle")
	assert(clip.loop_mode == Animation.LOOP_LINEAR)
	for index in clip.get_track_count():
		assert(clip.track_get_key_value(index, 0) == clip.track_get_key_value(index, clip.track_get_key_count(index) - 1))
	combat.battle_state._bond_change_form(true)
	view._sync_enemy_formation()
	assert(BattleFigureLayout.combat_profile(view._enemy_portrait) == boss.combat_visual_profile)
	print("Rabbit cadaver solo combat idle OK")
	view.queue_free()
	await process_frame
	quit()
