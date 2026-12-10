extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definition := MonsterCatalog.get_monster("skeleton")
	assert(definition.map_rig_scene != null)
	var rig := definition.map_rig_scene.instantiate() as MapCharacterRig
	assert(rig != null)
	root.add_child(rig)
	assert(rig.skeleton.get_bone_count() >= 14)
	var map_textures: Dictionary = {}
	for node in rig.skeleton.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		assert(sprite.texture != null)
		assert(sprite.texture.resource_path.begins_with("res://assets/monsters/skeleton/map_rig/"))
		map_textures[sprite.texture.resource_path] = true
	assert(map_textures.size() >= 14)
	assert(is_equal_approx(rig.skeleton.position.x, rig.render_size.x * 0.5))
	assert(rig.animation_player.has_animation(&"idle"))
	assert(rig.animation_player.has_animation(&"walk"))
	rig.start_walk(Vector2.LEFT, 0.5)
	assert(rig.skeleton.transform.x.x < 0.0)
	var body := rig.get_node("Skeleton2D/Pelvis/Spine") as Bone2D
	var hip := rig.get_node("Skeleton2D/Pelvis/RightThigh") as Bone2D
	var rotation_before := hip.rotation
	rig.animation_player.seek(0.125, true)
	assert(not is_equal_approx(hip.rotation, rotation_before))
	assert(body.rotation > 0.0)
	rig.start_walk(Vector2.UP, 0.25)
	assert(rig.skeleton.transform.x.x < 0.0)
	assert(is_equal_approx(rig.animation_player.get_playing_speed(), 2.0))
	rig.stop_walk()
	assert(rig.animation_player.current_animation == &"idle")
	rig.start_walk(Vector2.RIGHT, 0.5)
	assert(rig.skeleton.transform.x.x > 0.0)
	rig.queue_free()

	var spirit := MonsterCatalog.definition("lost_spirit")
	assert(spirit.map_rig_scene != null)
	assert(spirit.map_rig_scene != spirit.combat_visual_profile.idle_rig)
	var spirit_rig := spirit.map_rig_scene.instantiate() as MapCharacterRig
	root.add_child(spirit_rig)
	assert(spirit_rig.skeleton.get_bone_count() >= 18)
	var frame := spirit_rig.get_node("Frame") as Sprite2D
	assert(frame.texture.resource_path == "res://assets/icons/map_objects/monster_frame.png")
	var frame_transform := frame.transform
	var spirit_textures: Dictionary = {}
	for node in spirit_rig.skeleton.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		assert(sprite.texture != null)
		assert(sprite.texture.resource_path.begins_with("res://assets/monsters/lost_spirit/map_rig/"))
		spirit_textures[sprite.texture.resource_path] = true
	assert(spirit_textures.size() == 20)
	assert(spirit.icon.get_size() == Vector2(256, 256))
	assert(MonsterCatalog.definition("fallen_hero").icon.get_size() == Vector2(256, 256))
	var player := spirit_rig.animation_player
	assert(player.has_animation(&"idle"))
	assert(player.has_animation(&"walk"))
	var head := spirit_rig.get_node("Skeleton2D/Motion/Body/Head") as Bone2D
	var left_hand := spirit_rig.get_node("Skeleton2D/Motion/Body/LeftArm/LeftHand") as Bone2D
	var tail := spirit_rig.get_node("Skeleton2D/Motion/TailMain") as Bone2D
	var planted_head := head.global_transform
	var planted_hand := left_hand.global_transform
	var tail_start := tail.transform
	var head_moved := false
	var hand_moved := false
	var tail_moved := false
	for clip_name in [&"idle", &"walk"]:
		var clip := player.get_animation(clip_name)
		assert(clip.loop_mode == Animation.LOOP_LINEAR)
		for track in clip.get_track_count():
			assert(clip.track_get_key_value(track, 0) == clip.track_get_key_value(track, clip.track_get_key_count(track) - 1))
		if clip_name == &"walk":
			spirit_rig.start_walk(Vector2.RIGHT, 0.5)
			assert(is_equal_approx(player.get_playing_speed(), clip.length / 0.5))
		for i in range(33):
			player.seek(clip.length * i / 32.0, true)
			assert(frame.transform == frame_transform)
			head_moved = head_moved or not head.global_transform.is_equal_approx(planted_head)
			hand_moved = hand_moved or not left_hand.global_transform.is_equal_approx(planted_hand)
			tail_moved = tail_moved or not tail.transform.is_equal_approx(tail_start)
	assert(head_moved and hand_moved and tail_moved)
	for direction in [Vector2.LEFT, Vector2.RIGHT]:
		spirit_rig.start_walk(direction, 0.5)
		player.seek(0.3, true)
		assert(spirit_rig.skeleton.transform.x.x * direction.x > 0.0)
		assert(spirit_rig.skeleton.transform.y.y > 0.0)
		spirit_rig.stop_walk()
		player.seek(0.3, true)
		assert(player.assigned_animation == &"idle")
		assert(spirit_rig.skeleton.transform.x.x * direction.x > 0.0)
		assert(frame.transform == frame_transform)
	spirit_rig.queue_free()

	var dungeon := DungeonMap.create_blank(9, 9)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("monster", 3, 2, {"monster_id": "skeleton"}))
	assert(dungeon.place_entity("monster", 2, 3, {"monster_id": "skeleton"}))
	assert(dungeon.place_entity("monster", 3, 3, {"monster_id": "hunter"}))
	var first: Dictionary = dungeon.entities_at(3, 2)[0]
	var second: Dictionary = dungeon.entities_at(2, 3)[0]
	var hunter: Dictionary = dungeon.entities_at(3, 3)[0]
	var session := GameSession.start_for(dungeon, "volcha")
	assert(session != null)
	var canvas := DungeonCanvas.new()
	canvas.size = Vector2(640, 480)
	root.add_child(canvas)
	canvas.set_game_session(session)
	assert(canvas._monster_rig_viewports.size() == 2)
	var viewport: SubViewport = canvas._monster_rig_viewports[str(first["id"])]
	assert(viewport.size == Vector2i(256, 256))
	assert(canvas._monster_map_texture(first) == viewport.get_texture())
	assert(canvas._monster_map_texture(second) != viewport.get_texture())
	assert(canvas._monster_map_texture(hunter) == MonsterCatalog.get_monster("hunter").icon)
	assert(canvas._monster_map_texture({"id": first["id"], "properties": {"monster_id": "skeleton_guard"}}) == viewport.get_texture())
	assert(canvas._player_rig != null and canvas._player_rig_viewport != viewport)
	session.removed_entities[str(first["id"])] = true
	assert(session.is_entity_removed(first))
	assert(not session.is_entity_removed(second))
	canvas.set_map(dungeon)
	assert(canvas._monster_rig_viewports.is_empty())
	assert(canvas._monster_map_texture(first) == definition.icon)
	canvas.set_game_session(session)
	assert(canvas._monster_rig_viewports.size() == 1)
	canvas.set_game_session(null)
	assert(canvas._monster_rig_viewports.is_empty())
	canvas.queue_free()
	await process_frame
	print("Monster map rig: OK")
	quit()
