extends SceneTree

const RIG := preload("res://scenes/characters/skeleton/skeleton_combat_rig.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var first := RIG.instantiate() as CombatRigController
	var second := RIG.instantiate() as CombatRigController
	root.add_child(first)
	root.add_child(second)
	assert(first.get_child_count() == 1 and second.get_child_count() == 1)
	assert(first.get_node_or_null("AnimationPlayer") == null)
	assert(first.assigned_animation == &"idle" and first.is_playing())
	var profile := MonsterCatalog.get_monster("skeleton").combat_visual_profile
	for ability_id in profile.ability_poses:
		var poses: CombatVisualPoseSet = profile.ability_poses[ability_id]
		if poses.wind_up.texture != null and poses.strike.texture != null:
			assert(poses.wind_up.rig_animation.is_empty() and poses.strike.rig_animation.is_empty())
			continue
		assert(first.has_animation(poses.wind_up.rig_animation))
		assert(first.has_animation(poses.strike.rig_animation))
		assert(first.has_animation(poses.strike.rig_miss_animation))
	assert(profile.hurt.texture != null and profile.hurt.rig_animation.is_empty())
	assert(not first.has_animation(&"hurt"))
	assert(first.get_child_count() == 1)
	first.speed_scale = 1.5
	var idle_player := first.player_for(&"idle")
	var neck := idle_player.get_parent().find_child("neck", true, false) as Sprite2D
	neck.position += Vector2(3.0, 5.0)
	var changed_position := neck.position
	var second_idle := second.player_for(&"idle")
	second_idle.pause()
	second_idle.seek(0.35, true)
	for scene in first.rig_scenes:
		var standalone := scene.instantiate() as Node2D
		root.add_child(standalone)
		var local := standalone.get_node("AnimationPlayer") as AnimationPlayer
		assert(local.has_animation(&"RESET"))
		for clip in local.get_animation_list():
			if clip == &"RESET":
				continue
			var animation := local.get_animation(clip)
			for index in animation.get_track_count():
				assert(standalone.has_node(NodePath(animation.track_get_path(index).get_concatenated_names())))
			local.play(clip)
			local.pause()
			local.seek(animation.length * 0.6, true)
			first.play(clip)
			first.pause()
			first.seek(animation.length * 0.6, true)
			assert(first.assigned_animation == clip)
			assert(first.player_for(clip).speed_scale == 1.5)
			for child in first.get_children():
				assert(child.visible == (child == first.player_for(clip).get_parent()))
			assert(second.get_child_count() == 1 and second.assigned_animation == &"idle")
			assert(is_equal_approx(second_idle.current_animation_position, 0.35))
			first.play(&"idle")
			first.pause()
			first.seek(0.0, true)
			assert(neck.position.is_equal_approx(changed_position))
		standalone.free()
	assert(first.get_child_count() == first.rig_scenes.size() + 1)
	first.free()
	second.free()
	print("Combat rig controller: standalone playback, lazy components, isolation and editable idle OK")
	quit()
