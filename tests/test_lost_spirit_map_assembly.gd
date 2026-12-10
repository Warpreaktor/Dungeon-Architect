extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var definition := MonsterCatalog.definition("lost_spirit")
	var rig := definition.map_rig_scene.instantiate() as MapCharacterRig
	root.add_child(rig)
	var frame := rig.get_node("Frame") as Sprite2D
	var frame_transform := frame.transform
	var sprites: Array[Node] = rig.skeleton.find_children("*", "Sprite2D", true, false)
	assert(sprites.size() == 20)
	var head := rig.get_node("Skeleton2D/Motion/Body/Head/HeadSprite") as Sprite2D
	var hair := rig.get_node("Skeleton2D/Motion/Body/Head/HairBack") as Sprite2D
	var front_hair := rig.get_node("Skeleton2D/Motion/Body/Head/HairFront/HairFrontSprite") as Sprite2D
	var cloak := rig.get_node("Skeleton2D/Motion/Body/CloakBack") as Sprite2D
	var collar := rig.get_node("Skeleton2D/Motion/Body/Collar") as Sprite2D
	var left_arm := rig.get_node("Skeleton2D/Motion/Body/LeftArm/LeftArmSprite") as Sprite2D
	var left_hand := rig.get_node("Skeleton2D/Motion/Body/LeftArm/LeftHand/LeftHandSprite") as Sprite2D
	var right_arm := rig.get_node("Skeleton2D/Motion/Body/RightArm/RightArmSprite") as Sprite2D
	var right_hand := rig.get_node("Skeleton2D/Motion/Body/RightArm/RightHand/RightHandSprite") as Sprite2D
	var tail := rig.get_node("Skeleton2D/Motion/TailMain/TailMainSprite") as Sprite2D
	var bounds := Rect2(Vector2(8, 8), Vector2(rig.render_size) - Vector2(16, 16))
	var visible_regions: Dictionary = {}
	for sprite_node in sprites:
		var sprite := sprite_node as Sprite2D
		assert(sprite.texture != null)
		var alpha_bounds := sprite.texture.get_image().get_used_rect()
		assert(alpha_bounds.has_area())
		visible_regions[sprite] = alpha_bounds
	for animation_name: StringName in [&"idle", &"walk"]:
		var animation := rig.animation_player.get_animation(animation_name)
		assert(animation != null and animation.loop_mode == Animation.LOOP_LINEAR)
		for step in range(25):
			rig.animation_player.play(animation_name)
			rig.animation_player.seek(animation.length * step / 24.0, true)
			assert(frame.transform == frame_transform)
			assert(head.global_position.distance_to(hair.global_position) < 70.0)
			assert(head.global_position.distance_to(front_hair.global_position) < 65.0)
			assert(cloak.global_position.distance_to(collar.global_position) < 65.0)
			assert(left_arm.global_position.distance_to(left_hand.global_position) < 40.0)
			assert(right_arm.global_position.distance_to(right_hand.global_position) < 40.0)
			assert(cloak.global_position.distance_to(tail.global_position) < 65.0)
			for sprite_node in sprites:
				var sprite := sprite_node as Sprite2D
				var alpha_bounds: Rect2i = visible_regions[sprite]
				var local_position := Vector2(alpha_bounds.position) - sprite.texture.get_size() * 0.5
				var size := Vector2(alpha_bounds.size)
				for corner in [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]:
					assert(bounds.has_point(sprite.to_global(local_position + corner)))
	for direction in [Vector2.LEFT, Vector2.RIGHT]:
		rig.start_walk(direction, 0.5)
		assert(rig.skeleton.transform.x.x * direction.x > 0.0)
		assert(frame.transform == frame_transform)
	rig.queue_free()
	await process_frame
	print("Lost spirit map assembly: idle, walk and silhouette OK")
	quit()
