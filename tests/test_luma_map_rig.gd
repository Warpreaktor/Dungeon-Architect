extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var hero := HeroCatalog.get_hero("luma")
	assert(hero != null and hero.map_icon != null and hero.map_rig_scene != null)
	var rig := hero.map_rig_scene.instantiate() as HeroMapRig
	root.add_child(rig)
	var skeleton := rig.skeleton
	var player := rig.animation_player
	assert(skeleton.get_bone_count() == 26)
	var sprites := skeleton.find_children("*", "Sprite2D", true, false)
	assert(sprites.size() == 29)
	var textures: Dictionary = {}
	for node in sprites:
		var sprite := node as Sprite2D
		assert(sprite.texture != null)
		assert(sprite.texture.resource_path.begins_with("res://assets/heroes/luma/map_rig/"))
		textures[sprite.texture.resource_path] = true
	assert(textures.size() == sprites.size())

	var frame := rig.get_node("Frame") as Sprite2D
	var frame_transform := frame.transform
	var foot_left := rig.get_node("Skeleton2D/Root/Waist/LegLeft/ShinLeft/FootLeft") as Bone2D
	var foot_right := rig.get_node("Skeleton2D/Root/Waist/LegRight/ShinRight/FootRight") as Bone2D
	var body := rig.get_node("Skeleton2D/Root/Body") as Bone2D
	var head := rig.get_node("Skeleton2D/Root/Body/Head") as Bone2D
	var hand := rig.get_node("Skeleton2D/Root/Body/ArmRight/HandRight") as Bone2D
	var staff := rig.get_node("Skeleton2D/Root/Body/ArmRight/HandRight/Staff") as Bone2D
	var wing := rig.get_node("Skeleton2D/Root/Body/WingLeft") as Bone2D
	for clip_name in [&"idle", &"walk"]:
		assert(player.has_animation(clip_name))
		var clip := player.get_animation(clip_name)
		assert(clip.loop_mode == Animation.LOOP_LINEAR)
		for track in clip.get_track_count():
			var track_path := String(clip.track_get_path(track)).get_slice(":", 0)
			assert(rig.has_node(NodePath(track_path)))
			assert(clip.track_get_key_value(track, 0) == clip.track_get_key_value(track, clip.track_get_key_count(track) - 1))

	player.play(&"idle")
	player.seek(0.0, true)
	var left_rest := foot_left.global_position
	var right_rest := foot_right.global_position
	var body_rest := body.position
	var head_rest := head.rotation
	var wing_rest := wing.rotation
	var staff_distance := hand.global_position.distance_to(staff.global_position)
	for i in range(25):
		player.seek(player.get_animation(&"idle").length * float(i) / 24.0, true)
		assert(foot_left.global_position.is_equal_approx(left_rest))
		assert(foot_right.global_position.is_equal_approx(right_rest))
		assert(is_equal_approx(hand.global_position.distance_to(staff.global_position), staff_distance))
		_check_frame(sprites)
	assert(body.position.is_equal_approx(body_rest))
	player.seek(1.0, true)
	assert(head.rotation != head_rest and wing.rotation != wing_rest)

	for direction in [Vector2.RIGHT, Vector2.LEFT]:
		rig.start_walk(direction, DungeonCanvas.PLAYER_STEP_SECONDS)
		assert(player.current_animation == &"walk")
		assert(skeleton.transform.x.x * direction.x > 0.0)
		assert(skeleton.transform.y.y > 0.0)
		assert(frame.transform == frame_transform)
		for i in range(25):
			player.seek(player.get_animation(&"walk").length * float(i) / 24.0, true)
			assert(is_equal_approx(hand.global_position.distance_to(staff.global_position), staff_distance))
			_check_frame(sprites)
		rig.stop_walk()
		player.advance(0.0)
		assert(player.current_animation == &"idle")
	rig.queue_free()

	var dungeon := DungeonMap.create_blank(9, 9)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	var session := GameSession.start_for(dungeon, "luma")
	assert(session != null)
	var canvas := DungeonCanvas.new()
	canvas.size = Vector2(640, 480)
	root.add_child(canvas)
	canvas.set_game_session(session)
	assert(canvas._player_rig != null)
	assert(canvas._player_rig_viewport.size == Vector2i(256, 256))
	assert(canvas._player_rig_scene == hero.map_rig_scene)
	canvas.queue_free()
	await process_frame
	print("Luma map rig: animation, attachment, bounds and integration OK")
	quit()


func _check_frame(sprites: Array[Node]) -> void:
	for node in sprites:
		var sprite := node as Sprite2D
		var rect := sprite.get_rect()
		for point: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			var world_position: Vector2 = sprite.global_transform * point
			assert(world_position.x >= 25.0 and world_position.x <= 231.0)
			assert(world_position.y >= 28.0 and world_position.y <= 225.0)
