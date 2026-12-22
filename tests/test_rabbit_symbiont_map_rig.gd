extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definition := MonsterCatalog.definition("rabbit_symbiont")
	assert(definition != null and definition.map_rig_scene != null)
	var rig := definition.map_rig_scene.instantiate() as MapCharacterRig
	root.add_child(rig)
	assert(rig.skeleton.get_bone_count() == 11)
	var textures := {}
	for node in rig.skeleton.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		assert(sprite.texture != null)
		assert(sprite.texture.resource_path.begins_with("res://assets/monsters/rabbit_symbiont/map_rig/"))
		textures[sprite.texture.resource_path] = true
	assert(textures.size() == 10)
	var frame := rig.get_node("Frame") as Sprite2D
	var frame_transform := frame.transform
	assert(Vector2(rig.render_size - rig.map_padding * 2) == frame.texture.get_size())
	assert(frame.position == Vector2(rig.render_size) * 0.5)
	var cell_rect := Rect2(Vector2(96, 48), Vector2(48, 48))
	var draw_rect := rig.map_draw_rect(cell_rect)
	assert(draw_rect.get_center() == cell_rect.get_center())
	assert(draw_rect.size.x > cell_rect.size.x and draw_rect.size.y > cell_rect.size.y)
	assert(draw_rect.size / Vector2(rig.render_size) * frame.texture.get_size() == cell_rect.size)
	var default_rig := MapCharacterRig.new()
	assert(default_rig.map_draw_rect(cell_rect) == cell_rect)
	default_rig.free()
	var player := rig.animation_player
	var body := rig.get_node("Skeleton2D/Motion/Body") as Bone2D
	var rider := body.get_node("Rider") as Bone2D
	var leg := rig.get_node("Skeleton2D/Motion/RightLeg") as Bone2D
	var hand := body.get_node("RightArm/RightHand") as Bone2D
	for clip_name in [&"idle", &"walk"]:
		var clip := player.get_animation(clip_name)
		assert(clip != null and clip.loop_mode == Animation.LOOP_LINEAR)
		for track in clip.get_track_count():
			assert(clip.track_get_key_value(track, 0) == clip.track_get_key_value(track, clip.track_get_key_count(track) - 1))
		player.play(clip_name)
		player.seek(0.0, true)
		var body_start := body.global_transform
		var rider_start := rider.global_transform
		var hand_start := hand.global_transform
		var leg_start := leg.transform
		player.seek(clip.length * 0.25, true)
		assert(not body.global_transform.is_equal_approx(body_start))
		assert(not rider.global_transform.is_equal_approx(rider_start))
		assert(not hand.global_transform.is_equal_approx(hand_start))
		assert((clip_name == &"walk") != leg.transform.is_equal_approx(leg_start))
		assert(frame.transform == frame_transform)
		player.seek(clip.length, true)
		assert(body.global_transform.is_equal_approx(body_start))
	for direction in [Vector2.LEFT, Vector2.RIGHT]:
		rig.start_walk(direction, 0.8)
		assert(rig.skeleton.transform.x.x * direction.x > 0.0)
		assert(is_equal_approx(player.get_playing_speed(), player.get_animation(&"walk").length / 0.8))
		rig.stop_walk()
		assert(player.assigned_animation == &"idle" and frame.transform == frame_transform)
		assert(rig.skeleton.transform.x.x * direction.x > 0.0)
	rig.queue_free()

	var dungeon := DungeonMap.create_blank(12, 12)
	assert(dungeon.place_entity("player_spawn", 2, 2))
	assert(dungeon.place_entity("stairs_down", 10, 10))
	assert(dungeon.place_entity("monster", 6, 6, {"monster_id": definition.monster_id}))
	for cell in [Vector2i(6, 5), Vector2i(6, 7), Vector2i(7, 6)]:
		assert(dungeon.set_monster_wander_forbidden(cell, true))
	var entity: Dictionary = dungeon.entities_at(6, 6)[0]
	var guard := GameSession._population_entity(AdventureBossEncounter.entity_id(42), [definition.monster_id], Vector2i(10, 10))
	assert(AdventureBossEncounter.is_guard(guard, dungeon))
	assert(MonsterGroupMovement.for_entity(guard, dungeon).radius == 0)
	assert(MonsterGroupMovement.for_entity(entity, dungeon).radius == definition.movement_radius)
	var session := GameSession.start_for(dungeon, "varg")
	assert(session != null)
	var state := session.monster_movement_state(str(entity.id))
	var canvas := DungeonCanvas.new()
	canvas.size = Vector2(640, 480)
	root.add_child(canvas)
	canvas.set_game_session(session)
	var viewport: SubViewport = canvas._monster_rig_viewports[str(entity.id)]
	assert(viewport.size == Vector2i(336, 336))
	assert(canvas._monster_map_texture(entity) == viewport.get_texture())
	var live_rig := viewport.get_child(0) as MapCharacterRig
	var badge := live_rig.get_node("TierBadge") as Sprite2D
	assert(badge.texture == MonsterTierIcon.overlay(definition.tier, true))
	assert(badge.position == Vector2(live_rig.render_size) * 0.5)
	assert(badge.texture.get_size() * badge.scale == Vector2(live_rig.render_size - live_rig.map_padding * 2))
	assert(badge.z_index > (live_rig.get_node("Frame") as Sprite2D).z_index)
	for node in live_rig.skeleton.find_children("*", "Sprite2D", true, false):
		assert(badge.z_index < (node as Sprite2D).z_index)
	var badge_transform := badge.transform
	canvas._sync_monster_rigs()
	assert(live_rig.get_node("TierBadge") == badge and badge.transform == badge_transform)
	state.pause_remaining = 0.0
	assert(session.advance_monsters(GameSession.MONSTER_TICK_SECONDS))
	assert(state.is_moving() and state.target_cell == Vector2i(5, 6))
	canvas._process(0.0)
	assert(live_rig.animation_player.assigned_animation == &"walk")
	assert(live_rig.skeleton.transform.x.x < 0.0)
	session.advance_monsters(definition.movement_step_seconds * 0.25)
	canvas._process(0.0)
	var phase := (1.0 - state.step_remaining / state.step_duration) * live_rig.animation_player.get_animation(&"walk").length
	assert(is_equal_approx(live_rig.animation_player.current_animation_position, phase))
	assert(not live_rig.animation_player.is_playing())
	session.advance_monsters(definition.movement_step_seconds)
	canvas._process(0.0)
	assert(not state.is_moving() and state.current_cell == Vector2i(5, 6))
	assert(live_rig.animation_player.assigned_animation == &"idle")
	assert(badge.transform == badge_transform)
	canvas.set_map(dungeon)
	assert(canvas._monster_rig_viewports.is_empty())
	assert(canvas._monster_map_texture(entity) == definition.icon)
	canvas.queue_free()
	await process_frame
	print("Rabbit symbiont map rig: OK")
	quit()
