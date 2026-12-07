extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var hero := HeroCatalog.get_hero("petushan")
	assert(hero.map_icon != null and hero.map_rig_scene != null)
	var rig := hero.map_rig_scene.instantiate() as HeroMapRig
	root.add_child(rig)
	var player := rig.animation_player
	var near_foot := rig.skeleton.find_child("NearFoot", true, false) as Bone2D
	var far_foot := rig.skeleton.find_child("FarFoot", true, false) as Bone2D
	var head := rig.skeleton.find_child("Head", true, false) as Bone2D
	var tail := rig.skeleton.find_child("Tail", true, false) as Bone2D
	var hand := rig.skeleton.find_child("SwordHand", true, false) as Bone2D
	var frame := rig.get_node("Frame") as Sprite2D
	var frame_transform := frame.transform
	for name: StringName in [&"idle", &"walk"]:
		assert(player.has_animation(name))
		var clip := player.get_animation(name)
		assert(clip.loop_mode == Animation.LOOP_LINEAR)
		for track in clip.get_track_count():
			assert(rig.has_node(NodePath(clip.track_get_path(track).get_concatenated_names())))
			assert(clip.track_get_key_value(track, 0) == clip.track_get_key_value(track, clip.track_get_key_count(track) - 1))
	player.play(&"idle")
	player.seek(0.0, true)
	var feet := [near_foot.global_position, far_foot.global_position]
	player.seek(player.get_animation(&"idle").length / 4.0, true)
	assert(near_foot.global_position == feet[0] and far_foot.global_position == feet[1])
	assert(not is_zero_approx(head.rotation) and not is_zero_approx(tail.rotation) and not is_zero_approx(hand.rotation))
	rig.start_walk(Vector2.RIGHT, DungeonCanvas.PLAYER_STEP_SECONDS)
	assert(player.current_animation == &"walk" and is_equal_approx(player.get_playing_speed(), 1.0))
	player.seek(0.125, true)
	assert(near_foot.global_position.y < feet[0].y - 2.0)
	assert(absf(far_foot.global_position.y - feet[1].y) < 0.1)
	player.seek(0.375, true)
	assert(far_foot.global_position.y < feet[1].y - 2.0)
	assert(absf(near_foot.global_position.y - feet[0].y) < 0.1)
	rig.start_walk(Vector2.LEFT, DungeonCanvas.PLAYER_STEP_SECONDS * 0.65)
	assert(rig.skeleton.transform.x.x < 0.0 and player.get_playing_speed() > 1.0)
	assert(frame.transform == frame_transform)
	rig.stop_walk()
	player.advance(0.0)
	assert(player.current_animation == &"idle")
	rig.start_walk(Vector2.RIGHT, DungeonCanvas.PLAYER_STEP_SECONDS)
	assert(rig.skeleton.transform.x.x > 0.0 and frame.transform == frame_transform)
	rig.queue_free()

	var dungeon := DungeonMap.create_blank(9, 9)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for(dungeon, "petushan")
	assert(session != null)
	var canvas := DungeonCanvas.new()
	canvas.size = Vector2(640, 480)
	root.add_child(canvas)
	canvas.set_game_session(session)
	assert(canvas._player_rig != null and canvas._player_rig_scene == hero.map_rig_scene)
	var origin := session.player_pos
	session.player_pos += Vector2i.RIGHT
	canvas.animate_player_step(origin, session.player_pos)
	assert(canvas._player_rig.animation_player.current_animation == &"walk")
	await canvas.player_step_finished
	assert(canvas._player_rig.animation_player.current_animation == &"idle")
	assert(canvas._player_visual_cell == Vector2(session.player_pos))
	canvas.set_game_session(GameSession.start_for(dungeon, "burolom"))
	assert(canvas._player_rig_scene == HeroCatalog.get_hero("burolom").map_rig_scene)
	canvas.set_map(dungeon)
	assert(canvas._player_rig_viewport == null)
	canvas.queue_free()
	await process_frame
	print("Greben map rig: idle, walk, direction, timing and map integration OK")
	quit()
