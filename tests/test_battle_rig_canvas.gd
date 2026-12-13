extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var profile := MonsterCatalog.get_monster("fallen_hero").combat_visual_profile
	var idle_path := "res://scenes/characters/fallen_hero/fallen_hero_combat_rig.tscn"
	var guard_path := "res://scenes/characters/fallen_hero/fallen_hero_block_rig.tscn"
	var idle := BattleRigCanvas.scene_guide(profile, idle_path)
	var guard := BattleRigCanvas.scene_guide(profile, guard_path)
	assert(idle.canvas == Vector2(800, 584))
	assert(guard.canvas == Vector2(800, 1000))
	assert(is_equal_approx(idle.body_height, 584.0))
	assert(is_equal_approx(guard.body_height, 584.0))
	assert(is_equal_approx(BattleRigCanvas.reference_canvas_height(profile), 584.0))
	assert(guard.ground == Vector2(460.0 * 0.8, 965.0))
	var idle_side := BattleRigCanvas.slot_side(idle.body_height)
	var guard_side := BattleRigCanvas.slot_side(guard.body_height)
	var idle_frame := BattleRigCanvas.slot_frame(idle.ground, idle_side)
	var guard_frame := BattleRigCanvas.slot_frame(guard.ground, guard_side)
	assert(is_equal_approx(idle_side, guard_side))
	assert(is_equal_approx(idle_side * BattleFigureLayout.FIGURE_HEIGHT_FRACTION, idle.body_height))
	assert(is_equal_approx(idle_frame.size.y, guard_frame.size.y))
	assert(is_equal_approx(idle_frame.size.x, guard_frame.size.x))
	assert(is_equal_approx(idle_frame.size.x, idle_frame.size.y))
	assert(is_equal_approx(guard_frame.size.x, guard_frame.size.y))
	assert(idle_frame.position.is_equal_approx(idle.ground - idle_frame.size * BattleFigureLayout.GROUND_POINT))
	assert(guard_frame.position.is_equal_approx(guard.ground - guard_frame.size * BattleFigureLayout.GROUND_POINT))
	assert(is_equal_approx(idle_frame.position.y, idle.ground.y - idle_side * BattleFigureLayout.GROUND_POINT.y))
	assert(is_equal_approx(guard_frame.position.y, guard.ground.y - guard_side * BattleFigureLayout.GROUND_POINT.y))
	assert(guard_frame.position.y > 0.0)
	assert(idle_frame.position.y < 0.0)
	assert(guard_frame.size.y < guard.canvas.y)
	assert(BattleRigCanvas.scene_guide(profile, "res://scenes/characters/fallen_hero/fallen_hero_map_rig.tscn").is_empty())
	var scene: PackedScene = profile.status_poses["block"].rig_scene
	var rig := scene.instantiate() as Node2D
	root.add_child(rig)
	var original_art := BattleRigCanvas.artwork_bounds(rig)
	assert(original_art.has_area())
	var normal := BattleRigCanvas.render_bounds(rig, guard.canvas)
	assert(normal.encloses(Rect2(Vector2.ZERO, guard.canvas)))
	var sprite := rig.get_node("Skeleton2D/Torso/TorsoArt") as Sprite2D
	var prior := sprite.position
	sprite.position.x += 1200.0
	var extended := BattleRigCanvas.render_bounds(rig, guard.canvas)
	assert(extended.size.x > normal.size.x)
	assert(extended.end.x > guard.canvas.x)
	var pose: CombatVisualPose = profile.status_poses["block"]
	var natural := BattleRigCanvas.display_size(310.0, profile, pose, normal)
	var enlarged := BattleRigCanvas.display_size(310.0, profile, pose, extended)
	assert(is_equal_approx(natural.y / normal.size.y, enlarged.y / extended.size.y))
	assert(is_equal_approx(natural.y / normal.size.y, 310.0 / 584.0))
	assert(natural.y > 310.0)
	var animated := BattleRigCanvas.animated_render_bounds(rig, guard.canvas, rig.get_node("AnimationPlayer") as AnimationPlayer, &"guard")
	assert(animated.encloses(normal))
	for flip in [false, true]:
		var anchor := BattleRigCanvas.display_anchor(pose, guard.canvas, extended, flip)
		var viewport_ground := CombatVisualPose.point_offset(anchor, enlarged, false)
		var expected: Vector2 = pose.ground_anchor * guard.canvas - extended.position
		if flip:
			expected.x = extended.size.x - expected.x
		assert(viewport_ground.is_equal_approx(expected * (310.0 * pose.height_scale / BattleRigCanvas.reference_canvas_height(profile))))
	sprite.position = prior
	rig.queue_free()
	await process_frame
	print("Battle rig canvas: OK")
	quit()
