extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var a := load("res://combat_visuals/monsters/fallen_hero/fallen_hero.tres") as CombatVisualProfile
	var b := load("res://combat_visuals/heroes/varg/varg.tres") as CombatVisualProfile
	assert(a != null and b != null)
	var guard_frame := BattleRigCanvas.slot_frame(Vector2(280, 320), 140.0)
	var idle_frame := BattleRigCanvas.slot_frame(Vector2(280, 320), 140.0)
	var varg_frame := BattleRigCanvas.slot_frame(Vector2(280, 320), 140.0)
	assert(guard_frame == idle_frame and idle_frame == varg_frame)
	assert(guard_frame.size == Vector2(140.0, 140.0))
	assert(guard_frame.position.is_equal_approx(Vector2(280, 320) - Vector2.ONE * 140.0 * BattleFigureLayout.GROUND_POINT))
	assert(is_equal_approx(BattleRigCanvas.preview_reference_height(a, 100.0), 100.0 * BattleFigureLayout.FIGURE_HEIGHT_FRACTION * a.display_scale / a.idle.height_scale))
	var a_entries := BattleRigCanvas.pose_entries(a)
	var b_entries := BattleRigCanvas.pose_entries(b)
	assert(a_entries.size() > 5 and b_entries.size() > 2)
	var has_bite := false
	var has_guard := false
	var has_strike := false
	var preview := load("res://addons/combat_canvas_guides/pose_preview.gd").new() as Control
	root.add_child(preview)
	preview.size = Vector2(1024, 440)
	for entry in a_entries:
		var pose: CombatVisualPose = entry.pose
		if entry.label.contains("rotten_bite / strike"):
			has_bite = true
			preview.set_character(0, a, entry)
			assert(pose.has_scene_layout())
			assert(preview._viewports[0] != null and preview._slots[0].texture == preview._viewports[0].get_texture())
			var expected := BattleRigCanvas.preview_size(a, pose, 100.0)
			assert(is_equal_approx(expected.y, BattleRigCanvas.preview_reference_height(a, 100.0) * pose.height_scale))
		if entry.label.contains("status / block"):
			has_guard = true
			preview.set_character(0, a, entry)
			assert(preview._viewports[0] != null)
			assert(preview._slots[0].bounds.has_area())
			assert(BattleRigCanvas.preview_size(a, pose, 100.0, preview._slots[0].bounds).y > 100.0)
	for entry in b_entries:
		if entry.label.contains("strike") and entry.pose.texture != null:
			has_strike = true
			preview.set_character(1, b, entry)
			assert(preview._slots[1].texture != null)
			break
	assert(has_bite and has_guard and has_strike)
	await process_frame
	await process_frame
	preview.queue_free()
	await process_frame
	print("Combat pose editor preview: OK")
	quit()
