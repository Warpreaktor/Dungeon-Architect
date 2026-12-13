extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for dimensions in [Vector2(1280, 800), Vector2(640, 360)]:
		await _check_battle(dimensions)
	print("Lost spirit combat rig: idle, hover, effects and pose switching OK")
	quit()


func _check_battle(dimensions: Vector2) -> void:
	var definition := MonsterCatalog.get_monster("lost_spirit")
	var profile := definition.combat_visual_profile
	assert(profile.idle_rig != null and definition.map_rig_scene != profile.idle_rig)
	var hero := HeroState.new(HeroCatalog.get_hero("varg"))
	var combat := CombatSession.new(definition, hero, null, 4277)
	var view := preload("res://scenes/battle_view.tscn").instantiate() as BattleView
	root.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	view.size = dimensions
	view.begin(combat, hero)
	view._is_playing_back = true
	await process_frame
	await process_frame
	var portrait := view._enemy_portrait
	var viewport := portrait.get_node("CombatIdleViewport") as SubViewport
	var player := BattleFigureLayout.idle_rig_player(portrait)
	assert(player != null and player.is_playing() and player.assigned_animation == &"idle")
	var skeleton := player.get_parent().get_node("Skeleton2D") as Skeleton2D
	var clip := player.get_animation(&"idle")
	assert(clip.loop_mode == Animation.LOOP_LINEAR)
	assert(skeleton.get_bone_count() == 27)
	for index in clip.get_track_count():
		assert(clip.track_get_key_value(index, 0) == clip.track_get_key_value(index, clip.track_get_key_count(index) - 1))
	var textures: Dictionary = {}
	for node in skeleton.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		assert(sprite.texture.resource_path.begins_with("res://assets/combat_poses/lost_spirit/idle_rig/"))
		textures[sprite.texture.resource_path] = true
	assert(textures.size() == 27)
	var body := skeleton.find_child("Body", true, false) as Bone2D
	var hair := skeleton.find_child("Hair", true, false) as Bone2D
	var tail := skeleton.find_child("Tail", true, false) as Bone2D
	var core := skeleton.find_child("CoreLightArt", true, false) as Sprite2D
	player.seek(0.0, true)
	var initial := [body.position, hair.rotation, tail.rotation, core.modulate.a]
	player.seek(clip.length * 0.25, true)
	assert(not body.position.is_equal_approx(initial[0]))
	assert(not is_equal_approx(hair.rotation, initial[1]))
	assert(not is_equal_approx(tail.rotation, initial[2]))
	assert(not is_equal_approx(core.modulate.a, initial[3]))
	var state := view.current_battle_state()
	var snapshot := [state.rng.state, state.events.size(), state.get_enemy().health]
	view._create_impact_layer()
	var animator: BattleFigureAnimator = view._impact_animators["enemy"]
	for pose_name in [&"wind_up", &"strike", &"hurt", &"recovery"]:
		animator.set_pose(pose_name, definition.basic_ability_id)
		assert(animator.is_rendering_pose(profile.resolve_pose(pose_name, definition.basic_ability_id)))
		assert(not player.is_playing())
		animator.reset()
		assert(player.is_playing() and player.assigned_animation == &"idle")
		assert(not animator._pose_sprite.visible)
	assert(snapshot == [state.rng.state, state.events.size(), state.get_enemy().health])
	view._clear_impact_layer()
	view._set_combat_figure(portrait, profile, true)
	assert(not portrait.flip_h and portrait.get_node("CombatIdleViewport") == viewport)
	view._set_combat_figure(portrait, profile, false)
	assert(portrait.flip_h and portrait.get_node("CombatIdleViewport") == viewport)
	view.queue_free()
	await process_frame
