extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var hero := HeroCatalog.get_hero("burolom")
	assert(hero.map_icon != null and hero.map_rig_scene != null)
	var rig := hero.map_rig_scene.instantiate() as HeroMapRig
	root.add_child(rig)
	var player := rig.animation_player
	var near_leg := rig.skeleton.find_child("NearLeg", true, false) as Bone2D
	var far_leg := rig.skeleton.find_child("FarLeg", true, false) as Bone2D
	var body := rig.skeleton.find_child("Body", true, false) as Bone2D
	var weapon := rig.skeleton.find_child("Weapon", true, false) as Bone2D
	var frame := rig.get_node("Frame") as Sprite2D
	assert(player.has_animation(&"idle") and player.has_animation(&"walk"))
	for name: StringName in [&"idle", &"walk"]:
		var clip := player.get_animation(name)
		assert(clip.loop_mode == Animation.LOOP_LINEAR)
		for track in clip.get_track_count():
			assert(rig.has_node(NodePath(clip.track_get_path(track).get_concatenated_names())))
			assert(clip.track_get_key_value(track, 0) == clip.track_get_key_value(track, clip.track_get_key_count(track) - 1))
	player.play(&"idle")
	player.seek(0.0, true)
	var idle_feet := [near_leg.position, far_leg.position]
	var idle_body := body.position
	var idle_weapon := weapon.rotation
	player.seek(player.get_animation(&"idle").length / 4.0, true)
	assert(near_leg.position == idle_feet[0] and far_leg.position == idle_feet[1])
	assert(body.position != idle_body and weapon.rotation != idle_weapon)
	var frame_transform := frame.transform
	rig.start_walk(Vector2.LEFT, DungeonCanvas.PLAYER_STEP_SECONDS)
	assert(player.current_animation == &"walk" and rig.skeleton.transform.x.x < 0.0)
	assert(frame.transform == frame_transform)
	assert(is_equal_approx(player.get_playing_speed(), 1.0))
	player.seek(0.125, true)
	assert(near_leg.position.y < idle_feet[0].y and far_leg.position.y == idle_feet[1].y)
	player.seek(0.375, true)
	assert(far_leg.position.y < idle_feet[1].y and near_leg.position.y == idle_feet[0].y)
	rig.start_walk(Vector2.UP, DungeonCanvas.PLAYER_STEP_SECONDS * 0.65)
	assert(rig.skeleton.transform.x.x < 0.0 and player.get_playing_speed() > 1.0)
	rig.stop_walk()
	player.advance(0.0)
	assert(player.current_animation == &"idle")
	assert(near_leg.position == idle_feet[0] and far_leg.position == idle_feet[1])
	rig.start_walk(Vector2.RIGHT, DungeonCanvas.PLAYER_STEP_SECONDS)
	assert(rig.skeleton.transform.x.x > 0.0 and frame.transform == frame_transform)
	rig.queue_free()

	var dungeon := DungeonMap.create_blank(9, 9)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for(dungeon, "burolom")
	assert(session != null)
	var canvas := DungeonCanvas.new()
	canvas.size = Vector2(640, 480)
	root.add_child(canvas)
	canvas.set_game_session(session)
	assert(canvas._player_rig != null)
	assert(canvas._player_rig_viewport.size == Vector2i(256, 256))
	var origin := session.player_pos
	session.player_pos += Vector2i.RIGHT
	canvas.animate_player_step(origin, session.player_pos)
	assert(canvas._player_rig.animation_player.current_animation == &"walk")
	await canvas.player_step_finished
	assert(canvas._player_rig.animation_player.current_animation == &"idle")
	assert(canvas._player_visual_cell == Vector2(session.player_pos))
	origin = session.player_pos
	session.player_pos = Vector2i(6, 6)
	canvas.animate_player_step(origin, session.player_pos)
	assert(canvas._player_rig.animation_player.current_animation == &"idle")
	await canvas.player_step_finished
	canvas.set_game_session(GameSession.start_for(dungeon, "volcha"))
	assert(canvas._player_rig != null and canvas._player_rig_scene == HeroCatalog.get_hero("volcha").map_rig_scene)
	canvas.set_game_session(GameSession.start_for(dungeon, "petushan"))
	assert(canvas._player_rig != null and canvas._player_rig_scene == HeroCatalog.get_hero("petushan").map_rig_scene)
	canvas.set_game_session(GameSession.start_for(dungeon, "luma"))
	assert(canvas._player_rig != null and canvas._player_rig_scene == HeroCatalog.get_hero("luma").map_rig_scene)
	canvas.set_map(dungeon)
	assert(canvas._player_rig_viewport == null)
	canvas.queue_free()
	await process_frame
	print("Burolom map rig: idle, walk, direction, timing and map integration OK")
	quit()
