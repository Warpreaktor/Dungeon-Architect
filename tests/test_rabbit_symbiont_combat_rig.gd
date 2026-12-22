extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var definition := MonsterCatalog.get_monster("rabbit_symbiont")
	var profile := definition.combat_visual_profile
	assert(profile.uses_idle_rig())
	assert(profile.display_scale > 1.0)
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var combat := CombatSession.new(definition, hero, null, 4277)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.size = Vector2(1280, 800)
	view.begin(combat, hero)
	await process_frame
	await process_frame
	var player := BattleFigureLayout.idle_rig_player(view._enemy_portrait)
	assert(player != null and player.is_playing())
	assert(BattleFigureLayout.visual_rect(view._enemy_portrait).size.y > BattleFigureLayout.visual_rect(view._hero_portrait).size.y)
	var skeleton := player.get_parent().get_node("Skeleton2D") as Skeleton2D
	assert(skeleton.get_bone_count() == skeleton.find_children("*", "Bone2D", true, false).size())
	for index in skeleton.get_bone_count():
		assert(not is_zero_approx(skeleton.get_bone(index).rest.determinant()))
	var clip := player.get_animation(&"idle")
	assert(clip.loop_mode == Animation.LOOP_LINEAR)
	player.seek(0.0, true)
	var frame := profile.idle_render_frame()
	var viewport := view._enemy_portrait.get_node("CombatIdleViewport") as SubViewport
	assert(Vector2(viewport.size) == frame.size)
	assert((view._enemy_portrait.texture as AtlasTexture).region.size == frame.size)
	for step in range(61):
		player.seek(clip.length * float(step) / 60.0, true)
		assert(frame.encloses(BattleRigCanvas.artwork_bounds(player.get_parent() as Node2D)))
	player.seek(0.0, true)
	var foot := skeleton.get_node("LeftLeg") as Bone2D
	var start := foot.global_transform
	var torso := skeleton.get_node("Torso") as Bone2D
	var chest := torso.position
	player.seek(1.2, true)
	assert(foot.global_transform.is_equal_approx(start))
	assert(not torso.position.is_equal_approx(chest))
	for index in clip.get_track_count():
		assert(clip.track_get_key_value(index, 0) == clip.track_get_key_value(index, clip.track_get_key_count(index) - 1))
	print("Rabbit symbiont mounted combat idle OK")
	view.queue_free()
	await process_frame
	quit()
