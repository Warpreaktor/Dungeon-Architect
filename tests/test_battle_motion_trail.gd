extends SceneTree


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var profile := HeroCatalog.get_hero("varg").combat_visual_profile
	var poses: CombatVisualPoseSet = profile.ability_poses["varg_strike_and_rebound"]
	assert(poses.motion_trail != null)
	assert(profile.ability_poses["varg_wolf_lunge"].motion_trail == null)
	var trail := poses.motion_trail.instantiate() as BattleMotionTrail
	assert(trail != null)
	root.add_child(trail)
	assert(not trail.visible)
	var texture := poses.wind_up.texture
	var size := poses.wind_up.rendered_size(100.0)
	trail.begin(texture, Vector2(20, 150), Vector2(240, 150), size, poses.wind_up.ground_anchor, false, 0.0)
	trail.advance(0.5)
	assert(trail.visible and trail.get_child_count() == trail.clone_count)
	assert(trail._clones[0].visible and trail._clones[-1].visible)
	assert(trail._clones[0].texture == texture)
	assert(trail._clones[0].position.x > trail._clones[-1].position.x)
	assert(trail._clones[0].self_modulate.a > trail._clones[-1].self_modulate.a)
	trail.fade(0.5)
	assert(is_equal_approx(trail.modulate.a, 0.5))
	trail.begin(poses.strike.texture, Vector2(240, 150), Vector2(20, 150), size, poses.strike.ground_anchor, true, 20.0)
	trail.advance(0.5, true)
	assert(trail._clones[0].position.x < trail._clones[-1].position.x)
	assert(trail._clones[0].flip_h)
	trail.advance(1.0, true)
	assert(is_zero_approx(trail.modulate.a))
	trail.clear()
	assert(not trail.visible)
	for clone in trail._clones:
		assert(not clone.visible and clone.texture == null)
	trail.queue_free()
	await process_frame
	print("Motion trail: OK")
	quit()
