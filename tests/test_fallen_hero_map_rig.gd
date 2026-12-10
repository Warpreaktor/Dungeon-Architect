extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definition := MonsterCatalog.definition("fallen_hero")
	assert(definition.map_rig_scene != null)
	assert(definition.map_rig_scene != definition.combat_visual_profile.idle_rig)
	var rig := definition.map_rig_scene.instantiate() as MapCharacterRig
	root.add_child(rig)
	assert(rig.skeleton.get_bone_count() == 23)
	var textures := {}
	for node in rig.skeleton.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		assert(sprite.texture.resource_path.begins_with("res://assets/monsters/fallen_hero/map_rig/"))
		textures[sprite.texture.resource_path] = true
	assert(textures.size() == 22)
	var frame := rig.get_node("Frame") as Sprite2D
	assert(frame.texture.resource_path == "res://assets/icons/map_objects/monster_frame.png")
	var frame_transform := frame.transform
	var player := rig.animation_player
	var near_boot := rig.skeleton.find_child("NearBoot", true, false) as Bone2D
	var far_boot := rig.skeleton.find_child("FarBoot", true, false) as Bone2D
	var hand := rig.skeleton.find_child("NearHand", true, false) as Bone2D
	var sword := rig.skeleton.find_child("Sword", true, false) as Bone2D
	var chest := rig.skeleton.find_child("Chest", true, false) as Bone2D
	assert(sword.get_parent() == hand)
	player.play(&"idle")
	player.seek(0.0, true)
	var planted := [near_boot.global_transform, far_boot.global_transform]
	var grip := hand.global_transform.affine_inverse() * sword.global_transform
	var chest_start := chest.transform
	var chest_moved := false
	for clip_name in [&"idle", &"walk"]:
		var clip := player.get_animation(clip_name)
		assert(clip.loop_mode == Animation.LOOP_LINEAR)
		for track in clip.get_track_count():
			assert(clip.track_get_key_value(track, 0) == clip.track_get_key_value(track, clip.track_get_key_count(track) - 1))
		if clip_name == &"walk":
			rig.start_walk(Vector2.RIGHT, definition.movement_step_seconds)
			assert(is_equal_approx(player.get_playing_speed(), clip.length / definition.movement_step_seconds))
		var left_moved := false
		var right_moved := false
		for i in range(33):
			player.seek(clip.length * i / 32.0, true)
			assert((hand.global_transform.affine_inverse() * sword.global_transform).is_equal_approx(grip))
			assert(frame.transform == frame_transform)
			if clip_name == &"idle":
				assert(near_boot.global_transform.is_equal_approx(planted[0]))
				assert(far_boot.global_transform.is_equal_approx(planted[1]))
				chest_moved = chest_moved or not chest.transform.is_equal_approx(chest_start)
			else:
				left_moved = left_moved or not near_boot.global_transform.is_equal_approx(planted[0])
				right_moved = right_moved or not far_boot.global_transform.is_equal_approx(planted[1])
		if clip_name == &"walk":
			assert(left_moved and right_moved)
	assert(chest_moved)
	for direction in [Vector2.LEFT, Vector2.RIGHT]:
		rig.start_walk(direction, 0.6)
		player.seek(0.25, true)
		assert(rig.skeleton.transform.x.x * direction.x > 0)
		assert(rig.skeleton.transform.y.y > 0)
		rig.stop_walk()
		player.seek(0.25, true)
		assert(player.assigned_animation == &"idle")
		assert(rig.skeleton.transform.x.x * direction.x > 0)
		assert(frame.transform == frame_transform)
	rig.queue_free()

	var dungeon := DungeonMap.create_blank(9, 9)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 5, 5, {"monster_id": "fallen_hero"}))
	var entity: Dictionary = dungeon.entities_at(5, 5)[0]
	var id: String = entity["id"]
	var session := GameSession.start_for(dungeon, "volcha")
	var canvas := DungeonCanvas.new()
	canvas.size = Vector2(640, 480)
	root.add_child(canvas)
	canvas.set_game_session(session)
	var viewport: SubViewport = canvas._monster_rig_viewports[id]
	var live_rig := viewport.get_child(0) as MapCharacterRig
	assert(canvas._monster_map_texture(entity) == viewport.get_texture())
	var state := session.monster_movement_state(id)
	state.target_cell = state.current_cell + Vector2i.LEFT
	state.step_duration = definition.movement_step_seconds
	state.step_remaining = state.step_duration * 0.75
	canvas._process(0.0)
	assert(live_rig.animation_player.assigned_animation == &"walk")
	assert(is_equal_approx(live_rig.animation_player.current_animation_position, live_rig.animation_player.get_animation(&"walk").length * 0.25))
	assert(live_rig.skeleton.transform.x.x < 0)
	state.current_cell = state.target_cell
	state.step_remaining = 0.0
	canvas._process(0.0)
	assert(live_rig.animation_player.assigned_animation == &"idle")
	canvas.set_map(dungeon)
	assert(canvas._monster_rig_viewports.is_empty())
	assert(canvas._monster_map_texture(entity) == definition.icon)
	canvas.queue_free()
	await process_frame
	print("Fallen warrior map rig: OK")
	quit()
