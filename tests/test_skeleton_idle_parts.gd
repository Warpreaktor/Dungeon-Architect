extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var rig := preload("res://scenes/characters/skeleton/skeleton_combat_rig.tscn").instantiate() as CombatRigController
	root.add_child(rig)
	var player := rig
	var skeleton := player.player_for(&"idle").get_parent().get_node("Skeleton2D") as Skeleton2D
	player.play(&"idle")
	player.pause()
	player.seek(0.0, true)
	var rest := {}
	for node in skeleton.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		if sprite.visible:
			assert(sprite.texture != null)
			assert(sprite.texture.resource_path.begins_with("res://assets/combat_poses/skeleton/idle_rig/"))
			rest[sprite] = sprite.transform
	assert(not rest.is_empty())
	var neck := skeleton.find_child("neck", true, false) as Sprite2D
	var cape := skeleton.find_child("cape_upper", true, false) as Sprite2D
	assert(neck.z_index > cape.z_index)
	assert(cape.texture.resource_path == "res://assets/combat_poses/skeleton/idle_rig/01_cape_main.webp")
	assert(cape.texture.get_size() == Vector2(359, 399))
	assert(skeleton.find_child("cape_tail", true, false) == null)
	assert(not player.has_animation(&"rusty_slash"))
	assert(not ResourceLoader.exists("res://scenes/characters/skeleton/skeleton_rusty_slash_rig.tscn"))
	for side in ["right", "left"]:
		var thigh := skeleton.find_child(side + "_thigh", true, false) as Sprite2D
		var shin := skeleton.find_child(side + "_shin", true, false) as Sprite2D
		var foot := skeleton.find_child(side + "_foot", true, false) as Sprite2D
		for part: Sprite2D in [thigh, shin, foot]:
			assert(part.scale.x <= 1.0 and part.scale.y <= 1.0)
		assert(shin.texture != foot.texture)
		var foot_bone := foot.get_parent() as Bone2D
		assert(foot_bone.get_parent() == shin.get_parent())
		var shin_transform := shin.global_transform
		var foot_transform := foot.global_transform
		foot_bone.rotation += 0.1
		assert(shin.global_transform.is_equal_approx(shin_transform))
		assert(not foot.global_transform.is_equal_approx(foot_transform))
		foot_bone.rotation -= 0.1
	for name in player.get_animation_list():
		var animation := player.get_animation(name)
		var rig_root := player.player_for(name).get_parent()
		var local_skeleton := rig_root.get_node("Skeleton2D")
		assert(local_skeleton.scene_file_path.is_empty())
		for node in local_skeleton.find_children("*", "", true, false):
			assert(node.owner == rig_root)
		assert(local_skeleton.find_child("cape_tail", true, false) == null)
		for index in animation.get_track_count():
			assert(player.player_for(name).get_parent().has_node(NodePath(animation.track_get_path(index).get_concatenated_names())))
		player.play(name)
		player.pause()
		player.seek(animation.length * 0.6, true)
		player.play(&"idle")
		player.pause()
		player.seek(0.0, true)
		assert(skeleton.visible)
		for node in skeleton.find_children("*", "Sprite2D", true, false):
			var sprite := node as Sprite2D
			assert(sprite.visible == rest.has(sprite))
			if rest.has(sprite):
				assert(sprite.transform.is_equal_approx(rest[sprite]))
	rig.queue_free()
	await process_frame
	print("Skeleton idle parts: clean textures and pose restoration OK")
	quit()
